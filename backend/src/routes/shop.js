const { z } = require('zod');
const db = require('../config/db');
const { idSchema, route, httpError, transaction, contains } = require('../lib/http');

const publicRouter = require('express').Router();
const memberRouter = require('express').Router();

const productColumns = `p.id,p.name,p.slug,p.description,p.price,p.image_url,p.stock,c.name AS category,c.slug AS category_slug,
  COALESCE(r.rating,0) AS rating,COALESCE(r.review_count,0) AS review_count,COALESCE(s.sold,0) AS sold_count`;
const productJoins = `LEFT JOIN categories c ON c.id=p.category_id
  LEFT JOIN (SELECT product_id,ROUND(AVG(rating),1) AS rating,COUNT(*) AS review_count FROM reviews GROUP BY product_id) r ON r.product_id=p.id
  LEFT JOIN (SELECT oi.product_id,SUM(oi.quantity) AS sold FROM order_items oi JOIN orders o ON o.id=oi.order_id
    WHERE o.status<>'cancelled' GROUP BY oi.product_id) s ON s.product_id=p.id`;
const normalize = product => ({ ...product, price: Number(product.price), rating: Number(product.rating),
  review_count: Number(product.review_count), sold_count: Number(product.sold_count) });

const sorts = {
  newest: 'p.created_at DESC,p.id DESC',
  price_asc: 'p.price ASC,p.id DESC',
  price_desc: 'p.price DESC,p.id DESC',
  best_selling: 'sold_count DESC,p.id DESC',
  rating: 'rating DESC,review_count DESC,p.id DESC',
};
const listSchema = z.object({
  search: z.string().trim().max(100).optional().default(''),
  category: z.string().trim().max(120).optional().default(''),
  min_price: z.coerce.number().int().nonnegative().optional(),
  max_price: z.coerce.number().int().nonnegative().optional(),
  sort: z.enum(Object.keys(sorts)).optional().default('newest'),
  in_stock: z.enum(['1', 'true']).optional(),
});

publicRouter.get('/products', route(async (req, res) => {
  const query = listSchema.parse(req.query);
  const where = ['p.is_active=1'], params = [];
  if (query.search) { where.push('(p.name LIKE ? OR p.description LIKE ?)'); params.push(contains(query.search), contains(query.search)); }
  if (query.category) { where.push('c.slug=?'); params.push(query.category); }
  if (query.min_price !== undefined) { where.push('p.price>=?'); params.push(query.min_price); }
  if (query.max_price !== undefined) { where.push('p.price<=?'); params.push(query.max_price); }
  if (query.in_stock) where.push('p.stock>0');
  const [data] = await db.execute(`SELECT ${productColumns} FROM products p ${productJoins}
    WHERE ${where.join(' AND ')} ORDER BY ${sorts[query.sort]} LIMIT 500`, params);
  res.json({ data: data.map(normalize) });
}));

publicRouter.get('/products/:id', route(async (req, res) => {
  const id = idSchema.parse(req.params.id);
  const [[product]] = await db.execute(`SELECT ${productColumns} FROM products p ${productJoins} WHERE p.id=? AND p.is_active=1`, [id]);
  if (!product) throw httpError(404, 'Sản phẩm không còn được bán.');
  const [images] = await db.execute('SELECT image_url FROM product_images WHERE product_id=? ORDER BY sort_order,id', [id]);
  const [related] = await db.execute(`SELECT ${productColumns} FROM products p ${productJoins}
    WHERE p.is_active=1 AND p.id<>? AND p.category_id<=>(SELECT category_id FROM products WHERE id=?) ORDER BY sold_count DESC,p.id DESC LIMIT 8`, [id, id]);
  res.json({ ...normalize(product), images: [...new Set([product.image_url, ...images.map(image => image.image_url)].filter(Boolean))],
    related: related.map(normalize) });
}));

publicRouter.get('/products/:id/reviews', route(async (req, res) => {
  const id = idSchema.parse(req.params.id);
  const [data] = await db.execute(`SELECT r.id,r.rating,r.comment,r.created_at,r.updated_at,u.name AS user_name,u.avatar_url AS user_avatar
    FROM reviews r JOIN users u ON u.id=r.user_id WHERE r.product_id=? ORDER BY COALESCE(r.updated_at,r.created_at) DESC,r.id DESC LIMIT 100`, [id]);
  const [rows] = await db.execute('SELECT rating,COUNT(*) AS total FROM reviews WHERE product_id=? GROUP BY rating', [id]);
  const distribution = { 1: 0, 2: 0, 3: 0, 4: 0, 5: 0 };
  let count = 0, sum = 0;
  for (const row of rows) { distribution[row.rating] = Number(row.total); count += Number(row.total); sum += row.rating * Number(row.total); }
  res.json({ summary: { average: count ? Math.round(sum / count * 10) / 10 : 0, count, distribution }, data });
}));

publicRouter.get('/banners', route(async (_req, res) => {
  const [data] = await db.execute('SELECT id,title,image_url,target_url FROM banners WHERE is_active=1 ORDER BY sort_order,id');
  res.json({ data });
}));

// Reviews: only customers who received the product may review it, once (later posts edit the review).
async function canReview(userId, productId) {
  const [[row]] = await db.execute(`SELECT EXISTS(SELECT 1 FROM order_items oi JOIN orders o ON o.id=oi.order_id
    WHERE o.user_id=? AND o.status='completed' AND oi.product_id=?) AS ok`, [userId, productId]);
  return Boolean(row.ok);
}
memberRouter.get('/products/:id/my-review', route(async (req, res) => {
  const id = idSchema.parse(req.params.id);
  const [[review]] = await db.execute('SELECT id,rating,comment,created_at,updated_at FROM reviews WHERE user_id=? AND product_id=?', [req.user.id, id]);
  res.json({ can_review: await canReview(req.user.id, id), review: review || null });
}));
const reviewSchema = z.object({ rating: z.number().int().min(1).max(5), comment: z.string().trim().max(1000).optional().default('') });
memberRouter.post('/products/:id/reviews', route(async (req, res) => {
  const id = idSchema.parse(req.params.id);
  const data = reviewSchema.parse(req.body);
  if (!await canReview(req.user.id, id)) throw httpError(403, 'Bạn chỉ có thể đánh giá sản phẩm sau khi đã nhận hàng.');
  await db.execute(`INSERT INTO reviews(user_id,product_id,rating,comment) VALUES (?,?,?,?)
    ON DUPLICATE KEY UPDATE rating=VALUES(rating),comment=VALUES(comment),updated_at=NOW()`, [req.user.id, id, data.rating, data.comment || null]);
  const [[review]] = await db.execute('SELECT id,rating,comment,created_at,updated_at FROM reviews WHERE user_id=? AND product_id=?', [req.user.id, id]);
  res.status(201).json(review);
}));
memberRouter.delete('/products/:id/reviews', route(async (req, res) => {
  await db.execute('DELETE FROM reviews WHERE user_id=? AND product_id=?', [req.user.id, idSchema.parse(req.params.id)]);
  res.json({ success: true });
}));

// Wishlist
memberRouter.get('/wishlist', route(async (req, res) => {
  const [data] = await db.execute(`SELECT ${productColumns},w.created_at AS added_at FROM wishlists w JOIN products p ON p.id=w.product_id ${productJoins}
    WHERE w.user_id=? AND p.is_active=1 ORDER BY w.created_at DESC,w.id DESC`, [req.user.id]);
  res.json({ data: data.map(normalize) });
}));
memberRouter.post('/wishlist', route(async (req, res) => {
  const { product_id } = z.object({ product_id: z.number().int().positive().safe() }).parse(req.body);
  const [[product]] = await db.execute('SELECT id FROM products WHERE id=? AND is_active=1', [product_id]);
  if (!product) throw httpError(404, 'Sản phẩm không còn được bán.');
  await db.execute('INSERT IGNORE INTO wishlists(user_id,product_id) VALUES (?,?)', [req.user.id, product_id]);
  res.status(201).json({ product_id, wishlisted: true });
}));
memberRouter.delete('/wishlist/:productId', route(async (req, res) => {
  const productId = idSchema.parse(req.params.productId);
  await db.execute('DELETE FROM wishlists WHERE user_id=? AND product_id=?', [req.user.id, productId]);
  res.json({ product_id: productId, wishlisted: false });
}));

// Cart: the server copy follows the account across devices.
async function cartFor(userId, executor = db) {
  const [data] = await executor.execute(`SELECT p.id,p.name,p.slug,p.price,p.image_url,p.stock,ci.quantity
    FROM carts c JOIN cart_items ci ON ci.cart_id=c.id JOIN products p ON p.id=ci.product_id
    WHERE c.user_id=? AND p.is_active=1 ORDER BY ci.id`, [userId]);
  return { items: data.map(item => ({ ...item, price: Number(item.price) })) };
}
memberRouter.get('/cart', route(async (req, res) => res.json(await cartFor(req.user.id))));
const cartSchema = z.object({ items: z.array(z.object({ product_id: z.number().int().positive().safe(), quantity: z.number().int().min(1).max(99) })).max(100) });
memberRouter.put('/cart', route(async (req, res) => {
  const { items } = cartSchema.parse(req.body);
  const quantities = new Map();
  for (const item of items) quantities.set(item.product_id, Math.min(99, (quantities.get(item.product_id) || 0) + item.quantity));
  await transaction(async connection => {
    await connection.execute('INSERT INTO carts(user_id) VALUES (?) ON DUPLICATE KEY UPDATE updated_at=NOW()', [req.user.id]);
    const [[cart]] = await connection.execute('SELECT id FROM carts WHERE user_id=? FOR UPDATE', [req.user.id]);
    await connection.execute('DELETE FROM cart_items WHERE cart_id=?', [cart.id]);
    for (const [productId, quantity] of quantities) {
      const [[product]] = await connection.execute('SELECT id FROM products WHERE id=? AND is_active=1', [productId]);
      if (product) await connection.execute('INSERT INTO cart_items(cart_id,product_id,quantity) VALUES (?,?,?)', [cart.id, productId, quantity]);
    }
  });
  res.json(await cartFor(req.user.id));
}));

// In-app notifications
memberRouter.get('/notifications', route(async (req, res) => {
  const { page } = z.object({ page: z.coerce.number().int().min(1).max(1000).default(1) }).parse(req.query);
  const [data] = await db.execute(`SELECT id,title,body,order_id,is_read,created_at FROM notifications
    WHERE user_id=? ORDER BY id DESC LIMIT 31 OFFSET ?`, [req.user.id, (page - 1) * 30]);
  const [[unread]] = await db.execute('SELECT COUNT(*) AS total FROM notifications WHERE user_id=? AND is_read=0', [req.user.id]);
  res.json({ data: data.slice(0, 30).map(n => ({ ...n, is_read: Boolean(n.is_read) })), has_more: data.length > 30, unread_count: Number(unread.total) });
}));
memberRouter.get('/notifications/unread-count', route(async (req, res) => {
  const [[unread]] = await db.execute('SELECT COUNT(*) AS total FROM notifications WHERE user_id=? AND is_read=0', [req.user.id]);
  res.json({ unread_count: Number(unread.total) });
}));
memberRouter.post('/notifications/read', route(async (req, res) => {
  const { id } = z.object({ id: z.number().int().positive().safe().optional() }).parse(req.body || {});
  if (id) await db.execute('UPDATE notifications SET is_read=1 WHERE id=? AND user_id=?', [id, req.user.id]);
  else await db.execute('UPDATE notifications SET is_read=1 WHERE user_id=? AND is_read=0', [req.user.id]);
  res.json({ success: true });
}));

// Design kinds and the charms on sale, in the order the admin chose.
publicRouter.get('/studio/catalog', route(async (_req, res) => {
  res.json(await require('../services/studio').catalog());
}));

module.exports = { publicShopRouter: publicRouter, memberShopRouter: memberRouter };
