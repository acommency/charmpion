const router = require('express').Router();
const db = require('../config/db');
const { auth } = require('../middleware/auth');
const { route, idSchema, httpError } = require('../lib/http');
const { authRouter, accountRouter } = require('./accounts');
const { customerRouter, paymentRouter } = require('./customer');
const payments = require('../services/payments');
const settings = require('../services/settings');
const { publicShopRouter, memberShopRouter } = require('./shop');
router.get('/health', (_req, res) => res.json({ status: 'ok', app: 'charmpion-api' }));
router.get('/config', route(async (_req, res) => res.json({
  payments: { payos_enabled: payments.configured() },
  google: { enabled: Boolean(process.env.GOOGLE_WEB_CLIENT_ID), web_client_id: process.env.GOOGLE_WEB_CLIENT_ID || null },
  shipping: await settings.shipping(),
})));
router.use('/auth', authRouter);
router.use(publicShopRouter);
router.get('/categories', route(async (_req, res) => {
  const [data] = await db.execute('SELECT id,name,slug FROM categories WHERE is_active=1 ORDER BY sort_order');
  res.json({ data });
}));
router.use('/payments', paymentRouter);
router.use('/admin', require('./admin'));
router.use('/me', auth, accountRouter);
router.use('/', auth, memberShopRouter, customerRouter);
module.exports = router;
