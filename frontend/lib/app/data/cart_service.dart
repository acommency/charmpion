import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

class CartService extends GetxService {
  final items = <Map<String, dynamic>>[].obs;
  late final _storage = GetStorage();
  @override
  void onInit() {
    super.onInit();
    final saved = _storage.read<List>('shopping_cart') ?? [];
    items.assignAll(
        saved.whereType<Map>().map((item) => Map<String, dynamic>.from(item)));
    ever(items, (_) => _storage.write('shopping_cart', items.toList()));
  }

  void add(Map<String, dynamic> product, {int quantity = 1}) {
    final index =
        items.indexWhere((item) => '${item['id']}' == '${product['id']}');
    final next = quantity +
        (index < 0 ? 0 : (items[index]['quantity'] as num?)?.toInt() ?? 1);
    final stock = (product['stock'] as num?)?.toInt() ?? 0;
    if (next > stock || next > 99) {
      throw Exception('Sản phẩm không đủ hàng cho số lượng này.');
    }
    if (index < 0) {
      items.add({...product, 'quantity': quantity});
    } else {
      items[index] = {...product, 'quantity': next};
    }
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
      .map((item) => {
            'product_id': int.parse('${item['id']}'),
            'quantity': item['quantity'] ?? 1
          })
      .toList();
  void clear() => items.clear();
}
