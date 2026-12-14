import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../app/data/api_service.dart';
import '../../app/theme/charmpion_theme.dart';
import '../shop/shop_ui.dart';

class ForgotPasswordPage extends StatefulWidget {
  const ForgotPasswordPage({super.key});
  @override
  State<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends State<ForgotPasswordPage> {
  final api = Get.find<ApiService>();
  final form = GlobalKey<FormState>();
  late final email = TextEditingController(
      text: Get.arguments is String ? Get.arguments as String : '');
  final code = TextEditingController();
  final password = TextEditingController();
  bool sent = false, busy = false;
  String? info, error;

  @override
  void dispose() {
    email.dispose();
    code.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() work) async {
    if (!form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await work();
    } catch (e) {
      setState(() => error = message(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> request() => run(() async {
        final text = await api.forgotPassword(email.text.trim());
        setState(() {
          sent = true;
          info = text;
        });
      });

  Future<void> reset() => run(() async {
        await api.resetPassword(
            email.text.trim(), code.text.trim(), password.text);
        // Close this page and the sign-in page under it, whichever app
        // (shop or admin) opened them.
        Get.until((route) =>
            route.settings.name != '/forgot-password' &&
            route.settings.name != '/login');
        Get.snackbar(
            'Đã đặt lại mật khẩu', 'Bạn đã đăng nhập với mật khẩu mới.',
            snackPosition: SnackPosition.BOTTOM);
      });

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Quên mật khẩu')),
      body: Form(
          key: form,
          child: ListView(padding: pagePadding(context), children: [
            const Text(
                'Nhập email đã đăng ký. Chúng mình sẽ gửi mã 6 số để bạn đặt mật khẩu mới.'),
            const SizedBox(height: 16),
            TextFormField(
                controller: email,
                enabled: !sent,
                keyboardType: TextInputType.emailAddress,
                validator: (v) =>
                    RegExp(r'^\S+@\S+\.\S+$').hasMatch(v?.trim() ?? '')
                        ? null
                        : 'Email chưa hợp lệ.',
                decoration: field('Email')),
            if (sent) ...[
              const SizedBox(height: 12),
              if (info != null) Text(info!),
              const SizedBox(height: 12),
              TextFormField(
                  controller: code,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  validator: (v) => RegExp(r'^\d{6}$').hasMatch(v?.trim() ?? '')
                      ? null
                      : 'Mã gồm 6 chữ số.',
                  decoration: field('Mã xác nhận')),
              TextFormField(
                  controller: password,
                  obscureText: true,
                  validator: (v) => (v ?? '').length < 8
                      ? 'Mật khẩu cần ít nhất 8 ký tự.'
                      : null,
                  decoration: field('Mật khẩu mới')),
            ],
            if (error != null)
              Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(error!,
                      style: const TextStyle(color: CharmpionPalette.cherry))),
            const SizedBox(height: 16),
            FilledButton(
                onPressed: busy ? null : (sent ? reset : request),
                child: Text(busy
                    ? 'Đang xử lý...'
                    : sent
                        ? 'Đặt lại mật khẩu'
                        : 'Gửi mã')),
            if (sent)
              TextButton(
                  onPressed: busy
                      ? null
                      : () => setState(() {
                            sent = false;
                            code.clear();
                          }),
                  child: const Text('Gửi lại mã')),
          ])));
}
