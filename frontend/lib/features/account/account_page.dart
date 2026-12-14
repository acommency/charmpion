import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../app/data/api_service.dart';
import '../../app/links.dart';
import '../../app/theme/charmpion_theme.dart';
import '../shop/shop_ui.dart';
import 'profile_widgets.dart';

/// The customer's profile: who they are, how their orders are going, and
/// everything they keep in their account.
class AccountPage extends StatefulWidget {
  const AccountPage({super.key});
  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  final api = Get.find<ApiService>();
  bool loading = true;
  Object? error;
  AccountSummary? summary;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = summary == null;
      error = null;
    });
    try {
      if (await api.hasSession()) {
        await api.profile();
        // The figures are extra: the profile still opens without them.
        try {
          summary = AccountSummary.fromJson(await api.accountSummary());
        } catch (_) {}
      } else {
        summary = null;
      }
    } catch (e) {
      error = e;
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> open(String route) async {
    await Get.toNamed(route);
    if (mounted) load();
  }

  Future<void> deleteAccount(Map<String, dynamic> user) async {
    final password = await Get.dialog<String>(_DeleteAccountDialog(
        usesPassword: user['password_login_enabled'] == true));
    if (password == null) return;
    try {
      await api.deleteAccount(password: password);
      summary = null;
      if (mounted) setState(() {});
      Get.snackbar(
          'Đã xóa tài khoản', 'Cảm ơn bạn đã đồng hành cùng Charmpion.');
    } catch (e) {
      showError(e);
    }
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
                  if (user == null) return _signedOut();
                  return RefreshIndicator(
                      onRefresh: load,
                      child: ListView(
                          padding: pagePadding(context, size: 20),
                          children: [
                            Readable(
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                  _header(user),
                                  if (summary != null) ...[
                                    _figures(summary!),
                                    _orderSteps(summary!),
                                  ],
                                  _menu(user),
                                  TextButton.icon(
                                      onPressed: () async {
                                        await api.signOut();
                                        summary = null;
                                        if (mounted) setState(() {});
                                      },
                                      icon: const Icon(Icons.logout),
                                      label: const Text('Đăng xuất')),
                                  if (user['role'] != 'admin')
                                    TextButton(
                                        style: TextButton.styleFrom(
                                            foregroundColor:
                                                CharmpionPalette.cherry),
                                        onPressed: () => deleteAccount(user),
                                        child: const Text('Xóa tài khoản')),
                                ])),
                          ]));
                }));

  Widget _signedOut() => Center(
      child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: Readable(
              maxWidth: 420,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.account_circle_outlined,
                    size: 78, color: CharmpionPalette.sea),
                const SizedBox(height: 18),
                const Text('Một tài khoản, lưu giữ mọi điều bạn yêu.',
                    textAlign: TextAlign.center,
                    style:
                        TextStyle(fontSize: 23, fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                const Text(
                    'Đăng nhập để xem đơn hàng, dùng voucher và lưu địa chỉ giao hàng.',
                    textAlign: TextAlign.center),
                const SizedBox(height: 22),
                FilledButton(
                    onPressed: () => open('/login'),
                    child: const Text('Đăng nhập / Đăng ký'))
              ]))));

  Widget _header(Map<String, dynamic> user) {
    final joined = DateTime.tryParse('${user['created_at']}')?.toLocal();
    return Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Material(
            borderRadius: BorderRadius.circular(22),
            clipBehavior: Clip.antiAlias,
            child: Ink(
                decoration:
                    const BoxDecoration(gradient: CharmpionPalette.morning),
                child: InkWell(
                    onTap: () => open('/profile'),
                    child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Row(children: [
                          Container(
                              padding: const EdgeInsets.all(3),
                              decoration: const BoxDecoration(
                                  color: Colors.white, shape: BoxShape.circle),
                              child: UserAvatar(
                                  name: '${user['name']}',
                                  url: user['avatar_url'] as String?,
                                  radius: 34)),
                          const SizedBox(width: 16),
                          Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                Text('${user['name']}',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 21,
                                        fontWeight: FontWeight.w800,
                                        color: CharmpionPalette.ink)),
                                const SizedBox(height: 2),
                                Text('${user['email']}',
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        color: CharmpionPalette.ink)),
                                if (joined != null)
                                  Text(
                                      'Thành viên từ ${DateFormat('MM/yyyy').format(joined)}',
                                      style: const TextStyle(
                                          fontSize: 12.5,
                                          color: CharmpionPalette.mutedInk)),
                              ])),
                          const Tooltip(
                              message: 'Sửa hồ sơ',
                              child: Icon(Icons.edit_outlined,
                                  color: CharmpionPalette.deepSea)),
                        ]))))));
  }

  Widget _figures(AccountSummary data) {
    Widget figure(String value, String label, VoidCallback onTap) => Expanded(
        child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(children: [
                  FittedBox(
                      child: Text(value,
                          style: const TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                              color: CharmpionPalette.deepSea))),
                  const SizedBox(height: 2),
                  Text(label,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          fontSize: 12.5, color: CharmpionPalette.mutedInk)),
                ]))));
    return ShopCard(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        child: Row(children: [
          figure('${data.orderCount}', 'Đơn hàng', () => open('/orders')),
          figure(money(data.totalSpent), 'Đã chi', () => open('/orders')),
          figure('${data.wishlistCount}', 'Yêu thích', () => open('/wishlist')),
        ]));
  }

  Widget _orderSteps(AccountSummary data) {
    Widget step(IconData icon, String label, int count, String status) =>
        Expanded(
            child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => open('/orders?status=$status'),
                child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(children: [
                      Badge(
                          isLabelVisible: count > 0,
                          label: Text('$count'),
                          backgroundColor: CharmpionPalette.lips,
                          child: Icon(icon,
                              size: 28, color: CharmpionPalette.deepSea)),
                      const SizedBox(height: 6),
                      Text(label,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          style: const TextStyle(fontSize: 12, height: 1.2)),
                    ]))));
    return ShopCard(
        padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
        child: Column(children: [
          ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 8),
              title: const Text('Đơn mua',
                  style: TextStyle(fontWeight: FontWeight.w800)),
              trailing: TextButton(
                  onPressed: () => open('/orders'),
                  child: const Text('Xem tất cả'))),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            step(Icons.hourglass_top_outlined, 'Chờ xác nhận',
                data.ordersIn('pending'), 'pending'),
            step(
                Icons.inventory_2_outlined,
                'Đang chuẩn bị',
                data.ordersIn('confirmed') + data.ordersIn('packing'),
                'preparing'),
            step(Icons.local_shipping_outlined, 'Đang giao',
                data.ordersIn('shipping'), 'shipping'),
            step(Icons.star_outline_rounded, 'Chờ đánh giá', data.toReviewCount,
                'completed'),
          ]),
        ]));
  }

  Widget _menu(Map<String, dynamic> user) {
    ListTile entry(IconData icon, String title, String route,
            {String? subtitle}) =>
        ListTile(
            leading: Icon(icon),
            title: Text(title),
            subtitle: subtitle == null ? null : Text(subtitle),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => open(route));
    return ShopCard(
        padding: EdgeInsets.zero,
        child: Column(children: [
          entry(Icons.receipt_long_outlined, 'Đơn hàng & lịch sử mua hàng',
              '/orders',
              subtitle: 'Theo dõi giao hàng và thanh toán'),
          entry(Icons.favorite_border, 'Sản phẩm yêu thích', '/wishlist'),
          entry(Icons.local_offer_outlined, 'Voucher của tôi', '/vouchers'),
          entry(Icons.person_outline, 'Hồ sơ cá nhân', '/profile',
              subtitle: 'Ảnh, họ tên, ngày sinh, liên kết Google'),
          entry(Icons.location_on_outlined, 'Địa chỉ giao hàng', '/addresses'),
          entry(Icons.lock_outline, 'Thiết lập mật khẩu', '/password'),
          // Shop management lives in the separate admin web app.
          if (user['role'] == 'admin' && adminUrl.isNotEmpty)
            ListTile(
                leading: const Icon(Icons.store_outlined),
                title: const Text('Quản lý cửa hàng'),
                subtitle: const Text('Mở trang quản trị trên trình duyệt'),
                trailing: const Icon(Icons.open_in_new),
                onTap: () => launchUrl(Uri.parse(adminUrl),
                    mode: LaunchMode.externalApplication)),
        ]));
  }
}

/// Explains what deleting removes and, for password accounts, asks for the
/// password. Returns the password ('' for Google accounts) or null to keep.
class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog({required this.usesPassword});
  final bool usesPassword;
  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final password = TextEditingController();
  @override
  void dispose() {
    password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
          title: const Text('Xóa tài khoản?'),
          content: SingleChildScrollView(
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                const Text(
                    'Họ tên, email, số điện thoại, địa chỉ, giỏ hàng, sản phẩm yêu thích, '
                    'đánh giá và thông báo của bạn sẽ bị xóa vĩnh viễn, không thể khôi phục.\n\n'
                    'Đơn hàng đã đặt được cửa hàng giữ lại để đối soát. '
                    'Nếu còn đơn đang xử lý, hãy hủy hoặc chờ nhận hàng trước.'),
                const SizedBox(height: 14),
                if (widget.usesPassword)
                  TextField(
                      controller: password,
                      obscureText: true,
                      decoration: field('Nhập mật khẩu để xác nhận'))
                else
                  const Text('Bạn sẽ đăng nhập lại Google để xác nhận.'),
              ])),
          actions: [
            TextButton(
                onPressed: () => Get.back(),
                child: const Text('Giữ tài khoản')),
            FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: CharmpionPalette.cherry),
                onPressed: () => Get.back(result: password.text),
                child: const Text('Xóa vĩnh viễn')),
          ]);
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
  DateTime? birthday;
  String? gender;
  bool busy = false, photoBusy = false;
  @override
  void initState() {
    super.initState();
    final user = api.user.value ?? const {};
    name.text = '${user['name'] ?? ''}';
    phone.text = '${user['phone'] ?? ''}';
    birthday = DateTime.tryParse('${user['birthday']}');
    gender = genders.containsKey(user['gender']) ? user['gender'] : null;
  }

  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() work, {String? done}) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await work();
      Get.snackbar('Đã cập nhật', done ?? 'Thông tin tài khoản đã được lưu.');
    } catch (e) {
      showError(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    await run(() => api.saveProfile(name.text.trim(), phone.text.trim(),
        birthday: birthday == null
            ? null
            : DateFormat('yyyy-MM-dd').format(birthday!),
        gender: gender));
  }

  Future<void> pickBirthday() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
        context: context,
        initialDate: birthday ?? DateTime(now.year - 20, now.month, now.day),
        firstDate: DateTime(1900),
        lastDate: now,
        initialEntryMode: DatePickerEntryMode.calendarOnly,
        helpText: 'Chọn ngày sinh');
    if (picked != null) setState(() => birthday = picked);
  }

  /// Lets the customer choose, take or remove their profile photo.
  Future<void> changePhoto() async {
    final hasPhoto = '${api.user.value?['avatar_url'] ?? ''}'.isNotEmpty;
    final action = await Get.bottomSheet<String>(SafeArea(
        child: Material(
            color: Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
            child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  ListTile(
                      leading: const Icon(Icons.photo_library_outlined),
                      title: const Text('Chọn ảnh từ máy'),
                      onTap: () => Get.back(result: 'gallery')),
                  if (!kIsWeb)
                    ListTile(
                        leading: const Icon(Icons.photo_camera_outlined),
                        title: const Text('Chụp ảnh mới'),
                        onTap: () => Get.back(result: 'camera')),
                  if (hasPhoto)
                    ListTile(
                        leading: const Icon(Icons.delete_outline,
                            color: CharmpionPalette.cherry),
                        title: const Text('Gỡ ảnh đại diện',
                            style: TextStyle(color: CharmpionPalette.cherry)),
                        onTap: () => Get.back(result: 'remove')),
                ])))));
    if (action == null) return;
    setState(() => photoBusy = true);
    try {
      if (action == 'remove') {
        await api.removeAvatar();
      } else {
        final file = await ImagePicker().pickImage(
            source:
                action == 'camera' ? ImageSource.camera : ImageSource.gallery,
            maxWidth: 512,
            maxHeight: 512,
            imageQuality: 85,
            preferredCameraDevice: CameraDevice.front);
        if (file == null) return;
        await api.uploadAvatar(file);
      }
    } catch (e) {
      showError(e);
    } finally {
      if (mounted) setState(() => photoBusy = false);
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
    // Not disposed here: the dialog's TextField is still on screen while it
    // animates out. The controller holds no resources, so GC frees it.
    if (result != null) await run(() => api.unlinkGoogle(result));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Hồ sơ cá nhân')),
      body: Form(
          key: form,
          child: ListView(padding: pagePadding(context, size: 20), children: [
            Readable(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                  Center(child: Obx(() {
                    final user = api.user.value ?? const {};
                    return Semantics(
                        button: true,
                        label: 'Đổi ảnh đại diện',
                        child: GestureDetector(
                            onTap: photoBusy ? null : changePhoto,
                            child: Stack(children: [
                              UserAvatar(
                                  name: '${user['name'] ?? ''}',
                                  url: user['avatar_url'] as String?,
                                  radius: 52),
                              if (photoBusy)
                                const Positioned.fill(
                                    child: Center(
                                        child: CircularProgressIndicator())),
                              Positioned(
                                  right: 0,
                                  bottom: 0,
                                  child: Container(
                                      padding: const EdgeInsets.all(7),
                                      decoration: BoxDecoration(
                                          color: CharmpionPalette.deepSea,
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                              color: Colors.white, width: 2)),
                                      child: const Icon(
                                          Icons.photo_camera_outlined,
                                          size: 18,
                                          color: Colors.white))),
                            ])));
                  })),
                  const SizedBox(height: 22),
                  TextFormField(
                      controller: name,
                      textInputAction: TextInputAction.next,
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
                  InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: pickBirthday,
                      child: InputDecorator(
                          decoration: field('Ngày sinh').copyWith(
                              suffixIcon: birthday == null
                                  ? const Icon(Icons.cake_outlined)
                                  : IconButton(
                                      tooltip: 'Xóa ngày sinh',
                                      onPressed: () =>
                                          setState(() => birthday = null),
                                      icon: const Icon(Icons.close))),
                          child: Text(
                              birthday == null
                                  ? 'Chưa chọn'
                                  : DateFormat('dd/MM/yyyy').format(birthday!),
                              style: TextStyle(
                                  color: birthday == null
                                      ? CharmpionPalette.mutedInk
                                      : null)))),
                  const SizedBox(height: 16),
                  InputDecorator(
                      decoration: field('Giới tính'),
                      child: Wrap(spacing: 8, runSpacing: 6, children: [
                        for (final entry in genders.entries)
                          ChoiceChip(
                              label: Text(entry.value),
                              selected: gender == entry.key,
                              onSelected: (on) => setState(
                                  () => gender = on ? entry.key : null)),
                      ])),
                  const SizedBox(height: 16),
                  InputDecorator(
                      decoration: field('Email tài khoản'),
                      child: Text('${api.user.value?['email'] ?? ''}')),
                  const SizedBox(height: 20),
                  Obx(() {
                    final user = api.user.value ?? const {};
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
                      onPressed: busy ? null : save,
                      child: Text(busy ? 'Đang lưu...' : 'Lưu thay đổi')),
                ])),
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
