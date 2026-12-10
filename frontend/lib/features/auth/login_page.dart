import 'package:flutter/material.dart';
import 'package:get/get.dart';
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
            const SizedBox(height: 20),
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
            if (register.value) _field(name, 'Tên của bạn'),
            _field(email, 'Email'),
            _field(password, 'Mật khẩu', obscure: true),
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
  Widget _field(TextEditingController c, String hint, {bool obscure = false}) =>
      Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: TextField(
              controller: c,
              obscureText: obscure,
              decoration: InputDecoration(
                  hintText: hint,
                  filled: true,
                  fillColor: CharmpionPalette.clean,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none),
                  contentPadding: const EdgeInsets.all(16))));
}
