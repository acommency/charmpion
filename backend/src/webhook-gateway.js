const http = require('node:http');

const webhookPath = '/api/v1/payments/payos/webhook';
const maxBodyBytes = 64 * 1024;

function json(response, status, body) {
  response.writeHead(status, { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' });
  response.end(JSON.stringify(body));
}

function createGateway({ backendPort = 3000 } = {}) {
  return http.createServer((request, response) => {
    let pathname;
    try { pathname = new URL(request.url, 'http://127.0.0.1').pathname; }
    catch { return json(response, 400, { success: false }); }

    if (request.method === 'GET' && pathname === '/api/v1/health') {
      return json(response, 200, { status: 'ok', app: 'charmpion-webhook-gateway' });
    }
    if (request.method === 'GET' && ['/', '/api/v1/payments/return', '/api/v1/payments/cancel'].includes(pathname)) {
      response.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8', 'Cache-Control': 'no-store' });
      return response.end('<!doctype html><html lang="vi"><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>Charmpion</title><body style="font-family:sans-serif;padding:32px"><h1>Charmpion</h1><p>Vui lòng trở lại ứng dụng để xem trạng thái đơn hàng. Thanh toán được xác nhận trực tiếp từ payOS.</p></body></html>');
    }

    // This is the entire public forwarding surface. Never forward arbitrary paths or HTTP methods.
    if (request.method !== 'POST' || pathname !== webhookPath) {
      request.resume();
      return json(response, 404, { message: 'Not found' });
    }
    if (!/^application\/json(?:;|$)/i.test(request.headers['content-type'] || '')) {
      request.resume();
      return json(response, 415, { success: false });
    }
    const chunks = [];
    let bytes = 0;
    request.on('data', chunk => {
      bytes += chunk.length;
      if (bytes > maxBodyBytes) {
        chunks.length = 0;
        if (!response.writableEnded) json(response, 413, { success: false });
      } else if (!response.writableEnded) chunks.push(chunk);
    });
    request.on('error', () => {
      if (!response.writableEnded) json(response, 400, { success: false });
    });
    request.on('end', () => {
      if (response.writableEnded) return;
      // Only forward JSON bytes. Do not forward browser credentials, cookies, or authorization headers.
      const upstream = http.request({
        hostname: '127.0.0.1', port: backendPort, path: webhookPath, method: 'POST',
        headers: { 'Content-Type': 'application/json', 'Content-Length': bytes },
      }, upstreamResponse => {
        // Never export backend response bodies or headers, even if a backend response changes later.
        upstreamResponse.resume();
        upstreamResponse.on('end', () => {
          if (response.writableEnded) return;
          const status = upstreamResponse.statusCode || 502;
          if (status >= 200 && status < 300) return json(response, 200, { success: true });
          json(response, status >= 400 && status <= 599 ? status : 502, { success: false });
        });
        upstreamResponse.on('error', () => {
          if (!response.writableEnded) json(response, 502, { success: false });
        });
      });
      upstream.setTimeout(30000, () => upstream.destroy(new Error('Upstream timeout')));
      upstream.on('error', () => {
        if (!response.writableEnded) json(response, 502, { success: false });
      });
      upstream.end(Buffer.concat(chunks));
    });
  });
}

if (require.main === module) {
  const port = Number(process.env.WEBHOOK_GATEWAY_PORT || 3001);
  createGateway().listen(port, '127.0.0.1', () => console.log(`Charmpion payment gateway: http://127.0.0.1:${port}`));
}
module.exports = { createGateway };
