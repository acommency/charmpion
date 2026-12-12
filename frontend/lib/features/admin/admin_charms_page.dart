import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';
import '../../app/data/api_service.dart';
import '../../app/theme/charmpion_theme.dart';
import '../builder/charm_builder_page.dart' show designKinds;
import '../builder/studio_catalog.dart';
import 'admin_images.dart';
import 'admin_ui.dart';
import 'charm_cutout.dart';
import 'import/admin_import_page.dart';
import 'import/import_columns.dart';

/// Charms customers can put on their Charm Studio designs.
class AdminCharmsPage extends StatefulWidget {
  const AdminCharmsPage({super.key});
  @override
  State<AdminCharmsPage> createState() => _AdminCharmsPageState();
}

class _AdminCharmsPageState extends State<AdminCharmsPage> {
  final api = Get.find<ApiService>();
  late Future<Map<String, dynamic>> charms = api.adminList('charms');

  Future<void> _reload() async {
    final next = api.adminList('charms');
    setState(() {
      charms = next;
    });
    await next.then<void>((_) {}, onError: (Object _, StackTrace __) {});
  }

  Future<void> _edit([StudioCharm? charm]) async {
    final changed = await Navigator.of(context).push<bool>(
        MaterialPageRoute(builder: (_) => AdminCharmEditor(charm: charm)));
    if (changed == true && mounted) await _reload();
  }

  Future<void> _importFile() async {
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => const AdminImportPage(kind: ImportKind.charms)));
    if (mounted) await _reload();
  }

  Future<void> _toggle(StudioCharm charm, bool active) async {
    try {
      await api.adminSave('charms', {'is_active': active}, id: charm.id);
      await _reload();
    } catch (e) {
      Get.snackbar('Charm Studio', adminError(e),
          snackPosition: SnackPosition.BOTTOM);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Charm Studio'), actions: [
          IconButton(
              tooltip: 'Nhập / xuất Excel',
              onPressed: _importFile,
              icon: const Icon(Icons.upload_file)),
        ]),
        floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _edit(),
            icon: const Icon(Icons.add),
            label: const Text('Thêm charm')),
        body: FutureBuilder<Map<String, dynamic>>(
          future: charms,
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
                StudioCharm.fromJson(row as Map)
            ];
            return RefreshIndicator(
              onRefresh: _reload,
              child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                  children: [
                    const Text(
                        'Charm đang hiển thị sẽ xuất hiện ngay trong Charm Studio của khách, theo thứ tự hiển thị. Ẩn charm thay vì xóa để đơn cũ vẫn xem được.',
                        style: TextStyle(color: CharmpionPalette.mutedInk)),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                        onPressed: _importFile,
                        icon: const Icon(Icons.table_view_outlined),
                        label: const Text(
                            'Thêm nhiều charm từ Excel, CSV hoặc ZIP ảnh')),
                    const SizedBox(height: 10),
                    if (list.isEmpty)
                      const AdminNotice(
                          message: 'Chưa có charm nào.',
                          icon: Icons.auto_awesome),
                    for (final charm in list)
                      Card(
                        color: Colors.white,
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 6),
                          leading: Opacity(
                              opacity: charm.active ? 1 : .45,
                              child: CharmBead(charm, size: 48)),
                          title: Text(
                              '${charm.name}${charm.active ? '' : ' · Đang ẩn'}'),
                          subtitle: Text(
                              '+${adminMoney(charm.price)} · ${_stockText(charm)}'
                              '${charm.imageUrl == null ? ' · chưa có ảnh' : ''}'),
                          trailing: Switch(
                              value: charm.active,
                              onChanged: (value) => _toggle(charm, value)),
                          onTap: () => _edit(charm),
                        ),
                      ),
                  ]),
            );
          },
        ),
      );

  static String _stockText(StudioCharm charm) => charm.stock == null
      ? 'Không giới hạn'
      : charm.stock == 0
          ? 'Hết hàng'
          : 'Còn ${charm.stock}';
}

class AdminCharmEditor extends StatefulWidget {
  const AdminCharmEditor({super.key, this.charm});
  final StudioCharm? charm;
  @override
  State<AdminCharmEditor> createState() => _AdminCharmEditorState();
}

class _AdminCharmEditorState extends State<AdminCharmEditor> {
  final api = Get.find<ApiService>();
  final form = GlobalKey<FormState>();
  late final name = TextEditingController(text: widget.charm?.name);
  late final price =
      TextEditingController(text: widget.charm?.price.toString() ?? '');
  late final stock =
      TextEditingController(text: widget.charm?.stock?.toString() ?? '');
  late final order =
      TextEditingController(text: widget.charm?.sortOrder.toString() ?? '0');
  late final group = TextEditingController(text: widget.charm?.group);
  late String? imageUrl = widget.charm?.imageUrl;
  late bool cutout = widget.charm?.cutout ?? true;
  late bool dangle = widget.charm?.dangle ?? true;
  late double scale = widget.charm?.scale ?? 1;

  /// Design kinds the charm goes on; empty means every kind.
  late Set<String> kinds = {...?widget.charm?.kinds};
  late bool active = widget.charm?.active ?? true;
  bool removeBackground = true, uploading = false, busy = false;
  String? note, error;

  @override
  void initState() {
    super.initState();
    for (final controller in [name, price]) {
      controller.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final controller in [name, price, stock, order, group]) {
      controller.dispose();
    }
    super.dispose();
  }

  /// The charm as it would look with the current form values.
  StudioCharm get preview => StudioCharm(
      id: widget.charm?.id ?? 0,
      name: name.text.trim().isEmpty ? 'Charm mới' : name.text.trim(),
      price: int.tryParse(price.text) ?? 0,
      imageUrl: imageUrl,
      cutout: cutout,
      dangle: dangle,
      scale: scale,
      icon: widget.charm?.icon,
      color: widget.charm?.color);

  Future<void> _pickPhoto() async {
    final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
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
          removeBackground ? makeCharmPicture : makeRoundCharmPicture, bytes);
      final url = await api.uploadBytes(picture.bytes, picture.name);
      if (!mounted) return;
      setState(() {
        imageUrl = url;
        cutout = picture.cutout;
        // New cut-outs usually hang; photos cropped to a bead are threaded.
        if (widget.charm == null) dangle = picture.cutout;
        note = removeBackground && !picture.cutout
            ? 'Nền ảnh chưa đủ trơn để tách tự động nên charm sẽ hiện dạng hạt tròn. Mẹo: chụp charm trên giấy trắng, đủ sáng, không bóng đổ.'
            : picture.cutout
                ? 'Đã tách nền. Charm sẽ "treo" trên thiết kế như ảnh bên dưới.'
                : null;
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
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await api.adminSave(
          'charms',
          {
            'name': name.text.trim(),
            'price': int.parse(price.text),
            'stock': stock.text.trim().isEmpty ? null : int.parse(stock.text),
            'sort_order': int.tryParse(order.text) ?? 0,
            'image_url': imageUrl ?? '',
            'shape': cutout ? 'cutout' : 'round',
            'mount': dangle ? 'dangle' : 'bead',
            'scale': double.parse(scale.toStringAsFixed(2)),
            'kinds': kinds.isEmpty ? null : kinds.toList(),
            'group_name': group.text.trim(),
            'is_active': active,
          },
          id: widget.charm?.id);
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

  InputDecoration _decoration(String label, {String? hint}) => InputDecoration(
      labelText: label,
      hintText: hint,
      border: const OutlineInputBorder(),
      filled: true,
      fillColor: Colors.white);

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
            title: Text(widget.charm == null ? 'Thêm charm' : 'Sửa charm')),
        body: SafeArea(
          child: Form(
            key: form,
            child: ListView(padding: const EdgeInsets.all(18), children: [
              _previewCard(),
              const SizedBox(height: 12),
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
                          ? 'Chọn ảnh charm'
                          : 'Đổi ảnh'),
                ),
                if (imageUrl != null)
                  OutlinedButton.icon(
                      onPressed: uploading || busy
                          ? null
                          : () => setState(() => imageUrl = null),
                      icon: const Icon(Icons.hide_image_outlined),
                      label: const Text('Bỏ ảnh')),
              ]),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: removeBackground,
                onChanged: uploading
                    ? null
                    : (value) => setState(() => removeBackground = value),
                title: const Text('Tự tách nền khi chọn ảnh'),
                subtitle: const Text(
                    'Chụp charm trên nền trắng hoặc một màu trơn để tách đẹp nhất.'),
              ),
              if (imageUrl != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(
                          value: true,
                          icon: Icon(Icons.content_cut),
                          label: Text('Ảnh tách nền')),
                      ButtonSegment(
                          value: false,
                          icon: Icon(Icons.circle_outlined),
                          label: Text('Hạt tròn')),
                    ],
                    selected: {cutout},
                    onSelectionChanged: (value) =>
                        setState(() => cutout = value.first),
                  ),
                ),
              const SizedBox(height: 4),
              const Text('Dùng cho',
                  style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 6, children: [
                FilterChip(
                  label: const Text('Mọi mẫu'),
                  selected: kinds.isEmpty,
                  onSelected: (_) => setState(() => kinds = {}),
                ),
                for (final item in designKinds)
                  FilterChip(
                    label: Text(item.title),
                    selected: kinds.contains(item.id),
                    onSelected: (on) => setState(() => kinds = on
                        ? {...kinds, item.id}
                        : ({...kinds}..remove(item.id))),
                  ),
              ]),
              const SizedBox(height: 4),
              const Text(
                  'VD: hạt xỏ dây chọn Vòng tay và Dây đeo; charm dán kẹp chọn Kẹp tóc. Khách chỉ thấy charm hợp với mẫu đang thiết kế.',
                  style: TextStyle(
                      fontSize: 12, color: CharmpionPalette.mutedInk)),
              const SizedBox(height: 12),
              const Text('Cách gắn lên dây',
                  style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(
                      value: true,
                      icon: Icon(Icons.link),
                      label: Text('Treo (có khoen)')),
                  ButtonSegment(
                      value: false,
                      icon: Icon(Icons.more_horiz),
                      label: Text('Xỏ vào dây')),
                ],
                selected: {dangle},
                onSelectionChanged: (value) =>
                    setState(() => dangle = value.first),
              ),
              const SizedBox(height: 4),
              Text(
                  dangle
                      ? 'Charm treo lủng lẳng dưới dây bằng một khoen bạc nhỏ, như mặt dây chuyền.'
                      : 'Charm xỏ nằm ngay trên dây và xoay theo đường dây, như hạt cườm.',
                  style: const TextStyle(
                      fontSize: 12, color: CharmpionPalette.mutedInk)),
              Row(children: [
                const Text('Cỡ so với charm khác'),
                Expanded(
                  child: Slider(
                    value: scale,
                    min: .5,
                    max: 2,
                    divisions: 15,
                    label: '${(scale * 100).round()}%',
                    onChanged: (value) => setState(() => scale = value),
                  ),
                ),
                SizedBox(
                    width: 44,
                    child: Text('${(scale * 100).round()}%',
                        textAlign: TextAlign.end)),
              ]),
              if (note != null)
                Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(note!,
                        style:
                            const TextStyle(color: CharmpionPalette.deepSea))),
              const SizedBox(height: 8),
              TextFormField(
                controller: name,
                maxLength: 60,
                decoration: _decoration('Tên charm'),
                validator: (value) => (value ?? '').trim().length < 2
                    ? 'Nhập ít nhất 2 ký tự.'
                    : null,
              ),
              const SizedBox(height: 8),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: TextFormField(
                    controller: price,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: _decoration('Giá cộng thêm (₫)'),
                    validator: (value) {
                      final n = int.tryParse(value ?? '');
                      return n == null || n > 10000000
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
              const SizedBox(height: 16),
              TextFormField(
                controller: group,
                maxLength: 40,
                decoration: _decoration('Nhóm',
                    hint: 'VD: Hạt chữ, Ngọc trai & pha lê, Mặt treo'),
              ),
              const SizedBox(height: 8),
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
                label: Text(busy ? 'Đang lưu…' : 'Lưu charm'),
              ),
            ]),
          ),
        ),
      );

  /// The charm alone, and on a sample bracelet as customers will see it.
  Widget _previewCard() {
    final charm = preview;
    return Container(
      height: 230,
      decoration: BoxDecoration(
          gradient: CharmpionPalette.morning,
          borderRadius: BorderRadius.circular(22)),
      child: Row(children: [
        Expanded(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            CharmBead(charm, size: 96),
            const SizedBox(height: 10),
            Text(charm.name,
                style: const TextStyle(fontWeight: FontWeight.w800)),
            Text('+${adminMoney(charm.price)}',
                style: const TextStyle(color: CharmpionPalette.cherry)),
          ]),
        ),
        Expanded(
          child: LayoutBuilder(builder: (context, constraints) {
            const radius = 62.0, bead = 34.0;
            final center = constraints.biggest.center(Offset.zero);
            return Stack(children: [
              Positioned.fill(
                  child: CustomPaint(painter: _RingPainter(radius: radius))),
              for (var i = 0; i < 6; i++)
                Positioned(
                  left: center.dx +
                      math.cos(-math.pi / 2 + i * math.pi / 3) * radius -
                      bead / 2,
                  top: center.dy +
                      math.sin(-math.pi / 2 + i * math.pi / 3) * radius -
                      bead / 2,
                  child: CharmBead(charm, size: bead),
                ),
              const Positioned(
                  left: 0,
                  right: 0,
                  bottom: 10,
                  child: Text('Trên vòng tay của khách',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 11, color: CharmpionPalette.mutedInk))),
            ]);
          }),
        ),
      ]),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({required this.radius});
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawCircle(
        size.center(Offset.zero),
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..color = CharmpionPalette.sea.withValues(alpha: .8));
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) =>
      oldDelegate.radius != radius;
}
