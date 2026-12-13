import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import '../../app/data/api_service.dart';
import '../../app/theme/charmpion_theme.dart';
import 'admin_images.dart';
import 'admin_ui.dart';
import 'import/admin_import_page.dart';
import 'import/import_columns.dart';

class AdminProductsPage extends StatefulWidget {
  const AdminProductsPage({super.key});

  @override
  State<AdminProductsPage> createState() => _AdminProductsPageState();
}

class _AdminProductsPageState extends State<AdminProductsPage> {
  final api = Get.find<ApiService>();
  final search = TextEditingController();
  late Future<Map<String, dynamic>> products;
  int page = 1;
  String query = '';

  @override
  void initState() {
    super.initState();
    products = api.adminProducts(page, query);
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> _load(int newPage) async {
    final request = api.adminProducts(newPage, query);
    setState(() {
      page = newPage;
      products = request;
    });
    await request.then<void>((_) {}, onError: (Object _, StackTrace __) {});
  }

  void _search() {
    query = search.text.trim();
    _load(1);
  }

  Future<void> _importFile() async {
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => const AdminImportPage(kind: ImportKind.products)));
    if (mounted) _load(1);
  }

  Future<void> _edit([Map<String, dynamic>? product]) async {
    final changed = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => AdminProductEditor(product: product),
    ));
    if (changed == true && mounted) _load(product == null ? 1 : page);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Sản phẩm'), actions: [
          TextButton.icon(
              onPressed: _importFile,
              icon: const Icon(Icons.upload_file),
              label: const Text('Nhập / xuất')),
        ]),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _edit(),
          icon: const Icon(Icons.add),
          label: const Text('Thêm sản phẩm'),
        ),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              controller: search,
              maxLength: 100,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _search(),
              decoration: InputDecoration(
                labelText: 'Tên sản phẩm hoặc danh mục',
                counterText: '',
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  tooltip: 'Tìm sản phẩm',
                  onPressed: _search,
                  icon: const Icon(Icons.search),
                ),
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 66),
              child: AdminPagedList(
                future: products,
                page: page,
                onPage: _load,
                onRefresh: () => _load(page),
                empty: query.isEmpty
                    ? 'Chưa có sản phẩm.'
                    : 'Không tìm thấy sản phẩm phù hợp.',
                itemBuilder: _productCard,
              ),
            ),
          ),
        ]),
      );

  Widget _productCard(Map<String, dynamic> product) {
    final active = product['is_active'] == 1 || product['is_active'] == true;
    final stock = product['stock'] as int?;
    final image = product['image_url'] as String?;
    return Card(
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        leading: SizedBox.square(
          dimension: 48,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: image == null || image.isEmpty
                ? _imageFallback()
                : CachedNetworkImage(
                    imageUrl: mediaUrl(image),
                    fit: BoxFit.cover,
                    placeholder: (_, __) => _imageFallback(),
                    errorWidget: (_, __, ___) => _imageFallback(),
                  ),
          ),
        ),
        title: Text(product['name'] as String),
        subtitle: Text(
            '${adminMoney(product['price'])} · ${active ? 'Đang bán' : 'Đã ẩn'}\n'
            '${product['category'] ?? 'Chưa phân loại'} · ${stock == null ? 'Còn hàng' : stock == 0 ? 'Hết hàng' : 'Tồn kho $stock'}'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _edit(product),
      ),
    );
  }

  Widget _imageFallback() => const ColoredBox(
        color: CharmpionPalette.haze,
        child:
            Icon(Icons.inventory_2_outlined, color: CharmpionPalette.deepSea),
      );
}

class AdminProductEditor extends StatefulWidget {
  const AdminProductEditor({super.key, this.product});
  final Map<String, dynamic>? product;

  @override
  State<AdminProductEditor> createState() => _AdminProductEditorState();
}

class _AdminProductEditorState extends State<AdminProductEditor> {
  final api = Get.find<ApiService>();
  final form = GlobalKey<FormState>();
  late final TextEditingController name, description, price, stock, image;
  late Future<List<Map<String, dynamic>>> categories;
  late bool active;
  late List<String> gallery;
  int? category;
  bool busy = false;
  String? error;
  bool get editing => widget.product != null;

  @override
  void initState() {
    super.initState();
    final product = widget.product;
    name = TextEditingController(text: product?['name'] as String?);
    description =
        TextEditingController(text: product?['description'] as String?);
    price = TextEditingController(text: product?['price']?.toString());
    stock = TextEditingController(
        text: product == null ? '0' : product['stock']?.toString() ?? '');
    image = TextEditingController(text: product?['image_url'] as String?);
    gallery = [for (final url in product?['images'] as List? ?? []) '$url'];
    category = product?['category_id'] as int?;
    active =
        !editing || product?['is_active'] == 1 || product?['is_active'] == true;
    categories = api.categories();
  }

  @override
  void dispose() {
    for (final controller in [name, description, price, stock, image]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (busy || !form.currentState!.validate()) return;
    final payload = <String, dynamic>{
      'name': name.text.trim(),
      'description': description.text.trim(),
      'price': int.parse(price.text),
      'stock': stock.text.trim().isEmpty ? null : int.parse(stock.text),
      'image_url': image.text.trim(),
      'category_id': category,
      'is_active': active,
      'images': gallery,
    };
    final original = widget.product;
    if (original != null) {
      if (listEquals(gallery,
          [for (final url in original['images'] as List? ?? []) '$url'])) {
        payload.remove('images');
      }
      final previous = {
        ...original,
        'description': original['description'] ?? '',
        'price': int.tryParse('${original['price']}'),
        'image_url': original['image_url'] ?? '',
        'is_active':
            original['is_active'] == 1 || original['is_active'] == true,
      };
      payload.removeWhere((key, value) => previous[key] == value);
      if (payload.isEmpty) {
        Navigator.pop(context);
        return;
      }
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await api.saveAdminProduct(payload, id: original?['id'] as int?);
      if (mounted) Navigator.pop(context, true);
    } catch (exception) {
      if (mounted) {
        setState(() {
          busy = false;
          error = adminError(exception);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(editing ? 'Sửa sản phẩm' : 'Thêm sản phẩm')),
        body: SafeArea(
          child: Form(
            key: form,
            child: ListView(padding: const EdgeInsets.all(18), children: [
              TextFormField(
                controller: name,
                maxLength: 180,
                decoration: _decoration('Tên sản phẩm'),
                validator: (value) => (value ?? '').trim().length < 2
                    ? 'Nhập ít nhất 2 ký tự.'
                    : null,
              ),
              const SizedBox(height: 10),
              FutureBuilder<List<Map<String, dynamic>>>(
                future: categories,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const LinearProgressIndicator();
                  }
                  if (!snapshot.hasData) {
                    return ListTile(
                      title: const Text('Không tải được danh mục'),
                      trailing: TextButton(
                          onPressed: () => setState(() {
                                categories = api.categories();
                              }),
                          child: const Text('Thử lại')),
                    );
                  }
                  final choices = snapshot.data!;
                  return DropdownButtonFormField<int>(
                    initialValue: category ?? 0,
                    isExpanded: true,
                    decoration: _decoration('Danh mục'),
                    items: [
                      const DropdownMenuItem(
                          value: 0, child: Text('Chưa phân loại')),
                      if (category != null &&
                          !choices.any((item) => item['id'] == category))
                        DropdownMenuItem(
                            value: category,
                            child: Text(
                                '${widget.product?['category'] ?? 'Danh mục đã ẩn'}')),
                      for (final item in choices)
                        DropdownMenuItem(
                            value: item['id'] as int,
                            child: Text(item['name'] as String)),
                    ],
                    onChanged: busy
                        ? null
                        : (value) => setState(
                            () => category = value == 0 ? null : value),
                  );
                },
              ),
              const SizedBox(height: 16),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                    child: _numberField(price, 'Giá (₫)', 1, 999999999999)),
                const SizedBox(width: 12),
                Expanded(
                    child: _numberField(stock, 'Tồn kho', 0, 2147483647,
                        optional: true)),
              ]),
              const SizedBox(height: 16),
              TextFormField(
                controller: description,
                minLines: 2,
                maxLines: 4,
                maxLength: 5000,
                decoration: _decoration('Mô tả'),
              ),
              const SizedBox(height: 10),
              AdminImageField(
                  controller: image, label: 'Ảnh chính', enabled: !busy),
              const SizedBox(height: 16),
              AdminGalleryField(
                images: gallery,
                enabled: !busy,
                onChanged: (images) => setState(() => gallery = images),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Hiển thị trong cửa hàng'),
                value: active,
                onChanged:
                    busy ? null : (value) => setState(() => active = value),
              ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(error!,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error)),
                ),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: busy ? null : _save,
                icon: const Icon(Icons.save_outlined),
                label: Text(busy ? 'Đang lưu…' : 'Lưu sản phẩm'),
              ),
            ]),
          ),
        ),
      );

  InputDecoration _decoration(String label) => InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        filled: true,
        fillColor: Colors.white,
      );

  Widget _numberField(
          TextEditingController controller, String label, int min, int max,
          {bool optional = false}) =>
      TextFormField(
        controller: controller,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: _decoration(label).copyWith(
            helperText:
                optional ? 'Để trống: còn hàng, không đếm số lượng' : null),
        validator: (value) {
          if (optional && (value ?? '').trim().isEmpty) return null;
          final number = int.tryParse(value ?? '');
          return number == null || number < min || number > max
              ? 'Nhập số hợp lệ.'
              : null;
        },
      );
}
