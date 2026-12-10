import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../app/data/api_service.dart';
import '../../app/data/cart_service.dart';
import '../shop/shop_ui.dart';

class CartPage extends StatelessWidget {
  const CartPage({super.key});
  @override
  Widget build(BuildContext context) {
    final cart = Get.find<CartService>();
    return Scaffold(
        appBar: AppBar(title: const Text('Giỏ hàng của bạn')),
        body: Obx(() => cart.items.isEmpty
            ? const Notice('Giỏ hàng đang trống. Hãy chọn món charm bạn thích.',
                icon: Icons.shopping_bag_outlined)
            : ListView(padding: const EdgeInsets.all(18), children: [
                for (var i = 0; i < cart.items.length; i++)
                  ShopCard(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Row(children: [
                          Expanded(
                              child: Text('${cart.items[i]['name']}',
                                  style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w700))),
                          IconButton(
                              tooltip: 'Xóa sản phẩm',
                              onPressed: () => cart.items.removeAt(i),
                              icon: const Icon(Icons.delete_outline))
                        ]),
                        if (cart.items[i]['design'] is Map)
                          Text(
                              'Charm: ${(cart.items[i]['design']['charms'] as List).join(', ')}',
                              style: const TextStyle(
                                  color: Colors.black54, fontSize: 13)),
                        Text(money(cart.items[i]['price'])),
                        Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              IconButton(
                                  onPressed: () => cart.quantity(i,
                                      (cart.items[i]['quantity'] as int) - 1),
                                  icon:
                                      const Icon(Icons.remove_circle_outline)),
                              Text('${cart.items[i]['quantity']}'),
                              IconButton(
                                  onPressed: () => cart.quantity(i,
                                      (cart.items[i]['quantity'] as int) + 1),
                                  icon: const Icon(Icons.add_circle_outline))
                            ]),
                      ])),
                const Text('Bạn có thể áp dụng voucher ở bước thanh toán.')
              ])),
        bottomNavigationBar: Obx(() => cart.items.isEmpty
            ? const SizedBox.shrink()
            : SafeArea(
                child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      totalRow(
                          'Tạm tính',
                          cart.items.fold<num>(
                              0,
                              (total, item) =>
                                  total +
                                  (num.tryParse('${item['price']}') ?? 0) *
                                      (item['quantity'] as int)),
                          strong: true),
                      const SizedBox(height: 10),
                      SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                              onPressed: () async {
                                if (await Get.find<ApiService>()
                                    .requireLogin()) {
                                  Get.toNamed('/checkout');
                                }
                              },
                              child: const Text('Tiến hành thanh toán')))
                    ])))));
  }
}
