import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:charmpion/app/data/api_service.dart';
import 'package:charmpion/app/data/wishlist_service.dart';
import 'package:charmpion/features/account/wishlist_page.dart';

class WishlistApi extends ApiService {
  List<Map<String, dynamic>> savedProducts = [];
  Object? failure;
  int refreshes = 0;

  @override
  // This fake uses in-memory data instead of network and secure storage.
  // ignore: must_call_super
  void onInit() {}

  @override
  Future<List<Map<String, dynamic>>> wishlist() async {
    refreshes++;
    if (failure != null) throw failure!;
    return savedProducts.map((p) => Map<String, dynamic>.from(p)).toList();
  }

  @override
  Future<bool> requireLogin() async => true;

  @override
  Future<void> removeWishlist(int productId) async {
    savedProducts.removeWhere((p) => p['id'] == productId);
  }
}

void main() {
  late WishlistApi api;
  setUp(() {
    Get.testMode = true;
    api = WishlistApi();
    Get.put<ApiService>(api);
    Get.put<WishlistService>(WishlistService());
  });
  tearDown(() => Get.reset());

  testWidgets('an empty wishlist shows its notice without a GetX error',
      (tester) async {
    await tester.pumpWidget(const GetMaterialApp(home: WishlistPage()));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.textContaining('Bạn chưa lưu sản phẩm nào.'), findsOneWidget);
    expect(api.refreshes, 1);
  });

  testWidgets('removing the final favourite updates to the empty notice',
      (tester) async {
    api.savedProducts = [
      {
        'id': 42,
        'name': 'Vòng tay thử nghiệm',
        'price': 25000,
        'stock': 1,
        'image_url': '',
      }
    ];
    await tester.pumpWidget(const GetMaterialApp(home: WishlistPage()));
    await tester.pumpAndSettle();
    expect(find.text('Vòng tay thử nghiệm'), findsOneWidget);

    await tester.tap(find.byTooltip('Bỏ yêu thích'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Vòng tay thử nghiệm'), findsNothing);
    expect(find.textContaining('Bạn chưa lưu sản phẩm nào.'), findsOneWidget);
    expect(api.savedProducts, isEmpty);
  });

  testWidgets('retrying a failed wishlist can recover to an empty list',
      (tester) async {
    api.failure = Exception('Lỗi kết nối thử nghiệm');
    await tester.pumpWidget(const GetMaterialApp(home: WishlistPage()));
    await tester.pumpAndSettle();
    expect(find.text('Lỗi kết nối thử nghiệm'), findsOneWidget);

    api.failure = null;
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.textContaining('Bạn chưa lưu sản phẩm nào.'), findsOneWidget);
    expect(api.refreshes, 2);
  });
}
