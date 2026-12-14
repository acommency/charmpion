import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:get/get.dart';
import '../../app/brand.dart';
import '../../app/data/api_service.dart';
import '../../app/theme/charmpion_theme.dart';
import '../account/profile_widgets.dart' show Readable;
import '../auth/forgot_password_page.dart';
import '../shop/shop_ui.dart';
import 'admin_page.dart';

/// The shop's admin web app. It is built separately from the shop app
/// (`flutter build web -t lib/main_admin.dart`), so customers' phones never
/// carry the admin screens or the libraries only they use.
class CharmpionAdminApp extends StatelessWidget {
  const CharmpionAdminApp({super.key});
  @override
  Widget build(BuildContext context) => GetMaterialApp(
        title: 'Charmpion – Quản trị',
        debugShowCheckedModeBanner: false,
        locale: charmpionLocale,
        supportedLocales: charmpionLocales,
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        initialBinding: BindingsBuilder(() {
          Get.put<ApiService>(ApiService(), permanent: true);
        }),
        theme: charmpionTheme(),
        initialRoute: '/',
        getPages: [
          GetPage(name: '/', page: () => const AdminGate()),
          GetPage(
              name: '/forgot-password', page: () => const ForgotPasswordPage()),
        ],
      );
}

/// Shows the sign-in form until an administrator has signed in, then the
/// dashboard. Other accounts are turned away.
class AdminGate extends StatefulWidget {
  const AdminGate({super.key});
  @override
  State<AdminGate> createState() => _AdminGateState();
}

class _AdminGateState extends State<AdminGate> {
  final api = Get.find<ApiService>();
  late Future<void> restoring = _restore();

  /// Reads the saved session once at start. A network failure keeps the
  /// session so that "Thử lại" can try again.
  Future<void> _restore() async {
    if (api.user.value == null && await api.hasSession()) await api.profile();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
      future: restoring,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
              body: Center(child: CircularProgressIndicator()));
        }
        if (snapshot.hasError && api.user.value == null) {
          return Scaffold(
              body: Notice(message(snapshot.error),
                  retry: () => setState(() => restoring = _restore())));
        }
        return Obx(() {
          final user = api.user.value;
          if (user == null) return const AdminLoginPage();
          if (user['role'] != 'admin') return _NotAdmin(user: user);
          return const AdminPage();
        });
      });
}

class _NotAdmin extends StatelessWidget {
  const _NotAdmin({required this.user});
  final Map<String, dynamic> user;
  @override
  Widget build(BuildContext context) => Scaffold(
      body: Center(
          child: Readable(
              maxWidth: 420,
              child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.lock_person_outlined,
                        size: 64, color: CharmpionPalette.cherry),
                    const SizedBox(height: 16),
                    Text(
                        'Tài khoản ${user['email']} không có quyền quản trị cửa hàng.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 17)),
                    const SizedBox(height: 20),
                    FilledButton(
                        onPressed: Get.find<ApiService>().signOut,
                        child: const Text('Đăng nhập tài khoản khác')),
                  ])))));
}

/// Email and password sign-in for administrators. There is no sign-up here:
/// admin rights are granted to an existing account by another administrator.
class AdminLoginPage extends StatefulWidget {
  const AdminLoginPage({super.key});
  @override
  State<AdminLoginPage> createState() => _AdminLoginPageState();
}

class _AdminLoginPageState extends State<AdminLoginPage> {
  final api = Get.find<ApiService>();
  final form = GlobalKey<FormState>();
  final email = TextEditingController();
  final password = TextEditingController();
  bool busy = false, hidden = true;

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (busy || !form.currentState!.validate()) return;
    setState(() => busy = true);
    try {
      await api.login(email.text.trim(), password.text);
    } catch (e) {
      showError(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      body: Center(
          child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Readable(
                  maxWidth: 420,
                  child: ShopCard(
                      padding: const EdgeInsets.all(26),
                      child: Form(
                          key: form,
                          child: AutofillGroup(
                              child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                const Center(child: CharmpionLogo(height: 96)),
                                const SizedBox(height: 14),
                                const Text('Quản trị cửa hàng',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                        fontSize: 24,
                                        fontWeight: FontWeight.w800)),
                                const SizedBox(height: 22),
                                TextFormField(
                                    controller: email,
                                    keyboardType: TextInputType.emailAddress,
                                    autofillHints: const [AutofillHints.email],
                                    textInputAction: TextInputAction.next,
                                    decoration: field('Email'),
                                    validator: (v) => (v ?? '').contains('@')
                                        ? null
                                        : 'Hãy nhập email.'),
                                const SizedBox(height: 14),
                                TextFormField(
                                    controller: password,
                                    obscureText: hidden,
                                    autofillHints: const [
                                      AutofillHints.password
                                    ],
                                    onFieldSubmitted: (_) => submit(),
                                    decoration: field('Mật khẩu').copyWith(
                                        suffixIcon: IconButton(
                                            tooltip: hidden
                                                ? 'Hiện mật khẩu'
                                                : 'Ẩn mật khẩu',
                                            onPressed: () => setState(
                                                () => hidden = !hidden),
                                            icon: Icon(hidden
                                                ? Icons.visibility_outlined
                                                : Icons
                                                    .visibility_off_outlined))),
                                    validator: (v) => (v ?? '').isEmpty
                                        ? 'Hãy nhập mật khẩu.'
                                        : null),
                                const SizedBox(height: 20),
                                FilledButton(
                                    onPressed: busy ? null : submit,
                                    child: Text(busy
                                        ? 'Đang đăng nhập...'
                                        : 'Đăng nhập')),
                                TextButton(
                                    onPressed: () => Get.toNamed(
                                        '/forgot-password',
                                        arguments: email.text.trim()),
                                    child: const Text('Quên mật khẩu?')),
                              ]))))))));
}
