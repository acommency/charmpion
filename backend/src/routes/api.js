const router = require('express').Router();
const db = require('../config/db');
const { auth } = require('../middleware/auth');
const { route, idSchema, httpError } = require('../lib/http');
const { authRouter, accountRouter } = require('./accounts');
const { customerRouter, paymentRouter } = require('./customer');
const payments = require('../services/payments');
router.get('/health', (_req, res) => res.json({ status: 'ok', app: 'charmpion-api' }));
router.get('/config', (_req, res) => res.json({ payments: { payos_enabled: payments.configured() }, google: { enabled: Boolean(process.env.GOOGLE_WEB_CLIENT_ID), web_client_id: process.env.GOOGLE_WEB_CLIENT_ID || null } }));
router.use('/auth', authRouter);
router.get('/products', route(async (req, res) => {
  const search = `%${String(req.query.search || '').slice(0,100)}%`;
  const [data] = await db.execute(`SELECT p.id,p.name,p.slug,p.description,p.price,p.image_url,p.stock,c.name AS category FROM products p LEFT JOIN categories c ON c.id=p.category_id WHERE p.is_active=1 AND (?='%%' OR p.name LIKE ? OR p.description LIKE ?) ORDER BY p.created_at DESC,p.id DESC`, [search,search,search]);
  res.json({ data });
}));
router.get('/products/:id', route(async (req, res) => {
  const id = idSchema.parse(req.params.id);
  const [[product]] = await db.execute(`SELECT p.id,p.name,p.slug,p.description,p.price,p.image_url,p.stock,c.name AS category FROM products p LEFT JOIN categories c ON c.id=p.category_id WHERE p.id=? AND p.is_active=1`, [id]);
  if (!product) throw httpError(404, 'Sản phẩm không còn được bán.');
  const [images] = await db.execute('SELECT image_url FROM product_images WHERE product_id=? ORDER BY sort_order,id', [id]);
  res.json({ ...product, images: [...new Set([product.image_url, ...images.map(image => image.image_url)].filter(Boolean))] });
}));
router.get('/categories', route(async (_req, res) => {
  const [data] = await db.execute('SELECT id,name,slug FROM categories WHERE is_active=1 ORDER BY sort_order');
  res.json({ data });
}));
router.use('/payments', paymentRouter);
router.use('/admin', require('./admin'));
router.use('/me', auth, accountRouter);
router.use('/', auth, customerRouter);
module.exports = router;
