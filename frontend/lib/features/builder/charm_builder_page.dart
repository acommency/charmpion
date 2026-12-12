import 'dart:math' as math;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:intl/intl.dart';
import '../../app/data/api_service.dart';
import '../../app/data/cart_service.dart';
import '../../app/theme/charmpion_theme.dart';
import 'charm_credits_page.dart';
import 'design_preview.dart';
import 'kind_icon.dart';
import 'studio_catalog.dart';

typedef DesignKind = ({
  String id,
  String title,
  String hint,
  IconData icon,
  int basePrice
});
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
    title: 'Dây đeo',
    hint: 'Cho điện thoại hay túi xách',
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

class CharmBuilderPage extends StatefulWidget {
  const CharmBuilderPage({super.key});
  @override
  State<CharmBuilderPage> createState() => _CharmBuilderPageState();
}

class _CharmBuilderPageState extends State<CharmBuilderPage> {
  final box = GetStorage();
  final api = Get.find<ApiService>();

  /// The charm ids on the design, in order.
  final pieces = <int>[].obs;
  late final RxInt selectedKind;

  /// The real string the charms go on, when the shop has some for the kind.
  final selectedBase = RxnInt();
  StudioCatalog? catalog;
  Object? error;
  static const charmDiameter = 40.0;
  static final currency =
      NumberFormat.currency(locale: 'vi_VN', symbol: '₫', decimalDigits: 0);

  int get maxPieces => base?.maxPieces ?? catalog?.maxPieces ?? 8;

  /// The picked string, if it belongs to the current design kind.
  StudioBase? get base {
    final picked = catalog?.baseById[selectedBase.value];
    return picked != null && picked.kind == kind.id ? picked : null;
  }

  Duration _duration(int milliseconds) =>
      MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : Duration(milliseconds: milliseconds);

  DesignKind get kind => designKinds[selectedKind.value];
  int get total =>
      (base?.price ?? kind.basePrice) +
      pieces.fold<int>(0, (sum, id) => sum + (catalog?.byId[id]?.price ?? 0));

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
    _load();
  }

  Future<void> _load() async {
    setState(() => error = null);
    try {
      final loaded = StudioCatalog.fromJson(await api.studioCatalog());
      if (!mounted) return;
      setState(() => catalog = loaded);
      // Once the shop has real strings, only their kinds are offered.
      final offered = loaded.offeredKinds;
      if (offered != null && !offered.contains(kind.id)) {
        selectedKind.value =
            designKinds.indexWhere((item) => offered.contains(item.id));
      }
      _restoreDraft(loaded);
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  /// Opens a saved design or the last draft. Charms the shop no longer sells
  /// are left out, and the customer is told.
  void _restoreDraft(StudioCatalog loaded) {
    final arguments = Get.arguments;
    final Map? design = arguments is Map
        ? arguments
        : box.read('charm_draft_ids') != null
            ? {'charm_ids': box.read('charm_draft_ids')}
            : box.read('charm_draft') != null
                ? {'pieces': box.read('charm_draft')}
                : null;
    final savedBase = design?['base_id'] ?? box.read('charm_draft_base');
    if (savedBase is num && loaded.baseById[savedBase.toInt()] != null) {
      selectedBase.value = savedBase.toInt();
    }
    _pickBase(loaded);
    if (design == null) return;
    final requested = (design['charm_ids'] ?? design['pieces']) as List? ?? [];
    final ids = loaded
        .idsOf(design)
        .where((id) => loaded.byId[id]?.fits(kind.id) ?? false)
        .take(maxPieces)
        .toList();
    pieces.assignAll(ids);
    if (ids.length < requested.length) {
      Get.snackbar('Một số charm đã ngừng bán',
          'Bản phối đã bỏ những charm cửa hàng không còn bán.',
          snackPosition: SnackPosition.BOTTOM);
    }
    _writeDraft();
  }

  /// Keeps the picked string if it suits the design kind, otherwise picks the
  /// shop's first one in stock, then trims charms beyond its limit.
  void _pickBase(StudioCatalog loaded) {
    final options = loaded.basesFor(kind.id);
    if (base == null) {
      selectedBase.value =
          (options.firstWhereOrNull((b) => !b.soldOut) ?? options.firstOrNull)
              ?.id;
    }
    // Charms made for another kind (hair clip charms on a bracelet) go.
    final unfit =
        pieces.where((id) => !(loaded.byId[id]?.fits(kind.id) ?? false));
    if (unfit.isNotEmpty) {
      final count = unfit.length;
      pieces.removeWhere((id) => !(loaded.byId[id]?.fits(kind.id) ?? false));
      Get.snackbar('Đã bỏ $count charm',
          'Những charm này không dùng cho ${kind.title.toLowerCase()}.',
          snackPosition: SnackPosition.BOTTOM);
    }
    _trimToLimit();
  }

  void _selectBase(StudioBase next) {
    selectedBase.value = next.id;
    _trimToLimit();
    _writeDraft();
  }

  void _trimToLimit() {
    if (pieces.length <= maxPieces) return;
    final removed = pieces.length - maxPieces;
    pieces.removeRange(maxPieces, pieces.length);
    Get.snackbar(
        'Đã bớt $removed charm', 'Mẫu này gắn được tối đa $maxPieces charm.',
        snackPosition: SnackPosition.BOTTOM);
  }

  /// Positions in [designKinds] of the kinds the shop offers.
  List<int> get _visibleKinds {
    final offered = catalog?.offeredKinds;
    return [
      for (final (index, item) in designKinds.indexed)
        if (offered == null || offered.contains(item.id)) index
    ];
  }

  /// The charms that go on the current kind.
  List<StudioCharm> get _kindCharms => [
        for (final charm in catalog!.charms)
          if (charm.fits(kind.id)) charm
      ];

  /// The charm group being browsed; null shows every group.
  final group = RxnString();

  /// Groups of the current kind's charms, in the admin's order.
  List<String> get _groups => [
        ...{
          for (final charm in _kindCharms)
            if (charm.group != null) charm.group!
        }
      ];

  /// How many more of this charm can still go on the design.
  int _left(StudioCharm charm) => charm.stock == null
      ? maxPieces
      : charm.stock! - pieces.where((id) => id == charm.id).length;

  void saveDesign() {
    final drafts =
        List<Map<String, dynamic>>.from(box.read('design_drafts') ?? []);
    drafts.insert(0, {
      'id': DateTime.now().millisecondsSinceEpoch,
      'kind': kind.id,
      'title': base == null ? kind.title : '${kind.title} · ${base!.name}',
      if (base != null) 'base_id': base!.id,
      if (base != null) 'base': base!.name,
      'charm_ids': pieces.toList(),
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
    final loaded = catalog;
    if (pieces.isEmpty || loaded == null) {
      Get.snackbar(
          'Chưa có charm nào', 'Hãy thêm ít nhất một charm vào bản phối.',
          snackPosition: SnackPosition.BOTTOM);
      return;
    }
    final charms = [for (final id in pieces) loaded.byId[id]!];
    final picked = base;
    if (picked != null && picked.soldOut) {
      Get.snackbar('Dây đã hết hàng', 'Hãy chọn dây khác cho bản phối.',
          snackPosition: SnackPosition.BOTTOM);
      return;
    }
    Get.find<CartService>().addDesign(
        kind: kind.id,
        baseId: picked?.id,
        name: picked == null
            ? '${kind.title} tự thiết kế (${pieces.length} charm)'
            : '${kind.title} tự thiết kế · ${picked.name} (${pieces.length} charm)',
        charmIds: pieces.toList(),
        charms: [for (final charm in charms) charm.name],
        imageUrl: picked?.imageUrl ??
            charms
                .firstWhereOrNull((charm) => charm.imageUrl != null)
                ?.imageUrl,
        price: total);
    Get.snackbar('Đã thêm vào giỏ',
        'Bản phối ${kind.title.toLowerCase()} đang chờ bạn thanh toán.',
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

  void _writeDraft() {
    box.write('charm_draft_ids', pieces.toList());
    box.write('charm_draft_base', base?.id);
    box.remove('charm_draft');
  }

  void _removeCharm(int index) {
    pieces.removeAt(index);
    _writeDraft();
  }

  void _moveCharm(int index, int step) {
    final target = index + step;
    if (target < 0 || target >= pieces.length) return;
    final id = pieces.removeAt(index);
    pieces.insert(target, id);
    _writeDraft();
  }

  /// What a customer can do with a charm already on the design.
  void _charmActions(int index) {
    final charm = catalog?.byId[pieces[index]];
    if (charm == null) return;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: CharmBead(charm, size: 44),
            title: Text(charm.name,
                style: const TextStyle(fontWeight: FontWeight.w800)),
            subtitle: Text('Vị trí ${index + 1}/${pieces.length} · '
                '${charm.dangle ? 'charm treo' : 'charm xỏ'}'),
          ),
          if (pieces.length > 1)
            Row(children: [
              Expanded(
                child: TextButton.icon(
                    onPressed: index == 0
                        ? null
                        : () {
                            Navigator.pop(context);
                            _moveCharm(index, -1);
                          },
                    icon: const Icon(Icons.chevron_left),
                    label: const Text('Dời sang trái')),
              ),
              Expanded(
                child: TextButton.icon(
                    onPressed: index == pieces.length - 1
                        ? null
                        : () {
                            Navigator.pop(context);
                            _moveCharm(index, 1);
                          },
                    icon: const Icon(Icons.chevron_right),
                    label: const Text('Dời sang phải')),
              ),
            ]),
          ListTile(
            leading: const Icon(Icons.delete_outline,
                color: CharmpionPalette.cherry),
            title: const Text('Gỡ charm này',
                style: TextStyle(color: CharmpionPalette.cherry)),
            onTap: () {
              Navigator.pop(context);
              _removeCharm(index);
            },
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Charm Studio',
              style:
                  TextStyle(fontWeight: FontWeight.w800, letterSpacing: -.5)),
          actions: [
            IconButton(
                tooltip: 'Nguồn ảnh charm',
                onPressed: () => Get.to(() => const CharmCreditsPage()),
                icon: const Icon(Icons.info_outline,
                    color: CharmpionPalette.mutedInk)),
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
                          itemCount: _visibleKinds.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 9),
                          itemBuilder: (context, position) {
                            final index = _visibleKinds[position];
                            final item = designKinds[index];
                            return Obx(() {
                              final active = selectedKind.value == index;
                              return Semantics(
                                  selected: active,
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(16),
                                    onTap: () {
                                      selectedKind.value = index;
                                      if (catalog != null) {
                                        _pickBase(catalog!);
                                        _writeDraft();
                                      }
                                    },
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
                                            KindIcon(item.id,
                                                color: active
                                                    ? Colors.white
                                                    : CharmpionPalette.deepSea,
                                                size: 26),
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
                      selectedBase.value;
                      final picked = base;
                      final options =
                          catalog?.basesFor(selectedKindSnapshot.id) ??
                              const <StudioBase>[];
                      return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (options.isNotEmpty) ...[
                              _basePicker(options, picked),
                              const SizedBox(height: 14),
                            ],
                            picked == null
                                ? _productPreview(
                                    selectedKindSnapshot, piecesSnapshot)
                                : _realPreview(selectedKindSnapshot, picked,
                                    piecesSnapshot),
                          ]);
                    }),
                    const SizedBox(height: 18),
                    if (catalog != null)
                      _charmPicker()
                    else if (error != null)
                      Center(
                          child: Column(children: [
                        const Text('Chưa tải được danh sách charm.',
                            style: TextStyle(color: CharmpionPalette.mutedInk)),
                        TextButton(
                            onPressed: _load, child: const Text('Thử lại')),
                      ]))
                    else
                      const Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(child: CircularProgressIndicator())),
                  ])),
              _bottomBar(),
            ])),
      );

  /// What customers call the thing charms go on, for a design kind.
  static String _baseNoun(String kind) => switch (kind) {
        'hair_clip' => 'kẹp',
        'phone_case' => 'ốp',
        'keychain' => 'móc',
        _ => 'dây',
      };

  /// The shop's real strings for this kind, to choose from.
  Widget _basePicker(List<StudioBase> options, StudioBase? picked) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Chọn ${_baseNoun(kind.id)}',
            style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: CharmpionPalette.ink)),
        const SizedBox(height: 10),
        SizedBox(
          height: 138,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: options.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final option = options[index];
              final active = option.id == picked?.id;
              return Semantics(
                selected: active,
                button: true,
                label: option.soldOut ? '${option.name}, hết hàng' : null,
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: option.soldOut ? null : () => _selectBase(option),
                  child: Opacity(
                    opacity: option.soldOut ? .5 : 1,
                    child: AnimatedContainer(
                      duration: _duration(200),
                      width: 116,
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                            color: active
                                ? CharmpionPalette.deepSea
                                : CharmpionPalette.line,
                            width: active ? 2 : 1),
                      ),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Center(
                                child: option.imageUrl == null
                                    ? const Icon(Icons.gesture,
                                        color: CharmpionPalette.heaven)
                                    : CachedNetworkImage(
                                        imageUrl: mediaUrl(option.imageUrl),
                                        fit: BoxFit.contain,
                                        errorWidget: (_, __, ___) => const Icon(
                                            Icons.gesture,
                                            color: CharmpionPalette.heaven)),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(option.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: CharmpionPalette.ink)),
                            Text(
                                option.soldOut
                                    ? 'Hết hàng'
                                    : currency.format(option.price),
                                style: const TextStyle(
                                    fontSize: 11,
                                    color: CharmpionPalette.cherry)),
                          ]),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ]);

  /// The design on the photo of the real string.
  Widget _realPreview(
          DesignKind previewKind, StudioBase picked, List<int> previewPieces) =>
      Container(
        height: 330,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.white, CharmpionPalette.clean],
            ),
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: CharmpionPalette.line),
            boxShadow: const [
              BoxShadow(
                  color: Color(0x18205B81),
                  blurRadius: 20,
                  offset: Offset(0, 8)),
            ]),
        child: Stack(children: [
          Positioned.fill(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 34, 8, 26),
              child: DesignPreview(
                base: picked,
                charms: [
                  for (final id in previewPieces)
                    if (catalog?.byId[id] case final charm?) charm
                ],
                onCharmTap: _charmActions,
              ),
            ),
          ),
          Positioned(
            left: 14,
            top: 12,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: CharmpionPalette.haze,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: Text('${previewKind.title} · ${picked.name}',
                    style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: CharmpionPalette.deepSea)),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 10,
            child: Text(
                previewPieces.isEmpty
                    ? 'Chọn charm bên dưới để gắn lên ${_baseNoun(previewKind.id)}'
                    : 'Chạm vào charm trên ${_baseNoun(previewKind.id)} để đổi chỗ hoặc gỡ',
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 12, color: CharmpionPalette.mutedInk)),
          ),
        ]),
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
              final charmId = previewPieces[index];
              final charm = catalog!.byId[charmId]!;
              return AnimatedPositioned(
                key: ValueKey((index, charmId)),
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
                    label: 'Gỡ ${charm.name}',
                    child: GestureDetector(
                      onTap: () => _charmActions(index),
                      child: CharmBead(charm, size: charmDiameter),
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
                : 'Chạm để thêm. Chạm charm trên mẫu để đổi chỗ hoặc gỡ.',
            style: TextStyle(
              fontSize: 12,
              color:
                  isFull ? CharmpionPalette.cherry : CharmpionPalette.mutedInk,
            ),
          ),
          const SizedBox(height: 12),
          if (_groups.length > 1) ...[
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final name in [null, ..._groups])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(name ?? 'Tất cả'),
                        selected: (_groups.contains(group.value)
                                ? group.value
                                : null) ==
                            name,
                        onSelected: (_) => group.value = name,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
          Wrap(
            spacing: 9,
            runSpacing: 9,
            children: [
              for (final charm in _kindCharms)
                if (!_groups.contains(group.value) ||
                    charm.group == group.value)
                  _charmTile(charm, isFull: isFull),
            ],
          ),
          if (_kindCharms.isEmpty)
            const Text('Cửa hàng đang cập nhật charm. Bạn quay lại sau nhé.',
                style: TextStyle(color: CharmpionPalette.mutedInk)),
        ]);
      });

  Widget _charmTile(StudioCharm charm, {required bool isFull}) {
    final left = _left(charm);
    final soldOut = charm.stock != null && charm.stock! <= 0;
    final enabled = !isFull && left > 0;
    return Semantics(
      button: true,
      enabled: enabled,
      label: soldOut ? '${charm.name}, hết hàng' : null,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: enabled
            ? () {
                if (pieces.length >= maxPieces || _left(charm) <= 0) return;
                pieces.add(charm.id);
                _writeDraft();
              }
            : null,
        child: Opacity(
          opacity: enabled ? 1 : .52,
          child: Container(
              width: 76,
              padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 5),
              decoration: BoxDecoration(
                  gradient: CharmpionPalette.mist,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                      color: (charm.color ?? CharmpionPalette.heaven)
                          .withValues(alpha: .35))),
              child: Column(children: [
                CharmBead(charm, size: 42),
                const SizedBox(height: 5),
                Text(charm.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: CharmpionPalette.ink)),
                Text(
                    soldOut
                        ? 'Hết hàng'
                        : charm.stock != null && left <= 0
                            ? 'Đã chọn hết'
                            : charm.stock != null && left <= 5
                                ? 'Còn $left'
                                : '+${currency.format(charm.price)}',
                    style: TextStyle(
                        fontSize: 9,
                        color: charm.stock != null && left <= 5
                            ? CharmpionPalette.cherry
                            : CharmpionPalette.mutedInk)),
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
