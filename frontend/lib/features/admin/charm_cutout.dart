import 'dart:math' as math;
import 'dart:typed_data';
import 'package:image/image.dart' as img;

/// The picture made for a charm: a transparent cut-out when the background
/// could be removed, otherwise a square photo shown as a round bead.
class CharmPicture {
  const CharmPicture(this.bytes, {required this.cutout, required this.name});
  final Uint8List bytes;
  final bool cutout;
  final String name;
}

const _size = 512;
const _workSize = 640;

/// Turns a photo of a charm into a square picture for Charm Studio.
///
/// A charm photographed on a plain background (white paper, a single-colour
/// table) has that background removed: it is flood-filled inwards from the
/// edges, so colours inside the charm that match the background are kept.
/// The charm is then trimmed and centred. Photos that already have
/// transparency are only trimmed. Busy backgrounds are left alone and the
/// photo is cropped to a square instead.
///
/// Runs without Flutter so it can be used with `compute`.
CharmPicture makeCharmPicture(Uint8List input) {
  var image = _decode(input);
  if (math.max(image.width, image.height) > _workSize) {
    image = image.width >= image.height
        ? img.copyResize(image,
            width: _workSize, interpolation: img.Interpolation.average)
        : img.copyResize(image,
            height: _workSize, interpolation: img.Interpolation.average);
  }
  image = image.convert(format: img.Format.uint8, numChannels: 4, alpha: 255);
  final width = image.width, height = image.height;
  final rgba = image.getBytes(order: img.ChannelOrder.rgba);

  final border = <int>[
    for (var x = 0; x < width; x++) ...[x, (height - 1) * width + x],
    for (var y = 1; y < height - 1; y++) ...[y * width, y * width + width - 1],
  ];
  final transparentEdge =
      border.where((p) => rgba[p * 4 + 3] < 200).length / border.length;

  if (transparentEdge < .3) {
    final background = _medianColor(rgba, border);
    const near = 40 * 40 * 3, edge = 90 * 90 * 3;
    final plain =
        border.where((p) => _distance(rgba, p, background) < near).length /
            border.length;
    if (plain < .65) return _roundPhoto(image);
    // Enclosed patches must be large and very close to the background, so
    // white details inside a charm on white paper are kept.
    _removeBackground(rgba, width, height, border, background, near, edge,
        minHole: width * height ~/ 100, holeNear: 28 * 28 * 3);
  }

  final cut = img.Image.fromBytes(
      width: width,
      height: height,
      bytes: rgba.buffer,
      numChannels: 4,
      order: img.ChannelOrder.rgba);
  final box = _opaqueBounds(rgba, width, height);
  if (box == null || box.width * box.height < width * height * .02) {
    return _roundPhoto(image);
  }
  final trimmed = img.copyCrop(cut,
      x: box.left, y: box.top, width: box.width, height: box.height);
  final side = (math.max(box.width, box.height) * 1.12).round();
  final square = img.Image(width: side, height: side, numChannels: 4);
  // direct: copy pixels as they are; blending onto the empty canvas would
  // darken the soft outline.
  img.compositeImage(square, trimmed,
      dstX: (side - box.width) ~/ 2,
      dstY: (side - box.height) ~/ 2,
      blend: img.BlendMode.direct);
  final output = img.copyResize(square,
      width: _size, height: _size, interpolation: img.Interpolation.average);
  return CharmPicture(img.encodePng(output), cutout: true, name: 'charm.png');
}

/// The photo cropped to a square without removing its background.
CharmPicture makeRoundCharmPicture(Uint8List input) {
  return _roundPhoto(_decode(input));
}

/// Decodes a photo, upright. Damaged or unsupported files are reported as a
/// [FormatException] with a message for the admin.
img.Image _decode(Uint8List input) {
  img.Image? image;
  try {
    image = img.decodeImage(input);
  } catch (_) {
    image = null;
  }
  if (image == null) {
    throw const FormatException(
        'Không đọc được ảnh này. Hãy chọn ảnh JPG, PNG hoặc WebP khác.');
  }
  return img.bakeOrientation(image);
}

List<int> _medianColor(Uint8List rgba, List<int> pixels) {
  int median(int channel) {
    final values = [for (final p in pixels) rgba[p * 4 + channel]]..sort();
    return values[values.length ~/ 2];
  }

  return [median(0), median(1), median(2)];
}

int _distance(Uint8List rgba, int pixel, List<int> color) {
  final r = rgba[pixel * 4] - color[0];
  final g = rgba[pixel * 4 + 1] - color[1];
  final b = rgba[pixel * 4 + 2] - color[2];
  return r * r + g * g + b * b;
}

/// Clears every pixel connected to the edge whose colour is close to the
/// background, then softens the charm's outline. The cleared area also
/// follows soft shadows: a pixel up to [edge] away from the background colour
/// is cleared when it barely differs from its cleared neighbour.
///
/// With [minHole], patches of background enclosed by the object (the inside
/// of a bracelet or an open heart) of at least that many pixels, and within
/// [holeNear] of the background colour, are cleared too.
void _removeBackground(Uint8List rgba, int width, int height, List<int> border,
    List<int> background, int near, int edge,
    {int minHole = 0, int? holeNear}) {
  const step = 12 * 12 * 3;
  final cleared = Uint8List(width * height);
  final queue = Int32List(width * height);
  var head = 0, tail = 0;
  for (final p in border) {
    if (cleared[p] == 0 && _distance(rgba, p, background) < near) {
      cleared[p] = 1;
      queue[tail++] = p;
    }
  }
  while (head < tail) {
    final p = queue[head++];
    final x = p % width, y = p ~/ width;
    for (final next in [
      if (x > 0) p - 1,
      if (x < width - 1) p + 1,
      if (y > 0) p - width,
      if (y < height - 1) p + width,
    ]) {
      if (cleared[next] == 0) {
        final d = _distance(rgba, next, background);
        if (d < near || (d < edge && _between(rgba, p, next) < step)) {
          cleared[next] = 1;
          queue[tail++] = next;
        }
      }
    }
  }
  if (minHole > 0) {
    _clearHoles(
        rgba, width, height, cleared, background, holeNear ?? near, minHole);
  }
  for (var p = 0; p < width * height; p++) {
    if (cleared[p] == 1) {
      rgba[p * 4 + 3] = 0;
      continue;
    }
    // Pixels on the outline that are still close to the background colour
    // are made partly transparent, so the cut-out has no hard halo.
    final x = p % width, y = p ~/ width;
    final touchesBackground = (x > 0 && cleared[p - 1] == 1) ||
        (x < width - 1 && cleared[p + 1] == 1) ||
        (y > 0 && cleared[p - width] == 1) ||
        (y < height - 1 && cleared[p + width] == 1);
    if (!touchesBackground) continue;
    final d = _distance(rgba, p, background);
    if (d < edge) {
      final strength = (math.sqrt(d) - math.sqrt(near)) /
          (math.sqrt(edge) - math.sqrt(near));
      rgba[p * 4 + 3] = (255 * strength.clamp(.15, 1)).round();
    }
  }
}

int _between(Uint8List rgba, int a, int b) {
  final r = rgba[a * 4] - rgba[b * 4];
  final g = rgba[a * 4 + 1] - rgba[b * 4 + 1];
  final bl = rgba[a * 4 + 2] - rgba[b * 4 + 2];
  return r * r + g * g + bl * bl;
}

/// Marks enclosed background patches of at least [minHole] pixels as cleared.
void _clearHoles(Uint8List rgba, int width, int height, Uint8List cleared,
    List<int> background, int near, int minHole) {
  final seen = Uint8List(width * height);
  final queue = Int32List(width * height);
  for (var start = 0; start < width * height; start++) {
    if (cleared[start] == 1 ||
        seen[start] == 1 ||
        _distance(rgba, start, background) >= near) {
      continue;
    }
    var head = 0, tail = 0;
    seen[start] = 1;
    queue[tail++] = start;
    while (head < tail) {
      final p = queue[head++];
      final x = p % width, y = p ~/ width;
      for (final next in [
        if (x > 0) p - 1,
        if (x < width - 1) p + 1,
        if (y > 0) p - width,
        if (y < height - 1) p + width,
      ]) {
        if (seen[next] == 0 &&
            cleared[next] == 0 &&
            _distance(rgba, next, background) < near) {
          seen[next] = 1;
          queue[tail++] = next;
        }
      }
    }
    if (tail >= minHole) {
      for (var i = 0; i < tail; i++) {
        cleared[queue[i]] = 1;
      }
    }
  }
}

({int left, int top, int width, int height})? _opaqueBounds(
    Uint8List rgba, int width, int height) {
  var left = width, top = height, right = -1, bottom = -1;
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      if (rgba[(y * width + x) * 4 + 3] > 24) {
        if (x < left) left = x;
        if (x > right) right = x;
        if (y < top) top = y;
        if (y > bottom) bottom = y;
      }
    }
  }
  if (right < 0) return null;
  return (
    left: left,
    top: top,
    width: right - left + 1,
    height: bottom - top + 1
  );
}

/// The centre square of the photo, shown in the app as a round bead.
CharmPicture _roundPhoto(img.Image image) {
  final side = math.min(image.width, image.height);
  final square = img.copyCrop(image,
      x: (image.width - side) ~/ 2,
      y: (image.height - side) ~/ 2,
      width: side,
      height: side);
  final output = img.copyResize(square.convert(numChannels: 3),
      width: _size, height: _size, interpolation: img.Interpolation.average);
  return CharmPicture(img.encodeJpg(output, quality: 90),
      cutout: false, name: 'charm.jpg');
}

/// Turns a photo of a string, chain or case into the picture customers design
/// on. Like [makeCharmPicture], a plain background is removed, including the
/// background seen through a bracelet, but the photo keeps its shape and is
/// up to 1400px wide. A busy background is kept, and the photo is only
/// resized. Runs with `compute`.
CharmPicture makeBasePicture(Uint8List input) {
  var image = _decode(input);
  const limit = 1400;
  if (math.max(image.width, image.height) > limit) {
    image = image.width >= image.height
        ? img.copyResize(image,
            width: limit, interpolation: img.Interpolation.average)
        : img.copyResize(image,
            height: limit, interpolation: img.Interpolation.average);
  }
  image = image.convert(format: img.Format.uint8, numChannels: 4, alpha: 255);
  final width = image.width, height = image.height;
  final rgba = image.getBytes(order: img.ChannelOrder.rgba);
  final border = <int>[
    for (var x = 0; x < width; x++) ...[x, (height - 1) * width + x],
    for (var y = 1; y < height - 1; y++) ...[y * width, y * width + width - 1],
  ];
  final transparentEdge =
      border.where((p) => rgba[p * 4 + 3] < 200).length / border.length;
  if (transparentEdge < .3) {
    final background = _medianColor(rgba, border);
    const near = 40 * 40 * 3, edge = 90 * 90 * 3;
    final plain =
        border.where((p) => _distance(rgba, p, background) < near).length /
            border.length;
    if (plain < .65) {
      return CharmPicture(
          img.encodeJpg(image.convert(numChannels: 3), quality: 88),
          cutout: false,
          name: 'string.jpg');
    }
    _removeBackground(rgba, width, height, border, background, near, edge,
        minHole: math.max(60, width * height ~/ 400));
  }
  final cut = img.Image.fromBytes(
      width: width,
      height: height,
      bytes: rgba.buffer,
      numChannels: 4,
      order: img.ChannelOrder.rgba);
  final box = _opaqueBounds(rgba, width, height);
  if (box == null || box.width * box.height < width * height * .01) {
    throw const FormatException(
        'Không tìm thấy dây trong ảnh. Hãy chụp dây rõ hơn, trên nền trơn.');
  }
  final margin = (math.max(box.width, box.height) * .02).round();
  final left = math.max(0, box.left - margin),
      top = math.max(0, box.top - margin);
  final output = img.copyCrop(cut,
      x: left,
      y: top,
      width: math.min(width - left, box.width + margin * 2),
      height: math.min(height - top, box.height + margin * 2));
  return CharmPicture(img.encodePng(output), cutout: true, name: 'string.png');
}

/// A product photo ready to upload: at most 1600px on its longer side,
/// PNG when it has transparency, otherwise JPEG. Runs with `compute`.
CharmPicture makeShopPhoto(Uint8List input) {
  var image = _decode(input);
  const limit = 1600;
  if (math.max(image.width, image.height) > limit) {
    image = image.width >= image.height
        ? img.copyResize(image,
            width: limit, interpolation: img.Interpolation.average)
        : img.copyResize(image,
            height: limit, interpolation: img.Interpolation.average);
  }
  final transparent =
      image.hasAlpha && image.any((pixel) => pixel.a < pixel.maxChannelValue);
  return transparent
      ? CharmPicture(img.encodePng(image), cutout: false, name: 'photo.png')
      : CharmPicture(img.encodeJpg(image, quality: 85),
          cutout: false, name: 'photo.jpg');
}
