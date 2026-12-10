const nodemailer = require('nodemailer');

// Set SMTP_HOST, SMTP_PORT, SMTP_USER, SMTP_PASS and MAIL_FROM to send email.
function configured() {
  return Boolean(process.env.SMTP_HOST && process.env.MAIL_FROM);
}
let transport;
async function send({ to, subject, text }) {
  if (!configured()) {
    if (process.env.NODE_ENV !== 'production') console.log(`[mail:dev] To ${to}: ${subject}\n${text}`);
    return false;
  }
  transport ??= nodemailer.createTransport({
    host: process.env.SMTP_HOST,
    port: Number(process.env.SMTP_PORT || 587),
    secure: Number(process.env.SMTP_PORT) === 465,
    auth: process.env.SMTP_USER ? { user: process.env.SMTP_USER, pass: process.env.SMTP_PASS } : undefined,
  });
  await transport.sendMail({ from: process.env.MAIL_FROM, to, subject, text });
  return true;
}
module.exports = { configured, send };
