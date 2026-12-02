const jwt = require('jsonwebtoken');
function auth(req, res, next) {
  const token = req.headers.authorization?.replace(/^Bearer\s+/i, '');
  if (!token) return res.status(401).json({ message: 'Vui lòng đăng nhập.' });
  try { req.user = jwt.verify(token, process.env.JWT_SECRET); next(); }
  catch { return res.status(401).json({ message: 'Phiên đăng nhập đã hết hạn.' }); }
}
function admin(req, res, next) { if (req.user?.role !== 'admin') return res.status(403).json({ message: 'Bạn không có quyền truy cập.' }); next(); }
module.exports = { auth, admin };
