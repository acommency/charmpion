import 'dart:math' as math;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../../app/data/api_service.dart' show mediaUrl;
import '../../app/theme/charmpion_theme.dart';
import 'chain_path.dart';
import 'studio_catalog.dart';

/// A design as it will be made: the photo of the real string with the
/// customer's charms on it, threaded or hanging from small rings.
///
/// Admins use it to mark the string: with [showPath] the line and its points
/// are drawn, and [onPhotoTap] reports taps as fractions of the photo's size.
class DesignPreview extends StatefulWidget {
  const DesignPreview({
    super.key,
    required this.base,
    required this.charms,
    this.onCharmTap,
    this.showPath = false,
    this.onPhotoTap,
  });

  final StudioBase base;
  final List<StudioCharm> charms;
  final void Function(int index)? onCharmTap;
  final bool showPath;
  final void Function(Offset point)? onPhotoTap;

  @override
  State<DesignPreview> createState() => _DesignPreviewState();
}

class _DesignPreviewState extends State<DesignPreview> {
  ImageStream? _stream;
  ImageStreamListener? _listener;
  Size? _photo;
  bool _failed = false;
  Offset? _down;

  ImageProvider? get _provider => widget.base.imageUrl == null
      ? null
      : CachedNetworkImageProvider(mediaUrl(widget.base.imageUrl));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(DesignPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.base.imageUrl != widget.base.imageUrl) {
      _photo = null;
      _failed = false;
      _resolve();
    }
  }

  /// Reads the photo's size, which decides where everything goes.
  void _resolve() {
    final provider = _provider;
    _stop();
    if (provider == null) return;
    final stream = provider.resolve(createLocalImageConfiguration(context));
    final listener = ImageStreamListener((info, _) {
      if (mounted) {
        setState(() => _photo =
            Size(info.image.width.toDouble(), info.image.height.toDouble()));
      }
    }, onError: (_, __) {
      if (mounted) setState(() => _failed = true);
    });
    stream.addListener(listener);
    _stream = stream;
    _listener = listener;
  }

  void _stop() {
    if (_stream != null && _listener != null) {
      _stream!.removeListener(_listener!);
    }
    _stream = null;
    _listener = null;
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final photo = _photo;
    if (widget.base.imageUrl == null || _failed) {
      return const Center(
          child: Icon(Icons.hide_image_outlined,
              size: 48, color: CharmpionPalette.heaven));
    }
    if (photo == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return LayoutBuilder(builder: (context, constraints) {
      final layout =
          DesignLayout(widget.base, widget.charms, photo, constraints.biggest);
      final rect = layout.photoRect;
      // Raw pointer events rather than a tap recogniser: admins tap point
      // after point quickly, and the gesture arena drops taps that follow
      // each other closely.
      return Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: widget.onPhotoTap == null
            ? null
            : (event) => _down = event.localPosition,
        onPointerUp: widget.onPhotoTap == null
            ? null
            : (event) {
                final start = _down;
                _down = null;
                final p = event.localPosition;
                // A drag is the page scrolling, not a tap.
                if (start == null || (p - start).distance > 16) return;
                widget.onPhotoTap!(Offset(
                  ((p.dx - rect.left) / rect.width).clamp(0.0, 1.0),
                  ((p.dy - rect.top) / rect.height).clamp(0.0, 1.0),
                ));
              },
        onPointerCancel: (_) => _down = null,
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned.fromRect(
            rect: rect,
            child: Image(image: _provider!, fit: BoxFit.fill),
          ),
          if (widget.showPath)
            Positioned.fill(
                child: IgnorePointer(
                    child: CustomPaint(painter: _PathPainter(layout)))),
          for (var i = 0; i < layout.spots.length; i++) _charm(layout, i),
          Positioned.fill(
              child: IgnorePointer(
                  child: CustomPaint(painter: _RingPainter(layout)))),
        ]),
      );
    });
  }

  Widget _charm(DesignLayout layout, int index) {
    final spot = layout.spots[index];
    final size = layout.sizes[index];
    final charm = widget.charms[index];
    Widget picture = Transform.rotate(
        angle: spot.rotation,
        child: CharmBead(charm,
            size: size,
            alignment:
                charm.dangle ? Alignment.topCenter : Alignment.center));
    // While the admin marks the string, charms must not hide its points.
    if (widget.showPath) {
      picture = IgnorePointer(child: Opacity(opacity: .4, child: picture));
    }
    return AnimatedPositioned(
      key: ValueKey((index, charm.id)),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      left: spot.centre.dx - size / 2,
      top: spot.centre.dy - size / 2,
      width: size,
      height: size,
      child: widget.onCharmTap == null
          ? picture
          : Semantics(
              button: true,
              label: charm.name,
              child: GestureDetector(
                  onTap: () => widget.onCharmTap!(index), child: picture),
            ),
    );
  }
}

/// Where the photo and each charm go in a box of a given size.
class DesignLayout {
  DesignLayout(this.base, this.charms, Size photo, Size box) {
    // Charm size is a share of the photo's longer side, so tall narrow
    // photos (a phone strap) get charms as large as wide ones. Leave room
    // around the photo for charms hanging off its edges.
    final long = math.max(photo.width, photo.height);
    // Hanging charms reach well past the string; threaded ones only by half
    // their size.
    final hanging = charms.any((charm) => charm.dangle);
    final room = base.charmSize * (hanging ? 2.6 : 1.3) * long;
    final scale = math.min(box.width / (photo.width + room),
        box.height / (photo.height + room));
    final width = photo.width * scale, height = photo.height * scale;
    photoRect = Rect.fromCenter(
        center: box.center(Offset.zero), width: width, height: height);
    path = ChainPath([
      for (final p in base.path)
        Offset(photoRect.left + p.dx * width, photoRect.top + p.dy * height)
    ], closed: base.closed);
    charmWidth = base.charmSize * math.max(width, height);
    sizes = [for (final charm in charms) charmWidth * charm.scale];
    ring = charmWidth * .2;
    spots = base.path.length < 2
        ? const []
        : placeCharms(path, sizes,
            dangles: [for (final charm in charms) charm.dangle],
            ring: ring,
            gap: charmWidth * .06,
            spread: base.spread);
  }

  final StudioBase base;
  final List<StudioCharm> charms;
  late final Rect photoRect;
  late final ChainPath path;

  /// The usual charm width on this photo, in pixels.
  late final double charmWidth;
  late final List<double> sizes;
  late final double ring;
  late final List<CharmSpot> spots;
}

/// Small silver rings joining hanging charms to the string.
class _RingPainter extends CustomPainter {
  _RingPainter(this.layout);
  final DesignLayout layout;

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < layout.spots.length; i++) {
      if (!layout.charms[i].dangle) continue;
      final spot = layout.spots[i];
      final direction = spot.centre - spot.anchor;
      if (direction.distance == 0) continue;
      final down = direction / direction.distance;
      final radius = layout.ring * .62;
      final centre = spot.anchor + down * (layout.ring * .55);
      final rect = Rect.fromCircle(center: centre, radius: radius);
      final width = math.max(1.4, layout.charmWidth * .045);
      canvas.drawCircle(
          centre + Offset(0, width * .6),
          radius,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = width
            ..color = const Color(0x33000000));
      canvas.drawCircle(
          centre,
          radius,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = width
            ..shader = const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFF7F8FA), Color(0xFFAEB4BD), Color(0xFFE3E6EA)],
            ).createShader(rect));
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) => true;
}

/// The string's line and the points the admin tapped, numbered.
class _PathPainter extends CustomPainter {
  _PathPainter(this.layout);
  final DesignLayout layout;

  @override
  void paint(Canvas canvas, Size size) {
    final points = layout.path.points;
    if (points.length >= 2) {
      final line = Path()..moveTo(points.first.dx, points.first.dy);
      for (final p in points.skip(1)) {
        line.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(
          line,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..strokeCap = StrokeCap.round
            ..color = CharmpionPalette.lips.withValues(alpha: .75));
    }
    final rect = layout.photoRect;
    for (var i = 0; i < layout.base.path.length; i++) {
      final p = layout.base.path[i];
      final centre =
          Offset(rect.left + p.dx * rect.width, rect.top + p.dy * rect.height);
      canvas.drawCircle(centre, 10, Paint()..color = Colors.white);
      canvas.drawCircle(
          centre,
          10,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = CharmpionPalette.lips);
      final label = TextPainter(
        text: TextSpan(
            text: '${i + 1}',
            style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                color: CharmpionPalette.cherry)),
        textDirection: TextDirection.ltr,
      )..layout();
      label.paint(canvas, centre - Offset(label.width / 2, label.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant _PathPainter oldDelegate) => true;
}

/// An ordered design on its real string, from an order line's `design`
/// (with `base_detail` and `charm_details` from the server). Shows nothing
/// for designs made without a string.
class OrderDesignPicture extends StatelessWidget {
  const OrderDesignPicture(this.design, {super.key, this.height = 190});
  final Object? design;
  final double height;

  @override
  Widget build(BuildContext context) {
    final value = design;
    if (value is! Map || value['base_detail'] is! Map) {
      return const SizedBox.shrink();
    }
    final base = StudioBase.fromJson(value['base_detail'] as Map);
    final charms = [
      for (final detail in value['charm_details'] as List? ?? const [])
        if (detail is Map) StudioCharm.fromJson(detail)
    ];
    return Container(
      height: height,
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: CharmpionPalette.line),
      ),
      child: DesignPreview(base: base, charms: charms),
    );
  }
}
