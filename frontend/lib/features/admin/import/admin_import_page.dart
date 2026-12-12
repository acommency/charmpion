import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import '../../../app/data/api_service.dart';
import '../../../app/theme/charmpion_theme.dart';
import '../admin_images.dart';
import '../admin_ui.dart';
import '../charm_cutout.dart';
import 'import_columns.dart';
import 'sheet_reader.dart';

/// Adds or updates many charms or products from a spreadsheet, and exports
/// the current list to edit and import again.
class AdminImportPage extends StatefulWidget {
  const AdminImportPage({super.key, required this.kind});
  final ImportKind kind;
  @override
  State<AdminImportPage> createState() => _AdminImportPageState();
}

class _AdminImportPageState extends State<AdminImportPage> {
  final api = Get.find<ApiService>();
  ImportPlan? plan;
  Map<String, dynamic>? result;
  final serverErrors = <int, String>{};
  List<String> newCategories = [];
  bool reading = false, checking = false, importing = false, saving = false;
  String? error, status;
  double? progress;

  ImportKind get kind => widget.kind;

  List<ImportItem> get _items => plan?.items ?? const [];
  bool _failed(ImportItem item) =>
      !item.ok || serverErrors.containsKey(item.line);
  List<ImportItem> get _ready => [
        for (final item in _items)
          if (!_failed(item) &&
              item.action != null &&
              (item.action != 'unchanged' || item.hasLocalPhotos))
            item
      ];

  Future<void> _pick() async {
    final picked = await FilePicker.pickFiles(
        allowMultiple: true,
        withData: true,
        dialogTitle: 'Chọn bảng tính và ảnh');
    if (picked == null || picked.files.isEmpty) return;
    setState(() {
      reading = true;
      error = null;
      plan = null;
      result = null;
      status = null;
      serverErrors.clear();
      newCategories = [];
    });
    try {
      final files = [
        for (final file in picked.files)
          if (file.bytes != null) ImportFile(file.name, file.bytes!)
      ];
      final sheet = await compute(readImport, files);
      final next = planImport(sheet, kind);
      if (!mounted) return;
      setState(() => plan = next);
      await _check();
    } on ImportException catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (e) {
      if (mounted) {
        setState(() => error = e is DioException
            ? adminError(e)
            : 'Không đọc được file này. Hãy lưu lại dạng .xlsx hoặc CSV UTF-8 rồi thử lần nữa.');
      }
    } finally {
      if (mounted) setState(() => reading = false);
    }
  }

  /// Asks the server what each row would do, without saving anything.
  Future<void> _check() async {
    final valid = [
      for (final item in _items)
        if (item.ok) item
    ];
    serverErrors.clear();
    for (final item in _items) {
      item.action = null;
    }
    if (valid.isEmpty) return;
    setState(() => checking = true);
    try {
      _apply(await api.adminImport(
          kind.resource, [for (final item in valid) item.payload()],
          dryRun: true));
    } finally {
      if (mounted) setState(() => checking = false);
    }
  }

  void _apply(Map<String, dynamic> reply) {
    final byLine = {for (final item in _items) item.line: item};
    for (final row in (reply['rows'] as List? ?? const [])) {
      final item = byLine[row['line']];
      if (item == null) continue;
      item.action = row['action'] as String?;
      item.id = row['id'] as int?;
    }
    for (final problem in (reply['errors'] as List? ?? const [])) {
      serverErrors[problem['line'] as int] = '${problem['message']}';
    }
    newCategories = [
      for (final name in (reply['new_categories'] as List? ?? const [])) '$name'
    ];
  }

  Future<String> _upload(ImportItem item, ImportPhoto photo, bool charm) async {
    final bytes = photo.bytes!;
    final known = item.uploaded[bytes];
    if (known != null) return known;
    final picture = charm
        ? await compute(
            item.shape == 'round' ? makeRoundCharmPicture : makeCharmPicture,
            bytes)
        : await compute(makeShopPhoto, bytes);
    final url = await api.uploadBytes(picture.bytes, picture.name);
    item.uploaded[bytes] = url;
    if (charm) item.cutout = picture.cutout;
    return url;
  }

  Future<void> _import() async {
    final todo = _ready;
    if (todo.isEmpty || importing) return;
    final photos = [
      for (final item in todo) ...[
        if (item.photo?.bytes != null)
          (item, item.photo!, kind == ImportKind.charms),
        for (final photo in item.gallery)
          if (photo.bytes != null) (item, photo, false),
      ]
    ];
    setState(() {
      importing = true;
      error = null;
      progress = 0;
    });
    try {
      for (final (index, (item, photo, charm)) in photos.indexed) {
        setState(() {
          status = 'Đang xử lý ảnh ${index + 1}/${photos.length}'
              '${charm ? ' (tách nền)' : ''}…';
          progress = photos.isEmpty ? null : index / photos.length;
        });
        try {
          await _upload(item, photo, charm);
        } on FormatException catch (e) {
          item.errors.add('${photo.label}: ${e.message}');
        } on DioException catch (e) {
          item.errors.add('${photo.label}: ${uploadError(e)}');
        }
      }
      final rows = [
        for (final item in todo)
          if (item.ok) item.payload()
      ];
      if (rows.isEmpty) {
        setState(() => error =
            'Không còn dòng nào nhập được. Xem lỗi ở từng dòng bên dưới.');
        return;
      }
      setState(() {
        status = 'Đang lưu ${rows.length} dòng…';
        progress = null;
      });
      final reply = await api.adminImport(kind.resource, rows);
      if ((reply['errors'] as List? ?? const []).isNotEmpty) {
        setState(() {
          _apply(reply);
          error =
              '${reply['message'] ?? 'Có dòng lỗi nên chưa nhập dòng nào.'}';
        });
        return;
      }
      setState(() => result = reply);
    } catch (e) {
      if (mounted) setState(() => error = adminError(e));
    } finally {
      if (mounted) {
        setState(() {
          importing = false;
          status = null;
          progress = null;
        });
      }
    }
  }

  Future<void> _save(Uint8List bytes, String name) async {
    try {
      final path = await FilePicker.saveFile(
          dialogTitle: 'Lưu file Excel', fileName: name, bytes: bytes);
      if (!mounted || (path == null && !kIsWeb)) return;
      Get.snackbar('Đã lưu', name, snackPosition: SnackPosition.BOTTOM);
    } catch (_) {
      Get.snackbar('Chưa lưu được file', 'Hãy thử lại hoặc chọn thư mục khác.',
          snackPosition: SnackPosition.BOTTOM);
    }
  }

  Future<void> _template() =>
      _save(importTemplate(kind), 'charmpion-mau-${kind.resource}.xlsx');

  Future<void> _export() async {
    setState(() => saving = true);
    try {
      final records = <Map<String, dynamic>>[];
      if (kind == ImportKind.charms) {
        records.addAll([
          for (final row in (await api.adminList('charms'))['data'] as List)
            Map<String, dynamic>.from(row as Map)
        ]);
      } else {
        for (var page = 1; page <= 250; page++) {
          final data = await api.adminProducts(page, '');
          records.addAll([
            for (final row in data['data'] as List)
              Map<String, dynamic>.from(row as Map)
          ]);
          if (data['has_more'] != true) break;
        }
      }
      final day = DateFormat('yyyyMMdd').format(DateTime.now());
      await _save(
          importExport(kind, records), 'charmpion-${kind.resource}-$day.xlsx');
    } catch (e) {
      Get.snackbar('Chưa xuất được', adminError(e),
          snackPosition: SnackPosition.BOTTOM);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = reading || checking || importing || saving;
    return PopScope(
      canPop: !importing,
      child: Scaffold(
        appBar: AppBar(title: Text('Nhập / xuất ${kind.title}')),
        bottomNavigationBar: plan == null || result != null ? null : _bar(),
        body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              if (result != null)
                _done()
              else ...[
                _intro(busy),
                if (reading || checking)
                  const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator())),
                if (error != null) _errorCard(error!),
                if (plan != null && !reading) ...[_summary(plan!), ..._rows()],
              ],
            ]),
      ),
    );
  }

  Widget _intro(bool busy) => Card(
        color: Colors.white,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Nhập nhiều ${kind.noun} từ file',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            const Text(
                'Hỗ trợ Excel (.xlsx), LibreOffice (.ods), CSV từ Google Sheets, .json và .zip (bảng tính kèm ảnh). '
                'Có thể chọn bảng tính cùng nhiều ảnh một lúc. App cho xem trước và báo lỗi từng dòng trước khi lưu.',
                style: TextStyle(color: CharmpionPalette.mutedInk)),
            const SizedBox(height: 12),
            FilledButton.icon(
                onPressed: busy ? null : _pick,
                icon: const Icon(Icons.upload_file),
                label: Text(plan == null ? 'Chọn file' : 'Chọn file khác')),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                  child: OutlinedButton.icon(
                      onPressed: busy ? null : _template,
                      icon: const Icon(Icons.description_outlined),
                      label: const Text('Tải file mẫu'))),
              const SizedBox(width: 8),
              Expanded(
                  child: OutlinedButton.icon(
                      onPressed: busy ? null : _export,
                      icon: saving
                          ? const SizedBox.square(
                              dimension: 16,
                              child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.download_outlined),
                      label: const Text('Xuất danh sách'))),
            ]),
            Theme(
              data:
                  Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text('Cách đưa ảnh vào file'),
                childrenPadding: const EdgeInsets.only(bottom: 8),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                      '1. Dán ảnh thẳng vào ô cột Ảnh (Excel: Chèn → Ảnh → Đặt trong ô; WPS: Chèn ảnh vào ô). Ảnh nằm đè lên dòng cũng được.'),
                  const Text(
                      '2. Ghi tên file ảnh, ví dụ tim-hong.jpg, rồi chọn ảnh cùng lúc với bảng tính hoặc nén tất cả thành .zip.'),
                  const Text('3. Dán đường dẫn ảnh bắt đầu bằng https://'),
                  if (kind == ImportKind.charms)
                    const Text(
                        'Ảnh charm chụp trên giấy trắng hoặc nền trơn sẽ được tự tách nền như khi thêm từng charm.',
                        style: TextStyle(color: CharmpionPalette.deepSea)),
                ],
              ),
            ),
          ]),
        ),
      );

  Widget _errorCard(String message) => Card(
        color: const Color(0xFFFFEEF0),
        child: ListTile(
            leading:
                const Icon(Icons.error_outline, color: CharmpionPalette.cherry),
            title: Text(message)),
      );

  Widget _summary(ImportPlan plan) {
    final failed = _items.where(_failed).length;
    int count(String action) =>
        _items.where((item) => !_failed(item) && item.action == action).length;
    final labels = {
      for (final column in kind.columns) column.key: column.label
    };
    return Card(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(plan.sheet.source,
              style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final entry in plan.columns.entries)
              Chip(
                  visualDensity: VisualDensity.compact,
                  avatar: const Icon(Icons.check, size: 16),
                  label: Text(entry.value == labels[entry.key]
                      ? entry.value
                      : '${entry.value} → ${labels[entry.key]}')),
          ]),
          if (plan.ignored.isNotEmpty)
            Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('Bỏ qua cột: ${plan.ignored.join(', ')}',
                    style: const TextStyle(color: CharmpionPalette.mutedInk))),
          for (final warning in plan.sheet.warnings)
            Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(warning,
                    style: const TextStyle(color: CharmpionPalette.cherry))),
          const Divider(height: 24),
          Text(
              '${_items.length} dòng · ${count('create')} thêm mới · ${count('update')} cập nhật'
              '${count('unchanged') > 0 ? ' · ${count('unchanged')} không đổi' : ''}'
              '${failed > 0 ? ' · $failed lỗi' : ''}',
              style: const TextStyle(fontWeight: FontWeight.w700)),
          if (newCategories.isNotEmpty)
            Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                    'Danh mục mới sẽ được tạo: ${newCategories.join(', ')}')),
          if (failed > 0)
            const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text(
                    'Dòng lỗi sẽ được bỏ qua. Sửa file rồi chọn lại nếu muốn nhập cả những dòng đó.',
                    style: TextStyle(color: CharmpionPalette.mutedInk))),
        ]),
      ),
    );
  }

  List<Widget> _rows() => [
        const SizedBox(height: 8),
        for (final item in _items) _row(item),
      ];

  Widget _row(ImportItem item) {
    final problems = [
      ...item.errors,
      if (serverErrors[item.line] != null) serverErrors[item.line]!
    ];
    final (label, color) = problems.isNotEmpty
        ? ('Lỗi', CharmpionPalette.cherry)
        : switch (item.action) {
            'create' => ('Thêm mới', const Color(0xFF2E7D32)),
            'update' => ('Cập nhật', CharmpionPalette.deepSea),
            'unchanged' when item.hasLocalPhotos => (
                'Đổi ảnh',
                CharmpionPalette.deepSea
              ),
            'unchanged' => ('Không đổi', CharmpionPalette.mutedInk),
            _ => ('…', CharmpionPalette.mutedInk),
          };
    final details = [
      if (item.fields['price'] != null) adminMoney(item.fields['price']),
      if (item.fields.containsKey('stock'))
        item.fields['stock'] == null
            ? 'Không giới hạn'
            : 'Kho ${item.fields['stock']}',
      if (item.fields['category'] != null) '${item.fields['category']}',
      if (item.gallery.isNotEmpty) '+${item.gallery.length} ảnh',
      if (item.fields['is_active'] == false) 'Ẩn',
    ];
    return Card(
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox.square(
              dimension: 52,
              child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: _thumb(item.photo))),
          const SizedBox(width: 12),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(item.title,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              Text(
                  [
                    'Dòng ${item.line}',
                    if (item.id != null) 'Mã ${item.id}',
                    ...details
                  ].join(' · '),
                  style: const TextStyle(
                      color: CharmpionPalette.mutedInk, fontSize: 13)),
              for (final problem in problems)
                Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(problem,
                        style: const TextStyle(
                            color: CharmpionPalette.cherry, fontSize: 13))),
            ]),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
                color: color.withValues(alpha: .1),
                borderRadius: BorderRadius.circular(20)),
            child: Text(label,
                style: TextStyle(
                    color: color, fontWeight: FontWeight.w700, fontSize: 12)),
          ),
        ]),
      ),
    );
  }

  Widget _thumb(ImportPhoto? photo) {
    const fallback = ColoredBox(
        color: CharmpionPalette.heaven,
        child: Icon(Icons.image_not_supported_outlined,
            color: CharmpionPalette.deepSea));
    if (photo?.bytes != null) {
      return Image.memory(photo!.bytes!,
          fit: BoxFit.cover,
          cacheWidth: 120,
          errorBuilder: (_, __, ___) => fallback);
    }
    if (photo?.url != null) return AdminImage(photo!.url!);
    return fallback;
  }

  Widget _bar() {
    final ready = _ready.length;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (importing) ...[
                LinearProgressIndicator(value: progress),
                const SizedBox(height: 6),
                Text(status ?? '', textAlign: TextAlign.center),
                const SizedBox(height: 6),
              ],
              FilledButton.icon(
                onPressed: importing || checking || ready == 0 ? null : _import,
                icon: const Icon(Icons.playlist_add_check),
                label: Text(ready == 0
                    ? 'Không có dòng nào cần nhập'
                    : 'Nhập $ready ${kind.noun}'),
              ),
            ]),
      ),
    );
  }

  Widget _done() {
    final reply = result!;
    return Card(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(children: [
          const Icon(Icons.check_circle, color: Color(0xFF2E7D32), size: 48),
          const SizedBox(height: 12),
          Text('Đã nhập xong', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 6),
          Text(
              'Thêm mới ${reply['created']} · Cập nhật ${reply['updated']}'
              '${(reply['new_categories'] as List? ?? const []).isNotEmpty ? '\nDanh mục mới: ${(reply['new_categories'] as List).join(', ')}' : ''}',
              textAlign: TextAlign.center),
          if (kind == ImportKind.charms)
            const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                    'Charm đang hiển thị đã có ngay trong Charm Studio của khách.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: CharmpionPalette.mutedInk))),
          const SizedBox(height: 16),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Xong')),
        ]),
      ),
    );
  }
}
