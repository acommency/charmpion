import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../app/data/api_service.dart';
import '../../app/theme/charmpion_theme.dart';
import '../shop/shop_ui.dart';

class AccountPage extends StatefulWidget {
  const AccountPage({super.key});
  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  final api = Get.find<ApiService>();
  bool loading = true;
  Object? error;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      if (await api.hasSession()) await api.profile();
    } catch (e) {
      error = e;
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> open(String route) async {
    await Get.toNamed(route);
    if (mounted) load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Tài khoản')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : error != null
              ? Notice(message(error), retry: load)
              : Obx(() {
                  final user = api.user.value;
                  if (user == null) {
                    return Center(
                        child: Padding(
                            padding: const EdgeInsets.all(28),
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.account_circle_outlined,
                                      size: 78, color: CharmpionPalette.sea),
                                  const SizedBox(height: 18),
                                  const Text(
                                      'Một tài khoản, lưu giữ mọi điều bạn yêu.',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                          fontSize: 23,
                                          fontWeight: FontWeight.w800)),
                                  const SizedBox(height: 12),
                                  const Text(
                                      'Đăng nhập để xem đơn hàng, dùng voucher và lưu địa chỉ giao hàng.',
                                      textAlign: TextAlign.center),
                                  const SizedBox(height: 22),
                                  FilledButton(
                                      onPressed: () => open('/login'),
                                      child: const Text('Đăng nhập / Đăng ký'))
                                ])));
                  }
                  return RefreshIndicator(
                      onRefresh: load,
                      child: ListView(
                          padding: pagePadding(context, size: 20),
                          children: [
                            ShopCard(
                                child: Row(children: [
                              CircleAvatar(
                                  radius: 30,
                                  backgroundColor: CharmpionPalette.heaven,
                                  child: Text(
                                      '${user['name']}'
                                          .substring(0, 1)
                                          .toUpperCase(),
                                      style: const TextStyle(fontSize: 25))),
                              const SizedBox(width: 16),
                              Expanded(
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                    Text('${user['name']}',
                                        style: const TextStyle(
                                            fontSize: 22,
                                            fontWeight: FontWeight.w800)),
                                    Text('${user['email']}',
                                        overflow: TextOverflow.ellipsis)
                                  ]))
                            ])),
                            ShopCard(
                                padding: EdgeInsets.zero,
                                child: Column(children: [
                                  ListTile(
                                      leading: const Icon(
                                          Icons.receipt_long_outlined),
                                      title: const Text(
                                          'Đơn hàng & lịch sử mua hàng'),
                                      subtitle: const Text(
                                          'Theo dõi giao hàng và thanh toán'),
                                      trailing: const Icon(Icons.chevron_right),
                                      onTap: () => open('/orders')),
                                  ListTile(
                                      leading:
                                          const Icon(Icons.favorite_border),
                                      title: const Text('Sản phẩm yêu thích'),
                                      trailing: const Icon(Icons.chevron_right),
                                      onTap: () => open('/wishlist')),
                                  ListTile(
                                      leading: const Icon(
                                          Icons.local_offer_outlined),
                                      title: const Text('Voucher của tôi'),
                                      trailing: const Icon(Icons.chevron_right),
                                      onTap: () => open('/vouchers')),
                                  ListTile(
                                      leading: const Icon(Icons.person_outline),
                                      title: const Text('Thông tin cá nhân'),
                                      subtitle: const Text(
                                          'Họ tên, điện thoại, liên kết Google'),
                                      trailing: const Icon(Icons.chevron_right),
                                      onTap: () => open('/profile')),
                                  ListTile(
                                      leading: const Icon(
                                          Icons.location_on_outlined),
                                      title: const Text('Địa chỉ giao hàng'),
                                      trailing: const Icon(Icons.chevron_right),
                                      onTap: () => open('/addresses')),
                                  ListTile(
                                      leading: const Icon(Icons.lock_outline),
                                      title: const Text('Thiết lập mật khẩu'),
                                      trailing: const Icon(Icons.chevron_right),
                                      onTap: () => open('/password')),
                                  if (user['role'] == 'admin')
                                    ListTile(
                                        leading:
                                            const Icon(Icons.store_outlined),
                                        title: const Text('Quản lý cửa hàng'),
                                        trailing: const Icon(Icons.chevron_right),
                                        onTap: () => Get.toNamed('/admin')),
                                ])),
                            TextButton.icon(
                                onPressed: () async {
                                  await api.signOut();
                                  if (mounted) setState(() {});
                                },
                                icon: const Icon(Icons.logout),
                                label: const Text('Đăng xuất')),
                          ]));
                }));
}

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});
  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final api = Get.find<ApiService>();
  final form = GlobalKey<FormState>();
  final name = TextEditingController();
  final phone = TextEditingController();
  bool busy = false;
  @override
  void initState() {
    super.initState();
    name.text = '${api.user.value?['name'] ?? ''}';
    phone.text = '${api.user.value?['phone'] ?? ''}';
  }

  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() work) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await work();
      Get.snackbar('Đã cập nhật', 'Thông tin tài khoản đã được lưu.');
    } catch (e) {
      showError(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> unlink() async {
    final controller = TextEditingController();
    final result = await Get.dialog<String>(AlertDialog(
        title: const Text('Hủy liên kết Google'),
        content: TextField(
            controller: controller,
            obscureText: true,
            decoration: field('Mật khẩu Charmpion')),
        actions: [
          TextButton(
              onPressed: () => Get.back(), child: const Text('Giữ liên kết')),
          FilledButton(
              onPressed: () => Get.back(result: controller.text),
              child: const Text('Xác nhận'))
        ]));
    controller.dispose();
    if (result != null) await run(() => api.unlinkGoogle(result));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Thông tin cá nhân')),
      body: Form(
          key: form,
          child: ListView(padding: pagePadding(context, size: 20), children: [
            TextFormField(
                controller: name,
                decoration: field('Họ và tên'),
                validator: (v) => requiredText(v, 2)),
            const SizedBox(height: 16),
            TextFormField(
                controller: phone,
                keyboardType: TextInputType.phone,
                decoration: field('Số điện thoại'),
                validator: (v) =>
                    v == null || v.trim().isEmpty ? null : validPhone(v)),
            const SizedBox(height: 16),
            InputDecorator(
                decoration: field('Email tài khoản'),
                child: Text('${api.user.value?['email'] ?? ''}')),
            const SizedBox(height: 20),
            Obx(() {
              final user = api.user.value!;
              return ShopCard(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    const Text('Liên kết Google',
                        style: TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 18)),
                    const SizedBox(height: 8),
                    Text(user['google_linked'] == true
                        ? 'Đã liên kết: ${user['google_email']}'
                        : 'Liên kết tài khoản Google để đăng nhập thuận tiện.'),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                        onPressed: busy
                            ? null
                            : user['google_linked'] == true
                                ? unlink
                                : () => run(api.linkGoogle),
                        icon: const Icon(Icons.link),
                        label: Text(user['google_linked'] == true
                            ? 'Hủy liên kết'
                            : 'Liên kết Google'))
                  ]));
            }),
            FilledButton(
                onPressed: busy
                    ? null
                    : () {
                        if (form.currentState!.validate()) {
                          run(() => api.saveProfile(
                              name.text.trim(), phone.text.trim()));
                        }
                      },
                child: Text(busy ? 'Đang lưu...' : 'Lưu thay đổi')),
          ])));
}

class PasswordPage extends StatefulWidget {
  const PasswordPage({super.key});
  @override
  State<PasswordPage> createState() => _PasswordPageState();
}

class _PasswordPageState extends State<PasswordPage> {
  final api = Get.find<ApiService>();
  final form = GlobalKey<FormState>();
  final current = TextEditingController();
  final next = TextEditingController();
  final confirm = TextEditingController();
  bool busy = false;
  @override
  void dispose() {
    current.dispose();
    next.dispose();
    confirm.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    setState(() => busy = true);
    try {
      await api.changePassword(current.text, next.text);
      Get.back();
      Get.snackbar('Đã lưu', 'Mật khẩu đã được cập nhật.');
    } catch (e) {
      showError(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Thiết lập mật khẩu')),
      body: Form(
          key: form,
          child: ListView(padding: pagePadding(context, size: 22), children: [
            if (api.user.value?['password_login_enabled'] == true) ...[
              TextFormField(
                  controller: current,
                  obscureText: true,
                  decoration: field('Mật khẩu hiện tại'),
                  validator: (v) => requiredText(v, 1)),
              const SizedBox(height: 16)
            ],
            TextFormField(
                controller: next,
                obscureText: true,
                decoration: field('Mật khẩu mới'),
                validator: (v) => requiredText(v, 8)),
            const SizedBox(height: 16),
            TextFormField(
                controller: confirm,
                obscureText: true,
                decoration: field('Nhập lại mật khẩu mới'),
                validator: (v) =>
                    v == next.text ? null : 'Mật khẩu chưa khớp.'),
            const SizedBox(height: 22),
            FilledButton(
                onPressed: busy ? null : save,
                child: Text(busy ? 'Đang lưu...' : 'Lưu mật khẩu')),
          ])));
}
