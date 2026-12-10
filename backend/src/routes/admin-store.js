// Store settings for administrators: categories, banners, vouchers,
// customers and review moderation. Mounted behind auth + admin in admin.js.
const router = require('express').Router();
const { z } = require('zod');
const db = require('../config/db');
const { idSchema, route, httpError } = require('../lib/http');

const pageSchema = z.object({
  page: z.coerce.number().int().min(1).max(10000).default(1),
  search: z.string().trim().max(100).optional().default(''),
});
const httpUrl = z.string().trim().max(500).url().refine(value => /^https?:\/\//i.test(value), 'Đường dẫn ảnh phải bắt đầu bằng http(s).');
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
  image_url: httpUrl,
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
  const like = `%${search}%`;
  const [data] = await db.execute(`SELECT u.id,u.name,u.email,u.phone,u.role,u.is_locked,u.created_at,
    (SELECT COUNT(*) FROM orders o WHERE o.user_id=u.id) AS order_count,
    (SELECT COALESCE(SUM(o.total_amount),0) FROM orders o WHERE o.user_id=u.id AND o.payment_status='paid') AS total_spent
    FROM users u WHERE (?='' OR u.name LIKE ? OR u.email LIKE ? OR u.phone LIKE ?) ORDER BY u.id DESC LIMIT 21 OFFSET ?`,
  [search, like, like, like, (page - 1) * 20]);
  res.json({ data: data.slice(0, 20).map(row => ({ ...row, is_locked: Boolean(row.is_locked), order_count: Number(row.order_count), total_spent: Number(row.total_spent) })), has_more: data.length > 20 });
}));
router.patch('/users/:id', route(async (req, res) => {
  const id = idSchema.parse(req.params.id);
  const data = z.object({ role: z.enum(['customer', 'admin']).optional(), is_locked: z.boolean().optional() }).parse(req.body);
  if (id === req.user.id) throw httpError(409, 'Bạn không thể đổi quyền hoặc khóa chính tài khoản của mình.');
  const fields = Object.entries(data).filter(([, value]) => value !== undefined);
  if (!fields.length) throw httpError(400, 'Không có thay đổi nào.');
  const [result] = await db.execute(`UPDATE users SET ${fields.map(([key]) => `${key}=?`).join(',')} WHERE id=?`, [...fields.map(([, value]) => value), id]);
  if (!result.affectedRows) throw httpError(404, 'Không tìm thấy người dùng.');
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
