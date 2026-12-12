import 'dart:math' as math;
import 'package:flutter/material.dart';

/// A line icon for each Charm Studio design kind, drawn to match what the
/// shop actually makes (stock icon sets have no bracelet or duckbill clip).
class KindIcon extends StatelessWidget {
  const KindIcon(this.kind, {super.key, this.size = 24, this.color});
  final String kind;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final paint = color ?? IconTheme.of(context).color ?? Colors.black;
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _KindPainter(kind, paint)),
    );
  }
}

class _KindPainter extends CustomPainter {
  _KindPainter(this.kind, this.color);
  final String kind;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    // Drawn on a 24 x 24 grid, like Material icons.
    canvas.scale(size.width / 24, size.height / 24);
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..color = color;
    void bead(Offset c, double r) => canvas.drawCircle(c, r, fill);

    switch (kind) {
      case 'bracelet':
        // A loop with beads gathered along its lower half.
        canvas.drawOval(
            Rect.fromCenter(
                center: const Offset(12, 11), width: 17, height: 14),
            line);
        for (var i = 0; i < 5; i++) {
          final a = math.pi * (.2 + .15 * i);
          bead(Offset(12 + 8.5 * math.cos(a), 11 + 7 * math.sin(a)), 1.9);
        }
      case 'keychain':
        // Key ring, a short chain and a heart tag.
        canvas.drawCircle(const Offset(7.5, 6.5), 4.2, line);
        canvas.drawLine(const Offset(10.3, 9.5), const Offset(12.6, 12), line);
        canvas.drawCircle(const Offset(13.4, 12.9), 1.1, line);
        final heart = Path()
          ..moveTo(16, 21)
          ..cubicTo(11, 17.6, 11.6, 13.8, 14.4, 13.9)
          ..cubicTo(15.4, 13.9, 16, 14.7, 16, 14.7)
          ..cubicTo(16, 14.7, 16.6, 13.9, 17.6, 13.9)
          ..cubicTo(20.4, 13.8, 21, 17.6, 16, 21)
          ..close();
        canvas.drawPath(heart, line);
      case 'phone_case':
        // A phone with its camera and a little charm strap.
        canvas.drawRRect(
            RRect.fromRectAndRadius(const Rect.fromLTWH(5, 2.5, 11, 18),
                const Radius.circular(2.6)),
            line);
        canvas.drawRRect(
            RRect.fromRectAndRadius(const Rect.fromLTWH(7.2, 4.8, 3.4, 3.4),
                const Radius.circular(1)),
            line);
        final strap = Path()
          ..moveTo(15, 17)
          ..quadraticBezierTo(18.5, 18.5, 19, 21.5);
        canvas.drawPath(strap, line);
        bead(const Offset(17.6, 18.6), 1.3);
        bead(const Offset(19.1, 21.6), 1.3);
      case 'hair_clip':
        // A duckbill clip: a long plate, the slotted arm and the hinge.
        final plate = Path()
          ..moveTo(5.5, 6)
          ..lineTo(17, 7)
          ..quadraticBezierTo(19.5, 7.2, 19.5, 9.6)
          ..lineTo(19.5, 14.4)
          ..quadraticBezierTo(19.5, 16.8, 17, 17)
          ..lineTo(5.5, 18)
          ..arcToPoint(const Offset(5.5, 6), radius: const Radius.circular(6))
          ..close();
        canvas.drawPath(plate, line);
        final arm = Path()
          ..moveTo(18, 9.4)
          ..lineTo(8.6, 12)
          ..lineTo(18, 14.6);
        canvas.drawPath(arm, line);
        canvas.drawRRect(
            RRect.fromRectAndRadius(const Rect.fromLTWH(18, 8.8, 4.5, 6.4),
                const Radius.circular(.9)),
            line);
        bead(const Offset(5.8, 12), 1.9);
      case 'bag_charm':
        // A strap: a narrow loop at the top, beads down the cord.
        final loop = Path()
          ..moveTo(9, 10)
          ..cubicTo(3, 7, 4, 1.5, 7.5, 2.5)
          ..cubicTo(10, 3.2, 10.5, 7, 9, 10);
        canvas.drawPath(loop, line);
        canvas.drawLine(const Offset(9, 10), const Offset(17, 21.5), line);
        bead(const Offset(11.2, 13.2), 1.7);
        bead(const Offset(13.4, 16.3), 1.7);
        bead(const Offset(15.6, 19.5), 1.7);
      case 'necklace':
        // A chain hanging in a U with a drop pendant.
        final chain = Path()
          ..moveTo(4, 3)
          ..quadraticBezierTo(4.5, 15, 12, 15.5)
          ..quadraticBezierTo(19.5, 15, 20, 3);
        canvas.drawPath(chain, line);
        final drop = Path()
          ..moveTo(12, 16.5)
          ..quadraticBezierTo(15.4, 20, 12, 22)
          ..quadraticBezierTo(8.6, 20, 12, 16.5)
          ..close();
        canvas.drawPath(drop, fill);
      default:
        bead(const Offset(12, 12), 4);
    }
  }

  @override
  bool shouldRepaint(covariant _KindPainter oldDelegate) =>
      oldDelegate.kind != kind || oldDelegate.color != color;
}
