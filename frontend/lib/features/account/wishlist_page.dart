import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../app/data/wishlist_service.dart';
import '../shop/product_card.dart';
import '../shop/shop_ui.dart';

class WishlistPage extends StatefulWidget {
  const WishlistPage({super.key});
  @override
  State<WishlistPage> createState() => _WishlistPageState();
}

class _WishlistPageState extends State<WishlistPage> {
  final wishlist = Get.find<WishlistService>();
  late Future<List<Map<String, dynamic>>> future = wishlist.refresh();

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Sản phẩm yêu thích')),
      body: FutureBuilder<List<Map<String, dynamic>>>(
          future: future,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Notice(message(snapshot.error),
                  retry: () => setState(() {
                        future = wishlist.refresh();
                      }));
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            return Obx(() {
              // Read the saved ids even when the list is empty: Obx must
              // always use an observable, and un-hearting a product here
              // removes it from the page at once.
              final saved = wishlist.ids.toSet();
              final items = snapshot.data!
                  .where((p) => saved.contains(int.tryParse('${p['id']}')))
                  .toList();
              if (items.isEmpty) {
                return const Notice(
                    'Bạn chưa lưu sản phẩm nào. Chạm vào biểu tượng trái tim để lưu món mình thích nhé.',
                    icon: Icons.favorite_border);
              }
              return GridView.builder(
                  padding: pagePadding(context, size: 16),
                  itemCount: items.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      mainAxisSpacing: 14,
                      crossAxisSpacing: 12,
                      childAspectRatio: .6),
                  itemBuilder: (context, index) => ProductCard(items[index]));
            });
          }));
}
