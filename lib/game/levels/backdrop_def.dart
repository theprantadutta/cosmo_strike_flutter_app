import 'package:flutter/painting.dart';

/// The one big thing hanging in a level's sky.
enum Landmark {
  ringedPlanet,
  shatteredMoon,
  dyingSun,
  crescentMoon,
  orbitalRing,
  forgeMoon,
  hiveCluster,
  sporeWorld,
  veinedWorld,
  crystalStar,
  oceanWorld,
  blackHole,

  // For level packs. A pack names one of these; new ones need an app update.
  frozenComet,
  iceMoons,
  frostGate,
  twinSuns,
  flareSun,
  nova,
  stormGiant,
  thunderhead,
  eclipse,
  galaxy,
  citadel,
  riftEye,
}

/// The far-away skyline that slides past behind the terrain.
enum Ridge { rocks, wrecks, towers, ruins, foundry, hive, crystals, glaciers, volcanoes, clouds, spires }

/// Small, rare life in the sky.
enum SkyMoment { shootingStar, battleFlash }

/// Everything behind one level: pure data, painted by
/// `components/backdrop.dart`. Adding a level = adding one entry to
/// [BackdropCatalog].
class BackdropDef {
  const BackdropDef({
    required this.landmark,
    required this.ridge,
    required this.a,
    required this.b,
    this.x = 0.7,
    this.y = 0.38,
    this.scale = 0.8,
    this.moment = SkyMoment.shootingStar,
  });

  final Landmark landmark;
  final Ridge ridge;

  /// Main and second colour of the sky. The painter darkens both a lot.
  final Color a;
  final Color b;

  /// Landmark centre (share of the screen) and size (share of its height).
  final double x;
  final double y;
  final double scale;
  final SkyMoment moment;
}

abstract final class BackdropCatalog {
  /// Skies of the levels in downloaded level packs (13, 14, …).
  static final List<BackdropDef> packs = [];

  static BackdropDef forLevel(int level) {
    final i = level - 1;
    if (i >= levels.length && i - levels.length < packs.length) {
      return packs[i - levels.length];
    }
    return levels[i % levels.length];
  }

  static const List<BackdropDef> levels = [
    // Asteroid Belt
    BackdropDef(
      landmark: Landmark.ringedPlanet,
      ridge: Ridge.rocks,
      a: Color(0xFF6E8BFF),
      b: Color(0xFF9A6BFF),
      x: 0.66,
      y: 0.4,
      scale: 0.95,
    ),
    BackdropDef(
      landmark: Landmark.shatteredMoon,
      ridge: Ridge.rocks,
      a: Color(0xFF8FA6C8),
      b: Color(0xFF3FA7B8),
      x: 0.6,
      y: 0.42,
      scale: 0.9,
    ),
    BackdropDef(
      landmark: Landmark.dyingSun,
      ridge: Ridge.wrecks,
      a: Color(0xFFFF6A4D),
      b: Color(0xFFB0407A),
      x: 0.62,
      y: 0.52,
      scale: 1.1,
      moment: SkyMoment.battleFlash,
    ),
    // Neon Ruins
    BackdropDef(
      landmark: Landmark.crescentMoon,
      ridge: Ridge.towers,
      a: Color(0xFFA78BFA),
      b: Color(0xFF4F6BD8),
      x: 0.68,
      y: 0.36,
      scale: 0.85,
    ),
    BackdropDef(
      landmark: Landmark.orbitalRing,
      ridge: Ridge.ruins,
      a: Color(0xFFFF7AC8),
      b: Color(0xFF6A5BFF),
      x: 0.58,
      y: 0.45,
      scale: 1.15,
      moment: SkyMoment.battleFlash,
    ),
    BackdropDef(
      landmark: Landmark.forgeMoon,
      ridge: Ridge.foundry,
      a: Color(0xFFFFA64D),
      b: Color(0xFFC8504A),
      x: 0.64,
      y: 0.42,
      scale: 0.95,
      moment: SkyMoment.battleFlash,
    ),
    // Hive Nebula
    BackdropDef(
      landmark: Landmark.hiveCluster,
      ridge: Ridge.hive,
      a: Color(0xFF4FE0A0),
      b: Color(0xFF2E8FA0),
      x: 0.66,
      y: 0.42,
      scale: 0.95,
    ),
    BackdropDef(
      landmark: Landmark.sporeWorld,
      ridge: Ridge.hive,
      a: Color(0xFFB4E05A),
      b: Color(0xFF7A5BD8),
      x: 0.6,
      y: 0.4,
      scale: 0.9,
    ),
    BackdropDef(
      landmark: Landmark.veinedWorld,
      ridge: Ridge.hive,
      a: Color(0xFFE05AB4),
      b: Color(0xFF3FA88A),
      x: 0.64,
      y: 0.45,
      scale: 1.1,
    ),
    // Crystal Expanse
    BackdropDef(
      landmark: Landmark.crystalStar,
      ridge: Ridge.crystals,
      a: Color(0xFF7CE8FF),
      b: Color(0xFFD8B06A),
      x: 0.64,
      y: 0.4,
      scale: 0.95,
    ),
    BackdropDef(
      landmark: Landmark.oceanWorld,
      ridge: Ridge.crystals,
      a: Color(0xFF3F8CFF),
      b: Color(0xFF35D0B8),
      x: 0.6,
      y: 0.5,
      scale: 1.2,
    ),
    BackdropDef(
      landmark: Landmark.blackHole,
      ridge: Ridge.wrecks,
      a: Color(0xFFFFC070),
      b: Color(0xFF8A5BFF),
      x: 0.62,
      y: 0.42,
      scale: 1.2,
      moment: SkyMoment.battleFlash,
    ),
  ];
}
