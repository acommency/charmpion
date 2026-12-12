// Store settings kept in app_settings as JSON values.
const db = require('../config/db');

const DEFAULT_SHIPPING = { fee: 0, free_from: null };

function parse(value) {
  if (value === null || value === undefined) return {};
  return typeof value === 'string' ? JSON.parse(value) : value;
}

async function shipping(executor = db) {
  const [[row]] = await executor.execute("SELECT setting_value FROM app_settings WHERE setting_key='shipping'");
  const value = { ...DEFAULT_SHIPPING, ...parse(row?.setting_value) };
  return { fee: Number(value.fee) || 0, free_from: value.free_from === null ? null : Number(value.free_from) };
}

async function saveShipping(executor, value) {
  await executor.execute(`INSERT INTO app_settings(setting_key,setting_value) VALUES ('shipping',?)
    ON DUPLICATE KEY UPDATE setting_value=VALUES(setting_value)`, [JSON.stringify(value)]);
}

// The free-shipping threshold applies to the goods total before vouchers.
function shippingFee(settings, subtotal) {
  if (!settings.fee) return 0;
  if (settings.free_from !== null && subtotal >= settings.free_from) return 0;
  return settings.fee;
}

module.exports = { shipping, saveShipping, shippingFee };
