import 'dart:math' as math;
import 'dart:ui';

/// The line of a real string, chain or case on its photo, smoothed through
/// the points the admin tapped, so charms can be placed along it.
class ChainPath {
  ChainPath(List<Offset> points, {this.closed = false})
      : _points = _smooth(_open(points, closed), closed) {
    var total = 0.0;
    _lengths.add(0);
    for (var i = 1; i < _points.length; i++) {
      total += (_points[i] - _points[i - 1]).distance;
      _lengths.add(total);
    }
    length = total;
  }

  /// A loop, such as a bracelet laid flat; its last point joins the first.
  final bool closed;
  final List<Offset> _points;
  final _lengths = <double>[];
  late final double length;

  /// The smoothed line, for drawing.
  List<Offset> get points => List.unmodifiable(_points);

  /// The point [distance] along the line, and the line's direction there in
  /// radians.
  ({Offset point, double angle}) at(double distance) {
    if (_points.length < 2) {
      return (point: _points.isEmpty ? Offset.zero : _points.first, angle: 0);
    }
    var d = closed ? distance % length : distance.clamp(0.0, length).toDouble();
    if (d < 0) d += length;
    var low = 0, high = _lengths.length - 1;
    while (high - low > 1) {
      final mid = (low + high) ~/ 2;
      if (_lengths[mid] <= d) {
        low = mid;
      } else {
        high = mid;
      }
    }
    final a = _points[low], b = _points[high];
    final span = _lengths[high] - _lengths[low];
    final t = span == 0 ? 0.0 : (d - _lengths[low]) / span;
    final direction = b - a;
    return (
      point: Offset.lerp(a, b, t)!,
      angle: math.atan2(direction.dy, direction.dx)
    );
  }

  /// Where along a loop its lowest point is: the front of a bracelet laid
  /// flat, where charms are shown.
  double get front {
    var best = 0;
    for (var i = 1; i < _points.length; i++) {
      if (_points[i].dy > _points[best].dy) best = i;
    }
    return _lengths[best];
  }

  /// The middle of the loop's points, used to tell which side is outside.
  Offset get centre {
    if (_points.isEmpty) return Offset.zero;
    var sum = Offset.zero;
    for (final point in _points) {
      sum += point;
    }
    return sum / _points.length.toDouble();
  }

  /// A loop's points without a last point repeating the first: the zero
  /// length piece between them would point anywhere.
  static List<Offset> _open(List<Offset> points, bool closed) {
    if (!closed || points.length < 3) return points;
    final span = (points.last - points.first).distance;
    final step = (points[1] - points.first).distance;
    return span < step * .25 ? points.sublist(0, points.length - 1) : points;
  }

  /// Catmull-Rom curve through the points, sampled into short straight
  /// pieces.
  static List<Offset> _smooth(List<Offset> points, bool closed) {
    if (points.length < 3) return List.of(points);
    final n = points.length;
    Offset at(int i) =>
        closed ? points[(i % n + n) % n] : points[i.clamp(0, n - 1).toInt()];
    const steps = 16;
    final out = <Offset>[];
    final segments = closed ? n : n - 1;
    for (var i = 0; i < segments; i++) {
      final p0 = at(i - 1), p1 = at(i), p2 = at(i + 1), p3 = at(i + 2);
      for (var s = 0; s < steps; s++) {
        final t = s / steps, t2 = t * t, t3 = t2 * t;
        out.add((p1 * 2 +
                (p2 - p0) * t +
                (p0 * 2 - p1 * 5 + p2 * 4 - p3) * t2 +
                (p1 * 3 - p0 - p2 * 3 + p3) * t3) *
            .5);
      }
    }
    out.add(closed ? points.first : points.last);
    return out;
  }
}

/// Where one charm goes on a string.
class CharmSpot {
  const CharmSpot(
      {required this.anchor, required this.centre, required this.rotation});

  /// The point on the string the charm is threaded on or hangs from.
  final Offset anchor;

  /// The middle of the charm's picture.
  final Offset centre;

  /// How far to turn the picture, in radians.
  final double rotation;
}

/// Places charms of the given [widths] along [path], in order from left to
/// right, the way they are shown in shop photos: side by side at the front
/// of a loop, or in the middle of an open string. When they do not fit they
/// are spread evenly over the whole string.
///
/// [dangles] says which charms hang from the string on a ring of [ring]
/// length rather than being threaded on it. On an open string they hang
/// straight down; on a loop they lie outwards, as on a bracelet laid flat.
///
/// With [spread], charms on an open string are spaced evenly over its whole
/// length, as beads knotted along a cord bracelet are.
List<CharmSpot> placeCharms(ChainPath path, List<double> widths,
    {required List<bool> dangles,
    double ring = 0,
    double gap = 0,
    bool spread = false}) {
  final count = widths.length;
  if (count == 0 || path.length == 0) return const [];
  final total = widths.fold<double>(0, (sum, w) => sum + w) + gap * (count - 1);
  final positions = <double>[];
  // On a loop, beads always sit side by side (a stretch bracelet's beads
  // gather at the front and only go all the way round once there are
  // enough); [spread] applies to open strings.
  final fits = (path.closed || !spread) &&
      total <= path.length * (path.closed ? .92 : 1);
  if (fits) {
    // Side by side, centred on the front of a loop or the middle of a string.
    final middle = path.closed ? path.front : path.length / 2;
    // Loops run either way round; at the front, "left" must be on screen left.
    final forward = path.closed ? _rightwardAt(path, middle) : 1.0;
    var cursor = -total / 2;
    for (final width in widths) {
      positions.add(middle + forward * (cursor + width / 2));
      cursor += width + gap;
    }
  } else if (path.closed) {
    final step = path.length / count;
    final forward = _rightwardAt(path, path.front);
    for (var i = 0; i < count; i++) {
      positions.add(path.front + forward * step * (i - (count - 1) / 2));
    }
  } else if (spread && total - gap * (count - 1) <= path.length) {
    // Equal gaps between the charms' edges and at both ends of the string,
    // so large and small charms sit evenly instead of overlapping.
    final sum = widths.fold<double>(0, (a, w) => a + w);
    final space = (path.length - sum) / (count + 1);
    var cursor = space;
    for (final width in widths) {
      positions.add(cursor + width / 2);
      cursor += width + space;
    }
  } else {
    final start = widths.first / 2, end = path.length - widths.last / 2;
    for (var i = 0; i < count; i++) {
      positions.add(count == 1
          ? path.length / 2
          : start + (end - start) * i / (count - 1));
    }
  }
  final centre = path.centre;
  return [
    for (var i = 0; i < count; i++)
      _spot(path, positions[i], widths[i], dangles[i], ring, centre),
  ];
}

/// 1 when walking forward along the path at [distance] goes right on screen,
/// judged over a stretch of the path rather than one short piece.
double _rightwardAt(ChainPath path, double distance) {
  final reach = path.length * .03;
  final before = path.at(distance - reach).point;
  final after = path.at(distance + reach).point;
  return after.dx >= before.dx ? 1 : -1;
}

CharmSpot _spot(ChainPath path, double distance, double width, bool dangle,
    double ring, Offset centre) {
  final (:point, :angle) = path.at(distance);
  if (!dangle) {
    // Threaded beads follow the string, kept the right way up.
    var turn = angle;
    if (turn > math.pi / 2) turn -= math.pi;
    if (turn < -math.pi / 2) turn += math.pi;
    return CharmSpot(anchor: point, centre: point, rotation: turn);
  }
  var down = const Offset(0, 1);
  if (path.closed) {
    // Outwards, away from the middle of the loop.
    final normal = Offset(-math.sin(angle), math.cos(angle));
    down =
        (point - centre).dx * normal.dx + (point - centre).dy * normal.dy >= 0
            ? normal
            : -normal;
  }
  return CharmSpot(
    anchor: point,
    // The ring overlaps the top of the charm's picture, like a jump ring
    // through its loop.
    centre: point + down * (ring * .75 + width / 2),
    rotation: math.atan2(down.dy, down.dx) - math.pi / 2,
  );
}
