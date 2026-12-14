// Store settings for administrators: categories, banners, vouchers,
// customers and review moderation. Mounted behind auth + admin in admin.js.
const router = require('express').Router();
const { z } = require('zod');
const db = require('../config/db');
const { idSchema, route, httpError, contains, transaction } = require('../lib/http');
const imports = require('../lib/import');
const { imageUrl, saveImage } = require('../services/uploads');
const settings = require('../services/settings');

const pageSchema = z.object({
  page: z.coerce.number().int().min(1).max(10000).default(1),
  search: z.string().trim().max(100).optional().default(''),
});
const slugify = value => value.normalize('NFD').replace(/[̀-ͯ]/g, '').replace(/đ/gi, 'd')
  .toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '').slice(0, 110) || 'danh-muc';

async function audit(req, action, entity, entityId, details = {}) {
  await db.execute('INSERT INTO admin_audit_logs(admin_id,action,entity,entity_id,details) VALUES (?,?,?,?,?)',
    [req.user.id, action, entity, entityId, JSON.stringify(details)]);
}
function duplicate(error, message) {
  if (error.code === 'ER_DUP_ENTRY') throw httpError(409, message);
  throw error;
}

// Image uploads for products and banners
router.post('/uploads', route(async (req, res) => {
  const url = await saveImage(req, res);
  await audit(req, 'image.upload', 'upload', null, { url });
  res.status(201).json({ url });
}));

// Shipping fee
const shippingSchema = z.object({
  fee: z.number().int().min(0).max(10000000),
  free_from: z.number().int().min(0).max(999999999999).nullable(),
});
router.get('/settings/shipping', route(async (_req, res) => res.json(await settings.shipping())));
router.put('/settings/shipping', route(async (req, res) => {
  const data = shippingSchema.parse(req.body);
  await settings.saveShipping(db, data);
  await audit(req, 'settings.shipping', 'settings', null, data);
  res.json(data);
}));

// Categories
const categorySchema = z.object({
  name: z.string().trim().min(2).max(100),
  slug: z.string().trim().max(120).regex(/^[a-z0-9-]*$/, 'Slug chỉ gồm chữ thường, số và dấu gạch ngang.').optional(),
  sort_order: z.number().int().min(0).max(100000).default(0),
  is_active: z.boolean().default(true),
});
router.get('/categories', route(async (_req, res) => {
  const [data] = await db.execute(`SELECT c.id,c.name,c.slug,c.sort_order,c.is_active,
    (SELECT COUNT(*) FROM products p WHERE p.category_id=c.id) AS product_count FROM categories c ORDER BY c.sort_order,c.id`);
  res.json({ data: data.map(row => ({ ...row, is_active: Boolean(row.is_active), product_count: Number(row.product_count) })) });
}));
router.post('/categories', route(async (req, res) => {
  const data = categorySchema.parse(req.body);
  const slug = data.slug || slugify(data.name);
  const [result] = await db.execute('INSERT INTO categories(name,slug,sort_order,is_active) VALUES (?,?,?,?)',
    [data.name, slug, data.sort_order, data.is_active]).catch(error => duplicate(error, 'Slug danh mục đã tồn tại.'));
  await audit(req, 'category.create', 'category', result.insertId, { ...data, slug });
  res.status(201).json({ id: result.insertId, ...data, slug });
}));
router.patch('/categories/:id', route(async (req, res) => {
  const id = idSchema.parse(req.params.id);
  const data = categorySchema.partial().parse(req.body);
  const fields = Object.entries(data).filter(([, value]) => value !== undefined);
  if (!fields.length) throw httpError(400, 'Không có thay đổi nào.');
  const [result] = await db.execute(`UPDATE categories SET ${fields.map(([key]) => `${key}=?`).join(',')} WHERE id=?`,
    [...fields.map(([, value]) => value), id]).catch(error => duplicate(error, 'Slug danh mục đã tồn tại.'));
  if (!result.affectedRows) throw httpError(404, 'Không tìm thấy danh mục.');
  await audit(req, 'category.update', 'category', id, data);
  res.json({ success: true });
}));

// Banners
const bannerSchema = z.object({
  title: z.string().trim().max(150).default(''),
  image_url: imageUrl,
  target_url: z.string().trim().max(300).regex(/^(|category:[a-z0-9-]+|product:\d+|studio|vouchers)$/,
    'Liên kết phải là category:<slug>, product:<id>, studio, vouchers hoặc để trống.').default(''),
  sort_order: z.number().int().min(0).max(100000).default(0),
  is_active: z.boolean().default(true),
});
router.get('/banners', route(async (_req, res) => {
  const [data] = await db.execute('SELECT id,title,image_url,target_url,sort_order,is_active FROM banners ORDER BY sort_order,id');
  res.json({ data: data.map(row => ({ ...row, is_active: Boolean(row.is_active) })) });
}));
router.post('/banners', route(async (req, res) => {
  const data = bannerSchema.parse(req.body);
  const [result] = await db.execute('INSERT INTO banners(title,image_url,target_url,sort_order,is_active) VALUES (?,?,?,?,?)',
    [data.title || null, data.image_url, data.target_url || null, data.sort_order, data.is_active]);
  await audit(req, 'banner.create', 'banner', result.insertId, data);
  res.status(201).json({ id: result.insertId, ...data });
}));
router.patch('/banners/:id', route(async (req, res) => {
  const id = idSchema.parse(req.params.id);
  const data = bannerSchema.partial().parse(req.body);
  const fields = Object.entries(data).filter(([, value]) => value !== undefined);
  if (!fields.length) throw httpError(400, 'Không có thay đổi nào.');
  const [result] = await db.execute(`UPDATE banners SET ${fields.map(([key]) => `${key}=?`).join(',')} WHERE id=?`,
    [...fields.map(([key, value]) => (['title', 'target_url'].includes(key) && value === '' ? null : value)), id]);
  if (!result.affectedRows) throw httpError(404, 'Không tìm thấy banner.');
  await audit(req, 'banner.update', 'banner', id, data);
  res.json({ success: true });
}));
router.delete('/banners/:id', route(async (req, res) => {
  const id = idSchema.parse(req.params.id);
  const [result] = await db.execute('DELETE FROM banners WHERE id=?', [id]);
  if (!result.affectedRows) throw httpError(404, 'Không tìm thấy banner.');
  await audit(req, 'banner.delete', 'banner', id);
  res.json({ success: true });
}));

// Charm Studio charms. They are hidden rather than deleted, because past
// orders and saved designs refer to them.
const charmSchema = z.object({
  name: z.string().trim().min(2).max(60),
  price: z.number().int().min(0).max(10000000),
  image_url: z.union([z.literal(''), imageUrl]).nullable().default(null),
  // cutout: a transparent PNG drawn as is; round: any photo, cropped to a bead.
  shape: z.enum(['round', 'cutout']).default('round'),
  // bead: threaded on the string; dangle: hangs from it on a small ring.
  // Left out, cut-out photos hang and round beads are threaded.
  mount: z.enum(['bead', 'dangle']).optional(),
  // Size next to other charms on the same string (1 = the usual size).
  scale: z.number().min(0.5).max(2).default(1),
  // Design kinds the charm goes on (bracelet, hair_clip...); null = all.
  kinds: z.array(z.enum(['bracelet', 'keychain', 'phone_case', 'hair_clip', 'bag_charm', 'necklace'])).min(1).max(6)
    .nullable().default(null),
  // A group to find it by in Charm Studio (Hạt chữ, Mặt treo...).
  group_name: z.string().trim().max(40).nullable().default(null).transform(value => value || null),
  color: z.string().regex(/^#[0-9A-Fa-f]{6}$/, 'Màu phải có dạng #RRGGBB.').nullable().default(null),
  stock: z.number().int().min(0).max(1000000).nullable().default(null),
  sort_order: z.number().int().min(0).max(100000).default(0),
  is_active: z.boolean().default(true),
});
const studio = require('../services/studio');
async function charmById(id) {
  const [[charm]] = await db.execute(`SELECT ${studio.charmColumns},
    (SELECT COALESCE(SUM(oi.quantity),0) FROM order_items oi JOIN orders o ON o.id=oi.order_id
      WHERE o.status<>'cancelled' AND JSON_CONTAINS(oi.design_json->'$.charm_ids', CAST(c.id AS JSON))) AS used_in
    FROM charms c WHERE c.id=?`, [id]);
  if (!charm) throw httpError(404, 'Không tìm thấy charm.');
  return { ...studio.normalize(charm), used_in: Number(charm.used_in) };
}
router.get('/charms', route(async (_req, res) => {
  const [rows] = await db.execute(`SELECT ${studio.charmColumns} FROM charms ORDER BY is_active DESC, sort_order, id`);
  res.json({ data: rows.map(studio.normalize), max_pieces: studio.MAX_PIECES });
}));
router.get('/charms/:id', route(async (req, res) => res.json(await charmById(idSchema.parse(req.params.id)))));
const mountFor = charm => charm.mount ?? (charm.shape === 'cutout' ? 'dangle' : 'bead');
// Charm values as stored: the kinds list is kept as JSON.
const charmValue = (key, value) => (key === 'kinds' && value !== null ? JSON.stringify([...new Set(value)]) : value);
router.post('/charms', route(async (req, res) => {
  const data = charmSchema.parse(req.body);
  const [result] = await db.execute(`INSERT INTO charms(name,price,image_url,shape,mount,scale,kinds,group_name,color,stock,sort_order,is_active)
    VALUES (?,?,?,?,?,?,?,?,?,?,?,?)`, [data.name, data.price, data.image_url || null, data.shape, mountFor(data), data.scale,
    charmValue('kinds', data.kinds), data.group_name, data.color, data.stock, data.sort_order, data.is_active]);
  await audit(req, 'charm.create', 'charm', result.insertId, data);
  res.status(201).json(await charmById(result.insertId));
}));
router.patch('/charms/:id', route(async (req, res) => {
  const id = idSchema.parse(req.params.id);
  const data = charmSchema.partial().strict().parse(req.body);
  if (data.image_url === '') data.image_url = null;
  const fields = Object.entries(data).filter(([, value]) => value !== undefined);
  if (!fields.length) throw httpError(400, 'Không có thay đổi nào.');
  const [result] = await db.execute(`UPDATE charms SET ${fields.map(([key]) => `${key}=?`).join(',')} WHERE id=?`,
    [...fields.map(([key, value]) => charmValue(key, value)), id]);
  if (!result.affectedRows) throw httpError(404, 'Không tìm thấy charm.');
  await audit(req, 'charm.update', 'charm', id, data);
  res.json(await charmById(id));
}));

// Many charms at once, from a spreadsheet. A row with a Mã (id), or with the
// name of an existing charm, updates it; other rows add new charms. Columns
// left out of the sheet keep their values. With dry_run nothing is saved and
// the reply says what would happen; otherwise any bad row cancels the import.
const charmLabels = { id: 'Mã', name: 'Tên', price: 'Giá', image_url: 'Ảnh', shape: 'Kiểu ảnh',
  mount: 'Kiểu gắn', scale: 'Cỡ', kinds: 'Dùng cho', group_name: 'Nhóm', color: 'Màu', stock: 'Tồn kho', sort_order: 'Thứ tự', is_active: 'Hiển thị' };
const charmImportRow = charmSchema.partial().extend({ id: z.number().int().positive().optional() }).strict();
router.post('/charms/import', route(async (req, res) => {
  const { rows, dry_run: dryRun } = imports.requestSchema.parse(req.body);
  const errors = [];
  const parsed = imports.parseRows(rows, charmImportRow, charmLabels, errors);
  const actions = await transaction(async connection => {
    const [existing] = await connection.query(
      'SELECT id,name,price,image_url,shape,mount,scale,kinds,group_name,color,stock,sort_order,is_active FROM charms FOR UPDATE');
    const planned = [];
    for (const row of imports.matchRows(parsed, existing, errors, 'charm')) {
      const fields = { ...row.fields };
      if (fields.image_url === '') fields.image_url = null;
      if (!row.id) {
        const full = charmSchema.safeParse(fields);
        if (!full.success) { errors.push({ line: row.line, message: imports.describe(full.error, charmLabels) }); continue; }
        planned.push({ line: row.line, action: 'create', name: full.data.name, fields: { ...full.data, image_url: full.data.image_url || null } });
      } else {
        const changes = Object.entries(fields).filter(([key, value]) => !imports.same(row.current[key], value));
        planned.push({ line: row.line, action: changes.length ? 'update' : 'unchanged', id: row.id,
          name: fields.name ?? row.current.name, fields: Object.fromEntries(changes) });
      }
    }
    if (dryRun || errors.length) return planned;
    for (const action of planned) {
      const { fields } = action;
      if (action.action === 'create') {
        const [result] = await connection.execute(`INSERT INTO charms(name,price,image_url,shape,mount,scale,kinds,group_name,color,stock,sort_order,is_active)
          VALUES (?,?,?,?,?,?,?,?,?,?,?,?)`, [fields.name, fields.price, fields.image_url, fields.shape, mountFor(fields), fields.scale,
          charmValue('kinds', fields.kinds), fields.group_name, fields.color, fields.stock, fields.sort_order, fields.is_active]);
        action.id = result.insertId;
      } else if (action.action === 'update') {
        // Keys come from charmSchema, so they are known column names.
        const entries = Object.entries(fields);
        await connection.execute(`UPDATE charms SET ${entries.map(([key]) => `${key}=?`).join(',')} WHERE id=?`,
          [...entries.map(([key, value]) => charmValue(key, value)), action.id]);
      }
    }
    return planned;
  });
  const result = imports.summary(dryRun, actions.map(({ fields: _fields, ...action }) => action), errors);
  if (!dryRun && errors.length) {
    return res.status(422).json({ message: `Có ${errors.length} dòng lỗi nên chưa nhập dòng nào. Hãy sửa rồi thử lại.`, ...result });
  }
  if (!dryRun) await audit(req, 'charm.import', 'charm', null, { created: result.created, updated: result.updated });
  res.json(result);
}));

// Strings, chains and cases charms go on ("dây & phôi"), each with a real
// photo and the line along it where charms sit. Hidden rather than deleted,
// like charms, because past orders refer to them.
const point = z.tuple([z.number().min(0).max(1), z.number().min(0).max(1)]);
const baseSchema = z.object({
  kind: z.enum(Object.keys(studio.kinds)),
  name: z.string().trim().min(2).max(80),
  price: z.number().int().min(0).max(100000000),
  image_url: z.union([z.literal(''), imageUrl]).nullable().default(null),
  path: z.array(point).max(60).default([]),
  closed: z.boolean().default(false),
  // cluster: charms side by side in the middle; spread: evenly along it.
  layout: z.enum(['cluster', 'spread']).default('cluster'),
  charm_size: z.number().min(0.03).max(0.5).default(0.18),
  max_pieces: z.number().int().min(1).max(studio.PIECES_LIMIT).default(studio.MAX_PIECES),
  stock: z.number().int().min(0).max(1000000).nullable().default(null),
  sort_order: z.number().int().min(0).max(100000).default(0),
  is_active: z.boolean().default(true),
});
// A string customers can pick needs its photo and at least two points.
function checkBase(base) {
  if (!base.is_active) return;
  if (!base.image_url) throw httpError(400, 'Hãy thêm ảnh dây trước khi cho hiển thị.');
  if (base.path.length < 2) throw httpError(400, 'Hãy chạm ít nhất 2 điểm dọc theo dây để đánh dấu chỗ gắn charm.');
}
const baseRow = base => ({ ...base, image_url: base.image_url || null, path_json: JSON.stringify(base.path) });
const baseFields = ['kind', 'name', 'price', 'image_url', 'path_json', 'closed', 'layout', 'charm_size', 'max_pieces', 'stock', 'sort_order', 'is_active'];
async function baseById(id) {
  const [[base]] = await db.execute(`SELECT ${studio.baseColumns},
    (SELECT COALESCE(SUM(oi.quantity),0) FROM order_items oi JOIN orders o ON o.id=oi.order_id
      WHERE o.status<>'cancelled' AND JSON_EXTRACT(oi.design_json,'$.base_id')=b.id) AS used_in
    FROM studio_bases b WHERE b.id=?`, [id]);
  if (!base) throw httpError(404, 'Không tìm thấy dây.');
  return { ...studio.normalizeBase(base), used_in: Number(base.used_in) };
}
router.get('/studio-bases', route(async (_req, res) => {
  const [rows] = await db.execute(`SELECT ${studio.baseColumns} FROM studio_bases ORDER BY is_active DESC, kind, sort_order, id`);
  res.json({ data: rows.map(studio.normalizeBase), kinds: studio.kinds });
}));
router.get('/studio-bases/:id', route(async (req, res) => res.json(await baseById(idSchema.parse(req.params.id)))));
router.post('/studio-bases', route(async (req, res) => {
  const data = baseSchema.parse(req.body);
  checkBase(data);
  const row = baseRow(data);
  const [result] = await db.execute(`INSERT INTO studio_bases(${baseFields.join(',')}) VALUES (${baseFields.map(() => '?').join(',')})`,
    baseFields.map(key => row[key]));
  await audit(req, 'studio_base.create', 'studio_base', result.insertId, data);
  res.status(201).json(await baseById(result.insertId));
}));
router.patch('/studio-bases/:id', route(async (req, res) => {
  const id = idSchema.parse(req.params.id);
  const data = baseSchema.partial().strict().parse(req.body);
  const fields = Object.entries(data).filter(([, value]) => value !== undefined);
  if (!fields.length) throw httpError(400, 'Không có thay đổi nào.');
  await transaction(async connection => {
    const [[current]] = await connection.execute(`SELECT ${studio.baseColumns} FROM studio_bases WHERE id=? FOR UPDATE`, [id]);
    if (!current) throw httpError(404, 'Không tìm thấy dây.');
    const next = { ...studio.normalizeBase(current), ...data };
    checkBase(next);
    const row = baseRow(next);
    const changed = baseFields.filter(key => key === 'path_json' ? data.path !== undefined : data[key] !== undefined);
    // Keys come from baseFields, so they are known column names.
    await connection.execute(`UPDATE studio_bases SET ${changed.map(key => `${key}=?`).join(',')} WHERE id=?`,
      [...changed.map(key => row[key]), id]);
  });
  await audit(req, 'studio_base.update', 'studio_base', id, data);
  res.json(await baseById(id));
}));

// Vouchers
const couponBase = z.object({
  code: z.string().trim().toUpperCase().regex(/^[A-Z0-9_-]{3,50}$/, 'Mã chỉ gồm chữ, số, - hoặc _ (3–50 ký tự).'),
  discount_type: z.enum(['percent', 'amount']),
  discount_value: z.number().int().positive().max(999999999),
  min_order: z.number().int().min(0).max(999999999999).default(0),
  max_discount: z.number().int().positive().max(999999999).nullable().default(null),
  max_uses: z.number().int().positive().max(10000000).nullable().default(null),
  expires_at: z.string().datetime({ offset: true }).nullable().default(null),
  is_active: z.boolean().default(true),
});
const percentLimit = data => data.discount_type !== 'percent' || data.discount_value === undefined || data.discount_value <= 100;
const couponSchema = couponBase.refine(percentLimit, 'Giảm theo phần trăm tối đa 100%.');
const couponPatch = couponBase.partial().refine(percentLimit, 'Giảm theo phần trăm tối đa 100%.');
const toDate = value => (value ? new Date(value) : null);
router.get('/coupons', route(async (_req, res) => {
  const [data] = await db.execute(`SELECT c.id,c.code,c.discount_type,c.discount_value,c.min_order,c.max_discount,c.max_uses,c.expires_at,c.is_active,
    (SELECT COUNT(*) FROM coupon_uses cu JOIN orders o ON o.id=cu.order_id WHERE cu.coupon_id=c.id AND o.status<>'cancelled') AS used
    FROM coupons c ORDER BY c.id DESC`);
  res.json({ data: data.map(row => ({ ...row, is_active: Boolean(row.is_active), used: Number(row.used) })) });
}));
router.post('/coupons', route(async (req, res) => {
  const data = couponSchema.parse(req.body);
  const [result] = await db.execute(`INSERT INTO coupons(code,discount_type,discount_value,min_order,max_discount,max_uses,expires_at,is_active)
    VALUES (?,?,?,?,?,?,?,?)`, [data.code, data.discount_type, data.discount_value, data.min_order, data.max_discount, data.max_uses, toDate(data.expires_at), data.is_active])
    .catch(error => duplicate(error, 'Mã voucher đã tồn tại.'));
  await audit(req, 'coupon.create', 'coupon', result.insertId, data);
  res.status(201).json({ id: result.insertId, ...data });
}));
router.patch('/coupons/:id', route(async (req, res) => {
  const id = idSchema.parse(req.params.id);
  const data = couponPatch.parse(req.body);
  const [[current]] = await db.execute('SELECT discount_type,discount_value FROM coupons WHERE id=?', [id]);
  if (!current) throw httpError(404, 'Không tìm thấy voucher.');
  if ((data.discount_type ?? current.discount_type) === 'percent' && Number(data.discount_value ?? current.discount_value) > 100) {
    throw httpError(400, 'Giảm theo phần trăm tối đa 100%.');
  }
  const fields = Object.entries(data).filter(([, value]) => value !== undefined);
  if (!fields.length) throw httpError(400, 'Không có thay đổi nào.');
  await db.execute(`UPDATE coupons SET ${fields.map(([key]) => `${key}=?`).join(',')} WHERE id=?`,
    [...fields.map(([key, value]) => (key === 'expires_at' ? toDate(value) : value)), id]).catch(error => duplicate(error, 'Mã voucher đã tồn tại.'));
  await audit(req, 'coupon.update', 'coupon', id, data);
  res.json({ success: true });
}));

// Customers
router.get('/users', route(async (req, res) => {
  const { page, search } = pageSchema.parse(req.query);
  const like = contains(search);
  const [data] = await db.execute(`SELECT u.id,u.name,u.email,u.phone,u.role,u.is_locked,u.deleted_at,u.created_at,
    (SELECT COUNT(*) FROM orders o WHERE o.user_id=u.id) AS order_count,
    (SELECT COALESCE(SUM(o.total_amount),0) FROM orders o WHERE o.user_id=u.id AND o.payment_status='paid') AS total_spent
    FROM users u WHERE (?='' OR u.name LIKE ? OR u.email LIKE ? OR u.phone LIKE ?) ORDER BY u.id DESC LIMIT 21 OFFSET ?`,
  [search, like, like, like, (page - 1) * 20]);
  res.json({ data: data.slice(0, 20).map(row => ({ ...row, is_locked: Boolean(row.is_locked), is_deleted: Boolean(row.deleted_at), order_count: Number(row.order_count), total_spent: Number(row.total_spent) })), has_more: data.length > 20 });
}));
router.patch('/users/:id', route(async (req, res) => {
  const id = idSchema.parse(req.params.id);
  const data = z.object({ role: z.enum(['customer', 'admin']).optional(), is_locked: z.boolean().optional() }).parse(req.body);
  if (id === req.user.id) throw httpError(409, 'Bạn không thể đổi quyền hoặc khóa chính tài khoản của mình.');
  const fields = Object.entries(data).filter(([, value]) => value !== undefined);
  if (!fields.length) throw httpError(400, 'Không có thay đổi nào.');
  const [[target]] = await db.execute('SELECT deleted_at FROM users WHERE id=?', [id]);
  if (!target) throw httpError(404, 'Không tìm thấy người dùng.');
  if (target.deleted_at) throw httpError(409, 'Khách đã xóa tài khoản này, không thể thay đổi.');
  await db.execute(`UPDATE users SET ${fields.map(([key]) => `${key}=?`).join(',')} WHERE id=?`, [...fields.map(([, value]) => value), id]);
  await audit(req, 'user.update', 'user', id, data);
  res.json({ success: true });
}));

// Review moderation
router.get('/reviews', route(async (req, res) => {
  const { page } = pageSchema.parse(req.query);
  const [data] = await db.execute(`SELECT r.id,r.rating,r.comment,r.created_at,u.name AS user_name,u.email,p.id AS product_id,p.name AS product_name
    FROM reviews r JOIN users u ON u.id=r.user_id JOIN products p ON p.id=r.product_id ORDER BY r.id DESC LIMIT 21 OFFSET ?`, [(page - 1) * 20]);
  res.json({ data: data.slice(0, 20), has_more: data.length > 20 });
}));
router.delete('/reviews/:id', route(async (req, res) => {
  const id = idSchema.parse(req.params.id);
  const [result] = await db.execute('DELETE FROM reviews WHERE id=?', [id]);
  if (!result.affectedRows) throw httpError(404, 'Không tìm thấy đánh giá.');
  await audit(req, 'review.delete', 'review', id);
  res.json({ success: true });
}));

module.exports = router;
