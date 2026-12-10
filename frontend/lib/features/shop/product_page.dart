import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../app/data/api_service.dart';
import '../../app/data/cart_service.dart';
import '../../app/theme/charmpion_theme.dart';
import 'product_card.dart';
import 'reviews.dart';
import 'shop_ui.dart';

class ProductPage extends StatefulWidget {
  const ProductPage({super.key});
  @override
  State<ProductPage> createState() => _ProductPageState();
}

class _ProductPageState extends State<ProductPage> {
  final api = Get.find<ApiService>();
  late Future<Map<String, dynamic>> future =
      api.product(id);
  late final int id = int.parse(Get.parameters['id']!);
  int quantity = 1;
  Map<String, dynamic>? reviews;
  Map<String, dynamic>? mine;

  @override
  void initState() {
    super.initState();
    loadReviews();
  }

  Future<void> loadReviews() async {
    try {
      final data = await api.productReviews(id);
      Map<String, dynamic>? own;
      if (api.user.value != null) own = await api.myReview(id);
      if (mounted) {
        setState(() {
          reviews = data;
          mine = own;
        });
      }
    } catch (_) {
      // Reviews are optional on this page; the product stays purchasable.
    }
  }

  Future<void> writeReview(Map<String, dynamic> product) async {
    if (await showReviewSheet(id, '${product['name']}',
        existing: mine?['review'] as Map<String, dynamic>?)) {
      Get.snackbar('Cảm ơn bạn!', 'Đánh giá của bạn đã được lưu.',
          snackPosition: SnackPosition.BOTTOM);
      setState(() => future = api.product(id));
      await loadReviews();
    }
  }

  Widget reviewSection(Map<String, dynamic> product) {
    final summary = reviews?['summary'] as Map?;
    final list = (reviews?['data'] as List?) ?? const [];
    final count = (summary?['count'] as num?) ?? 0;
    final average = (summary?['average'] as num?) ?? 0;
    final canReview = mine?['can_review'] == true;
    return ShopCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        const Expanded(
            child: Text('Đánh giá sản phẩm',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
        if (canReview)
          TextButton(
              onPressed: () => writeReview(product),
              child: Text(mine?['review'] == null ? 'Viết đánh giá' : 'Sửa')),
      ]),
      if (count == 0)
        const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text('Chưa có đánh giá nào. Hãy là người đầu tiên sau khi nhận hàng nhé!',
                style: TextStyle(color: CharmpionPalette.mutedInk)))
      else ...[
        Row(children: [
          Text(average.toStringAsFixed(1),
              style:
                  const TextStyle(fontSize: 30, fontWeight: FontWeight.w900)),
          const SizedBox(width: 10),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Stars(average, size: 18),
            Text('$count đánh giá',
                style: const TextStyle(color: CharmpionPalette.mutedInk)),
          ]),
        ]),
        const Divider(),
        for (final review in list.take(5))
          ReviewTile(Map<String, dynamic>.from(review as Map)),
        if (list.length > 5)
          TextButton(
              onPressed: () => Get.bottomSheet(
                  SafeArea(
                      child: ListView(
                          padding: const EdgeInsets.all(20),
                          children: [
                        Text('Tất cả $count đánh giá',
                            style: const TextStyle(
                                fontSize: 18, fontWeight: FontWeight.w800)),
                        for (final review in list)
                          ReviewTile(Map<String, dynamic>.from(review as Map)),
                      ])),
                  isScrollControlled: true,
                  backgroundColor: CharmpionPalette.clean),
              child: const Text('Xem tất cả đánh giá')),
      ],
    ]));
  }

  Widget relatedSection(List related) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: Text('Có thể bạn cũng thích',
                    style:
                        TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
            SizedBox(
                height: 250,
                child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: related.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 12),
                    itemBuilder: (context, index) => ProductCard(
                        Map<String, dynamic>.from(related[index] as Map),
                        width: 160))),
          ]);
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
              WishlistButton(id, filled: false, size: 22),
              IconButton(
                  tooltip: 'Giỏ hàng',
                  onPressed: () => Get.toNamed('/cart'),
                  icon: const Icon(Icons.shopping_bag_outlined))
            ]),
            body: product == null
                ? (snapshot.hasError
                    ? Notice(message(snapshot.error),
                        retry: () => setState(() => future =
                            api.product(id)))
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
                        const SizedBox(height: 6),
                        RatingLine(product, compact: false),
                        const SizedBox(height: 8),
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
                        const SizedBox(height: 12),
                        reviewSection(product),
                        if ((product['related'] as List?)?.isNotEmpty == true)
                          relatedSection(product['related'] as List),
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
