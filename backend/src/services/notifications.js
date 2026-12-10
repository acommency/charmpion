const titles = {
  pending: 'Đặt hàng thành công',
  confirmed: 'Đơn hàng đã được xác nhận',
  packing: 'Đơn hàng đang được đóng gói',
  shipping: 'Đơn hàng đang trên đường giao',
  completed: 'Đơn hàng đã hoàn tất',
  cancelled: 'Đơn hàng đã bị hủy',
};
const bodies = {
  pending: 'Cảm ơn bạn đã mua sắm tại Charmpion. Chúng mình sẽ xác nhận đơn sớm nhất.',
  confirmed: 'Cửa hàng đã xác nhận đơn và sẽ chuẩn bị hàng cho bạn.',
  packing: 'Những món charm của bạn đang được đóng gói cẩn thận.',
  shipping: 'Đơn vị vận chuyển đang giao hàng. Nhớ xác nhận khi đã nhận đủ hàng nhé.',
  completed: 'Cảm ơn bạn! Hãy để lại đánh giá cho sản phẩm để giúp người mua khác.',
  cancelled: 'Đơn hàng đã dừng xử lý. Voucher sẽ được trả lại nếu đủ điều kiện.',
};
// Writes an in-app notification for the order's owner, inside the caller's transaction.
async function notifyOrder(executor, orderId, { status, title, body } = {}) {
  const [[order]] = await executor.execute('SELECT user_id,order_code,status FROM orders WHERE id=?', [orderId]);
  if (!order) return;
  const key = status || order.status;
  await executor.execute('INSERT INTO notifications(user_id,title,body,order_id) VALUES (?,?,?,?)',
    [order.user_id, title || titles[key] || 'Cập nhật đơn hàng', `${order.order_code}: ${body || bodies[key] || ''}`.trim(), orderId]);
}
module.exports = { notifyOrder };
