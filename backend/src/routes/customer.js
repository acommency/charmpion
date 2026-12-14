const router = require('express').Router();
const paymentRouter = require('express').Router();
const { z } = require('zod');
const { createHash,randomUUID,randomBytes } = require('node:crypto');
const db = require('../config/db');
const { idSchema,route,httpError,transaction } = require('../lib/http');
const { quoteSchema,orderSchema,quote,orderDetail,reserveStock,restoreStock } = require('../services/commerce');
const payments = require('../services/payments');
const { notifyOrder } = require('../services/notifications');
router.get('/coupons', route(async (req,res) => {
  const [data] = await db.execute(`SELECT c.id,c.code,c.discount_type,c.discount_value,c.min_order,c.max_discount,c.expires_at,
    EXISTS(SELECT 1 FROM coupon_uses cu JOIN orders o ON o.id=cu.order_id WHERE cu.coupon_id=c.id AND cu.user_id=? AND o.status<>'cancelled') AS used
    FROM coupons c WHERE c.is_active=1 AND (c.expires_at IS NULL OR c.expires_at>NOW())
    AND (c.max_uses IS NULL OR c.max_uses>(SELECT COUNT(*) FROM coupon_uses cu JOIN orders o ON o.id=cu.order_id WHERE cu.coupon_id=c.id AND o.status<>'cancelled')) ORDER BY c.id DESC`, [req.user.id]);
  res.json({ data:data.map(item=>({...item,used:Boolean(item.used)})) });
}));
router.post('/checkout/quote', route(async(req,res)=>res.json(await quote(db,req.user.id,quoteSchema.parse(req.body)))));
router.post('/orders', route(async(req,res)=>{
  const data=orderSchema.parse(req.body);
  const key=z.string().min(16).max(64).parse(req.get('Idempotency-Key')||randomUUID());
  const hash=createHash('sha256').update(JSON.stringify(data)).digest('hex');
  const result=await transaction(async connection=>{
    await connection.execute('SELECT id FROM users WHERE id=? FOR UPDATE',[req.user.id]);
    const [[existing]]=await connection.execute('SELECT id,request_hash FROM orders WHERE user_id=? AND idempotency_key=?',[req.user.id,key]);
    if(existing){ if(existing.request_hash!==hash)throw httpError(409,'Yêu cầu đặt hàng đã thay đổi. Hãy thử lại.'); return{id:existing.id,created:false}; }
    if(data.payment_method==='vietqr'&&!payments.configured())throw httpError(503,'Cửa hàng chưa bật thanh toán chuyển khoản. Bạn có thể chọn COD.');
    const summary=await quote(connection,req.user.id,data,true);
    if(data.expected_total!==undefined&&data.expected_total!==summary.total_amount)throw httpError(409,'Giá hoặc voucher vừa thay đổi. Vui lòng kiểm tra lại tổng thanh toán.');
    if(data.payment_method==='vietqr'&&summary.total_amount<2000)throw httpError(400,'Thanh toán QR cần giá trị tối thiểu 2.000đ.');
    const code=`CH${Date.now().toString(36).toUpperCase()}${randomBytes(4).toString('hex').toUpperCase()}`;
    const [order]=await connection.execute(`INSERT INTO orders(user_id,order_code,total_amount,subtotal_amount,discount_amount,shipping_fee,coupon_code,payment_method,
      shipping_name,shipping_phone,shipping_address,idempotency_key,request_hash) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?)`,
      [req.user.id,code,summary.total_amount,summary.subtotal_amount,summary.discount_amount,summary.shipping_fee,summary.coupon_code,data.payment_method,data.shipping_name,data.shipping_phone,data.shipping_address,key,hash]);
    for(const item of summary.items){
      await connection.execute('INSERT INTO order_items(order_id,product_id,product_name,quantity,unit_price,design_json) VALUES (?,?,?,?,?,?)',[order.insertId,item.id,item.name,item.quantity,item.price,item.design?JSON.stringify(item.design):null]);
    }
    await reserveStock(connection,summary.items);
    if(summary.coupon_id)await connection.execute('INSERT INTO coupon_uses(coupon_id,user_id,order_id) VALUES (?,?,?)',[summary.coupon_id,req.user.id,order.insertId]);
    await connection.execute('INSERT INTO order_status_history(order_id,status,note) VALUES (?,\'pending\',?)',[order.insertId,data.payment_method==='cod'?'Đã đặt hàng. Thanh toán khi nhận hàng.':'Đã đặt hàng. Đang chờ chuyển khoản.']);
    await notifyOrder(connection,order.insertId,{status:'pending'});
    return{id:order.insertId,created:true};
  });
  res.status(result.created?201:200).json(await orderDetail(result.id,req.user.id));
}));
router.get('/orders',route(async(req,res)=>{
  const {page,status}=z.object({page:z.coerce.number().int().min(1).max(10000).default(1),status:z.enum(['pending','confirmed','packing','preparing','shipping','completed','cancelled']).optional()}).parse(req.query);
  // "preparing" is how customers see confirmed and packing orders together.
  const statuses=status==='preparing'?['confirmed','packing']:status?[status]:[];
  const [data]=await db.execute(`SELECT o.id,o.order_code,o.total_amount,o.status,o.payment_method,o.payment_status,o.created_at,
    (SELECT SUM(quantity) FROM order_items WHERE order_id=o.id) AS item_count,
    (SELECT COALESCE(oi.product_name,p.name) FROM order_items oi LEFT JOIN products p ON p.id=oi.product_id WHERE oi.order_id=o.id ORDER BY oi.id LIMIT 1) AS first_product,
    (SELECT p.image_url FROM order_items oi LEFT JOIN products p ON p.id=oi.product_id WHERE oi.order_id=o.id ORDER BY oi.id LIMIT 1) AS first_image,
    (SELECT oi.design_json IS NOT NULL FROM order_items oi WHERE oi.order_id=o.id ORDER BY oi.id LIMIT 1) AS first_is_design
    FROM orders o WHERE o.user_id=? ${statuses.length?`AND o.status IN (${statuses.map(()=>'?').join(',')})`:''} ORDER BY o.id DESC LIMIT 21 OFFSET ?`,[req.user.id,...statuses,(page-1)*20]);
  res.json({data:data.slice(0,20),has_more:data.length>20});
}));
router.get('/orders/:id',route(async(req,res)=>res.json(await orderDetail(idSchema.parse(req.params.id),req.user.id))));
router.post('/orders/:id/payment',route(async(req,res)=>{
  const record=await payments.paymentLink(idSchema.parse(req.params.id),req.user.id);
  res.json({checkout_url:record.checkout_url,qr_code:record.qr_code,account_number:record.account_number,account_name:record.account_name,description:record.description,bank_bin:record.bank_bin});
}));
router.post('/orders/:id/payment/sync',route(async(req,res)=>{
  const id=idSchema.parse(req.params.id); await payments.syncPayment(id,req.user.id); res.json(await orderDetail(id,req.user.id));
}));
router.post('/orders/:id/cancel',route(async(req,res)=>{
  const id=idSchema.parse(req.params.id),order=await orderDetail(id,req.user.id);
  if(order.status==='cancelled')return res.json(order);
  if(!order.can_cancel)throw httpError(409,'Chỉ có thể tự hủy đơn đang chờ xác nhận và chưa thanh toán.');
  if(order.payment_method==='vietqr')await payments.cancelPayment(id);
  await transaction(async connection=>{
    await connection.execute('SELECT id FROM users WHERE id=? FOR UPDATE',[req.user.id]);
    const [[current]]=await connection.execute('SELECT status,payment_status FROM orders WHERE id=? AND user_id=? FOR UPDATE',[id,req.user.id]);
    if(current.status==='cancelled')return;
    if(current.status!=='pending'||current.payment_status!=='unpaid')throw httpError(409,'Đơn hàng vừa thay đổi. Hãy tải lại.');
    await restoreStock(connection,id);
    await connection.execute('UPDATE orders SET status=\'cancelled\' WHERE id=?',[id]);
    await connection.execute('INSERT INTO order_status_history(order_id,status,note,changed_by) VALUES (?,\'cancelled\',?,?)',[id,'Khách hàng đã hủy đơn.',req.user.id]);
  });
  res.json(await orderDetail(id,req.user.id));
}));
router.post('/orders/:id/received',route(async(req,res)=>{
  const id=idSchema.parse(req.params.id);
  await transaction(async connection=>{
    const [[order]]=await connection.execute('SELECT status FROM orders WHERE id=? AND user_id=? FOR UPDATE',[id,req.user.id]);
    if(!order)throw httpError(404,'Không tìm thấy đơn hàng.');
    if(order.status==='completed')return;
    if(order.status!=='shipping')throw httpError(409,'Đơn hàng chưa ở trạng thái đang giao.');
    await connection.execute('UPDATE orders SET status=\'completed\' WHERE id=?',[id]);
    await connection.execute('UPDATE shipments SET delivered_at=NOW() WHERE order_id=?',[id]);
    await connection.execute('INSERT INTO order_status_history(order_id,status,note,changed_by) VALUES (?,\'completed\',?,?)',[id,'Khách hàng đã xác nhận nhận hàng.',req.user.id]);
  });
  res.json(await orderDetail(id,req.user.id));
}));
paymentRouter.post('/payos/webhook',route(async(req,res)=>{await payments.handleWebhook(req.body);res.json({success:true});}));
for(const path of ['/return','/cancel'])paymentRouter.get(path,(_req,res)=>res.type('html').send('<!doctype html><html lang="vi"><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>Charmpion</title><body style="font-family:sans-serif;padding:32px"><h1>Charmpion</h1><p>Vui lòng trở lại app để kiểm tra đơn hàng. Trạng thái thanh toán được xác nhận trực tiếp từ payOS.</p></body></html>'));
module.exports={customerRouter:router,paymentRouter};
