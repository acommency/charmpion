import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:charmpion/app/data/api_service.dart';
import 'package:charmpion/features/account/account_page.dart';
import 'package:charmpion/features/shop/shop_ui.dart' show money;

class AccountApi extends ApiService {
  AccountApi(String role) {
    user.value = {
      'id': 7,
      'name': 'Khách thử',
      'email': 'test@example.com',
      'role': role,
      'password_login_enabled': true,
      'created_at': '2026-03-05T02:00:00.000Z',
      'birthday': '2001-02-28',
      'gender': 'female',
    };
  }
  String? deletedWith;
  Map<String, dynamic>? saved;
  @override
  Future<Map<String, dynamic>> accountSummary() async => {
        'orders': {'pending': 2, 'confirmed': 1, 'packing': 1, 'shipping': 0},
        'order_count': 6,
        'total_spent': 450000,
        'wishlist_count': 3,
        'review_count': 1,
        'to_review_count': 2,
      };
  @override
  Future<void> saveProfile(String name, String phone,
      {String? birthday, String? gender}) async {
    saved = {
      'name': name,
      'phone': phone,
      'birthday': birthday,
      'gender': gender
    };
  }

  @override
  // This test double intentionally bypasses production network initialization.
  // ignore: must_call_super
  void onInit() {}
  @override
  Future<bool> hasSession() async => user.value != null;
  @override
  Future<Map<String, dynamic>> profile() async => user.value!;
  @override
  Future<void> deleteAccount({String? password}) async {
    deletedWith = password;
    user.value = null;
  }
}

void main() {
  tearDown(Get.reset);

  Future<AccountApi> open(WidgetTester tester, String role) async {
    Get.testMode = true;
    final api = Get.put<ApiService>(AccountApi(role)) as AccountApi;
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(GetMaterialApp(initialRoute: '/account', getPages: [
      GetPage(name: '/account', page: () => const AccountPage()),
      GetPage(name: '/profile', page: () => const ProfilePage()),
      GetPage(
          name: '/orders',
          page: () => Scaffold(
              body: Text('Đơn lọc: ${Get.parameters['status'] ?? 'tất cả'}'))),
    ]));
    await tester.pumpAndSettle();
    return api;
  }

  testWidgets('the profile sums up orders and opens them filtered',
      (tester) async {
    await open(tester, 'customer');
    expect(find.text('Thành viên từ 03/2026'), findsOneWidget);
    expect(find.text('6'), findsOneWidget); // orders
    expect(find.text(money(450000)), findsOneWidget);
    // Confirmed and packing orders are counted together as being prepared.
    final preparing = find.ancestor(
        of: find.text('Đang chuẩn bị'), matching: find.byType(InkWell));
    expect(find.descendant(of: preparing, matching: find.text('2')),
        findsOneWidget);
    await tester.tap(find.text('Đang chuẩn bị'));
    await tester.pumpAndSettle();
    expect(find.text('Đơn lọc: preparing'), findsOneWidget);
  });

  testWidgets('customers edit their birthday and gender', (tester) async {
    final api = await open(tester, 'customer');
    await tester.tap(find.text('Hồ sơ cá nhân'));
    await tester.pumpAndSettle();
    expect(find.text('28/02/2001'), findsOneWidget);
    await tester.tap(find.byTooltip('Xóa ngày sinh'));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Khác'));
    await tester.pump();
    expect(find.text('Chưa chọn'), findsOneWidget);
    await tester.tap(find.text('Lưu thay đổi'));
    await tester.pump();
    expect(api.saved, {
      'name': 'Khách thử',
      'phone': '',
      'birthday': null,
      'gender': 'other'
    });
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
  });

  testWidgets('customers delete their account after confirming the password',
      (tester) async {
    final api = await open(tester, 'customer');
    await tester.tap(find.text('Xóa tài khoản'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Đơn hàng đã đặt được cửa hàng giữ lại'),
        findsOneWidget);

    await tester.tap(find.text('Giữ tài khoản'));
    await tester.pumpAndSettle();
    expect(api.deletedWith, isNull);

    await tester.tap(find.text('Xóa tài khoản'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'MatKhau123');
    await tester.tap(find.text('Xóa vĩnh viễn'));
    await tester.pumpAndSettle();
    expect(api.deletedWith, 'MatKhau123');
    expect(find.text('Đăng nhập / Đăng ký'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
  });

  testWidgets('shop admins are not offered self-deletion', (tester) async {
    await open(tester, 'admin');
    expect(find.text('Xóa tài khoản'), findsNothing);
  });
}
