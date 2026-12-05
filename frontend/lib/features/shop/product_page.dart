import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../app/data/api_service.dart';
import '../../app/data/cart_service.dart';
import '../../app/theme/charmpion_theme.dart';
import 'shop_ui.dart';

class ProductPage extends StatefulWidget {
  const ProductPage({super.key});
  @override
  State<ProductPage> createState() => _ProductPageState();
}

class _ProductPageState extends State<ProductPage> {
  final api = Get.find<ApiService>();
  late Future<Map<String, dynamic>> future =
      api.product(int.parse(Get.parameters['id']!));
  int quantity = 1;
  void add(Map<String, dynamic> product, {bool buy = false}) {
    try {
      Get.find<CartService>().add(product, quantity: quantity);
      if (buy) {
        Get.toNamed('/cart');
      } else {
        Get.snackbar('Đã thêm vào giỏ', '${product['name']} × $quantity',
            snackPosition: SnackPosition.BOTTOM);
      }
    } catch (error) {
      showError(error);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
      future: future,
      builder: (context, snapshot) {
        final product = snapshot.data;
        return Scaffold(
            appBar: AppBar(title: const Text('Chi tiết sản phẩm'), actions: [
              IconButton(
                  tooltip: 'Giỏ hàng',
                  onPressed: () => Get.toNamed('/cart'),
                  icon: const Icon(Icons.shopping_bag_outlined))
            ]),
            body: product == null
                ? (snapshot.hasError
                    ? Notice(message(snapshot.error),
                        retry: () => setState(() => future =
                            api.product(int.parse(Get.parameters['id']!))))
                    : const Center(child: CircularProgressIndicator()))
                : ListView(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    children: [
                        ClipRRect(
                            borderRadius: BorderRadius.circular(24),
                            child: SizedBox(
                                height: 320,
                                child: PageView(children: [
                                  for (final image in product['images'] as List)
                                    CachedNetworkImage(
                                        imageUrl: '$image',
                                        fit: BoxFit.cover,
                                        errorWidget: (_, __, ___) => const Icon(
                                            Icons.image_outlined,
                                            size: 70))
                                ]))),
                        const SizedBox(height: 20),
                        Text('${product['category'] ?? 'Charmpion'}',
                            style: const TextStyle(
                                color: CharmpionPalette.mutedInk)),
                        Text('${product['name']}',
                            style: const TextStyle(
                                fontSize: 28, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 8),
                        Text(money(product['price']),
                            style: const TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w800,
                                color: CharmpionPalette.cherry)),
                        const SizedBox(height: 12),
                        Text((product['stock'] as num) > 0
                            ? 'Còn ${product['stock']} sản phẩm'
                            : 'Tạm hết hàng'),
                        const SizedBox(height: 24),
                        ShopCard(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                              const Text('Mô tả sản phẩm',
                                  style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w800)),
                              const SizedBox(height: 12),
                              SelectableText(
                                  '${product['description'] ?? ''}'
                                          .trim()
                                          .isEmpty
                                      ? 'Cửa hàng đang cập nhật mô tả cho sản phẩm này.'
                                      : '${product['description']}',
                                  style: const TextStyle(height: 1.6))
                            ])),
                        Row(children: [
                          const Expanded(
                              child: Text('Số lượng',
                                  style:
                                      TextStyle(fontWeight: FontWeight.w700))),
                          IconButton(
                              onPressed: quantity > 1
                                  ? () => setState(() => quantity--)
                                  : null,
                              icon: const Icon(Icons.remove_circle_outline)),
                          Text('$quantity'),
                          IconButton(
                              onPressed: quantity < (product['stock'] as num) &&
                                      quantity < 99
                                  ? () => setState(() => quantity++)
                                  : null,
                              icon: const Icon(Icons.add_circle_outline))
                        ]),
                      ]),
            bottomNavigationBar: product == null
                ? null
                : SafeArea(
                    child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Row(children: [
                          Expanded(
                              child: OutlinedButton(
                                  onPressed: (product['stock'] as num) > 0
                                      ? () => add(product)
                                      : null,
                                  child: const Text('Thêm vào giỏ'))),
                          const SizedBox(width: 12),
                          Expanded(
                              child: FilledButton(
                                  onPressed: (product['stock'] as num) > 0
                                      ? () => add(product, buy: true)
                                      : null,
                                  child: const Text('Mua ngay')))
                        ]))));
      });
}
