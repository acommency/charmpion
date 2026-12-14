const { OAuth2Client } = require('google-auth-library');
const jwt = require('jsonwebtoken');
const db = require('../config/db');
const { httpError } = require('../lib/http');

const userColumns = `id,name,email,phone,role,google_email,avatar_url,password_login_enabled,is_locked,deleted_at,
  DATE_FORMAT(birthday,'%Y-%m-%d') AS birthday,gender,created_at`;
async function profile(id, executor = db) {
  const [[user]] = await executor.execute(`SELECT ${userColumns} FROM users WHERE id=?`, [id]);
  if (!user || user.deleted_at) throw httpError(401, 'Tài khoản không còn tồn tại.');
  if (user.is_locked) throw httpError(403, 'Tài khoản đã bị khóa. Vui lòng liên hệ cửa hàng.');
  delete user.is_locked; delete user.deleted_at;
  return { ...user, password_login_enabled: Boolean(user.password_login_enabled), google_linked: Boolean(user.google_email) };
}
function session(user) {
  return { token: jwt.sign({ id: user.id, role: user.role }, process.env.JWT_SECRET,
    { expiresIn: process.env.JWT_EXPIRES_IN || '7d' }), user };
}
async function verifyGoogle(idToken) {
  if (!process.env.GOOGLE_WEB_CLIENT_ID) throw httpError(503, 'Cửa hàng chưa bật đăng nhập Google.');
  let payload;
  try {
    const ticket = await new OAuth2Client().verifyIdToken({ idToken, audience: process.env.GOOGLE_WEB_CLIENT_ID });
    payload = ticket.getPayload();
  } catch { throw httpError(401, 'Không xác minh được tài khoản Google. Hãy đăng nhập lại.'); }
  if (!payload?.sub || !payload.email || payload.email_verified !== true) {
    throw httpError(401, 'Google chưa xác minh địa chỉ email này.');
  }
  return { sub: payload.sub, email: payload.email.toLowerCase(), name: payload.name || payload.email,
    picture: payload.picture || null };
}
module.exports = { profile, session, verifyGoogle };
