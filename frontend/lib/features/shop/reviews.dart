import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../app/data/api_service.dart';
import '../../app/theme/charmpion_theme.dart';
import 'shop_ui.dart';
import '../account/profile_widgets.dart';

class Stars extends StatelessWidget {
  const Stars(this.value, {super.key, this.size = 16});
  final num value;
  final double size;
  @override
  Widget build(BuildContext context) => Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (index) {
        final fill = value - index;
        return Icon(
            fill >= 1
                ? Icons.star_rounded
                : fill >= .5
                    ? Icons.star_half_rounded
                    : Icons.star_outline_rounded,
            size: size,
            color: CharmpionPalette.gold);
      }));
}

/// Opens the review form. Returns true when a review was saved.
Future<bool> showReviewSheet(int productId, String productName,
    {Map<String, dynamic>? existing}) async {
  final saved = await Get.bottomSheet<bool>(
      _ReviewSheet(productId, productName, existing),
      isScrollControlled: true,
      backgroundColor: CharmpionPalette.clean,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))));
  return saved == true;
}

class _ReviewSheet extends StatefulWidget {
  const _ReviewSheet(this.productId, this.productName, this.existing);
  final int productId;
  final String productName;
  final Map<String, dynamic>? existing;
  @override
  State<_ReviewSheet> createState() => _ReviewSheetState();
}

class _ReviewSheetState extends State<_ReviewSheet> {
  late int rating = (widget.existing?['rating'] as num?)?.toInt() ?? 5;
  late final comment =
      TextEditingController(text: '${widget.existing?['comment'] ?? ''}');
  bool busy = false;
  String? error;

  @override
  void dispose() {
    comment.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await Get.find<ApiService>()
          .saveReview(widget.productId, rating, comment.text.trim());
      Get.back(result: true);
    } catch (e) {
      setState(() => error = message(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
      padding: EdgeInsets.fromLTRB(
          20, 20, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
            Text(widget.existing == null ? 'Viết đánh giá' : 'Sửa đánh giá',
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            Text(widget.productName,
                style: const TextStyle(color: CharmpionPalette.mutedInk)),
            const SizedBox(height: 12),
            Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                    5,
                    (index) => IconButton(
                        tooltip: '${index + 1} sao',
                        onPressed: () => setState(() => rating = index + 1),
                        icon: Icon(
                            index < rating
                                ? Icons.star_rounded
                                : Icons.star_outline_rounded,
                            size: 36,
                            color: CharmpionPalette.gold)))),
            const SizedBox(height: 8),
            TextField(
                controller: comment,
                maxLength: 1000,
                maxLines: 4,
                decoration: field('Chia sẻ cảm nhận của bạn (không bắt buộc)')),
            if (error != null)
              Text(error!,
                  style: const TextStyle(color: CharmpionPalette.cherry)),
            const SizedBox(height: 8),
            FilledButton(
                onPressed: busy ? null : submit,
                child: Text(busy ? 'Đang gửi...' : 'Gửi đánh giá')),
          ])));
}

class ReviewTile extends StatelessWidget {
  const ReviewTile(this.review, {super.key});
  final Map<String, dynamic> review;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          UserAvatar(
              name: '${review['user_name']}',
              url: review['user_avatar'] as String?,
              radius: 15),
          const SizedBox(width: 10),
          Expanded(
              child: Text('${review['user_name']}',
                  style: const TextStyle(fontWeight: FontWeight.w700))),
          Text(date(review['updated_at'] ?? review['created_at']),
              style: const TextStyle(
                  fontSize: 12, color: CharmpionPalette.mutedInk)),
        ]),
        const SizedBox(height: 4),
        Stars(num.tryParse('${review['rating']}') ?? 0, size: 15),
        if ('${review['comment'] ?? ''}'.trim().isNotEmpty) ...[
          const SizedBox(height: 6),
          Text('${review['comment']}', style: const TextStyle(height: 1.5)),
        ],
      ]));
}
