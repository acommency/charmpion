import 'admin_bases_page.dart';
import 'admin_charms_page.dart';
import 'admin_store_pages.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../app/data/api_service.dart';
import '../../app/links.dart';
import 'package:url_launcher/url_launcher.dart';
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
    setState(() {
      dashboard = request;
    });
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
            // Opens the shop as customers see it, in a new tab.
            if (shopUrl.isNotEmpty)
              IconButton(
                tooltip: 'Xem cửa hàng',
                icon: const Icon(Icons.storefront_outlined),
                onPressed: () =>
                    launchUrl(Uri.parse(shopUrl), webOnlyWindowName: '_blank'),
              ),
            IconButton(
              tooltip: 'Đăng xuất',
              icon: const Icon(Icons.logout),
              // The admin app's start page shows the sign-in form again.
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
                          onPressed: () => _open(const AdminCharmsPage()),
                          icon:
                              const Icon(Icons.auto_awesome_outlined, size: 18),
                          label: const Text('Charm Studio'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _open(const AdminBasesPage()),
                          icon: const Icon(Icons.gesture, size: 18),
                          label: const Text('Dây & phôi'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _open(const AdminCategoriesPage()),
                          icon: const Icon(Icons.category_outlined, size: 18),
                          label: const Text('Danh mục'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _open(const AdminBannersPage()),
                          icon: const Icon(Icons.view_carousel_outlined,
                              size: 18),
                          label: const Text('Banner'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _open(const AdminCouponsPage()),
                          icon:
                              const Icon(Icons.local_offer_outlined, size: 18),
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
                        OutlinedButton.icon(
                          onPressed: () => editShippingSettings(context),
                          icon: const Icon(Icons.local_shipping_outlined,
                              size: 18),
                          label: const Text('Phí vận chuyển'),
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
    final months = _lastSixMonths(
        List<Map<String, dynamic>>.from(data['monthly'] as List));
    final lowStock =
        List<Map<String, dynamic>>.from(data['low_stock'] as List? ?? []);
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
      Row(children: [
        Expanded(
            child: _statCard('Đơn hôm nay', '${summary['today_orders'] ?? 0}',
                Icons.today_outlined)),
        const SizedBox(width: 10),
        Expanded(
            child: _statCard(
                'Thu tháng này',
                adminMoney(months.isEmpty ? 0 : months.last.$2),
                Icons.calendar_month_outlined)),
      ]),
      const SizedBox(height: 10),
      _statCard('Doanh thu đã thu (tổng)', adminMoney(summary['revenue']),
          Icons.payments_outlined),
      if ((summary['out_of_stock'] as num? ?? 0) > 0)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
              '${summary['out_of_stock']} sản phẩm đang bán đã hết hàng.',
              style: const TextStyle(color: CharmpionPalette.cherry)),
        ),
      if (lowStock.isNotEmpty) ...[
        const SizedBox(height: 20),
        Text('Sắp hết hàng (còn ${data['low_stock_threshold'] ?? 5} trở xuống)',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        for (final product in lowStock)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.inventory_2_outlined,
                color:
                    product['stock'] == 0 ? CharmpionPalette.cherry : accent),
            title: Text('${product['name']}'),
            trailing: Text(
                product['stock'] == 0 ? 'Hết hàng' : 'Còn ${product['stock']}',
                style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: product['stock'] == 0
                        ? CharmpionPalette.cherry
                        : CharmpionPalette.ink)),
            onTap: () => _open(AdminProductEditor(product: product)),
          ),
      ],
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
      const SizedBox(height: 16),
      const Text('Doanh thu 6 tháng gần đây',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
      const SizedBox(height: 10),
      _revenueChart(months),
    ]);
  }

  /// The server sends the last six months in the shop's time zone, oldest
  /// first, with 0 for months without revenue.
  static List<(String, double)> _lastSixMonths(
          List<Map<String, dynamic>> monthly) =>
      [
        for (final row in monthly)
          ('${row['month']}', double.tryParse('${row['revenue']}') ?? 0)
      ];

  static String _short(double value) {
    if (value >= 1000000) {
      final millions = value / 1000000;
      return '${millions.toStringAsFixed(millions >= 10 ? 0 : 1).replaceAll('.', ',')}tr';
    }
    if (value >= 1000) return '${(value / 1000).round()}k';
    return value == 0 ? '' : value.toStringAsFixed(0);
  }

  Widget _revenueChart(List<(String, double)> months) {
    final highest = months.fold<double>(0, (a, m) => m.$2 > a ? m.$2 : a);
    return Container(
      height: 210,
      padding: const EdgeInsets.fromLTRB(10, 16, 10, 6),
      decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(18)),
      child: Stack(alignment: Alignment.center, children: [
        // Six empty bars alone look like a chart that failed to load.
        if (highest == 0)
          const Text('Chưa có doanh thu đã thu trong 6 tháng này.',
              style: TextStyle(color: CharmpionPalette.mutedInk)),
        BarChart(BarChartData(
        maxY: highest == 0 ? 1 : highest * 1.25,
        alignment: BarChartAlignment.spaceAround,
        gridData: const FlGridData(show: false),
        borderData: FlBorderData(show: false),
        barTouchData: BarTouchData(enabled: false),
        titlesData: FlTitlesData(
          leftTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          topTitles: AxisTitles(
              sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 22,
            getTitlesWidget: (value, _) => Text(
                _short(months[value.toInt()].$2),
                style: const TextStyle(
                    fontSize: 11, fontWeight: FontWeight.w700, color: accent)),
          )),
          bottomTitles: AxisTitles(
              sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 26,
            getTitlesWidget: (value, _) {
              final parts = months[value.toInt()].$1.split('-');
              return Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('${int.parse(parts[1])}/${parts[0].substring(2)}',
                    style: const TextStyle(fontSize: 11)),
              );
            },
          )),
        ),
        barGroups: [
          for (var i = 0; i < months.length; i++)
            BarChartGroupData(x: i, barRods: [
              BarChartRodData(
                toY: months[i].$2,
                width: 22,
                color:
                    i == months.length - 1 ? accent : CharmpionPalette.heaven,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(6)),
              ),
            ]),
        ],
      )),
      ]),
    );
  }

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
