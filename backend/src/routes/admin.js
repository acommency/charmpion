const router = require('express').Router();
const { randomBytes } = require('node:crypto');
const { z } = require('zod');
const db = require('../config/db');
const { auth, admin } = require('../middleware/auth');
const payments = require('../services/payments');
const { notifyOrder } = require('../services/notifications');
const { imageUrl } = require('../services/uploads');
const { contains } = require('../lib/http');
const { restoreStock } = require('../services/commerce');
const studio = require('../services/studio');
const imports = require('../lib/import');

const productFields = `
  p.id, p.name, p.slug, p.description, p.price, p.image_url,
  p.stock, p.category_id, p.is_active, c.name AS category
`;
const productSchema = z.object({
  name: z.string().trim().min(2).max(180),
  description: z.string().trim().max(5000).default(''),
  price: z.number().int().min(1).max(999999999999),
  stock: z.number().int().min(0).max(2147483647).nullable(),
  category_id: z.number().int().positive().nullable().default(null),
  image_url: z.union([z.literal(''), imageUrl]).nullable().default(null),
  // Extra photos shown after the main image; saving replaces the whole list.
  images: z.array(imageUrl).max(8).optional(),
  is_active: z.boolean().default(true),
});
const LOW_STOCK = 5;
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

// "Today" and months follow the shop's clock (Vietnam, UTC+7, by default),
// whatever time zone the database or the admin's phone uses.
function shopCalendar(now = Date.now()) {
  const offset = Number(process.env.SHOP_UTC_OFFSET_MINUTES ?? 420) * 60000;
  const local = new Date(now + offset);
  const year = local.getUTCFullYear(), month = local.getUTCMonth();
  const key = date => `${date.getUTCFullYear()}-${String(date.getUTCMonth() + 1).padStart(2, '0')}`;
  const months = [];
  for (let back = 5; back >= 0; back--) {
    const start = new Date(Date.UTC(year, month - back, 1));
    months.push({ month: key(start), start: (start.getTime() - offset) / 1000 });
  }
  return {
    todayStart: (Date.UTC(year, month, local.getUTCDate()) - offset) / 1000,
    months,
    monthOf: seconds => key(new Date(seconds * 1000 + offset)),
  };
}

router.get('/dashboard', route(async (_req, res) => {
  const calendar = shopCalendar();
  const [[summary]] = await db.execute(`
    SELECT COUNT(*) AS orders, COUNT(CASE WHEN status = 'pending' THEN 1 END) AS pending,
      COUNT(CASE WHEN created_at >= FROM_UNIXTIME(?) THEN 1 END) AS today_orders,
      COALESCE(SUM(CASE WHEN payment_status = 'paid' AND status <> 'cancelled' THEN total_amount END), 0) AS revenue
    FROM orders
  `, [calendar.todayStart]);
  const [[customers]] = await db.query("SELECT COUNT(*) AS customers FROM users WHERE role = 'customer'");
  const [[inventory]] = await db.query(`
    SELECT COUNT(*) AS products, COUNT(CASE WHEN stock = 0 THEN 1 END) AS out_of_stock
    FROM products WHERE is_active = 1
  `);
  const [recent] = await db.query(`
    SELECT id, order_code, total_amount, status FROM orders ORDER BY id DESC LIMIT 8
  `);
  const [payments] = await db.execute(`
    SELECT UNIX_TIMESTAMP(confirmed_at) AS confirmed, amount
    FROM payments WHERE status = 'confirmed' AND confirmed_at >= FROM_UNIXTIME(?)
  `, [calendar.months[0].start]);
  // The last six months, oldest first, including months without revenue.
  const totals = new Map(calendar.months.map(({ month }) => [month, 0]));
  for (const payment of payments) {
    const month = calendar.monthOf(Number(payment.confirmed));
    if (totals.has(month)) totals.set(month, totals.get(month) + Number(payment.amount));
  }
  const monthly = [...totals].map(([month, revenue]) => ({ month, revenue }));
  const [lowStock] = await db.execute(`
    SELECT ${productFields}
    FROM products p LEFT JOIN categories c ON c.id = p.category_id
    WHERE p.is_active = 1 AND p.stock <= ? ORDER BY p.stock, p.id LIMIT 10
  `, [LOW_STOCK]);
  res.json({ summary: { ...summary, ...customers, ...inventory }, recent, monthly,
    low_stock: await withImages(db, lowStock), low_stock_threshold: LOW_STOCK });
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

async function withImages(executor, products) {
  if (!products.length) return products;
  const [rows] = await executor.query(
    'SELECT product_id, image_url FROM product_images WHERE product_id IN (?) ORDER BY sort_order, id',
    [products.map(product => product.id)],
  );
  return products.map(product => ({
    ...product,
    images: rows.filter(row => row.product_id === product.id).map(row => row.image_url),
  }));
}

async function saveImages(executor, productId, images) {
  await executor.execute('DELETE FROM product_images WHERE product_id = ?', [productId]);
  for (const [index, url] of images.entries()) {
    await executor.execute(
      'INSERT INTO product_images (product_id, image_url, sort_order) VALUES (?,?,?)', [productId, url, index],
    );
  }
}

async function productById(executor, id) {
  const [[product]] = await executor.execute(`
    SELECT ${productFields}
    FROM products p LEFT JOIN categories c ON c.id = p.category_id
    WHERE p.id = ?
  `, [id]);
  if (!product) throw httpError(404, 'Không tìm thấy sản phẩm.');
  return (await withImages(executor, [product]))[0];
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
  const query = contains(search);
  const [rows] = await db.execute(`
    SELECT ${productFields}
    FROM products p LEFT JOIN categories c ON c.id = p.category_id
    WHERE p.name LIKE ? OR c.name LIKE ?
    ORDER BY p.id DESC LIMIT 41 OFFSET ?
  `, [query, query, (page - 1) * 40]);
  res.json({ data: await withImages(db, rows.slice(0, 40)), has_more: rows.length > 40 });
}));

async function insertProduct(connection, product) {
  const [result] = await connection.execute(`
    INSERT INTO products (name,slug,description,price,image_url,stock,category_id,is_active)
    VALUES (?,?,?,?,?,?,?,?)
  `, [
    product.name, `${imports.slugify(product.name) || 'charm'}-${randomBytes(6).toString('hex')}`,
    product.description, product.price, product.image_url || null, product.stock,
    product.category_id, Number(product.is_active),
  ]);
  if (product.images) await saveImages(connection, result.insertId, product.images);
  return result.insertId;
}

router.post('/products', route(async (req, res) => {
  const product = productSchema.parse(req.body);
  await checkCategory(db, product.category_id);
  const created = await transaction(async connection =>
    productById(connection, await insertProduct(connection, product)));
  res.status(201).json(created);
}));

// Many products at once, from a spreadsheet; see /charms/import for the rules.
// Products are matched by Mã (id), otherwise by name. Danh mục is a category
// name; a name the shop does not have yet becomes a new category.
const productLabels = { id: 'Mã', name: 'Tên', description: 'Mô tả', price: 'Giá', stock: 'Tồn kho',
  category: 'Danh mục', image_url: 'Ảnh chính', images: 'Ảnh khác', is_active: 'Hiển thị' };
const productImportRow = productSchema.omit({ category_id: true }).partial().extend({
  id: z.number().int().positive().optional(),
  category: z.string().trim().max(100).optional(),
}).strict();
const newProductSchema = productSchema.omit({ category_id: true }).extend({ stock: productSchema.shape.stock.default(0) });

router.post('/products/import', route(async (req, res) => {
  const { rows, dry_run: dryRun } = imports.requestSchema.parse(req.body);
  const errors = [];
  const parsed = imports.parseRows(rows, productImportRow, productLabels, errors);
  const newCategories = new Map();
  const actions = await transaction(async connection => {
    const [existing] = await connection.query(
      'SELECT id,name,description,price,stock,image_url,category_id,is_active FROM products FOR UPDATE');
    const [photos] = await connection.query('SELECT product_id,image_url FROM product_images ORDER BY sort_order,id');
    for (const product of existing) {
      product.images = photos.filter(photo => photo.product_id === product.id).map(photo => photo.image_url);
    }
    const [categories] = await connection.query('SELECT id,name,slug,is_active FROM categories');
    const category = (line, value) => {
      if (value === '') return null;
      const slug = imports.slugify(value);
      const found = categories.find(item => imports.nameKey(item.name) === imports.nameKey(value))
        || categories.find(item => slug && item.slug === slug);
      if (found && !found.is_active) {
        errors.push({ line, message: `Danh mục "${found.name}" đang ẩn. Hãy bật lại danh mục hoặc chọn danh mục khác.` });
        return undefined;
      }
      if (found) return Number(found.id);
      if (!newCategories.has(slug || value)) newCategories.set(slug || value, { name: value, slug: slug || 'danh-muc' });
      return { pending: slug || value };
    };
    const planned = [];
    for (const row of imports.matchRows(parsed, existing, errors, 'sản phẩm')) {
      const { category: categoryName, ...fields } = row.fields;
      if (fields.image_url === '') fields.image_url = null;
      if (categoryName !== undefined) {
        const categoryId = category(row.line, categoryName);
        if (categoryId === undefined) continue;
        fields.category_id = categoryId;
      }
      if (!row.id) {
        const full = newProductSchema.safeParse(row.fields);
        if (!full.success) { errors.push({ line: row.line, message: imports.describe(full.error, productLabels) }); continue; }
        const data = full.data;
        planned.push({ line: row.line, action: 'create', name: data.name,
          fields: { ...data, image_url: data.image_url || null, category_id: fields.category_id ?? null } });
      } else {
        const changes = Object.entries(fields).filter(([key, value]) =>
          typeof value === 'object' && value?.pending ? true : !imports.same(row.current[key], value));
        planned.push({ line: row.line, action: changes.length ? 'update' : 'unchanged', id: row.id,
          name: fields.name ?? row.current.name, fields: Object.fromEntries(changes) });
      }
    }
    if (dryRun || errors.length) return planned;
    const createdCategories = new Map();
    for (const [key, item] of newCategories) {
      const [result] = await connection.execute('INSERT INTO categories(name,slug,sort_order,is_active) VALUES (?,?,0,1)',
        [item.name, item.slug]);
      createdCategories.set(key, result.insertId);
    }
    for (const action of planned) {
      const { images, ...fields } = action.fields;
      if (fields.category_id?.pending) fields.category_id = createdCategories.get(fields.category_id.pending);
      if (action.action === 'create') {
        action.id = await insertProduct(connection, { ...fields, images });
      } else if (action.action === 'update') {
        if (images) await saveImages(connection, action.id, images);
        if ('is_active' in fields) fields.is_active = Number(fields.is_active);
        // Keys come from productSchema, so they are known column names.
        const entries = Object.entries(fields);
        if (entries.length) {
          await connection.execute(`UPDATE products SET ${entries.map(([key]) => `${key} = ?`).join(', ')} WHERE id = ?`,
            [...entries.map(([, value]) => value), action.id]);
        }
      }
    }
    return planned;
  });
  const result = {
    ...imports.summary(dryRun, actions.map(({ fields: _fields, ...action }) => action), errors),
    new_categories: [...newCategories.values()].map(item => item.name),
  };
  if (!dryRun && errors.length) {
    return res.status(422).json({ message: `Có ${errors.length} dòng lỗi nên chưa nhập dòng nào. Hãy sửa rồi thử lại.`, ...result });
  }
  if (!dryRun) {
    await db.execute('INSERT INTO admin_audit_logs(admin_id,action,entity,entity_id,details) VALUES (?,?,?,?,?)',
      [req.user.id, 'product.import', 'product', null, JSON.stringify({ created: result.created, updated: result.updated })]);
  }
  res.json(result);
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
    const { images, ...fields } = patch;
    if (fields.image_url === '') fields.image_url = null;
    if ('is_active' in fields) fields.is_active = Number(fields.is_active);
    if (images) await saveImages(connection, id, images);
    // Keys are limited to the columns defined in productSchema.
    const columns = Object.keys(fields);
    if (columns.length) {
      await connection.execute(
        `UPDATE products SET ${columns.map(column => `${column} = ?`).join(', ')} WHERE id = ?`,
        [...Object.values(fields), id],
      );
    }
    return productById(connection, id);
  });
  res.json(product);
}));

router.get('/orders', route(async (req, res) => {
  const { page, status, search } = z.object({
    page: z.coerce.number().int().min(1).max(100000).default(1),
    status: statuses.optional(),
    search: z.string().trim().max(100).default(''),
  }).parse(req.query);
  const where = [], params = [];
  if (status) { where.push('o.status = ?'); params.push(status); }
  if (search) {
    // Order code, recipient name or phone, or the customer's account email.
    const like = contains(search);
    where.push('(o.order_code LIKE ? OR o.shipping_name LIKE ? OR o.shipping_phone LIKE ? OR u.email LIKE ?)');
    params.push(like, like, like, like);
  }
  const [rows] = await db.execute(`
    SELECT o.id, o.order_code, o.shipping_name, o.shipping_phone, o.total_amount, o.status,
      o.payment_method, o.payment_status, o.created_at,
      (SELECT SUM(quantity) FROM order_items WHERE order_id = o.id) AS item_count
    FROM orders o JOIN users u ON u.id = o.user_id
    ${where.length ? `WHERE ${where.join(' AND ')}` : ''}
    ORDER BY o.id DESC LIMIT 41 OFFSET ?
  `, [...params, (page - 1) * 40]);
  res.json({ data: rows.slice(0, 40), has_more: rows.length > 40 });
}));

router.get('/orders/:id', route(async (req, res) => {
  const id = idSchema.parse(req.params.id);
  const [[order]] = await db.execute(`
    SELECT o.id, o.order_code, o.shipping_name, o.shipping_phone, o.shipping_address,
      o.total_amount, o.subtotal_amount, o.discount_amount, o.shipping_fee, o.coupon_code, o.status,
      o.payment_method, o.payment_status, o.created_at, u.name AS customer_name, u.email AS customer_email
    FROM orders o JOIN users u ON u.id = o.user_id WHERE o.id = ?
  `, [id]);
  if (!order) throw httpError(404, 'Không tìm thấy đơn hàng.');
  const [items] = await db.execute(`
    SELECT oi.product_id, COALESCE(oi.product_name, p.name) AS name, oi.quantity, oi.unit_price,
      p.image_url, oi.design_json AS design
    FROM order_items oi LEFT JOIN products p ON p.id = oi.product_id
    WHERE oi.order_id = ? ORDER BY oi.id
  `, [id]);
  // The workshop needs to see each charm of a Charm Studio design.
  await studio.attachCharmDetails(db, items);
  const [history] = await db.execute(`
    SELECT h.status, h.note, h.created_at, u.name AS changed_by
    FROM order_status_history h LEFT JOIN users u ON u.id = h.changed_by
    WHERE h.order_id = ? ORDER BY h.id DESC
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
      await restoreStock(connection, id);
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
module.exports.shopCalendar = shopCalendar;
