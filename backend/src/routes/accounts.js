const router = require('express').Router();
const authRouter = require('express').Router();
const bcrypt = require('bcrypt');
const { randomBytes, randomInt, createHash, timingSafeEqual } = require('node:crypto');
const rateLimit = require('express-rate-limit');
const mailer = require('../services/mailer');
const { z } = require('zod');
const db = require('../config/db');
const { idSchema, route, httpError, transaction } = require('../lib/http');
const { profile, session, verifyGoogle } = require('../services/identity');
const { saveImage, removeImage } = require('../services/uploads');

const password = z.string().min(8, 'Mật khẩu cần ít nhất 8 ký tự.').refine(value => Buffer.byteLength(value) <= 72, 'Mật khẩu quá dài.');
const email = z.string().trim().toLowerCase().email().max(190);
const phone = z.string().trim().regex(/^\+?[0-9 ()-]{8,20}$/, 'Số điện thoại không hợp lệ.');
const tokenSchema = z.object({ id_token: z.string().min(20).max(10000) });

// Brute-force protection: failed sign-ins are limited per IP and email.
const limited = (limit, message, options = {}) => rateLimit({
  windowMs: 15 * 60 * 1000, limit, standardHeaders: 'draft-7', legacyHeaders: false,
  message: { message }, ...options,
});
const emailKey = req => `${req.ip}|${String(req.body?.email || '').trim().toLowerCase().slice(0, 190)}`;
const loginLimit = limited(10, 'Bạn đã nhập sai quá nhiều lần. Vui lòng thử lại sau 15 phút.', { skipSuccessfulRequests: true, keyGenerator: emailKey });
const signupLimit = limited(20, 'Có quá nhiều yêu cầu tạo tài khoản. Vui lòng thử lại sau.');
const forgotLimit = limited(5, 'Bạn đã yêu cầu quá nhiều mã. Vui lòng thử lại sau 15 phút.', { keyGenerator: emailKey });
const resetLimit = limited(10, 'Bạn đã thử quá nhiều lần. Vui lòng thử lại sau 15 phút.', { keyGenerator: emailKey });
const hashCode = (userId, code) => createHash('sha256').update(`${userId}:${code}:${process.env.JWT_SECRET}`).digest('hex');

authRouter.post('/register', signupLimit, route(async (req, res) => {
  const data = z.object({ name: z.string().trim().min(2).max(100), email, password }).parse(req.body);
  const hash = await bcrypt.hash(data.password, 12);
  try {
    const [result] = await db.execute('INSERT INTO users(name,email,password_hash) VALUES (?,?,?)', [data.name, data.email, hash]);
    res.status(201).json(session(await profile(result.insertId)));
  } catch (error) {
    if (error.code === 'ER_DUP_ENTRY') throw httpError(409, 'Email đã được sử dụng.');
    throw error;
  }
}));
authRouter.post('/login', loginLimit, route(async (req, res) => {
  const data = z.object({ email, password: z.string().min(1).max(200) }).parse(req.body);
  const [[user]] = await db.execute('SELECT id,password_hash,password_login_enabled FROM users WHERE email=?', [data.email]);
  if (!user || !user.password_login_enabled || !(await bcrypt.compare(data.password, user.password_hash))) {
    throw httpError(401, 'Email hoặc mật khẩu không đúng.');
  }
  res.json(session(await profile(user.id)));
}));
authRouter.post('/google', signupLimit, route(async (req, res) => {
  const google = await verifyGoogle(tokenSchema.parse(req.body).id_token);
  const [[linked]] = await db.execute('SELECT id FROM users WHERE google_sub=?', [google.sub]);
  if (linked) return res.json(session(await profile(linked.id)));
  const [[existing]] = await db.execute('SELECT id FROM users WHERE email=?', [google.email]);
  if (existing) throw httpError(409, 'Email đã có tài khoản. Hãy đăng nhập bằng mật khẩu rồi liên kết Google trong Tài khoản.');
  const hash = await bcrypt.hash(randomBytes(32).toString('hex'), 12);
  try {
    const [result] = await db.execute(`INSERT INTO users(name,email,password_hash,google_sub,google_email,avatar_url,password_login_enabled)
      VALUES (?,?,?,?,?,?,0)`, [google.name.slice(0,100), google.email, hash, google.sub, google.email, google.picture]);
    res.status(201).json(session(await profile(result.insertId)));
  } catch (error) {
    if (error.code === 'ER_DUP_ENTRY') throw httpError(409, 'Tài khoản vừa thay đổi. Hãy thử đăng nhập lại.');
    throw error;
  }
}));


// Password reset with a 6-digit code sent by email. The response never says
// whether an account exists, so the endpoint cannot be used to find customers.
authRouter.post('/forgot-password', forgotLimit, route(async (req, res) => {
  const data = z.object({ email }).parse(req.body);
  const [[user]] = await db.execute('SELECT id,name,is_locked FROM users WHERE email=?', [data.email]);
  if (user && !user.is_locked) {
    const code = String(randomInt(0, 1000000)).padStart(6, '0');
    await db.execute('UPDATE password_resets SET used_at=NOW() WHERE user_id=? AND used_at IS NULL', [user.id]);
    await db.execute('INSERT INTO password_resets(user_id,code_hash,expires_at) VALUES (?,?,DATE_ADD(NOW(),INTERVAL 15 MINUTE))', [user.id, hashCode(user.id, code)]);
    await mailer.send({ to: data.email, subject: 'Mã đặt lại mật khẩu Charmpion',
      text: `Xin chào ${user.name},\n\nMã đặt lại mật khẩu của bạn là ${code}. Mã có hiệu lực trong 15 phút.\nNếu bạn không yêu cầu, hãy bỏ qua email này.\n\nCharmpion` });
  }
  res.json({ message: 'Nếu email đã đăng ký, mã đặt lại mật khẩu đã được gửi. Hãy kiểm tra hộp thư.', email_enabled: mailer.configured() });
}));
authRouter.post('/reset-password', resetLimit, route(async (req, res) => {
  const data = z.object({ email, code: z.string().trim().regex(/^\d{6}$/, 'Mã gồm 6 chữ số.'), new_password: password }).parse(req.body);
  const invalid = () => httpError(400, 'Mã không đúng hoặc đã hết hạn. Hãy yêu cầu mã mới.');
  const userId = await transaction(async connection => {
    const [[user]] = await connection.execute('SELECT id,is_locked FROM users WHERE email=?', [data.email]);
    if (!user || user.is_locked) throw invalid();
    const [[reset]] = await connection.execute(`SELECT id,code_hash,attempts FROM password_resets WHERE user_id=? AND used_at IS NULL
      AND expires_at>NOW() ORDER BY id DESC LIMIT 1 FOR UPDATE`, [user.id]);
    if (!reset || reset.attempts >= 5) throw invalid();
    const expected = Buffer.from(reset.code_hash, 'hex'), actual = Buffer.from(hashCode(user.id, data.code), 'hex');
    if (!timingSafeEqual(expected, actual)) {
      await connection.execute('UPDATE password_resets SET attempts=attempts+1 WHERE id=?', [reset.id]);
      return null;
    }
    await connection.execute('UPDATE password_resets SET used_at=NOW() WHERE id=?', [reset.id]);
    await connection.execute('UPDATE users SET password_hash=?,password_login_enabled=1 WHERE id=?', [await bcrypt.hash(data.new_password, 12), user.id]);
    return user.id;
  });
  if (!userId) throw invalid();
  res.json(session(await profile(userId)));
}));
router.get('/', route(async (req, res) => res.json(await profile(req.user.id))));
// Birthday and gender are optional: left out, they keep their value; null clears them.
const birthday = z.string().regex(/^\d{4}-\d{2}-\d{2}$/, 'Ngày sinh không hợp lệ.').refine(value => {
  const date = new Date(`${value}T00:00:00Z`);
  return !Number.isNaN(date.getTime()) && date.toISOString().startsWith(value)
    && value >= '1900-01-01' && date <= new Date();
}, 'Ngày sinh không hợp lệ.');
router.patch('/', route(async (req, res) => {
  const data = z.object({ name: z.string().trim().min(2).max(100), phone: phone.or(z.literal('')).nullable(),
    birthday: birthday.nullable().optional(), gender: z.enum(['female', 'male', 'other']).nullable().optional() }).strict().parse(req.body);
  const fields = [['name', data.name], ['phone', data.phone || null]];
  if (data.birthday !== undefined) fields.push(['birthday', data.birthday]);
  if (data.gender !== undefined) fields.push(['gender', data.gender]);
  await db.execute(`UPDATE users SET ${fields.map(([key]) => `${key}=?`).join(',')} WHERE id=?`, [...fields.map(([, value]) => value), req.user.id]);
  res.json(await profile(req.user.id));
}));

// Profile photo: uploaded to this server, replacing (and deleting) the old one.
router.post('/avatar', route(async (req, res) => {
  const url = await saveImage(req, res);
  const [[user]] = await db.execute('SELECT avatar_url FROM users WHERE id=?', [req.user.id]);
  await db.execute('UPDATE users SET avatar_url=? WHERE id=?', [url, req.user.id]);
  await removeImage(user?.avatar_url);
  res.json(await profile(req.user.id));
}));
router.delete('/avatar', route(async (req, res) => {
  const [[user]] = await db.execute('SELECT avatar_url FROM users WHERE id=?', [req.user.id]);
  await db.execute('UPDATE users SET avatar_url=NULL WHERE id=?', [req.user.id]);
  await removeImage(user?.avatar_url);
  res.json(await profile(req.user.id));
}));

// Figures for the profile page: orders per status, money spent, saved items
// and products from completed orders still waiting for a review.
router.get('/summary', route(async (req, res) => {
  const id = req.user.id;
  const [byStatus] = await db.execute('SELECT status,COUNT(*) AS total FROM orders WHERE user_id=? GROUP BY status', [id]);
  const [[spent]] = await db.execute(`SELECT COALESCE(SUM(total_amount),0) AS total FROM orders
    WHERE user_id=? AND status<>'cancelled' AND (payment_status='paid' OR status='completed')`, [id]);
  const [[wishlist]] = await db.execute('SELECT COUNT(*) AS total FROM wishlists WHERE user_id=?', [id]);
  const [[reviews]] = await db.execute('SELECT COUNT(*) AS total FROM reviews WHERE user_id=?', [id]);
  const [[toReview]] = await db.execute(`SELECT COUNT(DISTINCT oi.product_id) AS total FROM orders o
    JOIN order_items oi ON oi.order_id=o.id JOIN products p ON p.id=oi.product_id AND p.is_active=1
    LEFT JOIN reviews r ON r.user_id=o.user_id AND r.product_id=oi.product_id
    WHERE o.user_id=? AND o.status='completed' AND r.id IS NULL`, [id]);
  const orders = { pending: 0, confirmed: 0, packing: 0, shipping: 0, completed: 0, cancelled: 0 };
  for (const row of byStatus) orders[row.status] = Number(row.total);
  res.json({ orders, order_count: Object.values(orders).reduce((a, b) => a + b, 0), total_spent: Number(spent.total),
    wishlist_count: Number(wishlist.total), review_count: Number(reviews.total), to_review_count: Number(toReview.total) });
}));
router.post('/password', route(async (req, res) => {
  const data = z.object({ current_password: z.string().max(200).optional(), new_password: password }).parse(req.body);
  const [[user]] = await db.execute('SELECT password_hash,password_login_enabled FROM users WHERE id=?', [req.user.id]);
  if (!user) throw httpError(401, 'Tài khoản không còn tồn tại.');
  if (user.password_login_enabled && !(await bcrypt.compare(data.current_password || '', user.password_hash))) {
    throw httpError(400, 'Mật khẩu hiện tại chưa đúng.');
  }
  await db.execute('UPDATE users SET password_hash=?,password_login_enabled=1 WHERE id=?', [await bcrypt.hash(data.new_password, 12), req.user.id]);
  res.json({ success: true });
}));
router.post('/google', route(async (req, res) => {
  const google = await verifyGoogle(tokenSchema.parse(req.body).id_token);
  await transaction(async connection => {
    const [[current]] = await connection.execute('SELECT google_sub FROM users WHERE id=? FOR UPDATE', [req.user.id]);
    if (current.google_sub && current.google_sub !== google.sub) throw httpError(409, 'Hãy hủy liên kết Google hiện tại trước.');
    try {
      await connection.execute('UPDATE users SET google_sub=?,google_email=?,avatar_url=COALESCE(avatar_url,?) WHERE id=?', [google.sub, google.email, google.picture, req.user.id]);
    } catch (error) {
      if (error.code === 'ER_DUP_ENTRY') throw httpError(409, 'Google này đã liên kết với tài khoản khác.');
      throw error;
    }
  });
  res.json(await profile(req.user.id));
}));
router.delete('/google', route(async (req, res) => {
  const data = z.object({ password: z.string().min(1).max(200) }).parse(req.body);
  await transaction(async connection => {
    const [[user]] = await connection.execute('SELECT password_hash,password_login_enabled FROM users WHERE id=? FOR UPDATE', [req.user.id]);
    if (!user.password_login_enabled) throw httpError(409, 'Hãy thiết lập mật khẩu trước khi hủy liên kết Google.');
    if (!(await bcrypt.compare(data.password, user.password_hash))) throw httpError(400, 'Mật khẩu chưa đúng.');
    await connection.execute("UPDATE users SET google_sub=NULL,google_email=NULL,avatar_url=IF(avatar_url LIKE '/uploads/%',avatar_url,NULL) WHERE id=?", [req.user.id]);
  });
  res.json(await profile(req.user.id));
}));

// Account deletion (required by Google Play for apps with sign-up). Orders
// stay for the shop's books, so the user row is kept but stripped of the
// name, email, phone, sign-in methods and everything only the customer used.
const activeOrderStatuses = ['pending', 'confirmed', 'packing', 'shipping'];
router.post('/delete', route(async (req, res) => {
  const data = z.object({ password: z.string().max(200).optional(), id_token: z.string().min(20).max(10000).optional() }).parse(req.body);
  const [[current]] = await db.execute('SELECT role,password_hash,password_login_enabled,google_sub,avatar_url FROM users WHERE id=?', [req.user.id]);
  if (!current) throw httpError(401, 'Tài khoản không còn tồn tại.');
  if (current.role === 'admin') throw httpError(409, 'Tài khoản quản trị không thể tự xóa. Hãy nhờ quản trị viên khác gỡ quyền quản trị trước.');
  if (current.password_login_enabled) {
    if (!(await bcrypt.compare(data.password || '', current.password_hash))) throw httpError(400, 'Mật khẩu chưa đúng.');
  } else {
    if (!data.id_token) throw httpError(400, 'Hãy xác nhận lại bằng tài khoản Google.');
    const google = await verifyGoogle(data.id_token);
    if (google.sub !== current.google_sub) throw httpError(400, 'Tài khoản Google này không phải tài khoản đã liên kết.');
  }
  await transaction(async connection => {
    await connection.execute('SELECT id FROM users WHERE id=? FOR UPDATE', [req.user.id]);
    const [[active]] = await connection.query('SELECT COUNT(*) AS count FROM orders WHERE user_id=? AND status IN (?)', [req.user.id, activeOrderStatuses]);
    if (active.count > 0) throw httpError(409, `Bạn còn ${active.count} đơn hàng đang xử lý. Hãy hủy đơn hoặc chờ nhận hàng rồi xóa tài khoản.`);
    for (const table of ['user_addresses', 'wishlists', 'reviews', 'notifications', 'password_resets', 'user_devices', 'carts']) {
      await connection.execute(`DELETE FROM ${table} WHERE user_id=?`, [req.user.id]);
    }
    await connection.execute('UPDATE designs SET user_id=NULL WHERE user_id=?', [req.user.id]);
    await connection.execute(`UPDATE users SET name='Tài khoản đã xóa',email=?,phone=NULL,password_hash=?,password_login_enabled=0,
      google_sub=NULL,google_email=NULL,avatar_url=NULL,birthday=NULL,gender=NULL,is_locked=1,deleted_at=NOW() WHERE id=?`,
    [`deleted-${req.user.id}@deleted.invalid`, `!deleted-${randomBytes(16).toString('hex')}`, req.user.id]);
  });
  await removeImage(current.avatar_url);
  res.json({ success: true });
}));

const addressSchema = z.object({ recipient: z.string().trim().min(2).max(100), phone,
  address: z.string().trim().min(5).max(2000), is_default: z.boolean().default(false) });
router.get('/addresses', route(async (req, res) => {
  const [data] = await db.execute('SELECT id,recipient,phone,address,is_default FROM user_addresses WHERE user_id=? ORDER BY is_default DESC,id DESC', [req.user.id]);
  res.json({ data: data.map(item => ({ ...item, is_default: Boolean(item.is_default) })) });
}));
router.post('/addresses', route(async (req, res) => {
  const data = addressSchema.parse(req.body);
  const id = await transaction(async connection => {
    await connection.execute('SELECT id FROM users WHERE id=? FOR UPDATE', [req.user.id]);
    const [[count]] = await connection.execute('SELECT COUNT(*) AS count FROM user_addresses WHERE user_id=?', [req.user.id]);
    if (count.count >= 20) throw httpError(400, 'Bạn có thể lưu tối đa 20 địa chỉ.');
    const isDefault = data.is_default || count.count === 0;
    if (isDefault) await connection.execute('UPDATE user_addresses SET is_default=0 WHERE user_id=?', [req.user.id]);
    const [result] = await connection.execute('INSERT INTO user_addresses(user_id,recipient,phone,address,is_default) VALUES (?,?,?,?,?)',
      [req.user.id, data.recipient, data.phone, data.address, Number(isDefault)]);
    return result.insertId;
  });
  res.status(201).json({ id });
}));
router.patch('/addresses/:id', route(async (req, res) => {
  const id = idSchema.parse(req.params.id), data = addressSchema.parse(req.body);
  await transaction(async connection => {
    await connection.execute('SELECT id FROM users WHERE id=? FOR UPDATE', [req.user.id]);
    const [[current]] = await connection.execute('SELECT is_default FROM user_addresses WHERE id=? AND user_id=?', [id, req.user.id]);
    if (!current) throw httpError(404, 'Không tìm thấy địa chỉ.');
    // Preserve a default address when editing its other fields.
    const isDefault = data.is_default || Boolean(current.is_default);
    if (isDefault) await connection.execute('UPDATE user_addresses SET is_default=0 WHERE user_id=?', [req.user.id]);
    await connection.execute('UPDATE user_addresses SET recipient=?,phone=?,address=?,is_default=? WHERE id=? AND user_id=?',
      [data.recipient, data.phone, data.address, Number(isDefault), id, req.user.id]);
  });
  res.json({ success: true });
}));
router.delete('/addresses/:id', route(async (req, res) => {
  const id = idSchema.parse(req.params.id);
  await transaction(async connection => {
    await connection.execute('SELECT id FROM users WHERE id=? FOR UPDATE', [req.user.id]);
    const [deleted] = await connection.execute('DELETE FROM user_addresses WHERE id=? AND user_id=?', [id, req.user.id]);
    if (!deleted.affectedRows) throw httpError(404, 'Không tìm thấy địa chỉ.');
    const [[existing]] = await connection.execute('SELECT id FROM user_addresses WHERE user_id=? AND is_default=1 LIMIT 1', [req.user.id]);
    if (!existing) await connection.execute('UPDATE user_addresses SET is_default=1 WHERE user_id=? ORDER BY id LIMIT 1', [req.user.id]);
  });
  res.json({ success: true });
}));
module.exports = { accountRouter: router, authRouter };
