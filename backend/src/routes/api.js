const router = require('express').Router();
const bcrypt = require('bcrypt');
const { randomBytes } = require('node:crypto');
const jwt = require('jsonwebtoken');
const { z } = require('zod');
const db = require('../config/db');
const { auth, admin } = require('../middleware/auth');
const registerSchema = z.object({ name: z.string().min(2).max(100), email: z.string().email(), password: z.string().min(8) });
const loginSchema = z.object({ email: z.string().email(), password: z.string().min(1) });
const productSchema = z.object({ name: z.string().min(2), description: z.string().optional().default(''), price: z.number().positive(), image_url: z.string().url().optional().or(z.literal('')), stock: z.number().int().nonnegative().default(0), category_id: z.number().int().positive().optional().nullable() });
router.get('/health', (_req, res) => res.json({ status: 'ok', app: 'charmpion-api' }));
router.post('/auth/register', async (req, res, next) => { try { const data = registerSchema.parse(req.body); const [existing] = await db.execute('SELECT id FROM users WHERE email = ?', [data.email]); if (existing.length) return res.status(409).json({ message: 'Email đã được sử dụng.' }); const hash = await bcrypt.hash(data.password, 12); const [result] = await db.execute('INSERT INTO users (name,email,password_hash) VALUES (?,?,?)', [data.name, data.email, hash]); res.status(201).json({ token: jwt.sign({ id: result.insertId, role: 'customer' }, process.env.JWT_SECRET, { expiresIn: process.env.JWT_EXPIRES_IN || '7d' }), user: { id: result.insertId, name: data.name, email: data.email, role: 'customer' } }); } catch(e) { next(e); } });
router.post('/auth/login', async (req, res, next) => { try { const data = loginSchema.parse(req.body); const [rows] = await db.execute('SELECT id,name,email,password_hash,role FROM users WHERE email = ?', [data.email]); if (!rows.length || !(await bcrypt.compare(data.password, rows[0].password_hash))) return res.status(401).json({ message: 'Email hoặc mật khẩu không đúng.' }); const user = rows[0]; res.json({ token: jwt.sign({ id: user.id, role: user.role }, process.env.JWT_SECRET, { expiresIn: process.env.JWT_EXPIRES_IN || '7d' }), user: { id: user.id, name: user.name, email: user.email, role: user.role } }); } catch(e) { next(e); } });
router.get('/products', async (req, res, next) => { try { const search = `%${String(req.query.search || '').slice(0,100)}%`; const [rows] = await db.execute('SELECT p.id,p.name,p.slug,p.description,p.price,p.image_url,p.stock,c.name AS category FROM products p LEFT JOIN categories c ON c.id=p.category_id WHERE p.is_active=1 AND (? = "%%" OR p.name LIKE ? OR p.description LIKE ?) ORDER BY p.created_at DESC', [search, search, search]); res.json({ data: rows }); } catch(e) { next(e); } });
router.get('/categories', async (_req,res,next) => { try { const [data] = await db.execute('SELECT id,name,slug FROM categories WHERE is_active=1 ORDER BY sort_order'); res.json({ data }); } catch(e) { next(e); } });
router.post('/products', auth, admin, async(req,res,next) => { try { const p=productSchema.parse(req.body); const slug=p.name.toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g,'').replace(/[^a-z0-9]+/g,'-').replace(/(^-|-$)/g,'')+'-'+Date.now(); const [r]=await db.execute('INSERT INTO products (name,slug,description,price,image_url,stock,category_id) VALUES (?,?,?,?,?,?,?)',[p.name,slug,p.description,p.price,p.image_url||null,p.stock,p.category_id||null]); res.status(201).json({ id:r.insertId, ...p, slug }); } catch(e) { next(e); } });
const orderSchema = z.object({
  items: z.array(z.object({
    product_id: z.number().int().positive().safe(),
    quantity: z.number().int().positive().max(2147483647),
  })).min(1),
  shipping_name: z.string().trim().min(2).max(100),
  shipping_phone: z.string().trim().min(8).max(30),
  shipping_address: z.string().trim().min(5).max(2000),
  payment_method: z.enum(['cod', 'vietqr']),
});

router.post('/orders', auth, async (req, res, next) => {
  let connection;
  try {
    const order = orderSchema.parse(req.body);
    const quantities = new Map();
    for (const item of order.items) {
      quantities.set(item.product_id, (quantities.get(item.product_id) || 0) + item.quantity);
    }
    connection = await db.getConnection();
    await connection.beginTransaction();
    const items = [];
    let total = 0;
    for (const [productId, quantity] of [...quantities].sort(([a], [b]) => a - b)) {
      const [[product]] = await connection.execute(
        'SELECT price, stock FROM products WHERE id = ? AND is_active = 1 FOR UPDATE', [productId],
      );
      if (!product || product.stock < quantity) {
        throw Object.assign(new Error('Sản phẩm không đủ hàng.'), { status: 409 });
      }
      total += Number(product.price) * quantity;
      items.push({ productId, quantity, price: product.price });
    }
    if (total > 999999999999) {
      throw Object.assign(new Error('Tổng giá trị đơn hàng vượt giới hạn.'), { status: 400 });
    }
    const code = `CH${Date.now().toString(36).toUpperCase()}${randomBytes(4).toString('hex').toUpperCase()}`;
    const [result] = await connection.execute(`
      INSERT INTO orders (user_id,order_code,total_amount,payment_method,shipping_name,shipping_phone,shipping_address)
      VALUES (?,?,?,?,?,?,?)
    `, [req.user.id, code, total, order.payment_method, order.shipping_name, order.shipping_phone, order.shipping_address]);
    for (const item of items) {
      await connection.execute(
        'INSERT INTO order_items (order_id,product_id,quantity,unit_price) VALUES (?,?,?,?)',
        [result.insertId, item.productId, item.quantity, item.price],
      );
      await connection.execute('UPDATE products SET stock = stock - ? WHERE id = ?', [item.quantity, item.productId]);
    }
    await connection.commit();
    res.status(201).json({ id: result.insertId, order_code: code, total_amount: total, status: 'pending' });
  } catch (error) {
    if (connection) await connection.rollback();
    next(error);
  } finally {
    if (connection) connection.release();
  }
});

router.use('/admin', require('./admin'));
module.exports = router;
