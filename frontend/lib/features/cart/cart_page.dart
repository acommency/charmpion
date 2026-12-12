import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../app/data/api_service.dart';
import '../../app/data/cart_service.dart';
import '../../app/theme/charmpion_theme.dart';
import '../shop/shop_ui.dart';

class CartPage extends StatefulWidget {
  const CartPage({super.key});
  @override
  State<CartPage> createState() => _CartPageState();
}

class _CartPageState extends State<CartPage> {
  final cart = Get.find<CartService>();
  final api = Get.find<ApiService>();
  Map<String, dynamic>? shipping;

  @override
  void initState() {
    super.initState();
    _loadShipping();
  }

  /// The shipping fee is informational here; checkout prices it again.
  Future<void> _loadShipping() async {
    try {
      final value = (await api.config())['shipping'];
      if (value is Map && mounted) {
        setState(() => shipping = Map<String, dynamic>.from(value));
      }
    } catch (_) {
      // Without it the cart simply shows no shipping hint.
    }
  }

  num _lineTotal(Map item) =>
      (num.tryParse('${item['price']}') ?? 0) *
      ((item['quantity'] as num?) ?? 1);

  String? _shippingHint(num subtotal) {
    final fee = num.tryParse('${shipping?['fee']}') ?? 0;
    final freeFrom = num.tryParse('${shipping?['free_from']}');
    if (shipping == null) return null;
    if (fee == 0) return 'Miễn phí vận chuyển cho mọi đơn.';
    if (freeFrom == null) return 'Phí vận chuyển ${money(fee)} mỗi đơn.';
    if (subtotal >= freeFrom) return 'Đơn của bạn được miễn phí vận chuyển.';
    return 'Mua thêm ${money(freeFrom - subtotal)} để được miễn phí vận chuyển.';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Giỏ hàng của bạn')),
      body: Obx(() => cart.items.isEmpty
          ? Notice('Giỏ hàng đang trống. Hãy chọn món charm bạn thích.',
              icon: Icons.shopping_bag_outlined,
              action: 'Tiếp tục mua sắm',
              retry: () => Get.offAllNamed('/'))
          : ListView(padding: const EdgeInsets.all(18), children: [
              for (var i = 0; i < cart.items.length; i++) _line(i),
              const Text('Bạn có thể áp dụng voucher ở bước thanh toán.',
                  style: TextStyle(color: CharmpionPalette.mutedInk))
            ])),
      bottomNavigationBar: Obx(() {
        if (cart.items.isEmpty) return const SizedBox.shrink();
        final subtotal =
            cart.items.fold<num>(0, (total, item) => total + _lineTotal(item));
        final hint = _shippingHint(subtotal);
        return SafeArea(
            child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  if (hint != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(children: [
                        const Icon(Icons.local_shipping_outlined,
                            size: 18, color: CharmpionPalette.deepSea),
                        const SizedBox(width: 8),
                        Expanded(
                            child: Text(hint,
                                style: const TextStyle(
                                    color: CharmpionPalette.deepSea))),
                      ]),
                    ),
                  totalRow('Tạm tính', subtotal, strong: true),
                  const SizedBox(height: 10),
                  SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                          onPressed: () async {
                            if (await api.requireLogin()) {
                              Get.toNamed('/checkout');
                            }
                          },
                          child: const Text('Tiến hành thanh toán')))
                ])));
      }));

  Widget _line(int i) {
    final item = cart.items[i];
    final design = item['design'] is Map;
    final quantity = (item['quantity'] as num?)?.toInt() ?? 1;
    return ShopCard(
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      InkWell(
        onTap: design ? null : () => Get.toNamed('/products/${item['id']}'),
        child: ProductThumb(item['image_url'], size: 72, design: design),
      ),
      const SizedBox(width: 14),
      Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
              child: Text('${item['name']}',
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700))),
          IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'Xóa sản phẩm',
              onPressed: () => cart.items.removeAt(i),
              icon: const Icon(Icons.delete_outline))
        ]),
        if (design)
          Text('Charm: ${(item['design']['charms'] as List).join(', ')}',
              style: const TextStyle(color: Colors.black54, fontSize: 13)),
        Text('${money(item['price'])} / món',
            style: const TextStyle(color: CharmpionPalette.mutedInk)),
        Row(children: [
          Expanded(
              child: Text(money(_lineTotal(item)),
                  style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      color: CharmpionPalette.cherry))),
          IconButton(
              tooltip: 'Bớt một',
              onPressed: () => cart.quantity(i, quantity - 1),
              icon: const Icon(Icons.remove_circle_outline)),
          Text('$quantity'),
          IconButton(
              tooltip: 'Thêm một',
              onPressed: () => cart.quantity(i, quantity + 1),
              icon: const Icon(Icons.add_circle_outline))
        ]),
      ])),
    ]));
  }
}
