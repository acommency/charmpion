const http = require('node:http');
const request = require('supertest');
const { createGateway } = require('../src/webhook-gateway');

let upstream, gateway, received, upstreamStatus;
beforeAll(async () => {
  upstream = http.createServer((req, res) => {
    received.push({ path: req.url, method: req.method, headers: req.headers });
    req.resume();
    req.on('end', () => {
      res.writeHead(upstreamStatus, { 'Content-Type': 'application/json', 'Set-Cookie': 'private-secret' });
      res.end(JSON.stringify({ account: 'private-account', token: 'private-token', orders: ['private-order'] }));
    });
  });
  await new Promise(resolve => upstream.listen(0, '127.0.0.1', resolve));
  gateway = createGateway({ backendPort: upstream.address().port });
});
beforeEach(() => { received = []; upstreamStatus = 200; });
afterAll(async () => { await new Promise(resolve => upstream.close(resolve)); });

test('private API routes and alternative methods cannot reach the backend', async () => {
  for (const path of ['/api/v1/me', '/api/v1/orders', '/api/v1/products', '/api/v1/config', '/api/v1/admin/orders', '/api/v1/payments/payos/webhook']) {
    await request(gateway).get(path).expect(404);
  }
  await request(gateway).post('/api/v1/orders').send({}).expect(404);
  await request(gateway).post('/api/v1/payments/payos/webhook/../../me').send({}).expect(404);
  expect(received).toHaveLength(0);
});
test('health and result pages are static and contain no backend data', async () => {
  const health = await request(gateway).get('/api/v1/health').expect(200);
  expect(health.body.app).toBe('charmpion-webhook-gateway');
  const page = await request(gateway).get('/api/v1/payments/return?status=PAID&secret=private-token').expect(200);
  expect(page.text).not.toContain('private-token');
  expect(received).toHaveLength(0);
});
test('only the fixed webhook receives JSON; credentials and response data never pass through', async () => {
  const response = await request(gateway).post('/api/v1/payments/payos/webhook')
    .set('Authorization', 'Bearer private-token').set('Cookie', 'private-cookie').send({ signature: 'test' }).expect(200);
  expect(received).toHaveLength(1);
  expect(received[0].path).toBe('/api/v1/payments/payos/webhook');
  expect(received[0].headers.authorization).toBeUndefined();
  expect(received[0].headers.cookie).toBeUndefined();
  expect(response.body).toEqual({ success: true });
  expect(response.headers['set-cookie']).toBeUndefined();
  upstreamStatus = 400;
  const rejected = await request(gateway).post('/api/v1/payments/payos/webhook').send({}).expect(400);
  expect(rejected.body).toEqual({ success: false });
});
test('non-JSON and oversized webhook payloads are rejected locally', async () => {
  await request(gateway).post('/api/v1/payments/payos/webhook').type('text').send('text').expect(415);
  await request(gateway).post('/api/v1/payments/payos/webhook').send({ content: 'x'.repeat(65536) }).expect(413);
  expect(received).toHaveLength(0);
});
