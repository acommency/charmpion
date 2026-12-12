import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../app/brand.dart';
import '../../app/data/api_service.dart';
import '../../app/theme/charmpion_theme.dart';
import '../shop/shop_ui.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final email = TextEditingController();
  final password = TextEditingController();
  final name = TextEditingController();
  final register = false.obs;
  final busy = false.obs;
  final hidePassword = true.obs;
  final api = Get.find<ApiService>();
  @override
  void dispose() {
    email.dispose();
    password.dispose();
    name.dispose();
    super.dispose();
  }

  Future<void> google() async {
    busy.value = true;
    try {
      await api.googleLogin();
      if (api.user.value?['role'] == 'admin') {
        Get.offAllNamed('/admin');
      } else {
        Get.back();
      }
    } catch (error) {
      showError(error);
    } finally {
      busy.value = false;
    }
  }

  Future<void> submit() async {
    busy.value = true;
    try {
      if (register.value) {
        await api.register(name.text, email.text, password.text);
        Get.back();
      } else {
        final user = await api.login(email.text, password.text);
        if (user['role'] == 'admin') {
          Get.offAllNamed('/admin');
        } else {
          Get.back();
        }
      }
      Get.snackbar('Xin chào!', 'Đăng nhập thành công.');
    } catch (e) {
      showError(e);
    } finally {
      busy.value = false;
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(),
      body: Obx(() => ListView(padding: const EdgeInsets.all(26), children: [
            const Center(child: CharmpionLogo(height: 128)),
            const SizedBox(height: 24),
            const Text('Một chút xinh xắn\ncho mỗi ngày.',
                style: TextStyle(
                    fontSize: 32, fontWeight: FontWeight.w800, height: 1.13)),
            const SizedBox(height: 10),
            Text(
                register.value
                    ? 'Tạo tài khoản Charmpion của bạn'
                    : 'Đăng nhập để giữ lại những điều bạn yêu',
                style: const TextStyle(color: CharmpionPalette.mutedInk)),
            const SizedBox(height: 32),
            AutofillGroup(
                child: Column(children: [
              if (register.value)
                _field(name, 'Tên của bạn',
                    icon: Icons.person_outline,
                    autofill: const [AutofillHints.name]),
              _field(email, 'Email',
                  icon: Icons.mail_outline,
                  keyboard: TextInputType.emailAddress,
                  autofill: const [AutofillHints.email]),
              _field(password, 'Mật khẩu',
                  icon: Icons.lock_outline,
                  password: true,
                  last: true,
                  autofill: [
                    register.value
                        ? AutofillHints.newPassword
                        : AutofillHints.password
                  ]),
            ])),
            if (register.value)
              const Text('Mật khẩu cần ít nhất 8 ký tự.',
                  style: TextStyle(color: CharmpionPalette.mutedInk)),
            const SizedBox(height: 18),
            SizedBox(
                height: 52,
                child: FilledButton(
                    onPressed: busy.value ? null : submit,
                    style: FilledButton.styleFrom(
                        backgroundColor: CharmpionPalette.sea,
                        foregroundColor: Colors.white),
                    child: Text(busy.value
                        ? 'Đang xử lý...'
                        : register.value
                            ? 'Tạo tài khoản'
                            : 'Đăng nhập'))),
            if (!register.value)
              TextButton(
                  onPressed: () => Get.toNamed('/forgot-password',
                      arguments: email.text.trim()),
                  child: const Text('Quên mật khẩu?')),
            TextButton(
                onPressed: () => register.toggle(),
                child: Text(register.value
                    ? 'Đã có tài khoản? Đăng nhập'
                    : 'Bạn mới đến? Tạo tài khoản')),
            const SizedBox(height: 12),
            OutlinedButton.icon(
                onPressed: busy.value ? null : google,
                icon: const Icon(Icons.account_circle_outlined),
                label: const Text('Tiếp tục với Google')),
          ])));
  Widget _field(TextEditingController c, String label,
      {required IconData icon,
      bool password = false,
      TextInputType? keyboard,
      Iterable<String>? autofill,
      bool last = false}) {
    final border = OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: CharmpionPalette.line));
    return Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: TextField(
            controller: c,
            obscureText: password && hidePassword.value,
            keyboardType: keyboard,
            autofillHints: autofill,
            autocorrect: false,
            enableSuggestions: !password,
            textInputAction: last ? TextInputAction.done : TextInputAction.next,
            onSubmitted: last ? (_) => busy.value ? null : submit() : null,
            decoration: InputDecoration(
                labelText: label,
                prefixIcon: Icon(icon, color: CharmpionPalette.deepSea),
                suffixIcon: password
                    ? IconButton(
                        tooltip: hidePassword.value
                            ? 'Hiện mật khẩu'
                            : 'Ẩn mật khẩu',
                        onPressed: hidePassword.toggle,
                        icon: Icon(hidePassword.value
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined))
                    : null,
                filled: true,
                fillColor: Colors.white,
                border: border,
                enabledBorder: border,
                contentPadding: const EdgeInsets.all(16))));
  }
}
