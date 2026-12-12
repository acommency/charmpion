import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:charmpion/features/admin/import/import_columns.dart';
import 'package:charmpion/features/admin/import/sheet_reader.dart';
import 'package:charmpion/features/admin/import/xlsx_writer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

Uint8List png(int red) => img.encodePng(
    img.Image(width: 4, height: 4)..clear(img.ColorRgb8(red, 10, 10)));

Uint8List zip(Map<String, Object> parts) {
  final archive = Archive();
  for (final MapEntry(:key, :value) in parts.entries) {
    archive.addFile(ArchiveFile.bytes(
        key, value is String ? utf8.encode(value) : value as List<int>));
  }
  return ZipEncoder().encodeBytes(archive);
}

/// A workbook whose first sheet has the given XML rows, plus extra parts.
Uint8List workbook(String rows, Map<String, Object> extra) => zip({
      'xl/workbook.xml':
          '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets><sheet name="Charm" sheetId="1" r:id="rId1"/></sheets></workbook>',
      'xl/_rels/workbook.xml.rels':
          '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/><Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/sharedStrings" Target="sharedStrings.xml"/></Relationships>',
      'xl/sharedStrings.xml':
          '<sst xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><si><t>Tên charm</t></si><si><r><t>Giá</t></r><r><t xml:space="preserve"> (₫)</t></r></si><si><t>Ảnh</t></si><si><t>Bướm</t><rPh><t>ブ</t></rPh></si></sst>',
      'xl/worksheets/sheet1.xml':
          '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>'
              '<row r="1"><c r="A1" t="s"><v>0</v></c><c r="B1" t="s"><v>1</v></c><c r="C1" t="s"><v>2</v></c></row>'
              '$rows</sheetData></worksheet>',
      ...extra,
    });

ImportPlan plan(List<ImportFile> files, [ImportKind kind = ImportKind.charms]) =>
    planImport(readImport(files), kind);

void main() {
  test('amounts, flags and headers are read the way shop owners type them', () {
    expect(parseAmount('25000'), 25000);
    expect(parseAmount('25.000'), 25000);
    expect(parseAmount('25,000đ'), 25000);
    expect(parseAmount('2.500.000 VNĐ'), 2500000);
    expect(parseAmount('25k'), 25000);
    expect(parseAmount('1,5tr'), 1500000);
    expect(parseAmount('25000.0'), 25000);
    expect(parseAmount('1.5'), isNull);
    expect(parseAmount('abc'), isNull);
    expect(parseFlag('Có'), isTrue);
    expect(parseFlag('ẨN'), isFalse);
    expect(parseFlag('maybe'), isNull);
    expect(foldText('  Giá cộng thêm (₫) '), 'gia cong them');
    expect(foldText('Tồn_kho'), 'ton kho');
  });

  test('the template opens again with its sample rows and finds photos by file name', () {
    final template = importTemplate(ImportKind.charms);
    final result = plan([
      ImportFile('mau.xlsx', template),
      ImportFile('Tim-Hong.JPG', png(200)),
    ]);
    expect(result.columns.keys, containsAll(['id', 'name', 'price', 'stock', 'image', 'shape', 'sort_order', 'is_active']));
    expect(result.ignored, isEmpty);
    final [heart, star] = result.items;
    expect(heart.line, 2);
    expect(heart.fields, {'name': 'Tim hồng', 'price': 25000, 'stock': 10, 'sort_order': 1, 'is_active': true, 'mount': 'dangle', 'scale': 1.0});
    expect(heart.photo!.bytes, isNotNull);
    expect(heart.shape, 'cutout');
    expect(heart.ok, isTrue);
    expect(star.fields['price'], 15000);
    expect(star.fields['mount'], 'bead');
    expect(star.fields['scale'], .8);
    expect(star.fields.containsKey('stock'), isTrue);
    expect(star.fields['stock'], isNull, reason: 'empty Tồn kho = unlimited');
    expect(star.photo!.url, 'https://example.com/sao.png');
    expect(star.payload(), containsPair('shape', 'round'));

    final missing = plan([ImportFile('mau.xlsx', template)]).items.first;
    expect(missing.errors.single, contains('không tìm thấy ảnh "tim-hong.jpg"'));
  });

  test('photos floating over a row belong to that row', () {
    final file = workbook(
        '<row r="2"><c r="A2" t="s"><v>3</v></c><c r="B2"><v>18000.0</v></c></row>'
            '<row r="4"><c r="A4" t="inlineStr"><is><t>Sao</t></is></c><c r="B4" t="str"><v>12k</v></c></row>',
        {
          'xl/worksheets/_rels/sheet1.xml.rels':
              '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="d1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/drawing" Target="../drawings/drawing1.xml"/></Relationships>',
          'xl/drawings/drawing1.xml':
              '<xdr:wsDr xmlns:xdr="http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
                  '<xdr:twoCellAnchor><xdr:from><xdr:col>2</xdr:col><xdr:row>3</xdr:row></xdr:from><xdr:pic><xdr:blipFill><a:blip r:embed="p2"/></xdr:blipFill></xdr:pic></xdr:twoCellAnchor>'
                  '<xdr:oneCellAnchor><xdr:from><xdr:col>2</xdr:col><xdr:row>1</xdr:row></xdr:from><xdr:pic><xdr:blipFill><a:blip r:embed="p1"/></xdr:blipFill></xdr:pic></xdr:oneCellAnchor>'
                  '</xdr:wsDr>',
          'xl/drawings/_rels/drawing1.xml.rels':
              '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="p1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="../media/image1.png"/><Relationship Id="p2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="../media/image2.png"/></Relationships>',
          'xl/media/image1.png': png(1),
          'xl/media/image2.png': png(2),
        });
    final result = plan([ImportFile('charm.xlsx', file)]);
    expect(result.columns, {'name': 'Tên charm', 'price': 'Giá (₫)', 'image': 'Ảnh'});
    final [butterfly, star] = result.items;
    expect(butterfly.fields, {'name': 'Bướm', 'price': 18000});
    expect(butterfly.photo!.bytes, png(1));
    expect(star.line, 4);
    expect(star.fields, {'name': 'Sao', 'price': 12000});
    expect(star.photo!.bytes, png(2));
  });

  test('photos placed in cells by Excel 365 and by WPS are read', () {
    final excel = workbook(
        '<row r="2"><c r="A2" t="inlineStr"><is><t>Nơ</t></is></c><c r="B2"><v>9000</v></c><c r="C2" t="e" vm="2"><v>#VALUE!</v></c></row>'
            '<row r="3"><c r="A3" t="inlineStr"><is><t>Mây</t></is></c><c r="B3"><v>9000</v></c><c r="C3" t="e" vm="1"><v>#VALUE!</v></c></row>',
        {
          'xl/metadata.xml':
              '<metadata xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:xlrd="http://schemas.microsoft.com/office/spreadsheetml/2017/richdata">'
                  '<metadataTypes count="1"><metadataType name="XLRICHVALUE"/></metadataTypes>'
                  '<futureMetadata name="XLRICHVALUE" count="2"><bk><extLst><ext><xlrd:rvb i="0"/></ext></extLst></bk><bk><extLst><ext><xlrd:rvb i="1"/></ext></extLst></bk></futureMetadata>'
                  '<valueMetadata count="2"><bk><rc t="1" v="0"/></bk><bk><rc t="1" v="1"/></bk></valueMetadata></metadata>',
          'xl/richData/rdrichvaluestructure.xml':
              '<rvStructures xmlns="http://schemas.microsoft.com/office/spreadsheetml/2017/richdata"><s t="_localImage"><k n="_rvRel:LocalImageIdentifier" t="i"/><k n="CalcOrigin" t="i"/></s></rvStructures>',
          'xl/richData/rdrichvalue.xml':
              '<rvData xmlns="http://schemas.microsoft.com/office/spreadsheetml/2017/richdata"><rv s="0"><v>1</v><v>5</v></rv><rv s="0"><v>0</v><v>5</v></rv></rvData>',
          'xl/richData/richValueRel.xml':
              '<richValueRels xmlns="http://schemas.microsoft.com/office/spreadsheetml/2022/richvaluerel" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><rel r:id="rId1"/><rel r:id="rId2"/></richValueRels>',
          'xl/richData/_rels/richValueRel.xml.rels':
              '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="../media/image1.png"/><Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="../media/image2.png"/></Relationships>',
          'xl/media/image1.png': png(1),
          'xl/media/image2.png': png(2),
        });
    final [bow, cloud] = plan([ImportFile('a.xlsx', excel)]).items;
    // vm=2 → rich value 1 → relation 0 → image1; vm=1 → rich value 0 → relation 1 → image2.
    expect(bow.photo!.bytes, png(1));
    expect(cloud.photo!.bytes, png(2));
    expect(bow.ok && cloud.ok, isTrue);

    final wps = workbook(
        '<row r="2"><c r="A2" t="inlineStr"><is><t>Gấu</t></is></c><c r="B2"><v>9000</v></c><c r="C2" t="str"><f>_xlfn.DISPIMG("ID_ABC",1)</f><v>=DISPIMG("ID_ABC",1)</v></c></row>',
        {
          'xl/cellimages.xml':
              '<etc:cellImages xmlns:etc="http://www.wps.cn/officeDocument/2017/etCustomData" xmlns:xdr="http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
                  '<etc:cellImage><xdr:pic><xdr:nvPicPr><xdr:cNvPr id="2" name="ID_ABC"/></xdr:nvPicPr><xdr:blipFill><a:blip r:embed="rId1"/></xdr:blipFill></xdr:pic></etc:cellImage></etc:cellImages>',
          'xl/_rels/cellimages.xml.rels':
              '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="media/image9.png"/></Relationships>',
          'xl/media/image9.png': png(9),
        });
    final bear = plan([ImportFile('wps.xlsx', wps)]).items.single;
    expect(bear.photo!.bytes, png(9));
    expect(bear.errors, isEmpty);
  });

  test('LibreOffice sheets, CSV, JSON and ZIP files are read too', () {
    final ods = zip({
      'content.xml':
          '<office:document-content xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" xmlns:table="urn:oasis:names:tc:opendocument:xmlns:table:1.0" xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0" xmlns:draw="urn:oasis:names:tc:opendocument:xmlns:drawing:1.0" xmlns:xlink="http://www.w3.org/1999/xlink">'
              '<office:body><office:spreadsheet><table:table table:name="A">'
              '<table:table-row><table:table-cell office:value-type="string"><text:p>Tên</text:p></table:table-cell><table:table-cell office:value-type="string"><text:p>Giá</text:p></table:table-cell><table:table-cell office:value-type="string"><text:p>Hiển thị</text:p></table:table-cell><table:table-cell table:number-columns-repeated="1000"/></table:table-row>'
              '<table:table-row table:number-rows-repeated="3"><table:table-cell table:number-columns-repeated="1024"/></table:table-row>'
              '<table:table-row><table:table-cell office:value-type="string"><text:p>Hoa</text:p><draw:frame><draw:image xlink:href="Pictures/hoa.png"/></draw:frame></table:table-cell><table:table-cell office:value-type="float" office:value="15000"><text:p>15.000 ₫</text:p></table:table-cell><table:table-cell office:value-type="boolean" office:boolean-value="false"><text:p>FALSE</text:p></table:table-cell></table:table-row>'
              '<table:table-row table:number-rows-repeated="1048000"><table:table-cell table:number-columns-repeated="1024"/></table:table-row>'
              '</table:table></office:spreadsheet></office:body></office:document-content>',
      'Pictures/hoa.png': png(3),
    });
    final flower = plan([ImportFile('a.ods', ods)]).items.single;
    expect(flower.line, 5);
    expect(flower.fields, {'name': 'Hoa', 'price': 15000, 'is_active': false});
    expect(flower.photo!.bytes, png(3));

    final csv = Uint8List.fromList([
      0xEF, 0xBB, 0xBF,
      ...utf8.encode('ten;gia;so luong;ghi chu\r\n"Nơ ""xinh""";"12.000";5;"hai\ndòng"\r\nMây;12k;;\r\n'),
    ]);
    final csvPlan = plan([ImportFile('a.csv', csv)]);
    expect(csvPlan.ignored, ['ghi chu']);
    expect(csvPlan.items.map((item) => item.fields), [
      {'name': 'Nơ "xinh"', 'price': 12000, 'stock': 5},
      {'name': 'Mây', 'price': 12000, 'stock': null},
    ]);
    expect(csvPlan.items.last.line, 4, reason: 'the quoted line break moves the next row down');

    final json = utf8.encode(jsonEncode({
      'data': [
        {'name': 'Vòng A', 'price': 99000, 'images': ['https://x.test/1.jpg', 'b.png'], 'category': 'Vòng'},
        {'name': 'Vòng B', 'price': 'nhiều', 'image': 'http://x.test/2.jpg'},
      ]
    }));
    final zipped = zip({'san-pham/list.json': json, 'san-pham/anh/b.png': png(4), '__MACOSX/._b.png': [0]});
    final products = plan([ImportFile('hang.zip', zipped)], ImportKind.products);
    final [a, b] = products.items;
    expect(a.line, 2);
    expect(a.fields, {'name': 'Vòng A', 'price': 99000, 'category': 'Vòng'});
    expect([for (final photo in a.gallery) photo.url ?? 'bytes'], ['https://x.test/1.jpg', 'bytes']);
    expect(a.payload().containsKey('images'), isFalse, reason: 'photos on the device are uploaded first');
    a.uploaded[a.gallery.last.bytes!] = '/uploads/${'a' * 32}.png';
    expect(a.payload()['images'], ['https://x.test/1.jpg', '/uploads/${'a' * 32}.png']);
    expect(b.errors, ['Giá "nhiều" không phải số.', 'Ảnh chính: đường dẫn ảnh phải bắt đầu bằng https://']);
  });

  test('exported lists can be imported again unchanged', () {
    final file = importExport(ImportKind.products, [
      {'id': 7, 'name': 'Vòng & <dây>', 'price': '149000', 'stock': 3, 'category': 'Vòng tay',
        'description': 'Dòng 1\nDòng 2', 'image_url': '/uploads/${'b' * 32}.jpg', 'images': ['https://x.test/a.jpg'], 'is_active': 0},
    ]);
    final item = plan([ImportFile('export.xlsx', file)], ImportKind.products).items.single;
    expect(item.payload(), {
      'line': 2, 'id': 7, 'name': 'Vòng & <dây>', 'price': 149000, 'stock': 3, 'is_active': false,
      'description': 'Dòng 1\nDòng 2', 'category': 'Vòng tay',
      'image_url': '/uploads/${'b' * 32}.jpg', 'images': ['https://x.test/a.jpg'],
    });
    expect(buildXlsx([const XlsxSheet('a', [['x']])]).sublist(0, 2), [0x50, 0x4B]);
  });

  test('unusable files explain what to do', () {
    String message(List<ImportFile> files, [ImportKind kind = ImportKind.charms]) {
      try {
        plan(files, kind);
        return '';
      } on ImportException catch (e) {
        return e.message;
      }
    }

    expect(message([ImportFile('cu.xls', Uint8List(4))]), contains('.xlsx'));
    expect(message([ImportFile('anh.png', png(1))]), contains('Chưa có bảng tính'));
    expect(message([ImportFile('a.csv', utf8.encode('x\n1')), ImportFile('b.csv', utf8.encode('x\n1'))]),
        contains('một bảng tính'));
    expect(message([ImportFile('a.csv', utf8.encode('Giá;Kho\n1;2'))]), contains('Không thấy cột Tên'));
    expect(message([ImportFile('a.csv', utf8.encode('Tên\n'))]), contains('chưa có dòng dữ liệu'));
    expect(message([ImportFile('a.xlsx', utf8.encode('not a zip'))]), contains('Không đọc được file Excel'));
    expect(message([ImportFile('a.csv', utf8.encode('Tên\n${List.filled(501, 'x').join('\n')}'))]),
        contains('tối đa 500'));
  });
}
