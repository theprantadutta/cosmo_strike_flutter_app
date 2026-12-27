/// Hull patterns sold in the Armory. [standard] is the free stock
/// paint; every other livery is a non-consumable whose store product ID is
/// `com.pranta.cosmostrike.<id>` (see `ProductIds`).
///
/// Persisted / synced as [id]. Old Drift rows, prefs and sync payloads may
/// still carry pre-3.2 skin IDs — always parse through [fromId], which
/// folds them onto the new catalog.
enum LiveryType {
  standard,
  aurum,
  vanta,
  redline,
  glacier,
  ionic,
  solstice,
  viridian,
  prism;

  /// Wire / persistence / product-suffix ID.
  String get id => this == LiveryType.standard ? 'standard' : 'livery_$name';

  String get displayName {
    switch (this) {
      case LiveryType.standard:
        return 'Factory';
      case LiveryType.aurum:
        return 'Racing Stripe';
      case LiveryType.vanta:
        return 'Outline';
      case LiveryType.redline:
        return 'Chevron';
      case LiveryType.glacier:
        return 'Mesh';
      case LiveryType.ionic:
        return 'Scanner';
      case LiveryType.solstice:
        return 'Two-Tone';
      case LiveryType.viridian:
        return 'Scales';
      case LiveryType.prism:
        return 'Shimmer';
    }
  }

  String get description {
    switch (this) {
      case LiveryType.standard:
        return 'The Twin Engine as it left the yard.';
      case LiveryType.aurum:
        return 'Two light stripes down the hull.';
      case LiveryType.vanta:
        return 'A hollow hull. Only the edge is inked.';
      case LiveryType.redline:
        return 'Light arrowheads pointing the way you fly.';
      case LiveryType.glacier:
        return 'Fine checker plating.';
      case LiveryType.ionic:
        return 'A light bar sweeps the hull, tail to nose.';
      case LiveryType.solstice:
        return 'Dark nose, half-ink tail.';
      case LiveryType.viridian:
        return 'Layered bands from nose to tail.';
      case LiveryType.prism:
        return 'Three shades run along the hull, always moving.';
    }
  }

  bool get isPremium => this != LiveryType.standard;

  /// USD fallback price (live store price wins when loaded).
  double get price {
    switch (this) {
      case LiveryType.standard:
        return 0.0;
      case LiveryType.aurum:
      case LiveryType.vanta:
      case LiveryType.redline:
        return 1.99;
      case LiveryType.glacier:
      case LiveryType.ionic:
      case LiveryType.solstice:
        return 2.99;
      case LiveryType.viridian:
        return 3.99;
      case LiveryType.prism:
        return 4.99;
    }
  }

  /// Parse a persisted / synced / product ID (new or pre-3.2). Unknown
  /// values fall back to [standard] so old data can never crash a render.
  static LiveryType fromId(String? id) => tryParse(id) ?? LiveryType.standard;

  /// Like [fromId] but null for unknown IDs (lets callers drop junk rows).
  static LiveryType? tryParse(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    var id = raw.trim().toLowerCase();
    const prefix = 'com.pranta.cosmostrike.';
    if (id.startsWith(prefix)) id = id.substring(prefix.length);
    for (final l in LiveryType.values) {
      if (l.id == id || l.name == id) return l;
    }
    if (id.startsWith('skin_')) id = id.substring('skin_'.length);
    return _legacy[id];
  }

  /// Pre-3.2 skin IDs (REBRAND_SPEC §2.8).
  static const Map<String, LiveryType> _legacy = {
    'classic': LiveryType.standard,
    'golden': LiveryType.aurum,
    'shadow': LiveryType.vanta,
    'dragon': LiveryType.redline,
    'fire': LiveryType.redline,
    'ice': LiveryType.glacier,
    'electric': LiveryType.ionic,
    'rainbow': LiveryType.prism,
    'neon': LiveryType.solstice,
    'galaxy': LiveryType.viridian,
    'cosmic': LiveryType.viridian,
    'crystal': LiveryType.viridian,
  };

  /// Canonical ID for any persisted value, or null when it maps to nothing.
  static String? normalizeId(String? raw) => tryParse(raw)?.id;
}

/// Engine exhaust effects sold in the Armory. [stock] is the free default
/// (the hull's own thruster sprite, no extra effect).
///
/// Persisted / synced as [id]; parse old trail IDs through [fromId].
enum ExhaustType {
  stock,
  ion,
  plasma,
  ember,
  comet,
  pulse,
  quantum,
  nova;

  /// Wire / persistence / product-suffix ID.
  String get id => this == ExhaustType.stock ? 'stock' : 'exhaust_$name';

  String get displayName {
    switch (this) {
      case ExhaustType.stock:
        return 'Stock Thruster';
      case ExhaustType.ion:
        return 'Ion Line';
      case ExhaustType.plasma:
        return 'Heavy Plume';
      case ExhaustType.ember:
        return 'Sparks';
      case ExhaustType.comet:
        return 'Comet Tail';
      case ExhaustType.pulse:
        return 'Pulse Rings';
      case ExhaustType.quantum:
        return 'Afterimage';
      case ExhaustType.nova:
        return 'Nova Stream';
    }
  }

  String get description {
    switch (this) {
      case ExhaustType.stock:
        return 'The standard burn. No extra effect.';
      case ExhaustType.ion:
        return 'One thin line that flickers at full burn.';
      case ExhaustType.plasma:
        return 'A fat, rolling plume.';
      case ExhaustType.ember:
        return 'Loose sparks that fall away behind you.';
      case ExhaustType.comet:
        return 'The longest tail, breaking up at the end.';
      case ExhaustType.pulse:
        return 'Rings that grow as they leave the engine.';
      case ExhaustType.quantum:
        return 'Copies of your ship left hanging behind.';
      case ExhaustType.nova:
        return 'Two strands winding round each other.';
    }
  }

  bool get isPremium => this != ExhaustType.stock;

  /// USD fallback price (live store price wins when loaded).
  double get price {
    switch (this) {
      case ExhaustType.stock:
        return 0.0;
      case ExhaustType.ion:
        return 0.99;
      case ExhaustType.plasma:
      case ExhaustType.ember:
        return 1.99;
      case ExhaustType.comet:
      case ExhaustType.pulse:
        return 2.99;
      case ExhaustType.quantum:
      case ExhaustType.nova:
        return 3.99;
    }
  }

  /// Parse a persisted / synced / product ID (new or pre-3.2). Unknown
  /// values fall back to [stock].
  static ExhaustType fromId(String? id) => tryParse(id) ?? ExhaustType.stock;

  static ExhaustType? tryParse(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    var id = raw.trim().toLowerCase();
    const prefix = 'com.pranta.cosmostrike.';
    if (id.startsWith(prefix)) id = id.substring(prefix.length);
    for (final e in ExhaustType.values) {
      if (e.id == id || e.name == id) return e;
    }
    if (id.startsWith('trail_')) id = id.substring('trail_'.length);
    return _legacy[id];
  }

  /// Pre-3.2 trail IDs, bare or `trail_`-prefixed (REBRAND_SPEC §2.8).
  static const Map<String, ExhaustType> _legacy = {
    'none': ExhaustType.stock,
    'particle': ExhaustType.ion,
    'glow': ExhaustType.ion,
    'neon': ExhaustType.plasma,
    'cosmic': ExhaustType.plasma,
    'fire': ExhaustType.ember,
    'dragon': ExhaustType.ember,
    'star': ExhaustType.comet,
    'electric': ExhaustType.pulse,
    'shadow': ExhaustType.quantum,
    'rainbow': ExhaustType.nova,
    'crystal': ExhaustType.nova,
  };

  static String? normalizeId(String? raw) => tryParse(raw)?.id;
}

class ShipCosmetics {
  final LiveryType livery;
  final ExhaustType exhaust;

  const ShipCosmetics({required this.livery, required this.exhaust});

  ShipCosmetics copyWith({LiveryType? livery, ExhaustType? exhaust}) {
    return ShipCosmetics(
      livery: livery ?? this.livery,
      exhaust: exhaust ?? this.exhaust,
    );
  }

  bool get isPremium => livery.isPremium || exhaust.isPremium;

  double get totalPrice => livery.price + exhaust.price;

  Map<String, dynamic> toJson() {
    return {'livery': livery.id, 'exhaust': exhaust.id};
  }

  /// Reads both the current keys and the pre-3.2 `skin` / `trail` keys.
  factory ShipCosmetics.fromJson(Map<String, dynamic> json) {
    return ShipCosmetics(
      livery: LiveryType.fromId((json['livery'] ?? json['skin']) as String?),
      exhaust:
          ExhaustType.fromId((json['exhaust'] ?? json['trail']) as String?),
    );
  }

  static const ShipCosmetics defaultCosmetics = ShipCosmetics(
    livery: LiveryType.standard,
    exhaust: ExhaustType.stock,
  );
}

/// Non-consumable cosmetic bundle ("Fleet Kit"). [id] is both the owned
/// bundle ID and the store product suffix.
class FleetKit {
  final String id;
  final String name;
  final String description;
  final List<LiveryType> liveries;
  final List<ExhaustType> exhausts;
  final double kitPrice;

  const FleetKit({
    required this.id,
    required this.name,
    required this.description,
    required this.liveries,
    required this.exhausts,
    required this.kitPrice,
  });

  /// Sum of the individual fallback prices.
  double get originalPrice {
    double total = 0;
    for (final l in liveries) {
      total += l.price;
    }
    for (final e in exhausts) {
      total += e.price;
    }
    return total;
  }

  double get savings => originalPrice - kitPrice;
  double get savingsPercentage =>
      originalPrice > 0 ? (savings / originalPrice) * 100 : 0;

  static FleetKit? byId(String id) {
    for (final k in availableKits) {
      if (k.id == id) return k;
    }
    return null;
  }

  /// Canonical kit / bundle ID for a persisted bundle row. Only the
  /// pre-3.2 bundle whose contents survive 1:1 is carried over (Ultimate →
  /// Flagship: both are "everything"); the others' items are already owned
  /// individually after the item remap, so the bundle row itself is dropped
  /// (null). The themes bundle maps to the Star Atlas sector bundle.
  static String? normalizeBundleId(String raw) {
    final id = raw.trim().toLowerCase();
    if (availableKits.any((k) => k.id == id)) return id;
    if (id == sectorAtlasId) return id;
    switch (id) {
      case 'ultimate_collection':
        return 'kit_flagship';
      case 'premium_themes_bundle':
        return sectorAtlasId;
      default:
        return null;
    }
  }

  /// Owned-bundle ID recorded for the all-sectors bundle.
  static const String sectorAtlasId = 'sector_atlas';

  static const List<FleetKit> availableKits = [
    FleetKit(
      id: 'kit_recruit',
      name: 'Recruit Kit',
      description: 'Racing Stripe, Outline, Ion Line and Sparks.',
      liveries: [LiveryType.aurum, LiveryType.vanta],
      exhausts: [ExhaustType.ion, ExhaustType.ember],
      kitPrice: 3.99,
    ),
    FleetKit(
      id: 'kit_vanguard',
      name: 'Vanguard Kit',
      description: 'Chevron, Mesh, Scanner, Two-Tone and three exhausts.',
      liveries: [
        LiveryType.redline,
        LiveryType.glacier,
        LiveryType.ionic,
        LiveryType.solstice,
      ],
      exhausts: [ExhaustType.plasma, ExhaustType.comet, ExhaustType.pulse],
      kitPrice: 9.99,
    ),
    FleetKit(
      id: 'kit_flagship',
      name: 'Flagship Kit',
      description: 'Every livery and every exhaust in the Armory.',
      liveries: [
        LiveryType.aurum,
        LiveryType.vanta,
        LiveryType.redline,
        LiveryType.glacier,
        LiveryType.ionic,
        LiveryType.solstice,
        LiveryType.viridian,
        LiveryType.prism,
      ],
      exhausts: [
        ExhaustType.ion,
        ExhaustType.plasma,
        ExhaustType.ember,
        ExhaustType.comet,
        ExhaustType.pulse,
        ExhaustType.quantum,
        ExhaustType.nova,
      ],
      kitPrice: 19.99,
    ),
  ];
}
