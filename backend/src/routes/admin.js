const router = require('express').Router();
const { randomBytes } = require('node:crypto');
const { z } = require('zod');
const db = require('../config/db');
const { auth, admin } = require('../middleware/auth');
const payments = require('../services/payments');
const { notifyOrder } = require('../services/notifications');

const productFields = `
  p.id, p.name, p.slug, p.description, p.price, p.image_url,
  p.stock, p.category_id, p.is_active, c.name AS category
`;
const productSchema = z.object({
  name: z.string().trim().min(2).max(180),
  description: z.string().trim().max(5000).default(''),
  price: z.number().int().min(1).max(999999999999),
  stock: z.number().int().min(0).max(2147483647),
  category_id: z.number().int().positive().nullable().default(null),
  image_url: z.union([
    z.literal(''),
    z.string().max(500).url().refine(value => /^https?:\/\//i.test(value)),
  ]).nullable().default(null),
  is_active: z.boolean().default(true),
});
const idSchema = z.coerce.number().int().positive().safe();
const transitions = {
  pending: ['confirmed', 'cancelled'],
  confirmed: ['packing', 'cancelled'],
  packing: ['shipping', 'cancelled'],
  shipping: ['completed'],
  completed: [],
  cancelled: [],
};
const statuses = z.enum(['pending', 'confirmed', 'packing', 'shipping', 'completed', 'cancelled']);

router.use(auth, admin);

function route(handler) {
  return (req, res, next) => handler(req, res).catch(next);
}

router.get('/dashboard', route(async (_req, res) => {
  const [[summary]] = await db.query(`
    SELECT COUNT(*) AS orders, COUNT(CASE WHEN status = 'pending' THEN 1 END) AS pending,
      COALESCE(SUM(CASE WHEN payment_status = 'paid' AND status <> 'cancelled' THEN total_amount END), 0) AS revenue
    FROM orders
  `);
  const [[customers]] = await db.query("SELECT COUNT(*) AS customers FROM users WHERE role = 'customer'");
  const [[inventory]] = await db.query(`
    SELECT COUNT(*) AS products, COUNT(CASE WHEN stock = 0 THEN 1 END) AS out_of_stock
    FROM products WHERE is_active = 1
  `);
  const [recent] = await db.query(`
    SELECT id, order_code, total_amount, status FROM orders ORDER BY id DESC LIMIT 8
  `);
  const [monthly] = await db.query(`
    SELECT DATE_FORMAT(confirmed_at, '%Y-%m') AS month, SUM(amount) AS revenue
    FROM payments WHERE status = 'confirmed' AND confirmed_at >= DATE_SUB(CURRENT_DATE, INTERVAL 6 MONTH)
    GROUP BY month ORDER BY month
  `);
  res.json({ summary: { ...summary, ...customers, ...inventory }, recent, monthly });
}));

function httpError(status, message) {
  return Object.assign(new Error(message), { status });
}

async function transaction(work) {
  const connection = await db.getConnection();
  try {
    await connection.beginTransaction();
    const result = await work(connection);
    await connection.commit();
    return result;
  } catch (error) {
    await connection.rollback();
    throw error;
  } finally {
    connection.release();
  }
}

async function productById(executor, id) {
  const [[product]] = await executor.execute(`
    SELECT ${productFields}
    FROM products p LEFT JOIN categories c ON c.id = p.category_id
    WHERE p.id = ?
  `, [id]);
  if (!product) throw httpError(404, 'Không tìm thấy sản phẩm.');
  return product;
}

async function checkCategory(executor, categoryId, currentCategoryId) {
  if (categoryId === null || categoryId === currentCategoryId) return;
  const [[category]] = await executor.execute(
    'SELECT id FROM categories WHERE id = ? AND is_active = 1', [categoryId],
  );
  if (!category) throw httpError(400, 'Danh mục này không còn sử dụng.');
}

router.get('/products', route(async (req, res) => {
  const { page, search } = z.object({
    page: z.coerce.number().int().min(1).max(100000).default(1),
    search: z.string().trim().max(100).default(''),
  }).parse(req.query);
  const query = `%${search}%`;
  const [rows] = await db.execute(`
    SELECT ${productFields}
    FROM products p LEFT JOIN categories c ON c.id = p.category_id
    WHERE p.name LIKE ? OR c.name LIKE ?
    ORDER BY p.id DESC LIMIT 41 OFFSET ?
  `, [query, query, (page - 1) * 40]);
  res.json({ data: rows.slice(0, 40), has_more: rows.length > 40 });
}));

router.post('/products', route(async (req, res) => {
  const product = productSchema.parse(req.body);
  await checkCategory(db, product.category_id);
  const slug = product.name.toLowerCase().normalize('NFD').replace(/\p{M}/gu, '')
    .replace(/đ/g, 'd').replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '');
  const [result] = await db.execute(`
    INSERT INTO products (name,slug,description,price,image_url,stock,category_id,is_active)
    VALUES (?,?,?,?,?,?,?,?)
  `, [
    product.name, `${slug || 'charm'}-${randomBytes(6).toString('hex')}`,
    product.description, product.price, product.image_url || null, product.stock,
    product.category_id, Number(product.is_active),
  ]);
  res.status(201).json(await productById(db, result.insertId));
}));

router.patch('/products/:id', route(async (req, res) => {
  const id = idSchema.parse(req.params.id);
  const patch = productSchema.partial().strict().refine(
    value => Object.keys(value).length > 0, 'Cần cung cấp ít nhất một trường.',
  ).parse(req.body);
  const product = await transaction(async connection => {
    const [[current]] = await connection.execute(
      'SELECT category_id FROM products WHERE id = ? FOR UPDATE', [id],
    );
    if (!current) throw httpError(404, 'Không tìm thấy sản phẩm.');
    if ('category_id' in patch) await checkCategory(connection, patch.category_id, current.category_id);
    if (patch.image_url === '') patch.image_url = null;
    if ('is_active' in patch) patch.is_active = Number(patch.is_active);
    // Keys are limited to the columns defined in productSchema.
    const columns = Object.keys(patch);
    await connection.execute(
      `UPDATE products SET ${columns.map(column => `${column} = ?`).join(', ')} WHERE id = ?`,
      [...Object.values(patch), id],
    );
    return productById(connection, id);
  });
  res.json(product);
}));

router.get('/orders', route(async (req, res) => {
  const { page, status } = z.object({
    page: z.coerce.number().int().min(1).max(100000).default(1),
    status: statuses.optional(),
  }).parse(req.query);
  const [rows] = await db.execute(`
    SELECT id, order_code, shipping_name, total_amount, status,
      payment_method, payment_status, created_at
    FROM orders ${status ? 'WHERE status = ?' : ''}
    ORDER BY id DESC LIMIT 41 OFFSET ?
  `, [...(status ? [status] : []), (page - 1) * 40]);
  res.json({ data: rows.slice(0, 40), has_more: rows.length > 40 });
}));

router.get('/orders/:id', route(async (req, res) => {
  const id = idSchema.parse(req.params.id);
  const [[order]] = await db.execute(`
    SELECT id, order_code, shipping_name, shipping_phone, shipping_address,
      total_amount, subtotal_amount, discount_amount, coupon_code, status, payment_method, payment_status, created_at
    FROM orders WHERE id = ?
  `, [id]);
  if (!order) throw httpError(404, 'Không tìm thấy đơn hàng.');
  const [items] = await db.execute(`
    SELECT COALESCE(oi.product_name, p.name) AS name, oi.quantity, oi.unit_price, oi.design_json AS design
    FROM order_items oi LEFT JOIN products p ON p.id = oi.product_id
    WHERE oi.order_id = ? ORDER BY oi.id
  `, [id]);
  const [history] = await db.execute(`
    SELECT status, note, created_at FROM order_status_history
    WHERE order_id = ? ORDER BY id DESC
  `, [id]);
  const [[shipment]] = await db.execute('SELECT carrier,tracking_code FROM shipments WHERE order_id=? ORDER BY id DESC LIMIT 1', [id]);
  res.json({
    ...order, items, history, shipment: shipment || null,
    next_statuses: transitions[order.status].filter(status =>
      !(status === 'cancelled' && order.payment_status === 'paid') &&
      !(status === 'shipping' && order.payment_method === 'vietqr' && order.payment_status !== 'paid'),
    ),
    can_confirm_payment: order.payment_method === 'cod' && order.payment_status === 'unpaid' &&
      order.status !== 'cancelled' &&
      (order.payment_method === 'vietqr' || ['shipping', 'completed'].includes(order.status)),
  });
}));

router.patch('/orders/:id/status', route(async (req, res) => {
  const id = idSchema.parse(req.params.id);
  const { status } = z.object({ status: statuses }).parse(req.body);
  if (status === 'cancelled') {
    const [[current]] = await db.execute('SELECT payment_method,payment_status,status FROM orders WHERE id=?', [id]);
    // Close the payOS link first so the customer cannot pay a cancelled order.
    if (current?.payment_method === 'vietqr' && current.payment_status === 'unpaid' && current.status !== 'cancelled') {
      await payments.cancelPayment(id);
    }
  }
  await transaction(async connection => {
    const [[order]] = await connection.execute(
      'SELECT status, payment_method, payment_status FROM orders WHERE id = ? FOR UPDATE', [id],
    );
    if (!order) throw httpError(404, 'Không tìm thấy đơn hàng.');
    if (order.status === status) return;
    if (!transitions[order.status].includes(status)) {
      throw httpError(409, 'Đơn hàng đã thay đổi trạng thái. Hãy tải lại.');
    }
    if (status === 'shipping' && order.payment_method === 'vietqr' && order.payment_status !== 'paid') {
      throw httpError(409, 'Hãy xác nhận chuyển khoản trước khi giao hàng.');
    }
    if (status === 'cancelled') {
      if (order.payment_status === 'paid') {
        throw httpError(409, 'Đơn đã thanh toán cần được xử lý hoàn tiền trước.');
      }
      const [items] = await connection.execute(`
        SELECT product_id, SUM(quantity) AS quantity FROM order_items
        WHERE order_id = ? GROUP BY product_id ORDER BY product_id
      `, [id]);
      for (const item of items) {
        if (!item.product_id) continue;
        await connection.execute('UPDATE products SET stock = stock + ? WHERE id = ?', [item.quantity, item.product_id]);
      }
    }
    await connection.execute('UPDATE orders SET status = ? WHERE id = ?', [status, id]);
    await connection.execute(
      'INSERT INTO order_status_history (order_id,status,changed_by) VALUES (?,?,?)',
      [id, status, req.user.id],
    );
    await notifyOrder(connection, id, { status });
  });
  res.json({ status });
}));

router.post('/orders/:id/confirm-payment', route(async (req, res) => {
  const id = idSchema.parse(req.params.id);
  await transaction(async connection => {
    const [[order]] = await connection.execute(`
      SELECT status, payment_method, payment_status, total_amount
      FROM orders WHERE id = ? FOR UPDATE
    `, [id]);
    if (!order) throw httpError(404, 'Không tìm thấy đơn hàng.');
    if (order.payment_status === 'paid') return;
    if (order.payment_method === 'vietqr') throw httpError(409, 'Thanh toán QR được xác nhận tự động từ payOS.');
    if (order.status === 'cancelled' || order.payment_status !== 'unpaid' ||
        (order.payment_method === 'cod' && !['shipping', 'completed'].includes(order.status))) {
      throw httpError(409, 'Đơn này chưa thể xác nhận thanh toán.');
    }
    await connection.execute('UPDATE orders SET payment_status = ? WHERE id = ?', ['paid', id]);
    await connection.execute(`
      INSERT INTO payments (order_id, method, amount, status, confirmed_by, confirmed_at)
      VALUES (?,?,?,'confirmed',?,NOW())
    `, [id, order.payment_method, order.total_amount, req.user.id]);
    await notifyOrder(connection, id, { title: 'Đã xác nhận thanh toán', body: 'Cửa hàng đã nhận đủ tiền cho đơn hàng của bạn.' });
  });
  res.json({ payment_status: 'paid' });
}));

router.post('/orders/:id/shipment', route(async (req, res) => {
  const id = idSchema.parse(req.params.id);
  const data = z.object({ carrier: z.string().trim().min(2).max(80), tracking_code: z.string().trim().min(2).max(100) }).parse(req.body);
  await transaction(async connection => {
    const [[order]] = await connection.execute('SELECT status FROM orders WHERE id=? FOR UPDATE', [id]);
    if (!order) throw httpError(404, 'Không tìm thấy đơn hàng.');
    if (!['packing','shipping'].includes(order.status)) throw httpError(409, 'Chỉ cập nhật vận đơn khi đang đóng gói hoặc giao hàng.');
    const [[existing]] = await connection.execute('SELECT id FROM shipments WHERE order_id=? ORDER BY id DESC LIMIT 1', [id]);
    if (existing) await connection.execute('UPDATE shipments SET carrier=?,tracking_code=? WHERE id=?', [data.carrier,data.tracking_code,existing.id]);
    else await connection.execute('INSERT INTO shipments(order_id,carrier,tracking_code,shipped_at) VALUES (?,?,?,NOW())', [id,data.carrier,data.tracking_code]);
    await connection.execute('INSERT INTO order_status_history(order_id,status,note,changed_by) VALUES (?,?,?,?)', [id,order.status,`Vận chuyển: ${data.carrier}. Mã vận đơn: ${data.tracking_code}`,req.user.id]);
    await notifyOrder(connection, id, { title: 'Đã có mã vận đơn', body: `${data.carrier} · ${data.tracking_code}` });
  });
  res.json({ success: true });
}));

router.use(require('./admin-store'));

module.exports = router;
