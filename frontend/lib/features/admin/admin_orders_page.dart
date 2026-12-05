import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../app/data/api_service.dart';
import '../../app/theme/charmpion_theme.dart';
import 'admin_ui.dart';

class AdminOrdersPage extends StatefulWidget {
  const AdminOrdersPage({super.key, this.initialStatus});
  final String? initialStatus;

  @override
  State<AdminOrdersPage> createState() => _AdminOrdersPageState();
}

class _AdminOrdersPageState extends State<AdminOrdersPage> {
  final api = Get.find<ApiService>();
  late Future<Map<String, dynamic>> orders;
  late String? status;
  int page = 1;

  @override
  void initState() {
    super.initState();
    status = widget.initialStatus;
    orders = api.adminOrders(page, status);
  }

  Future<void> _load(int newPage) async {
    final request = api.adminOrders(newPage, status);
    setState(() {
      page = newPage;
      orders = request;
    });
    await request.then<void>((_) {}, onError: (Object _, StackTrace __) {});
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Đơn hàng')),
        body: Column(children: [
          SizedBox(
            height: 54,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final filter in [null, ...orderStatuses.keys])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(orderStatuses[filter] ?? 'Tất cả'),
                      selected: status == filter,
                      onSelected: (_) {
                        status = filter;
                        _load(1);
                      },
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
              child: AdminPagedList(
            future: orders,
            page: page,
            onPage: _load,
            onRefresh: () => _load(page),
            empty: status == null
                ? 'Chưa có đơn hàng. Đơn mới sẽ xuất hiện khi khách đặt hàng.'
                : 'Không có đơn ở trạng thái này.',
            itemBuilder: _orderCard,
          )),
        ]),
      );

  Widget _orderCard(Map<String, dynamic> order) => Card(
        margin: const EdgeInsets.only(bottom: 10),
        color: Colors.white,
        child: ListTile(
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          title: Text('${order['order_code']}'),
          subtitle: Text(
              '${order['shipping_name']} · ${adminMoney(order['total_amount'])}\n'
              '${orderStatuses[order['status']]} · ${paymentStatuses[order['payment_status']]}'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () async {
            await Navigator.of(context).push<void>(MaterialPageRoute(
              builder: (_) => AdminOrderDetailPage(id: order['id'] as int),
            ));
            if (mounted) _load(page);
          },
        ),
      );
}

class AdminOrderDetailPage extends StatefulWidget {
  const AdminOrderDetailPage({super.key, required this.id});
  final int id;

  @override
  State<AdminOrderDetailPage> createState() => _AdminOrderDetailPageState();
}

class _AdminOrderDetailPageState extends State<AdminOrderDetailPage> {
  final api = Get.find<ApiService>();
  late Future<Map<String, dynamic>> order;
  bool busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    order = api.adminOrder(widget.id);
  }

  Future<void> _update(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
      if (mounted) setState(() => order = api.adminOrder(widget.id));
    } catch (exception) {
      if (mounted) setState(() => error = adminError(exception));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _confirm(
      String title, String message, Future<void> Function() action) async {
    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Quay lại')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Xác nhận')),
        ],
      ),
    );
    if (approved == true && mounted) await _update(action);
  }

  Future<void> _shipment(Map<String, dynamic> data) async {
    final carrier =
        TextEditingController(text: '${data['shipment']?['carrier'] ?? ''}');
    final code = TextEditingController(
        text: '${data['shipment']?['tracking_code'] ?? ''}');
    final saved = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
              title: const Text('Thông tin vận chuyển'),
              content: Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(
                    controller: carrier,
                    decoration:
                        const InputDecoration(labelText: 'Đơn vị vận chuyển')),
                TextField(
                    controller: code,
                    decoration: const InputDecoration(labelText: 'Mã vận đơn'))
              ]),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Quay lại')),
                FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Lưu'))
              ],
            ));
    if (saved == true) {
      await _update(() =>
          api.saveShipment(widget.id, carrier.text.trim(), code.text.trim()));
    }
    carrier.dispose();
    code.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Chi tiết đơn hàng'), actions: [
          IconButton(
            tooltip: 'Tải lại',
            icon: const Icon(Icons.refresh),
            onPressed: busy
                ? null
                : () => setState(() {
                      order = api.adminOrder(widget.id);
                      error = null;
                    }),
          ),
        ]),
        body: FutureBuilder<Map<String, dynamic>>(
          future: order,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (!snapshot.hasData) {
              return AdminNotice(
                message: adminError(snapshot.error),
                icon: Icons.error_outline,
                retry: () => setState(() => order = api.adminOrder(widget.id)),
              );
            }
            return _details(snapshot.data!);
          },
        ),
      );

  Widget _details(Map<String, dynamic> data) {
    final items = List<Map<String, dynamic>>.from(data['items'] as List);
    final history = List<Map<String, dynamic>>.from(data['history'] as List);
    final statuses = List<String>.from(data['next_statuses'] as List);
    final vietqr = data['payment_method'] == 'vietqr';
    final paymentAction =
        vietqr ? 'Xác nhận chuyển khoản' : 'Xác nhận đã thu COD';
    return ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          _panel(
              'Đơn ${data['order_code']}',
              [
                Text(orderStatuses[data['status']] ?? ''),
                Text(adminDate(data['created_at'])),
                const SizedBox(height: 8),
                Text(adminMoney(data['total_amount']),
                    style: Theme.of(context).textTheme.titleLarge),
              ],
              gradient: CharmpionPalette.morning),
          _panel('Người nhận', [
            Text('${data['shipping_name']} · ${data['shipping_phone']}'),
            Text('${data['shipping_address']}'),
          ]),
          _panel('Sản phẩm', [
            for (final item in items)
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text('${item['name']} × ${item['quantity']}'),
                trailing: Text(adminMoney(item['unit_price'])),
              ),
          ]),
          _panel('Thanh toán', [
            if (data['coupon_code'] != null)
              Text(
                  'Voucher ${data['coupon_code']}: -${adminMoney(data['discount_amount'])}'),
            Text(
                '${vietqr ? 'Chuyển khoản VietQR' : 'COD'} · ${paymentStatuses[data['payment_status']]}'),
            if (data['can_confirm_payment'] == true)
              OutlinedButton(
                onPressed: busy
                    ? null
                    : () => _confirm(
                          paymentAction,
                          'Chỉ xác nhận sau khi đã nhận đủ ${adminMoney(data['total_amount'])}.',
                          () => api.confirmOrderPayment(widget.id),
                        ),
                child: Text(paymentAction),
              ),
          ]),
          if (['packing', 'shipping'].contains(data['status']))
            _panel('Vận chuyển', [
              if (data['shipment'] != null)
                Text(
                    '${data['shipment']['carrier']} · ${data['shipment']['tracking_code']}'),
              OutlinedButton(
                  onPressed: busy ? null : () => _shipment(data),
                  child: const Text('Cập nhật vận đơn')),
            ]),
          if (statuses.isNotEmpty)
            _panel('Xử lý đơn', [
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final status in statuses)
                  if (status == 'cancelled')
                    OutlinedButton(
                      onPressed: busy
                          ? null
                          : () => _confirm(
                                'Hủy đơn hàng',
                                'Sản phẩm trong đơn sẽ được trả về tồn kho.',
                                () => api.updateOrderStatus(widget.id, status),
                              ),
                      child: const Text('Hủy đơn'),
                    )
                  else
                    FilledButton(
                      onPressed: busy
                          ? null
                          : () => _update(
                              () => api.updateOrderStatus(widget.id, status)),
                      child: Text(orderStatuses[status]!),
                    ),
              ]),
            ]),
          if (busy) const LinearProgressIndicator(),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          if (history.isNotEmpty)
            _panel('Lịch sử xử lý', [
              for (final entry in history)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                      '${orderStatuses[entry['status']]} · ${adminDate(entry['created_at'])}'),
                ),
            ]),
        ]);
  }

  Widget _panel(String title, List<Widget> children, {Gradient? gradient}) =>
      Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          gradient: gradient,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title,
              style:
                  const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 8),
          ...children,
        ]),
      );
}
