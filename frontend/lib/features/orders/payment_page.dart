import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../app/data/api_service.dart';
import '../shop/shop_ui.dart';

class PaymentPage extends StatefulWidget {
  const PaymentPage({super.key});
  @override
  State<PaymentPage> createState() => _PaymentPageState();
}

class _PaymentPageState extends State<PaymentPage> with WidgetsBindingObserver {
  final api = Get.find<ApiService>();
  late final int id = int.parse(Get.parameters['id']!);
  Map<String, dynamic>? link, order;
  Object? error;
  bool loading = true, checking = false, finished = false;
  Timer? timer;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
    timer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (mounted &&
          ModalRoute.of(context)?.isCurrent == true &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        check();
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
    if (state == AppLifecycleState.resumed) check();
  }

  void complete() {
    if (finished || !mounted) return;
    finished = true;
    timer?.cancel();
    if (Get.previousRoute.startsWith('/orders/')) {
      Get.back(result: true);
    } else {
      Get.offNamed('/orders/$id');
    }
    Get.snackbar('Thanh toán thành công',
        'Cửa hàng đã nhận đủ tiền cho đơn hàng của bạn.');
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      order = await api.order(id);
      if (order!['payment_status'] == 'paid') {
        complete();
        return;
      }
      link = await api.paymentLink(id);
    } catch (e) {
      error = e;
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> check({bool manual = false}) async {
    if (checking || finished || link == null) return;
    setState(() => checking = true);
    try {
      final next = await api.syncPayment(id);
      if (!mounted) return;
      order = next;
      if (next['payment_status'] == 'paid') {
        complete();
      } else if (manual) {
        Get.snackbar('Đang chờ thanh toán',
            'Chưa nhận được xác nhận đủ tiền từ payOS. Trạng thái sẽ tự cập nhật.');
      }
    } catch (e) {
      if (manual) showError(e);
    } finally {
      if (mounted) setState(() => checking = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Thanh toán QR')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : error != null
              ? Notice(message(error), retry: load)
              : ListView(padding: pagePadding(context, size: 22), children: [
                  Text(money(order?['total_amount']),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          fontSize: 32, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  Text('Đơn ${order?['order_code']}',
                      textAlign: TextAlign.center),
                  const SizedBox(height: 20),
                  if (link?['qr_code'] != null)
                    ShopCard(
                        child: Center(
                            child: QrImageView(
                                data: '${link!['qr_code']}',
                                size: 260,
                                backgroundColor: Colors.white))),
                  if (link?['account_name'] != null)
                    Text('Người nhận: ${link!['account_name']}'),
                  if (link?['account_number'] != null)
                    ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text('Tài khoản: ${link!['account_number']}'),
                        trailing: IconButton(
                            tooltip: 'Sao chép số tài khoản',
                            onPressed: () => Clipboard.setData(ClipboardData(
                                text: '${link!['account_number']}')),
                            icon: const Icon(Icons.copy))),
                  ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('Nội dung: ${link?['description'] ?? ''}'),
                      trailing: IconButton(
                          tooltip: 'Sao chép nội dung',
                          onPressed: () => Clipboard.setData(ClipboardData(
                              text: '${link?['description'] ?? ''}')),
                          icon: const Icon(Icons.copy))),
                  const SizedBox(height: 12),
                  const Text(
                      'Chuyển đúng số tiền và giữ nguyên nội dung. Đơn hàng tự cập nhật khi payOS xác nhận đã nhận đủ tiền.',
                      textAlign: TextAlign.center),
                  const SizedBox(height: 22),
                  FilledButton.icon(
                      onPressed: () async {
                        try {
                          final opened = await launchUrl(
                              Uri.parse('${link!['checkout_url']}'),
                              mode: LaunchMode.externalApplication);
                          if (!opened) {
                            throw Exception('Không mở được trang thanh toán.');
                          }
                        } catch (e) {
                          showError(e);
                        }
                      },
                      icon: const Icon(Icons.open_in_new),
                      label: const Text('Mở trang thanh toán payOS')),
                  const SizedBox(height: 10),
                  OutlinedButton(
                      onPressed: checking ? null : () => check(manual: true),
                      child: Text(checking
                          ? 'Đang kiểm tra...'
                          : 'Kiểm tra thanh toán')),
                  TextButton(
                      onPressed: () => Get.offNamed('/orders/$id'),
                      child: const Text('Xem đơn hàng, thanh toán sau')),
                ]));
}
