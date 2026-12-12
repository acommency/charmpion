import 'dart:typed_data';
import 'sheet_reader.dart';
import 'xlsx_writer.dart';

enum ImportKind {
  charms('charms', 'charm', 'Charm Studio'),
  products('products', 'sản phẩm', 'Sản phẩm');

  const ImportKind(this.resource, this.noun, this.title);
  final String resource, noun, title;

  List<ImportColumn> get columns =>
      this == charms ? charmImportColumns : productImportColumns;
}

/// A column the import understands, with the header names it accepts.
/// Headers are compared without accents, case or text in brackets, so
/// "Giá (₫)", "gia" and "GIÁ" are the same column.
class ImportColumn {
  const ImportColumn(this.key, this.label, this.aliases, this.help);
  final String key, label, help;
  final List<String> aliases;
}

const _id = ImportColumn(
    'id',
    'Mã',
    ['id', 'ma', 'ma so', 'ma charm', 'ma sp', 'ma san pham'],
    'Để trống khi thêm mới. Có mã thì cập nhật đúng mục đó (lấy mã từ file Xuất danh sách).');
const _active = ImportColumn(
    'is_active',
    'Hiển thị',
    ['hien thi', 'trang thai', 'dang ban', 'active', 'is active', 'status'],
    'Có / Không (hoặc 1/0, Hiện/Ẩn). Để trống = Có khi thêm mới.');

const charmImportColumns = [
  _id,
  ImportColumn('name', 'Tên charm', ['ten', 'ten charm', 'charm', 'name'],
      'Bắt buộc khi thêm mới. Trùng tên với charm đang có thì cập nhật charm đó.'),
  ImportColumn(
      'price',
      'Giá cộng thêm',
      ['gia', 'gia cong them', 'gia ban', 'gia tien', 'don gia', 'price'],
      'Số tiền cộng vào thiết kế, ví dụ 25000, 25.000 hoặc 25k.'),
  ImportColumn(
      'stock',
      'Tồn kho',
      ['ton kho', 'so luong', 'kho', 'sl', 'stock', 'quantity', 'qty'],
      'Để trống = không giới hạn.'),
  ImportColumn(
      'image',
      'Ảnh',
      [
        'anh',
        'hinh',
        'hinh anh',
        'anh charm',
        'link anh',
        'duong dan anh',
        'url anh',
        'image',
        'image url',
        'photo',
        'picture'
      ],
      'Dán ảnh vào ô này, hoặc ghi tên file ảnh (chọn kèm / nén chung ZIP), hoặc đường dẫn https://.'),
  ImportColumn('shape', 'Kiểu ảnh', ['kieu anh', 'kieu', 'dang anh', 'shape'],
      'Tách nền (mặc định với ảnh chụp) hoặc Hạt tròn.'),
  ImportColumn(
      'sort_order',
      'Thứ tự',
      ['thu tu', 'thu tu hien thi', 'stt', 'sort', 'sort order', 'order'],
      'Số nhỏ hiện trước.'),
  _active,
  ImportColumn('color', 'Màu', ['mau', 'mau sac', 'color'],
      'Màu hạt khi chưa có ảnh, dạng #FFA9B5. Có thể bỏ cột này.'),
  ImportColumn('mount', 'Kiểu gắn', ['kieu gan', 'cach gan', 'gan', 'mount'],
      'Treo (có khoen, lủng lẳng dưới dây) hoặc Xỏ (xỏ vào dây như hạt). Để trống: ảnh tách nền thì treo, hạt tròn thì xỏ.'),
  ImportColumn('scale', 'Cỡ', ['co', 'kich co', 'kich thuoc', 'size', 'scale'],
      'Cỡ so với charm khác trên cùng dây, từ 50% đến 200%. Để trống = 100%.'),
  ImportColumn('kinds', 'Dùng cho', ['dung cho', 'mau', 'loai day', 'kinds'],
      'Các mẫu dùng được charm này, cách nhau bằng dấu phẩy: Vòng tay, Móc khóa, Ốp điện thoại, Kẹp tóc, Dây đeo, Vòng cổ. Ghi "Tất cả" cho mọi mẫu.'),
  ImportColumn(
      'group_name',
      'Nhóm',
      ['nhom', 'nhom charm', 'loai charm', 'group'],
      'Nhóm để khách lọc trong Charm Studio, VD Hạt chữ, Mặt treo. Có thể bỏ trống.'),
];

/// Design kinds as shop owners write them in a sheet.
const charmKindNames = {
  'bracelet': 'Vòng tay',
  'keychain': 'Móc khóa',
  'phone_case': 'Ốp điện thoại',
  'hair_clip': 'Kẹp tóc',
  'bag_charm': 'Dây đeo',
  'necklace': 'Vòng cổ',
};

const productImportColumns = [
  _id,
  ImportColumn(
      'name',
      'Tên sản phẩm',
      ['ten', 'ten san pham', 'ten sp', 'san pham', 'name', 'product'],
      'Bắt buộc khi thêm mới. Trùng tên với sản phẩm đang có thì cập nhật sản phẩm đó.'),
  ImportColumn(
      'price',
      'Giá',
      ['gia', 'gia ban', 'gia tien', 'don gia', 'price'],
      'Ví dụ 149000, 149.000 hoặc 149k.'),
  ImportColumn(
      'stock',
      'Tồn kho',
      ['ton kho', 'so luong', 'kho', 'sl', 'stock', 'quantity', 'qty'],
      'Để trống = 0 khi thêm mới, giữ nguyên khi cập nhật.'),
  ImportColumn(
      'category',
      'Danh mục',
      ['danh muc', 'loai', 'nhom', 'nhom hang', 'category'],
      'Tên danh mục. Danh mục chưa có sẽ được tạo mới.'),
  ImportColumn(
      'description',
      'Mô tả',
      ['mo ta', 'mo ta san pham', 'chi tiet', 'noi dung', 'description'],
      'Không bắt buộc.'),
  ImportColumn(
      'image',
      'Ảnh chính',
      [
        'anh chinh',
        'anh',
        'hinh',
        'hinh anh',
        'link anh',
        'image',
        'image url',
        'photo'
      ],
      'Dán ảnh vào ô, ghi tên file ảnh hoặc đường dẫn https://.'),
  ImportColumn(
      'images',
      'Ảnh khác',
      [
        'anh khac',
        'anh phu',
        'hinh khac',
        'anh bo sung',
        'them anh',
        'images',
        'gallery'
      ],
      'Tối đa 8 ảnh, mỗi ảnh một dòng trong ô (hoặc cách nhau bởi dấu phẩy). Ảnh dán thêm trên cùng dòng cũng được tính.'),
  _active,
];

const _accents = {
  'a': 'àáạảãâầấậẩẫăằắặẳẵ',
  'e': 'èéẹẻẽêềếệểễ',
  'i': 'ìíịỉĩ',
  'o': 'òóọỏõôồốộổỗơờớợởỡ',
  'u': 'ùúụủũưừứựửữ',
  'y': 'ỳýỵỷỹ',
  'd': 'đ',
};
final _plain = {
  for (final entry in _accents.entries)
    for (final rune in entry.value.runes) rune: entry.key
};

/// Lower case, no Vietnamese accents, words separated by single spaces.
String foldText(String value) {
  final out = StringBuffer();
  for (final rune in value.toLowerCase().runes) {
    if (rune >= 0x300 && rune <= 0x36F) continue; // combining accents
    out.write(_plain[rune] ?? String.fromCharCode(rune));
  }
  return out
      .toString()
      .replaceAll(RegExp(r'\([^)]*\)'), ' ')
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .trim();
}

/// Parses 25000, 25.000, 25,000, 25.000đ, 25k or 1,5tr. Null when it is not
/// a whole amount.
int? parseAmount(String raw) {
  var text = raw.toLowerCase().replaceAll(RegExp(r'\s'), '');
  text = text.replaceAll(RegExp(r'(vnđ|vnd|đồng|dong|₫|đ|d)$'), '');
  var factor = 1;
  if (text.endsWith('k')) {
    factor = 1000;
    text = text.substring(0, text.length - 1);
  } else if (text.endsWith('tr')) {
    factor = 1000000;
    text = text.substring(0, text.length - 2);
  }
  if (RegExp(r'^-?\d{1,3}([.,]\d{3})+$').hasMatch(text)) {
    text = text.replaceAll(RegExp('[.,]'), '');
  }
  final number = double.tryParse(text.replaceAll(',', '.'));
  if (number == null || !number.isFinite) return null;
  final value = number * factor;
  return value == value.roundToDouble() && value.abs() < 1e13
      ? value.round()
      : null;
}

bool? parseFlag(String raw) {
  final text = foldText(raw);
  if (const {
        'co',
        'x',
        '1',
        'true',
        'yes',
        'y',
        'hien',
        'hien thi',
        'dang ban',
        'ban',
        'bat',
        'on',
        'active',
        'v'
      }.contains(text) ||
      raw.trim() == '✓') {
    return true;
  }
  if (const {
    'khong',
    '0',
    'false',
    'no',
    'n',
    'an',
    'tat',
    'off',
    'ngung ban',
    'ngung',
    'inactive',
    'het'
  }.contains(text)) {
    return false;
  }
  return null;
}

/// A photo for a row: bytes to upload, or an address already usable.
class ImportPhoto {
  const ImportPhoto.bytes(Uint8List this.bytes, this.label) : url = null;
  const ImportPhoto.url(String this.url)
      : bytes = null,
        label = url;
  final Uint8List? bytes;
  final String? url;
  final String label;
}

class ImportItem {
  ImportItem(this.line);
  final int line;

  /// Values for the server, apart from photos.
  final fields = <String, Object?>{};
  ImportPhoto? photo;
  final gallery = <ImportPhoto>[];
  bool galleryColumn = false;

  /// 'cutout' or 'round' when the sheet says so; null lets the app decide.
  String? shape;
  final errors = <String>[];

  // Filled in by the server's preview and the import.
  String? action;
  int? id;
  final uploaded = <Uint8List, String>{};

  String get title {
    final name = fields['name'];
    if (name is String && name.isNotEmpty) return name;
    return fields['id'] != null ? 'Mã ${fields['id']}' : 'Dòng $line';
  }

  bool get hasLocalPhotos =>
      photo?.bytes != null || gallery.any((photo) => photo.bytes != null);
  bool get ok => errors.isEmpty;

  /// Whether the uploaded charm photo had its background removed.
  bool? cutout;

  String? _address(ImportPhoto? photo) =>
      photo == null ? null : photo.url ?? uploaded[photo.bytes];

  /// The row for the server. Photos still on the device (not uploaded yet)
  /// are left out, which is what the preview sends.
  Map<String, Object?> payload() {
    final image = _address(photo);
    final images = [for (final photo in gallery) _address(photo)];
    return {
      'line': line,
      ...fields,
      if (image != null) 'image_url': image,
      if (photo?.bytes != null && cutout != null)
        'shape': cutout! ? 'cutout' : 'round'
      else if (shape != null)
        'shape': shape,
      if (galleryColumn && !images.contains(null)) 'images': images,
    };
  }
}

class ImportPlan {
  ImportPlan(this.sheet, this.kind, this.columns, this.ignored, this.items);
  final ImportSheet sheet;
  final ImportKind kind;

  /// Column key → the header it was read from.
  final Map<String, String> columns;
  final List<String> ignored;
  final List<ImportItem> items;
}

final _uploadedPath = RegExp(r'^/uploads/[a-f0-9]{32}\.(jpg|png|webp)$');

/// Matches the sheet's headers to columns and reads every row.
ImportPlan planImport(ImportSheet sheet, ImportKind kind) {
  final columns = kind.columns;
  final found = <String, int>{};
  final ignored = <String>[];
  for (final (index, header) in sheet.headers.indexed) {
    if (header.isEmpty) continue;
    final folded = foldText(header);
    final column = columns
        .where((column) =>
            !found.containsKey(column.key) &&
            (column.aliases.contains(folded) ||
                foldText(column.label) == folded))
        .firstOrNull;
    if (column == null) {
      ignored.add(header);
    } else {
      found[column.key] = index;
    }
  }
  if (!found.containsKey('name') && !found.containsKey('id')) {
    throw ImportException(
        'Không thấy cột Tên ở dòng tiêu đề (dòng đầu tiên của bảng). '
        'Tiêu đề cần có ví dụ: ${columns.skip(1).take(4).map((c) => c.label).join(' | ')}. '
        'Bấm "Tải file mẫu" để có sẵn các cột.');
  }

  ImportPhoto? resolve(String text, ImportItem item, String label) {
    final value = text.trim();
    if (value.isEmpty) return null;
    if (_uploadedPath.hasMatch(value)) return ImportPhoto.url(value);
    final uri = Uri.tryParse(value);
    if (uri != null && uri.scheme == 'https' && uri.host.isNotEmpty) {
      return ImportPhoto.url(value);
    }
    if (uri != null && uri.scheme == 'http') {
      item.errors.add('$label: đường dẫn ảnh phải bắt đầu bằng https://');
      return null;
    }
    final name = baseName(value).toLowerCase();
    var bytes = sheet.files[name];
    if (bytes == null && !name.contains('.')) {
      final match = sheet.files.keys
          .where((file) => file.substring(0, file.lastIndexOf('.')) == name)
          .firstOrNull;
      bytes = match == null ? null : sheet.files[match];
    }
    if (bytes == null) {
      item.errors.add(
          '$label: không tìm thấy ảnh "$value". Hãy chọn ảnh cùng lúc với bảng tính hoặc nén chung thành ZIP.');
      return null;
    }
    return ImportPhoto.bytes(bytes, baseName(value));
  }

  final items = <ImportItem>[];
  for (final row in sheet.rows) {
    final item = ImportItem(row.line);
    String cell(String key) =>
        found.containsKey(key) ? row.cell(found[key]!).trim() : '';
    final labels = {for (final column in columns) column.key: column.label};

    final id = cell('id');
    if (id.isNotEmpty) {
      final value = parseAmount(id);
      value != null && value > 0
          ? item.fields['id'] = value
          : item.errors.add('Mã "$id" không phải số.');
    }
    if (cell('name').isNotEmpty) item.fields['name'] = cell('name');
    for (final key in ['price', 'stock', 'sort_order']) {
      if (!found.containsKey(key)) continue;
      final text = cell(key);
      if (text.isEmpty) {
        // An empty Tồn kho means "unlimited" for charms.
        if (key == 'stock' && kind == ImportKind.charms) {
          item.fields['stock'] = null;
        }
        continue;
      }
      final value = parseAmount(text);
      value == null
          ? item.errors.add('${labels[key]} "$text" không phải số.')
          : item.fields[key] = value;
    }
    if (cell('is_active').isNotEmpty) {
      final value = parseFlag(cell('is_active'));
      value == null
          ? item.errors.add(
              'Hiển thị "${cell('is_active')}" không rõ; hãy ghi Có hoặc Không.')
          : item.fields['is_active'] = value;
    }
    for (final key in ['description', 'category', 'group_name']) {
      if (cell(key).isNotEmpty) item.fields[key] = cell(key);
    }
    if (cell('color').isNotEmpty) {
      final color = cell('color');
      item.fields['color'] =
          RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(color) ? '#$color' : color;
    }
    if (cell('mount').isNotEmpty) {
      final mount = foldText(cell('mount'));
      if (const {'treo', 'charm treo', 'co khoen', 'dangle', 'mat day'}
          .contains(mount)) {
        item.fields['mount'] = 'dangle';
      } else if (const {'xo', 'charm xo', 'xo day', 'hat', 'bead'}
          .contains(mount)) {
        item.fields['mount'] = 'bead';
      } else {
        item.errors
            .add('Kiểu gắn "${cell('mount')}" không rõ; hãy ghi Treo hoặc Xỏ.');
      }
    }
    if (cell('kinds').isNotEmpty) {
      final text = foldText(cell('kinds'));
      if (const {'tat ca', 'moi mau', 'all'}.contains(text)) {
        item.fields['kinds'] = null;
      } else {
        final byName = {
          for (final entry in charmKindNames.entries)
            foldText(entry.value): entry.key,
          'day tui': 'bag_charm',
          'kep': 'hair_clip',
          'vong': 'bracelet',
        };
        final kinds = <String>{};
        for (final part in text.split(RegExp(r'[,;/\n]'))) {
          final name = part.trim();
          if (name.isEmpty) continue;
          final kind = byName[name];
          kind == null
              ? item.errors.add(
                  'Mẫu "$name" không có; hãy ghi ${charmKindNames.values.join(', ')}.')
              : kinds.add(kind);
        }
        if (kinds.isNotEmpty) item.fields['kinds'] = kinds.toList();
      }
    }
    if (cell('scale').isNotEmpty) {
      final text =
          cell('scale').replaceAll('%', '').replaceAll(',', '.').trim();
      final number = double.tryParse(text);
      // 80 and 80% mean 80%; 0.8 means the same.
      final scale =
          number == null ? null : (number > 3 ? number / 100 : number);
      if (scale == null || scale < .5 || scale > 2) {
        item.errors.add('Cỡ "${cell('scale')}" phải từ 50% đến 200%.');
      } else {
        item.fields['scale'] = double.parse(scale.toStringAsFixed(2));
      }
    }
    if (cell('shape').isNotEmpty) {
      final shape = foldText(cell('shape'));
      if (const {'tach nen', 'cutout', 'trong suot', 'png', 'cat nen'}
          .contains(shape)) {
        item.shape = 'cutout';
      } else if (const {'hat tron', 'tron', 'round', 'hat'}.contains(shape)) {
        item.shape = 'round';
      } else {
        item.errors.add(
            'Kiểu ảnh "${cell('shape')}" không rõ; hãy ghi Tách nền hoặc Hạt tròn.');
      }
    }

    // Photos pasted on the row come first, then the photo columns.
    final pasted = [
      for (final (index, bytes) in row.pictures.indexed)
        ImportPhoto.bytes(bytes,
            'Ảnh dán ở dòng ${row.line}${index == 0 ? '' : ' (${index + 1})'}')
    ];
    item.photo = resolve(cell('image'), item, labels['image']!);
    if (item.photo == null && pasted.isNotEmpty) {
      item.photo = pasted.removeAt(0);
    }
    if (kind == ImportKind.products) {
      item.galleryColumn = found.containsKey('images') || pasted.isNotEmpty;
      for (final part in cell('images').split(RegExp(r'[\n,;|]'))) {
        final photo = resolve(part, item, labels['images']!);
        if (photo != null) item.gallery.add(photo);
      }
      item.gallery.addAll(pasted);
      if (item.gallery.length > 8) {
        item.errors
            .add('Ảnh khác: tối đa 8 ảnh (đang có ${item.gallery.length}).');
      }
    }
    items.add(item);
  }
  return ImportPlan(
      sheet,
      kind,
      {
        for (final entry in found.entries) entry.key: sheet.headers[entry.value]
      },
      ignored,
      items);
}

String _flag(Object? value) =>
    value == true || value == 1 || value == '1' ? 'Có' : 'Không';

List<XlsxSheet> _withGuide(ImportKind kind, XlsxSheet data) => [
      data,
      XlsxSheet('Hướng dẫn', [
        ['Cột', 'Cách điền'],
        for (final column in kind.columns) [column.label, column.help],
        [],
        [
          'Ảnh',
          'Cách 1: chọn ô cột Ảnh → Chèn (Insert) → Ảnh → Đặt trong ô (Place in Cell). Ảnh nằm đè lên dòng cũng được.'
        ],
        [
          '',
          'Cách 2: ghi tên file ảnh (ví dụ tim-hong.jpg), rồi chọn file Excel cùng các ảnh, hoặc nén tất cả thành một file .zip.'
        ],
        ['', 'Cách 3: dán đường dẫn ảnh bắt đầu bằng https://'],
        if (kind == ImportKind.charms)
          [
            '',
            'Ảnh charm nên chụp trên giấy trắng hoặc nền trơn, đủ sáng: app tự tách nền để charm "treo" trên vòng.'
          ],
        [],
        [
          'Lưu ý',
          'Dòng đầu tiên của trang tính đầu tiên là tiêu đề cột; tên cột không phân biệt hoa thường hay dấu.'
        ],
        [
          '',
          'Có thể lưu thành .xlsx, .ods, .csv (CSV UTF-8) hoặc .json. Mỗi lần nhập tối đa $maxImportRows dòng.'
        ],
        ['', 'App luôn cho xem trước và báo lỗi từng dòng trước khi lưu.'],
      ], widths: const [
        16,
        100
      ]),
    ];

/// A blank sheet with the right headers and two sample rows.
Uint8List importTemplate(ImportKind kind) {
  final headers = [for (final column in kind.columns) column.label];
  final samples = kind == ImportKind.charms
      ? [
          [
            '',
            'Tim hồng',
            25000,
            10,
            'tim-hong.jpg',
            'Tách nền',
            1,
            'Có',
            '',
            'Treo',
            '100%'
          ],
          [
            '',
            'Ngôi sao vàng',
            '15.000',
            '',
            'https://example.com/sao.png',
            'Hạt tròn',
            2,
            'Có',
            '',
            'Xỏ',
            '80%'
          ],
        ]
      : [
          [
            '',
            'Vòng tay ngọc trai',
            149000,
            20,
            'Vòng tay',
            'Ngọc trai nước ngọt, dây co giãn.',
            'vong-ngoc-trai.jpg',
            'vong-ngoc-trai-2.jpg',
            'Có'
          ],
          [
            '',
            'Móc khóa gấu',
            '89k',
            15,
            'Móc khóa',
            '',
            'https://example.com/moc-gau.jpg',
            '',
            'Có'
          ],
        ];
  return buildXlsx(_withGuide(
      kind,
      XlsxSheet(kind.title, [
        headers,
        ...samples
      ], widths: [
        for (final header in headers) header.length < 8 ? 10 : header.length + 6
      ])));
}

/// The shop's current charms or products, ready to edit and import again.
Uint8List importExport(ImportKind kind, List<Map<String, dynamic>> records) {
  final headers = [for (final column in kind.columns) column.label];
  final rows = kind == ImportKind.charms
      ? [
          for (final charm in records)
            [
              charm['id'],
              charm['name'],
              num.tryParse('${charm['price']}'),
              charm['stock'],
              charm['image_url'] ?? '',
              charm['shape'] == 'cutout' ? 'Tách nền' : 'Hạt tròn',
              charm['sort_order'],
              _flag(charm['is_active']),
              charm['color'] ?? '',
              charm['mount'] == 'dangle' ? 'Treo' : 'Xỏ',
              '${((num.tryParse('${charm['scale'] ?? 1}') ?? 1) * 100).round()}%',
              charm['kinds'] is List
                  ? [
                      for (final kind in charm['kinds'] as List)
                        charmKindNames['$kind'] ?? '$kind'
                    ].join(', ')
                  : 'Tất cả',
              charm['group_name'] ?? '',
            ]
        ]
      : [
          for (final product in records)
            [
              product['id'],
              product['name'],
              num.tryParse('${product['price']}'),
              product['stock'],
              product['category'] ?? '',
              product['description'] ?? '',
              product['image_url'] ?? '',
              ((product['images'] as List?) ?? const []).join('\n'),
              _flag(product['is_active']),
            ]
        ];
  return buildXlsx(_withGuide(
      kind,
      XlsxSheet(kind.title, [
        headers,
        ...rows
      ], widths: [
        for (final header in headers)
          header.startsWith('Mô tả') || header.startsWith('Ảnh')
              ? 36
              : header.length + 8
      ])));
}
