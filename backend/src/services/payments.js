const { PayOS } = require('@payos/node');
const db = require('../config/db');
const { httpError, transaction } = require('../lib/http');
let client;
function configured() {
  return Boolean(process.env.PAYOS_CLIENT_ID && process.env.PAYOS_API_KEY && process.env.PAYOS_CHECKSUM_KEY && /^https:\/\//.test(process.env.PUBLIC_BASE_URL || ''));
}
function getClient() {
  if (!configured()) throw httpError(503, 'Cửa hàng chưa bật thanh toán chuyển khoản. Bạn có thể chọn COD.');
  client ||= new PayOS({ clientId: process.env.PAYOS_CLIENT_ID, apiKey: process.env.PAYOS_API_KEY,
    checksumKey: process.env.PAYOS_CHECKSUM_KEY, timeout: 12000, maxRetries: 1, logLevel: 'off' });
  return client;
}
async function gateway(work) {
  try { return await work(getClient()); }
  catch (error) {
    if (error.status === 503) throw error;
    throw httpError(502, 'Chưa kết nối được cổng thanh toán. Đơn hàng vẫn được lưu, vui lòng thử lại.');
  }
}
async function paymentLink(id, userId) {
  getClient();
  const request = await transaction(async connection => {
    const [[order]] = await connection.execute('SELECT * FROM orders WHERE id=? AND user_id=? FOR UPDATE', [id, userId]);
    if (!order) throw httpError(404, 'Không tìm thấy đơn hàng.');
    if (order.payment_method !== 'vietqr' || order.status === 'cancelled' || order.payment_status !== 'unpaid') throw httpError(409, 'Đơn hàng này không cần thanh toán chuyển khoản.');
    let [[record]] = await connection.execute('SELECT * FROM payment_requests WHERE order_id=?', [id]);
    if (!record) {
      const code = Date.now() * 100 + require('node:crypto').randomInt(100);
      await connection.execute('INSERT INTO payment_requests(order_id,provider_order_code) VALUES (?,?)', [id, code]);
      [[record]] = await connection.execute('SELECT * FROM payment_requests WHERE order_id=?', [id]);
    }
    return { record, order };
  });
  if (request.record.checkout_url) return request.record;
  const amount = Number(request.order.total_amount), code = Number(request.record.provider_order_code);
  const description = `CH${Number(id).toString(36).toUpperCase()}`.slice(0,9);
  const data = await gateway(async payos => {
    try {
      return await payos.paymentRequests.create({ orderCode: code, amount, description,
        buyerName: request.order.shipping_name, buyerPhone: request.order.shipping_phone,
        returnUrl: new URL('/api/v1/payments/return', process.env.PUBLIC_BASE_URL).href,
        cancelUrl: new URL('/api/v1/payments/cancel', process.env.PUBLIC_BASE_URL).href });
    } catch (error) {
      const existing = await payos.paymentRequests.get(code);
      if (!existing.id || Number(existing.amount) !== amount || Number(existing.orderCode) !== code) throw error;
      return { ...existing, paymentLinkId: existing.id, checkoutUrl: `https://pay.payos.vn/web/${encodeURIComponent(existing.id)}` };
    }
  });
  if (Number(data.amount) !== amount || Number(data.orderCode) !== code || !data.paymentLinkId || !/^https:\/\/(pay\.payos\.vn|payos\.vn)\//.test(data.checkoutUrl || '')) throw httpError(502, 'Thông tin từ cổng thanh toán chưa hợp lệ.');
  await db.execute(`UPDATE payment_requests SET payment_link_id=?,checkout_url=?,qr_code=?,account_number=?,account_name=?,bank_bin=?,description=?,provider_status=? WHERE id=?`,
    [data.paymentLinkId,data.checkoutUrl,data.qrCode||null,data.accountNumber||null,data.accountName||null,data.bin||null,description,data.status||'PENDING',request.record.id]);
  const [[record]] = await db.execute('SELECT * FROM payment_requests WHERE id=?', [request.record.id]);
  return record;
}
async function recordVerifiedPayment(request, remote) {
  if (Number(remote.orderCode) !== Number(request.provider_order_code) || (request.payment_link_id && remote.id !== request.payment_link_id)) throw httpError(400, 'Mã thanh toán không khớp.');
  return transaction(async connection => {
    const [[order]] = await connection.execute('SELECT * FROM orders WHERE id=? FOR UPDATE', [request.order_id]);
    if (!order || order.payment_method !== 'vietqr') throw httpError(400, 'Đơn thanh toán không hợp lệ.');
    if (Number(remote.amount) !== Number(order.total_amount)) throw httpError(400, 'Số tiền thanh toán không khớp đơn hàng.');
    await connection.execute('UPDATE payment_requests SET provider_status=?,last_checked_at=NOW() WHERE id=?', [remote.status, request.id]);
    if (remote.status !== 'PAID' || !Number.isSafeInteger(Number(remote.amountPaid)) || Number(remote.amountPaid) < Number(order.total_amount) || Number(remote.amountRemaining) !== 0) return false;
    if (order.payment_status === 'paid') return true;
    if (order.payment_status !== 'unpaid') throw httpError(409, 'Đơn thanh toán cần được cửa hàng kiểm tra.');
    const status = order.status === 'pending' ? 'confirmed' : order.status;
    await connection.execute('UPDATE orders SET payment_status=\'paid\',status=? WHERE id=?', [status,order.id]);
    await connection.execute(`INSERT INTO payments(order_id,method,amount,reference,status,confirmed_at,provider_reference) VALUES (?,'vietqr',?,?,'confirmed',NOW(),?)`,
      [order.id,order.total_amount,String(remote.id).slice(0,100),`payos:${remote.id}`]);
    const note = order.status === 'cancelled' ? 'Đã nhận chuyển khoản sau khi hủy đơn. Vui lòng liên hệ cửa hàng để hoàn tiền.' : 'payOS đã xác nhận nhận đủ tiền. Thanh toán thành công.';
    await connection.execute('INSERT INTO order_status_history(order_id,status,note) VALUES (?,?,?)', [order.id,status,note]);
    await require('./notifications').notifyOrder(connection, order.id, { title: 'Thanh toán thành công', body: note });
    return true;
  });
}
async function syncPayment(orderId, userId) {
  const [[order]] = await db.execute('SELECT id,payment_status,payment_method FROM orders WHERE id=? AND user_id=?', [orderId,userId]);
  if (!order) throw httpError(404, 'Không tìm thấy đơn hàng.');
  if (order.payment_status === 'paid' || order.payment_method !== 'vietqr') return;
  const [[request]] = await db.execute('SELECT * FROM payment_requests WHERE order_id=?', [orderId]);
  if (!request || (request.last_checked_at && Date.now()-new Date(request.last_checked_at).getTime()<5000)) return;
  await recordVerifiedPayment(request, await gateway(payos => payos.paymentRequests.get(Number(request.provider_order_code))));
}
async function handleWebhook(body) {
  let data;
  try { data = await getClient().webhooks.verify(body); }
  catch (error) { if (error.status===503) throw error; throw httpError(400, 'Chữ ký webhook không hợp lệ.'); }
  // Trust signed data and a server-to-server lookup, never the unsigned envelope or browser redirects.
  if (data.code!=='00' || data.currency!=='VND') return;
  const [[request]] = await db.execute('SELECT * FROM payment_requests WHERE provider_order_code=?', [data.orderCode]);
  if (!request) return; // payOS also sends registration probes for an unknown sample order.
  if (request.payment_link_id && data.paymentLinkId!==request.payment_link_id) throw httpError(400, 'Mã giao dịch không khớp.');
  await recordVerifiedPayment(request, await gateway(payos => payos.paymentRequests.get(Number(request.provider_order_code))));
}
async function cancelPayment(orderId) {
  const [[request]] = await db.execute('SELECT * FROM payment_requests WHERE order_id=?', [orderId]);
  if (!request) return;
  const remote = await gateway(payos => payos.paymentRequests.cancel(Number(request.provider_order_code), 'Khách hàng hủy đơn'));
  if (remote.status!=='CANCELLED' || Number(remote.amountPaid||0)>0) throw httpError(409, 'Đơn đã nhận tiền hoặc đang được xử lý. Vui lòng liên hệ cửa hàng để hủy.');
}
module.exports = { configured,getClient,paymentLink,syncPayment,handleWebhook,recordVerifiedPayment,cancelPayment };
