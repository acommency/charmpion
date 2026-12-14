import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../app/data/api_service.dart';
import '../../app/theme/charmpion_theme.dart';
import 'admin_images.dart';
import 'admin_ui.dart';

ApiService get _api => Get.find<ApiService>();

void _toast(String text) =>
    Get.snackbar('Quản trị', text, snackPosition: SnackPosition.BOTTOM);

InputDecoration _field(String label, {String? hint}) => InputDecoration(
    labelText: label,
    hintText: hint,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)));

/// A simple list screen that reloads after every change.
class _AdminListPage extends StatefulWidget {
  const _AdminListPage(
      {required this.title,
      required this.resource,
      required this.empty,
      required this.tile,
      this.onCreate,
      this.searchable = false});
  final String title, resource, empty;
  final Widget Function(Map<String, dynamic> row, VoidCallback reload) tile;
  final Future<bool> Function(BuildContext context)? onCreate;
  final bool searchable;
  @override
  State<_AdminListPage> createState() => _AdminListPageState();
}

class _AdminListPageState extends State<_AdminListPage> {
  int page = 1;
  String search = '';
  late Future<Map<String, dynamic>> future = load();

  Future<Map<String, dynamic>> load() =>
      _api.adminList(widget.resource, page: page, search: search);

  Future<void> reload() async {
    final next = load();
    setState(() {
      future = next;
    });
    await next.then<void>((_) {}, onError: (Object _, StackTrace __) {});
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        floatingActionButton: widget.onCreate == null
            ? null
            : FloatingActionButton.extended(
                onPressed: () async {
                  if (await widget.onCreate!(context)) await reload();
                },
                icon: const Icon(Icons.add),
                label: const Text('Thêm mới')),
        body: Column(children: [
          if (widget.searchable)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: TextField(
                textInputAction: TextInputAction.search,
                decoration: _field('Tìm theo tên, email, số điện thoại')
                    .copyWith(prefixIcon: const Icon(Icons.search)),
                onSubmitted: (value) {
                  search = value.trim();
                  page = 1;
                  reload();
                },
              ),
            ),
          Expanded(
            child: AdminPagedList(
              future: future,
              page: page,
              onPage: (value) {
                page = value;
                reload();
              },
              onRefresh: reload,
              empty: widget.empty,
              itemBuilder: (row) => widget.tile(row, reload),
            ),
          ),
        ]),
      );
}

Future<bool> _form(
    BuildContext context,
    String title,
    List<Widget> Function(StateSetter setState) fields,
    Future<void> Function() save) async {
  final key = GlobalKey<FormState>();
  String? error;
  bool busy = false;
  final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
          builder: (context, setState) => AlertDialog(
                title: Text(title),
                content: SizedBox(
                  width: 420,
                  child: Form(
                    key: key,
                    child: SingleChildScrollView(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        for (final field in fields(setState))
                          Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: field),
                        if (error != null)
                          Text(error!,
                              style: const TextStyle(
                                  color: CharmpionPalette.cherry)),
                      ]),
                    ),
                  ),
                ),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Hủy')),
                  FilledButton(
                      onPressed: busy
                          ? null
                          : () async {
                              if (!key.currentState!.validate()) return;
                              setState(() {
                                busy = true;
                                error = null;
                              });
                              try {
                                await save();
                                if (context.mounted) {
                                  Navigator.pop(context, true);
                                }
                              } catch (e) {
                                setState(() {
                                  busy = false;
                                  error = adminError(e);
                                });
                              }
                            },
                      child: Text(busy ? 'Đang lưu...' : 'Lưu')),
                ],
              )));
  return saved == true;
}

String? _required(String? value) =>
    (value ?? '').trim().length < 2 ? 'Vui lòng nhập ít nhất 2 ký tự.' : null;
String? _number(String? value, {bool optional = false}) {
  if (optional && (value ?? '').trim().isEmpty) return null;
  return int.tryParse((value ?? '').trim()) == null
      ? 'Vui lòng nhập số nguyên.'
      : null;
}

// Shipping fee ----------------------------------------------------------

/// Opens the shipping fee settings. A fee of 0 means free shipping for all
/// orders; the threshold waives the fee from that goods total (before vouchers).
Future<void> editShippingSettings(BuildContext context) async {
  Map<String, dynamic> current;
  try {
    current = await _api.shippingSettings();
  } catch (e) {
    _toast(adminError(e));
    return;
  }
  if (!context.mounted) return;
  final fee = TextEditingController(text: '${current['fee'] ?? 0}');
  final freeFrom = TextEditingController(text: '${current['free_from'] ?? ''}');
  final saved = await _form(
      context,
      'Phí vận chuyển',
      (setState) => [
            const Text(
                'Áp dụng cho đơn đặt từ bây giờ. Đơn đã đặt giữ nguyên phí cũ.'),
            TextFormField(
                controller: fee,
                keyboardType: TextInputType.number,
                validator: (v) {
                  final n = int.tryParse(v?.trim() ?? '');
                  return n == null || n < 0 || n > 10000000
                      ? 'Nhập số tiền từ 0 đến 10.000.000.'
                      : null;
                },
                decoration: _field('Phí mỗi đơn (₫)', hint: '0 = miễn phí')),
            TextFormField(
                controller: freeFrom,
                keyboardType: TextInputType.number,
                validator: (v) => _number(v, optional: true),
                decoration: _field('Miễn phí cho đơn từ (₫)',
                    hint: 'Để trống nếu không áp dụng')),
          ],
      () => _api.saveShippingSettings(
          int.parse(fee.text.trim()),
          freeFrom.text.trim().isEmpty
              ? null
              : int.parse(freeFrom.text.trim())));
  if (saved) _toast('Đã lưu phí vận chuyển.');
}

// Categories ------------------------------------------------------------

class AdminCategoriesPage extends StatelessWidget {
  const AdminCategoriesPage({super.key});

  static Future<bool> edit(BuildContext context,
      [Map<String, dynamic>? row]) async {
    final name = TextEditingController(text: '${row?['name'] ?? ''}');
    final slug = TextEditingController(text: '${row?['slug'] ?? ''}');
    final order = TextEditingController(text: '${row?['sort_order'] ?? 0}');
    var active = row?['is_active'] != false;
    return _form(
        context,
        row == null ? 'Thêm danh mục' : 'Sửa danh mục',
        (setState) => [
              TextFormField(
                  controller: name,
                  validator: _required,
                  decoration: _field('Tên danh mục')),
              TextFormField(
                  controller: slug,
                  decoration:
                      _field('Slug (để trống sẽ tự tạo)', hint: 'vong-tay')),
              TextFormField(
                  controller: order,
                  keyboardType: TextInputType.number,
                  validator: _number,
                  decoration: _field('Thứ tự hiển thị')),
              SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Đang hiển thị'),
                  value: active,
                  onChanged: (value) => setState(() => active = value)),
            ],
        () => _api.adminSave(
            'categories',
            {
              'name': name.text.trim(),
              if (slug.text.trim().isNotEmpty) 'slug': slug.text.trim(),
              'sort_order': int.parse(order.text.trim()),
              'is_active': active,
            },
            id: row?['id'] as int?));
  }

  @override
  Widget build(BuildContext context) => _AdminListPage(
        title: 'Danh mục',
        resource: 'categories',
        empty: 'Chưa có danh mục nào.',
        onCreate: (context) => edit(context),
        tile: (row, reload) => Card(
          child: ListTile(
            title: Text('${row['name']}'),
            subtitle: Text(
                '${row['slug']} · ${row['product_count']} sản phẩm · thứ tự ${row['sort_order']}'),
            trailing: row['is_active'] == true
                ? const Icon(Icons.visibility_outlined)
                : const Icon(Icons.visibility_off_outlined,
                    color: CharmpionPalette.mutedInk),
            onTap: () async {
              if (await edit(context, row)) reload();
            },
          ),
        ),
      );
}

// Banners ---------------------------------------------------------------

class AdminBannersPage extends StatelessWidget {
  const AdminBannersPage({super.key});

  /// Reads a banner link such as `category:vong-tay` as plain words.
  static String describe(Object? target) {
    final value = '${target ?? ''}';
    if (value.isEmpty) return 'Không liên kết';
    if (value == 'studio') return 'Mở Charm Studio';
    if (value == 'vouchers') return 'Mở trang voucher';
    if (value.startsWith('category:')) {
      return 'Danh mục ${value.substring(9)}';
    }
    if (value.startsWith('product:')) return 'Sản phẩm #${value.substring(8)}';
    return value;
  }

  static Future<bool> edit(BuildContext context,
      [Map<String, dynamic>? row]) async {
    List<Map<String, dynamic>> categories;
    List<Map<String, dynamic>> products;
    try {
      final loaded = await Future.wait([_api.categories(), _api.products()]);
      categories = List<Map<String, dynamic>>.from(loaded[0]);
      products = List<Map<String, dynamic>>.from(loaded[1]);
    } catch (e) {
      _toast(adminError(e));
      return false;
    }
    if (!context.mounted) return false;
    final title = TextEditingController(text: '${row?['title'] ?? ''}');
    final image = TextEditingController(text: '${row?['image_url'] ?? ''}');
    final order = TextEditingController(text: '${row?['sort_order'] ?? 0}');
    var active = row?['is_active'] != false;
    final current = '${row?['target_url'] ?? ''}';
    var kind = current.startsWith('category:')
        ? 'category'
        : current.startsWith('product:')
            ? 'product'
            : current;
    String? category =
        current.startsWith('category:') ? current.substring(9) : null;
    String? product =
        current.startsWith('product:') ? current.substring(8) : null;
    String target() => switch (kind) {
          'category' => 'category:$category',
          'product' => 'product:$product',
          _ => kind,
        };
    return _form(
        context,
        row == null ? 'Thêm banner' : 'Sửa banner',
        (setState) => [
              TextFormField(
                  controller: title, decoration: _field('Tiêu đề trên banner')),
              AdminImageField(
                  controller: image,
                  label: 'Ảnh banner (ngang, tỉ lệ khoảng 3:1)',
                  required: true,
                  aspectRatio: 3),
              DropdownButtonFormField<String>(
                  initialValue: kind,
                  isExpanded: true,
                  decoration: _field('Khi khách bấm vào banner'),
                  items: const [
                    DropdownMenuItem(value: '', child: Text('Không liên kết')),
                    DropdownMenuItem(
                        value: 'studio', child: Text('Mở Charm Studio')),
                    DropdownMenuItem(
                        value: 'vouchers', child: Text('Mở trang voucher')),
                    DropdownMenuItem(
                        value: 'category', child: Text('Mở một danh mục')),
                    DropdownMenuItem(
                        value: 'product', child: Text('Mở một sản phẩm')),
                  ],
                  onChanged: (value) => setState(() => kind = value ?? '')),
              if (kind == 'category')
                DropdownButtonFormField<String>(
                    initialValue: category,
                    isExpanded: true,
                    decoration: _field('Danh mục'),
                    validator: (value) =>
                        value == null ? 'Hãy chọn danh mục.' : null,
                    items: [
                      if (category != null &&
                          !categories.any((c) => c['slug'] == category))
                        DropdownMenuItem(
                            value: category,
                            child: Text('$category (đang ẩn)')),
                      for (final c in categories)
                        DropdownMenuItem(
                            value: '${c['slug']}', child: Text('${c['name']}')),
                    ],
                    onChanged: (value) => setState(() => category = value)),
              if (kind == 'product')
                DropdownButtonFormField<String>(
                    initialValue: product,
                    isExpanded: true,
                    decoration: _field('Sản phẩm'),
                    validator: (value) =>
                        value == null ? 'Hãy chọn sản phẩm.' : null,
                    items: [
                      if (product != null &&
                          !products.any((p) => '${p['id']}' == product))
                        DropdownMenuItem(
                            value: product,
                            child: Text('Sản phẩm #$product (đang ẩn)')),
                      for (final p in products)
                        DropdownMenuItem(
                            value: '${p['id']}',
                            child: Text('${p['name']}',
                                overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: (value) => setState(() => product = value)),
              TextFormField(
                  controller: order,
                  keyboardType: TextInputType.number,
                  validator: _number,
                  decoration: _field('Thứ tự hiển thị')),
              SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Đang hiển thị'),
                  value: active,
                  onChanged: (value) => setState(() => active = value)),
            ],
        () => _api.adminSave(
            'banners',
            {
              'title': title.text.trim(),
              'image_url': image.text.trim(),
              'target_url': target(),
              'sort_order': int.parse(order.text.trim()),
              'is_active': active,
            },
            id: row?['id'] as int?));
  }

  @override
  Widget build(BuildContext context) => _AdminListPage(
        title: 'Banner trang chủ',
        resource: 'banners',
        empty: 'Chưa có banner. Trang chủ sẽ dùng banner mặc định.',
        onCreate: (context) => edit(context),
        tile: (row, reload) => Card(
          clipBehavior: Clip.antiAlias,
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            AspectRatio(
                aspectRatio: 3, child: AdminImage('${row['image_url']}')),
            ListTile(
              title: Text('${row['title'] ?? '(Không tiêu đề)'}'),
              subtitle: Text(
                  '${describe(row['target_url'])} · ${row['is_active'] == true ? 'Đang hiển thị' : 'Đang ẩn'}'),
              trailing: IconButton(
                  tooltip: 'Xóa banner',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    final ok = await Get.dialog<bool>(AlertDialog(
                      title: const Text('Xóa banner?'),
                      actions: [
                        TextButton(
                            onPressed: () => Get.back(result: false),
                            child: const Text('Giữ lại')),
                        FilledButton(
                            onPressed: () => Get.back(result: true),
                            child: const Text('Xóa')),
                      ],
                    ));
                    if (ok != true) return;
                    try {
                      await _api.adminDelete('banners', row['id'] as int);
                      reload();
                    } catch (e) {
                      _toast(adminError(e));
                    }
                  }),
              onTap: () async {
                if (await edit(context, row)) reload();
              },
            ),
          ]),
        ),
      );
}

// Vouchers --------------------------------------------------------------

class AdminCouponsPage extends StatelessWidget {
  const AdminCouponsPage({super.key});

  static Future<bool> edit(BuildContext context,
      [Map<String, dynamic>? row]) async {
    final code = TextEditingController(text: '${row?['code'] ?? ''}');
    final value =
        TextEditingController(text: '${row?['discount_value'] ?? ''}');
    final minimum = TextEditingController(text: '${row?['min_order'] ?? 0}');
    final cap = TextEditingController(text: '${row?['max_discount'] ?? ''}');
    final uses = TextEditingController(text: '${row?['max_uses'] ?? ''}');
    var type = '${row?['discount_type'] ?? 'percent'}';
    var active = row?['is_active'] != false;
    DateTime? expires = DateTime.tryParse('${row?['expires_at']}')?.toLocal();
    int? optional(TextEditingController c) =>
        c.text.trim().isEmpty ? null : int.parse(c.text.trim());
    return _form(
        context,
        row == null ? 'Tạo voucher' : 'Sửa voucher',
        (setState) => [
              TextFormField(
                  controller: code,
                  textCapitalization: TextCapitalization.characters,
                  validator: (v) =>
                      RegExp(r'^[A-Za-z0-9_-]{3,50}$').hasMatch(v?.trim() ?? '')
                          ? null
                          : 'Mã gồm 3–50 chữ, số, - hoặc _.',
                  decoration: _field('Mã voucher')),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'percent', label: Text('Giảm %')),
                  ButtonSegment(value: 'amount', label: Text('Giảm tiền')),
                ],
                selected: {type},
                onSelectionChanged: (value) =>
                    setState(() => type = value.first),
              ),
              TextFormField(
                  controller: value,
                  keyboardType: TextInputType.number,
                  validator: (v) {
                    final n = int.tryParse(v?.trim() ?? '');
                    if (n == null || n <= 0) return 'Nhập số lớn hơn 0.';
                    if (type == 'percent' && n > 100) return 'Tối đa 100%.';
                    return null;
                  },
                  decoration: _field(type == 'percent'
                      ? 'Phần trăm giảm'
                      : 'Số tiền giảm (₫)')),
              TextFormField(
                  controller: minimum,
                  keyboardType: TextInputType.number,
                  validator: _number,
                  decoration: _field('Đơn tối thiểu (₫)')),
              if (type == 'percent')
                TextFormField(
                    controller: cap,
                    keyboardType: TextInputType.number,
                    validator: (v) => _number(v, optional: true),
                    decoration:
                        _field('Giảm tối đa (₫, để trống = không giới hạn)')),
              TextFormField(
                  controller: uses,
                  keyboardType: TextInputType.number,
                  validator: (v) => _number(v, optional: true),
                  decoration:
                      _field('Tổng lượt dùng (để trống = không giới hạn)')),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(expires == null
                    ? 'Không hết hạn'
                    : 'Hết hạn: ${adminDate(expires!.toIso8601String())}'),
                trailing: Wrap(children: [
                  if (expires != null)
                    IconButton(
                        tooltip: 'Bỏ hạn dùng',
                        onPressed: () => setState(() => expires = null),
                        icon: const Icon(Icons.close)),
                  IconButton(
                      tooltip: 'Chọn ngày hết hạn',
                      icon: const Icon(Icons.event),
                      onPressed: () async {
                        final now = DateTime.now();
                        final picked = await showDatePicker(
                            context: context,
                            firstDate: now,
                            lastDate: DateTime(now.year + 5),
                            initialDate:
                                expires ?? now.add(const Duration(days: 30)));
                        if (picked != null) {
                          setState(() => expires = DateTime(
                              picked.year, picked.month, picked.day, 23, 59));
                        }
                      }),
                ]),
              ),
              SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Đang hoạt động'),
                  value: active,
                  onChanged: (v) => setState(() => active = v)),
            ],
        () => _api.adminSave(
            'coupons',
            {
              'code': code.text.trim().toUpperCase(),
              'discount_type': type,
              'discount_value': int.parse(value.text.trim()),
              'min_order': int.parse(minimum.text.trim()),
              'max_discount': type == 'percent' ? optional(cap) : null,
              'max_uses': optional(uses),
              'expires_at': expires?.toUtc().toIso8601String(),
              'is_active': active,
            },
            id: row?['id'] as int?));
  }

  @override
  Widget build(BuildContext context) => _AdminListPage(
        title: 'Voucher',
        resource: 'coupons',
        empty: 'Chưa có voucher nào.',
        onCreate: (context) => edit(context),
        tile: (row, reload) {
          final discount = row['discount_type'] == 'percent'
              ? '${row['discount_value']}%'
              : adminMoney(row['discount_value']);
          final expires = row['expires_at'] == null
              ? 'Không hết hạn'
              : 'HSD ${adminDate(row['expires_at'])}';
          return Card(
            child: ListTile(
              leading: Icon(Icons.local_offer_outlined,
                  color: row['is_active'] == true
                      ? CharmpionPalette.deepSea
                      : CharmpionPalette.mutedInk),
              title: Text('${row['code']} · Giảm $discount'),
              subtitle: Text(
                  'Đơn từ ${adminMoney(row['min_order'])} · Đã dùng ${row['used']}${row['max_uses'] == null ? '' : '/${row['max_uses']}'} · $expires'),
              trailing: Switch(
                  value: row['is_active'] == true,
                  onChanged: (value) async {
                    try {
                      await _api.adminSave('coupons', {'is_active': value},
                          id: row['id'] as int);
                      reload();
                    } catch (e) {
                      _toast(adminError(e));
                    }
                  }),
              onTap: () async {
                if (await edit(context, row)) reload();
              },
            ),
          );
        },
      );
}

// Customers -------------------------------------------------------------

class AdminUsersPage extends StatelessWidget {
  const AdminUsersPage({super.key});

  @override
  Widget build(BuildContext context) => _AdminListPage(
        title: 'Khách hàng',
        resource: 'users',
        empty: 'Không tìm thấy người dùng.',
        searchable: true,
        tile: (row, reload) {
          Future<void> update(Map<String, dynamic> data, String done) async {
            try {
              await _api.adminSave('users', data, id: row['id'] as int);
              _toast(done);
              reload();
            } catch (e) {
              _toast(adminError(e));
            }
          }

          final deleted = row['is_deleted'] == true;
          final locked = row['is_locked'] == true && !deleted;
          final isAdmin = row['role'] == 'admin';
          return Card(
            child: ListTile(
              leading: CircleAvatar(
                  backgroundColor:
                      locked ? CharmpionPalette.blush : CharmpionPalette.heaven,
                  child: Icon(deleted
                      ? Icons.person_off_outlined
                      : locked
                          ? Icons.lock_outline
                          : isAdmin
                              ? Icons.admin_panel_settings_outlined
                              : Icons.person_outline)),
              title: Text('${row['name']}${isAdmin ? ' · Quản trị' : ''}'),
              subtitle: Text(
                  '${deleted ? 'Khách đã tự xóa tài khoản' : row['email']}${row['phone'] == null ? '' : ' · ${row['phone']}'}\n${row['order_count']} đơn · đã chi ${adminMoney(row['total_spent'])}'),
              isThreeLine: true,
              trailing: deleted
                  ? const Text('Đã xóa')
                  : PopupMenuButton<String>(
                      onSelected: (action) => switch (action) {
                        'lock' =>
                          update({'is_locked': true}, 'Đã khóa tài khoản.'),
                        'unlock' =>
                          update({'is_locked': false}, 'Đã mở khóa tài khoản.'),
                        'admin' =>
                          update({'role': 'admin'}, 'Đã cấp quyền quản trị.'),
                        _ =>
                          update({'role': 'customer'}, 'Đã gỡ quyền quản trị.'),
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem(
                            value: locked ? 'unlock' : 'lock',
                            child: Text(locked ? 'Mở khóa' : 'Khóa tài khoản')),
                        PopupMenuItem(
                            value: isAdmin ? 'customer' : 'admin',
                            child: Text(isAdmin
                                ? 'Gỡ quyền quản trị'
                                : 'Cấp quyền quản trị')),
                      ],
                    ),
            ),
          );
        },
      );
}

// Reviews ---------------------------------------------------------------

class AdminReviewsPage extends StatelessWidget {
  const AdminReviewsPage({super.key});

  @override
  Widget build(BuildContext context) => _AdminListPage(
        title: 'Đánh giá',
        resource: 'reviews',
        empty: 'Chưa có đánh giá nào.',
        tile: (row, reload) => Card(
          child: ListTile(
            title: Text(
                '${row['product_name']} · ${'★' * (row['rating'] as int)}'),
            subtitle: Text(
                '${row['user_name']} · ${adminDate(row['created_at'])}${'${row['comment'] ?? ''}'.isEmpty ? '' : '\n${row['comment']}'}'),
            isThreeLine: '${row['comment'] ?? ''}'.isNotEmpty,
            trailing: IconButton(
              tooltip: 'Gỡ đánh giá',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                final ok = await Get.dialog<bool>(AlertDialog(
                  title: const Text('Gỡ đánh giá này?'),
                  content: const Text(
                      'Chỉ nên gỡ đánh giá vi phạm, spam hoặc chứa thông tin cá nhân.'),
                  actions: [
                    TextButton(
                        onPressed: () => Get.back(result: false),
                        child: const Text('Giữ lại')),
                    FilledButton(
                        onPressed: () => Get.back(result: true),
                        child: const Text('Gỡ')),
                  ],
                ));
                if (ok != true) return;
                try {
                  await _api.adminDelete('reviews', row['id'] as int);
                  reload();
                } catch (e) {
                  _toast(adminError(e));
                }
              },
            ),
          ),
        ),
      );
}
