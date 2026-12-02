import 'package:cached_network_image/cached_network_image.dart';
import 'package:carousel_slider/carousel_slider.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:iconsax/iconsax.dart';
import 'package:intl/intl.dart';
import '../../app/data/api_service.dart';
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
  final cart = <Map<String, dynamic>>[].obs;
  final products = <Map<String, dynamic>>[].obs;
  final loading = true.obs;
  final selected = 0.obs;
  final activeSlide = 0.obs;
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
      title: 'Dây túi',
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
    load();
  }

  @override
  void dispose() {
    search.dispose();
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
    try {
      final data = await api.products(search: search.text.trim());
      products.assignAll(data.map((e) => Map<String, dynamic>.from(e)));
    } catch (_) {
      products.assignAll([
        {
          'id': 1,
          'name': 'Daisy Dream',
          'price': 89000,
          'description': 'Charm hoa cúc handmade',
          'image_url': images[0]
        },
        {
          'id': 2,
          'name': 'Pearl Cloud',
          'price': 119000,
          'description': 'Ngọc trai ánh sữa',
          'image_url': images[1]
        },
        {
          'id': 3,
          'name': 'Berry Pop',
          'price': 79000,
          'description': 'Sắc đỏ mọng',
          'image_url': images[2]
        },
        {
          'id': 4,
          'name': 'Moonlight',
          'price': 99000,
          'description': 'Lấp lánh dịu dàng',
          'image_url': images[1]
        },
      ]);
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
              if (loading.value)
                const SliverToBoxAdapter(
                    child: Center(
                        child: Padding(
                            padding: EdgeInsets.all(32),
                            child: CircularProgressIndicator(color: pink))))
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
                        (context, index) =>
                            _productCard(products[index], index),
                        childCount: products.length),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            mainAxisSpacing: 14,
                            crossAxisSpacing: 12,
                            childAspectRatio: .71),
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
                    Get.toNamed('/login');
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
          Container(
            width: 39,
            height: 39,
            decoration: BoxDecoration(
              gradient: CharmpionPalette.coastal,
              borderRadius: BorderRadius.circular(13),
            ),
            child: const Icon(Iconsax.heart5, color: Colors.white, size: 22),
          ),
          const SizedBox(width: 10),
          const Text('charmpion',
              style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -1,
                  color: CharmpionPalette.ink)),
          const Spacer(),
          IconButton(
              tooltip: 'Tài khoản',
              onPressed: () => Get.toNamed('/login'),
              icon: const Icon(Iconsax.user, color: CharmpionPalette.ink)),
          Stack(alignment: Alignment.topRight, children: [
            IconButton(
                tooltip: 'Túi hàng',
                onPressed: _showCart,
                icon: const Icon(Iconsax.bag_2, color: CharmpionPalette.ink)),
            if (cart.isNotEmpty)
              CircleAvatar(
                  radius: 8,
                  backgroundColor: pink,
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
                  borderSide: const BorderSide(color: Color(0xFFD4E3F0))),
              contentPadding: const EdgeInsets.symmetric(vertical: 15)),
        ),
      );

  Widget _hero() {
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
          SizedBox(
            height: 98,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              scrollDirection: Axis.horizontal,
              itemCount: designKinds.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final item = designKinds[index];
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
                              child: Icon(item.icon,
                                  color: CharmpionPalette.deepSea, size: 19)),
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
          ),
        ]),
      );

  Widget _productCard(Map<String, dynamic> product, int index) =>
      GestureDetector(
        onTap: () => _add(product),
        child: Container(
          decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              boxShadow: [
                BoxShadow(
                    color: Colors.black.withValues(alpha: .035),
                    blurRadius: 14,
                    offset: const Offset(0, 5))
              ]),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
                child: Stack(fit: StackFit.expand, children: [
              ClipRRect(
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(18)),
                  child: CachedNetworkImage(
                      imageUrl: '${product['image_url'] ?? images[index % 3]}',
                      fit: BoxFit.cover,
                      errorWidget: (context, url, error) => Container(
                          color: CharmpionPalette.heaven,
                          child: const Icon(Iconsax.heart,
                              color: CharmpionPalette.sea)))),
            ])),
            Padding(
                padding: const EdgeInsets.fromLTRB(11, 9, 11, 11),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (product['category'] case final String category)
                        Text(category,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 11,
                                color: CharmpionPalette.mutedInk)),
                      Text('${product['name']}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: CharmpionPalette.ink)),
                      const SizedBox(height: 4),
                      Row(children: [
                        Expanded(
                            child: Text(money(product['price']),
                                style: const TextStyle(
                                    color: pink, fontWeight: FontWeight.w800))),
                        const Icon(Iconsax.add_circle5,
                            color: CharmpionPalette.deepSea, size: 23),
                      ]),
                    ])),
          ]),
        ),
      );

  void _add(Map<String, dynamic> product) {
    cart.add(product);
    Get.snackbar('Đã thêm vào túi', '${product['name']} đang chờ bạn nhé',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: CharmpionPalette.clean,
        colorText: CharmpionPalette.ink);
  }

  void _showCart() => Get.bottomSheet(
        Container(
          padding: const EdgeInsets.all(24),
          decoration: const BoxDecoration(
              gradient: CharmpionPalette.mist,
              borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
          child: SafeArea(child: Obx(() {
            final items = List<Map<String, dynamic>>.of(cart);
            return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Túi xinh của bạn',
                      style:
                          TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 12),
                  if (items.isEmpty)
                    const Padding(
                        padding: EdgeInsets.symmetric(vertical: 22),
                        child: Text(
                            'Túi đang trống, chọn một món thật xinh nhé!')),
                  if (items.isNotEmpty) ...[
                    Flexible(
                        child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: items.length,
                      itemBuilder: (context, index) {
                        final product = items[index];
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text('${product['name']}'),
                          subtitle: Text(money(product['price'])),
                          trailing: IconButton(
                            tooltip: 'Xóa khỏi túi',
                            onPressed: () => cart.removeAt(index),
                            icon: const Icon(Iconsax.trash, color: pink),
                          ),
                        );
                      },
                    )),
                    SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: () async {
                            final items = cart.toList();
                            Get.back();
                            await Get.toNamed('/checkout', arguments: items);
                          },
                          style: FilledButton.styleFrom(
                              backgroundColor: CharmpionPalette.deepSea,
                              padding: const EdgeInsets.all(15)),
                          child: const Text('Tiến hành đặt hàng'),
                        )),
                  ],
                ]);
          })),
        ),
        isScrollControlled: true,
      );
}
