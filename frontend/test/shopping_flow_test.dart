import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:charmpion/app/data/api_service.dart';
import 'package:charmpion/app/data/cart_service.dart';
import 'package:charmpion/features/cart/checkout_page.dart';
import 'package:charmpion/features/shop/product_page.dart';
import 'package:charmpion/features/orders/payment_page.dart';
import 'package:charmpion/features/orders/orders_page.dart';
import 'package:charmpion/features/shop/shop_ui.dart' show money;

class MemoryCart extends CartService {
  @override
  // This test double intentionally bypasses storage initialization.
  // ignore: must_call_super
  void onInit() {} // No disk writes during widget tests.
}

class ShopApi extends ApiService {
  ShopApi() {
    user.value = {
      'name': 'Khách thử',
      'phone': '0901234567',
      'email': 'test@example.com'
    };
  }
  late Completer<Map<String, dynamic>> created;
  int calls = 0, syncs = 0;
  Map<String, dynamic>? submitted;
  Map<String, dynamic> quoteExtra = {};
  String orderStatus = 'pending';
  num? productStock = 5;
  List<Map<String, dynamic>> orderItems = [
    {'name': 'Daisy Dream', 'quantity': 2, 'unit_price': 89000}
  ];
  @override
  // This test double intentionally bypasses production network initialization.
  // ignore: must_call_super
  void onInit() {}
  @override
  Future<List<Map<String, dynamic>>> addresses() async => [];
  @override
  Future<Map<String, dynamic>> config() async => {
        'payments': {'payos_enabled': false}
      };
  @override
  Future<Map<String, dynamic>> product(int id) async => {
        'id': id,
        'name': 'Daisy Dream',
        'description': 'Mô tả thật từ API',
        'price': 89000,
        'stock': productStock,
        'images': <String>[]
      };
  @override
  Future<Map<String, dynamic>> quote(
          List<Map<String, dynamic>> items, String code) async =>
      {
        'subtotal_amount': 178000,
        'discount_amount': code.isEmpty ? 0 : 17800,
        'total_amount': code.isEmpty ? 178000 : 160200,
        'coupon_code': code.isEmpty ? null : 'WELCOME10',
        ...quoteExtra,
      };
  @override
  Future<Map<String, dynamic>> createOrder(Map<String, dynamic> data,
      {String? key}) {
    created = Completer<Map<String, dynamic>>();
    calls++;
    submitted = data;
    return created.future;
  }

  @override
  Future<Map<String, dynamic>> order(int id) async => {
        'id': id,
        'order_code': 'CHTEST',
        'total_amount': 178000,
        'payment_status': 'unpaid',
        'subtotal_amount': 178000,
        'discount_amount': 0,
        'coupon_code': null,
        'status': orderStatus,
        'payment_method': 'cod',
        'shipping_name': 'Khách thử',
        'shipping_phone': '0901234567',
        'shipping_address': '12 Đường kiểm thử',
        'items': orderItems,
        'history': [
          {
            'status': 'pending',
            'note': 'Đã tạo đơn',
            'created_at': '2026-12-05T00:00:00Z'
          }
        ],
        'can_cancel': true,
        'can_confirm_received': false
      };
  @override
  Future<Map<String, dynamic>> paymentLink(int id) async => {
        'checkout_url': 'https://pay.payos.vn/web/test',
        'description': 'CHTEST'
      };
  @override
  Future<Map<String, dynamic>> productReviews(int id) async => {
        'summary': {'average': 4.5, 'count': 2},
        'data': [
          {'user_name': 'Lan', 'rating': 5, 'comment': 'Charm rất xinh'},
          {'user_name': 'Minh', 'rating': 4, 'comment': ''},
        ]
      };
  @override
  Future<Map<String, dynamic>> myReview(int id) async =>
      {'can_review': true, 'review': null};

  @override
  Future<Map<String, dynamic>> syncPayment(int id) async {
    syncs++;
    return order(id);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ShopApi api;
  late MemoryCart cart;
  setUp(() {
    Get.testMode = true;
    api = ShopApi();
    cart = MemoryCart();
    Get.put<ApiService>(api);
    Get.put<CartService>(cart);
  });
  tearDown(() {
    Get.reset();
  });
  Future<void> closeScreen(WidgetTester tester) async {
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  }

  Future<void> screen(WidgetTester tester, String path, Widget page) async {
    tester.view.physicalSize = const Size(390, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(GetMaterialApp(initialRoute: path, getPages: [
      GetPage(name: '/products/:id', page: () => page),
      GetPage(name: '/checkout', page: () => page),
      GetPage(name: '/payment/:id', page: () => page),
      GetPage(name: '/order-check/:id', page: () => page),
      GetPage(
          name: '/orders/:id',
          page: () => const Scaffold(body: Text('Đơn đã lưu'))),
      GetPage(
          name: '/cart', page: () => const Scaffold(body: Text('Giỏ hàng'))),
    ]));
    await tester.pumpAndSettle();
  }

  testWidgets(
      'product details show the API description before adding a quantity to the cart',
      (tester) async {
    await screen(tester, '/products/1', const ProductPage());
    expect(find.text('Mô tả thật từ API'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.add_circle_outline));
    await tester.pump();
    await tester.tap(find.text('Thêm vào giỏ'));
    await tester.pump();
    expect(cart.items.single['quantity'], 2);
    await closeScreen(tester);
  });
  testWidgets(
      'available products without a stock count can be added to the cart',
      (tester) async {
    api.productStock = null;
    await screen(tester, '/products/1', const ProductPage());
    expect(find.text('Còn hàng'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.add_circle_outline));
    await tester.pump();
    await tester.tap(find.text('Thêm vào giỏ'));
    await tester.pump();
    expect(cart.items.single['quantity'], 2);
    expect(cart.items.single['stock'], isNull);
    await closeScreen(tester);
  });

  test('Charm Studio designs go to checkout as designs, not products', () {
    for (var i = 0; i < 2; i++) {
      cart.addDesign(
          kind: 'bracelet',
          name: 'Vòng tay tự thiết kế (2 charm)',
          charmIds: [11, 15],
          charms: ['Tim yêu', 'Gấu bông'],
          price: 119000);
    }
    // A design saved in the cart by an older app version (catalogue positions).
    cart.items.add({
      'id': 'design:keychain:0',
      'name': 'Móc khóa tự thiết kế (1 charm)',
      'price': 81000,
      'quantity': 1,
      'design': {
        'kind': 'keychain',
        'pieces': [0],
        'charms': ['Tim yêu']
      },
    });
    cart.add({'id': 3, 'name': 'Daisy', 'price': 89000, 'stock': 5});
    expect(cart.payload, [
      {
        'design': {
          'kind': 'bracelet',
          'charm_ids': [11, 15]
        },
        'quantity': 2
      },
      {
        'design': {
          'kind': 'keychain',
          'pieces': [0]
        },
        'quantity': 1
      },
      {'product_id': 3, 'quantity': 1},
    ]);
  });
  testWidgets(
      'product details list customer reviews and invite buyers to review',
      (tester) async {
    await screen(tester, '/products/1', const ProductPage());
    expect(find.text('Charm rất xinh'), findsOneWidget);
    expect(find.text('2 đánh giá'), findsOneWidget);
    expect(find.text('Viết đánh giá'), findsOneWidget);
    await closeScreen(tester);
  });
  testWidgets(
      'checkout validates delivery, applies voucher and submits only once while busy',
      (tester) async {
    cart.items.add({
      'id': 1,
      'name': 'Daisy Dream',
      'price': 89000,
      'stock': 5,
      'quantity': 2
    });
    await screen(tester, '/checkout', const CheckoutPage());
    await tester.ensureVisible(find.text('Đặt hàng COD'));
    await tester.tap(find.text('Đặt hàng COD'));
    await tester.pump();
    expect(api.calls, 0);
    expect(find.text('Vui lòng nhập đầy đủ thông tin.'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextFormField, 'Địa chỉ đầy đủ'),
        '12 Đường kiểm thử');
    await tester.enterText(
        find.widgetWithText(TextField, 'Nhập mã giảm giá'), 'WELCOME10');
    await tester.tap(find.text('Áp dụng'));
    await tester.pumpAndSettle();
    expect(find.text('Bỏ mã WELCOME10'), findsOneWidget);
    await tester.ensureVisible(find.text('Đặt hàng COD'));
    await tester.tap(find.text('Đặt hàng COD'));
    await tester.pump();
    await tester.tap(find.text('Đang tạo đơn...'));
    await tester.pump();
    expect(api.calls, 1);
    expect(api.submitted!['expected_total'], 160200);
    expect(api.submitted!['items'], [
      {'product_id': 1, 'quantity': 2}
    ]);
    api.created.complete({'id': 1, 'order_code': 'CHTEST'});
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text('Đơn đã lưu'), findsOneWidget);
    expect(cart.items, isEmpty);
    await closeScreen(tester);
  });
  testWidgets('checking an unpaid QR order never displays payment success',
      (tester) async {
    await screen(tester, '/payment/1', const PaymentPage());
    await tester.tap(find.text('Kiểm tra thanh toán'));
    await tester.pumpAndSettle();
    expect(api.syncs, 1);
    expect(find.text('Đang chờ thanh toán'), findsOneWidget);
    expect(find.text('Thanh toán thành công'), findsNothing);
    await closeScreen(tester);
  });
  testWidgets('order cancellation stays above Android system navigation',
      (tester) async {
    await screen(tester, '/order-check/1', const OrderDetailPage());
    tester.view.physicalSize = const Size(390, 844);
    tester.view.viewPadding = const FakeViewPadding(bottom: 44);
    addTearDown(tester.view.resetViewPadding);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Hủy đơn hàng'), 300,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    final button =
        tester.getRect(find.widgetWithText(OutlinedButton, 'Hủy đơn hàng'));
    expect(button.bottom, lessThanOrEqualTo(800));
    await closeScreen(tester);
  });
  testWidgets('checkout shows the shipping fee and how much more ships free',
      (tester) async {
    api.quoteExtra = {
      'shipping_fee': 30000,
      'free_shipping_from': 300000,
      'total_amount': 208000
    };
    cart.items.add({
      'id': 1,
      'name': 'Daisy Dream',
      'price': 89000,
      'stock': 5,
      'quantity': 2
    });
    await screen(tester, '/checkout', const CheckoutPage());
    expect(find.text(money(30000)), findsOneWidget);
    expect(find.text('Mua thêm ${money(122000)} để được miễn phí vận chuyển.'),
        findsOneWidget);
    await tester.enterText(find.widgetWithText(TextFormField, 'Địa chỉ đầy đủ'),
        '12 Đường kiểm thử');
    await tester.ensureVisible(find.text('Đặt hàng COD'));
    await tester.tap(find.text('Đặt hàng COD'));
    await tester.pump();
    expect(api.submitted!['expected_total'], 208000);
    api.created.complete({'id': 1, 'order_code': 'CHTEST'});
    await closeScreen(tester);
  });
  testWidgets('buying a completed order again refills the cart',
      (tester) async {
    api.orderStatus = 'completed';
    api.orderItems = [
      {
        'product_id': 1,
        'name': 'Daisy Dream',
        'quantity': 2,
        'unit_price': 89000
      },
      {
        'product_id': null,
        'name': 'Vòng tay tự thiết kế (1 charm)',
        'quantity': 1,
        'unit_price': 101000,
        'design': {
          'kind': 'bracelet',
          'pieces': [0],
          'charms': ['Tim yêu']
        }
      },
    ];
    await screen(tester, '/order-check/1', const OrderDetailPage());
    await tester.scrollUntilVisible(find.text('Mua lại'), 300,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Mua lại'));
    await tester.pumpAndSettle();
    expect(find.text('Giỏ hàng'), findsOneWidget);
    expect(cart.items.map((item) => [item['id'], item['quantity']]), [
      [1, 2],
      ['design:bracelet:0', 1]
    ]);
    await closeScreen(tester);
  });
}
