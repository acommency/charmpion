require('dotenv').config();
const fs = require('node:fs');
const path = require('node:path');
const os = require('node:os');
const { randomUUID } = require('node:crypto');
const mysql = require('mysql2/promise');
const request = require('supertest');

const database = `charmpion_catalog_test_${process.pid}`;
const uploadDirectory = path.join(os.tmpdir(), `charmpion-catalog-photos-${process.pid}`);
process.env.DB_NAME = database;
process.env.UPLOAD_DIR = uploadDirectory;
process.env.JWT_SECRET = 'catalogue-test-not-live';
process.env.GOOGLE_WEB_CLIENT_ID = '';
process.env.PAYOS_CLIENT_ID = '';
const db = require('../src/config/db');
const app = require('../src/app');
const migrate = require('../src/scripts/migrate');
const { importCatalog, loadCatalog } = require('../src/scripts/import-charmpion-catalog');
let root, token, oldOrder, catalogProducts;
const shipping = { shipping_name: 'Khách thử', shipping_phone: '0901234567', shipping_address: '12 Địa chỉ kiểm thử', payment_method: 'cod' };

beforeAll(async () => {
  root = await mysql.createConnection({ host: process.env.DB_HOST, port: Number(process.env.DB_PORT),
    user: process.env.DB_USER, password: process.env.DB_PASSWORD, multipleStatements: true, allowPublicKeyRetrieval: true });
  const schema = fs.readFileSync(path.join(__dirname, '../sql/schema.sql'), 'utf8')
    .replace('CREATE DATABASE IF NOT EXISTS charmpion', `CREATE DATABASE IF NOT EXISTS ${database}`)
    .replace('USE charmpion;', `USE ${database};`);
  await root.query(schema);
  await migrate();
  await migrate();
  const registered = await request(app).post('/api/v1/auth/register')
    .send({ name: 'Khách thử', email: 'catalogue@charmpion.test', password: 'CatalogueTest123' }).expect(201);
  token = registered.body.token;
  oldOrder = (await request(app).post('/api/v1/orders').set('Authorization', `Bearer ${token}`)
    .set('Idempotency-Key', randomUUID()).send({ ...shipping, items: [{ product_id: 1, quantity: 1 }] }).expect(201)).body;
}, 30000);

afterAll(async () => {
  await db.end();
  if (root && /^charmpion_catalog_test_\d+$/.test(database)) {
    await root.query(`DROP DATABASE IF EXISTS ${database}`);
    await root.end();
  }
  const resolved = path.resolve(uploadDirectory);
  if (resolved.startsWith(path.resolve(os.tmpdir()) + path.sep) && path.basename(resolved) === `charmpion-catalog-photos-${process.pid}`) {
    fs.rmSync(resolved, { recursive: true, force: true });
  }
});

test('the PDF catalogue replaces shop products with exact names, prices, descriptions and all 23 photos', async () => {
  const result = await importCatalog();
  expect(result).toMatchObject({ products: 10, photos: 23, removedFromShop: 4, preservedOrders: 1 });
  const response = await request(app).get('/api/v1/products?in_stock=1').expect(200);
  catalogProducts = response.body.data;
  expect(catalogProducts).toHaveLength(10);
  const { manifest } = loadCatalog();
  let photos = 0;
  for (const source of manifest.products) {
    const saved = catalogProducts.find(p => p.slug === source.slug);
    expect(saved).toMatchObject({ name: source.name, price: source.price, description: source.description, stock: null });
    const detail = (await request(app).get(`/api/v1/products/${saved.id}`).expect(200)).body;
    expect(detail.images).toEqual(source.images.map(name => `/uploads/${name}`));
    photos += detail.images.length;
    await request(app).get(detail.image_url).expect(200).expect('Content-Type', /image\/webp/);
  }
  expect(photos).toBe(23);
  await request(app).get('/api/v1/products/1').expect(404);
  const history = (await request(app).get(`/api/v1/orders/${oldOrder.id}`)
    .set('Authorization', `Bearer ${token}`).expect(200)).body;
  expect(history.items).toEqual(oldOrder.items);
  expect(history.total_amount).toBe(oldOrder.total_amount);
  expect((await request(app).get('/api/v1/categories')).body.data.map(c => c.slug).sort())
    .toEqual(['day-deo-handmade', 'kep-toc', 'vong-tay']);
});

test('available products without a quantity can be ordered and cancelled without creating stock counts', async () => {
  const product = catalogProducts[0];
  const data = { ...shipping, items: [{ product_id: product.id, quantity: 3 }] };
  const order = (await request(app).post('/api/v1/orders').set('Authorization', `Bearer ${token}`)
    .set('Idempotency-Key', randomUUID()).send(data).expect(201)).body;
  expect(Number(order.subtotal_amount)).toBe(product.price * 3);
  expect((await db.execute('SELECT stock FROM products WHERE id=?', [product.id]))[0][0].stock).toBeNull();
  await request(app).post(`/api/v1/orders/${order.id}/cancel`).set('Authorization', `Bearer ${token}`).expect(200);
  expect((await db.execute('SELECT stock FROM products WHERE id=?', [product.id]))[0][0].stock).toBeNull();
  await db.execute('UPDATE products SET stock=0 WHERE id=?', [product.id]);
  await request(app).post('/api/v1/checkout/quote').set('Authorization', `Bearer ${token}`)
    .send({ items: data.items }).expect(409);
  expect((await request(app).get('/api/v1/products?in_stock=1')).body.data.some(p => p.id === product.id)).toBe(false);
  await db.execute('UPDATE products SET stock=NULL WHERE id=?', [product.id]);
});

test('reimporting the same PDF catalogue preserves product ids and does not duplicate photos or old orders', async () => {
  expect((await importCatalog()).removedFromShop).toBe(0);
  const current = (await request(app).get('/api/v1/products')).body.data;
  expect(current.map(p => p.id).sort()).toEqual(catalogProducts.map(p => p.id).sort());
  expect((await db.query('SELECT COUNT(*) AS total FROM product_images WHERE product_id IN (?)', [current.map(p => p.id)]))[0][0].total).toBe(13);
  expect((await request(app).get(`/api/v1/orders/${oldOrder.id}`).set('Authorization', `Bearer ${token}`)).body.items).toEqual(oldOrder.items);
});
