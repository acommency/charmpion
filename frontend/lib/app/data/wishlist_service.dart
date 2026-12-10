import 'package:get/get.dart';
import 'api_service.dart';

/// Keeps the signed-in customer's favourite product ids so every product
/// card can show its heart without asking the server again.
class WishlistService extends GetxService {
  final ids = <int>{}.obs;
  Object? _accountId;

  ApiService get _api => Get.find<ApiService>();

  @override
  void onInit() {
    super.onInit();
    ever(_api.user, (Map<String, dynamic>? user) => _onAccount(user));
    _onAccount(_api.user.value);
  }

  Future<void> _onAccount(Map<String, dynamic>? user) async {
    final id = user?['id'];
    if (id == _accountId) return;
    _accountId = id;
    ids.clear();
    if (id != null) await refresh();
  }

  Future<List<Map<String, dynamic>>> refresh() async {
    final products = await _api.wishlist();
    ids
      ..clear()
      ..addAll(products.map((p) => int.parse('${p['id']}')));
    return products;
  }

  bool contains(Object? id) => ids.contains(int.tryParse('$id'));

  /// Returns the new state, or null when the customer declined to sign in.
  Future<bool?> toggle(Object? productId) async {
    final id = int.parse('$productId');
    if (!await _api.requireLogin()) return null;
    if (ids.contains(id)) {
      ids.remove(id);
      try {
        await _api.removeWishlist(id);
      } catch (_) {
        ids.add(id);
        rethrow;
      }
      return false;
    }
    ids.add(id);
    try {
      await _api.addWishlist(id);
    } catch (_) {
      ids.remove(id);
      rethrow;
    }
    return true;
  }
}
