require('dotenv').config();
const fs = require('node:fs');
const path = require('node:path');
const { createHash } = require('node:crypto');
const { z } = require('zod');
const db = require('../config/db');
const { transaction } = require('../lib/http');

const filename = z.string().regex(/^[a-f0-9]{32}\.webp$/);
const manifestSchema = z.object({
  version: z.literal(1),
  source: z.object({ file: z.literal('Charmpion.pdf'), sha256: z.string().regex(/^[a-f0-9]{64}$/), pages: z.literal(23) }),
  stock_policy: z.literal('available_without_count'),
  products: z.array(z.object({
    number: z.number().int().positive(), name: z.string().min(2).max(180),
    slug: z.string().regex(/^[a-z0-9]+(?:-[a-z0-9]+)*$/).max(200),
    description: z.string().min(1).max(5000), price: z.number().int().positive(), stock: z.null(),
    category: z.object({ name: z.string().min(1).max(100), slug: z.string().regex(/^[a-z0-9-]+$/) }),
    images: z.array(filename).min(1).max(9), source_pages: z.array(z.number().int().min(1).max(23)).min(1),
  })).length(10),
});

function loadCatalog() {
  const bundle = path.resolve(__dirname, '../../catalog/charmpion');
  const manifest = manifestSchema.parse(JSON.parse(fs.readFileSync(path.join(bundle, 'catalog.json'), 'utf8')));
  if (new Set(manifest.products.map(p => p.slug)).size !== manifest.products.length) throw new Error('Duplicate product slugs.');
  const pages = manifest.products.flatMap(p => p.source_pages);
  if (pages.length !== 23 || [...pages].sort((a, b) => a - b).some((page, index) => page !== index + 1)) throw new Error('The PDF pages are not fully covered.');
  for (const product of manifest.products) {
    if (product.images.length !== product.source_pages.length) throw new Error('Missing product photos.');
    for (const name of product.images) {
      const bytes = fs.readFileSync(path.join(bundle, 'images', name));
      if (bytes.toString('ascii', 0, 4) !== 'RIFF' || bytes.toString('ascii', 8, 12) !== 'WEBP' ||
          createHash('sha256').update(bytes).digest('hex').slice(0, 32) + '.webp' !== name) throw new Error(`Invalid product photo: ${name}`);
    }
  }
  return { manifest, bundle };
}

async function importCatalog() {
  const { manifest, bundle } = loadCatalog();
  const uploadDirectory = path.resolve(process.env.UPLOAD_DIR || path.join(__dirname, '../../uploads'));
  fs.mkdirSync(uploadDirectory, { recursive: true });
  for (const product of manifest.products) {
    for (const name of product.images) {
      const destination = path.join(uploadDirectory, name);
      if (!fs.existsSync(destination)) fs.copyFileSync(path.join(bundle, 'images', name), destination, fs.constants.COPYFILE_EXCL);
    }
  }
  return transaction(async connection => {
    const [[stockColumn]] = await connection.execute(`SELECT IS_NULLABLE FROM information_schema.columns
      WHERE TABLE_SCHEMA=DATABASE() AND TABLE_NAME='products' AND COLUMN_NAME='stock'`);
    if (stockColumn?.IS_NULLABLE !== 'YES') throw new Error('Run database migrations before importing the catalogue.');
    const [previous] = await connection.query('SELECT id FROM products WHERE is_active=1 ORDER BY id FOR UPDATE');
    const [[ordersBefore]] = await connection.query('SELECT COUNT(*) AS total FROM orders');
    await connection.execute('UPDATE products SET is_active=0 WHERE is_active=1');
    const categoryIds = new Map(), productIds = [];
    for (const product of manifest.products) {
      if (!categoryIds.has(product.category.slug)) {
        await connection.execute(`INSERT INTO categories(name,slug,sort_order,is_active) VALUES (?,?,?,1)
          ON DUPLICATE KEY UPDATE name=VALUES(name),sort_order=VALUES(sort_order),is_active=1`,
        [product.category.name, product.category.slug, categoryIds.size]);
        const [[category]] = await connection.execute('SELECT id FROM categories WHERE slug=?', [product.category.slug]);
        categoryIds.set(product.category.slug, category.id);
      }
      await connection.execute(`INSERT INTO products(category_id,name,slug,description,price,image_url,stock,is_active)
        VALUES (?,?,?,?,?,?,NULL,1) ON DUPLICATE KEY UPDATE category_id=VALUES(category_id),name=VALUES(name),
        description=VALUES(description),price=VALUES(price),image_url=VALUES(image_url),stock=NULL,is_active=1`,
      [categoryIds.get(product.category.slug), product.name, product.slug, product.description, product.price, `/uploads/${product.images[0]}`]);
      const [[saved]] = await connection.execute('SELECT id FROM products WHERE slug=?', [product.slug]);
      productIds.push(saved.id);
      await connection.execute('DELETE FROM product_images WHERE product_id=?', [saved.id]);
      for (const [index, name] of product.images.slice(1).entries()) {
        await connection.execute('INSERT INTO product_images(product_id,image_url,sort_order) VALUES (?,?,?)', [saved.id, `/uploads/${name}`, index]);
      }
    }
    await connection.execute(`UPDATE categories SET is_active=0 WHERE id NOT IN (${[...categoryIds].map(() => '?').join(',')})`, [...categoryIds.values()]);
    await connection.execute('DELETE ci FROM cart_items ci JOIN products p ON p.id=ci.product_id WHERE p.is_active=0');
    await connection.execute('DELETE w FROM wishlists w JOIN products p ON p.id=w.product_id WHERE p.is_active=0');
    const [[active]] = await connection.query('SELECT COUNT(*) AS total FROM products WHERE is_active=1');
    const [[ordersAfter]] = await connection.query('SELECT COUNT(*) AS total FROM orders');
    if (active.total !== 10 || ordersAfter.total !== ordersBefore.total) throw new Error('Catalogue verification failed; rolling back.');
    return { products: productIds.length, photos: manifest.products.reduce((n, p) => n + p.images.length, 0),
      removedFromShop: previous.filter(p => !productIds.includes(p.id)).length,
      preservedOrders: ordersAfter.total, sourceSha256: manifest.source.sha256 };
  });
}

if (require.main === module) {
  if (!process.argv.includes('--replace')) {
    console.error('This replaces the active shop catalogue. Run with --replace only after backing up the database.');
    process.exitCode = 1;
    db.end();
  } else {
    importCatalog().then(result => console.log(JSON.stringify(result, null, 2)))
      .catch(error => { console.error(error.message); process.exitCode = 1; }).finally(() => db.end());
  }
}
module.exports = { importCatalog, loadCatalog };
