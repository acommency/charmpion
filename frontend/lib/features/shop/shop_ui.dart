import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import '../../app/data/api_service.dart' show mediaUrl;
import '../../app/theme/charmpion_theme.dart';

/// A small square picture of a product. Charm Studio designs and products
/// without a photo show an icon instead.
class ProductThumb extends StatelessWidget {
  const ProductThumb(this.imageUrl,
      {super.key, this.size = 56, this.design = false});
  final Object? imageUrl;
  final double size;
  final bool design;

  @override
  Widget build(BuildContext context) {
    final url = '${imageUrl ?? ''}';
    final fallback = ColoredBox(
        color: design ? CharmpionPalette.blush : CharmpionPalette.haze,
        child: Icon(design ? Icons.auto_awesome : Icons.inventory_2_outlined,
            size: size * .45,
            color: design ? Colors.white : CharmpionPalette.deepSea));
    return ClipRRect(
        borderRadius: BorderRadius.circular(size * .22),
        child: SizedBox.square(
            dimension: size,
            child: url.isEmpty
                ? fallback
                : CachedNetworkImage(
                    imageUrl: mediaUrl(url),
                    fit: BoxFit.cover,
                    placeholder: (_, __) => fallback,
                    errorWidget: (_, __, ___) => fallback)));
  }
}

const statuses = {
  'pending': 'Chờ xác nhận',
  'confirmed': 'Đã xác nhận',
  'packing': 'Đang đóng gói',
  'shipping': 'Đang giao',
  'completed': 'Hoàn tất',
  'cancelled': 'Đã hủy'
};
String money(Object? value) =>
    NumberFormat.currency(locale: 'vi_VN', symbol: '₫', decimalDigits: 0)
        .format(num.tryParse('$value') ?? 0);
String date(Object? value) {
  final d = DateTime.tryParse('$value')?.toLocal();
  return d == null ? '' : DateFormat('dd/MM/yyyy HH:mm').format(d);
}

String message(Object? error) {
  if (error is DioException) {
    final data = error.response?.data;
    if (data is Map) {
      final errors = data['errors'];
      if (errors is List && errors.isNotEmpty) {
        return '${errors.first['message']}';
      }
      if (data['message'] is String) return data['message'];
    }
    return 'Không kết nối được máy chủ. Vui lòng thử lại.';
  }
  return error.toString().replaceFirst('Exception: ', '');
}

void showError(Object error) =>
    Get.snackbar('Chưa thể thực hiện', message(error),
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: CharmpionPalette.clean);

class Notice extends StatelessWidget {
  const Notice(this.text,
      {super.key,
      this.retry,
      this.icon = Icons.inbox_outlined,
      this.action = 'Thử lại'});
  final String text;
  final VoidCallback? retry;
  final IconData icon;
  final String action;
  @override
  Widget build(BuildContext context) => Center(
      child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 42, color: CharmpionPalette.sea),
            const SizedBox(height: 14),
            Text(text, textAlign: TextAlign.center),
            if (retry != null) TextButton(onPressed: retry, child: Text(action))
          ])));
}

class ShopCard extends StatelessWidget {
  const ShopCard(
      {super.key,
      required this.child,
      this.padding = const EdgeInsets.all(18)});
  final Widget child;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: Padding(padding: padding, child: child)));
}

class StatusBadge extends StatelessWidget {
  const StatusBadge(this.status, {super.key});
  final String status;
  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
          color: status == 'cancelled'
              ? CharmpionPalette.blush.withValues(alpha: .3)
              : CharmpionPalette.heaven.withValues(alpha: .35),
          borderRadius: BorderRadius.circular(10)),
      child: Text(statuses[status] ?? status,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)));
}

Widget totalRow(String label, Object? amount,
        {bool strong = false, String? text}) =>
    Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(children: [
          Expanded(child: Text(label)),
          Text(text ?? money(amount),
              style: TextStyle(
                  fontWeight: strong ? FontWeight.w800 : FontWeight.w500,
                  fontSize: strong ? 20 : 15,
                  color: strong ? CharmpionPalette.cherry : null))
        ]));
EdgeInsets pagePadding(BuildContext context, {double size = 20}) =>
    EdgeInsets.fromLTRB(
        size, size, size, size + MediaQuery.viewPaddingOf(context).bottom);

InputDecoration field(String label) => InputDecoration(
    labelText: label,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
    filled: true,
    fillColor: Colors.white);
String? requiredText(String? value, int min) =>
    value == null || value.trim().length < min
        ? 'Vui lòng nhập đầy đủ thông tin.'
        : null;
String? validPhone(String? value) =>
    RegExp(r'^\+?[0-9 ()-]{8,20}$').hasMatch(value?.trim() ?? '')
        ? null
        : 'Số điện thoại chưa hợp lệ.';
