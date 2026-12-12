import 'dart:math' as math;
import 'dart:ui';
import 'package:charmpion/features/builder/chain_path.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a straight string measures its length and finds points along it', () {
    final path = ChainPath(const [Offset(0, 0), Offset(100, 0)]);
    expect(path.length, closeTo(100, .001));
    final (:point, :angle) = path.at(25);
    expect(point.dx, closeTo(25, .001));
    expect(angle, closeTo(0, .001));
  });

  test('charms sit side by side in the middle of an open string, left to right',
      () {
    final path = ChainPath(const [Offset(0, 50), Offset(300, 50)]);
    final spots = placeCharms(path, [20, 20, 20],
        dangles: [false, false, false], gap: 2);
    expect([for (final s in spots) s.centre.dx.round()], [128, 150, 172]);
    expect(spots.every((s) => s.centre.dy == 50 && s.rotation == 0), isTrue);
  });

  test('hanging charms drop straight down from an open string on their ring',
      () {
    final path = ChainPath(const [Offset(0, 50), Offset(300, 50)]);
    final [spot] = placeCharms(path, [40], dangles: [true], ring: 8);
    expect(spot.anchor, const Offset(150, 50));
    expect(spot.centre.dy, closeTo(50 + 8 * .75 + 20, .001));
    expect(spot.rotation, closeTo(0, .001));
  });

  test('on a loop, charms gather at the front and hang outwards', () {
    // A bracelet laid flat, tapped clockwise starting at the top.
    final loop = [
      for (var i = 0; i < 12; i++)
        Offset(100 + 80 * math.sin(i * math.pi / 6),
            100 - 80 * math.cos(i * math.pi / 6))
    ];
    for (final points in [loop, loop.reversed.toList()]) {
      final path = ChainPath(points, closed: true);
      final spots = placeCharms(path, [20, 20, 20],
          dangles: [true, true, true], ring: 5, gap: 2);
      // The middle charm hangs from the lowest point, straight down.
      expect(spots[1].anchor.dy, closeTo(180, 1.5));
      expect(spots[1].centre.dy, greaterThan(spots[1].anchor.dy));
      expect(spots[1].rotation.abs(), lessThan(.05));
      // The first charm added is on the left, whichever way it was tapped.
      expect(spots[0].anchor.dx, lessThan(spots[2].anchor.dx));
    }
  });

  test('when charms do not fit they spread over the whole string', () {
    final path = ChainPath(const [Offset(0, 0), Offset(100, 0)]);
    final spots = placeCharms(path, [40, 40, 40],
        dangles: [false, false, false]);
    expect([for (final s in spots) s.centre.dx.round()], [20, 50, 80]);
  });

  test('threaded beads turn with the string but never upside down', () {
    final path = ChainPath(const [Offset(100, 0), Offset(0, 0)]);
    final [spot] = placeCharms(path, [10], dangles: [false]);
    expect(spot.rotation.abs(), lessThan(.001));
    final steep = ChainPath(const [Offset(0, 0), Offset(0, 100)]);
    final [upright] = placeCharms(steep, [10], dangles: [false]);
    expect(upright.rotation.abs(), lessThanOrEqualTo(math.pi / 2 + .001));
  });

  test('a cord bracelet spreads its beads evenly, with equal gaps at the ends',
      () {
    final path = ChainPath(const [Offset(0, 0), Offset(300, 0)]);
    final spots = placeCharms(path, [20, 20, 20],
        dangles: [false, false, false], spread: true);
    expect([for (final s in spots) s.centre.dx.round()], [70, 150, 230]);
  });
  test('spread charms of different sizes keep equal gaps between their edges',
      () {
    final path = ChainPath(const [Offset(0, 0), Offset(300, 0)]);
    final spots = placeCharms(path, [60, 20, 20],
        dangles: [false, false, false], spread: true);
    // 200 free pixels in 4 equal gaps of 50.
    expect([for (final s in spots) s.centre.dx.round()], [80, 170, 240]);
  });

  test('beads on a loop stay together at the front even when spread', () {
    final loop = [
      for (var i = 0; i < 12; i++)
        Offset(100 + 80 * math.sin(i * math.pi / 6),
            100 - 80 * math.cos(i * math.pi / 6))
    ];
    final path = ChainPath(loop, closed: true);
    final spots = placeCharms(path, [20, 20, 20],
        dangles: [false, false, false], spread: true);
    expect(spots.every((s) => s.anchor.dy > 160), isTrue);
  });

  test('a loop whose last point repeats the first still reads left to right',
      () {
    final points = [
      for (var t = 90; t <= 450; t += 12)
        Offset(700 + 520 * math.cos(t * math.pi / 180),
            550 + 410 * math.sin(t * math.pi / 180))
    ];
    final spots = placeCharms(
        ChainPath(points, closed: true), [40, 40, 40, 40],
        dangles: [false, false, false, false]);
    final xs = [for (final s in spots) s.anchor.dx];
    expect(xs, orderedEquals([...xs]..sort()));
  });
}
