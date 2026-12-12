import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

/// A file the admin picked: a spreadsheet, a ZIP or a loose photo.
class ImportFile {
  const ImportFile(this.name, this.bytes);
  final String name;
  final Uint8List bytes;
}

class ImportException implements Exception {
  const ImportException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// One row under the header, with its line number in the sheet and the
/// photos placed on it, left to right.
class SheetRow {
  SheetRow(this.line, this.cells, [List<Uint8List>? pictures])
      : pictures = pictures ?? [];
  final int line;
  final List<String> cells;
  final List<Uint8List> pictures;
  String cell(int index) => index < cells.length ? cells[index] : '';
}

class ImportSheet {
  ImportSheet(
      {required this.source,
      required this.headers,
      required this.rows,
      required this.files,
      this.warnings = const []});

  /// The spreadsheet's file name.
  final String source;
  final List<String> headers;
  final List<SheetRow> rows;

  /// Photos picked or zipped with the sheet, by lower-case file name.
  final Map<String, Uint8List> files;
  final List<String> warnings;
}

const importTableExtensions = {
  'xlsx',
  'xlsm',
  'ods',
  'csv',
  'tsv',
  'txt',
  'json'
};
const importPhotoExtensions = {'jpg', 'jpeg', 'png', 'webp', 'gif', 'bmp'};
const maxImportRows = 500;
const _maxEntryBytes = 60 * 1024 * 1024;

String extensionOf(String name) {
  final dot = name.lastIndexOf('.');
  return dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
}

String baseName(String path) => path.split(RegExp(r'[\\/]')).last;

/// Reads the table and photos the admin picked. The first sheet of a
/// workbook is used and its first non-empty row is the header.
///
/// Pure Dart, so it can run in an isolate with `compute`.
ImportSheet readImport(List<ImportFile> picked) {
  final tables = <ImportFile>[];
  final files = <String, Uint8List>{};
  final warnings = <String>[];

  void add(ImportFile file, {bool zipped = false}) {
    final extension = extensionOf(file.name);
    if (extension == 'zip' && !zipped) {
      for (final entry in _unzip(file.bytes, 'File ZIP').files) {
        final name = entry.name;
        if (!entry.isFile ||
            name.startsWith('__MACOSX/') ||
            baseName(name).startsWith('.') ||
            entry.size > _maxEntryBytes) {
          continue;
        }
        add(ImportFile(name, entry.content), zipped: true);
      }
    } else if (importTableExtensions.contains(extension)) {
      tables.add(file);
    } else if (importPhotoExtensions.contains(extension)) {
      files[baseName(file.name).toLowerCase()] = file.bytes;
    } else if (extension == 'xls') {
      throw const ImportException(
          'File .xls (Excel 97–2003) chưa được hỗ trợ. Hãy mở bằng Excel rồi chọn Lưu thành → Sổ làm việc Excel (.xlsx).');
    } else if (!zipped) {
      warnings.add(
          'Bỏ qua "${baseName(file.name)}": không phải bảng tính hay ảnh.');
    }
  }

  for (final file in picked) {
    add(file);
  }
  if (tables.isEmpty) {
    throw const ImportException(
        'Chưa có bảng tính. Hãy chọn file Excel (.xlsx), .ods, .csv hoặc .json — có thể chọn kèm ảnh hoặc nén chung thành .zip.');
  }
  if (tables.length > 1) {
    throw ImportException(
        'Mỗi lần chỉ nhập một bảng tính (đang chọn: ${tables.map((t) => baseName(t.name)).join(', ')}).');
  }
  final table = tables.single;
  final grid = switch (extensionOf(table.name)) {
    'xlsx' || 'xlsm' => _readXlsx(table.bytes),
    'ods' => _readOds(table.bytes),
    'json' => _readJson(table.bytes, warnings),
    _ => _readDelimited(table.bytes, warnings),
  };

  final indexes = grid.rows.keys.toList()..sort();
  final headerAt = indexes.firstWhere(
      (index) => grid.rows[index]!.any((cell) => cell.isNotEmpty),
      orElse: () => -1);
  if (headerAt < 0) {
    throw const ImportException('Bảng tính đang trống.');
  }
  final headers = [for (final cell in grid.rows[headerAt]!) cell.trim()];
  final pictureRows = grid.pictures.keys.where((index) => index > headerAt);
  final rows = <SheetRow>[];
  for (final index
      in {...indexes.where((i) => i > headerAt), ...pictureRows}.toList()
        ..sort()) {
    final cells = grid.rows[index] ?? const <String>[];
    final pictures = [
      for (final picture
          in (grid.pictures[index] ?? <_Picture>[])
            ..sort((a, b) => a.column.compareTo(b.column)))
        picture.bytes
    ];
    if (cells.every((cell) => cell.isEmpty) && pictures.isEmpty) continue;
    rows.add(SheetRow(grid.lines[index] ?? index + 1, cells, pictures));
  }
  if (rows.isEmpty) {
    throw const ImportException(
        'Bảng tính chỉ có dòng tiêu đề, chưa có dòng dữ liệu nào.');
  }
  if (rows.length > maxImportRows) {
    throw ImportException(
        'Bảng có ${rows.length} dòng; mỗi lần nhập tối đa $maxImportRows dòng. Hãy chia thành nhiều file.');
  }
  return ImportSheet(
      source: baseName(table.name),
      headers: headers,
      rows: rows,
      files: files,
      warnings: warnings);
}

class _Picture {
  const _Picture(this.column, this.bytes);
  final int column;
  final Uint8List bytes;
}

/// Cell text by row index (0-based), the photos placed on each row and,
/// for text files, the line each record started on.
class _Grid {
  final rows = <int, List<String>>{};
  final pictures = <int, List<_Picture>>{};
  final lines = <int, int>{};

  void set(int row, int column, String value) {
    if (value.isEmpty && !rows.containsKey(row)) return;
    final cells = rows.putIfAbsent(row, () => []);
    while (cells.length <= column) {
      cells.add('');
    }
    cells[column] = value;
  }

  void picture(int row, int column, Uint8List? bytes) {
    if (bytes == null || bytes.isEmpty) return;
    rows.putIfAbsent(row, () => []);
    pictures.putIfAbsent(row, () => []).add(_Picture(column, bytes));
  }
}

Archive _unzip(Uint8List bytes, String what) {
  try {
    return ZipDecoder().decodeBytes(bytes);
  } catch (_) {
    throw ImportException('$what bị lỗi hoặc không đúng định dạng.');
  }
}

String? _attr(XmlElement element, String local) {
  for (final attribute in element.attributes) {
    if (attribute.name.local == local) return attribute.value;
  }
  return null;
}

Iterable<XmlElement> _named(XmlNode node, String local) =>
    node.descendantElements.where((element) => element.localName == local);

XmlElement? _child(XmlElement element, String local) {
  for (final child in element.childElements) {
    if (child.localName == local) return child;
  }
  return null;
}

/// Joins a relationship target to the folder of the part that points to it.
String _resolve(String folder, String target) {
  if (target.startsWith('/')) return target.substring(1);
  final parts = folder.isEmpty ? <String>[] : folder.split('/');
  for (final part in target.split('/')) {
    if (part == '..') {
      if (parts.isNotEmpty) parts.removeLast();
    } else if (part != '.' && part.isNotEmpty) {
      parts.add(part);
    }
  }
  return parts.join('/');
}

/// Cell numbers keep their digits: 25000.0 becomes "25000".
String _number(String value) {
  final number = double.tryParse(value);
  if (number == null || !number.isFinite) return value;
  if (number == number.truncateToDouble() && number.abs() < 1e15) {
    return number.toInt().toString();
  }
  return value;
}

int _columnIndex(String reference) {
  var column = 0;
  for (final unit in reference.toUpperCase().codeUnits) {
    if (unit < 65 || unit > 90) break;
    column = column * 26 + unit - 64;
  }
  return column - 1;
}

final _dispImg = RegExp(r'DISPIMG\(\s*"([^"]+)"');

_Grid _readXlsx(Uint8List bytes) {
  final zip = _unzip(bytes, 'File Excel');
  Uint8List? read(String path) => zip.findFile(path)?.content;
  XmlDocument? parse(String path) {
    final data = read(path);
    if (data == null) return null;
    try {
      return XmlDocument.parse(utf8.decode(data, allowMalformed: true));
    } on XmlException {
      throw const ImportException(
          'File Excel bị lỗi. Hãy mở và lưu lại rồi thử lần nữa.');
    }
  }

  // Relationship id → part path, for the part at [path].
  Map<String, String> relations(String path) {
    final slash = path.lastIndexOf('/');
    final folder = slash < 0 ? '' : path.substring(0, slash);
    final document = parse(
        '${folder.isEmpty ? '' : '$folder/'}_rels/${baseName(path)}.rels');
    if (document == null) return {};
    return {
      for (final relation in _named(document, 'Relationship'))
        if (_attr(relation, 'TargetMode') != 'External')
          _attr(relation, 'Id') ?? '':
              _resolve(folder, _attr(relation, 'Target') ?? ''),
    };
  }

  String? typed(String path, String suffix) {
    final slash = path.lastIndexOf('/');
    final folder = slash < 0 ? '' : path.substring(0, slash);
    final document = parse(
        '${folder.isEmpty ? '' : '$folder/'}_rels/${baseName(path)}.rels');
    if (document == null) return null;
    for (final relation in _named(document, 'Relationship')) {
      if ((_attr(relation, 'Type') ?? '').endsWith(suffix)) {
        return _resolve(folder, _attr(relation, 'Target') ?? '');
      }
    }
    return null;
  }

  final workbook = parse('xl/workbook.xml');
  if (workbook == null) {
    throw const ImportException(
        'Không đọc được file Excel này. Hãy lưu lại dạng .xlsx rồi thử lần nữa.');
  }
  final firstSheet = _named(workbook, 'sheet').firstOrNull;
  final sheetPath = firstSheet == null
      ? null
      : relations('xl/workbook.xml')[_attr(firstSheet, 'id') ?? ''];
  final sheet = sheetPath == null ? null : parse(sheetPath);
  if (sheet == null) {
    throw const ImportException('File Excel không có trang tính.');
  }

  final shared = <String>[];
  final sharedDocument = parse(
      typed('xl/workbook.xml', '/sharedStrings') ?? 'xl/sharedStrings.xml');
  if (sharedDocument != null) {
    for (final item in _named(sharedDocument, 'si')) {
      final text = StringBuffer();
      for (final part in _named(item, 't')) {
        final phonetic = part.ancestors
            .any((node) => node is XmlElement && node.localName == 'rPh');
        if (!phonetic) text.write(part.innerText);
      }
      shared.add(text.toString());
    }
  }

  final pictures = _XlsxPictures(read, parse, relations);
  final grid = _Grid();
  var nextRow = 0;
  for (final row in _named(sheet, 'row')) {
    final rowIndex = int.tryParse(_attr(row, 'r') ?? '') == null
        ? nextRow
        : int.parse(_attr(row, 'r')!) - 1;
    nextRow = rowIndex + 1;
    var nextColumn = 0;
    for (final cell in row.childElements.where((e) => e.localName == 'c')) {
      final reference = _attr(cell, 'r');
      final column = reference == null ? nextColumn : _columnIndex(reference);
      nextColumn = column + 1;
      final type = _attr(cell, 't');
      final raw = _child(cell, 'v')?.innerText ?? '';
      final formula = _child(cell, 'f')?.innerText ?? '';
      final valueMetadata = int.tryParse(_attr(cell, 'vm') ?? '');
      final wps = _dispImg.firstMatch(formula)?.group(1);
      if (valueMetadata != null || wps != null) {
        // A photo placed in the cell (Excel 365 "Place in cell", or WPS).
        final picture =
            wps != null ? pictures.wps(wps) : pictures.inCell(valueMetadata!);
        if (picture != null) {
          grid.picture(rowIndex, column, picture);
          continue;
        }
      }
      final value = switch (type) {
        's' => (int.tryParse(raw) ?? -1) >= 0 && int.parse(raw) < shared.length
            ? shared[int.parse(raw)]
            : '',
        'inlineStr' => _named(cell, 't').map((t) => t.innerText).join(),
        'b' => raw == '1' ? 'TRUE' : 'FALSE',
        'e' => '',
        'str' => raw,
        _ => _number(raw),
      };
      grid.set(rowIndex, column, value.trim());
    }
  }

  // Photos floating over the sheet belong to the row of their top-left corner.
  final drawingPath = typed(sheetPath!, '/drawing');
  if (drawingPath != null) {
    final drawing = parse(drawingPath);
    final media = relations(drawingPath);
    final seen = <String>{};
    if (drawing != null) {
      for (final anchor in drawing.descendantElements.where((e) =>
          e.localName == 'twoCellAnchor' || e.localName == 'oneCellAnchor')) {
        final from = _child(anchor, 'from');
        final row = int.tryParse(
            from == null ? '' : _child(from, 'row')?.innerText.trim() ?? '');
        final column = int.tryParse(from == null
                ? ''
                : _child(from, 'col')?.innerText.trim() ?? '') ??
            0;
        final blip = _named(anchor, 'blip').firstOrNull;
        final path = blip == null ? null : media[_attr(blip, 'embed') ?? ''];
        if (row == null || path == null || !seen.add('$row:$column:$path')) {
          continue;
        }
        grid.picture(row, column, read(path));
      }
    }
  }
  return grid;
}

/// Photos stored inside cells: Excel's rich values and WPS cell images.
class _XlsxPictures {
  _XlsxPictures(this.read, this.parse, this.relations);
  final Uint8List? Function(String) read;
  final XmlDocument? Function(String) parse;
  final Map<String, String> Function(String) relations;

  late final List<int?> _richValueOfMetadata = () {
    final metadata = parse('xl/metadata.xml');
    if (metadata == null) return <int?>[];
    // valueMetadata → futureMetadata "XLRICHVALUE" → rich value index.
    final future = _named(metadata, 'futureMetadata')
        .where((e) => _attr(e, 'name') == 'XLRICHVALUE')
        .firstOrNull;
    final richValues = [
      for (final block
          in future?.childElements.where((e) => e.localName == 'bk') ??
              const <XmlElement>[])
        int.tryParse(
            _attr(_named(block, 'rvb').firstOrNull ?? block, 'i') ?? '')
    ];
    final valueMetadata = _named(metadata, 'valueMetadata').firstOrNull;
    if (valueMetadata == null) return richValues;
    return [
      for (final block
          in valueMetadata.childElements.where((e) => e.localName == 'bk'))
        () {
          final record = _named(block, 'rc').firstOrNull;
          final index =
              int.tryParse(record == null ? '' : _attr(record, 'v') ?? '');
          return index != null && index < richValues.length
              ? richValues[index]
              : index;
        }()
    ];
  }();

  late final List<String?> _richImages = () {
    final values = parse('xl/richData/rdrichvalue.xml');
    final relationList = parse('xl/richData/richValueRel.xml');
    if (values == null || relationList == null) return <String?>[];
    final targets = relations('xl/richData/richValueRel.xml');
    final imageRelations = [
      for (final relation in _named(relationList, 'rel'))
        targets[_attr(relation, 'id') ?? '']
    ];
    // Where the image's relation number sits among each structure's keys.
    final structures = parse('xl/richData/rdrichvaluestructure.xml');
    final keyPositions = [
      if (structures != null)
        for (final structure in _named(structures, 's'))
          () {
            final keys =
                _named(structure, 'k').map((k) => _attr(k, 'n') ?? '').toList();
            final position = keys.indexOf('_rvRel:LocalImageIdentifier');
            return position < 0 ? 0 : position;
          }()
    ];
    return [
      for (final value in _named(values, 'rv'))
        () {
          final structure = int.tryParse(_attr(value, 's') ?? '') ?? 0;
          final position =
              structure < keyPositions.length ? keyPositions[structure] : 0;
          final fields =
              value.childElements.where((e) => e.localName == 'v').toList();
          if (position >= fields.length) return null;
          final relation = int.tryParse(fields[position].innerText.trim());
          return relation != null && relation < imageRelations.length
              ? imageRelations[relation]
              : null;
        }()
    ];
  }();

  late final Map<String, String> _wpsImages = () {
    final document = parse('xl/cellimages.xml');
    if (document == null) return <String, String>{};
    final targets = relations('xl/cellimages.xml');
    return {
      for (final picture in _named(document, 'pic'))
        if (_named(picture, 'cNvPr').firstOrNull case final properties?)
          if (_named(picture, 'blip').firstOrNull case final blip?)
            if (targets[_attr(blip, 'embed') ?? ''] case final path?)
              _attr(properties, 'name') ?? '': path,
    };
  }();

  Uint8List? inCell(int valueMetadata) {
    final metadataIndex = valueMetadata - 1;
    final richIndex =
        metadataIndex >= 0 && metadataIndex < _richValueOfMetadata.length
            ? _richValueOfMetadata[metadataIndex]
            : metadataIndex;
    if (richIndex == null || richIndex < 0 || richIndex >= _richImages.length) {
      return null;
    }
    final path = _richImages[richIndex];
    return path == null ? null : read(path);
  }

  Uint8List? wps(String id) {
    final path = _wpsImages[id];
    return path == null ? null : read(path);
  }
}

_Grid _readOds(Uint8List bytes) {
  final zip = _unzip(bytes, 'File ODS');
  final content = zip.findFile('content.xml')?.content;
  if (content == null) {
    throw const ImportException('Không đọc được file .ods này.');
  }
  final XmlDocument document;
  try {
    document = XmlDocument.parse(utf8.decode(content, allowMalformed: true));
  } on XmlException {
    throw const ImportException('File .ods bị lỗi.');
  }
  final table = _named(document, 'table').firstOrNull;
  final grid = _Grid();
  if (table == null) return grid;
  var rowIndex = 0;
  for (final row in _named(table, 'table-row')) {
    final repeat = int.tryParse(_attr(row, 'number-rows-repeated') ?? '') ?? 1;
    final values = <int, String>{};
    final photos = <int, Uint8List>{};
    var column = 0;
    for (final cell in row.childElements.where((e) =>
        e.localName == 'table-cell' || e.localName == 'covered-table-cell')) {
      final span =
          int.tryParse(_attr(cell, 'number-columns-repeated') ?? '') ?? 1;
      final type = _attr(cell, 'value-type');
      final text = switch (type) {
        'float' ||
        'percentage' ||
        'currency' =>
          _number(_attr(cell, 'value') ?? ''),
        'boolean' => _attr(cell, 'boolean-value') == 'true' ? 'TRUE' : 'FALSE',
        _ => cell.childElements
            .where((e) => e.localName == 'p')
            .map((p) => p.innerText)
            .join('\n'),
      }
          .trim();
      final image = _named(cell, 'image').firstOrNull;
      final href = image == null ? null : _attr(image, 'href');
      final photo =
          href == null ? null : zip.findFile(_resolve('', href))?.content;
      if (text.isNotEmpty || photo != null) {
        for (var i = 0; i < span && column + i < 200; i++) {
          if (text.isNotEmpty) values[column + i] = text;
          if (photo != null && i == 0) photos[column] = photo;
        }
      }
      column += span;
    }
    if (values.isEmpty && photos.isEmpty) {
      rowIndex += repeat;
      continue;
    }
    for (var copy = 0; copy < repeat && copy <= maxImportRows; copy++) {
      for (final entry in values.entries) {
        grid.set(rowIndex, entry.key, entry.value);
      }
      for (final entry in photos.entries) {
        grid.picture(rowIndex, entry.key, entry.value);
      }
      rowIndex++;
    }
  }
  return grid;
}

String _decodeText(Uint8List bytes, List<String> warnings) {
  if (bytes.length >= 2 &&
      ((bytes[0] == 0xFF && bytes[1] == 0xFE) ||
          (bytes[0] == 0xFE && bytes[1] == 0xFF))) {
    // UTF-16, e.g. Excel's "Unicode Text".
    final little = bytes[0] == 0xFF;
    final units = <int>[
      for (var i = 2; i + 1 < bytes.length; i += 2)
        little ? bytes[i] | bytes[i + 1] << 8 : bytes[i] << 8 | bytes[i + 1]
    ];
    return String.fromCharCodes(units);
  }
  var start = 0;
  if (bytes.length >= 3 &&
      bytes[0] == 0xEF &&
      bytes[1] == 0xBB &&
      bytes[2] == 0xBF) {
    start = 3;
  }
  try {
    return utf8.decode(bytes.sublist(start));
  } on FormatException {
    warnings.add(
        'File không lưu bằng UTF-8 nên chữ có dấu có thể bị lỗi. Trong Excel hãy chọn Lưu thành → "CSV UTF-8".');
    return latin1.decode(bytes.sublist(start));
  }
}

_Grid _readDelimited(Uint8List bytes, List<String> warnings) {
  final text = _decodeText(bytes, warnings);
  // The separator is whichever of , ; or tab appears most on the first line.
  final firstLine = text.split('\n').first;
  var delimiter = ',';
  var best = 0;
  for (final candidate in [',', ';', '\t']) {
    final count = candidate.allMatches(firstLine).length;
    if (count > best) {
      best = count;
      delimiter = candidate;
    }
  }
  final grid = _Grid();
  var row = 0, column = 0, line = 1, rowLine = 1;
  var field = StringBuffer();
  var quoted = false, any = false;
  void endField() {
    grid.set(row, column, field.toString().trim());
    grid.lines[row] = rowLine;
    field = StringBuffer();
    column++;
    any = true;
  }

  void endRow() {
    if (any || field.isNotEmpty) endField();
    row++;
    column = 0;
    any = false;
    rowLine = line;
  }

  for (var i = 0; i < text.length; i++) {
    final char = text[i];
    if (quoted) {
      if (char == '"') {
        if (i + 1 < text.length && text[i + 1] == '"') {
          field.write('"');
          i++;
        } else {
          quoted = false;
        }
      } else {
        if (char == '\n') line++;
        field.write(char);
      }
    } else if (char == '"' && field.isEmpty) {
      quoted = true;
    } else if (char == delimiter) {
      endField();
    } else if (char == '\n') {
      line++;
      endRow();
    } else if (char != '\r') {
      field.write(char);
    }
  }
  endRow();
  return grid;
}

String _jsonCell(Object? value) => switch (value) {
      null => '',
      num number => _number('$number'),
      bool flag => flag ? 'TRUE' : 'FALSE',
      List list => list.map(_jsonCell).join('\n'),
      Map map => jsonEncode(map),
      _ => '$value'.trim(),
    };

_Grid _readJson(Uint8List bytes, List<String> warnings) {
  Object? data;
  try {
    data = jsonDecode(_decodeText(bytes, warnings));
  } on FormatException {
    throw const ImportException('File JSON không hợp lệ.');
  }
  // A list of objects, or an object holding one (e.g. {"data": [...]}).
  if (data is Map) {
    data = data.values.firstWhere((value) => value is List, orElse: () => null);
  }
  if (data is! List || data.any((item) => item is! Map)) {
    throw const ImportException(
        'File JSON cần là một danh sách, mỗi phần tử có các trường như "Tên", "Giá"…');
  }
  final headers = <String>[];
  for (final item in data.cast<Map>()) {
    for (final key in item.keys) {
      if (!headers.contains('$key')) headers.add('$key');
    }
  }
  final grid = _Grid();
  for (final (column, header) in headers.indexed) {
    grid.set(0, column, header);
  }
  for (final (index, item) in data.cast<Map>().indexed) {
    for (final (column, header) in headers.indexed) {
      grid.set(index + 1, column, _jsonCell(item[header]));
    }
    // Errors point at the item's position, counting the first one as line 2.
    grid.lines[index + 1] = index + 2;
  }
  return grid;
}
