import 'dart:async';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../app/data/api_service.dart';
import '../../app/theme/charmpion_theme.dart';
import '../shop/reviews.dart';
import '../shop/shop_ui.dart';

class OrdersPage extends StatefulWidget {
  const OrdersPage({super.key});
  @override
  State<OrdersPage> createState() => _OrdersPageState();
}

class _OrdersPageState extends State<OrdersPage> {
  final api = Get.find<ApiService>();
  final rows = <Map<String, dynamic>>[];
  String? status;
  int page = 1;
  bool loading = true, more = false;
  Object? error;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load({bool next = false}) async {
    if (next && loading) return;
    setState(() {
      loading = true;
      error = null;
    });
    final nextPage = next ? page + 1 : 1;
    try {
      final result = await api.orders(page: nextPage, status: status);
      if (mounted) {
        setState(() {
          if (!next) rows.clear();
          rows.addAll(List<Map<String, dynamic>>.from(result['data']));
          page = nextPage;
          more = result['has_more'] == true;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = e);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Đơn hàng của tôi')),
      body: Column(children: [
        SizedBox(
            height: 56,
            child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  for (final key in <String?>[null, ...statuses.keys])
                    Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                            label:
                                Text(key == null ? 'Tất cả' : statuses[key]!),
                            selected: status == key,
                            onSelected: loading
                                ? null
                                : (_) {
                                    status = key;
                                    load();
                                  }))
                ])),
        Expanded(
            child: loading && rows.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : error != null
                    ? Notice(message(error), retry: () => load())
                    : rows.isEmpty
                        ? const Notice('Bạn chưa có đơn hàng ở mục này.',
                            icon: Icons.receipt_long_outlined)
                        : RefreshIndicator(
                            onRefresh: () => load(),
                            child: ListView(
                                padding: pagePadding(context, size: 18),
                                children: [
                                  for (final order in rows)
                                    InkWell(
                                        borderRadius: BorderRadius.circular(20),
                                        onTap: () async {
                                          await Get.toNamed(
                                              '/orders/${order['id']}');
                                          if (mounted) load();
                                        },
                                        child: ShopCard(
                                            child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                              Row(children: [
                                                Expanded(
                                                    child: Text(
                                                        '${order['order_code']}',
                                                        style: const TextStyle(
                                                            fontWeight:
                                                                FontWeight
                                                                    .w800))),
                                                StatusBadge(
                                                    '${order['status']}')
                                              ]),
                                              const SizedBox(height: 12),
                                              Text(
                                                  '${order['first_product'] ?? 'Đơn hàng'}',
                                                  style: const TextStyle(
                                                      fontSize: 17,
                                                      fontWeight:
                                                          FontWeight.w600)),
                                              Text(
                                                  '${order['item_count'] ?? 0} sản phẩm · ${date(order['created_at'])}',
                                                  style: const TextStyle(
                                                      color: CharmpionPalette
                                                          .mutedInk)),
                                              const SizedBox(height: 12),
                                              Row(children: [
                                                Expanded(
                                                    child: Text(order[
                                                                'payment_status'] ==
                                                            'paid'
                                                        ? 'Đã thanh toán'
                                                        : order['payment_method'] ==
                                                                'cod'
                                                            ? 'Thanh toán khi nhận'
                                                            : 'Chờ thanh toán')),
                                                Text(
                                                    money(
                                                        order['total_amount']),
                                                    style: const TextStyle(
                                                        fontWeight:
                                                            FontWeight.w800,
                                                        color: CharmpionPalette
                                                            .cherry))
                                              ]),
                                            ]))),
                                  if (more)
                                    TextButton(
                                        onPressed: loading
                                            ? null
                                            : () => load(next: true),
                                        child: Text(loading
                                            ? 'Đang tải...'
                                            : 'Xem thêm đơn hàng'))
                                ]))),
      ]));
}

class OrderDetailPage extends StatefulWidget {
  const OrderDetailPage({super.key});
  @override
  State<OrderDetailPage> createState() => _OrderDetailPageState();
}

class _OrderDetailPageState extends State<OrderDetailPage>
    with WidgetsBindingObserver {
  final api = Get.find<ApiService>();
  late final int id = int.parse(Get.parameters['id']!);
  Map<String, dynamic>? order;
  Object? error;
  bool busy = false, fetching = false;
  Timer? timer;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
    timer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted &&
          ModalRoute.of(context)?.isCurrent == true &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        load();
      }
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) load();
  }

  Future<void> load() async {
    if (fetching) return;
    fetching = true;
    try {
      final value = await api.order(id);
      if (mounted) {
        setState(() {
          order = value;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = e);
    } finally {
      fetching = false;
    }
  }

  Future<void> action(
      String title, String description, Future<void> Function() work) async {
    final yes = await Get.dialog<bool>(
        AlertDialog(title: Text(title), content: Text(description), actions: [
      TextButton(
          onPressed: () => Get.back(result: false),
          child: const Text('Quay lại')),
      FilledButton(
          onPressed: () => Get.back(result: true),
          child: const Text('Xác nhận'))
    ]));
    if (yes != true || busy) return;
    setState(() => busy = true);
    try {
      await work();
      await load();
    } catch (e) {
      showError(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = order;
    return Scaffold(
        appBar: AppBar(title: const Text('Theo dõi đơn hàng'), actions: [
          IconButton(
              onPressed: load,
              tooltip: 'Tải lại',
              icon: const Icon(Icons.refresh))
        ]),
        body: data == null
            ? (error != null
                ? Notice(message(error), retry: load)
                : const Center(child: CircularProgressIndicator()))
            : RefreshIndicator(
                onRefresh: load,
                child: ListView(
                    padding: pagePadding(context, size: 20),
                    children: [
                      ShopCard(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            StatusBadge('${data['status']}'),
                            const SizedBox(height: 12),
                            SelectableText('${data['order_code']}',
                                style: const TextStyle(
                                    fontSize: 23, fontWeight: FontWeight.w800)),
                            Text('Đặt lúc ${date(data['created_at'])}'),
                            const SizedBox(height: 10),
                            Text(
                                data['payment_status'] == 'paid'
                                    ? 'Đã thanh toán'
                                    : data['payment_status'] == 'refunded'
                                        ? 'Đã hoàn tiền'
                                        : data['payment_method'] == 'cod'
                                            ? 'Thanh toán khi nhận hàng'
                                            : 'Đang chờ chuyển khoản',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: CharmpionPalette.deepSea)),
                            if (data['status'] == 'cancelled' &&
                                data['payment_status'] == 'paid')
                              const Text(
                                  'Đơn đã hủy nhưng đã nhận chuyển khoản. Vui lòng liên hệ cửa hàng để xử lý hoàn tiền.'),
                            if (data['payment_method'] == 'vietqr' &&
                                data['payment_status'] == 'unpaid' &&
                                data['status'] != 'cancelled')
                              Padding(
                                  padding: const EdgeInsets.only(top: 12),
                                  child: FilledButton(
                                      onPressed: busy
                                          ? null
                                          : () async {
                                              await Get.toNamed('/payment/$id');
                                              await load();
                                            },
                                      child: const Text(
                                          'Tiếp tục thanh toán QR'))),
                          ])),
                      ShopCard(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            const Text('Tiến trình đơn hàng',
                                style: TextStyle(
                                    fontSize: 19, fontWeight: FontWeight.w800)),
                            const SizedBox(height: 12),
                            for (final step in data['history'] as List)
                              ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  leading: const Icon(
                                      Icons.check_circle_outline,
                                      color: CharmpionPalette.sea),
                                  title: Text(statuses[step['status']] ??
                                      'Cập nhật đơn hàng'),
                                  subtitle: Text(
                                      '${step['note'] ?? ''}\n${date(step['created_at'])}'))
                          ])),
                      if (data['shipment'] != null)
                        ShopCard(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                              const Text('Thông tin vận chuyển',
                                  style: TextStyle(
                                      fontSize: 19,
                                      fontWeight: FontWeight.w800)),
                              const SizedBox(height: 10),
                              Text('${data['shipment']['carrier'] ?? ''}'),
                              SelectableText(
                                  'Mã vận đơn: ${data['shipment']['tracking_code'] ?? ''}')
                            ])),
                      ShopCard(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            const Text('Người nhận',
                                style: TextStyle(
                                    fontSize: 19, fontWeight: FontWeight.w800)),
                            const SizedBox(height: 10),
                            Text(
                                '${data['shipping_name']} · ${data['shipping_phone']}'),
                            Text('${data['shipping_address']}')
                          ])),
                      ShopCard(
                          child: Column(children: [
                        for (final item in data['items'] as List)
                          ListTile(
                              contentPadding: EdgeInsets.zero,
                              onTap: item['product_id'] == null
                                  ? null
                                  : () => Get.toNamed(
                                      '/products/${item['product_id']}'),
                              title: Text('${item['name']}'),
                              subtitle: Text([
                                if (item['design'] is Map &&
                                    item['design']['charms'] is List)
                                  'Charm: ${(item['design']['charms'] as List).join(', ')}',
                                '${money(item['unit_price'])} × ${item['quantity']}'
                              ].join('\n')),
                              trailing: data['status'] == 'completed' &&
                                      item['product_id'] != null
                                  ? TextButton(
                                      onPressed: () async {
                                        if (await showReviewSheet(
                                            int.parse('${item['product_id']}'),
                                            '${item['name']}')) {
                                          Get.snackbar('Cảm ơn bạn!',
                                              'Đánh giá của bạn đã được lưu.',
                                              snackPosition:
                                                  SnackPosition.BOTTOM);
                                        }
                                      },
                                      child: const Text('Đánh giá'))
                                  : Text(money(
                                      (num.tryParse('${item['unit_price']}') ??
                                              0) *
                                          (item['quantity'] as num)))),
                        const Divider(),
                        totalRow('Tiền sản phẩm', data['subtotal_amount']),
                        if (data['coupon_code'] != null)
                          totalRow(
                              'Voucher ${data['coupon_code']}',
                              -(num.tryParse('${data['discount_amount']}') ??
                                  0)),
                        totalRow('Tổng thanh toán', data['total_amount'],
                            strong: true)
                      ])),
                      if (error != null)
                        Text(message(error),
                            style: const TextStyle(color: Colors.red)),
                      if (data['can_confirm_received'] == true)
                        FilledButton(
                            onPressed: busy
                                ? null
                                : () => action(
                                    'Đã nhận hàng?',
                                    'Chỉ xác nhận sau khi bạn đã nhận được đầy đủ sản phẩm.',
                                    () => api.receivedOrder(id)),
                            child: const Text('Tôi đã nhận hàng')),
                      if (data['can_cancel'] == true)
                        OutlinedButton(
                            onPressed: busy
                                ? null
                                : () => action(
                                    'Hủy đơn hàng?',
                                    'Đơn hàng sẽ dừng xử lý và voucher được trả lại nếu đủ điều kiện.',
                                    () => api.cancelOrder(id)),
                            child: const Text('Hủy đơn hàng')),
                      if (busy) const LinearProgressIndicator(),
                    ])));
  }
}
