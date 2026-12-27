import 'package:flame/flame.dart';

/// Central registry of every gameplay sprite under `assets/game/`.
///
/// All paths are relative to [prefix]; [preload] points the global
/// [Flame.images] cache at that prefix and bulk-loads everything, so
/// components can synchronously `Flame.images.fromCache(GameAssets.x)`
/// inside `onLoad`. Called fire-and-forget from the pre-game loading
/// screen and awaited again (idempotent — same memoized future) from
/// `CosmoStrikeGame.onLoad` as the safety net for direct entry.
abstract final class GameAssets {
  static const String prefix = 'assets/game/';

  // ---- player ----
  static const String playerShip = 'player/flight_ship.png';
  /// Hull patterns of the paid liveries, 21x15 per frame; `ionic` has 6
  /// frames and `prism` 8, the others one.
  static String livery(String name) => 'player/flight_$name.png';
  static const List<String> liveryNames = [
    'aurum', 'vanta', 'redline', 'glacier', //
    'ionic', 'solstice', 'viridian', 'prism',
  ];

  /// 3 square frames, horizontal strip.
  static const String playerExhaustSheet = 'player/player_exhaust_sheet.png';

  // ---- enemies ----
  static const String enemyDart = 'enemies/enemy_dart.png';
  static const String enemyWasp = 'enemies/enemy_wasp.png';
  static const String enemyDrone = 'enemies/enemy_drone.png';
  /// 4 frames @ 128x128, horizontal strip (rotation loop).
  static const String enemyMineSheet = 'enemies/enemy_mine_sheet.png';
  static const String enemyBeetle = 'enemies/enemy_beetle.png';
  static const String enemyChevron = 'enemies/enemy_chevron.png';
  static const String enemyKamikaze = 'enemies/enemy_kamikaze.png';
  static const String enemyGunship = 'enemies/enemy_gunship.png';
  static const String enemyCrawler = 'enemies/enemy_crawler.png';
  static const String enemySaucer = 'enemies/enemy_saucer.png';
  static const String enemyTurret = 'enemies/enemy_turret.png';

  /// The second drawing of an enemy, for the arcade two-step (null = none).
  static String? enemyStep(String asset) {
    final step = asset.replaceFirst('.png', '_b.png');
    return _enemySteps.contains(step) ? step : null;
  }

  static const List<String> _enemySteps = [
    'enemies/enemy_dart_b.png',
    'enemies/enemy_wasp_b.png',
    'enemies/enemy_drone_b.png',
    'enemies/enemy_beetle_b.png',
    'enemies/enemy_chevron_b.png',
    'enemies/enemy_kamikaze_b.png',
    'enemies/enemy_gunship_b.png',
    'enemies/enemy_crawler_b.png',
    'enemies/enemy_saucer_b.png',
  ];

  // ---- bosses ----
  static const String bossScout = 'bosses/boss_scout.png';
  static const String bossDreadnought = 'bosses/boss_dreadnought.png';
  static const String bossHiveQueen = 'bosses/boss_hive_queen.png';
  static const String bossWarMachine = 'bosses/boss_war_machine.png';
  static const String bossLeviathan = 'bosses/boss_leviathan.png';
  static const String bossMothership = 'bosses/boss_mothership.png';
  static const String bossPodShield = 'bosses/boss_pod_shield.png';
  static const String bossPodEscort = 'bosses/boss_pod_escort.png';

  // ---- projectiles ----
  static const String bulletPlayer = 'projectiles/bullet_player.png';
  static const String bulletPlayerHeavy =
      'projectiles/bullet_player_heavy.png';
  static const String missilePlayer =
      'projectiles/missile_player.png';
  static const String beamSegment = 'projectiles/beam_segment.png';
  static const String bulletEnemy = 'projectiles/bullet_enemy.png';
  static const String bulletBoss = 'projectiles/bullet_boss.png';
  static const String shardBomber = 'enemies/shard_bomber.png';
  static const String mortarShell = 'projectiles/mortar_shell.png';

  // ---- power-up orbs ----
  static const String powerupShield = 'powerups/powerup_shield.png';
  static const String powerupLife = 'powerups/powerup_life.png';
  static const String powerupBomb = 'powerups/powerup_bomb.png';
  static const String powerupX2 = 'powerups/powerup_x2.png';
  static const String powerupWeapon = 'powerups/powerup_weapon.png';
  static const String powerupSpeed = 'powerups/powerup_speed.png';
  static const String powerupSlowmo = 'powerups/powerup_slowmo.png';
  static const String powerupMagnet = 'powerups/powerup_magnet.png';
  static const String powerupGhost = 'powerups/powerup_ghost.png';
  static const String powerupMissiles = 'powerups/powerup_missiles.png';

  // ---- fx (horizontal strips unless noted) ----
  /// 6 frames @ 96x96.
  static const String explosionSmallSheet = 'fx/explosion_small_sheet.png';

  /// 8 frames @ 160x160.
  static const String explosionBigSheet = 'fx/explosion_big_sheet.png';

  /// 4 frames @ 64x64.
  static const String hitSparkSheet = 'fx/hit_spark_sheet.png';

  /// 3 frames @ 48x48.
  static const String muzzleFlashSheet = 'fx/muzzle_flash_sheet.png';

  /// Single image, 192x160.
  static const String shieldBubble = 'fx/shield_bubble.png';

  /// 5 frames @ 128x128.
  static const String warpFlashSheet = 'fx/warp_flash_sheet.png';

  /// 4 frames @ 96x96 (combo tier-up flourish).
  static const String comboBurstSheet = 'fx/combo_burst_sheet.png';


  // ---- terrain (strips 1024x192, tileable horizontally; the _tall
  // variants are 1024x384 for squeezed tunnel/canyon corridors) ----
  static const String terrainAsteroidFloor =
      'terrain/terrain_asteroid_floor.png';
  static const String terrainAsteroidCeiling =
      'terrain/terrain_asteroid_ceiling.png';
  static const String terrainCityFloor = 'terrain/terrain_city_floor.png';
  static const String terrainHiveFloor = 'terrain/terrain_hive_floor.png';
  static const String terrainHiveCeiling = 'terrain/terrain_hive_ceiling.png';
  static const String terrainCrystalFloor =
      'terrain/terrain_crystal_floor.png';
  static const String terrainAsteroidFloorTall =
      'terrain/terrain_asteroid_floor_tall.png';
  static const String terrainAsteroidCeilingTall =
      'terrain/terrain_asteroid_ceiling_tall.png';
  static const String terrainCityFloorTall =
      'terrain/terrain_city_floor_tall.png';
  static const String terrainHiveFloorTall =
      'terrain/terrain_hive_floor_tall.png';
  static const String terrainHiveCeilingTall =
      'terrain/terrain_hive_ceiling_tall.png';
  static const String terrainCrystalFloorTall =
      'terrain/terrain_crystal_floor_tall.png';
  static const String obstacleAsteroidBig =
      'terrain/obstacle_asteroid_big.png';
  static const String obstacleAsteroidSmall =
      'terrain/obstacle_asteroid_small.png';
  static const String obstacleSpikePlant =
      'terrain/obstacle_spike_plant.png';
  static const String obstacleCrystal =
      'terrain/obstacle_crystal.png';

  static const List<String> all = [
    playerShip,
    playerExhaustSheet,
    enemyDart,
    enemyWasp,
    enemyDrone,
    enemyMineSheet,
    enemyBeetle,
    enemyChevron,
    enemyKamikaze,
    enemyGunship,
    enemyCrawler,
    enemySaucer,
    enemyTurret,
    ..._enemySteps,
    bossScout,
    bossDreadnought,
    bossHiveQueen,
    bossWarMachine,
    bossLeviathan,
    bossMothership,
    bossPodShield,
    bossPodEscort,
    bulletPlayer,
    bulletPlayerHeavy,
    missilePlayer,
    beamSegment,
    bulletEnemy,
    bulletBoss,
    mortarShell,
    shardBomber,
    powerupShield,
    powerupLife,
    powerupBomb,
    powerupX2,
    powerupWeapon,
    powerupSpeed,
    powerupSlowmo,
    powerupMagnet,
    powerupGhost,
    powerupMissiles,
    explosionSmallSheet,
    explosionBigSheet,
    hitSparkSheet,
    muzzleFlashSheet,
    shieldBubble,
    warpFlashSheet,
    comboBurstSheet,
    terrainAsteroidFloor,
    terrainAsteroidCeiling,
    terrainCityFloor,
    terrainHiveFloor,
    terrainHiveCeiling,
    terrainCrystalFloor,
    terrainAsteroidFloorTall,
    terrainAsteroidCeilingTall,
    terrainCityFloorTall,
    terrainHiveFloorTall,
    terrainHiveCeilingTall,
    terrainCrystalFloorTall,
    obstacleAsteroidBig,
    obstacleAsteroidSmall,
    obstacleSpikePlant,
    obstacleCrystal,
  ];

  static Future<void>? _preloadFuture;

  /// Bulk-decode every gameplay sprite into the global [Flame.images]
  /// cache. Memoized — concurrent / repeated calls share one future.
  /// One texel per LCD dot (tools/retro/build_sprites.py): well under 1 MB.
  static Future<void> preload() {
    return _preloadFuture ??= () async {
      Flame.images.prefix = prefix;
      await Flame.images
          .loadAll([...all, for (final n in liveryNames) livery(n)]);
    }();
  }
}
