import 'admin_store_pages.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../app/data/api_service.dart';
import '../../app/theme/charmpion_theme.dart';
import 'admin_orders_page.dart';
import 'admin_products_page.dart';
import 'admin_ui.dart';

class AdminPage extends StatefulWidget {
  const AdminPage({super.key});

  @override
  State<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends State<AdminPage> {
  final api = Get.find<ApiService>();
  late Future<Map<String, dynamic>> dashboard;
  static const accent = CharmpionPalette.deepSea;

  @override
  void initState() {
    super.initState();
    dashboard = api.dashboard();
  }

  Future<void> _refresh() async {
    final request = api.dashboard();
    setState(() => dashboard = request);
    await request.then<void>((_) {}, onError: (Object _, StackTrace __) {});
  }

  Future<void> _open(Widget page) async {
    await Navigator.of(context)
        .push<void>(MaterialPageRoute(builder: (_) => page));
    if (mounted) await _refresh();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Quản trị Charmpion',
              style: TextStyle(fontWeight: FontWeight.w800)),
          actions: [
            IconButton(
              tooltip: 'Đăng xuất',
              icon: const Icon(Icons.logout),
              onPressed: () async {
                await api.signOut();
                Get.offAllNamed('/');
              },
            ),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: CharmpionPalette.morning,
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Cửa hàng của bạn',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            color: CharmpionPalette.ink,
                          )),
                      const SizedBox(height: 12),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        FilledButton.icon(
                          onPressed: () => _open(const AdminProductsPage()),
                          icon:
                              const Icon(Icons.inventory_2_outlined, size: 18),
                          label: const Text('Sản phẩm'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _open(const AdminOrdersPage()),
                          icon:
                              const Icon(Icons.receipt_long_outlined, size: 18),
                          label: const Text('Đơn hàng'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _open(const AdminCategoriesPage()),
                          icon: const Icon(Icons.category_outlined, size: 18),
                          label: const Text('Danh mục'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _open(const AdminBannersPage()),
                          icon: const Icon(Icons.view_carousel_outlined, size: 18),
                          label: const Text('Banner'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _open(const AdminCouponsPage()),
                          icon: const Icon(Icons.local_offer_outlined, size: 18),
                          label: const Text('Voucher'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _open(const AdminUsersPage()),
                          icon: const Icon(Icons.people_outline, size: 18),
                          label: const Text('Khách hàng'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _open(const AdminReviewsPage()),
                          icon: const Icon(Icons.star_outline, size: 18),
                          label: const Text('Đánh giá'),
                        ),
                      ]),
                    ]),
              ),
              const SizedBox(height: 18),
              FutureBuilder<Map<String, dynamic>>(
                future: dashboard,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const LinearProgressIndicator();
                  }
                  if (!snapshot.hasData) {
                    return AdminNotice(
                      message: adminError(snapshot.error),
                      icon: Icons.error_outline,
                      retry: _refresh,
                    );
                  }
                  return _overview(snapshot.data!);
                },
              ),
            ],
          ),
        ),
      );

  Widget _overview(Map<String, dynamic> data) {
    final summary = data['summary'] as Map;
    final recent = List<Map<String, dynamic>>.from(data['recent'] as List);
    final monthly = List<Map<String, dynamic>>.from(data['monthly'] as List);
    final pending = summary['pending'] ?? 0;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(
            child: _statCard(
          'Đang bán',
          '${summary['products'] ?? 0}',
          Icons.storefront_outlined,
          onTap: () => _open(const AdminProductsPage()),
        )),
        const SizedBox(width: 10),
        Expanded(
            child: _statCard(
          'Đơn chờ',
          '$pending',
          Icons.pending_actions,
          onTap: () => _open(const AdminOrdersPage(initialStatus: 'pending')),
        )),
      ]),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(
            child: _statCard(
                'Khách hàng', '${summary['customers']}', Icons.people_outline)),
        const SizedBox(width: 10),
        Expanded(
            child: _statCard('Tổng số đơn', '${summary['orders']}',
                Icons.shopping_bag_outlined)),
      ]),
      const SizedBox(height: 10),
      _statCard('Doanh thu đã thu', adminMoney(summary['revenue']),
          Icons.payments_outlined),
      if ((summary['out_of_stock'] as num? ?? 0) > 0)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
              '${summary['out_of_stock']} sản phẩm đang bán đã hết hàng.',
              style: const TextStyle(color: CharmpionPalette.cherry)),
        ),
      const SizedBox(height: 20),
      Row(children: [
        const Expanded(
            child: Text('Đơn gần đây',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
        TextButton(
            onPressed: () => _open(const AdminOrdersPage()),
            child: const Text('Xem tất cả')),
      ]),
      if (recent.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Text('Chưa có đơn hàng. Đơn mới sẽ xuất hiện ở đây.'),
        ),
      for (final order in recent)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.receipt_long_outlined, color: accent),
          title: Text('${order['order_code']}'),
          subtitle: Text(orderStatuses[order['status']] ?? 'Đơn hàng'),
          trailing: Text(adminMoney(order['total_amount'])),
          onTap: () => _open(AdminOrderDetailPage(id: order['id'] as int)),
        ),
      if (monthly.isNotEmpty) ...[
        const SizedBox(height: 16),
        const Text('Doanh thu theo tháng',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        _revenueChart(monthly),
      ],
    ]);
  }

  Widget _revenueChart(List<Map<String, dynamic>> monthly) => Container(
        height: 190,
        padding: const EdgeInsets.fromLTRB(14, 18, 14, 8),
        decoration: BoxDecoration(
            color: Colors.white, borderRadius: BorderRadius.circular(18)),
        child: LineChart(LineChartData(
          minX: -.25,
          maxX: monthly.length - .75,
          minY: 0,
          gridData: const FlGridData(drawVerticalLine: false),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            leftTitles:
                const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            topTitles:
                const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles:
                const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            bottomTitles: AxisTitles(
                sideTitles: SideTitles(
              showTitles: true,
              interval: 1,
              reservedSize: 28,
              getTitlesWidget: (value, _) {
                final index = value.toInt();
                if (index < 0 || index >= monthly.length || value != index) {
                  return const SizedBox.shrink();
                }
                final month = '${monthly[index]['month']}'.split('-');
                return Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(month.reversed.join('/'),
                      style: const TextStyle(fontSize: 10)),
                );
              },
            )),
          ),
          lineBarsData: [
            LineChartBarData(
              color: accent,
              barWidth: 3,
              spots: [
                for (var i = 0; i < monthly.length; i++)
                  FlSpot(i.toDouble(),
                      double.tryParse('${monthly[i]['revenue']}') ?? 0),
              ],
            ),
          ],
        )),
      );

  Widget _statCard(String label, String value, IconData icon,
          {VoidCallback? onTap}) =>
      Card(
        margin: EdgeInsets.zero,
        color: Colors.white,
        child: ListTile(
          dense: true,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          leading: Icon(icon, color: accent, size: 21),
          title: Text(label),
          subtitle: Text(value,
              style: const TextStyle(
                  fontSize: 16, fontWeight: FontWeight.w800, color: accent)),
          onTap: onTap,
        ),
      );
}
