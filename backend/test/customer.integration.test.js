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
