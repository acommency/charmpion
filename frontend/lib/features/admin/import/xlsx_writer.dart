import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';

/// One worksheet: the first row is the header, drawn bold with the top
/// row frozen.
class XlsxSheet {
  const XlsxSheet(this.name, this.rows, {this.widths = const []});
  final String name;
  final List<List<Object?>> rows;

  /// Column widths in characters; columns without one use Excel's default.
  final List<double> widths;
}

String _escape(String value) => value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    // Characters XML 1.0 does not allow.
    .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '');

String _column(int index) {
  var name = '';
  for (var n = index + 1; n > 0; n = (n - 1) ~/ 26) {
    name = String.fromCharCode(65 + (n - 1) % 26) + name;
  }
  return name;
}

String _sheetXml(XlsxSheet sheet) {
  final out = StringBuffer(
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
      '<sheetViews><sheetView workbookViewId="0">'
      '<pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/>'
      '</sheetView></sheetViews>');
  if (sheet.widths.isNotEmpty) {
    out.write('<cols>');
    for (final (index, width) in sheet.widths.indexed) {
      out.write(
          '<col min="${index + 1}" max="${index + 1}" width="$width" customWidth="1"/>');
    }
    out.write('</cols>');
  }
  out.write('<sheetData>');
  for (final (rowIndex, row) in sheet.rows.indexed) {
    out.write('<row r="${rowIndex + 1}">');
    for (final (columnIndex, value) in row.indexed) {
      if (value == null || value == '') continue;
      final reference = '${_column(columnIndex)}${rowIndex + 1}';
      final style = rowIndex == 0 ? ' s="1"' : ' s="2"';
      if (value is num && value.isFinite) {
        out.write('<c r="$reference"$style><v>$value</v></c>');
      } else {
        out.write('<c r="$reference"$style t="inlineStr"><is>'
            '<t xml:space="preserve">${_escape('$value')}</t></is></c>');
      }
    }
    out.write('</row>');
  }
  out.write('</sheetData></worksheet>');
  return out.toString();
}

/// Builds an .xlsx workbook that Excel, Google Sheets, LibreOffice and WPS
/// open, with text kept as typed (Vietnamese included).
Uint8List buildXlsx(List<XlsxSheet> sheets) {
  final archive = Archive();
  void add(String path, String content) =>
      archive.addFile(ArchiveFile.bytes(path, utf8.encode(content)));

  const xml = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>';
  add(
      '[Content_Types].xml',
      '$xml<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
          '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
          '<Default Extension="xml" ContentType="application/xml"/>'
          '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
          '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
          '${[
        for (var i = 1; i <= sheets.length; i++)
          '<Override PartName="/xl/worksheets/sheet$i.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
      ].join()}</Types>');
  add(
      '_rels/.rels',
      '$xml<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
          '</Relationships>');
  final names = <String>{};
  add(
      'xl/workbook.xml',
      '$xml<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
          'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets>'
          '${[
        for (final (index, sheet) in sheets.indexed)
          () {
            // Sheet names: at most 31 characters, unique, without []:*?/\
            var name = sheet.name.replaceAll(RegExp(r'[\[\]:*?/\\]'), ' ');
            name = name.length > 31 ? name.substring(0, 31) : name;
            if (name.trim().isEmpty || !names.add(name)) {
              name = 'Sheet${index + 1}';
            }
            return '<sheet name="${_escape(name)}" sheetId="${index + 1}" r:id="rId${index + 1}"/>';
          }()
      ].join()}</sheets></workbook>');
  add(
      'xl/_rels/workbook.xml.rels',
      '$xml<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          '${[
        for (var i = 1; i <= sheets.length; i++)
          '<Relationship Id="rId$i" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet$i.xml"/>'
      ].join()}'
          '<Relationship Id="rId${sheets.length + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
          '</Relationships>');
  // Styles: 0 default, 1 header (bold on pink), 2 body (wrapped, top aligned).
  add(
      'xl/styles.xml',
      '$xml<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
          '<fonts count="2"><font><sz val="11"/><name val="Calibri"/></font>'
          '<font><b/><sz val="11"/><name val="Calibri"/></font></fonts>'
          '<fills count="3"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill>'
          '<fill><patternFill patternType="solid"><fgColor rgb="FFFFE3E8"/><bgColor indexed="64"/></patternFill></fill></fills>'
          '<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>'
          '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
          '<cellXfs count="3"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
          '<xf numFmtId="0" fontId="1" fillId="2" borderId="0" xfId="0" applyFont="1" applyFill="1"/>'
          '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0" applyAlignment="1"><alignment vertical="top" wrapText="1"/></xf>'
          '</cellXfs><cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>'
          '</styleSheet>');
  for (final (index, sheet) in sheets.indexed) {
    add('xl/worksheets/sheet${index + 1}.xml', _sheetXml(sheet));
  }
  return ZipEncoder().encodeBytes(archive);
}
