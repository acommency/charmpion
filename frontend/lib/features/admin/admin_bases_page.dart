import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';
import '../../app/data/api_service.dart';
import '../../app/theme/charmpion_theme.dart';
import '../builder/charm_builder_page.dart' show designKinds;
import '../builder/design_preview.dart';
import '../builder/studio_catalog.dart';
import 'admin_images.dart';
import 'admin_ui.dart';
import 'charm_cutout.dart';

String _kindTitle(String id) =>
    designKinds.firstWhereOrNull((kind) => kind.id == id)?.title ?? id;

/// The real strings, chains and cases customers put charms on.
class AdminBasesPage extends StatefulWidget {
  const AdminBasesPage({super.key});
  @override
  State<AdminBasesPage> createState() => _AdminBasesPageState();
}

class _AdminBasesPageState extends State<AdminBasesPage> {
  final api = Get.find<ApiService>();
  late Future<Map<String, dynamic>> bases = api.adminList('studio-bases');

  Future<void> _reload() async {
    final next = api.adminList('studio-bases');
    setState(() {
      bases = next;
    });
    await next.then<void>((_) {}, onError: (Object _, StackTrace __) {});
  }

  Future<void> _edit([StudioBase? base]) async {
    final changed = await Navigator.of(context).push<bool>(
        MaterialPageRoute(builder: (_) => AdminBaseEditor(base: base)));
    if (changed == true && mounted) await _reload();
  }

  Future<void> _toggle(StudioBase base, bool active) async {
    try {
      await api.adminSave('studio-bases', {'is_active': active}, id: base.id);
      await _reload();
    } catch (e) {
      Get.snackbar('Dây & phôi', adminError(e),
          snackPosition: SnackPosition.BOTTOM);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Dây & phôi')),
        floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _edit(),
            icon: const Icon(Icons.add_a_photo_outlined),
            label: const Text('Thêm dây')),
        body: FutureBuilder<Map<String, dynamic>>(
          future: bases,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (!snapshot.hasData) {
              return AdminNotice(
                  message: adminError(snapshot.error),
                  icon: Icons.error_outline,
                  retry: _reload);
            }
            final list = [
              for (final row in snapshot.data!['data'] as List)
                StudioBase.fromJson(row as Map)
            ];
            return RefreshIndicator(
              onRefresh: _reload,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                children: [
                  const Text(
                      'Chụp ảnh dây, vòng hay móc thật của shop. Khách chọn dây rồi gắn charm lên đúng ảnh này. Mẫu nào chưa có dây thì Charm Studio dùng hình vẽ minh họa như trước.',
                      style: TextStyle(color: CharmpionPalette.mutedInk)),
                  const SizedBox(height: 12),
                  if (list.isEmpty)
                    const AdminNotice(
                        message:
                            'Chưa có dây nào. Bấm "Thêm dây" để chụp dây đầu tiên.',
                        icon: Icons.gesture),
                  for (final base in list)
                    Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        leading: Opacity(
                          opacity: base.active ? 1 : .45,
                          child: SizedBox.square(
                            dimension: 56,
                            child: base.imageUrl == null
                                ? const Icon(Icons.gesture,
                                    color: CharmpionPalette.heaven)
                                : CachedNetworkImage(
                                    imageUrl: mediaUrl(base.imageUrl),
                                    fit: BoxFit.contain),
                          ),
                        ),
                        title: Text(
                            '${base.name}${base.active ? '' : ' · Đang ẩn'}'),
                        subtitle: Text([
                          _kindTitle(base.kind),
                          adminMoney(base.price),
                          'tối đa ${base.maxPieces} charm',
                          base.stock == null
                              ? 'không giới hạn'
                              : base.stock == 0
                                  ? 'hết hàng'
                                  : 'còn ${base.stock}',
                          if (base.path.length < 2) 'chưa đánh dấu dây',
                        ].join(' · ')),
                        trailing: Switch(
                            value: base.active,
                            onChanged: (value) => _toggle(base, value)),
                        onTap: () => _edit(base),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      );
}

class AdminBaseEditor extends StatefulWidget {
  const AdminBaseEditor({super.key, this.base});
  final StudioBase? base;
  @override
  State<AdminBaseEditor> createState() => _AdminBaseEditorState();
}

class _AdminBaseEditorState extends State<AdminBaseEditor> {
  final api = Get.find<ApiService>();
  final form = GlobalKey<FormState>();
  late String kind = widget.base?.kind ?? designKinds.first.id;
  late final name = TextEditingController(text: widget.base?.name);
  late final price =
      TextEditingController(text: widget.base?.price.toString() ?? '');
  late final stock =
      TextEditingController(text: widget.base?.stock?.toString() ?? '');
  late final order =
      TextEditingController(text: widget.base?.sortOrder.toString() ?? '0');
  late int maxPieces = widget.base?.maxPieces ?? 8;
  late String? imageUrl = widget.base?.imageUrl;
  late List<Offset> path = List.of(widget.base?.path ?? const []);
  late bool closed = widget.base?.closed ?? false;
  late bool spread = widget.base?.spread ?? false;
  late double charmSize = widget.base?.charmSize ?? .18;
  late bool active = widget.base?.active ?? true;
  bool marking = true, removeBackground = true, uploading = false, busy = false;
  int samples = 3;
  List<StudioCharm> sampleCharms = const [];
  String? note, error;

  @override
  void initState() {
    super.initState();
    _loadSamples();
  }

  @override
  void dispose() {
    for (final controller in [name, price, stock, order]) {
      controller.dispose();
    }
    super.dispose();
  }

  /// Charms from the shop, to try the string with.
  Future<void> _loadSamples() async {
    try {
      final catalog = StudioCatalog.fromJson(await api.studioCatalog());
      if (mounted) setState(() => sampleCharms = catalog.charms);
    } catch (_) {}
  }

  List<StudioCharm> get _tryCharms {
    final source = sampleCharms.isEmpty
        ? const [
            StudioCharm(id: -1, name: 'Mẫu', price: 0, icon: 'favorite'),
            StudioCharm(id: -2, name: 'Mẫu', price: 0, icon: 'star'),
          ]
        : sampleCharms;
    return [for (var i = 0; i < samples; i++) source[i % source.length]];
  }

  StudioBase get preview => StudioBase(
      id: widget.base?.id ?? 0,
      kind: kind,
      name: name.text,
      price: int.tryParse(price.text) ?? 0,
      imageUrl: imageUrl,
      path: path,
      closed: closed,
      spread: spread,
      charmSize: charmSize,
      maxPieces: maxPieces);

  Future<void> _pickPhoto() async {
    final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 2000,
        maxHeight: 2000,
        imageQuality: 95);
    if (file == null) return;
    setState(() {
      uploading = true;
      note = null;
      error = null;
    });
    try {
      final bytes = await file.readAsBytes();
      final picture = await compute(
          removeBackground ? makeBasePicture : makeShopPhoto, bytes);
      final url = await api.uploadBytes(picture.bytes, picture.name);
      if (!mounted) return;
      setState(() {
        final hadPath = path.isNotEmpty;
        imageUrl = url;
        path = [];
        marking = true;
        note = [
          if (removeBackground && !picture.cutout)
            'Nền ảnh chưa đủ trơn nên giữ nguyên nền. Mẹo: đặt dây trên giấy trắng, đủ sáng, không bóng đổ.',
          if (picture.cutout) 'Đã tách nền.',
          hadPath
              ? 'Ảnh mới nên cần đánh dấu lại dây: chạm dọc theo sợi dây trên ảnh.'
              : 'Giờ chạm dọc theo sợi dây trên ảnh để đánh dấu chỗ gắn charm.',
        ].join(' ');
      });
    } on FormatException catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (e) {
      if (mounted) setState(() => error = uploadError(e));
    } finally {
      if (mounted) setState(() => uploading = false);
    }
  }

  Future<void> _save() async {
    if (busy || uploading || !form.currentState!.validate()) return;
    if (active && (imageUrl == null || path.length < 2)) {
      setState(() => error = imageUrl == null
          ? 'Hãy thêm ảnh dây, hoặc tắt "Hiển thị" để lưu nháp.'
          : 'Hãy chạm ít nhất 2 điểm dọc theo dây, hoặc tắt "Hiển thị" để lưu nháp.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await api.adminSave(
          'studio-bases',
          {
            'kind': kind,
            'name': name.text.trim(),
            'price': int.parse(price.text),
            'stock': stock.text.trim().isEmpty ? null : int.parse(stock.text),
            'sort_order': int.tryParse(order.text) ?? 0,
            'max_pieces': maxPieces,
            'image_url': imageUrl ?? '',
            'path': [
              for (final p in path)
                [
                  double.parse(p.dx.toStringAsFixed(4)),
                  double.parse(p.dy.toStringAsFixed(4))
                ]
            ],
            'closed': closed,
            'layout': spread ? 'spread' : 'cluster',
            'charm_size': double.parse(charmSize.toStringAsFixed(3)),
            'is_active': active,
          },
          id: widget.base?.id);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = adminError(e);
        });
      }
    }
  }

  InputDecoration _decoration(String label, {String? hint}) =>
      InputDecoration(labelText: label, hintText: hint);

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar:
            AppBar(title: Text(widget.base == null ? 'Thêm dây' : 'Sửa dây')),
        body: SafeArea(
          child: Form(
            key: form,
            child: ListView(padding: const EdgeInsets.all(18), children: [
              _photoCard(),
              const SizedBox(height: 10),
              if (imageUrl != null) ..._markingTools(),
              Wrap(spacing: 8, runSpacing: 8, children: [
                FilledButton.tonalIcon(
                  onPressed: uploading || busy ? null : _pickPhoto,
                  icon: uploading
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.add_photo_alternate_outlined),
                  label: Text(uploading
                      ? 'Đang xử lý ảnh…'
                      : imageUrl == null
                          ? 'Chọn ảnh dây'
                          : 'Đổi ảnh'),
                ),
              ]),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: removeBackground,
                onChanged: uploading
                    ? null
                    : (value) => setState(() => removeBackground = value),
                title: const Text('Tự tách nền khi chọn ảnh'),
                subtitle: const Text(
                    'Đặt dây trên giấy trắng hoặc nền một màu, chụp thẳng từ trên xuống.'),
              ),
              if (note != null)
                Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(note!,
                        style:
                            const TextStyle(color: CharmpionPalette.deepSea))),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: kind,
                decoration: _decoration('Dùng cho mẫu'),
                items: [
                  for (final item in designKinds)
                    DropdownMenuItem(value: item.id, child: Text(item.title))
                ],
                onChanged: (value) => setState(() => kind = value ?? kind),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: name,
                maxLength: 80,
                decoration: _decoration('Tên dây',
                    hint: 'VD: Dây bạc mắt xích, Dây da nâu'),
                validator: (value) => (value ?? '').trim().length < 2
                    ? 'Nhập ít nhất 2 ký tự.'
                    : null,
              ),
              const SizedBox(height: 6),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: TextFormField(
                    controller: price,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: _decoration('Giá dây (₫)'),
                    validator: (value) {
                      final n = int.tryParse(value ?? '');
                      return n == null || n > 100000000
                          ? 'Nhập số tiền hợp lệ.'
                          : null;
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: stock,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration:
                        _decoration('Tồn kho', hint: 'Trống = không giới hạn'),
                    validator: (value) => (value ?? '').isNotEmpty &&
                            (int.tryParse(value!) ?? 1000001) > 1000000
                        ? 'Tối đa 1.000.000.'
                        : null,
                  ),
                ),
              ]),
              const SizedBox(height: 14),
              Row(children: [
                const Expanded(child: Text('Số charm tối đa trên dây')),
                IconButton.outlined(
                    onPressed: maxPieces > 1
                        ? () => setState(() {
                              maxPieces--;
                              if (samples > maxPieces) samples = maxPieces;
                            })
                        : null,
                    icon: const Icon(Icons.remove)),
                SizedBox(
                    width: 36,
                    child: Text('$maxPieces',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w800))),
                IconButton.outlined(
                    onPressed: maxPieces < 20
                        ? () => setState(() => maxPieces++)
                        : null,
                    icon: const Icon(Icons.add)),
              ]),
              const SizedBox(height: 14),
              TextFormField(
                controller: order,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration:
                    _decoration('Thứ tự hiển thị', hint: 'Số nhỏ hiện trước'),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: active,
                onChanged: (value) => setState(() => active = value),
                title: const Text('Hiển thị trong Charm Studio'),
                subtitle: const Text('Tắt để lưu nháp khi chưa xong.'),
              ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(error!,
                      style: const TextStyle(color: CharmpionPalette.cherry)),
                ),
              FilledButton.icon(
                onPressed: busy || uploading ? null : _save,
                icon: const Icon(Icons.save_outlined),
                label: Text(busy ? 'Đang lưu…' : 'Lưu dây'),
              ),
            ]),
          ),
        ),
      );

  /// The photo, with the string's line while marking, and sample charms on it.
  Widget _photoCard() => Container(
        height: 340,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: CharmpionPalette.line),
        ),
        child: imageUrl == null
            ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.add_a_photo_outlined,
                        size: 44, color: CharmpionPalette.heaven),
                    SizedBox(height: 10),
                    Text(
                        'Chụp dây thật đặt trên nền trắng. Sau đó chạm dọc theo sợi dây trên ảnh để chỉ chỗ gắn charm.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: CharmpionPalette.mutedInk)),
                  ]),
                ),
              )
            : Padding(
                padding: const EdgeInsets.all(8),
                child: DesignPreview(
                  base: preview,
                  charms: path.length < 2 ? const [] : _tryCharms,
                  showPath: marking,
                  onPhotoTap: marking
                      ? (point) => setState(() => path = [...path, point])
                      : null,
                ),
              ),
      );

  List<Widget> _markingTools() => [
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(
                value: true,
                icon: Icon(Icons.touch_app_outlined),
                label: Text('Đánh dấu dây')),
            ButtonSegment(
                value: false,
                icon: Icon(Icons.visibility_outlined),
                label: Text('Xem như khách')),
          ],
          selected: {marking},
          onSelectionChanged: (value) => setState(() => marking = value.first),
        ),
        const SizedBox(height: 8),
        Text(
            marking
                ? 'Chạm lần lượt dọc theo sợi dây, từ trái sang phải (${path.length} điểm). Lắc tay chụp nằm tròn: chạm quanh cả vòng rồi bật "Vòng kín". Vòng dây rút: chạm từ sát nút rút bên trái, vòng xuống, tới sát nút bên phải (không bật Vòng kín) để hạt không đè lên nút.'
                : 'Charm mẫu đang gắn như khách sẽ thấy.',
            style: const TextStyle(
                fontSize: 12, color: CharmpionPalette.mutedInk)),
        Row(children: [
          TextButton.icon(
              onPressed: path.isEmpty
                  ? null
                  : () =>
                      setState(() => path = path.sublist(0, path.length - 1)),
              icon: const Icon(Icons.undo),
              label: const Text('Hoàn tác')),
          TextButton.icon(
              onPressed: path.isEmpty ? null : () => setState(() => path = []),
              icon: const Icon(Icons.clear),
              label: const Text('Xóa điểm')),
          const Spacer(),
          const Text('Vòng kín'),
          Switch(
              value: closed,
              onChanged: (value) => setState(() => closed = value)),
        ]),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(
                value: false,
                icon: Icon(Icons.center_focus_strong_outlined),
                label: Text('Dồn ở giữa')),
            ButtonSegment(
                value: true,
                icon: Icon(Icons.linear_scale),
                label: Text('Rải đều')),
          ],
          selected: {spread},
          onSelectionChanged: (value) => setState(() => spread = value.first),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 4),
          child: Text(
              spread
                  ? 'Charm cách đều nhau trên cả đoạn đã đánh dấu, như hạt thắt nút trên vòng dây rút.'
                  : 'Charm xếp sát nhau ở giữa dây (hoặc mặt trước vòng), như mặt charm trên lắc tay.',
              style: const TextStyle(
                  fontSize: 12, color: CharmpionPalette.mutedInk)),
        ),
        Row(children: [
          const SizedBox(width: 4),
          const Text('Cỡ charm'),
          Expanded(
            child: Slider(
              value: charmSize.clamp(.05, .35),
              min: .05,
              max: .35,
              divisions: 30,
              label: '${(charmSize * 100).round()}% cạnh dài của ảnh',
              onChanged: (value) => setState(() => charmSize = value),
            ),
          ),
        ]),
        Row(children: [
          const SizedBox(width: 4),
          const Expanded(child: Text('Thử với số charm')),
          IconButton(
              onPressed: samples > 1 ? () => setState(() => samples--) : null,
              icon: const Icon(Icons.remove_circle_outline)),
          Text('$samples', style: const TextStyle(fontWeight: FontWeight.w800)),
          IconButton(
              onPressed:
                  samples < maxPieces ? () => setState(() => samples++) : null,
              icon: const Icon(Icons.add_circle_outline)),
        ]),
        const SizedBox(height: 6),
      ];
}
