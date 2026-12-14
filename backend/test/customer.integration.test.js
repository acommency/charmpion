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
const uploadDir = path.join(require('node:os').tmpdir(), `charmpion-uploads-${process.pid}`);
process.env.UPLOAD_DIR = uploadDir;
const app = require('../src/app');
const db = require('../src/config/db');
const migrate = require('../src/scripts/migrate');
const payments = require('../src/services/payments');
let root, token, otherToken, adminToken, adminId, userId, customerOrder, qrOrder, payos, remote;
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
  const c = await request(app).post('/api/v1/auth/register').send({ name:'Quản trị', email:'admin@charmpion.test', password:'TestPassword123' }).expect(201);
  adminId = c.body.user.id; await db.execute("UPDATE users SET role='admin' WHERE id=?", [adminId]);
  adminToken = (await request(app).post('/api/v1/auth/login').send({ email:'admin@charmpion.test', password:'TestPassword123' }).expect(200)).body.token;
  payos = payments.getClient();
  jest.spyOn(payos.paymentRequests, 'create').mockImplementation(async data => ({ ...data, paymentLinkId:'test-link', checkoutUrl:'https://pay.payos.vn/web/test-link', qrCode:'test-qr', status:'PENDING' }));
  jest.spyOn(payos.paymentRequests, 'get').mockImplementation(async () => remote);
  jest.spyOn(payos.paymentRequests, 'cancel').mockResolvedValue({ status:'CANCELLED', amountPaid:0 });
}, 30000);
afterAll(async () => {
  jest.restoreAllMocks();
  fs.rmSync(uploadDir, { recursive: true, force: true });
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

test('catalog supports category, price range and sorting filters', async () => {
  const all=(await request(app).get('/api/v1/products').expect(200)).body.data;
  const cheap=(await request(app).get('/api/v1/products?sort=price_asc').expect(200)).body.data;
  expect(cheap.map(p=>p.price)).toEqual([...cheap.map(p=>p.price)].sort((a,b)=>a-b));
  const slug=all[0].category_slug;
  const byCategory=(await request(app).get(`/api/v1/products?category=${slug}`).expect(200)).body.data;
  expect(byCategory.length).toBeGreaterThan(0); expect(byCategory.every(p=>p.category_slug===slug)).toBe(true);
  const ranged=(await request(app).get('/api/v1/products?min_price=100000&max_price=150000').expect(200)).body.data;
  expect(ranged.every(p=>p.price>=100000&&p.price<=150000)).toBe(true);
  const best=(await request(app).get('/api/v1/products?sort=best_selling').expect(200)).body.data;
  expect(best[0].sold_count).toBeGreaterThanOrEqual(best[best.length-1].sold_count);
  await request(app).get('/api/v1/products?sort=hack').expect(400);
  const detail=(await request(app).get('/api/v1/products/1').expect(200)).body;
  expect(Array.isArray(detail.related)).toBe(true);
});
test('only customers who received a product can review it, and reviews update the rating', async () => {
  await request(app).post('/api/v1/products/1/reviews').send({rating:5}).expect(401);
  await request(app).post('/api/v1/products/1/reviews').set('Authorization',`Bearer ${otherToken}`).send({rating:1}).expect(403);
  let mine=(await request(app).get('/api/v1/products/1/my-review').set(headers()).expect(200)).body;
  expect(mine.can_review).toBe(true); expect(mine.review).toBeNull();
  await request(app).post('/api/v1/products/1/reviews').set(headers()).send({rating:6}).expect(400);
  await request(app).post('/api/v1/products/1/reviews').set(headers()).send({rating:4,comment:'Đẹp'}).expect(201);
  await request(app).post('/api/v1/products/1/reviews').set(headers()).send({rating:5,comment:'Rất đẹp'}).expect(201);
  const reviews=(await request(app).get('/api/v1/products/1/reviews').expect(200)).body;
  expect(reviews.summary).toMatchObject({average:5,count:1}); expect(reviews.data[0].comment).toBe('Rất đẹp');
  const product=(await request(app).get('/api/v1/products/1').expect(200)).body;
  expect(product.rating).toBe(5); expect(product.review_count).toBe(1);
});
test('wishlists are private to each customer', async () => {
  await request(app).post('/api/v1/wishlist').set(headers()).send({product_id:2}).expect(201);
  await request(app).post('/api/v1/wishlist').set(headers()).send({product_id:2}).expect(201);
  await request(app).post('/api/v1/wishlist').set(headers()).send({product_id:999999}).expect(404);
  expect((await request(app).get('/api/v1/wishlist').set(headers())).body.data.map(p=>p.id)).toEqual([2]);
  expect((await request(app).get('/api/v1/wishlist').set('Authorization',`Bearer ${otherToken}`)).body.data).toEqual([]);
  await request(app).delete('/api/v1/wishlist/2').set(headers()).expect(200);
  expect((await request(app).get('/api/v1/wishlist').set(headers())).body.data).toEqual([]);
});
test('the cart is stored per account and merges duplicate lines', async () => {
  const saved=(await request(app).put('/api/v1/cart').set(headers()).send({items:[{product_id:1,quantity:2},{product_id:1,quantity:1},{product_id:2,quantity:1},{product_id:999999,quantity:1}]}).expect(200)).body;
  expect(saved.items.map(i=>[i.id,i.quantity])).toEqual([[1,3],[2,1]]);
  expect((await request(app).get('/api/v1/cart').set(headers())).body.items).toHaveLength(2);
  expect((await request(app).get('/api/v1/cart').set('Authorization',`Bearer ${otherToken}`)).body.items).toEqual([]);
  await request(app).put('/api/v1/cart').set(headers()).send({items:[]}).expect(200);
  expect((await request(app).get('/api/v1/cart').set(headers())).body.items).toEqual([]);
});
test('active banners are public', async () => {
  const response=await request(app).get('/api/v1/banners').expect(200);
  expect(response.body.data.length).toBeGreaterThan(0);
});
test('Charm Studio designs are priced by the server and can be ordered', async () => {
  const design={kind:'bracelet',pieces:[0,4,4]};
  const quoted=(await request(app).post('/api/v1/checkout/quote').set(headers()).send({items:[{design,quantity:2,price:1}]}).expect(200)).body;
  expect(quoted.subtotal_amount).toBe((89000+12000+18000+18000)*2);
  await request(app).post('/api/v1/checkout/quote').set(headers()).send({items:[{design:{kind:'rocket',pieces:[0]},quantity:1}]}).expect(400);
  await request(app).post('/api/v1/checkout/quote').set(headers()).send({items:[{design:{kind:'bracelet',pieces:[42]},quantity:1}]}).expect(400);
  const order=(await create({items:[{design,quantity:1},{product_id:2,quantity:1}]}).expect(201)).body;
  const custom=order.items.find(i=>i.product_id===null);
  expect(custom.name).toContain('Vòng tay'); expect(Number(custom.unit_price)).toBe(137000);
  expect(custom.design.charms).toEqual(['Tim yêu','Gấu bông','Gấu bông']);
  await request(app).post(`/api/v1/orders/${order.id}/cancel`).set(headers()).expect(200);
  const catalog=(await request(app).get('/api/v1/studio/catalog').expect(200)).body;
  expect(catalog.kinds.bracelet.base).toBe(89000);
});
test('order updates create in-app notifications that only the owner can read', async () => {
  const order=(await create().expect(201)).body;
  await request(app).patch(`/api/v1/admin/orders/${order.id}/status`).set({Authorization:`Bearer ${adminToken}`}).send({status:'confirmed'}).expect(200);
  let list=(await request(app).get('/api/v1/notifications').set(headers()).expect(200)).body;
  expect(list.data[0].title).toBe('Đơn hàng đã được xác nhận'); expect(list.data[0].order_id).toBe(order.id);
  expect(list.unread_count).toBeGreaterThanOrEqual(2);
  expect((await request(app).get('/api/v1/notifications').set('Authorization',`Bearer ${otherToken}`)).body.data.every(n=>n.order_id!==order.id)).toBe(true);
  await request(app).post('/api/v1/notifications/read').set(headers()).send({id:list.data[0].id}).expect(200);
  await request(app).post('/api/v1/notifications/read').set('Authorization',`Bearer ${otherToken}`).send({}).expect(200);
  list=(await request(app).get('/api/v1/notifications').set(headers())).body;
  expect(list.data[0].is_read).toBe(true); expect(list.data[1].is_read).toBe(false);
  await request(app).post('/api/v1/notifications/read').set(headers()).send({}).expect(200);
  expect((await request(app).get('/api/v1/notifications/unread-count').set(headers())).body.unread_count).toBe(0);
});
test('an admin cancelling an unpaid QR order also closes its payOS link', async () => {
  const order=(await create({payment_method:'vietqr'}).expect(201)).body;
  payos.paymentRequests.create.mockImplementationOnce(async data=>({...data,paymentLinkId:'test-link-admin-cancel',checkoutUrl:'https://pay.payos.vn/web/test-link-2',qrCode:'test-qr',status:'PENDING'}));
  await request(app).post(`/api/v1/orders/${order.id}/payment`).set(headers()).expect(200);
  payos.paymentRequests.cancel.mockClear();
  await request(app).patch(`/api/v1/admin/orders/${order.id}/status`).set({Authorization:`Bearer ${adminToken}`}).send({status:'cancelled'}).expect(200);
  expect(payos.paymentRequests.cancel).toHaveBeenCalledTimes(1);
  expect((await request(app).get(`/api/v1/orders/${order.id}`).set(headers())).body.status).toBe('cancelled');
});
test('admins manage categories, banners and vouchers, and every change is audited', async () => {
  const admin={Authorization:`Bearer ${adminToken}`};
  await request(app).get('/api/v1/admin/categories').set(headers()).expect(403);
  const category=(await request(app).post('/api/v1/admin/categories').set(admin).send({name:'Hoa tai đá',sort_order:50}).expect(201)).body;
  expect(category.slug).toBe('hoa-tai-da');
  await request(app).post('/api/v1/admin/categories').set(admin).send({name:'Trùng',slug:'hoa-tai-da'}).expect(409);
  await request(app).patch(`/api/v1/admin/categories/${category.id}`).set(admin).send({is_active:false}).expect(200);
  expect((await request(app).get('/api/v1/categories')).body.data.some(c=>c.id===category.id)).toBe(false);
  await request(app).post('/api/v1/admin/banners').set(admin).send({image_url:'javascript:alert(1)'}).expect(400);
  await request(app).post('/api/v1/admin/banners').set(admin).send({image_url:'https://example.com/a.jpg',target_url:'https://evil.test'}).expect(400);
  const banner=(await request(app).post('/api/v1/admin/banners').set(admin).send({title:'Sale',image_url:'https://example.com/a.jpg',target_url:'product:2',sort_order:0}).expect(201)).body;
  expect((await request(app).get('/api/v1/banners')).body.data[0].id).toBe(banner.id);
  await request(app).patch(`/api/v1/admin/banners/${banner.id}`).set(admin).send({is_active:false}).expect(200);
  expect((await request(app).get('/api/v1/banners')).body.data.some(b=>b.id===banner.id)).toBe(false);
  await request(app).delete(`/api/v1/admin/banners/${banner.id}`).set(admin).expect(200);
  await request(app).post('/api/v1/admin/coupons').set(admin).send({code:'big',discount_type:'percent',discount_value:150}).expect(400);
  const coupon=(await request(app).post('/api/v1/admin/coupons').set(admin).send({code:'summer15',discount_type:'percent',discount_value:15,max_discount:20000,expires_at:'2099-01-01T00:00:00Z'}).expect(201)).body;
  await request(app).post('/api/v1/admin/coupons').set(admin).send({code:'SUMMER15',discount_type:'amount',discount_value:1000}).expect(409);
  const quoted=(await request(app).post('/api/v1/checkout/quote').set(headers()).send({items:[{product_id:1,quantity:1}],coupon_code:'SUMMER15'}).expect(200)).body;
  expect(quoted.discount_amount).toBe(13350);
  await request(app).patch(`/api/v1/admin/coupons/${coupon.id}`).set(admin).send({discount_value:101}).expect(400);
  await request(app).patch(`/api/v1/admin/coupons/${coupon.id}`).set(admin).send({is_active:false}).expect(200);
  await request(app).post('/api/v1/checkout/quote').set(headers()).send({items:[{product_id:1,quantity:1}],coupon_code:'SUMMER15'}).expect(400);
  const [[logs]]=await db.query('SELECT COUNT(*) AS total FROM admin_audit_logs WHERE admin_id=?',[adminId]);
  expect(logs.total).toBeGreaterThanOrEqual(7);
});
test('admins can lock customers and change roles, but not their own account', async () => {
  const admin={Authorization:`Bearer ${adminToken}`};
  const users=(await request(app).get('/api/v1/admin/users?search=customer-b').set(admin).expect(200)).body.data;
  expect(users).toHaveLength(1);
  const b=users[0];
  await request(app).patch(`/api/v1/admin/users/${adminId}`).set(admin).send({role:'customer'}).expect(409);
  await request(app).patch(`/api/v1/admin/users/${b.id}`).set(admin).send({is_locked:true}).expect(200);
  await request(app).get('/api/v1/orders').set('Authorization',`Bearer ${otherToken}`).expect(403);
  await request(app).post('/api/v1/auth/login').send({email:'customer-b@charmpion.test',password:'TestPassword123'}).expect(403);
  await request(app).patch(`/api/v1/admin/users/${b.id}`).set(admin).send({is_locked:false,role:'admin'}).expect(200);
  await request(app).get('/api/v1/admin/categories').set('Authorization',`Bearer ${otherToken}`).expect(200);
  await request(app).patch(`/api/v1/admin/users/${b.id}`).set(admin).send({role:'customer'}).expect(200);
  await request(app).get('/api/v1/admin/categories').set('Authorization',`Bearer ${otherToken}`).expect(403);
});
test('admins can remove inappropriate reviews', async () => {
  const admin={Authorization:`Bearer ${adminToken}`};
  const reviews=(await request(app).get('/api/v1/admin/reviews').set(admin).expect(200)).body.data;
  expect(reviews.length).toBeGreaterThan(0);
  await request(app).delete(`/api/v1/admin/reviews/${reviews[0].id}`).set(admin).expect(200);
  expect((await request(app).get(`/api/v1/products/${reviews[0].product_id}/reviews`)).body.data.some(r=>r.id===reviews[0].id)).toBe(false);
});
test('password reset codes work once, expire after five wrong guesses and never reveal accounts', async () => {
  const mailer=require('../src/services/mailer');
  const send=jest.spyOn(mailer,'send').mockResolvedValue(true);
  await request(app).post('/api/v1/auth/register').send({name:'Quên mật khẩu',email:'forgot@charmpion.test',password:'OldPassword123'}).expect(201);
  const unknown=await request(app).post('/api/v1/auth/forgot-password').send({email:'nobody@charmpion.test'}).expect(200);
  expect(send).not.toHaveBeenCalled();
  const known=await request(app).post('/api/v1/auth/forgot-password').send({email:'forgot@charmpion.test'}).expect(200);
  expect(known.body.message).toBe(unknown.body.message);
  const code=send.mock.calls[0][0].text.match(/\b(\d{6})\b/)[1];
  const wrong=code==='000000'?'111111':'000000';
  await request(app).post('/api/v1/auth/reset-password').send({email:'forgot@charmpion.test',code:wrong,new_password:'NewPassword123'}).expect(400);
  const reset=await request(app).post('/api/v1/auth/reset-password').send({email:'forgot@charmpion.test',code,new_password:'NewPassword123'}).expect(200);
  expect(reset.body.token).toBeTruthy();
  await request(app).post('/api/v1/auth/reset-password').send({email:'forgot@charmpion.test',code,new_password:'OtherPassword123'}).expect(400);
  await request(app).post('/api/v1/auth/login').send({email:'forgot@charmpion.test',password:'NewPassword123'}).expect(200);
  send.mockClear();
  await request(app).post('/api/v1/auth/forgot-password').send({email:'forgot@charmpion.test'}).expect(200);
  const second=send.mock.calls[0][0].text.match(/\b(\d{6})\b/)[1];
  const bad=second==='000000'?'111111':'000000';
  for(let i=0;i<5;i++)await request(app).post('/api/v1/auth/reset-password').send({email:'forgot@charmpion.test',code:bad,new_password:'NewPassword123'}).expect(400);
  await request(app).post('/api/v1/auth/reset-password').send({email:'forgot@charmpion.test',code:second,new_password:'NewPassword123'}).expect(400);
  send.mockRestore();
});
test('repeated wrong passwords are rate limited per email', async () => {
  await request(app).post('/api/v1/auth/register').send({name:'Bị khóa tạm',email:'brute@charmpion.test',password:'RightPassword123'}).expect(201);
  for(let i=0;i<10;i++)await request(app).post('/api/v1/auth/login').send({email:'brute@charmpion.test',password:'wrong-password'}).expect(401);
  await request(app).post('/api/v1/auth/login').send({email:'brute@charmpion.test',password:'RightPassword123'}).expect(429);
  await request(app).post('/api/v1/auth/login').send({email:'customer-a@charmpion.test',password:'NewPassword123'}).expect(200);
});
test('shipping fees are set by admins, waived above the threshold and kept on the order', async () => {
  const admin={Authorization:`Bearer ${adminToken}`};
  await request(app).put('/api/v1/admin/settings/shipping').set(headers()).send({fee:30000,free_from:null}).expect(403);
  await request(app).put('/api/v1/admin/settings/shipping').set(admin).send({fee:-1,free_from:null}).expect(400);
  try {
    await request(app).put('/api/v1/admin/settings/shipping').set(admin).send({fee:30000,free_from:300000}).expect(200);
    expect((await request(app).get('/api/v1/config')).body.shipping).toEqual({fee:30000,free_from:300000});
    const small=(await request(app).post('/api/v1/checkout/quote').set(headers()).send({items:[{product_id:1,quantity:1}]}).expect(200)).body;
    expect(small.shipping_fee).toBe(30000);
    expect(small.free_shipping_from).toBe(300000);
    expect(small.total_amount).toBe(small.subtotal_amount+30000);
    const large=(await request(app).post('/api/v1/checkout/quote').set(headers()).send({items:[{product_id:1,quantity:4}]}).expect(200)).body;
    expect(large.shipping_fee).toBe(0);
    expect(large.total_amount).toBe(large.subtotal_amount);
    await create({items:[{product_id:1,quantity:1}],expected_total:small.subtotal_amount}).expect(409);
    const order=(await create({items:[{product_id:1,quantity:1}],expected_total:small.total_amount}).expect(201)).body;
    expect(Number(order.shipping_fee)).toBe(30000);
    expect(Number(order.total_amount)).toBe(small.total_amount);
    expect(Number((await request(app).get(`/api/v1/admin/orders/${order.id}`).set(admin)).body.shipping_fee)).toBe(30000);
  } finally {
    await request(app).put('/api/v1/admin/settings/shipping').set(admin).send({fee:0,free_from:null}).expect(200);
  }
});
test('admins upload product and banner images, which are served to the apps', async () => {
  const admin={Authorization:`Bearer ${adminToken}`};
  const png=Buffer.from('89504e470d0a1a0a0000000d4948445200000001000000010806000000','hex');
  await request(app).post('/api/v1/admin/uploads').set(headers()).attach('image',png,'a.png').expect(403);
  await request(app).post('/api/v1/admin/uploads').set(admin).attach('image',Buffer.from('<svg onload="alert(1)"/>'),{filename:'a.png',contentType:'image/png'}).expect(415);
  await request(app).post('/api/v1/admin/uploads').set(admin).attach('image',Buffer.alloc(5*1024*1024+1,0xff),'big.jpg').expect(413);
  const {url}=(await request(app).post('/api/v1/admin/uploads').set(admin).attach('image',png,'../../evil.svg').expect(201)).body;
  expect(url).toMatch(/^\/uploads\/[a-f0-9]{32}\.png$/);
  const served=await request(app).get(url).expect(200);
  expect(served.headers['content-type']).toBe('image/png');
  expect(served.headers['cross-origin-resource-policy']).toBe('cross-origin');
  expect(Buffer.compare(served.body,png)).toBe(0);
  await request(app).post('/api/v1/admin/products').set(admin).send({name:'Ảnh lạ',price:1000,stock:1,image_url:'/uploads/../../.env'}).expect(400);
  const product=(await request(app).post('/api/v1/admin/products').set(admin).send({name:'Charm có ảnh',price:50000,stock:3,image_url:url,images:[url,'https://example.com/b.jpg']}).expect(201)).body;
  expect(product.images).toEqual([url,'https://example.com/b.jpg']);
  expect((await request(app).get(`/api/v1/products/${product.id}`)).body.images).toEqual([url,'https://example.com/b.jpg']);
  expect((await request(app).patch(`/api/v1/admin/products/${product.id}`).set(admin).send({images:['https://example.com/c.jpg']}).expect(200)).body.images).toEqual(['https://example.com/c.jpg']);
  const banner=(await request(app).post('/api/v1/admin/banners').set(admin).send({image_url:url}).expect(201)).body;
  await request(app).delete(`/api/v1/admin/banners/${banner.id}`).set(admin).expect(200);
  const dashboard=(await request(app).get('/api/v1/admin/dashboard').set(admin).expect(200)).body;
  expect(dashboard.low_stock.find(p=>p.id===product.id)).toMatchObject({stock:3,images:['https://example.com/c.jpg']});
});
test('admins find orders by code, phone or email and see every detail needed to pack them', async () => {
  const admin={Authorization:`Bearer ${adminToken}`};
  const design={kind:'bracelet',pieces:[0,4]};
  const order=(await create({items:[{product_id:2,quantity:1},{design,quantity:1}],shipping_phone:'0988 777 666'}).expect(201)).body;
  const byPhone=(await request(app).get('/api/v1/admin/orders?search=0988%20777').set(admin).expect(200)).body.data;
  expect(byPhone.map(o=>o.id)).toEqual([order.id]);
  expect(Number(byPhone[0].item_count)).toBe(2);
  expect((await request(app).get(`/api/v1/admin/orders?search=${order.order_code}`).set(admin)).body.data.map(o=>o.id)).toEqual([order.id]);
  expect((await request(app).get('/api/v1/admin/orders?search=customer-a%40charmpion&status=pending').set(admin)).body.data.every(o=>o.status==='pending')).toBe(true);
  await request(app).get('/api/v1/admin/orders?search=x').set(headers()).expect(403);
  const detail=(await request(app).get(`/api/v1/admin/orders/${order.id}`).set(admin).expect(200)).body;
  expect(detail.customer_email).toBe('customer-a@charmpion.test');
  expect(detail.items.find(i=>i.product_id===2).image_url).toBeTruthy();
  expect(detail.items.find(i=>i.design).design).toMatchObject({kind:'bracelet',charms:['Tim yêu','Gấu bông']});
  await request(app).patch(`/api/v1/admin/orders/${order.id}/status`).set(admin).send({status:'confirmed'}).expect(200);
  const history=(await request(app).get(`/api/v1/admin/orders/${order.id}`).set(admin)).body.history;
  expect(history[0]).toMatchObject({status:'confirmed',changed_by:'Quản trị'});
  const mine=(await request(app).get('/api/v1/orders').set(headers()).expect(200)).body.data.find(o=>o.id===order.id);
  // The first line is the design, so the list shows the design marker, not a photo.
  expect(mine.first_image).toBeNull();
  expect(Number(mine.first_is_design)).toBe(1);
  const dashboard=(await request(app).get('/api/v1/admin/dashboard').set(admin)).body;
  expect(Number(dashboard.summary.today_orders)).toBeGreaterThan(0);
});
test('review fixes: odd design kinds, literal search text, https-only images and the shop calendar', async () => {
  const admin={Authorization:`Bearer ${adminToken}`};
  for (const kind of ['constructor','toString','__proto__'])
    await request(app).post('/api/v1/checkout/quote').set(headers()).send({items:[{design:{kind,pieces:[0]},quantity:1}]}).expect(400);
  expect((await request(app).get('/api/v1/admin/orders?search=%25').set(admin).expect(200)).body.data).toEqual([]);
  expect((await request(app).get('/api/v1/admin/orders?search=_').set(admin).expect(200)).body.data).toEqual([]);
  expect((await request(app).get('/api/v1/products?search=%25')).body.data).toEqual([]);
  await request(app).post('/api/v1/admin/banners').set(admin).send({image_url:'http://example.com/a.jpg'}).expect(400);
  const { shopCalendar } = require('../src/routes/admin');
  // 18:30 UTC on 31 Dec is already 01:30 on 1 Jan in Vietnam.
  const calendar = shopCalendar(Date.parse('2026-12-31T18:30:00Z'));
  expect(calendar.todayStart).toBe(Date.parse('2026-12-31T17:00:00Z') / 1000);
  expect(calendar.months.map(m => m.month)).toEqual(['2026-08','2026-09','2026-10','2026-11','2026-12','2027-01']);
  expect(calendar.monthOf(Date.parse('2026-12-31T17:30:00Z') / 1000)).toBe('2027-01');
  const dashboard=(await request(app).get('/api/v1/admin/dashboard').set(admin)).body;
  expect(dashboard.monthly).toHaveLength(6);
  expect(dashboard.monthly.at(-1).revenue).toBeGreaterThan(0);
});
test('admins manage Studio charms; designs use them, reserve their stock and give it back on cancel', async () => {
  const admin={Authorization:`Bearer ${adminToken}`};
  const catalog=(await request(app).get('/api/v1/studio/catalog').expect(200)).body;
  const legacy=catalog.charms.filter(c=>c.legacy_index!==null);
  expect(legacy.map(c=>c.name).slice(0,2)).toEqual(['Tim yêu','Ngôi sao']);
  // Designs saved by older apps (positions) and new ones (ids) price the same.
  const byPieces=(await request(app).post('/api/v1/checkout/quote').set(headers()).send({items:[{design:{kind:'bracelet',pieces:[0,4]},quantity:1}]}).expect(200)).body;
  const ids=[legacy[0].id,legacy[4].id];
  const byIds=(await request(app).post('/api/v1/checkout/quote').set(headers()).send({items:[{design:{kind:'bracelet',charm_ids:ids},quantity:1}]}).expect(200)).body;
  expect(byIds.subtotal_amount).toBe(byPieces.subtotal_amount);
  expect(byIds.items[0].design).toEqual({kind:'bracelet',charm_ids:ids,charms:['Tim yêu','Gấu bông']});
  await request(app).post('/api/v1/checkout/quote').set(headers()).send({items:[{design:{kind:'bracelet',pieces:[0],charm_ids:[1]},quantity:1}]}).expect(400);
  await request(app).post('/api/v1/admin/charms').set(headers()).send({name:'Hack',price:1}).expect(403);
  await request(app).post('/api/v1/admin/charms').set(admin).send({name:'Ảnh http',price:1000,image_url:'http://example.com/a.png'}).expect(400);
  const png=Buffer.from('89504e470d0a1a0a0000000d4948445200000001000000010806000000','hex');
  const {url}=(await request(app).post('/api/v1/admin/uploads').set(admin).attach('image',png,'shell.png').expect(201)).body;
  const shell=(await request(app).post('/api/v1/admin/charms').set(admin).send({name:'Vỏ sò',price:20000,image_url:url,shape:'cutout',stock:2,sort_order:0}).expect(201)).body;
  expect(shell).toMatchObject({name:'Vỏ sò',image_url:url,shape:'cutout',stock:2,is_active:true,used_in:0});
  expect((await request(app).get('/api/v1/studio/catalog')).body.charms.find(c=>c.id===shell.id)).toMatchObject({image_url:url,shape:'cutout'});
  const design={kind:'bracelet',charm_ids:[shell.id,shell.id]};
  const quoted=(await request(app).post('/api/v1/checkout/quote').set(headers()).send({items:[{design,quantity:1}]}).expect(200)).body;
  expect(quoted.subtotal_amount).toBe(89000+40000);
  await request(app).post('/api/v1/checkout/quote').set(headers()).send({items:[{design,quantity:2}]}).expect(409);
  const order=(await create({items:[{design,quantity:1}]}).expect(201)).body;
  // The customer's order shows the design with its first charm's picture.
  expect(order.items[0].image_url).toBe(url);
  expect(order.items[0].design.charm_details[0]).toMatchObject({name:'Vỏ sò',shape:'cutout'});
  expect((await request(app).get(`/api/v1/admin/charms/${shell.id}`).set(admin)).body).toMatchObject({stock:0,used_in:1});
  await create({items:[{design:{kind:'keychain',charm_ids:[shell.id]},quantity:1}]}).expect(409);
  const detail=(await request(app).get(`/api/v1/admin/orders/${order.id}`).set(admin)).body;
  expect(detail.items[0].design.charm_details.map(c=>c.image_url)).toEqual([url,url]);
  await request(app).post(`/api/v1/orders/${order.id}/cancel`).set(headers()).expect(200);
  expect((await request(app).get(`/api/v1/admin/charms/${shell.id}`).set(admin)).body.stock).toBe(2);
  const second=(await create({items:[{design,quantity:1}]}).expect(201)).body;
  await request(app).patch(`/api/v1/admin/orders/${second.id}/status`).set(admin).send({status:'cancelled'}).expect(200);
  expect((await request(app).get(`/api/v1/admin/charms/${shell.id}`).set(admin)).body.stock).toBe(2);
  await request(app).patch(`/api/v1/admin/charms/${shell.id}`).set(admin).send({is_active:false}).expect(200);
  expect((await request(app).get('/api/v1/studio/catalog')).body.charms.some(c=>c.id===shell.id)).toBe(false);
  await request(app).post('/api/v1/checkout/quote').set(headers()).send({items:[{design,quantity:1}]}).expect(409);
  expect((await request(app).get('/api/v1/admin/charms').set(admin)).body.data.find(c=>c.id===shell.id).is_active).toBe(false);
});

test('admins add real strings to Charm Studio; designs on them use their price, limit and stock', async () => {
  const admin={Authorization:`Bearer ${adminToken}`};
  const png=Buffer.from('89504e470d0a1a0a0000000d4948445200000001000000010806000000','hex');
  const {url}=(await request(app).post('/api/v1/admin/uploads').set(admin).attach('image',png,'chain.png').expect(201)).body;
  const pearl=(await request(app).post('/api/v1/admin/charms').set(admin).send({name:'Ngọc trai thật',price:15000,image_url:url,shape:'cutout',scale:0.8}).expect(201)).body;
  // Cut-out photos hang from the string unless the admin says otherwise.
  expect(pearl).toMatchObject({mount:'dangle',scale:0.8});
  const bead=(await request(app).post('/api/v1/admin/charms').set(admin).send({name:'Hạt gỗ',price:5000,mount:'bead'}).expect(201)).body;
  expect(bead.mount).toBe('bead');
  await request(app).post('/api/v1/admin/studio-bases').set(headers()).send({kind:'bracelet',name:'Hack',price:1}).expect(403);
  // A visible string needs its photo and the line where charms go.
  await request(app).post('/api/v1/admin/studio-bases').set(admin).send({kind:'bracelet',name:'Dây bạc',price:99000}).expect(400);
  await request(app).post('/api/v1/admin/studio-bases').set(admin).send({kind:'bracelet',name:'Dây bạc',price:99000,image_url:url,path:[[0.5,0.5]]}).expect(400);
  await request(app).post('/api/v1/admin/studio-bases').set(admin).send({kind:'bracelet',name:'Dây bạc',price:99000,image_url:url,path:[[1.5,0.5],[0.2,0.2]]}).expect(400);
  await request(app).post('/api/v1/admin/studio-bases').set(admin).send({kind:'mug',name:'Cốc',price:1,image_url:url,path:[[0,0],[1,1]]}).expect(400);
  const draft=(await request(app).post('/api/v1/admin/studio-bases').set(admin).send({kind:'bracelet',name:'Dây nháp',price:1,is_active:false}).expect(201)).body;
  expect(draft).toMatchObject({is_active:false,path:[],image_url:null});
  const path=[[0.1,0.5],[0.5,0.9],[0.9,0.5],[0.5,0.1]];
  const chain=(await request(app).post('/api/v1/admin/studio-bases').set(admin)
    .send({kind:'bracelet',name:'Dây bạc mắt xích',price:99000,image_url:url,path,closed:true,charm_size:0.16,max_pieces:3,stock:1}).expect(201)).body;
  expect(chain).toMatchObject({kind:'bracelet',path,closed:true,charm_size:0.16,max_pieces:3,stock:1,used_in:0});
  const catalog=(await request(app).get('/api/v1/studio/catalog').expect(200)).body;
  expect(catalog.bases.map(b=>b.id)).toContain(chain.id);
  expect(catalog.bases.some(b=>b.id===draft.id)).toBe(false);
  expect(catalog.charms.find(c=>c.id===pearl.id)).toMatchObject({mount:'dangle',scale:0.8});
  const design={kind:'bracelet',base_id:chain.id,charm_ids:[pearl.id,bead.id]};
  const quoted=(await request(app).post('/api/v1/checkout/quote').set(headers()).send({items:[{design,quantity:1}]}).expect(200)).body;
  expect(quoted.subtotal_amount).toBe(99000+15000+5000);
  expect(quoted.items[0]).toMatchObject({name:'Vòng tay tự thiết kế · Dây bạc mắt xích (2 charm)',
    design:{kind:'bracelet',base_id:chain.id,base:'Dây bạc mắt xích',charm_ids:[pearl.id,bead.id]}});
  // The string's own limit, its kind, and hidden strings are checked.
  await request(app).post('/api/v1/checkout/quote').set(headers()).send({items:[{design:{...design,charm_ids:[bead.id,bead.id,bead.id,bead.id]},quantity:1}]}).expect(400);
  await request(app).post('/api/v1/checkout/quote').set(headers()).send({items:[{design:{...design,kind:'keychain'},quantity:1}]}).expect(400);
  await request(app).post('/api/v1/checkout/quote').set(headers()).send({items:[{design:{...design,base_id:draft.id},quantity:1}]}).expect(409);
  await request(app).post('/api/v1/checkout/quote').set(headers()).send({items:[{design,quantity:2}]}).expect(409);
  // Without a string, designs still hold up to eight charms at the kind's price.
  await request(app).post('/api/v1/checkout/quote').set(headers()).send({items:[{design:{kind:'bracelet',charm_ids:Array(9).fill(bead.id)},quantity:1}]}).expect(400);
  const order=(await create({items:[{design,quantity:1}]}).expect(201)).body;
  expect(order.items[0].design.base_detail).toMatchObject({id:chain.id,path,closed:true,image_url:url});
  expect(order.items[0].design.charm_details[0]).toMatchObject({mount:'dangle',scale:0.8});
  expect((await request(app).get(`/api/v1/admin/studio-bases/${chain.id}`).set(admin)).body).toMatchObject({stock:0,used_in:1});
  await create({items:[{design,quantity:1}]}).expect(409);
  await request(app).post(`/api/v1/orders/${order.id}/cancel`).set(headers()).expect(200);
  expect((await request(app).get(`/api/v1/admin/studio-bases/${chain.id}`).set(admin)).body.stock).toBe(1);
  // Editing keeps the rules: a string cannot lose its line while visible.
  await request(app).patch(`/api/v1/admin/studio-bases/${chain.id}`).set(admin).send({path:[]}).expect(400);
  const moved=(await request(app).patch(`/api/v1/admin/studio-bases/${chain.id}`).set(admin).send({path:[[0,0],[1,1]],closed:false,price:120000}).expect(200)).body;
  expect(moved).toMatchObject({path:[[0,0],[1,1]],closed:false,price:120000});
  await request(app).patch(`/api/v1/admin/studio-bases/${draft.id}`).set(admin).send({is_active:true}).expect(400);
  // A charm made only for hair clips cannot go on a bracelet.
  const bow=(await request(app).post('/api/v1/admin/charms').set(admin).send({name:'Nơ kẹp tóc',price:3000,kinds:['hair_clip','hair_clip']}).expect(201)).body;
  expect(bow.kinds).toEqual(['hair_clip']);
  const letter=(await request(app).post('/api/v1/admin/charms').set(admin).send({name:'Chữ A',price:2000,group_name:' Hạt chữ '}).expect(201)).body;
  expect(letter.group_name).toBe('Hạt chữ');
  expect((await request(app).get('/api/v1/studio/catalog')).body.charms.find(c=>c.id===letter.id).group_name).toBe('Hạt chữ');
  expect((await request(app).patch(`/api/v1/admin/charms/${letter.id}`).set(admin).send({group_name:''}).expect(200)).body.group_name).toBeNull();
  const quoteBow=await request(app).post('/api/v1/checkout/quote').set(headers()).send({items:[{design:{kind:'bracelet',charm_ids:[bow.id]},quantity:1}]}).expect(400);
  expect(quoteBow.body.message).toMatch(/không dùng cho vòng tay/);
  await request(app).post('/api/v1/checkout/quote').set(headers()).send({items:[{design:{kind:'hair_clip',charm_ids:[bow.id]},quantity:1}]}).expect(200);
  await request(app).patch(`/api/v1/admin/charms/${bow.id}`).set(admin).send({kinds:null}).expect(200);
  expect((await request(app).get(`/api/v1/admin/charms/${bow.id}`).set(admin)).body.kinds).toBeNull();
  await request(app).post('/api/v1/admin/charms').set(admin).send({name:'Sai mẫu',price:1,kinds:['mug']}).expect(400);
  // Knotted cord bracelets spread their beads evenly.
  expect((await request(app).patch(`/api/v1/admin/studio-bases/${chain.id}`).set(admin).send({layout:'spread'}).expect(200)).body.layout).toBe('spread');
  await request(app).patch(`/api/v1/admin/studio-bases/${chain.id}`).set(admin).send({is_active:false}).expect(200);
  expect((await request(app).get('/api/v1/admin/studio-bases').set(admin)).body.data.find(b=>b.id===chain.id).is_active).toBe(false);
});

test('admins import charms from a sheet: preview first, update by id or name, and reject bad files whole', async () => {
  const admin={Authorization:`Bearer ${adminToken}`};
  const before=(await request(app).get('/api/v1/admin/charms').set(admin).expect(200)).body.data;
  const star=before.find(charm=>charm.legacy_index===1);
  const rows=[
    {line:2,name:'Bướm xanh',price:18000,stock:null,image_url:'https://cdn.charmpion.test/butterfly.png',shape:'cutout'},
    {line:3,id:star.id,price:Number(star.price)+1000},
    {line:4,name:star.name.toUpperCase(),sort_order:7},
    {line:5,name:'Hạt ngọc nhập file',price:15000,is_active:false},
  ];
  // Rows 3 and 4 both point at the same charm.
  const preview=await request(app).post('/api/v1/admin/charms/import').set(admin).send({rows,dry_run:true}).expect(200);
  expect(preview.body).toMatchObject({dry_run:true,created:2,updated:1});
  expect(preview.body.errors).toEqual([{line:4,message:'Trùng với dòng 3.'}]);
  expect(preview.body.rows.find(row=>row.line===3)).toMatchObject({action:'update',id:star.id});
  // Nothing is saved by a preview, nor by an import that still has errors.
  const failed=await request(app).post('/api/v1/admin/charms/import').set(admin).send({rows}).expect(422);
  expect(failed.body.message).toContain('1 dòng lỗi');
  expect((await request(app).get('/api/v1/admin/charms').set(admin)).body.data).toHaveLength(before.length);

  rows[2]={line:4,name:'Hoa cúc',price:-5};
  rows.push({line:6,name:'X'},{line:7,price:1000},{line:8,id:999999,price:1},{line:9,name:'Mây',price:1,color:'red'});
  const checked=(await request(app).post('/api/v1/admin/charms/import').set(admin).send({rows,dry_run:true}).expect(200)).body;
  expect(checked.errors).toEqual([
    {line:4,message:'Giá phải từ 0 trở lên.'},
    {line:6,message:'Tên cần ít nhất 2 ký tự.'},
    {line:7,message:'Thiếu Tên (hoặc Mã để cập nhật).'},
    {line:8,message:'Không có charm nào có mã 999999.'},
    {line:9,message:'Màu: Màu phải có dạng #RRGGBB.'},
  ]);

  const done=(await request(app).post('/api/v1/admin/charms/import').set(admin).send({rows:[rows[0],rows[1],rows[3]]}).expect(200)).body;
  expect(done).toMatchObject({dry_run:false,created:2,updated:1,errors:[]});
  const after=(await request(app).get('/api/v1/admin/charms').set(admin).expect(200)).body.data;
  expect(after.find(charm=>charm.id===star.id).price).toBe(Number(star.price)+1000);
  expect(after.find(charm=>charm.name==='Bướm xanh')).toMatchObject({shape:'cutout',stock:null,is_active:true,image_url:'https://cdn.charmpion.test/butterfly.png'});
  expect(after.find(charm=>charm.name==='Hạt ngọc nhập file').is_active).toBe(false);
  // Importing the same sheet again matches by name and changes nothing.
  const again=(await request(app).post('/api/v1/admin/charms/import').set(admin).send({rows:[rows[0],rows[1],rows[3]],dry_run:true}).expect(200)).body;
  expect(again).toMatchObject({created:0,updated:0,unchanged:3});
  const [[logged]]=await db.execute("SELECT details FROM admin_audit_logs WHERE action='charm.import' ORDER BY id DESC LIMIT 1");
  expect(logged.details).toMatchObject({created:2,updated:1});
  await request(app).post('/api/v1/admin/charms/import').set({Authorization:`Bearer ${token}`}).send({rows}).expect(403);
  await request(app).post('/api/v1/admin/charms/import').set(admin).send({rows:[{name:'Lạ',price:1,secret:1}],dry_run:true}).expect(200)
    .then(response=>expect(response.body.errors[0].message).toBe('Không hỗ trợ cột: secret.'));
});

test('admins import products with categories and photos; unknown categories are created on import', async () => {
  const admin={Authorization:`Bearer ${adminToken}`};
  const existing=(await request(app).get('/api/v1/admin/products?search=').set(admin).expect(200)).body.data[0];
  const rows=[
    {line:2,name:'Vòng ngọc trai nhập file',price:150000,stock:12,category:'Bộ sưu tập Tết',description:'Hàng mới',
      image_url:'https://cdn.charmpion.test/pearl.jpg',images:['https://cdn.charmpion.test/pearl-2.jpg']},
    {line:3,name:'Dây chuyền nhập file',price:99000,category:'bộ sưu tập tết'},
    {line:4,id:existing.id,stock:existing.stock+7,category:''},
  ];
  const preview=(await request(app).post('/api/v1/admin/products/import').set(admin).send({rows,dry_run:true}).expect(200)).body;
  expect(preview).toMatchObject({created:2,updated:1,errors:[],new_categories:['Bộ sưu tập Tết']});
  const [[none]]=await db.execute("SELECT COUNT(*) AS n FROM categories WHERE name='Bộ sưu tập Tết'");
  expect(none.n).toBe(0);

  const done=(await request(app).post('/api/v1/admin/products/import').set(admin).send({rows}).expect(200)).body;
  expect(done).toMatchObject({created:2,updated:1});
  const created=done.rows.find(row=>row.line===2);
  const product=(await request(app).get(`/api/v1/products/${created.id}`).expect(200)).body;
  expect(product).toMatchObject({name:'Vòng ngọc trai nhập file',stock:12,image_url:'https://cdn.charmpion.test/pearl.jpg'});
  const [[categories]]=await db.execute("SELECT COUNT(*) AS n FROM categories WHERE name='Bộ sưu tập Tết'");
  expect(categories.n).toBe(1);
  const [[second]]=await db.execute('SELECT stock,category_id FROM products WHERE id=?',[done.rows.find(row=>row.line===3).id]);
  expect(second.stock).toBe(0);
  const [[first]]=await db.execute('SELECT category_id FROM products WHERE id=?',[created.id]);
  expect(second.category_id).toBe(first.category_id);
  const [[updated]]=await db.execute('SELECT stock,category_id FROM products WHERE id=?',[existing.id]);
  expect(updated).toEqual({stock:existing.stock+7,category_id:null});
  const [photos]=await db.execute('SELECT image_url FROM product_images WHERE product_id=?',[created.id]);
  expect(photos.map(photo=>photo.image_url)).toEqual(['https://cdn.charmpion.test/pearl-2.jpg']);

  const bad=(await request(app).post('/api/v1/admin/products/import').set(admin)
    .send({rows:[{line:2,name:'Thiếu giá'},{line:3,name:'Ảnh http',price:1000,image_url:'http://x.test/a.jpg'}]}).expect(422)).body;
  expect(bad.errors).toEqual([
    {line:2,message:'Thiếu Giá.'},
    {line:3,message:'Ảnh chính: Ảnh phải là ảnh đã tải lên hoặc đường dẫn bắt đầu bằng https://'},
  ]);
  await request(app).post('/api/v1/admin/products/import').set(admin).send({rows:[]}).expect(400);
});

test('customers can delete their account once no order is in progress', async () => {
  const email='leaving@charmpion.test';
  const signup=(await request(app).post('/api/v1/auth/register').send({name:'Khách rời đi',email,password:'TestPassword123'}).expect(201)).body;
  const own={Authorization:`Bearer ${signup.token}`};
  await request(app).post('/api/v1/me/addresses').set(own).send({recipient:'Khách rời đi',phone:'0901234567',address:'12 Đường kiểm thử'}).expect(201);
  await request(app).post('/api/v1/wishlist').set(own).send({product_id:1}).expect(201);
  const order=(await request(app).post('/api/v1/orders').set(own).set('Idempotency-Key',randomUUID()).send(body).expect(201)).body;

  const busy=(await request(app).post('/api/v1/me/delete').set(own).send({password:'TestPassword123'}).expect(409)).body;
  expect(busy.message).toContain('1 đơn hàng đang xử lý');
  await request(app).post(`/api/v1/orders/${order.id}/cancel`).set(own).expect(200);
  await request(app).post('/api/v1/me/delete').set(own).send({password:'wrong-password'}).expect(400);
  await request(app).post('/api/v1/me/delete').set(own).send({password:'TestPassword123'}).expect(200);

  await request(app).get('/api/v1/me').set(own).expect(401);
  await request(app).post('/api/v1/auth/login').send({email,password:'TestPassword123'}).expect(401);
  const [[row]]=await db.execute('SELECT name,email,phone,is_locked,deleted_at FROM users WHERE id=?',[signup.user.id]);
  expect(row).toMatchObject({name:'Tài khoản đã xóa',email:`deleted-${signup.user.id}@deleted.invalid`,phone:null,is_locked:1});
  expect(row.deleted_at).not.toBeNull();
  for (const table of ['user_addresses','wishlists','notifications']) {
    const [[left]]=await db.execute(`SELECT COUNT(*) AS n FROM ${table} WHERE user_id=?`,[signup.user.id]);
    expect(left.n).toBe(0);
  }
  const [[kept]]=await db.execute('SELECT COUNT(*) AS n FROM orders WHERE user_id=?',[signup.user.id]);
  expect(kept.n).toBe(1);

  const admin={Authorization:`Bearer ${adminToken}`};
  const listed=(await request(app).get('/api/v1/admin/users?search=deleted-').set(admin).expect(200)).body.data;
  expect(listed.find(user=>user.id===signup.user.id)).toMatchObject({is_deleted:true});
  await request(app).patch(`/api/v1/admin/users/${signup.user.id}`).set(admin).send({is_locked:false}).expect(409);
  await request(app).post('/api/v1/me/delete').set(admin).send({password:'TestPassword123'}).expect(409);
  // The email is free again for a new account.
  await request(app).post('/api/v1/auth/register').send({name:'Khách quay lại',email,password:'TestPassword123'}).expect(201);
});

test('the profile keeps birthday, gender and a photo, and sums up orders', async () => {
  const signup=(await request(app).post('/api/v1/auth/register').send({name:'Khách hồ sơ',email:'profile@charmpion.test',password:'TestPassword123'}).expect(201)).body;
  const own={Authorization:`Bearer ${signup.token}`};
  expect(signup.user).toMatchObject({birthday:null,gender:null,avatar_url:null});
  expect(signup.user.created_at).toBeTruthy();

  let me=(await request(app).patch('/api/v1/me').set(own).send({name:'Khách hồ sơ',phone:'0901234567',birthday:'2001-02-28',gender:'female'}).expect(200)).body;
  expect(me).toMatchObject({birthday:'2001-02-28',gender:'female',phone:'0901234567'});
  // Leaving birthday and gender out keeps them; null clears them.
  me=(await request(app).patch('/api/v1/me').set(own).send({name:'Tên mới',phone:''}).expect(200)).body;
  expect(me).toMatchObject({name:'Tên mới',birthday:'2001-02-28',gender:'female',phone:null});
  await request(app).patch('/api/v1/me').set(own).send({name:'Tên mới',phone:'',birthday:'2001-02-30'}).expect(400);
  await request(app).patch('/api/v1/me').set(own).send({name:'Tên mới',phone:'',birthday:'2999-01-01'}).expect(400);
  await request(app).patch('/api/v1/me').set(own).send({name:'Tên mới',phone:'',gender:'robot'}).expect(400);
  me=(await request(app).patch('/api/v1/me').set(own).send({name:'Tên mới',phone:'',birthday:null,gender:null}).expect(200)).body;
  expect(me).toMatchObject({birthday:null,gender:null});

  const png=Buffer.from('89504e470d0a1a0a0000000d4948445200000001000000010806000000','hex');
  const first=(await request(app).post('/api/v1/me/avatar').set(own).attach('image',png,'me.png').expect(200)).body.avatar_url;
  expect(first).toMatch(/^\/uploads\/[a-f0-9]{32}\.png$/);
  const second=(await request(app).post('/api/v1/me/avatar').set(own).attach('image',png,'me.png').expect(200)).body.avatar_url;
  expect(second).not.toBe(first);
  expect(fs.existsSync(path.join(uploadDir,path.basename(first)))).toBe(false);
  await request(app).post('/api/v1/me/avatar').set(own).attach('image',Buffer.from('not an image'),'x.png').expect(415);
  expect((await request(app).delete('/api/v1/me/avatar').set(own).expect(200)).body.avatar_url).toBeNull();
  expect(fs.existsSync(path.join(uploadDir,path.basename(second)))).toBe(false);

  const order=(await request(app).post('/api/v1/orders').set(own).set('Idempotency-Key',randomUUID()).send(body).expect(201)).body;
  let summary=(await request(app).get('/api/v1/me/summary').set(own).expect(200)).body;
  expect(summary).toMatchObject({order_count:1,total_spent:0,to_review_count:0,wishlist_count:0,review_count:0});
  expect(summary.orders.pending).toBe(1);
  const admin={Authorization:`Bearer ${adminToken}`};
  for (const status of ['confirmed','packing','shipping']) await request(app).patch(`/api/v1/admin/orders/${order.id}/status`).set(admin).send({status}).expect(200);
  await request(app).post(`/api/v1/orders/${order.id}/received`).set(own).expect(200);
  summary=(await request(app).get('/api/v1/me/summary').set(own).expect(200)).body;
  expect(summary.orders).toMatchObject({pending:0,completed:1});
  expect(summary.total_spent).toBe(Number(order.total_amount));
  expect(summary.to_review_count).toBe(1);
  await request(app).post('/api/v1/products/1/reviews').set(own).send({rating:5,comment:'Rất xinh'}).expect(201);
  summary=(await request(app).get('/api/v1/me/summary').set(own).expect(200)).body;
  expect(summary).toMatchObject({to_review_count:0,review_count:1});
  const reviews=(await request(app).get('/api/v1/products/1/reviews').expect(200)).body.data;
  expect(reviews.find(review=>review.user_name==='Tên mới')).toHaveProperty('user_avatar',null);
});

test('validation errors are worded in Vietnamese for customers', async () => {
  const empty=(await request(app).post('/api/v1/checkout/quote').set(headers()).send({items:[]}).expect(400)).body;
  expect(empty.errors[0].message).toBe('Danh sách đang trống.');
  const gender=(await request(app).patch('/api/v1/me').set(headers()).send({name:'Khách A',phone:'',gender:'robot'}).expect(400)).body;
  expect(gender.errors[0].message).toBe('Giá trị không hợp lệ.');
  for (const error of [...empty.errors, ...gender.errors]) expect(error.message).not.toMatch(/Invalid|Expected|Required|must/);
});
