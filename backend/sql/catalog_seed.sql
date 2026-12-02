USE charmpion;
SET NAMES utf8mb4;

INSERT INTO categories(name,slug,sort_order) VALUES
('Vòng tay','vong-tay',4),('Móc khóa','moc-khoa',5),('Ốp điện thoại','op-dien-thoai',6),
('Kẹp tóc','kep-toc',7),('Dây túi','day-tui',8),('Vòng cổ','vong-co',9)
ON DUPLICATE KEY UPDATE name=VALUES(name), sort_order=VALUES(sort_order);

UPDATE categories SET name='Charm điện thoại' WHERE slug='charm-dien-thoai';
UPDATE categories SET name='Dây treo & phụ kiện' WHERE slug='day-treo-phu-kien';
UPDATE categories SET name='Bộ sưu tập' WHERE slug='bo-suu-tap';
UPDATE products SET description='Charm hoa cúc handmade, ngọt ngào và đầy nắng.' WHERE slug='daisy-dream';
UPDATE products SET description='Ngọc trai ánh sữa phối charm bạc tinh tế.' WHERE slug='pearl-cloud';
UPDATE products SET description='Sắc đỏ mọng cho chiếc điện thoại thật nổi bật.' WHERE slug='berry-pop';
UPDATE products SET description='Lấp lánh như ánh trăng trong những ngày dịu dàng.' WHERE slug='moonlight';

INSERT INTO products(category_id,name,slug,description,price,image_url,stock)
SELECT c.id,'Sea Glass','sea-glass-bracelet','Vòng tay hạt xanh biển và charm thủy tinh trong veo.',129000,'https://images.unsplash.com/photo-1611652022419-a9419f74343d?w=900',24 FROM categories c WHERE c.slug='vong-tay'
ON DUPLICATE KEY UPDATE name=VALUES(name),price=VALUES(price),image_url=VALUES(image_url);
INSERT INTO products(category_id,name,slug,description,price,image_url,stock)
SELECT c.id,'Blush Pearl','blush-pearl-bracelet','Ngọc trai hồng phấn phối hạt sứ thủ công.',149000,'https://images.unsplash.com/photo-1611591437281-460bfbe1220a?w=900',18 FROM categories c WHERE c.slug='vong-tay'
ON DUPLICATE KEY UPDATE name=VALUES(name),price=VALUES(price),image_url=VALUES(image_url);
INSERT INTO products(category_id,name,slug,description,price,image_url,stock)
SELECT c.id,'Little Star','little-star-keychain','Móc khóa sao biển xanh và chuỗi charm nhỏ xinh.',89000,'https://images.unsplash.com/photo-1573408301185-9146fe634ad0?w=900',30 FROM categories c WHERE c.slug='moc-khoa'
ON DUPLICATE KEY UPDATE name=VALUES(name),price=VALUES(price),image_url=VALUES(image_url);
INSERT INTO products(category_id,name,slug,description,price,image_url,stock)
SELECT c.id,'Cloud Buddy','cloud-buddy-keychain','Móc khóa mây xanh mềm mại cùng hạt pastel.',79000,'https://images.unsplash.com/photo-1617038220319-276d3cfab638?w=900',22 FROM categories c WHERE c.slug='moc-khoa'
ON DUPLICATE KEY UPDATE name=VALUES(name),price=VALUES(price),image_url=VALUES(image_url);
INSERT INTO products(category_id,name,slug,description,price,image_url,stock)
SELECT c.id,'Blue Hour Case','blue-hour-case','Ốp trong phối charm xanh trời và ngọc trai.',159000,'https://images.unsplash.com/photo-1601593346740-925612772716?w=900',16 FROM categories c WHERE c.slug='op-dien-thoai'
ON DUPLICATE KEY UPDATE name=VALUES(name),price=VALUES(price),image_url=VALUES(image_url);
INSERT INTO products(category_id,name,slug,description,price,image_url,stock)
SELECT c.id,'Cherry Bloom Case','cherry-bloom-case','Ốp hồng cherry điểm hoa cúc và charm trái tim.',169000,'https://images.unsplash.com/photo-1603313011108-4fc31c4a04fb?w=900',14 FROM categories c WHERE c.slug='op-dien-thoai'
ON DUPLICATE KEY UPDATE name=VALUES(name),price=VALUES(price),image_url=VALUES(image_url);
INSERT INTO products(category_id,name,slug,description,price,image_url,stock)
SELECT c.id,'Daisy Pin','daisy-pin','Kẹp tóc hoa cúc men sứ màu blush và vàng kem.',69000,'https://images.unsplash.com/photo-1630019852942-f89202989a59?w=900',28 FROM categories c WHERE c.slug='kep-toc'
ON DUPLICATE KEY UPDATE name=VALUES(name),price=VALUES(price),image_url=VALUES(image_url);
INSERT INTO products(category_id,name,slug,description,price,image_url,stock)
SELECT c.id,'Cloud Bow','cloud-bow-clip','Kẹp nơ xanh trời, có thể phối thêm charm rời.',75000,'https://images.unsplash.com/photo-1599643478518-a784e5dc4c8f?w=900',20 FROM categories c WHERE c.slug='kep-toc'
ON DUPLICATE KEY UPDATE name=VALUES(name),price=VALUES(price),image_url=VALUES(image_url);
INSERT INTO products(category_id,name,slug,description,price,image_url,stock)
SELECT c.id,'Ocean Drop','ocean-drop-bag-charm','Dây túi xanh biển với giọt charm trong veo.',119000,'https://images.unsplash.com/photo-1584917865442-de89df76afd3?w=900',15 FROM categories c WHERE c.slug='day-tui'
ON DUPLICATE KEY UPDATE name=VALUES(name),price=VALUES(price),image_url=VALUES(image_url);
INSERT INTO products(category_id,name,slug,description,price,image_url,stock)
SELECT c.id,'Pink Soda','pink-soda-bag-charm','Dây treo túi hồng đào pha đỏ cherry ngọt ngào.',109000,'https://images.unsplash.com/photo-1590736969955-71cc94901144?w=900',17 FROM categories c WHERE c.slug='day-tui'
ON DUPLICATE KEY UPDATE name=VALUES(name),price=VALUES(price),image_url=VALUES(image_url);
INSERT INTO products(category_id,name,slug,description,price,image_url,stock)
SELECT c.id,'Moon Tide','moon-tide-necklace','Vòng cổ bạc nhỏ cùng trăng xanh và ngọc trai.',139000,'https://images.unsplash.com/photo-1611652022419-a9419f74343d?w=900',19 FROM categories c WHERE c.slug='vong-co'
ON DUPLICATE KEY UPDATE name=VALUES(name),price=VALUES(price),image_url=VALUES(image_url);
INSERT INTO products(category_id,name,slug,description,price,image_url,stock)
SELECT c.id,'Heaven Pearl','heaven-pearl-necklace','Dây cổ ngọc trai trắng phối hạt xanh heaven.',159000,'https://images.unsplash.com/photo-1611591437281-460bfbe1220a?w=900',12 FROM categories c WHERE c.slug='vong-co'
ON DUPLICATE KEY UPDATE name=VALUES(name),price=VALUES(price),image_url=VALUES(image_url);
