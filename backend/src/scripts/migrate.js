require('dotenv').config();
const db = require('../config/db');

async function migrate() {
  const connection = await db.getConnection();
  let locked = false;
  try {
    const [[lock]] = await connection.query("SELECT GET_LOCK('charmpion_migrations', 30) AS acquired");
    if (lock.acquired !== 1) throw new Error('Could not acquire migration lock');
    locked = true;
    await connection.query(`CREATE TABLE IF NOT EXISTS schema_migrations (
      version VARCHAR(100) PRIMARY KEY, applied_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
    ) ENGINE=InnoDB`);
    const helpers = {
      async column(table, name, definition) {
        const [[existing]] = await connection.execute(`SELECT COLUMN_NAME FROM information_schema.columns
          WHERE TABLE_SCHEMA=DATABASE() AND TABLE_NAME=? AND COLUMN_NAME=?`, [table, name]);
        if (!existing) await connection.query(`ALTER TABLE ${table} ADD COLUMN ${name} ${definition}`);
      },
      async index(table, name, statement) {
        const [[existing]] = await connection.execute(`SELECT INDEX_NAME FROM information_schema.statistics
          WHERE TABLE_SCHEMA=DATABASE() AND TABLE_NAME=? AND INDEX_NAME=? LIMIT 1`, [table, name]);
        if (!existing) await connection.query(statement);
      },
    };
    for (const [version, step] of steps) {
      const [[done]] = await connection.execute('SELECT version FROM schema_migrations WHERE version=?', [version]);
      if (done) continue;
      await step(connection, helpers);
      await connection.execute('INSERT INTO schema_migrations(version) VALUES (?)', [version]);
    }
  } finally {
    if (locked) await connection.query("SELECT RELEASE_LOCK('charmpion_migrations')");
    connection.release();
  }
}

async function customerCommerce(connection, { column }) {
    await column('users', 'google_sub', 'VARCHAR(255) NULL UNIQUE');
    await column('users', 'google_email', 'VARCHAR(190) NULL');
    await column('users', 'avatar_url', 'VARCHAR(500) NULL');
    await column('users', 'password_login_enabled', 'BOOLEAN NOT NULL DEFAULT TRUE');
    await column('orders', 'subtotal_amount', 'DECIMAL(12,0) NOT NULL DEFAULT 0');
    await column('orders', 'discount_amount', 'DECIMAL(12,0) NOT NULL DEFAULT 0');
    await column('orders', 'coupon_code', 'VARCHAR(50) NULL');
    await column('orders', 'idempotency_key', 'VARCHAR(64) NULL');
    await column('orders', 'request_hash', 'CHAR(64) NULL');
    await column('order_items', 'product_name', 'VARCHAR(180) NULL');
    await column('coupons', 'max_discount', 'DECIMAL(12,0) NULL');
    await column('coupons', 'max_uses', 'INT UNSIGNED NULL');
    await column('payments', 'provider_reference', 'VARCHAR(190) NULL UNIQUE');
    const [[index]] = await connection.query(`SELECT INDEX_NAME FROM information_schema.statistics
      WHERE TABLE_SCHEMA=DATABASE() AND TABLE_NAME='orders' AND INDEX_NAME='orders_user_idempotency' LIMIT 1`);
    if (!index) await connection.query('CREATE UNIQUE INDEX orders_user_idempotency ON orders(user_id,idempotency_key)');
    await connection.query(`CREATE TABLE IF NOT EXISTS payment_requests (
      id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
      order_id BIGINT UNSIGNED NOT NULL UNIQUE,
      provider_order_code BIGINT UNSIGNED NOT NULL UNIQUE,
      payment_link_id VARCHAR(100) NULL UNIQUE,
      checkout_url VARCHAR(500), qr_code TEXT,
      account_number VARCHAR(100), account_name VARCHAR(190), bank_bin VARCHAR(20),
      description VARCHAR(100), provider_status VARCHAR(30) NOT NULL DEFAULT 'PENDING',
      last_checked_at DATETIME NULL, created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
      FOREIGN KEY(order_id) REFERENCES orders(id)
    ) ENGINE=InnoDB`);
    await connection.query('UPDATE orders SET subtotal_amount=total_amount WHERE subtotal_amount=0');
    await connection.query(`UPDATE order_items oi JOIN products p ON p.id=oi.product_id
      SET oi.product_name=p.name WHERE oi.product_name IS NULL`);
    await connection.query(`INSERT INTO order_status_history(order_id,status,note,created_at)
      SELECT o.id,o.status,'Trạng thái đơn hàng hiện tại',o.created_at FROM orders o
      WHERE NOT EXISTS(SELECT 1 FROM order_status_history h WHERE h.order_id=o.id)`);
    await connection.query(`INSERT IGNORE INTO coupons
      (code,discount_type,discount_value,min_order,max_discount,expires_at)
      VALUES ('WELCOME10','percent',10,99000,30000,DATE_ADD(NOW(),INTERVAL 180 DAY)),
             ('CHARM20K','amount',20000,199000,NULL,DATE_ADD(NOW(),INTERVAL 180 DAY))`);
}

async function shopFeatures(connection, { column, index }) {
  await column('reviews', 'updated_at', 'TIMESTAMP NULL DEFAULT NULL');
  await index('reviews', 'reviews_product_created', 'CREATE INDEX reviews_product_created ON reviews(product_id,created_at)');
  await index('products', 'products_category_active', 'CREATE INDEX products_category_active ON products(category_id,is_active)');
  const [[banners]] = await connection.query('SELECT COUNT(*) AS total FROM banners');
  if (!banners.total) {
    await connection.query(`INSERT INTO banners(title,image_url,target_url,sort_order) VALUES
      ('Bộ sưu tập charm mới','https://images.unsplash.com/photo-1611652022419-a9419f74343d?w=1200','category:vong-tay',1),
      ('Tự thiết kế charm của riêng bạn','https://images.unsplash.com/photo-1611591437281-460bfbe1220a?w=1200','studio',2),
      ('Giảm 10% cho đơn đầu tiên với WELCOME10','https://images.unsplash.com/photo-1573408301185-9146fe634ad0?w=1200','vouchers',3)`);
  }
}

async function ordersAndNotifications(connection, { column, index }) {
  const [[item]] = await connection.query(`SELECT IS_NULLABLE FROM information_schema.columns
    WHERE TABLE_SCHEMA=DATABASE() AND TABLE_NAME='order_items' AND COLUMN_NAME='product_id'`);
  if (item.IS_NULLABLE === 'NO') await connection.query('ALTER TABLE order_items MODIFY product_id BIGINT UNSIGNED NULL');
  await column('order_items', 'design_json', 'JSON NULL');
  await index('notifications', 'notifications_user_created', 'CREATE INDEX notifications_user_created ON notifications(user_id,id)');
}

async function adminAndSecurity(connection, { column }) {
  await column('users', 'is_locked', 'BOOLEAN NOT NULL DEFAULT FALSE');
  await connection.query(`CREATE TABLE IF NOT EXISTS password_resets (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    user_id BIGINT UNSIGNED NOT NULL,
    code_hash CHAR(64) NOT NULL,
    attempts INT NOT NULL DEFAULT 0,
    expires_at DATETIME NOT NULL,
    used_at DATETIME NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    INDEX password_resets_user (user_id,id),
    FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE
  ) ENGINE=InnoDB`);
}

async function shippingAndMedia(_connection, { column }) {
  await column('orders', 'shipping_fee', 'DECIMAL(12,0) NOT NULL DEFAULT 0');
}

// Charms move from the app's code to the database so admins can manage them.
async function studioCharms(connection, { column }) {
  // NULL stock means the shop does not count this charm.
  await connection.query('ALTER TABLE charms MODIFY stock INT NULL DEFAULT NULL');
  await column('charms', 'sort_order', 'INT NOT NULL DEFAULT 0');
  await column('charms', 'legacy_index', 'TINYINT UNSIGNED NULL UNIQUE');
  await column('charms', 'icon', 'VARCHAR(40) NULL');
  await column('charms', 'color', 'VARCHAR(9) NULL');
  await column('charms', 'shape', "ENUM('round','cutout') NOT NULL DEFAULT 'round'");
  const { legacyCharms } = require('../services/studio');
  for (const [index, charm] of legacyCharms.entries()) {
    await connection.execute(`INSERT IGNORE INTO charms(name,price,icon,color,stock,legacy_index,sort_order,is_active)
      VALUES (?,?,?,?,NULL,?,?,1)`, [charm.name, charm.price, charm.icon, charm.color, index, index]);
  }
}

// Real photos for Charm Studio: the strings, chains and cases charms go on
// ("dây & phôi"), and how each charm is fitted to them.
async function studioBases(connection, { column }) {
  await connection.query(`CREATE TABLE IF NOT EXISTS studio_bases (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    kind VARCHAR(30) NOT NULL,
    name VARCHAR(80) NOT NULL,
    price DECIMAL(12,0) NOT NULL,
    image_url VARCHAR(500) NULL,
    -- Points along the string where charms go, as fractions of the photo's
    -- width and height: [[x,y],...]. closed: the string is a loop.
    path_json JSON NULL,
    closed BOOLEAN NOT NULL DEFAULT FALSE,
    -- A charm's width as a fraction of the photo's longer side.
    charm_size DECIMAL(4,3) NOT NULL DEFAULT 0.140,
    max_pieces TINYINT UNSIGNED NOT NULL DEFAULT 8,
    stock INT NULL DEFAULT NULL,
    sort_order INT NOT NULL DEFAULT 0,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    INDEX studio_bases_kind (kind,is_active,sort_order)
  ) ENGINE=InnoDB`);
  // bead: threaded on the string; dangle: hangs from it on a small ring.
  await column('charms', 'mount', "ENUM('bead','dangle') NOT NULL DEFAULT 'bead'");
  // Size relative to other charms: 1 is the base's usual charm size.
  await column('charms', 'scale', 'DECIMAL(3,2) NOT NULL DEFAULT 1.00');
  // Cut-out photos were made to hang; the drawn beads stay threaded.
  await connection.query("UPDATE charms SET mount='dangle' WHERE shape='cutout'");
}

// Strings can spread their charms evenly (a knotted cord bracelet) instead
// of gathering them in the middle; charms can be limited to some kinds.
async function studioLayouts(_connection, { column }) {
  await column('studio_bases', 'layout', "ENUM('cluster','spread') NOT NULL DEFAULT 'cluster'");
  // A JSON list of design kinds the charm goes on; NULL means every kind.
  await column('charms', 'kinds', 'JSON NULL');
}

// Charms are sorted into groups (letter beads, pearls, pendants...) so
// customers can find them among many.
async function charmGroups(_connection, { column }) {
  await column('charms', 'group_name', 'VARCHAR(40) NULL');
}

// Customers can delete their own account. The row stays (orders refer to it)
// but loses everything that identifies the person; deleted_at marks it.
async function accountDeletion(_connection, { column }) {
  await column('users', 'deleted_at', 'DATETIME NULL');
}

// Profile details customers may add: birthday and gender.
async function profileDetails(_connection, { column }) {
  await column('users', 'birthday', 'DATE NULL');
  await column('users', 'gender', "ENUM('female','male','other') NULL");
}

const steps = [
  ['002_customer_commerce', customerCommerce],
  ['003_shop_features', shopFeatures],
  ['004_orders_and_notifications', ordersAndNotifications],
  ['005_admin_and_security', adminAndSecurity],
  ['006_shipping_and_media', shippingAndMedia],
  ['007_studio_charms', studioCharms],
  ['008_studio_bases', studioBases],
  ['009_studio_layouts', studioLayouts],
  ['010_charm_groups', charmGroups],
  ['011_account_deletion', accountDeletion],
  ['012_profile_details', profileDetails],
];

if (require.main === module) {
  migrate().then(() => console.log('Database migrations complete.'))
    .catch(error => { console.error(error.message); process.exitCode = 1; })
    .finally(() => db.end());
}
module.exports = migrate;
