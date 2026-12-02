import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:iconsax/iconsax.dart';
import '../../app/data/api_service.dart';
import '../../app/theme/charmpion_theme.dart';

class CheckoutPage extends StatefulWidget {
  const CheckoutPage({super.key});
  @override
  State<CheckoutPage> createState() => _CheckoutPageState();
}

class _CheckoutPageState extends State<CheckoutPage> {
  final form = GlobalKey<FormState>();
  final name = TextEditingController();
  final phone = TextEditingController();
  final address = TextEditingController();
  final payment = 'cod'.obs;
  final busy = false.obs;
  final api = Get.find<ApiService>();
  late final List<Map<String, dynamic>> items;
  @override
  void initState() {
    super.initState();
    items = List<Map<String, dynamic>>.from(Get.arguments as List);
  }

  Future<void> submit() async {
    if (!form.currentState!.validate()) return;
    busy.value = true;
    try {
      final order = await api.createOrder({
        'items': items
            .map((p) => {'product_id': int.parse('${p['id']}'), 'quantity': 1})
            .toList(),
        'shipping_name': name.text.trim(),
        'shipping_phone': phone.text.trim(),
        'shipping_address': address.text.trim(),
        'payment_method': payment.value
      });
      Get.offAllNamed('/');
      Get.snackbar('Đặt hàng thành công', 'Mã đơn ${order['order_code']}');
    } catch (e) {
      Get.snackbar(
          'Chưa thể đặt hàng', e.toString().replaceFirst('Exception: ', ''));
    } finally {
      busy.value = false;
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(
          title: const Text('Thông tin giao hàng',
              style: TextStyle(fontWeight: FontWeight.w800))),
      body: Obx(() => Form(
          key: form,
          child: ListView(padding: const EdgeInsets.all(22), children: [
            const Text('Đơn hàng của bạn',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            ...items.map((p) => ListTile(
                contentPadding: EdgeInsets.zero,
                leading:
                    const Icon(Iconsax.heart5, color: CharmpionPalette.sea),
                title: Text('${p['name']}'),
                subtitle: Text('${p['price']} ₫'),
                trailing: const Text('× 1'))),
            const Divider(height: 30),
            _input(name, 'Tên người nhận', Iconsax.user),
            _input(phone, 'Số điện thoại', Iconsax.call),
            _input(address, 'Địa chỉ giao hàng', Iconsax.location),
            const SizedBox(height: 8),
            const Text('Phương thức thanh toán',
                style: TextStyle(fontWeight: FontWeight.w700)),
            RadioListTile<String>(
                contentPadding: EdgeInsets.zero,
                value: 'cod',
                groupValue: payment.value,
                title: const Text('Thanh toán khi nhận hàng (COD)'),
                onChanged: (v) => payment.value = v!),
            RadioListTile<String>(
                contentPadding: EdgeInsets.zero,
                value: 'vietqr',
                groupValue: payment.value,
                title: const Text('Chuyển khoản VietQR'),
                onChanged: (v) => payment.value = v!),
            const SizedBox(height: 12),
            SizedBox(
                height: 52,
                child: FilledButton(
                    onPressed: busy.value ? null : submit,
                    style: FilledButton.styleFrom(
                        backgroundColor: CharmpionPalette.sea,
                        foregroundColor: Colors.white),
                    child: Text(
                        busy.value ? 'Đang tạo đơn...' : 'Xác nhận đặt hàng')))
          ]))));
  Widget _input(TextEditingController c, String label, IconData icon) =>
      Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: TextFormField(
              controller: c,
              validator: (v) => v == null || v.trim().length < 2
                  ? 'Vui lòng nhập $label'
                  : null,
              decoration: InputDecoration(
                  labelText: label,
                  prefixIcon: Icon(icon),
                  filled: true,
                  fillColor: CharmpionPalette.clean,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none))));
}
