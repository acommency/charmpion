import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:charmpion/app/data/api_service.dart';
import 'package:charmpion/app/data/wishlist_service.dart';
import 'package:charmpion/features/account/wishlist_page.dart';

class WishlistApi extends ApiService {
  WishlistApi(this.saved) {
    user.value = {'id': 7, 'name': 'Khách thử', 'role': 'customer'};
  }
  final List<Map<String, dynamic>> saved;
  @override
  // This test double intentionally bypasses production network initialization.
  // ignore: must_call_super
  void onInit() {}
  @override
  Future<bool> hasSession() async => true;
  @override
  Future<List<Map<String, dynamic>>> wishlist() async => saved;
  @override
  Future<void> removeWishlist(int productId) async =>
      saved.removeWhere((p) => p['id'] == productId);
}

void main() {
  tearDown(Get.reset);

  Future<void> open(
      WidgetTester tester, List<Map<String, dynamic>> saved) async {
    Get.testMode = true;
    Get.put<ApiService>(WishlistApi(saved));
    Get.put(WishlistService());
    await tester.pumpWidget(const GetMaterialApp(home: WishlistPage()));
    await tester.pumpAndSettle();
  }

  testWidgets('an empty wishlist shows a hint instead of an error',
      (tester) async {
    await open(tester, []);
    expect(tester.takeException(), isNull);
    expect(find.textContaining('Bạn chưa lưu sản phẩm nào'), findsOneWidget);
  });

  testWidgets('un-hearting the last product leaves the hint', (tester) async {
    await open(tester, [
      {'id': 3, 'name': 'Vòng ngọc trai', 'price': 25000, 'stock': 4}
    ]);
    expect(find.text('Vòng ngọc trai'), findsOneWidget);
    await Get.find<WishlistService>().toggle(3);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Vòng ngọc trai'), findsNothing);
    expect(find.textContaining('Bạn chưa lưu sản phẩm nào'), findsOneWidget);
  });
}
