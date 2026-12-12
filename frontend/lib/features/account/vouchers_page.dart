import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import '../../app/data/api_service.dart';
import '../../app/theme/charmpion_theme.dart';
import '../shop/shop_ui.dart';

class VouchersPage extends StatefulWidget {
  const VouchersPage({super.key});
  @override
  State<VouchersPage> createState() => _VouchersPageState();
}

class _VouchersPageState extends State<VouchersPage> {
  final api = Get.find<ApiService>();
  late Future<List<Map<String, dynamic>>> future = api.coupons();
  Future<void> load() async {
    setState(() {
      future = api.coupons();
    });
    await future;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Voucher của tôi')),
      body: FutureBuilder<List<Map<String, dynamic>>>(
          future: future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (!snapshot.hasData) {
              return Notice(message(snapshot.error), retry: load);
            }
            if (snapshot.data!.isEmpty) {
              return const Notice('Hiện chưa có voucher khả dụng.',
                  icon: Icons.local_offer_outlined);
            }
            return RefreshIndicator(
                onRefresh: load,
                child: ListView(
                    padding: pagePadding(context, size: 20),
                    children: [
                      const Text(
                          'Mỗi voucher dùng một lần cho mỗi tài khoản. Giá trị giảm được kiểm tra khi đặt hàng.'),
                      const SizedBox(height: 18),
                      for (final coupon in snapshot.data!)
                        ShopCard(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                              Text(
                                  coupon['discount_type'] == 'percent'
                                      ? 'Giảm ${coupon['discount_value']}%'
                                      : 'Giảm ${money(coupon['discount_value'])}',
                                  style: const TextStyle(
                                      fontSize: 25,
                                      fontWeight: FontWeight.w800,
                                      color: CharmpionPalette.cherry)),
                              const SizedBox(height: 10),
                              SelectableText('${coupon['code']}',
                                  style: const TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 1.5)),
                              const SizedBox(height: 8),
                              Text(
                                  'Đơn tối thiểu ${money(coupon['min_order'])}'),
                              if (coupon['max_discount'] != null)
                                Text(
                                    'Giảm tối đa ${money(coupon['max_discount'])}'),
                              if (coupon['expires_at'] != null)
                                Text('Hết hạn ${date(coupon['expires_at'])}'),
                              const SizedBox(height: 12),
                              OutlinedButton(
                                  onPressed: coupon['used'] == true
                                      ? null
                                      : () async {
                                          if (Get.arguments == true) {
                                            Get.back(result: coupon['code']);
                                          } else {
                                            await Clipboard.setData(
                                                ClipboardData(
                                                    text: '${coupon['code']}'));
                                            Get.snackbar('Đã sao chép',
                                                'Dán mã khi thanh toán để sử dụng.');
                                          }
                                        },
                                  child: Text(coupon['used'] == true
                                      ? 'Đã sử dụng'
                                      : Get.arguments == true
                                          ? 'Chọn voucher'
                                          : 'Sao chép mã')),
                            ]))
                    ]));
          }));
}
