import 'dart:convert';

import 'package:flutter/painting.dart';

import '../../utils/campaign_catalog.dart';
import '../components/bosses/boss_attacks.dart';
import '../components/bosses/boss_brain.dart';
import '../components/enemy.dart' show EnemyPattern;
import '../components/power_up.dart' show PowerUpKind;
import '../game_assets.dart';
import 'backdrop_def.dart';
import 'formation.dart';
import 'level_catalog.dart';
import 'level_def.dart';
import 'level_script.dart';
import 'terrain_profile.dart';

/// One downloaded area: three levels, their boss, skies and art.
///
/// A pack is DATA for the engine that is already in the app (names of enemies,
/// formations, attacks, landmarks plus numbers) and PNGs, never code. Reading
/// is strict: an unknown name or a silly number throws and the pack is not
/// installed, so a bad file can never reach a run. Built by
/// `tools/level_packs/build_packs.py`; format notes in its README.
class LevelPack {
  LevelPack._({
    required this.id,
    required this.version,
    required this.firstLevel,
    required this.area,
    required this.biome,
    required this.levels,
    required this.backdrops,
    required this.images,
  });

  /// What this app can read. Raise it when packs may use something new
  /// (enemy, attack, landmark, field); older apps then skip those packs.
  static const int engineVersion = 1;

  final String id;
  final int version;
  final int firstLevel;
  final PackArea area;
  final BiomeDef biome;
  final List<LevelDef> levels;
  final List<BackdropDef> backdrops;

  /// Image key (as the game asks `Flame.images` for it) → PNG bytes.
  final Map<String, List<int>> images;

  /// Makes the area playable. Call in order: it must directly follow the
  /// levels already known.
  void register() {
    if (firstLevel != LevelCatalog.count + 1) {
      throw StateError('Pack $id starts at $firstLevel, '
          'expected ${LevelCatalog.count + 1}');
    }
    BiomeCatalog.packs[biome.id] = biome;
    BackdropCatalog.packs.addAll(backdrops);
    LevelCatalog.packs.addAll(levels);
    CampaignCatalog.addArea(area);
  }

  factory LevelPack.parse(String source) {
    final j = jsonDecode(source) as Map<String, dynamic>;
    final id = _id(j['id'] as String);
    if (_int(j, 'engine', 1, 1 << 20) > engineVersion) {
      throw FormatException('Pack $id needs a newer app');
    }
    final firstLevel = _int(
        j, 'firstLevel', CampaignCatalog.coreLevels + 1, CampaignCatalog.maxStageId);
    final images = {
      for (final e in (j['images'] as Map<String, dynamic>).entries)
        _imageKey(id, _id(e.key)): base64Decode(e.value as String),
    };
    String image(String name) {
      // Packs may reuse the built-in art by its full path.
      if (GameAssets.all.contains(name)) return name;
      final key = _imageKey(id, name);
      if (!images.containsKey(key)) {
        throw FormatException('Pack $id: missing image $name');
      }
      return key;
    }

    final biome = _biome(j['biome'] as Map<String, dynamic>, id, image);
    final boss = j['boss'] as Map<String, dynamic>;
    final rawLevels = (j['levels'] as List).cast<Map<String, dynamic>>();
    if (rawLevels.length != CampaignCatalog.levelsPerBiome) {
      throw FormatException('Pack $id has ${rawLevels.length} levels');
    }
    return LevelPack._(
      id: id,
      version: _int(j, 'version', 1, 1 << 30),
      firstLevel: firstLevel,
      area: PackArea(
        biomeId: id,
        name: j['name'] as String,
        levelNames: [for (final l in rawLevels) l['name'] as String],
      ),
      biome: biome,
      levels: [
        for (final (i, l) in rawLevels.indexed)
          _level(l, firstLevel + i, id, boss, image),
      ],
      backdrops: [
        for (final l in rawLevels) _backdrop(l['sky'] as Map<String, dynamic>),
      ],
      images: images,
    );
  }

  static String _imageKey(String pack, String name) => 'pack/$pack/$name';

  /// Ids become file names and image keys: keep them boring.
  static String _id(String s) {
    if (!RegExp(r'^[a-z0-9_]{1,40}$').hasMatch(s)) {
      throw FormatException('Bad id "$s"');
    }
    return s;
  }

  // ---- numbers, always within sane bounds ----

  static double _num(Map<String, dynamic> j, String key, double min, double max,
      [double? fallback]) {
    final v = j[key];
    if (v == null && fallback != null) return fallback;
    final d = (v as num).toDouble();
    if (!(d >= min && d <= max)) {
      throw FormatException('$key = $d is outside $min..$max');
    }
    return d;
  }

  static int _int(Map<String, dynamic> j, String key, int min, int max,
          [int? fallback]) =>
      _num(j, key, min.toDouble(), max.toDouble(), fallback?.toDouble())
          .round();

  static Color _color(String hex) {
    if (!RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(hex)) {
      throw FormatException('Bad colour "$hex"');
    }
    return Color(0xFF000000 | int.parse(hex.substring(1), radix: 16));
  }

  static T? _opt<T extends Enum>(List<T> values, Object? name) =>
      name == null ? null : values.byName(name as String);

  // ---- pieces ----

  static BiomeDef _biome(Map<String, dynamic> j, String id,
          String Function(String) image) =>
      BiomeDef(
        id: id,
        floorAsset: image(j['floor'] as String),
        floorAssetTall: image(j['floorTall'] as String),
        floorHeight: _num(j, 'floorHeight', 30, 90, 56),
        ceilingAsset:
            j['ceiling'] == null ? null : image(j['ceiling'] as String),
        ceilingAssetTall:
            j['ceilingTall'] == null ? null : image(j['ceilingTall'] as String),
        ceilingHeight: j['ceiling'] == null ? 0 : _num(j, 'ceilingHeight', 20, 80, 48),
        bgColor: const Color(0xFF08080B),
        starTint: _color(j['starTint'] as String),
        obstacles: [
          for (final o in (j['obstacles'] as List).cast<Map<String, dynamic>>())
            ObstacleSpec(
              asset: image(o['image'] as String),
              width: _num(o, 'w', 16, 120),
              height: _num(o, 'h', 16, 120),
              weight: _num(o, 'weight', 0.1, 20, 1),
              grounded: o['grounded'] as bool? ?? false,
              hp: _int(o, 'hp', 0, 40, 0),
              points: _int(o, 'points', 0, 500, 0),
            ),
        ],
      );

  static BackdropDef _backdrop(Map<String, dynamic> j) => BackdropDef(
        landmark: Landmark.values.byName(j['landmark'] as String),
        ridge: Ridge.values.byName(j['ridge'] as String),
        a: _color(j['a'] as String),
        b: _color(j['b'] as String),
        x: _num(j, 'x', 0, 1, 0.64),
        y: _num(j, 'y', 0, 1, 0.42),
        scale: _num(j, 'scale', 0.3, 1.5, 0.95),
        moment: _opt(SkyMoment.values, j['moment']) ?? SkyMoment.shootingStar,
      );

  static LevelDef _level(Map<String, dynamic> j, int index, String biomeId,
      Map<String, dynamic> boss, String Function(String) image) {
    final events = [
      for (final e in (j['script'] as List).cast<Map<String, dynamic>>())
        _event(e),
    ];
    if (events.isEmpty || events.last is! BossEvent) {
      throw FormatException('Level $index does not end with its boss');
    }
    final stats = j['boss'] as Map<String, dynamic>;
    return LevelDef(
      index: index,
      biomeId: biomeId,
      hpScale: _num(j, 'hpScale', 0.5, 8),
      speedScale: _num(j, 'speedScale', 0.5, 2.2),
      fireRateScale: _num(j, 'fireRateScale', 0.5, 2.5),
      scoreScale: _num(j, 'scoreScale', 0.5, 12),
      obstaclesPerTenSeconds: _num(j, 'obstacles', 0, 10, 3),
      terrainProfile: j['terrain'] == null
          ? TerrainProfile.neutral
          : TerrainProfile([
              for (final k in (j['terrain'] as List).cast<Map<String, dynamic>>())
                TerrainKeyframe(
                  _num(k, 't', 0, 900),
                  floor: _num(k, 'floor', 0.5, 3.4, 1),
                  ceil: _num(k, 'ceil', 0.5, 3.4, 1),
                  scroll: _num(k, 'scroll', 0.3, 2.2, 1),
                ),
            ]),
      script: LevelScript(events),
      boss: BossDef(
        type: BossType.mothership,
        customName: boss['name'] as String,
        customAsset: image(boss['image'] as String),
        shieldPods: boss['shieldPods'] as bool? ?? false,
        customPhases: [
          for (final p in (boss['phases'] as List).cast<Map<String, dynamic>>())
            _phase(p),
        ],
        baseHp: _int(stats, 'hp', 20, 4000),
        attackInterval: _num(stats, 'interval', 0.9, 4),
        bulletSpeed: _num(stats, 'bulletSpeed', 100, 360),
        sprayCount: _int(stats, 'spray', 3, 26),
        aimedCount: _int(stats, 'aimed', 1, 7),
      ),
    );
  }

  static LevelEvent _event(Map<String, dynamic> j) {
    final delay = _num(j, 'd', 0, 40, 1.2);
    final wait = j['wait'] as bool? ?? false;
    return switch (j['t'] as String) {
      'wave' => FormationEvent(delay, _formation(j),
          countsAsSection: j['section'] as bool? ?? false,
          waitForFieldClear: wait),
      'drop' => DropEvent(delay, PowerUpKind.values.byName(j['kind'] as String),
          y01: _num(j, 'y', 0, 1, 0.5)),
      'setPiece' => SetPieceEvent(
          delay,
          duration: _num(j, 'duration', 2, 30, 10),
          banner: j['banner'] as String?,
          floorScale: _num(j, 'floor', 1, 3.4, 1),
          ceilScale: _num(j, 'ceil', 1, 3.4, 1),
          scrollScale: _num(j, 'scroll', 0.5, 2.2, 1),
          mineRainPerSecond: _num(j, 'mines', 0, 2, 0),
          waitForFieldClear: wait,
        ),
      'boss' => const BossEvent(),
      final other => throw FormatException('Unknown event "$other"'),
    };
  }

  static FormationSpec _formation(Map<String, dynamic> j) {
    final shape = FormationShape.values.byName(j['shape'] as String);
    final type = EnemyType.values.byName(j['enemy'] as String);
    final count = _int(j, 'n', 1, 14);
    final drop = _opt(PowerUpKind.values, j['drop']) ?? PowerUpKind.weapon;
    if (shape == FormationShape.stream) {
      return FormationSpec.stream(
        type,
        count: count,
        every: _num(j, 'every', 0.2, 5, 0.55),
        pattern: _opt(EnemyPattern.values, j['pattern']),
        y01: _num(j, 'y', 0, 1, 0.5),
        ySpread01: _num(j, 'spread', 0, 0.5, 0.4),
        wipeBonus: _int(j, 'bonus', 0, 2000, 250),
        wipeDrop: drop,
        mountCeiling: j['ceiling'] as bool? ?? false,
      );
    }
    return FormationSpec(
      shape: shape,
      type: type,
      secondaryType: _opt(EnemyType.values, j['escort']),
      count: count,
      y01: _num(j, 'y', 0, 1, 0.5),
      spacing: _num(j, 'spacing', 30, 90, 56),
      gap01: j['gap'] == null ? null : _num(j, 'gap', 0, 1),
      wipeBonus: _int(j, 'bonus', 0, 2000, 250),
      wipeDrop: drop,
    );
  }

  static BossPhase _phase(Map<String, dynamic> j) {
    final attacks = [
      for (final a in (j['attacks'] as List).cast<Map<String, dynamic>>())
        _attack(a),
    ];
    if (attacks.isEmpty) throw const FormatException('A boss phase is empty');
    final add = j['add'] as Map<String, dynamic>?;
    return BossPhase(
      untilHpFrac: _num(j, 'until', 0, 1),
      intervalScale: _num(j, 'interval', 0.5, 1.5, 1),
      movement: _opt(BossMovement.values, j['move']) ?? BossMovement.weave,
      podCount: _int(j, 'pods', 0, 6, 0),
      invulnerableWhilePods: j['podsShield'] as bool? ?? false,
      addWave: add == null ? null : _formation(add),
      attacks: attacks,
    );
  }

  static BossAttack _attack(Map<String, dynamic> j) => switch (j['a'] as String) {
        'aimedBurst' => const AimedBurstAttack(),
        'fan' => AimedFanAttack(spreadDeg: _num(j, 'spread', 10, 80, 42)),
        'wall' => BulletWallAttack(
            gapHalf: _num(j, 'gap', 42, 90, 50), walls: _int(j, 'walls', 1, 2, 1)),
        'ring' => PulseRingAttack(count: _int(j, 'n', 6, 20, 12)),
        'gapRadial' => RotatingGapRadialAttack(count: _int(j, 'n', 10, 26, 22)),
        'mortar' => MortarLobAttack(count: _int(j, 'n', 1, 7, 3)),
        'turretSweep' => TurretSweepAttack(rows: _int(j, 'rows', 4, 9, 6)),
        'beamRow' => BeamRowAttack(duration: _num(j, 'duration', 0.4, 2, 0.8)),
        'crossfire' =>
          CrossfireBeamsAttack(duration: _num(j, 'duration', 0.4, 2, 0.9)),
        'dash' => const DashSweepAttack(),
        'spiral' => SpiralBarrageAttack(
            arms: _int(j, 'arms', 1, 4, 3),
            duration: _num(j, 'duration', 0.5, 3, 1.6)),
        'gridBeams' => GridBeamsAttack(
            lanes: _int(j, 'lanes', 3, 5, 4),
            duration: _num(j, 'duration', 0.4, 1.6, 0.8)),
        'shardRain' => ShardRainAttack(
            columns: _int(j, 'columns', 3, 7, 5), waves: _int(j, 'waves', 1, 3, 2)),
        'echoRing' => EchoRingAttack(
            count: _int(j, 'n', 6, 18, 14), rings: _int(j, 'rings', 2, 3, 2)),
        'whip' => WhipStreamAttack(
            duration: _num(j, 'duration', 0.6, 3, 1.7),
            swayDeg: _num(j, 'sway', 10, 60, 34)),
        'slalom' => SlalomAttack(gates: _int(j, 'gates', 2, 4, 3)),
        'keypad' => KeypadAttack(
            keys: _int(j, 'keys', 2, 7, 5), rows: _int(j, 'rows', 4, 6, 5)),
        'tunnel' => TunnelAttack(duration: _num(j, 'duration', 1.5, 4, 2.6)),
        'ricochet' => RicochetAttack(salvos: _int(j, 'salvos', 1, 3, 2)),
        'splitShell' => SplitShellAttack(
            shells: _int(j, 'shells', 1, 2, 1), pieces: _int(j, 'n', 3, 6, 5)),
        'hunters' => HuntersAttack(count: _int(j, 'n', 1, 5, 3)),
        final other => throw FormatException('Unknown attack "$other"'),
      };
}
