import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../app/theme/charmpion_theme.dart';

const orderStatuses = {
  'pending': 'Chờ xác nhận',
  'confirmed': 'Đã xác nhận',
  'packing': 'Đang đóng gói',
  'shipping': 'Đang giao',
  'completed': 'Hoàn tất',
  'cancelled': 'Đã hủy',
};

const paymentStatuses = {
  'unpaid': 'Chưa thanh toán',
  'paid': 'Đã thanh toán',
  'refunded': 'Đã hoàn tiền',
};

final _currency =
    NumberFormat.currency(locale: 'vi_VN', symbol: '₫', decimalDigits: 0);

String adminMoney(Object? amount) =>
    _currency.format(num.tryParse('$amount') ?? 0);

String adminDate(Object? value) {
  final date = DateTime.tryParse('$value')?.toLocal();
  return date == null ? '' : DateFormat('dd/MM/yyyy HH:mm').format(date);
}

String adminError(Object? error) {
  if (error is DioException) {
    final body = error.response?.data;
    if (body is Map && body['message'] is String) {
      return body['message'] as String;
    }
  }
  return 'Không tải được dữ liệu. Vui lòng thử lại.';
}

class AdminNotice extends StatelessWidget {
  const AdminNotice(
      {super.key, required this.message, required this.icon, this.retry});
  final String message;
  final IconData icon;
  final VoidCallback? retry;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, color: CharmpionPalette.deepSea, size: 36),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            if (retry != null)
              TextButton(onPressed: retry, child: const Text('Thử lại')),
          ]),
        ),
      );
}

class AdminPagedList extends StatelessWidget {
  const AdminPagedList({
    super.key,
    required this.future,
    required this.page,
    required this.onPage,
    required this.onRefresh,
    required this.empty,
    required this.itemBuilder,
  });
  final Future<Map<String, dynamic>> future;
  final int page;
  final ValueChanged<int> onPage;
  final Future<void> Function() onRefresh;
  final String empty;
  final Widget Function(Map<String, dynamic>) itemBuilder;

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
        future: future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (!snapshot.hasData) {
            return AdminNotice(
              message: adminError(snapshot.error),
              icon: Icons.error_outline,
              retry: onRefresh,
            );
          }
          final rows =
              List<Map<String, dynamic>>.from(snapshot.data!['data'] as List);
          final more = snapshot.data!['has_more'] == true;
          return RefreshIndicator(
            onRefresh: onRefresh,
            child: ListView.builder(
              key: ValueKey(page),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              physics: const AlwaysScrollableScrollPhysics(),
              itemCount: rows.length + 1,
              itemBuilder: (context, index) {
                if (index < rows.length) return itemBuilder(rows[index]);
                return Column(children: [
                  if (rows.isEmpty)
                    AdminNotice(message: empty, icon: Icons.inbox_outlined),
                  if (more || page > 1)
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      IconButton(
                        tooltip: 'Trang trước',
                        onPressed: page > 1 ? () => onPage(page - 1) : null,
                        icon: const Icon(Icons.chevron_left),
                      ),
                      Text('Trang $page'),
                      IconButton(
                        tooltip: 'Trang sau',
                        onPressed: more ? () => onPage(page + 1) : null,
                        icon: const Icon(Icons.chevron_right),
                      ),
                    ]),
                ]);
              },
            ),
          );
        },
      );
}
