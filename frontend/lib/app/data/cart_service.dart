import 'dart:async';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'api_service.dart';

class CartService extends GetxService {
  final items = <Map<String, dynamic>>[].obs;
  late final _storage = GetStorage();
  Object? _accountId;
  bool _applyingServerCart = false;

  ApiService? get _api =>
      Get.isRegistered<ApiService>() ? Get.find<ApiService>() : null;

  @override
  void onInit() {
    super.onInit();
    final saved = _storage.read<List>('shopping_cart') ?? [];
    items.assignAll(
        saved.whereType<Map>().map((item) => Map<String, dynamic>.from(item)));
    ever(items, (_) => _storage.write('shopping_cart', items.toList()));
    debounce(items, (_) => _push(), time: const Duration(milliseconds: 700));
    final api = _api;
    if (api != null) {
      ever(api.user, _onAccountChanged);
      _onAccountChanged(api.user.value);
    }
  }

  /// When someone signs in, merge this device's cart with the one saved on
  /// their account; when they sign out, the cart stays with the account.
  Future<void> _onAccountChanged(Map<String, dynamic>? user) async {
    final id = user?['id'];
    if (id == _accountId) return;
    final previous = _accountId;
    final signedOut = id == null && previous != null;
    _accountId = id;
    if (signedOut) {
      // Charm Studio designs are not stored on the account, so keep them on
      // this device for that account only.
      _storage.write('cart_designs_$previous',
          items.where((item) => item['design'] is Map).toList());
      _applyingServerCart = true;
      items.clear();
      _applyingServerCart = false;
      return;
    }
    if (id == null) return;
    final kept = _storage.read<List>('cart_designs_$id') ?? [];
    for (final design in kept.whereType<Map>()) {
      if (!items.any((item) => item['id'] == design['id'])) {
        items.add(Map<String, dynamic>.from(design));
      }
    }
    _storage.remove('cart_designs_$id');
    final api = _api!;
    try {
      final saved = await api.cart();
      final merged = <String, Map<String, dynamic>>{
        for (final item in saved) '${item['id']}': item
      };
      for (final item in items) {
        final key = '${item['id']}';
        final server = merged[key];
        final local = (item['quantity'] as num?)?.toInt() ?? 1;
        final remote = (server?['quantity'] as num?)?.toInt() ?? 0;
        merged[key] = {
          ...item,
          ...?server,
          'quantity': local > remote ? local : remote
        };
      }
      _applyingServerCart = true;
      items.assignAll(merged.values);
      _applyingServerCart = false;
      await api.saveCart(_serverPayload);
    } catch (_) {
      _applyingServerCart = false;
      // Offline: keep the local cart; the next change retries the upload.
    }
  }

  Future<void> _push() async {
    if (_applyingServerCart || _accountId == null) return;
    try {
      await _api?.saveCart(_serverPayload);
    } catch (_) {
      // The local copy stays authoritative until the next successful sync.
    }
  }

  void add(Map<String, dynamic> product, {int quantity = 1}) {
    final index =
        items.indexWhere((item) => '${item['id']}' == '${product['id']}');
    final next = quantity +
        (index < 0 ? 0 : (items[index]['quantity'] as num?)?.toInt() ?? 1);
    final stock = (product['stock'] as num?)?.toInt();
    if ((stock != null && next > stock) || next > 99) {
      throw Exception('Sản phẩm không đủ hàng cho số lượng này.');
    }
    final entry = {
      for (final key in const [
        'id',
        'name',
        'slug',
        'price',
        'image_url',
        'stock',
        'category'
      ])
        if (product.containsKey(key)) key: product[key]
    };
    if (index < 0) {
      items.add({...entry, 'quantity': quantity});
    } else {
      items[index] = {...entry, 'quantity': next};
    }
  }

  /// The cart line id of a design. The same charms on another string are a
  /// different line.
  static String designKey(String kind, List<int> charmIds,
          {bool legacy = false, int? baseId}) =>
      legacy
          ? 'design:$kind:${charmIds.join('-')}'
          : 'design:$kind${baseId == null ? '' : ':b$baseId'}:c${charmIds.join('-')}';

  /// Adds a Charm Studio design. The server prices it again at checkout.
  /// [legacy] designs (from older orders) list positions in the original
  /// charm catalogue instead of charm ids.
  void addDesign(
      {required String kind,
      required String name,
      required List<int> charmIds,
      required List<String> charms,
      required int price,
      String? imageUrl,
      int? baseId,
      bool legacy = false}) {
    final key = designKey(kind, charmIds, legacy: legacy, baseId: baseId);
    final index = items.indexWhere((item) => item['id'] == key);
    if (index >= 0) {
      quantity(index, ((items[index]['quantity'] as num?)?.toInt() ?? 1) + 1);
      return;
    }
    items.add({
      'id': key,
      'name': name,
      'price': price,
      'stock': 20,
      'quantity': 1,
      if (imageUrl != null) 'image_url': imageUrl,
      'design': {
        'kind': kind,
        if (baseId != null && !legacy) 'base_id': baseId,
        legacy ? 'pieces' : 'charm_ids': charmIds,
        'charms': charms
      },
    });
  }

  void quantity(int index, int value) {
    if (value <= 0) {
      items.removeAt(index);
      return;
    }
    final stock = (items[index]['stock'] as num?)?.toInt() ?? 99;
    if (value > stock || value > 99) return;
    items[index] = {...items[index], 'quantity': value};
  }

  List<Map<String, dynamic>> get payload => items
      .map((item) => item['design'] is Map
          ? {
              'design': {
                'kind': item['design']['kind'],
                if (item['design']['base_id'] != null)
                  'base_id': item['design']['base_id'],
                if (item['design']['charm_ids'] != null)
                  'charm_ids': item['design']['charm_ids']
                else
                  'pieces': item['design']['pieces']
              },
              'quantity': item['quantity'] ?? 1
            }
          : {
              'product_id': int.parse('${item['id']}'),
              'quantity': item['quantity'] ?? 1
            })
      .toList();

  /// Only catalog products are stored on the account; designs stay on device.
  List<Map<String, dynamic>> get _serverPayload =>
      payload.where((item) => item.containsKey('product_id')).toList();
  void clear() => items.clear();
}
