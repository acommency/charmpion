require('dotenv').config();
const { getClient } = require('../services/payments');
const db = require('../config/db');
(async () => {
  const url = new URL('/api/v1/payments/payos/webhook', process.env.PUBLIC_BASE_URL).href;
  await getClient().webhooks.confirm(url);
  console.log(`Webhook đã được đăng ký: ${url}`);
})().catch(error => { console.error(error.message); process.exitCode=1; }).finally(()=>db.end());
