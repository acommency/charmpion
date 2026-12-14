import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../../app/data/api_service.dart';
import '../../app/theme/charmpion_theme.dart';

/// What the profile page shows about the customer's shopping, read from
/// `GET /me/summary`.
class AccountSummary {
  const AccountSummary({
    required this.orders,
    required this.orderCount,
    required this.totalSpent,
    required this.wishlistCount,
    required this.reviewCount,
    required this.toReviewCount,
  });

  factory AccountSummary.fromJson(Map<String, dynamic> json) {
    int count(Object? value) => (num.tryParse('${value ?? 0}') ?? 0).toInt();
    final orders = json['orders'] is Map ? json['orders'] as Map : const {};
    return AccountSummary(
      orders: {
        for (final entry in orders.entries) '${entry.key}': count(entry.value)
      },
      orderCount: count(json['order_count']),
      totalSpent: count(json['total_spent']),
      wishlistCount: count(json['wishlist_count']),
      reviewCount: count(json['review_count']),
      toReviewCount: count(json['to_review_count']),
    );
  }

  final Map<String, int> orders;
  final int orderCount, totalSpent, wishlistCount, reviewCount, toReviewCount;

  int ordersIn(String status) => orders[status] ?? 0;
}

const genders = {'female': 'Nữ', 'male': 'Nam', 'other': 'Khác'};

/// The customer's photo, or the first letter of their name when there is
/// none or it cannot be loaded.
class UserAvatar extends StatelessWidget {
  const UserAvatar({super.key, this.name, this.url, this.radius = 30});
  final String? name, url;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final initial = (name ?? '').trim().isEmpty
        ? '?'
        : name!.trim().substring(0, 1).toUpperCase();
    final letter = CircleAvatar(
        radius: radius,
        backgroundColor: CharmpionPalette.heaven,
        child: Text(initial,
            style: TextStyle(
                fontSize: radius * .8,
                fontWeight: FontWeight.w700,
                color: CharmpionPalette.deepSea)));
    if (url == null || url!.isEmpty) return letter;
    return ClipOval(
        child: CachedNetworkImage(
            imageUrl: mediaUrl(url),
            width: radius * 2,
            height: radius * 2,
            fit: BoxFit.cover,
            placeholder: (_, __) => letter,
            errorWidget: (_, __, ___) => letter));
  }
}

/// Keeps forms and lists at a readable width on tablets and the web,
/// centred, instead of stretching across the whole window.
class Readable extends StatelessWidget {
  const Readable({super.key, required this.child, this.maxWidth = 640});
  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth), child: child));
}
