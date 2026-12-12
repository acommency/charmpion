// Charm Studio. Design kinds (bracelet, keychain...) are fixed here; charms
// live in the `charms` table and are managed by administrators. The server
// prices every design, so the app cannot choose its own price.
const db = require('../config/db');
const { httpError } = require('../lib/http');

const kinds = {
  bracelet: { title: 'Vòng tay', base: 89000 },
  keychain: { title: 'Móc khóa', base: 69000 },
  phone_case: { title: 'Ốp điện thoại', base: 129000 },
  hair_clip: { title: 'Kẹp tóc', base: 59000 },
  bag_charm: { title: 'Dây đeo', base: 79000 },
  necklace: { title: 'Vòng cổ', base: 109000 },
};
// Charms per design when the customer has not picked a string; a string sets
// its own limit, up to PIECES_LIMIT.
const MAX_PIECES = 8;
const PIECES_LIMIT = 20;

// The nine charms the app shipped with. Designs saved before charms moved to
// the database refer to them by position (`pieces`), kept as legacy_index.
const legacyCharms = [
  { name: 'Tim yêu', price: 12000, icon: 'favorite', color: '#DF5E67' },
  { name: 'Ngôi sao', price: 12000, icon: 'star', color: '#4295CB' },
  { name: 'Hoa cúc', price: 15000, icon: 'local_florist', color: '#FFA9B5' },
  { name: 'Trăng nhỏ', price: 12000, icon: 'nightlight_round', color: '#97BBDF' },
  { name: 'Gấu bông', price: 18000, icon: 'emoji_emotions', color: '#DF5E67' },
  { name: 'Ngọc trai', price: 10000, icon: 'circle', color: '#E7D7D2' },
  { name: 'Nơ xinh', price: 15000, icon: 'auto_awesome', color: '#FFA9B5' },
  { name: 'Mây xanh', price: 12000, icon: 'cloud', color: '#4295CB' },
  { name: 'Bướm bay', price: 16000, icon: 'flutter_dash', color: '#97BBDF' },
];

const charmColumns = 'id,name,price,image_url,shape,mount,scale,kinds,group_name,icon,color,stock,legacy_index,sort_order,is_active';
const parseJson = value => (typeof value === 'string' ? JSON.parse(value) : value);
const normalize = charm => ({
  ...charm, price: Number(charm.price), stock: charm.stock === null ? null : Number(charm.stock),
  scale: charm.scale === undefined ? undefined : Number(charm.scale),
  ...(charm.kinds !== undefined && { kinds: parseJson(charm.kinds) ?? null }),
  is_active: Boolean(charm.is_active),
});
// Whether a charm may go on a design kind; charms without a list go on all.
const fits = (charm, kind) => !Array.isArray(charm.kinds) || charm.kinds.includes(kind);

// Strings, chains and cases with a real photo ("dây & phôi").
const baseColumns = 'id,kind,name,price,image_url,path_json,closed,layout,charm_size,max_pieces,stock,sort_order,is_active';
const normalizeBase = ({ path_json: path, ...base }) => ({
  ...base, price: Number(base.price), stock: base.stock === null ? null : Number(base.stock),
  path: (typeof path === 'string' ? JSON.parse(path) : path) || [],
  closed: Boolean(base.closed), charm_size: Number(base.charm_size), max_pieces: Number(base.max_pieces),
  is_active: Boolean(base.is_active),
});

async function catalog(executor = db) {
  const [charms] = await executor.execute(`SELECT ${charmColumns} FROM charms WHERE is_active=1 ORDER BY sort_order,id`);
  const [bases] = await executor.execute(`SELECT ${baseColumns} FROM studio_bases WHERE is_active=1 ORDER BY sort_order,id`);
  return {
    kinds,
    charms: charms.map(normalize),
    bases: bases.map(normalizeBase),
    max_pieces: MAX_PIECES,
  };
}

// Charm ids of a design: new designs send `charm_ids`, older ones `pieces`.
function requestedIds(design, legacyIds) {
  if (design.charm_ids) return design.charm_ids;
  return design.pieces.map(index => {
    const id = legacyIds.get(index);
    if (!id) throw httpError(400, 'Charm trong thiết kế không hợp lệ.');
    return id;
  });
}

/**
 * Prices Charm Studio designs from the database. `lines` is a list of
 * { design, quantity }. With `lock`, the charms are locked for the order and
 * their stock is checked against everything the order uses.
 */
async function priceDesigns(executor, lines, lock = false) {
  if (!lines.length) return [];
  for (const { design } of lines) {
    if (!Object.hasOwn(kinds, design.kind)) throw httpError(400, 'Mẫu thiết kế không hợp lệ.');
  }
  const legacyIds = new Map();
  if (lines.some(({ design }) => !design.charm_ids)) {
    const [rows] = await executor.execute('SELECT id,legacy_index FROM charms WHERE legacy_index IS NOT NULL');
    for (const row of rows) legacyIds.set(row.legacy_index, row.id);
  }
  const resolved = lines.map(line => ({ ...line, ids: requestedIds(line.design, legacyIds) }));
  const baseIds = [...new Set(lines.map(({ design }) => design.base_id).filter(Boolean))].sort((a, b) => a - b);
  const bases = new Map();
  if (baseIds.length) {
    const [baseRows] = await executor.query(
      `SELECT ${baseColumns} FROM studio_bases WHERE id IN (?) ORDER BY id ${lock ? 'FOR UPDATE' : ''}`, [baseIds]);
    for (const row of baseRows) bases.set(row.id, normalizeBase(row));
  }
  const usedBases = new Map();
  const allIds = [...new Set(resolved.flatMap(line => line.ids))].sort((a, b) => a - b);
  const [rows] = await executor.query(
    `SELECT ${charmColumns} FROM charms WHERE id IN (?) ORDER BY id ${lock ? 'FOR UPDATE' : ''}`, [allIds]);
  const charms = new Map(rows.map(row => [row.id, normalize(row)]));
  const used = new Map();
  const priced = resolved.map(({ design, quantity, ids }) => {
    const pieces = ids.map(id => {
      const charm = charms.get(id);
      if (!charm || !charm.is_active) throw httpError(409, 'Có charm trong thiết kế đã ngừng bán. Hãy cập nhật bản phối.');
      if (!fits(charm, design.kind)) throw httpError(400, `Charm "${charm.name}" không dùng cho ${kinds[design.kind].title.toLowerCase()}.`);
      used.set(id, (used.get(id) || 0) + quantity);
      return charm;
    });
    const kind = kinds[design.kind];
    const base = design.base_id ? bases.get(design.base_id) : null;
    if (design.base_id) {
      if (!base || !base.is_active) throw httpError(409, 'Dây bạn chọn đã ngừng bán. Hãy chọn dây khác.');
      if (base.kind !== design.kind) throw httpError(400, 'Dây không thuộc mẫu thiết kế này.');
      usedBases.set(base.id, (usedBases.get(base.id) || 0) + quantity);
    }
    const limit = base ? base.max_pieces : MAX_PIECES;
    if (pieces.length > limit) throw httpError(400, `Mẫu này gắn được tối đa ${limit} charm.`);
    const charmTotal = pieces.reduce((sum, charm) => sum + charm.price, 0);
    return {
      name: base
        ? `${kind.title} tự thiết kế · ${base.name} (${pieces.length} charm)`
        : `${kind.title} tự thiết kế (${pieces.length} charm)`,
      price: (base ? base.price : kind.base) + charmTotal,
      design: {
        kind: design.kind, ...(base && { base_id: base.id, base: base.name }),
        charm_ids: ids, charms: pieces.map(charm => charm.name),
      },
    };
  });
  for (const [id, count] of usedBases) {
    const base = bases.get(id);
    if (base.stock !== null && base.stock < count) {
      throw httpError(409, `Dây "${base.name}" chỉ còn ${base.stock}. Hãy bớt số lượng hoặc chọn dây khác.`);
    }
  }
  for (const [id, count] of used) {
    const charm = charms.get(id);
    if (charm.stock !== null && charm.stock < count) {
      throw httpError(409, `Charm "${charm.name}" chỉ còn ${charm.stock}. Hãy bớt số lượng hoặc chọn charm khác.`);
    }
  }
  return priced;
}

// Charm ids used by an order line's design, counted once per piece.
function charmIdsOf(design) {
  const value = typeof design === 'string' ? JSON.parse(design) : design;
  return Array.isArray(value?.charm_ids) ? value.charm_ids : [];
}

// The string an order line's design is made on, if the customer picked one.
function baseIdOf(design) {
  const value = typeof design === 'string' ? JSON.parse(design) : design;
  return Number.isSafeInteger(value?.base_id) ? value.base_id : null;
}

/**
 * Adds each design's charms (name and picture) to order lines, so customers
 * and the workshop see what was chosen. A design line without its own photo
 * shows its first charm that has one.
 */
async function attachCharmDetails(executor, items) {
  const ids = [...new Set(items.flatMap(item => charmIdsOf(item.design)))];
  if (!ids.length) return items;
  const [charms] = await executor.query('SELECT id,name,price,image_url,shape,mount,scale,icon,color FROM charms WHERE id IN (?)', [ids]);
  const byId = new Map(charms.map(charm => [charm.id, normalize(charm)]));
  const baseIds = [...new Set(items.map(item => baseIdOf(item.design)).filter(Boolean))];
  const bases = new Map();
  if (baseIds.length) {
    const [rows] = await executor.query(`SELECT ${baseColumns} FROM studio_bases WHERE id IN (?)`, [baseIds]);
    for (const row of rows) bases.set(row.id, normalizeBase(row));
  }
  for (const item of items) {
    const designIds = charmIdsOf(item.design);
    if (!designIds.length) continue;
    const details = designIds.map(id => byId.get(id) || null);
    const base = bases.get(baseIdOf(item.design)) || null;
    item.design = {
      ...(typeof item.design === 'string' ? JSON.parse(item.design) : item.design),
      charm_details: details, ...(base && { base_detail: base }),
    };
    item.image_url ||= base?.image_url || details.find(charm => charm?.image_url)?.image_url || null;
  }
  return items;
}

module.exports = {
  kinds, fits, MAX_PIECES, PIECES_LIMIT, legacyCharms, catalog, priceDesigns, charmIdsOf, baseIdOf, attachCharmDetails,
  charmColumns, normalize, baseColumns, normalizeBase,
};
