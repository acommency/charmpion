import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../app/data/api_service.dart';
import '../../app/theme/charmpion_theme.dart';
import '../builder/design_preview.dart';
import '../builder/studio_catalog.dart';
import '../shop/shop_ui.dart' show ProductThumb;
import 'admin_ui.dart';

/// What the button that moves an order to each status says.
const _statusActions = {
  'confirmed': 'Xác nhận đơn',
  'packing': 'Bắt đầu đóng gói',
  'shipping': 'Giao cho vận chuyển',
  'completed': 'Đánh dấu hoàn tất',
};

Color _statusColor(String? status) => switch (status) {
      'pending' => const Color(0xFFFFE6C7),
      'cancelled' => const Color(0xFFF2E3E5),
      'completed' => const Color(0xFFD9F0DF),
      _ => const Color(0xFFDCEAF7),
    };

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
  final search = TextEditingController();
  String query = '';
  int page = 1;

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    status = widget.initialStatus;
    orders = api.adminOrders(page, status);
  }

  void _search() {
    query = search.text.trim();
    _load(1);
  }

  Future<void> _load(int newPage) async {
    final request = api.adminOrders(newPage, status, search: query);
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
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: TextField(
              controller: search,
              maxLength: 100,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _search(),
              decoration: InputDecoration(
                hintText: 'Mã đơn, tên, số điện thoại hoặc email',
                counterText: '',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Xóa tìm kiếm',
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          search.clear();
                          _search();
                        }),
                filled: true,
                fillColor: Colors.white,
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ),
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
            empty: query.isNotEmpty
                ? 'Không tìm thấy đơn phù hợp.'
                : status == null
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
          title: Row(children: [
            Expanded(
                child: Text('${order['order_code']}',
                    style: const TextStyle(fontWeight: FontWeight.w700))),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                  color: _statusColor(order['status'] as String?),
                  borderRadius: BorderRadius.circular(10)),
              child: Text(orderStatuses[order['status']] ?? '',
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w700)),
            ),
          ]),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
                '${order['shipping_name']} · ${order['shipping_phone'] ?? ''}\n'
                '${order['item_count'] ?? 0} món · ${adminMoney(order['total_amount'])} · '
                '${order['payment_method'] == 'vietqr' ? 'QR' : 'COD'} ${paymentStatuses[order['payment_status']]?.toLowerCase() ?? ''}\n'
                '${adminDate(order['created_at'])}'),
          ),
          isThreeLine: true,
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
      if (mounted) {
        setState(() {
          order = api.adminOrder(widget.id);
        });
      }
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
    // The controllers are left to GC: the dialog's fields are still on screen
    // while it animates out, and disposing them now can throw.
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
                retry: () => setState(() {
                  order = api.adminOrder(widget.id);
                }),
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
            Text('${data['shipping_name']} · ${data['shipping_phone']}',
                style: const TextStyle(fontWeight: FontWeight.w600)),
            SelectableText('${data['shipping_address']}'),
            if (data['customer_email'] != null)
              Text(
                  'Tài khoản: ${data['customer_name']} · ${data['customer_email']}',
                  style: const TextStyle(color: CharmpionPalette.mutedInk)),
            const SizedBox(height: 6),
            Wrap(spacing: 8, children: [
              OutlinedButton.icon(
                onPressed: () => launchUrl(Uri(
                    scheme: 'tel',
                    path: '${data['shipping_phone']}'
                        .replaceAll(RegExp(r'[^0-9+]'), ''))),
                icon: const Icon(Icons.call_outlined, size: 18),
                label: const Text('Gọi khách'),
              ),
              OutlinedButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(
                      text:
                          '${data['shipping_name']} · ${data['shipping_phone']}\n${data['shipping_address']}'));
                  Get.snackbar(
                      'Đã sao chép', 'Thông tin người nhận đã được sao chép.',
                      snackPosition: SnackPosition.BOTTOM);
                },
                icon: const Icon(Icons.copy_outlined, size: 18),
                label: const Text('Sao chép địa chỉ'),
              ),
            ]),
          ]),
          _panel('Sản phẩm', [
            for (final item in items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ProductThumb(item['image_url'],
                          size: 52, design: item['design'] is Map),
                      const SizedBox(width: 12),
                      Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            Text('${item['name']}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600)),
                            if (item['design'] is Map) ...[
                              Text(
                                  'Mẫu: ${_kinds[item['design']['kind']] ?? item['design']['kind']}'
                                  '${item['design']['base'] == null ? '' : ' · Dây: ${item['design']['base']}'}',
                                  style: const TextStyle(fontSize: 13)),
                              OrderDesignPicture(item['design']),
                              Text(
                                  'Charm (theo thứ tự): ${(item['design']['charms'] as List? ?? []).join(', ')}',
                                  style: const TextStyle(
                                      fontSize: 13,
                                      color: CharmpionPalette.deepSea,
                                      fontWeight: FontWeight.w600)),
                              if (item['design']['charm_details'] is List)
                                Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 4),
                                  child: Wrap(
                                      spacing: 4,
                                      runSpacing: 4,
                                      children: [
                                        for (final detail in item['design']
                                            ['charm_details'] as List)
                                          if (detail is Map)
                                            Tooltip(
                                                message: '${detail['name']}',
                                                child: CharmBead(
                                                    StudioCharm.fromJson(
                                                        detail),
                                                    size: 30)),
                                      ]),
                                ),
                            ],
                            Text(
                                '${adminMoney(item['unit_price'])} × ${item['quantity']}',
                                style: const TextStyle(
                                    color: CharmpionPalette.mutedInk)),
                          ])),
                      Text(
                          adminMoney(
                              (num.tryParse('${item['unit_price']}') ?? 0) *
                                  (item['quantity'] as num)),
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                    ]),
              ),
          ]),
          _panel('Thanh toán', [
            _amount('Tiền hàng', data['subtotal_amount']),
            if ((num.tryParse('${data['discount_amount']}') ?? 0) > 0)
              _amount('Voucher ${data['coupon_code'] ?? ''}',
                  -(num.tryParse('${data['discount_amount']}') ?? 0)),
            _amount('Phí vận chuyển', data['shipping_fee']),
            const Divider(),
            _amount('Khách trả', data['total_amount'], strong: true),
            const SizedBox(height: 6),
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
                      child: Text(
                          _statusActions[status] ?? orderStatuses[status]!),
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
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                            '${orderStatuses[entry['status']] ?? entry['status']} · ${adminDate(entry['created_at'])}',
                            style:
                                const TextStyle(fontWeight: FontWeight.w600)),
                        if ('${entry['note'] ?? ''}'.isNotEmpty)
                          Text('${entry['note']}'),
                        if (entry['changed_by'] != null)
                          Text('Bởi ${entry['changed_by']}',
                              style: const TextStyle(
                                  fontSize: 12,
                                  color: CharmpionPalette.mutedInk)),
                      ]),
                ),
            ]),
        ]);
  }

  static const _kinds = {
    'bracelet': 'Vòng tay',
    'keychain': 'Móc khóa',
    'phone_case': 'Ốp điện thoại',
    'hair_clip': 'Kẹp tóc',
    'bag_charm': 'Dây đeo',
    'necklace': 'Vòng cổ',
  };

  Widget _amount(String label, Object? value, {bool strong = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          Expanded(child: Text(label)),
          Text(
              (num.tryParse('$value') ?? 0) == 0 && label == 'Phí vận chuyển'
                  ? 'Miễn phí'
                  : adminMoney(value),
              style: TextStyle(
                  fontWeight: strong ? FontWeight.w800 : FontWeight.w500,
                  color: strong ? CharmpionPalette.cherry : null)),
        ]),
      );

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
