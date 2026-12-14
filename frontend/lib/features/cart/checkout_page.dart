import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../app/data/api_service.dart';
import '../../app/data/cart_service.dart';
import '../../app/theme/charmpion_theme.dart';
import '../shop/shop_ui.dart';

class CheckoutPage extends StatefulWidget {
  const CheckoutPage({super.key});
  @override
  State<CheckoutPage> createState() => _CheckoutPageState();
}

class _CheckoutPageState extends State<CheckoutPage> {
  final api = Get.find<ApiService>();
  final cart = Get.find<CartService>();
  final form = GlobalKey<FormState>();
  final name = TextEditingController(),
      phone = TextEditingController(),
      address = TextEditingController(),
      voucher = TextEditingController();
  late final List<Map<String, dynamic>> items;
  late final List<Map<String, dynamic>> payload;
  List<Map<String, dynamic>> addresses = [];
  Map<String, dynamic>? summary;
  Object? error;
  bool loading = true,
      busy = false,
      quoting = false,
      qrEnabled = false,
      saveAddress = false;
  String payment = 'cod',
      appliedCode = '',
      submissionKey = '',
      lastSubmission = '';
  int? selectedAddress;
  @override
  void initState() {
    super.initState();
    items = cart.items.map((p) => Map<String, dynamic>.from(p)).toList();
    payload = cart.payload;
    load();
  }

  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    address.dispose();
    voucher.dispose();
    super.dispose();
  }

  void useAddress(Map<String, dynamic> item) {
    selectedAddress = item['id'] as int;
    name.text = '${item['recipient']}';
    phone.text = '${item['phone']}';
    address.text = '${item['address']}';
  }

  Future<void> load() async {
    // Reached with an empty cart (Back after ordering, a reload on the web):
    // there is nothing to price, so the page explains instead.
    if (items.isEmpty) {
      setState(() => loading = false);
      return;
    }
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final results = await Future.wait(
          [api.addresses(), api.config(), api.quote(payload, '')]);
      addresses = results[0] as List<Map<String, dynamic>>;
      qrEnabled = (results[1] as Map)['payments']['payos_enabled'] == true;
      summary = results[2] as Map<String, dynamic>;
      if (addresses.isNotEmpty) {
        useAddress(addresses.first);
      } else {
        name.text = '${api.user.value?['name'] ?? ''}';
        phone.text = '${api.user.value?['phone'] ?? ''}';
      }
    } catch (e) {
      error = e;
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> apply([String? code]) async {
    if (quoting || busy) return;
    setState(() => quoting = true);
    try {
      final next = await api.quote(payload, code ?? voucher.text.trim());
      if (mounted) {
        setState(() {
          summary = next;
          appliedCode = '${next['coupon_code'] ?? ''}';
          voucher.text = appliedCode;
        });
      }
    } catch (e) {
      showError(e);
    } finally {
      if (mounted) setState(() => quoting = false);
    }
  }

  Future<void> submit() async {
    if (busy || quoting || !form.currentState!.validate()) return;
    if (voucher.text.trim().toUpperCase() != appliedCode) {
      showError(
          Exception('Hãy áp dụng hoặc xóa mã voucher trước khi đặt hàng.'));
      return;
    }
    setState(() => busy = true);
    try {
      final data = <String, dynamic>{
        'items': payload,
        'shipping_name': name.text.trim(),
        'shipping_phone': phone.text.trim(),
        'shipping_address': address.text.trim(),
        'payment_method': payment,
        'coupon_code': appliedCode,
        'expected_total': summary!['total_amount'],
      };
      final signature = jsonEncode(data);
      if (signature != lastSubmission) {
        submissionKey =
            '${DateTime.now().microsecondsSinceEpoch.toRadixString(16)}${List.generate(16, (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0')).join()}';
        lastSubmission = signature;
      }
      final order = await api.createOrder(data, key: submissionKey);
      if (saveAddress && selectedAddress == null) {
        try {
          await api.saveAddress({
            'recipient': name.text.trim(),
            'phone': phone.text.trim(),
            'address': address.text.trim(),
            'is_default': addresses.isEmpty
          });
        } catch (_) {
          /* Order remains successful if saving an optional address fails. */
        }
      }
      cart.clear();
      if (payment == 'vietqr') {
        Get.offNamed('/payment/${order['id']}');
      } else {
        Get.offNamed('/orders/${order['id']}');
        Get.snackbar(
            'Đặt hàng thành công', 'Đơn ${order['order_code']} đã được lưu.');
      }
    } catch (e) {
      showError(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  num get shippingFee => num.tryParse('${summary?['shipping_fee']}') ?? 0;

  /// How much more the customer needs to buy for free shipping, if it applies.
  num? get freeShippingGap {
    final threshold = num.tryParse('${summary?['free_shipping_from']}');
    final subtotal = num.tryParse('${summary?['subtotal_amount']}') ?? 0;
    if (threshold == null || shippingFee == 0 || subtotal >= threshold) {
      return null;
    }
    return threshold - subtotal;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Thanh toán')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : items.isEmpty
          ? Notice('Giỏ hàng đang trống, chưa có gì để thanh toán.',
              icon: Icons.shopping_bag_outlined,
              action: 'Tiếp tục mua sắm',
              retry: () => Get.offAllNamed('/'))
          : error != null
              ? Notice(message(error), retry: load)
              : Form(
                  key: form,
                  child: ListView(
                      padding: pagePadding(context, size: 20),
                      children: [
                        ShopCard(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                              const Text('Địa chỉ giao hàng',
                                  style: TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w800)),
                              const SizedBox(height: 16),
                              if (addresses.isNotEmpty) ...[
                                DropdownButtonFormField<int>(
                                    key: ValueKey(selectedAddress),
                                    initialValue: selectedAddress,
                                    isExpanded: true,
                                    decoration: field('Chọn địa chỉ đã lưu'),
                                    items: [
                                      for (final item in addresses)
                                        DropdownMenuItem(
                                            value: item['id'] as int,
                                            child: Text(
                                                '${item['recipient']} · ${item['address']}',
                                                overflow:
                                                    TextOverflow.ellipsis))
                                    ],
                                    onChanged: (id) {
                                      setState(() => useAddress(addresses
                                          .firstWhere((a) => a['id'] == id)));
                                    }),
                                TextButton(
                                    onPressed: () =>
                                        setState(() => selectedAddress = null),
                                    child: const Text('Dùng địa chỉ mới'))
                              ],
                              TextFormField(
                                  controller: name,
                                  decoration: field('Tên người nhận'),
                                  validator: (v) => requiredText(v, 2)),
                              const SizedBox(height: 12),
                              TextFormField(
                                  controller: phone,
                                  keyboardType: TextInputType.phone,
                                  decoration: field('Số điện thoại'),
                                  validator: validPhone),
                              const SizedBox(height: 12),
                              TextFormField(
                                  controller: address,
                                  maxLines: 2,
                                  decoration: field('Địa chỉ đầy đủ'),
                                  validator: (v) => requiredText(v, 5)),
                              if (selectedAddress == null)
                                CheckboxListTile(
                                    contentPadding: EdgeInsets.zero,
                                    value: saveAddress,
                                    onChanged: (v) =>
                                        setState(() => saveAddress = v!),
                                    title: const Text(
                                        'Lưu địa chỉ cho lần mua sau')),
                            ])),
                        ShopCard(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                              const Text('Sản phẩm',
                                  style: TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w800)),
                              for (final p in items)
                                ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    leading: ProductThumb(p['image_url'],
                                        size: 48, design: p['design'] is Map),
                                    title: Text('${p['name']}'),
                                    subtitle: Text(
                                        '${money(p['price'])} × ${p['quantity']}'),
                                    trailing: Text(
                                        money((num.tryParse('${p['price']}') ??
                                                0) *
                                            ((p['quantity'] as num?) ?? 1)),
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w700)))
                            ])),
                        ShopCard(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                              const Text('Voucher',
                                  style: TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w800)),
                              const SizedBox(height: 12),
                              Row(children: [
                                Expanded(
                                    child: TextField(
                                        controller: voucher,
                                        textCapitalization:
                                            TextCapitalization.characters,
                                        decoration: field('Nhập mã giảm giá'),
                                        enabled: !busy && !quoting)),
                                const SizedBox(width: 8),
                                TextButton(
                                    onPressed:
                                        busy || quoting ? null : () => apply(),
                                    child: Text(
                                        quoting ? 'Đang kiểm tra' : 'Áp dụng'))
                              ]),
                              TextButton(
                                  onPressed: busy || quoting
                                      ? null
                                      : () async {
                                          final code = await Get.toNamed(
                                              '/vouchers',
                                              arguments: true);
                                          if (code is String) await apply(code);
                                        },
                                  child: const Text('Chọn từ voucher của tôi')),
                              if (appliedCode.isNotEmpty)
                                TextButton.icon(
                                    onPressed: busy ? null : () => apply(''),
                                    icon: const Icon(Icons.close, size: 16),
                                    label: Text('Bỏ mã $appliedCode'))
                            ])),
                        ShopCard(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                              const Text('Phương thức thanh toán',
                                  style: TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w800)),
                              RadioListTile<String>(
                                  contentPadding: EdgeInsets.zero,
                                  value: 'cod',
                                  groupValue: payment,
                                  title: const Text(
                                      'Thanh toán khi nhận hàng (COD)'),
                                  onChanged: busy
                                      ? null
                                      : (v) => setState(() => payment = v!)),
                              RadioListTile<String>(
                                  contentPadding: EdgeInsets.zero,
                                  value: 'vietqr',
                                  groupValue: payment,
                                  title:
                                      const Text('Chuyển khoản QR qua payOS'),
                                  subtitle: Text(qrEnabled
                                      ? 'Tự xác nhận khi nhận đủ tiền'
                                      : 'Cửa hàng chưa kích hoạt phương thức này'),
                                  onChanged: busy || !qrEnabled
                                      ? null
                                      : (v) => setState(() => payment = v!))
                            ])),
                        ShopCard(
                            child: Column(children: [
                          totalRow(
                              'Tiền sản phẩm', summary?['subtotal_amount']),
                          if ((num.tryParse('${summary?['discount_amount']}') ??
                                  0) >
                              0)
                            totalRow(
                                'Giảm giá ${summary?['coupon_code'] ?? ''}'
                                    .trim(),
                                -(num.tryParse(
                                        '${summary?['discount_amount']}') ??
                                    0)),
                          totalRow('Phí vận chuyển', summary?['shipping_fee'],
                              text: shippingFee == 0 ? 'Miễn phí' : null),
                          if (freeShippingGap != null)
                            Align(
                                alignment: Alignment.centerLeft,
                                child: Text(
                                    'Mua thêm ${money(freeShippingGap)} để được miễn phí vận chuyển.',
                                    style: const TextStyle(
                                        color: CharmpionPalette.deepSea))),
                          const Divider(),
                          totalRow('Tổng thanh toán', summary?['total_amount'],
                              strong: true)
                        ])),
                        FilledButton(
                            onPressed: busy || quoting ? null : submit,
                            child: Text(busy
                                ? 'Đang tạo đơn...'
                                : payment == 'cod'
                                    ? 'Đặt hàng COD'
                                    : 'Tạo đơn & thanh toán QR')),
                        const SizedBox(height: 16),
                      ])));
}
