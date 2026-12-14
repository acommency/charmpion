import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:charmpion/app/data/api_service.dart';
import 'package:charmpion/features/admin/admin_app.dart';
import 'package:charmpion/features/admin/admin_page.dart';

class AdminApi extends ApiService {
  AdminApi(this.role);
  final String role;
  String? signedInWith;
  @override
  // This test double intentionally bypasses production network initialization.
  // ignore: must_call_super
  void onInit() {}
  @override
  Future<bool> hasSession() async => user.value != null;
  @override
  Future<Map<String, dynamic>> login(String email, String password) async {
    signedInWith = email;
    user.value = {'id': 1, 'name': 'Chủ shop', 'email': email, 'role': role};
    return user.value!;
  }

  @override
  Future<void> signOut() async => user.value = null;
  @override
  Future<Map<String, dynamic>> dashboard() => Future.error('offline');
}

void main() {
  tearDown(Get.reset);

  Future<AdminApi> open(WidgetTester tester, String role) async {
    Get.testMode = true;
    final api = Get.put<ApiService>(AdminApi(role)) as AdminApi;
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const GetMaterialApp(home: AdminGate()));
    await tester.pump();
    return api;
  }

  Future<void> signIn(WidgetTester tester) async {
    expect(find.text('Quản trị cửa hàng'), findsOneWidget);
    // Admin rights are granted by another admin, never by signing up here.
    expect(find.textContaining('Tạo tài khoản'), findsNothing);
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Email'), 'owner@charmpion.vn');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Mật khẩu'), 'MatKhau123');
    await tester.tap(find.text('Đăng nhập'));
    await tester.pump();
    await tester.pump();
  }

  testWidgets('administrators sign in to the dashboard and out again',
      (tester) async {
    final api = await open(tester, 'admin');
    await signIn(tester);
    expect(api.signedInWith, 'owner@charmpion.vn');
    expect(find.byType(AdminPage), findsOneWidget);
    await tester.tap(find.byTooltip('Đăng xuất'));
    await tester.pumpAndSettle();
    expect(find.text('Quản trị cửa hàng'), findsOneWidget);
  });

  testWidgets('customer accounts are turned away', (tester) async {
    await open(tester, 'customer');
    await signIn(tester);
    expect(find.byType(AdminPage), findsNothing);
    expect(find.textContaining('không có quyền quản trị'), findsOneWidget);
    await tester.tap(find.text('Đăng nhập tài khoản khác'));
    await tester.pump();
    expect(find.text('Quản trị cửa hàng'), findsOneWidget);
  });
}
