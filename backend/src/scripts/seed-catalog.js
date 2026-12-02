require('dotenv').config();
const fs = require('fs');
const path = require('path');
const mysql = require('mysql2/promise');

async function seedCatalog() {
  const connection = await mysql.createConnection({
    host: process.env.DB_HOST,
    port: Number(process.env.DB_PORT || 3306),
    user: process.env.DB_USER,
    password: process.env.DB_PASSWORD,
    database: process.env.DB_NAME,
    multipleStatements: true,
    charset: 'utf8mb4',
    allowPublicKeyRetrieval: true,
  });
  try {
    const sql = fs.readFileSync(path.join(__dirname, '../../sql/catalog_seed.sql'), 'utf8');
    await connection.query(sql);
    console.log('Đã thêm danh mục và sản phẩm thiết kế Charmpion.');
  } finally {
    await connection.end();
  }
}

seedCatalog().catch((error) => {
  console.error('Không thể seed catalog:', error.message);
  process.exitCode = 1;
});
