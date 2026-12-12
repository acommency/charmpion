import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:charmpion/features/admin/charm_cutout.dart';
import 'package:charmpion/features/builder/studio_catalog.dart';

img.Image _photo({required bool busyBackground}) {
  final random = math.Random(7);
  final photo = img.Image(width: 300, height: 200);
  for (var y = 0; y < 200; y++) {
    for (var x = 0; x < 300; x++) {
      if (busyBackground) {
        photo.setPixelRgb(
            x, y, random.nextInt(256), random.nextInt(256), random.nextInt(256));
      } else {
        // White paper with a little noise, as a phone photo would have.
        final shade = 245 + random.nextInt(10);
        photo.setPixelRgb(x, y, shade, shade, shade - 3);
      }
    }
  }
  // A red charm off to the right, with a white highlight inside it.
  img.fillCircle(photo, x: 200, y: 100, radius: 50, color: img.ColorRgb8(210, 40, 60));
  img.fillCircle(photo, x: 190, y: 90, radius: 8, color: img.ColorRgb8(250, 250, 250));
  return photo;
}

void main() {
  test('a charm on plain paper becomes a centred transparent cut-out', () {
    final input = img.encodeJpg(_photo(busyBackground: false), quality: 95);
    final picture = makeCharmPicture(input);
    expect(picture.cutout, isTrue);
    expect(picture.name, 'charm.png');
    final output = img.decodePng(picture.bytes)!;
    expect([output.width, output.height], [512, 512]);
    expect(output.getPixel(5, 5).a, 0, reason: 'background removed');
    final centre = output.getPixel(256, 330);
    expect(centre.a, 255);
    expect(centre.r, greaterThan(150));
    // The white highlight inside the charm is not connected to the paper, so
    // it stays.
    expect(output.getPixel(230, 230).a, 255);
  });

  test('a busy background is kept and cropped to a round bead photo', () {
    final input = img.encodePng(_photo(busyBackground: true));
    final picture = makeCharmPicture(input);
    expect(picture.cutout, isFalse);
    final output = img.decodeJpg(picture.bytes)!;
    expect([output.width, output.height], [512, 512]);
  });

  test('unreadable files are refused', () {
    expect(() => makeCharmPicture(img.encodePng(img.Image(width: 1, height: 1)).sublist(0, 10)),
        throwsFormatException);
  });

  test('saved designs from older app versions map to charm ids', () {
    final catalog = StudioCatalog.fromJson({
      'max_pieces': 8,
      'charms': [
        {'id': 11, 'name': 'Tim yêu', 'price': 12000, 'legacy_index': 0},
        {'id': 15, 'name': 'Gấu bông', 'price': 18000, 'legacy_index': 4},
        {
          'id': 30,
          'name': 'Vỏ sò',
          'price': 20000,
          'image_url': '/uploads/a.png',
          'shape': 'cutout',
          'stock': 2
        },
      ]
    });
    expect(catalog.idsOf({'pieces': [0, 4, 7]}), [11, 15]);
    expect(catalog.idsOf({'charm_ids': [30, 11]}), [30, 11]);
    final shell = catalog.byId[30]!;
    expect(shell.cutout, isTrue);
    expect(shell.stock, 2);
    expect(catalog.byId[11]!.stock, isNull);
  });
}
