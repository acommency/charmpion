// Charm Studio catalog. The server prices custom designs so the app cannot
// choose its own price; the Flutter builder shows the same list.
const kinds = {
  bracelet: { title: 'Vòng tay', base: 89000 },
  keychain: { title: 'Móc khóa', base: 69000 },
  phone_case: { title: 'Ốp điện thoại', base: 129000 },
  hair_clip: { title: 'Kẹp tóc', base: 59000 },
  bag_charm: { title: 'Dây túi', base: 79000 },
  necklace: { title: 'Vòng cổ', base: 109000 },
};
const charms = [
  { title: 'Tim yêu', price: 12000 }, { title: 'Ngôi sao', price: 12000 },
  { title: 'Hoa cúc', price: 15000 }, { title: 'Trăng nhỏ', price: 12000 },
  { title: 'Gấu bông', price: 18000 }, { title: 'Ngọc trai', price: 10000 },
  { title: 'Nơ xinh', price: 15000 }, { title: 'Mây xanh', price: 12000 },
  { title: 'Bướm bay', price: 16000 },
];
const MAX_PIECES = 8;
function priceDesign(design) {
  const kind = kinds[design.kind];
  if (!kind) throw Object.assign(new Error('Mẫu thiết kế không hợp lệ.'), { status: 400 });
  const pieces = design.pieces.map(index => {
    const charm = charms[index];
    if (!charm) throw Object.assign(new Error('Charm trong thiết kế không hợp lệ.'), { status: 400 });
    return charm;
  });
  return {
    name: `${kind.title} tự thiết kế (${pieces.length} charm)`,
    price: kind.base + pieces.reduce((sum, charm) => sum + charm.price, 0),
    design: { kind: design.kind, pieces: [...design.pieces], charms: pieces.map(charm => charm.title) },
  };
}
module.exports = { kinds, charms, MAX_PIECES, priceDesign };
