const jwt = require('jsonwebtoken');
const db = require('../config/db');
// Verifies the token, then reads the account so that a role change or a lock
// made by an administrator applies at once instead of when the token expires.
async function auth(req, res, next) {
  const token = req.headers.authorization?.replace(/^Bearer\s+/i, '');
  if (!token) return res.status(401).json({ message: 'Vui lòng đăng nhập.' });
  let claims;
  try { claims = jwt.verify(token, process.env.JWT_SECRET); }
  catch { return res.status(401).json({ message: 'Phiên đăng nhập đã hết hạn.' }); }
  try {
    const [[user]] = await db.execute('SELECT id,role,is_locked,deleted_at FROM users WHERE id=?', [claims.id]);
    if (!user || user.deleted_at) return res.status(401).json({ message: 'Tài khoản không còn tồn tại.' });
    if (user.is_locked) return res.status(403).json({ message: 'Tài khoản đã bị khóa. Vui lòng liên hệ cửa hàng.' });
    req.user = { ...claims, id: user.id, role: user.role };
    next();
  } catch (error) { next(error); }
}
function admin(req, res, next) { if (req.user?.role !== 'admin') return res.status(403).json({ message: 'Bạn không có quyền truy cập.' }); next(); }
module.exports = { auth, admin };
