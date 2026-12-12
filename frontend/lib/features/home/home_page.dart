import 'package:cached_network_image/cached_network_image.dart';
import 'package:carousel_slider/carousel_slider.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:iconsax/iconsax.dart';
import 'package:intl/intl.dart';
import '../../app/brand.dart';
import '../../app/data/api_service.dart';
import '../../app/data/cart_service.dart';
import '../../app/data/notification_service.dart';
import '../builder/kind_icon.dart';
import '../builder/studio_catalog.dart';
import '../shop/product_card.dart';
import '../shop/shop_ui.dart' show message, Notice;
import '../../app/theme/charmpion_theme.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final api = Get.find<ApiService>();
  final storage = GetStorage();
  final search = TextEditingController();
  final scroll = ScrollController();
  final shopHeading = GlobalKey();
  final cart = Get.find<CartService>().items;
  final notices = Get.find<NotificationService>();
  final products = <Map<String, dynamic>>[].obs;
  final loading = true.obs;
  final loadError = RxnString();
  final selected = 0.obs;
  final activeSlide = 0.obs;
  final banners = <Map<String, dynamic>>[].obs;
  final categories = <Map<String, dynamic>>[].obs;
  final category = RxnString();
  final sort = 'newest'.obs;
  final priceRange = Rxn<RangeValues>();

  /// Design kinds the shop has real strings for; null shows every kind.
  final offeredKinds = Rxn<Set<String>>();
  static const sortLabels = {
    'newest': 'Mới nhất',
    'best_selling': 'Bán chạy',
    'price_asc': 'Giá thấp → cao',
    'price_desc': 'Giá cao → thấp',
    'rating': 'Đánh giá cao',
  };
  static const priceRanges = [
    (label: 'Dưới 100.000₫', range: RangeValues(0, 99999)),
    (label: '100.000₫ – 200.000₫', range: RangeValues(100000, 200000)),
    (label: 'Trên 200.000₫', range: RangeValues(200001, 999999999)),
  ];
  static const pink = CharmpionPalette.cherry;
  static const designKinds = [
    (
      kind: 'bracelet',
      title: 'Vòng tay',
      icon: Iconsax.watch,
      tint: CharmpionPalette.blush
    ),
    (
      kind: 'keychain',
      title: 'Móc khóa',
      icon: Iconsax.key,
      tint: CharmpionPalette.heaven
    ),
    (
      kind: 'phone_case',
      title: 'Ốp điện thoại',
      icon: Iconsax.mobile,
      tint: CharmpionPalette.sea
    ),
    (
      kind: 'hair_clip',
      title: 'Kẹp tóc',
      icon: Iconsax.magic_star,
      tint: CharmpionPalette.blush
    ),
    (
      kind: 'bag_charm',
      title: 'Dây đeo',
      icon: Iconsax.bag_2,
      tint: CharmpionPalette.heaven
    ),
    (
      kind: 'necklace',
      title: 'Vòng cổ',
      icon: Iconsax.heart,
      tint: CharmpionPalette.sea
    ),
  ];
  static const images = [
    'https://images.unsplash.com/photo-1611652022419-a9419f74343d?w=900',
    'https://images.unsplash.com/photo-1611591437281-460bfbe1220a?w=900',
    'https://images.unsplash.com/photo-1573408301185-9146fe634ad0?w=900',
  ];

  @override
  void initState() {
    super.initState();
    scroll.addListener(_syncTab);
    load();
    loadExtras();
  }

  /// Keeps the bottom bar in step with where the page is scrolled: the shop
  /// tab lights up once the product list reaches the upper half of the screen.
  void _syncTab() {
    final box = shopHeading.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.attached) return;
    final top = box.localToGlobal(Offset.zero).dy;
    selected.value = top < MediaQuery.sizeOf(context).height / 2 ? 1 : 0;
  }

  Future<void> loadExtras() async {
    try {
      categories.assignAll(await api.categories());
    } catch (_) {}
    try {
      banners.assignAll(await api.banners());
    } catch (_) {}
    try {
      offeredKinds.value =
          StudioCatalog.fromJson(await api.studioCatalog()).offeredKinds;
    } catch (_) {}
  }

  void openBanner(String? target) {
    if (target == null || target.isEmpty) return;
    if (target.startsWith('category:')) {
      category.value = target.substring('category:'.length);
      load();
      _openShop();
    } else if (target.startsWith('product:')) {
      Get.toNamed('/products/${target.substring('product:'.length)}');
    } else if (target == 'studio') {
      Get.toNamed('/builder');
    } else if (target == 'vouchers') {
      Get.toNamed('/vouchers');
    }
  }

  @override
  void dispose() {
    search.dispose();
    scroll.removeListener(_syncTab);
    scroll.dispose();
    super.dispose();
  }

  void _openShop() {
    selected.value = 1;
    final heading = shopHeading.currentContext;
    if (heading != null) {
      Scrollable.ensureVisible(heading,
          duration: _motion, curve: Curves.easeOutCubic);
    }
  }

  Duration get _motion => MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : const Duration(milliseconds: 380);

  Future<void> load() async {
    loading.value = true;
    loadError.value = null;
    try {
      final data = await api.products(
          search: search.text.trim(),
          category: category.value,
          sort: sort.value,
          minPrice: priceRange.value?.start.round(),
          maxPrice: priceRange.value?.end.round());
      products.assignAll(data.map((e) => Map<String, dynamic>.from(e)));
    } catch (error) {
      products.clear();
      loadError.value = message(error);
    } finally {
      loading.value = false;
    }
  }

  String money(dynamic value) =>
      NumberFormat.currency(locale: 'vi_VN', symbol: '₫', decimalDigits: 0)
          .format(num.tryParse('$value') ?? 0);

  @override
  Widget build(BuildContext context) => Obx(() => Scaffold(
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFE5EFF9), CharmpionPalette.clean],
              stops: [0, .48],
            ),
          ),
          child: SafeArea(
            child: CustomScrollView(controller: scroll, slivers: [
              SliverToBoxAdapter(child: _header()),
              SliverToBoxAdapter(child: _search()),
              const SliverToBoxAdapter(child: SizedBox(height: 20)),
              SliverToBoxAdapter(child: _hero()),
              SliverToBoxAdapter(child: _designKinds()),
              SliverToBoxAdapter(
                  child:
                      KeyedSubtree(key: shopHeading, child: _sectionTitle())),
              SliverToBoxAdapter(child: _filters()),
              if (loading.value && products.isEmpty)
                const SliverToBoxAdapter(
                    child: Center(
                        child: Padding(
                            padding: EdgeInsets.all(32),
                            child: CircularProgressIndicator(color: pink))))
              else if (loadError.value != null)
                SliverToBoxAdapter(child: Notice(loadError.value!, retry: load))
              else if (products.isEmpty)
                const SliverToBoxAdapter(
                    child: Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: Text('Chưa tìm thấy sản phẩm phù hợp.')),
                ))
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 100),
                  sliver: SliverGrid(
                    delegate: SliverChildBuilderDelegate(
                        (context, index) => ProductCard(products[index]),
                        childCount: products.length),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            mainAxisSpacing: 14,
                            crossAxisSpacing: 12,
                            childAspectRatio: .6),
                  ),
                ),
            ]),
          ),
        ),
        bottomNavigationBar: Obx(() => NavigationBar(
              height: 68,
              selectedIndex: selected.value,
              onDestinationSelected: (index) {
                switch (index) {
                  case 0:
                    selected.value = 0;
                    if (_motion == Duration.zero) {
                      scroll.jumpTo(0);
                    } else {
                      scroll.animateTo(0,
                          duration: _motion, curve: Curves.easeOutCubic);
                    }
                  case 1:
                    _openShop();
                  case 2:
                    Get.toNamed('/builder');
                  case 3:
                    Get.toNamed('/account');
                }
              },
              destinations: const [
                NavigationDestination(
                    icon: Icon(Iconsax.home), label: 'Trang chủ'),
                NavigationDestination(
                    icon: Icon(Iconsax.category), label: 'Khám phá'),
                NavigationDestination(
                    icon: Icon(Iconsax.magic_star), label: 'Thiết kế'),
                NavigationDestination(
                    icon: Icon(Iconsax.user), label: 'Tài khoản'),
              ],
            )),
      ));

  Widget _header() => Padding(
        padding: const EdgeInsets.fromLTRB(22, 16, 22, 12),
        child: Row(children: [
          const Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: CharmpionWordmark(height: 44),
            ),
          ),
          const Spacer(),
          Badge(
            isLabelVisible: notices.unread.value > 0,
            label: Text('${notices.unread.value}'),
            offset: const Offset(-6, 6),
            child: IconButton(
                tooltip: 'Thông báo',
                onPressed: () async {
                  if (await api.requireLogin()) {
                    await Get.toNamed('/notifications');
                    notices.refreshCount();
                  }
                },
                icon: const Icon(Iconsax.notification,
                    color: CharmpionPalette.ink)),
          ),
          Stack(alignment: Alignment.topRight, children: [
            IconButton(
                tooltip: 'Túi hàng',
                onPressed: _showCart,
                icon: const Icon(Iconsax.bag_2, color: CharmpionPalette.ink)),
            if (cart.isNotEmpty)
              CircleAvatar(
                  radius: 8,
                  backgroundColor: CharmpionPalette.lips,
                  child: Text('${cart.length}',
                      style:
                          const TextStyle(fontSize: 10, color: Colors.white))),
          ]),
        ]),
      );

  Widget _search() => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 22),
        child: TextField(
          controller: search,
          onSubmitted: (value) {
            storage.write('recent_search', value);
            loading.value = true;
            load();
            _openShop();
          },
          decoration: InputDecoration(
              hintText: 'Tìm món charm bạn yêu thích...',
              prefixIcon: const Icon(Iconsax.search_normal),
              filled: true,
              fillColor: Colors.white.withValues(alpha: .86),
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(color: CharmpionPalette.line)),
              contentPadding: const EdgeInsets.symmetric(vertical: 15)),
        ),
      );

  Widget _dots(int count) => Obx(() => Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(count, (index) {
          final active = activeSlide.value == index;
          return AnimatedContainer(
            duration: _motion,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: active ? 20 : 7,
            height: 7,
            decoration: BoxDecoration(
              color:
                  active ? CharmpionPalette.deepSea : CharmpionPalette.heaven,
              borderRadius: BorderRadius.circular(8),
            ),
          );
        }),
      ));

  Widget _bannerCarousel() => Column(children: [
        CarouselSlider.builder(
          itemCount: banners.length,
          options: CarouselOptions(
            height: 200,
            viewportFraction: 1,
            autoPlay: banners.length > 1 && _motion != Duration.zero,
            autoPlayInterval: const Duration(seconds: 5),
            onPageChanged: (index, _) => activeSlide.value = index,
          ),
          itemBuilder: (context, index, _) {
            final banner = banners[index];
            final target = banner['target_url'] as String?;
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Material(
                borderRadius: BorderRadius.circular(26),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => openBanner(target),
                  child: Stack(fit: StackFit.expand, children: [
                    CachedNetworkImage(
                      imageUrl: mediaUrl(banner['image_url']),
                      fit: BoxFit.cover,
                      errorWidget: (_, __, ___) => const DecoratedBox(
                          decoration: BoxDecoration(
                              gradient: CharmpionPalette.morning)),
                    ),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                          colors: [Color(0xCC1B2B3A), Color(0x001B2B3A)],
                        ),
                      ),
                    ),
                    // The text keeps to the left 58%, so the photo's subject
                    // on the right stays clear.
                    FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: .58,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 18, 0, 18),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${banner['title'] ?? ''}',
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 21,
                                    height: 1.15,
                                    fontWeight: FontWeight.w900)),
                            if (target != null && target.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              const Text('Xem ngay →',
                                  style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700)),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ]),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 11),
        _dots(banners.length),
      ]);

  Widget _hero() {
    if (banners.isNotEmpty) return _bannerCarousel();
    final slides = [
      (
        title: 'Chạm là\nthành charm',
        action: 'Mở Studio',
        gradient: CharmpionPalette.morning,
        onTap: () => Get.toNamed('/builder')
      ),
      (
        title: 'Món xinh\nmỗi ngày',
        action: 'Xem cửa hàng',
        gradient: CharmpionPalette.rose,
        onTap: _openShop
      ),
      (
        title: 'Tự phối\nvòng tay',
        action: 'Phối vòng tay',
        gradient: CharmpionPalette.mist,
        onTap: () => Get.toNamed('/builder', arguments: 'bracelet')
      ),
    ];
    return Column(children: [
      CarouselSlider.builder(
        itemCount: slides.length,
        options: CarouselOptions(
          height: 229,
          viewportFraction: 1,
          enableInfiniteScroll: false,
          onPageChanged: (index, _) => activeSlide.value = index,
        ),
        itemBuilder: (context, index, _) {
          final slide = slides[index];
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(26),
              child: DecoratedBox(
                decoration: BoxDecoration(gradient: slide.gradient),
                child: Stack(fit: StackFit.expand, children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: FractionallySizedBox(
                      widthFactor: .48,
                      heightFactor: 1,
                      child: ClipRRect(
                        borderRadius: const BorderRadius.only(
                          topLeft: Radius.elliptical(88, 128),
                          bottomLeft: Radius.elliptical(70, 120),
                        ),
                        child: CachedNetworkImage(
                          imageUrl: images[index],
                          fit: BoxFit.cover,
                          fadeInDuration: _motion,
                          errorWidget: (_, __, ___) => const ColoredBox(
                            color: CharmpionPalette.heaven,
                            child: Icon(Iconsax.magic_star,
                                color: CharmpionPalette.deepSea, size: 46),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: .59,
                      child: Padding(
                        padding: const EdgeInsets.only(left: 20, right: 8),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.auto_awesome,
                                color: CharmpionPalette.deepSea, size: 21),
                            const SizedBox(height: 9),
                            Text(slide.title,
                                style: const TextStyle(
                                  color: CharmpionPalette.ink,
                                  fontSize: 29,
                                  letterSpacing: -.8,
                                  fontWeight: FontWeight.w900,
                                  height: 1.06,
                                )),
                            const SizedBox(height: 14),
                            FilledButton(
                              onPressed: slide.onTap,
                              child: Text(slide.action),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ]),
              ),
            ),
          );
        },
      ),
      const SizedBox(height: 11),
      Obx(() => Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(slides.length, (index) {
              final active = activeSlide.value == index;
              return AnimatedContainer(
                duration: _motion,
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: active ? 20 : 7,
                height: 7,
                decoration: BoxDecoration(
                  color: active
                      ? CharmpionPalette.deepSea
                      : CharmpionPalette.heaven,
                  borderRadius: BorderRadius.circular(8),
                ),
              );
            }),
          )),
    ]);
  }

  Widget _sectionTitle() => Padding(
        padding: const EdgeInsets.fromLTRB(22, 24, 22, 14),
        child: Row(children: [
          const Expanded(
              child: Text('Mua charm',
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: CharmpionPalette.ink))),
          TextButton(
              onPressed: () => Get.toNamed('/builder'),
              child: const Text('Tự thiết kế →',
                  style: TextStyle(color: pink, fontWeight: FontWeight.w700))),
        ]),
      );

  Widget _filters() => Obx(() {
        final range = priceRange.value;
        return Column(children: [
          SizedBox(
            height: 40,
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              scrollDirection: Axis.horizontal,
              children: [
                for (final item in [
                  {'name': 'Tất cả', 'slug': null},
                  ...categories
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text('${item['name']}'),
                      selected: category.value == item['slug'],
                      onSelected: (_) {
                        category.value = item['slug'] as String?;
                        load();
                      },
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
            child: Row(children: [
              PopupMenuButton<String>(
                tooltip: 'Sắp xếp',
                initialValue: sort.value,
                onSelected: (value) {
                  sort.value = value;
                  load();
                },
                itemBuilder: (_) => [
                  for (final entry in sortLabels.entries)
                    PopupMenuItem(value: entry.key, child: Text(entry.value))
                ],
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Iconsax.sort, size: 18),
                    const SizedBox(width: 6),
                    Text(sortLabels[sort.value]!,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                  ]),
                ),
              ),
              const Spacer(),
              PopupMenuButton<int>(
                tooltip: 'Lọc theo giá',
                onSelected: (index) {
                  priceRange.value =
                      index < 0 ? null : priceRanges[index].range;
                  load();
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(value: -1, child: Text('Mọi mức giá')),
                  for (var i = 0; i < priceRanges.length; i++)
                    PopupMenuItem(value: i, child: Text(priceRanges[i].label)),
                ],
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Iconsax.filter,
                        size: 18, color: range == null ? null : pink),
                    const SizedBox(width: 6),
                    Text(
                        range == null
                            ? 'Mức giá'
                            : priceRanges
                                .firstWhere((p) => p.range == range)
                                .label,
                        style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: range == null ? null : pink)),
                  ]),
                ),
              ),
            ]),
          ),
        ]);
      });

  Widget _designKinds() => Padding(
        padding: const EdgeInsets.only(top: 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 22),
            child: Text('Chọn mẫu để thiết kế',
                style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: CharmpionPalette.ink)),
          ),
          const SizedBox(height: 12),
          Obx(() {
            final offered = offeredKinds.value;
            final kinds = [
              for (final item in designKinds)
                if (offered == null || offered.contains(item.kind)) item
            ];
            return SizedBox(
              height: 98,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                scrollDirection: Axis.horizontal,
                itemCount: kinds.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (context, index) {
                  final item = kinds[index];
                  return InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => Get.toNamed('/builder', arguments: item.kind),
                    child: Container(
                      width: 112,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              Colors.white,
                              item.tint.withValues(alpha: .29)
                            ],
                          ),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                              color: item.tint.withValues(alpha: .42))),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: .76),
                                    shape: BoxShape.circle),
                                child: Center(
                                  child: KindIcon(item.kind,
                                      color: CharmpionPalette.deepSea,
                                      size: 22),
                                )),
                            Text(item.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: CharmpionPalette.ink)),
                          ]),
                    ),
                  );
                },
              ),
            );
          }),
        ]),
      );

  void _showCart() => Get.toNamed('/cart');
}
