// Shared steps for importing many charms or products at once from a
// spreadsheet. The app reads the file and sends one object per row, with the
// row's line number in the sheet so errors can point at it.
const { z } = require('zod');

const MAX_ROWS = 500;
const requestSchema = z.object({
  rows: z.array(z.record(z.string(), z.unknown()))
    .min(1, 'File không có dòng dữ liệu nào.')
    .max(MAX_ROWS, `Mỗi lần nhập tối đa ${MAX_ROWS} dòng.`),
  dry_run: z.boolean().default(false),
});

const slugify = value => value.normalize('NFD').replace(/[̀-ͯ]/g, '').replace(/đ/gi, 'd')
  .toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '');
const nameKey = value => String(value).trim().toLowerCase().normalize('NFC');

function issueText(issue, labels) {
  const label = labels[issue.path[0]] || String(issue.path[0] ?? 'Dòng');
  switch (issue.code) {
    case 'invalid_type':
      return issue.received === 'undefined' || issue.received === 'null' ? `Thiếu ${label}.` : `${label} không hợp lệ.`;
    case 'too_small':
      return issue.type === 'string' ? `${label} cần ít nhất ${issue.minimum} ký tự.` : `${label} phải từ ${issue.minimum} trở lên.`;
    case 'too_big':
      return issue.type === 'string' ? `${label} tối đa ${issue.maximum} ký tự.`
        : issue.type === 'array' ? `${label} tối đa ${issue.maximum} ảnh.` : `${label} tối đa ${issue.maximum}.`;
    case 'unrecognized_keys':
      return `Không hỗ trợ cột: ${issue.keys.join(', ')}.`;
    case 'invalid_enum_value':
      return `${label} không hợp lệ.`;
    default:
      return issue.message && !/^(Invalid|Expected|Required)/.test(issue.message) ? `${label}: ${issue.message}` : `${label} không hợp lệ.`;
  }
}

const describe = (error, labels) => [...new Set(error.issues.map(issue => issueText(issue, labels)))].join(' ');

// Validates each row; rows with problems are reported by line and left out.
function parseRows(rows, schema, labels, errors) {
  return rows.map((raw, index) => {
    const { line: rawLine, ...values } = raw;
    const line = Number.isInteger(rawLine) && rawLine > 0 ? rawLine : index + 2;
    const parsed = schema.safeParse(values);
    if (parsed.success) return { line, ...parsed.data };
    errors.push({ line, message: describe(parsed.error, labels) });
    return null;
  });
}

// Decides, for each valid row, which existing record it updates: the one with
// its id, otherwise the one with the same name. Rows that match nothing are new.
function matchRows(rows, existing, errors, noun) {
  const byId = new Map(existing.map(record => [Number(record.id), record]));
  const byName = new Map();
  for (const record of existing) {
    const key = nameKey(record.name);
    byName.set(key, [...(byName.get(key) || []), record]);
  }
  const seen = new Map();
  const planned = [];
  for (const row of rows) {
    if (!row) continue;
    const { line, id, ...fields } = row;
    let target = null;
    if (id !== undefined) {
      if (!byId.has(id)) { errors.push({ line, message: `Không có ${noun} nào có mã ${id}.` }); continue; }
      target = id;
    } else if (fields.name !== undefined) {
      const matches = byName.get(nameKey(fields.name)) || [];
      if (matches.length > 1) {
        errors.push({ line, message: `Có ${matches.length} ${noun} tên "${fields.name}". Hãy điền cột Mã (id) để chọn đúng.` });
        continue;
      }
      target = matches[0] ? Number(matches[0].id) : null;
    } else {
      errors.push({ line, message: 'Thiếu Tên (hoặc Mã để cập nhật).' });
      continue;
    }
    const key = target ? `id:${target}` : `name:${nameKey(fields.name)}`;
    if (seen.has(key)) { errors.push({ line, message: `Trùng với dòng ${seen.get(key)}.` }); continue; }
    seen.set(key, line);
    planned.push({ line, id: target, fields, current: target ? byId.get(target) : null });
  }
  return planned;
}

// Whether a row would change a stored value (numbers and flags come back from
// MySQL as strings and 0/1).
function same(stored, value) {
  if (value === null || stored === null || stored === undefined) return (stored ?? null) === value;
  if (typeof value === 'boolean') return Boolean(Number(stored)) === value;
  if (typeof value === 'number') return Number(stored) === value;
  if (Array.isArray(value)) return JSON.stringify(stored) === JSON.stringify(value);
  return String(stored) === value;
}

function summary(dryRun, actions, errors) {
  return {
    dry_run: dryRun,
    created: actions.filter(action => action.action === 'create').length,
    updated: actions.filter(action => action.action === 'update').length,
    unchanged: actions.filter(action => action.action === 'unchanged').length,
    rows: actions,
    errors: errors.sort((a, b) => a.line - b.line),
  };
}

module.exports = { MAX_ROWS, requestSchema, describe, parseRows, matchRows, summary, same, slugify, nameKey };
