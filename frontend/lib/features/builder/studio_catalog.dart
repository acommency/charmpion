import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../../app/data/api_service.dart';
import '../../app/theme/charmpion_theme.dart';

/// A charm customers can add in Charm Studio. Admins manage the list.
class StudioCharm {
  const StudioCharm({
    required this.id,
    required this.name,
    required this.price,
    this.imageUrl,
    this.cutout = false,
    this.dangle = false,
    this.scale = 1,
    this.kinds,
    this.group,
    this.icon,
    this.color,
    this.stock,
    this.legacyIndex,
    this.active = true,
    this.sortOrder = 0,
  });

  factory StudioCharm.fromJson(Map json) => StudioCharm(
        id: (json['id'] as num).toInt(),
        name: '${json['name'] ?? ''}',
        price: (num.tryParse('${json['price']}') ?? 0).toInt(),
        imageUrl: '${json['image_url'] ?? ''}'.isEmpty
            ? null
            : '${json['image_url']}',
        cutout: json['shape'] == 'cutout',
        dangle: json['mount'] == 'dangle',
        scale: (num.tryParse('${json['scale'] ?? 1}') ?? 1).toDouble(),
        group: '${json['group_name'] ?? ''}'.trim().isEmpty
            ? null
            : '${json['group_name']}'.trim(),
        kinds: json['kinds'] is List
            ? [for (final kind in json['kinds'] as List) '$kind']
            : null,
        icon: json['icon'] as String?,
        color: _parseColor(json['color']),
        stock: (json['stock'] as num?)?.toInt(),
        legacyIndex: (json['legacy_index'] as num?)?.toInt(),
        active: json['is_active'] != false && json['is_active'] != 0,
        sortOrder: (json['sort_order'] as num?)?.toInt() ?? 0,
      );

  final int id;
  final String name;
  final int price;
  final String? imageUrl;

  /// A transparent picture drawn as it is, rather than cropped to a bead.
  final bool cutout;

  /// Hangs from the string on a small ring; otherwise it is threaded on.
  final bool dangle;

  /// Size next to other charms on the same string (1 = the usual size).
  final double scale;

  /// The design kinds it goes on; null when it goes on every kind.
  final List<String>? kinds;

  /// The group customers find it in (Hạt chữ, Mặt treo...), if any.
  final String? group;
  final String? icon;

  bool fits(String kind) => kinds == null || kinds!.contains(kind);
  final Color? color;

  /// How many are left; null when the shop does not count this charm.
  final int? stock;

  /// The charm's position in the catalogue of app versions before charms
  /// were managed by admins.
  final int? legacyIndex;
  final bool active;
  final int sortOrder;

  static Color? _parseColor(Object? value) {
    final text = '${value ?? ''}'.replaceFirst('#', '');
    final number = int.tryParse(text, radix: 16);
    return text.length == 6 && number != null
        ? Color(0xFF000000 | number)
        : null;
  }
}

/// A real string, chain or case charms go on ("dây & phôi"), with its photo
/// and the line along it where charms sit.
class StudioBase {
  const StudioBase({
    required this.id,
    required this.kind,
    required this.name,
    required this.price,
    this.imageUrl,
    this.path = const [],
    this.closed = false,
    this.spread = false,
    this.charmSize = .14,
    this.maxPieces = 8,
    this.stock,
    this.active = true,
    this.sortOrder = 0,
  });

  factory StudioBase.fromJson(Map json) => StudioBase(
        id: (json['id'] as num).toInt(),
        kind: '${json['kind'] ?? ''}',
        name: '${json['name'] ?? ''}',
        price: (num.tryParse('${json['price']}') ?? 0).toInt(),
        imageUrl: '${json['image_url'] ?? ''}'.isEmpty
            ? null
            : '${json['image_url']}',
        path: [
          for (final point in json['path'] as List? ?? const [])
            if (point is List && point.length == 2)
              Offset((point[0] as num).toDouble(), (point[1] as num).toDouble())
        ],
        closed: json['closed'] == true || json['closed'] == 1,
        spread: json['layout'] == 'spread',
        charmSize: (num.tryParse('${json['charm_size'] ?? .14}') ?? .14)
            .toDouble(),
        maxPieces: (json['max_pieces'] as num?)?.toInt() ?? 8,
        stock: (json['stock'] as num?)?.toInt(),
        active: json['is_active'] != false && json['is_active'] != 0,
        sortOrder: (json['sort_order'] as num?)?.toInt() ?? 0,
      );

  final int id;

  /// The design kind it is for: bracelet, keychain, phone_case...
  final String kind;
  final String name;
  final int price;
  final String? imageUrl;

  /// Points along the string as fractions of the photo's width and height.
  final List<Offset> path;

  /// The string is a loop (a bracelet laid flat).
  final bool closed;

  /// Charms are spaced evenly along the whole string, as on a knotted cord
  /// bracelet, rather than side by side in the middle.
  final bool spread;

  /// A charm's width as a fraction of the photo's longer side.
  final double charmSize;
  final int maxPieces;
  final int? stock;
  final bool active;
  final int sortOrder;

  bool get soldOut => stock != null && stock! <= 0;
}

class StudioCatalog {
  StudioCatalog(this.charms, {this.maxPieces = 8, this.bases = const []});

  factory StudioCatalog.fromJson(Map json) => StudioCatalog([
        for (final charm in json['charms'] as List? ?? [])
          StudioCharm.fromJson(charm as Map)
      ], bases: [
        for (final base in json['bases'] as List? ?? [])
          StudioBase.fromJson(base as Map)
      ], maxPieces: (json['max_pieces'] as num?)?.toInt() ?? 8);

  final List<StudioCharm> charms;

  /// Charms per design when no string is picked.
  final int maxPieces;
  final List<StudioBase> bases;
  late final Map<int, StudioCharm> byId = {for (final c in charms) c.id: c};
  late final Map<int, StudioBase> baseById = {for (final b in bases) b.id: b};

  /// The strings customers can pick for a design kind, in the admin's order.
  List<StudioBase> basesFor(String kind) =>
      [for (final base in bases) if (base.kind == kind) base];

  /// Design kinds to offer: once the shop has real strings, only the kinds
  /// it has strings for; before that, every kind (with drawn previews).
  Set<String>? get offeredKinds =>
      bases.isEmpty ? null : {for (final base in bases) base.kind};
  late final Map<int, StudioCharm> byLegacyIndex = {
    for (final c in charms)
      if (c.legacyIndex != null) c.legacyIndex!: c
  };

  /// Charm ids of a saved design: new designs keep `charm_ids`; designs from
  /// older app versions keep positions in the original catalogue.
  List<int> idsOf(Map design) {
    final ids = design['charm_ids'];
    if (ids is List) {
      return [for (final id in ids) (id as num).toInt()];
    }
    final pieces = design['pieces'];
    if (pieces is! List) return [];
    return [
      for (final index in pieces)
        if (byLegacyIndex[(index as num).toInt()] case final charm?) charm.id
    ];
  }
}

const _icons = <String, IconData>{
  'favorite': Icons.favorite,
  'star': Icons.star,
  'local_florist': Icons.local_florist,
  'nightlight_round': Icons.nightlight_round,
  'emoji_emotions': Icons.emoji_emotions,
  'circle': Icons.circle,
  'auto_awesome': Icons.auto_awesome,
  'cloud': Icons.cloud,
  'flutter_dash': Icons.flutter_dash,
};

/// How a charm looks on a design: its picture (cut-out, or a round bead for
/// ordinary photos), or a coloured gem with an icon when it has no picture.
class CharmBead extends StatelessWidget {
  const CharmBead(this.charm,
      {super.key, this.size = 40, this.alignment = Alignment.center});
  final StudioCharm charm;
  final double size;

  /// Where a cut-out sits in its square; hanging charms sit at the top so
  /// their ring meets them.
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    final color = charm.color ?? CharmpionPalette.heaven;
    final gem = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color.lerp(color, Colors.white, .62)!, color],
        ),
        border:
            Border.all(color: Colors.white.withValues(alpha: .9), width: 1.5),
        boxShadow: const [
          BoxShadow(
              color: Color(0x26263A4A), blurRadius: 6, offset: Offset(0, 3)),
        ],
      ),
      child: Icon(_icons[charm.icon] ?? Icons.auto_awesome,
          color: CharmpionPalette.ink, size: size * .52),
    );
    final url = charm.imageUrl;
    if (url == null) return gem;
    final picture = CachedNetworkImage(
      imageUrl: mediaUrl(url),
      width: size,
      height: size,
      fit: charm.cutout ? BoxFit.contain : BoxFit.cover,
      alignment: charm.cutout ? alignment : Alignment.center,
      placeholder: (_, __) => gem,
      errorWidget: (_, __, ___) => gem,
    );
    if (charm.cutout) {
      return SizedBox.square(
        dimension: size,
        child: DecoratedBox(
          // A soft shadow under the cut-out so it reads as hanging in front.
          decoration: BoxDecoration(
            boxShadow: [
              BoxShadow(
                  color: const Color(0x1F263A4A),
                  blurRadius: size * .2,
                  spreadRadius: -size * .25,
                  offset: Offset(0, size * .12)),
            ],
            shape: BoxShape.circle,
          ),
          child: picture,
        ),
      );
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border:
            Border.all(color: Colors.white.withValues(alpha: .95), width: 2),
        boxShadow: const [
          BoxShadow(
              color: Color(0x26263A4A), blurRadius: 6, offset: Offset(0, 3)),
        ],
      ),
      child: ClipOval(child: picture),
    );
  }
}
