require('dotenv').config();
const fs = require('node:fs');
const path = require('node:path');
const { randomUUID } = require('node:crypto');
const mysql = require('mysql2/promise');
const request = require('supertest');

const database = `charmpion_test_${process.pid}`;
process.env.DB_NAME = database;
process.env.PAYOS_CLIENT_ID = 'test-client';
process.env.PAYOS_API_KEY = 'test-key';
process.env.PAYOS_CHECKSUM_KEY = 'test-checksum-only-not-live';
process.env.PUBLIC_BASE_URL = 'https://charmpion.test';
process.env.JWT_SECRET = 'test-jwt-not-live';
// Keep dotenv in app.js from reloading a real Google client ID from the local .env.
process.env.GOOGLE_WEB_CLIENT_ID = '';
const app = require('../src/app');
const db = require('../src/config/db');
const migrate = require('../src/scripts/migrate');
const payments = require('../src/services/payments');
let root, token, otherToken, userId, customerOrder, qrOrder, payos, remote;
const body = { items: [{ product_id: 1, quantity: 2 }], shipping_name: 'Khách kiểm thử', shipping_phone: '0901234567', shipping_address: '12 Đường kiểm thử, TP HCM', payment_method: 'cod' };
const headers = () => ({ Authorization: `Bearer ${token}` });
function create(data = {}, key = randomUUID()) {
  return request(app).post('/api/v1/orders').set(headers()).set('Idempotency-Key', key).send({ ...body, ...data });
}

beforeAll(async () => {
  root = await mysql.createConnection({ host: process.env.DB_HOST, port: Number(process.env.DB_PORT), user: process.env.DB_USER, password: process.env.DB_PASSWORD, allowPublicKeyRetrieval: true, multipleStatements: true });
  const schema = fs.readFileSync(path.join(__dirname, '../sql/schema.sql'), 'utf8')
    .replace('CREATE DATABASE IF NOT EXISTS charmpion', `CREATE DATABASE IF NOT EXISTS ${database}`)
    .replace('USE charmpion;', `USE ${database};`);
  await root.query(schema);
  await migrate();
  await migrate(); // Existing installations must also be safe to restart.
  await db.query('UPDATE products SET stock=1000');
  const a = await request(app).post('/api/v1/auth/register').send({ name:'Khách A', email:'customer-a@charmpion.test', password:'TestPassword123' }).expect(201);
  token = a.body.token; userId = a.body.user.id;
  const b = await request(app).post('/api/v1/auth/register').send({ name:'Khách B', email:'customer-b@charmpion.test', password:'TestPassword123' }).expect(201);
  otherToken = b.body.token;
  payos = payments.getClient();
  jest.spyOn(payos.paymentRequests, 'create').mockImplementation(async data => ({ ...data, paymentLinkId:'test-link', checkoutUrl:'https://pay.payos.vn/web/test-link', qrCode:'test-qr', status:'PENDING' }));
  jest.spyOn(payos.paymentRequests, 'get').mockImplementation(async () => remote);
  jest.spyOn(payos.paymentRequests, 'cancel').mockResolvedValue({ status:'CANCELLED', amountPaid:0 });
}, 30000);
afterAll(async () => {
  jest.restoreAllMocks();
  await db.end();
  if (root && /^charmpion_test_\d+$/.test(database)) { await root.query(`DROP DATABASE IF EXISTS ${database}`); await root.end(); }
});

test('product details expose descriptions and an image gallery', async () => {
  const response = await request(app).get('/api/v1/products/1').expect(200);
  expect(response.body.description).toContain('Charm');
  expect(response.body.images.length).toBeGreaterThan(0);
});
test('profile updates never allow privilege changes', async () => {
  await request(app).patch('/api/v1/me').set(headers()).send({ name:'Tên mới', phone:'0901234567', role:'admin' }).expect(400);
  const response = await request(app).patch('/api/v1/me').set(headers()).send({ name:'Tên mới', phone:'0901234567' }).expect(200);
  expect(response.body.role).toBe('customer'); expect(response.body.password_hash).toBeUndefined();
});
test('addresses are private and have one default, including after deleting it', async () => {
  const first = await request(app).post('/api/v1/me/addresses').set(headers()).send({ recipient:'Khách A', phone:'0901234567', address:'12 Địa chỉ thứ nhất' }).expect(201);
  const second = await request(app).post('/api/v1/me/addresses').set(headers()).send({ recipient:'Khách A', phone:'0901234567', address:'34 Địa chỉ thứ hai', is_default:true }).expect(201);
  let response = await request(app).get('/api/v1/me/addresses').set(headers()).expect(200);
  expect(response.body.data.filter(a => a.is_default)).toHaveLength(1);
  expect(response.body.data[0].id).toBe(second.body.id);
  await request(app).delete(`/api/v1/me/addresses/${first.body.id}`).set('Authorization',`Bearer ${otherToken}`).expect(404);
  await request(app).delete(`/api/v1/me/addresses/${second.body.id}`).set(headers()).expect(200);
  response = await request(app).get('/api/v1/me/addresses').set(headers());
  expect(response.body.data[0].is_default).toBe(true);
});
test('quotes calculate real prices, consolidate quantities and apply voucher rules', async () => {
  const response = await request(app).post('/api/v1/checkout/quote').set(headers()).send({ items:[{product_id:1,quantity:1,price:1},{product_id:1,quantity:1}],coupon_code:'welcome10' }).expect(200);
  expect(response.body.subtotal_amount).toBe(178000);
  expect(response.body.discount_amount).toBe(17800);
  expect(response.body.total_amount).toBe(160200);
  await request(app).post('/api/v1/checkout/quote').set(headers()).send({items:[{product_id:1,quantity:1}],coupon_code:'WELCOME10'}).expect(400);
  await request(app).post('/api/v1/checkout/quote').set(headers()).send({items:body.items,coupon_code:'UNKNOWN'}).expect(400);
});
test('creating an order twice with the same key only reserves stock once', async () => {
  const key=randomUUID();
  const responses = await Promise.all([create({coupon_code:'WELCOME10'},key),create({coupon_code:'WELCOME10'},key)]);
  expect(responses.map(r=>r.status).sort()).toEqual([200,201]);
  expect(responses[0].body.id).toBe(responses[1].body.id);
  customerOrder=responses[0].body;
  const [[product]]=await db.query('SELECT stock FROM products WHERE id=1'); expect(product.stock).toBe(998);
  await create({coupon_code:'WELCOME10',shipping_name:'Nội dung khác'},key).expect(409);
  await create({coupon_code:'WELCOME10'}).expect(400);
});
test('changed checkout totals and insufficient stock cannot create an order', async () => {
  await create({expected_total:1}).expect(409);
  await create({items:[{product_id:1,quantity:99},{product_id:1,quantity:99}]}).expect(400);
  await create({items:[{product_id:999999,quantity:1}]}).expect(409);
});
test('order history and details are only visible to the owner', async () => {
  const response=await request(app).get('/api/v1/orders').set(headers()).expect(200);
  expect(response.body.data[0].id).toBe(customerOrder.id);
  await request(app).get(`/api/v1/orders/${customerOrder.id}`).set('Authorization',`Bearer ${otherToken}`).expect(404);
  await request(app).post(`/api/v1/orders/${customerOrder.id}/received`).set(headers()).expect(409);
});
test('cancellation restores inventory once and releases the voucher', async () => {
  await request(app).post(`/api/v1/orders/${customerOrder.id}/cancel`).set(headers()).expect(200);
  await request(app).post(`/api/v1/orders/${customerOrder.id}/cancel`).set(headers()).expect(200);
  const [[product]]=await db.query('SELECT stock FROM products WHERE id=1'); expect(product.stock).toBe(1000);
  const response=await request(app).post('/api/v1/checkout/quote').set(headers()).send({items:body.items,coupon_code:'WELCOME10'}).expect(200);
  expect(response.body.discount_amount).toBe(17800);
});
test('QR payments retain the same provider payment on retries', async () => {
  qrOrder=(await create({payment_method:'vietqr'}).expect(201)).body;
  const a=await request(app).post(`/api/v1/orders/${qrOrder.id}/payment`).set(headers()).expect(200);
  const b=await request(app).post(`/api/v1/orders/${qrOrder.id}/payment`).set(headers()).expect(200);
  expect(a.body.checkout_url).toBe(b.body.checkout_url); expect(payos.paymentRequests.create).toHaveBeenCalledTimes(1);
  const [[record]]=await db.query('SELECT * FROM payment_requests WHERE order_id=?',[qrOrder.id]);
  remote={id:'test-link',orderCode:Number(record.provider_order_code),amount:Number(qrOrder.total_amount),amountPaid:0,amountRemaining:Number(qrOrder.total_amount),status:'PENDING'};
});
test('browser return parameters cannot confirm a payment', async () => {
  await request(app).get(`/api/v1/payments/return?status=PAID&orderCode=${qrOrder.id}`).expect(200);
  const response=await request(app).get(`/api/v1/orders/${qrOrder.id}`).set(headers());expect(response.body.payment_status).toBe('unpaid');
});
test('webhooks reject forged signatures and do not confirm partial payments', async () => {
  const data={orderCode:remote.orderCode,amount:Number(qrOrder.total_amount),description:'test',accountNumber:'test',reference:'test',transactionDateTime:'2026-12-05 12:00:00',currency:'VND',paymentLinkId:'test-link',code:'00',desc:'success'};
  await request(app).post('/api/v1/payments/payos/webhook').send({code:'00',desc:'success',success:true,data,signature:'00'.repeat(32)}).expect(400);
  const signature=await payos.crypto.createSignatureFromObj(data,process.env.PAYOS_CHECKSUM_KEY);
  remote={...remote,status:'PAID',amountPaid:1000,amountRemaining:remote.amount-1000};
  await request(app).post('/api/v1/payments/payos/webhook').send({code:'00',desc:'success',success:true,data,signature}).expect(200);
  const response=await request(app).get(`/api/v1/orders/${qrOrder.id}`).set(headers());expect(response.body.payment_status).toBe('unpaid');
});
test('verified full payment confirms once even when a webhook is replayed', async () => {
  const data={orderCode:remote.orderCode,amount:remote.amount,description:'test',accountNumber:'test',reference:'test',transactionDateTime:'2026-12-05 12:00:00',currency:'VND',paymentLinkId:'test-link',code:'00',desc:'success'};
  const signature=await payos.crypto.createSignatureFromObj(data,process.env.PAYOS_CHECKSUM_KEY);
  remote={...remote,status:'PAID',amountPaid:remote.amount,amountRemaining:0};
  for(let i=0;i<2;i++)await request(app).post('/api/v1/payments/payos/webhook').send({code:'00',desc:'success',success:true,data,signature}).expect(200);
  const response=await request(app).get(`/api/v1/orders/${qrOrder.id}`).set(headers());
  expect(response.body.payment_status).toBe('paid');expect(response.body.status).toBe('confirmed');
  const [[count]]=await db.query('SELECT COUNT(*) AS count FROM payments WHERE order_id=?',[qrOrder.id]);expect(count.count).toBe(1);
  await request(app).post(`/api/v1/orders/${qrOrder.id}/payment/sync`).set('Authorization',`Bearer ${otherToken}`).expect(404);
});
test('Google endpoints fail honestly until configured', async () => {
  await request(app).post('/api/v1/me/google').set(headers()).send({id_token:'test-not-a-real-google-token'}).expect(503);
});

test('shipping details and actual order updates reach the customer timeline', async () => {
  const adminToken=require('jsonwebtoken').sign({id:userId,role:'admin'},process.env.JWT_SECRET);
  const adminHeaders={Authorization:`Bearer ${adminToken}`};
  await request(app).patch(`/api/v1/admin/orders/${qrOrder.id}/status`).set(headers()).send({status:'packing'}).expect(403);
  await request(app).patch(`/api/v1/admin/orders/${qrOrder.id}/status`).set(adminHeaders).send({status:'packing'}).expect(200);
  await request(app).post(`/api/v1/admin/orders/${qrOrder.id}/shipment`).set(adminHeaders).send({carrier:'Đơn vị kiểm thử',tracking_code:'TEST-123'}).expect(200);
  let response=await request(app).get(`/api/v1/orders/${qrOrder.id}`).set(headers());
  expect(response.body.shipment.tracking_code).toBe('TEST-123');
  await request(app).patch(`/api/v1/admin/orders/${qrOrder.id}/status`).set(adminHeaders).send({status:'shipping'}).expect(200);
  await request(app).post(`/api/v1/orders/${qrOrder.id}/received`).set(headers()).expect(200);
  response=await request(app).get(`/api/v1/orders/${qrOrder.id}`).set(headers());
  expect(response.body.status).toBe('completed');
  expect(response.body.history.some(entry=>(entry.note||'').includes('TEST-123'))).toBe(true);
});
test('Google linking requires verification, is unique, and unlinking requires the password', async () => {
  process.env.GOOGLE_WEB_CLIENT_ID='test-client.apps.googleusercontent.com';
  const verify=jest.spyOn(require('google-auth-library').OAuth2Client.prototype,'verifyIdToken').mockResolvedValue({getPayload:()=>({sub:'google-test-user',email:'customer-a@charmpion.test',email_verified:true,name:'Google A'})});
  const data={id_token:'test-google-token-long-enough'};
  await request(app).post('/api/v1/me/google').set(headers()).send(data).expect(200);
  expect(verify).toHaveBeenCalledWith({idToken:data.id_token,audience:process.env.GOOGLE_WEB_CLIENT_ID});
  await request(app).post('/api/v1/me/google').set('Authorization',`Bearer ${otherToken}`).send(data).expect(409);
  const login=await request(app).post('/api/v1/auth/google').send(data).expect(200);
  expect(login.body.user.id).toBe(userId);
  await request(app).delete('/api/v1/me/google').set(headers()).send({password:'wrong-password'}).expect(400);
  await request(app).delete('/api/v1/me/google').set(headers()).send({password:'TestPassword123'}).expect(200);
  await request(app).post('/api/v1/auth/google').send(data).expect(409);
  verify.mockRestore();delete process.env.GOOGLE_WEB_CLIENT_ID;
});
test('password updates reject incorrect current passwords and allow the new password', async () => {
  await request(app).post('/api/v1/me/password').set(headers()).send({current_password:'wrong-password',new_password:'NewPassword123'}).expect(400);
  await request(app).post('/api/v1/me/password').set(headers()).send({current_password:'TestPassword123',new_password:'NewPassword123'}).expect(200);
  await request(app).post('/api/v1/auth/login').send({email:'customer-a@charmpion.test',password:'TestPassword123'}).expect(401);
  await request(app).post('/api/v1/auth/login').send({email:'customer-a@charmpion.test',password:'NewPassword123'}).expect(200);
});

test('a globally limited voucher cannot be oversubscribed by concurrent customers', async () => {
  await db.execute("INSERT INTO coupons(code,discount_type,discount_value,min_order,max_uses) VALUES ('LIMITONE','amount',1000,0,1)");
  const responses=await Promise.all([
    create({coupon_code:'LIMITONE'}),
    request(app).post('/api/v1/orders').set('Authorization',`Bearer ${otherToken}`).set('Idempotency-Key',randomUUID()).send({...body,items:[{product_id:2,quantity:1}],coupon_code:'LIMITONE'}),
  ]);
  expect(responses.map(response=>response.status).sort()).toEqual([201,400]);
});
