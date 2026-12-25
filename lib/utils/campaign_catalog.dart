import 'package:flutter/foundation.dart';

/// One area that arrived in a level pack.
class PackArea {
  const PackArea({
    required this.biomeId,
    required this.name,
    required this.levelNames,
  });

  final String biomeId;
  final String name;
  final List<String> levelNames;
}

/// Campaign metadata shared by persistence (star rules), the level-select
/// screen (names/grouping), and the gameplay layer (par targets shown on
/// the LEVEL CLEAR overlay).
///
/// Deliberately has NO dependency on `lib/game/` — the Flame-side
/// `LevelCatalog` owns gameplay data (waves, bosses, scalars) and reads
/// display names from here so the two can never drift apart.
class CampaignCatalog {
  CampaignCatalog._();

  /// Levels that ship inside the app. The rest arrive as level packs from the
  /// API (LevelPackService), one area at a time.
  static const int coreLevels = 12;

  /// Highest stage id the backend stores; rows above [totalLevels] can exist
  /// for a level whose pack isn't on this device yet.
  static const int maxStageId = 100;

  /// Playable levels on this device right now — every loop/star/unlock rule
  /// keys off this count.
  static int get totalLevels => coreLevels + _packAreas.length * levelsPerBiome;

  static final List<PackArea> _packAreas = [];

  /// Bumped when an area arrives, so open screens can refresh.
  static final ValueNotifier<int> revision = ValueNotifier(0);

  /// Append the next area (its three levels directly follow the last ones).
  static void addArea(PackArea area) {
    assert(area.levelNames.length == levelsPerBiome);
    _packAreas.add(area);
    revision.value++;
  }

  @visibleForTesting
  static void removePackAreas() => _packAreas.clear();

  /// Levels per biome.
  static const int levelsPerBiome = 3;

  /// Max obtainable stars across the whole campaign.
  static int get totalStars => totalLevels * 3;

  /// Biome ids in campaign order. Index = (level - 1) ~/ [levelsPerBiome].
  static List<String> get biomeIds =>
      [..._coreBiomeIds, for (final a in _packAreas) a.biomeId];
  static const List<String> _coreBiomeIds = [
    'asteroid',
    'city',
    'hive',
    'crystal',
  ];

  /// Display names per biome id.
  static String biomeName(String id) {
    for (final a in _packAreas) {
      if (a.biomeId == id) return a.name;
    }
    return _coreBiomeNames[id] ?? id;
  }

  static const Map<String, String> _coreBiomeNames = {
    'asteroid': 'ASTEROID BELT',
    'city': 'NEON RUINS',
    'hive': 'HIVE NEBULA',
    'crystal': 'CRYSTAL EXPANSE',
  };

  /// Display names per level (index 0 = level 1).
  static const List<String> _coreLevelNames = [
    // Asteroid Belt (1–3)
    'FIRST CONTACT',
    'ROCKFALL RUN',
    'IRON DREADNOUGHT',
    // Neon Ruins (4–6)
    'CITY OF GHOSTS',
    'SKYLINE SIEGE',
    'WAR MACHINE',
    // Hive Nebula (7–9)
    'INTO THE HIVE',
    'SWARMLORDS',
    'QUEEN\'S LAIR',
    // Crystal Expanse (10–12)
    'SHATTERED LIGHT',
    'LEVIATHAN DEEP',
    'MOTHERSHIP',
  ];

  static String biomeIdFor(int level) {
    final ids = biomeIds;
    return ids[((level - 1) ~/ levelsPerBiome).clamp(0, ids.length - 1)];
  }

  static String biomeNameFor(int level) => biomeName(biomeIdFor(level));

  static String levelNameFor(int level) {
    final i = (level - 1).clamp(0, totalLevels - 1);
    if (i < coreLevels) return _coreLevelNames[i];
    final p = i - coreLevels;
    return _packAreas[p ~/ levelsPerBiome].levelNames[p % levelsPerBiome];
  }

  /// Par clear time in seconds for the 2nd star's "fast clear" path.
  /// Levels get longer as waves grow, so par scales linearly — except the
  /// final stretch: L10-12 bosses are multi-minute fights even after the HP
  /// tune, so their pars are widened to keep the fast-clear star attainable.
  static const Map<int, int> _parTimeOverrides = {10: 240, 11: 255, 12: 270};

  static int parTimeSeconds(int level) =>
      _parTimeOverrides[level] ??
      (level > coreLevels
          ? 240 + 4 * (level - coreLevels)
          : 90 + 10 * (level - 1));

  /// Par score for the 2nd star's alternative "high score" path.
  /// Retuned for the combo era: sustained kill chains multiply kill
  /// points x2-x4 and formation wipes/grazes add bonuses, so par sits
  /// well above the old flat-scoring target.
  static int parScore(int level) => 3500 * level;

  /// Star rating from MERGED bests (not a single run), so stars
  /// accumulate across runs and can never regress:
  ///   ★1 — cleared at least once.
  ///   ★2 — cleared under par time OR above par score.
  ///   ★3 — cleared without taking a hit.
  static int starsFor({
    required int stageId,
    required bool cleared,
    required bool noHit,
    required int bestTimeSeconds,
    required int bestScore,
  }) {
    if (!cleared) return 0;
    var stars = 1;
    final fastClear =
        bestTimeSeconds > 0 && bestTimeSeconds <= parTimeSeconds(stageId);
    if (fastClear || bestScore >= parScore(stageId)) stars++;
    if (noHit) stars++;
    return stars;
  }
}
