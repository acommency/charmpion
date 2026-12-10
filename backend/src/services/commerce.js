const { z } = require('zod');
const db = require('../config/db');
const { httpError } = require('../lib/http');
const studio = require('./studio');
const productItemSchema = z.object({ product_id: z.number().int().positive().safe(), quantity: z.number().int().min(1).max(99) });
const designItemSchema = z.object({
  design: z.object({ kind: z.string().max(30), pieces: z.array(z.number().int().min(0).max(99)).min(1).max(studio.MAX_PIECES) }),
  quantity: z.number().int().min(1).max(20),
});
const itemSchema = z.union([productItemSchema, designItemSchema]);
const quoteSchema = z.object({ items: z.array(itemSchema).min(1).max(100), coupon_code: z.string().trim().toUpperCase().max(50).optional().default('') });
const orderSchema = quoteSchema.extend({
  shipping_name: z.string().trim().min(2).max(100),
  shipping_phone: z.string().trim().regex(/^\+?[0-9 ()-]{8,20}$/, 'Số điện thoại không hợp lệ.'),
  shipping_address: z.string().trim().min(5).max(2000), payment_method: z.enum(['cod', 'vietqr']),
  expected_total: z.number().int().nonnegative().optional(),
});
function discountFor(coupon, subtotal) {
  if (subtotal < Number(coupon.min_order)) throw httpError(400, 'Đơn hàng chưa đạt giá trị tối thiểu của voucher.');
  let discount = coupon.discount_type === 'percent' ? Math.floor(subtotal * Number(coupon.discount_value) / 100) : Number(coupon.discount_value);
  if (coupon.max_discount !== null) discount = Math.min(discount, Number(coupon.max_discount));
  return Math.max(0, Math.min(subtotal, discount));
}
async function quote(executor, userId, data, lock = false) {
  const quantities = new Map();
  const items = [];
  let subtotal = 0;
  for (const item of data.items) {
    if (item.design) {
      const priced = studio.priceDesign(item.design);
      subtotal += priced.price * item.quantity;
      items.push({ id: null, name: priced.name, price: priced.price, quantity: item.quantity, image_url: null, design: priced.design });
    } else quantities.set(item.product_id, (quantities.get(item.product_id) || 0) + item.quantity);
  }
  for (const [id, quantity] of [...quantities].sort(([a], [b]) => a-b)) {
    if (quantity > 99) throw httpError(400, 'Mỗi sản phẩm được mua tối đa 99 món.');
    const [[product]] = await executor.execute(`SELECT id,name,price,stock,image_url FROM products WHERE id=? AND is_active=1 ${lock ? 'FOR UPDATE' : ''}`, [id]);
    if (!product || product.stock < quantity) throw httpError(409, 'Sản phẩm không còn đủ hàng. Hãy cập nhật giỏ hàng.');
    const price = Number(product.price);
    subtotal += price * quantity;
    items.push({ ...product, price, quantity });
  }
  if (subtotal > 999999999999) throw httpError(400, 'Tổng giá trị đơn hàng vượt giới hạn.');
  let coupon = null, discount = 0;
  if (data.coupon_code) {
    [[coupon]] = await executor.execute(`SELECT *, (expires_at IS NULL OR expires_at>NOW()) AS valid_date FROM coupons WHERE code=? ${lock ? 'FOR UPDATE' : ''}`, [data.coupon_code]);
    if (!coupon || !coupon.is_active || !coupon.valid_date) throw httpError(400, 'Voucher không tồn tại hoặc đã hết hạn.');
    const [[usage]] = await executor.execute(`SELECT COUNT(*) AS total, COALESCE(SUM(cu.user_id=?),0) AS user_count
      FROM coupon_uses cu JOIN orders o ON o.id=cu.order_id WHERE cu.coupon_id=? AND o.status<>'cancelled' ${lock ? 'FOR UPDATE' : ''}`, [userId, coupon.id]);
    if (usage.user_count > 0) throw httpError(400, 'Bạn đã sử dụng voucher này.');
    if (coupon.max_uses !== null && usage.total >= coupon.max_uses) throw httpError(400, 'Voucher đã hết lượt sử dụng.');
    discount = discountFor(coupon, subtotal);
  }
  return { items, subtotal_amount: subtotal, discount_amount: discount, total_amount: subtotal-discount,
    coupon_code: coupon?.code || null, coupon_id: coupon?.id || null };
}
async function orderDetail(id, userId, executor = db) {
  const [[order]] = await executor.execute(`SELECT id,order_code,total_amount,subtotal_amount,discount_amount,coupon_code,
    status,payment_method,payment_status,shipping_name,shipping_phone,shipping_address,created_at FROM orders WHERE id=? AND user_id=?`, [id, userId]);
  if (!order) throw httpError(404, 'Không tìm thấy đơn hàng.');
  const [items] = await executor.execute(`SELECT oi.product_id,COALESCE(oi.product_name,p.name) AS name,oi.quantity,oi.unit_price,p.image_url,oi.design_json AS design
    FROM order_items oi LEFT JOIN products p ON p.id=oi.product_id WHERE oi.order_id=? ORDER BY oi.id`, [id]);
  const [history] = await executor.execute('SELECT status,note,created_at FROM order_status_history WHERE order_id=? ORDER BY id', [id]);
  const [[shipment]] = await executor.execute('SELECT carrier,tracking_code,shipped_at,delivered_at FROM shipments WHERE order_id=? ORDER BY id DESC LIMIT 1', [id]);
  return { ...order, items, history, shipment: shipment || null,
    can_cancel: order.status === 'pending' && order.payment_status === 'unpaid', can_confirm_received: order.status === 'shipping' };
}
module.exports = { quoteSchema, orderSchema, quote, orderDetail, discountFor };
