import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../app/data/api_service.dart';
import '../shop/shop_ui.dart';

class AddressesPage extends StatefulWidget {
  const AddressesPage({super.key});
  @override
  State<AddressesPage> createState() => _AddressesPageState();
}

class _AddressesPageState extends State<AddressesPage> {
  final api = Get.find<ApiService>();
  late Future<List<Map<String, dynamic>>> future = api.addresses();
  Future<void> load() async {
    setState(() {
      future = api.addresses();
    });
    await future;
  }

  Future<void> edit([Map<String, dynamic>? value]) async {
    final form = GlobalKey<FormState>();
    final name = TextEditingController(
        text: '${value?['recipient'] ?? api.user.value?['name'] ?? ''}');
    final phone = TextEditingController(
        text: '${value?['phone'] ?? api.user.value?['phone'] ?? ''}');
    final address = TextEditingController(text: '${value?['address'] ?? ''}');
    bool defaultAddress = value?['is_default'] == true, busy = false;
    final saved = await Get.dialog<bool>(StatefulBuilder(
        builder: (context, update) => AlertDialog(
                title: Text(value == null ? 'Thêm địa chỉ' : 'Sửa địa chỉ'),
                content: SingleChildScrollView(
                    child: Form(
                        key: form,
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                          TextFormField(
                              controller: name,
                              decoration: field('Người nhận'),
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
                              maxLines: 3,
                              decoration: field('Địa chỉ đầy đủ'),
                              validator: (v) => requiredText(v, 5)),
                          CheckboxListTile(
                              contentPadding: EdgeInsets.zero,
                              value: defaultAddress,
                              onChanged: busy || value?['is_default'] == true
                                  ? null
                                  : (v) => update(() => defaultAddress = v!),
                              title: const Text('Địa chỉ mặc định')),
                        ]))),
                actions: [
                  TextButton(
                      onPressed: busy ? null : () => Get.back(result: false),
                      child: const Text('Quay lại')),
                  FilledButton(
                      onPressed: busy
                          ? null
                          : () async {
                              if (!form.currentState!.validate()) return;
                              update(() => busy = true);
                              try {
                                await api.saveAddress({
                                  'recipient': name.text.trim(),
                                  'phone': phone.text.trim(),
                                  'address': address.text.trim(),
                                  'is_default': defaultAddress
                                }, id: value?['id'] as int?);
                                Get.back(result: true);
                              } catch (e) {
                                showError(e);
                                update(() => busy = false);
                              }
                            },
                      child: Text(busy ? 'Đang lưu...' : 'Lưu địa chỉ'))
                ])));
    name.dispose();
    phone.dispose();
    address.dispose();
    if (saved == true && mounted) await load();
  }

  Future<void> remove(int id) async {
    final yes = await Get.dialog<bool>(
        AlertDialog(title: const Text('Xóa địa chỉ này?'), actions: [
      TextButton(
          onPressed: () => Get.back(result: false),
          child: const Text('Giữ lại')),
      FilledButton(
          onPressed: () => Get.back(result: true), child: const Text('Xóa'))
    ]));
    if (yes == true) {
      try {
        await api.deleteAddress(id);
        await load();
      } catch (e) {
        showError(e);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Địa chỉ giao hàng')),
      floatingActionButton: FloatingActionButton.extended(
          onPressed: () => edit(),
          icon: const Icon(Icons.add),
          label: const Text('Thêm địa chỉ')),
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
              return const Notice(
                  'Chưa có địa chỉ. Thêm địa chỉ để đặt hàng nhanh hơn.',
                  icon: Icons.location_on_outlined);
            }
            return RefreshIndicator(
                onRefresh: load,
                child: ListView(
                    padding: const EdgeInsets.fromLTRB(18, 10, 18, 100),
                    children: [
                      for (final value in snapshot.data!)
                        ShopCard(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                              Row(children: [
                                Expanded(
                                    child: Text('${value['recipient']}',
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 18))),
                                if (value['is_default'] == true)
                                  const Chip(label: Text('Mặc định'))
                              ]),
                              Text('${value['phone']}'),
                              const SizedBox(height: 8),
                              Text('${value['address']}'),
                              Row(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    TextButton(
                                        onPressed: () => edit(value),
                                        child: const Text('Chỉnh sửa')),
                                    TextButton(
                                        onPressed: () =>
                                            remove(value['id'] as int),
                                        child: const Text('Xóa'))
                                  ]),
                            ]))
                    ]));
          }));
}
