import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:iconsax/iconsax.dart';
import '../../app/data/api_service.dart' show mediaUrl;
import '../../app/data/cart_service.dart';
import '../../app/data/wishlist_service.dart';
import '../../app/theme/charmpion_theme.dart';
import 'shop_ui.dart';

void addToCart(Map<String, dynamic> product, {int quantity = 1}) {
  try {
    Get.find<CartService>().add(product, quantity: quantity);
  } catch (error) {
    showError(error);
    return;
  }
  Get.snackbar('Đã thêm vào túi', '${product['name']} đang chờ bạn nhé',
      snackPosition: SnackPosition.BOTTOM,
      backgroundColor: CharmpionPalette.clean,
      colorText: CharmpionPalette.ink);
}

class WishlistButton extends StatelessWidget {
  const WishlistButton(this.productId,
      {super.key, this.size = 20, this.filled = true});
  final Object? productId;
  final double size;
  final bool filled;
  @override
  Widget build(BuildContext context) {
    if (!Get.isRegistered<WishlistService>()) return const SizedBox.shrink();
    final wishlist = Get.find<WishlistService>();
    return Obx(() {
      final saved = wishlist.contains(productId);
      final icon = Icon(saved ? Iconsax.heart5 : Iconsax.heart,
          color: saved ? CharmpionPalette.lips : CharmpionPalette.ink,
          size: size);
      return IconButton(
        tooltip: saved ? 'Bỏ yêu thích' : 'Yêu thích',
        style: filled
            ? IconButton.styleFrom(
                backgroundColor: Colors.white.withValues(alpha: .88))
            : null,
        onPressed: () async {
          try {
            await wishlist.toggle(productId);
          } catch (error) {
            showError(error);
          }
        },
        icon: icon,
      );
    });
  }
}

class RatingLine extends StatelessWidget {
  const RatingLine(this.product, {super.key, this.compact = true});
  final Map<String, dynamic> product;
  final bool compact;
  @override
  Widget build(BuildContext context) {
    final rating = num.tryParse('${product['rating']}') ?? 0;
    final count = num.tryParse('${product['review_count']}') ?? 0;
    final sold = num.tryParse('${product['sold_count']}') ?? 0;
    final parts = <String>[
      if (count > 0) '${rating.toStringAsFixed(1)} ($count)',
      if (sold > 0) 'Đã bán $sold',
    ];
    if (parts.isEmpty) return const SizedBox.shrink();
    return Row(mainAxisSize: MainAxisSize.min, children: [
      if (count > 0)
        Icon(Icons.star_rounded,
            size: compact ? 14 : 18, color: CharmpionPalette.gold),
      if (count > 0) const SizedBox(width: 2),
      Flexible(
          child: Text(parts.join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: compact ? 11 : 14,
                  color: CharmpionPalette.mutedInk))),
    ]);
  }
}

class ProductCard extends StatelessWidget {
  const ProductCard(this.product, {super.key, this.width});
  final Map<String, dynamic> product;
  final double? width;
  @override
  Widget build(BuildContext context) {
    final outOfStock = ((product['stock'] as num?) ?? 0) <= 0;
    // Announced as a button so screen readers say the card opens the product.
    return Semantics(
      button: true,
      child: GestureDetector(
        onTap: () => Get.toNamed('/products/${product['id']}'),
        child: Container(
          width: width,
          decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              boxShadow: [
                BoxShadow(
                    color: Colors.black.withValues(alpha: .035),
                    blurRadius: 14,
                    offset: const Offset(0, 5))
              ]),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
                child: Stack(fit: StackFit.expand, children: [
              ClipRRect(
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(18)),
                  child: CachedNetworkImage(
                      imageUrl: mediaUrl(product['image_url']),
                      fit: BoxFit.cover,
                      errorWidget: (context, url, error) => Container(
                          color: CharmpionPalette.heaven,
                          child: const Icon(Iconsax.heart,
                              color: CharmpionPalette.sea)))),
              Positioned(
                  top: 4, right: 4, child: WishlistButton(product['id'])),
              if (outOfStock)
                Positioned(
                    left: 8,
                    bottom: 8,
                    child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: .6),
                            borderRadius: BorderRadius.circular(8)),
                        child: const Text('Hết hàng',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w700)))),
            ])),
            Padding(
                padding: const EdgeInsets.fromLTRB(11, 9, 4, 6),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (product['category'] case final String category)
                        Text(category,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 11,
                                color: CharmpionPalette.mutedInk)),
                      // Two lines, always the same height, so long names such as
                      // "Dây đeo handmade charm xanh lá mix trắng" stay
                      // distinguishable and cards line up.
                      SizedBox(
                        height: 34,
                        child: Text('${product['name']}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 13.5,
                                height: 1.25,
                                fontWeight: FontWeight.w700,
                                color: CharmpionPalette.ink)),
                      ),
                      RatingLine(product),
                      Row(children: [
                        Expanded(
                            child: Text(money(product['price']),
                                style: const TextStyle(
                                    color: CharmpionPalette.cherry,
                                    fontWeight: FontWeight.w800))),
                        IconButton(
                            tooltip: 'Thêm vào giỏ',
                            visualDensity: VisualDensity.compact,
                            onPressed:
                                outOfStock ? null : () => addToCart(product),
                            icon: const Icon(Iconsax.add_circle5,
                                color: CharmpionPalette.deepSea, size: 23)),
                      ]),
                    ])),
          ]),
        ),
      ),
    );
  }
}
