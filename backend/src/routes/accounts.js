const router = require('express').Router();
const authRouter = require('express').Router();
const bcrypt = require('bcrypt');
const { randomBytes } = require('node:crypto');
const { z } = require('zod');
const db = require('../config/db');
const { idSchema, route, httpError, transaction } = require('../lib/http');
const { profile, session, verifyGoogle } = require('../services/identity');

const password = z.string().min(8, 'Mật khẩu cần ít nhất 8 ký tự.').refine(value => Buffer.byteLength(value) <= 72, 'Mật khẩu quá dài.');
const email = z.string().trim().toLowerCase().email().max(190);
const phone = z.string().trim().regex(/^\+?[0-9 ()-]{8,20}$/, 'Số điện thoại không hợp lệ.');
const tokenSchema = z.object({ id_token: z.string().min(20).max(10000) });

authRouter.post('/register', route(async (req, res) => {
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
authRouter.post('/login', route(async (req, res) => {
  const data = z.object({ email, password: z.string().min(1).max(200) }).parse(req.body);
  const [[user]] = await db.execute('SELECT id,password_hash,password_login_enabled FROM users WHERE email=?', [data.email]);
  if (!user || !user.password_login_enabled || !(await bcrypt.compare(data.password, user.password_hash))) {
    throw httpError(401, 'Email hoặc mật khẩu không đúng.');
  }
  res.json(session(await profile(user.id)));
}));
authRouter.post('/google', route(async (req, res) => {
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

router.get('/', route(async (req, res) => res.json(await profile(req.user.id))));
router.patch('/', route(async (req, res) => {
  const data = z.object({ name: z.string().trim().min(2).max(100), phone: phone.or(z.literal('')).nullable() }).strict().parse(req.body);
  await db.execute('UPDATE users SET name=?,phone=? WHERE id=?', [data.name, data.phone || null, req.user.id]);
  res.json(await profile(req.user.id));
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
      await connection.execute('UPDATE users SET google_sub=?,google_email=?,avatar_url=? WHERE id=?', [google.sub, google.email, google.picture, req.user.id]);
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
    await connection.execute('UPDATE users SET google_sub=NULL,google_email=NULL,avatar_url=NULL WHERE id=?', [req.user.id]);
  });
  res.json(await profile(req.user.id));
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
