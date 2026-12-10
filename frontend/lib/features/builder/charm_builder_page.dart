import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:intl/intl.dart';
import '../../app/data/cart_service.dart';
import '../../app/theme/charmpion_theme.dart';

typedef DesignKind = ({
  String id,
  String title,
  String hint,
  IconData icon,
  int basePrice
});
typedef CharmOption = ({String title, IconData icon, Color color, int price});

const designKinds = <DesignKind>[
  (
    id: 'bracelet',
    title: 'Vòng tay',
    hint: 'Xâu charm theo mood',
    icon: Icons.watch,
    basePrice: 89000
  ),
  (
    id: 'keychain',
    title: 'Móc khóa',
    hint: 'Mang niềm vui theo bạn',
    icon: Icons.key,
    basePrice: 69000
  ),
  (
    id: 'phone_case',
    title: 'Ốp điện thoại',
    hint: 'Bộ charm cho chiếc ốp',
    icon: Icons.phone_iphone,
    basePrice: 129000
  ),
  (
    id: 'hair_clip',
    title: 'Kẹp tóc',
    hint: 'Một điểm nhấn thật xinh',
    icon: Icons.content_cut,
    basePrice: 59000
  ),
  (
    id: 'bag_charm',
    title: 'Dây túi',
    hint: 'Tô điểm chiếc túi yêu',
    icon: Icons.backpack,
    basePrice: 79000
  ),
  (
    id: 'necklace',
    title: 'Vòng cổ',
    hint: 'Dấu ấn riêng bên bạn',
    icon: Icons.favorite,
    basePrice: 109000
  ),
];

const charmOptions = <CharmOption>[
  (
    title: 'Tim yêu',
    icon: Icons.favorite,
    color: CharmpionPalette.lips,
    price: 12000
  ),
  (
    title: 'Ngôi sao',
    icon: Icons.star,
    color: CharmpionPalette.sea,
    price: 12000
  ),
  (
    title: 'Hoa cúc',
    icon: Icons.local_florist,
    color: CharmpionPalette.blush,
    price: 15000
  ),
  (
    title: 'Trăng nhỏ',
    icon: Icons.nightlight_round,
    color: CharmpionPalette.heaven,
    price: 12000
  ),
  (
    title: 'Gấu bông',
    icon: Icons.emoji_emotions,
    color: CharmpionPalette.lips,
    price: 18000
  ),
  (
    title: 'Ngọc trai',
    icon: Icons.circle,
    color: Color(0xFFE7D7D2),
    price: 10000
  ),
  (
    title: 'Nơ xinh',
    icon: Icons.auto_awesome,
    color: CharmpionPalette.blush,
    price: 15000
  ),
  (
    title: 'Mây xanh',
    icon: Icons.cloud,
    color: CharmpionPalette.sea,
    price: 12000
  ),
  (
    title: 'Bướm bay',
    icon: Icons.flutter_dash,
    color: CharmpionPalette.heaven,
    price: 16000
  ),
];

class CharmBuilderPage extends StatefulWidget {
  const CharmBuilderPage({super.key});
  @override
  State<CharmBuilderPage> createState() => _CharmBuilderPageState();
}

class _CharmBuilderPageState extends State<CharmBuilderPage> {
  final box = GetStorage();
  final pieces = <int>[].obs;
  late final RxInt selectedKind;
  static const maxPieces = 8;
  static const charmDiameter = 36.0;
  static final currency =
      NumberFormat.currency(locale: 'vi_VN', symbol: '₫', decimalDigits: 0);

  Duration _duration(int milliseconds) =>
      MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : Duration(milliseconds: milliseconds);

  DesignKind get kind => designKinds[selectedKind.value];
  int get total =>
      kind.basePrice +
      pieces.fold<int>(0, (sum, index) => sum + charmOptions[index].price);

  @override
  void initState() {
    super.initState();
    final arguments = Get.arguments;
    final initialKind =
        arguments is Map ? arguments['kind'] as String? : arguments as String?;
    selectedKind = designKinds
        .indexWhere((item) => item.id == initialKind)
        .clamp(0, designKinds.length - 1)
        .toInt()
        .obs;
    final oldDraft =
        arguments is Map ? arguments['pieces'] : box.read('charm_draft');
    if (oldDraft is List) {
      pieces.assignAll(oldDraft
          .map((value) => int.tryParse('$value'))
          .whereType<int>()
          .where((value) => value >= 0 && value < charmOptions.length)
          .take(maxPieces));
    }
  }

  void saveDesign() {
    final drafts =
        List<Map<String, dynamic>>.from(box.read('design_drafts') ?? []);
    drafts.insert(0, {
      'id': DateTime.now().millisecondsSinceEpoch,
      'kind': kind.id,
      'title': kind.title,
      'pieces': pieces.toList(),
      'price': total,
      'saved_at': DateTime.now().toIso8601String(),
    });
    box.write('design_drafts', drafts.take(30).toList());
    _writeDraft();
    Get.snackbar('Đã lưu thiết kế',
        'Bản phối ${kind.title.toLowerCase()} đã nằm trong bộ sưu tập của bạn.',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: CharmpionPalette.clean,
        colorText: CharmpionPalette.ink);
  }

  void addToCart() {
    if (pieces.isEmpty) {
      Get.snackbar('Chưa có charm nào', 'Hãy thêm ít nhất một charm vào bản phối.',
          snackPosition: SnackPosition.BOTTOM);
      return;
    }
    Get.find<CartService>().addDesign(
        kind: kind.id,
        name: '${kind.title} tự thiết kế (${pieces.length} charm)',
        pieces: pieces.toList(),
        charms: [for (final index in pieces) charmOptions[index].title],
        price: total);
    Get.snackbar('Đã thêm vào giỏ', 'Bản phối ${kind.title.toLowerCase()} đang chờ bạn thanh toán.',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: CharmpionPalette.clean,
        colorText: CharmpionPalette.ink,
        mainButton: TextButton(
            onPressed: () async {
              await Get.closeCurrentSnackbar();
              Get.toNamed('/cart');
            },
            child: const Text('Xem giỏ')));
  }

  void _writeDraft() => box.write('charm_draft', pieces.toList());

  void _removeCharm(int index) {
    pieces.removeAt(index);
    _writeDraft();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Charm Studio',
              style:
                  TextStyle(fontWeight: FontWeight.w800, letterSpacing: -.5)),
          actions: [
            IconButton(
                tooltip: 'Thiết kế đã lưu',
                onPressed: () => Get.toNamed('/saved-designs'),
                icon: const Icon(Icons.collections_bookmark_outlined,
                    color: CharmpionPalette.deepSea)),
          ],
        ),
        body: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  CharmpionPalette.clean,
                  Color(0xFFEAF3FA),
                  CharmpionPalette.clean
                ],
                stops: [0, .53, 1],
              ),
            ),
            child: Column(children: [
              Expanded(
                  child: ListView(
                      padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
                      children: [
                    const Text('Chọn mẫu',
                        style: TextStyle(
                            fontSize: 23,
                            fontWeight: FontWeight.w800,
                            color: CharmpionPalette.ink)),
                    const SizedBox(height: 12),
                    SizedBox(
                        height: 92,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: designKinds.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 9),
                          itemBuilder: (context, index) {
                            final item = designKinds[index];
                            return Obx(() {
                              final active = selectedKind.value == index;
                              return Semantics(
                                  selected: active,
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(16),
                                    onTap: () => selectedKind.value = index,
                                    child: AnimatedContainer(
                                      duration: _duration(200),
                                      width: 95,
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                          gradient: active
                                              ? CharmpionPalette.coastal
                                              : CharmpionPalette.mist,
                                          borderRadius:
                                              BorderRadius.circular(16),
                                          border: Border.all(
                                              color: active
                                                  ? CharmpionPalette.deepSea
                                                  : CharmpionPalette.heaven
                                                      .withValues(alpha: .6))),
                                      child: Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Icon(item.icon,
                                                color: active
                                                    ? Colors.white
                                                    : CharmpionPalette.deepSea,
                                                size: 23),
                                            const SizedBox(height: 6),
                                            Text(item.title,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w700,
                                                    color: active
                                                        ? Colors.white
                                                        : CharmpionPalette
                                                            .ink)),
                                          ]),
                                    ),
                                  ));
                            });
                          },
                        )),
                    const SizedBox(height: 16),
                    Obx(() {
                      final selectedKindSnapshot = kind;
                      // LayoutBuilder runs later, outside GetX's dependency tracking.
                      final piecesSnapshot = List<int>.of(pieces);
                      return _productPreview(
                          selectedKindSnapshot, piecesSnapshot);
                    }),
                    const SizedBox(height: 18),
                    _charmPicker(),
                  ])),
              _bottomBar(),
            ])),
      );

  Widget _productPreview(DesignKind previewKind, List<int> previewPieces) =>
      Container(
        height: 294,
        decoration: BoxDecoration(
            gradient: CharmpionPalette.morning,
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: Colors.white.withValues(alpha: .86)),
            boxShadow: const [
              BoxShadow(
                  color: Color(0x18205B81),
                  blurRadius: 20,
                  offset: Offset(0, 8)),
            ]),
        child: LayoutBuilder(builder: (context, constraints) {
          final size = constraints.biggest;
          return Stack(clipBehavior: Clip.none, children: [
            const Positioned(
                top: 53,
                right: 33,
                child: ExcludeSemantics(
                  child:
                      Icon(Icons.auto_awesome, size: 30, color: Colors.white),
                )),
            const Positioned(
                bottom: 53,
                left: 29,
                child: ExcludeSemantics(
                  child:
                      Icon(Icons.auto_awesome, size: 19, color: Colors.white),
                )),
            Positioned.fill(
              child: TweenAnimationBuilder<double>(
                key: ValueKey(previewKind.id),
                tween: Tween(begin: 0, end: 1),
                duration: _duration(240),
                curve: Curves.easeOutCubic,
                builder: (_, progress, child) => Opacity(
                  opacity: progress,
                  child: Transform.scale(
                      scale: .94 + progress * .06, child: child),
                ),
                child: CustomPaint(
                    painter: _ProductPainter(kindId: previewKind.id)),
              ),
            ),
            Positioned(
              left: 15,
              top: 13,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .74),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  child: Text(
                    previewKind.title,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: CharmpionPalette.deepSea,
                    ),
                  ),
                ),
              ),
            ),
            ...List.generate(previewPieces.length, (index) {
              final point = _charmPosition(
                  previewKind, index, previewPieces.length, size);
              final charmIndex = previewPieces[index];
              final charm = charmOptions[charmIndex];
              return AnimatedPositioned(
                key: ValueKey((index, charmIndex)),
                duration: _duration(240),
                curve: Curves.easeOutCubic,
                left: point.dx,
                top: point.dy,
                child: TweenAnimationBuilder<double>(
                  duration: _duration(260),
                  curve: Curves.easeOutBack,
                  tween: Tween(begin: .6, end: 1),
                  builder: (_, scale, child) =>
                      Transform.scale(scale: scale, child: child),
                  child: Semantics(
                    container: true,
                    button: true,
                    label: 'Gỡ ${charm.title}',
                    child: GestureDetector(
                      onTap: () => _removeCharm(index),
                      child: _charmGem(charm, charmDiameter),
                    ),
                  ),
                ),
              );
            }),
            if (previewPieces.isEmpty)
              const Positioned(
                  left: 0,
                  right: 0,
                  bottom: 18,
                  child: Center(
                      child: Text('Bản phối của bạn sẽ hiện ở đây',
                          style: TextStyle(
                              fontSize: 12,
                              color: CharmpionPalette.mutedInk)))),
          ]);
        }),
      );

  Offset _charmPosition(
      DesignKind previewKind, int index, int count, Size size) {
    const halfCharm = charmDiameter / 2;
    final center = size.center(Offset.zero);
    Offset point;
    if (previewKind.id == 'bracelet') {
      final angle = -math.pi / 2 + (math.pi * 2 * index / math.max(count, 1));
      point =
          center + Offset.fromDirection(angle, _ProductPainter.braceletRadius);
    } else if (previewKind.id == 'necklace') {
      final fraction = count == 1 ? .5 : index / (count - 1);
      final angle = math.pi * (.11 + .78 * fraction);
      point = Offset(center.dx, _ProductPainter.necklaceTop) +
          Offset.fromDirection(angle, _ProductPainter.necklaceRadius);
    } else if (previewKind.id == 'phone_case') {
      final side = index.isEven ? -25.0 : 25.0;
      point = Offset(center.dx + side, 96 + (index ~/ 2) * 45.0);
    } else if (previewKind.id == 'hair_clip') {
      final step = math.min(45.0, 186 / math.max(count - 1, 1));
      final stagger = count > 6 ? (index.isEven ? -12.0 : 12.0) : 0.0;
      point = center + Offset(step * (index - (count - 1) / 2), stagger);
    } else {
      final stagger = index.isEven ? -15.0 : 15.0;
      point = Offset(center.dx + stagger, 83 + index * 23);
    }
    return point - const Offset(halfCharm, halfCharm);
  }

  Widget _charmGem(CharmOption charm, double diameter) => Container(
        width: diameter,
        height: diameter,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color.lerp(charm.color, Colors.white, .62)!, charm.color],
          ),
          border:
              Border.all(color: Colors.white.withValues(alpha: .9), width: 1.5),
          boxShadow: const [
            BoxShadow(
                color: Color(0x26263A4A), blurRadius: 6, offset: Offset(0, 3)),
          ],
        ),
        child:
            Icon(charm.icon, color: CharmpionPalette.ink, size: diameter * .52),
      );

  Widget _charmPicker() => Obx(() {
        final count = pieces.length;
        final isFull = count >= maxPieces;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Expanded(
              child: Text('Chọn charm',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: CharmpionPalette.ink,
                  )),
            ),
            Text('$count/$maxPieces đã chọn',
                style: TextStyle(
                  color: isFull
                      ? CharmpionPalette.cherry
                      : CharmpionPalette.mutedInk,
                  fontSize: 12,
                )),
          ]),
          const SizedBox(height: 4),
          Text(
            isFull
                ? 'Đã đủ $maxPieces charm. Gỡ một charm trên mẫu để thêm tiếp.'
                : 'Chạm để thêm. Chạm charm trên mẫu để gỡ.',
            style: TextStyle(
              fontSize: 12,
              color:
                  isFull ? CharmpionPalette.cherry : CharmpionPalette.mutedInk,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 9,
            runSpacing: 9,
            children: List.generate(
              charmOptions.length,
              (index) => _charmTile(index, enabled: !isFull),
            ),
          ),
        ]);
      });

  Widget _charmTile(int index, {required bool enabled}) {
    final charm = charmOptions[index];
    return Semantics(
      button: true,
      enabled: enabled,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: enabled
            ? () {
                if (pieces.length >= maxPieces) return;
                pieces.add(index);
                _writeDraft();
              }
            : null,
        child: Opacity(
          opacity: enabled ? 1 : .52,
          child: Container(
              width: 72,
              padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 5),
              decoration: BoxDecoration(
                  gradient: CharmpionPalette.mist,
                  borderRadius: BorderRadius.circular(16),
                  border:
                      Border.all(color: charm.color.withValues(alpha: .35))),
              child: Column(children: [
                _charmGem(charm, 36),
                const SizedBox(height: 5),
                Text(charm.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: CharmpionPalette.ink)),
                Text('+${currency.format(charm.price)}',
                    style: const TextStyle(
                        fontSize: 9, color: CharmpionPalette.mutedInk)),
              ])),
        ),
      ),
    );
  }

  Widget _bottomBar() => Obx(() => Container(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
        decoration: const BoxDecoration(
            gradient: CharmpionPalette.mist,
            boxShadow: [
              BoxShadow(
                  color: Color(0x14205B81),
                  blurRadius: 18,
                  offset: Offset(0, -3))
            ],
            borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        child: SafeArea(
            top: false,
            child: Row(children: [
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                    Text('${kind.title} · ${pieces.length} charm',
                        style: const TextStyle(
                            fontSize: 11, color: CharmpionPalette.mutedInk)),
                    Text(currency.format(total),
                        style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: CharmpionPalette.cherry)),
                  ])),
              IconButton.outlined(
                  tooltip: 'Lưu bản phối',
                  onPressed: saveDesign,
                  icon: const Icon(Icons.bookmark_add_outlined)),
              const SizedBox(width: 8),
              FilledButton.icon(
                  onPressed: addToCart,
                  icon: const Icon(Icons.add_shopping_cart),
                  label: const Text('Thêm vào giỏ'),
                  style: FilledButton.styleFrom(
                      backgroundColor: CharmpionPalette.deepSea,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 18, vertical: 14))),
            ])),
      ));
}

class _ProductPainter extends CustomPainter {
  const _ProductPainter({required this.kindId});
  final String kindId;
  static const braceletRadius = 78.0;
  static const necklaceTop = 102.0;
  static const necklaceRadius = 103.0;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final guide = Paint()
      ..shader = const LinearGradient(
        colors: [Colors.white, CharmpionPalette.sea, CharmpionPalette.heaven],
        stops: [0, .54, 1],
      ).createShader(Offset.zero & size)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.round;
    final detail = Paint()
      ..color = CharmpionPalette.deepSea.withValues(alpha: .68)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    final base = Paint()
      ..color = Colors.white.withValues(alpha: .62)
      ..style = PaintingStyle.fill;

    switch (kindId) {
      case 'bracelet':
        canvas.drawCircle(center, braceletRadius, guide);
      case 'necklace':
        final path = Path()
          ..addArc(
              Rect.fromCircle(
                  center: Offset(center.dx, necklaceTop),
                  radius: necklaceRadius),
              math.pi * .11,
              math.pi * .78);
        canvas.drawPath(path, guide);
        canvas.drawCircle(Offset(center.dx, necklaceTop + necklaceRadius), 5,
            detail..style = PaintingStyle.fill);
      case 'phone_case':
        final rect = RRect.fromRectAndRadius(
            Rect.fromCenter(center: center, width: 150, height: 232),
            const Radius.circular(28));
        canvas.drawRRect(rect, base);
        canvas.drawRRect(
            rect,
            detail
              ..style = PaintingStyle.stroke
              ..strokeWidth = 4);
        canvas.drawRRect(
            RRect.fromRectAndRadius(
                Rect.fromLTWH(center.dx - 57, center.dy - 99, 42, 32),
                const Radius.circular(10)),
            detail
              ..style = PaintingStyle.stroke
              ..strokeWidth = 5);
      case 'hair_clip':
        final rect = RRect.fromRectAndRadius(
            Rect.fromCenter(center: center, width: 218, height: 34),
            const Radius.circular(18));
        canvas.drawRRect(rect, Paint()..color = CharmpionPalette.blush);
        canvas.drawRRect(
            rect,
            detail
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2);
      case 'keychain':
      case 'bag_charm':
        canvas.drawCircle(
            Offset(center.dx, 54),
            20,
            detail
              ..style = PaintingStyle.stroke
              ..strokeWidth = 7);
        canvas.drawLine(Offset(center.dx, 74), Offset(center.dx, 256), guide);
      default:
        canvas.drawCircle(center, 82, guide);
    }
  }

  @override
  bool shouldRepaint(covariant _ProductPainter oldDelegate) =>
      oldDelegate.kindId != kindId;
}
