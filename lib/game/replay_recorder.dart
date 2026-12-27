import 'dart:collection';
import 'dart:typed_data';

import 'package:flame/components.dart';
import 'package:flame/flame.dart';

import '../models/game_replay.dart';
import '../models/premium_cosmetics.dart';
import 'components/bosses/boss_laser.dart';
import 'components/bosses/boss_pod.dart';
import 'components/boss.dart';
import 'components/bullets.dart';
import 'components/enemy.dart';
import 'components/power_up.dart';
import 'components/terrain.dart';
import 'cosmo_strike_game.dart';
import 'game_assets.dart';
import 'levels/level_def.dart';

/// Writes down where everything is ten times a second and keeps the last
/// minute. Only watches: it never changes the game or its random numbers.
class ReplayRecorder extends Component with HasGameReference<CosmoStrikeGame> {
  /// Not a picture: [ReplaySprite.x] is how far right the beam reaches.
  static const String beam = 'beam#1';

  /// The player's Overdrive beam, from [ReplaySprite.x] to the right edge.
  static const String overdrive = 'overdrive#1';

  /// A boss cannon on its arm; the arm runs to the boss.
  static const String cannon = 'cannon#1';

  final Queue<Int16List> _samples = Queue();
  final Map<String, int> _assets = {};
  final Expando<int> _ids = Expando();
  int _nextId = 0;
  double _due = 0;

  int _asset(String path, [int frames = 1]) =>
      _assets.putIfAbsent(path.contains('#') ? path : '$path#$frames', () => _assets.length);

  /// 15 bits is plenty: only things a sample apart are ever compared.
  int _id(Object o) => _ids[o] ??= _nextId = (_nextId + 1) & 0x7FFF;

  late final int _ship = () {
    final livery = LiveryType.fromId(game.selectedSkinId);
    if (livery == LiveryType.standard) return _asset(GameAssets.playerShip);
    final path = GameAssets.livery(livery.name);
    // Animated hulls are strips of 14-dot frames.
    return _asset(path, Flame.images.containsKey(path) ? Flame.images.fromCache(path).width ~/ 14 : 1);
  }();

  @override
  void update(double dt) {
    if (game.phase != GamePhase.playing) return;
    _due -= dt;
    if (_due > 0) return;
    _due += 1 / ReplayTape.samplesPerSecond;
    if (_due < 0) _due = 0;
    _samples.add(ReplayTape.pack(_look()));
    if (_samples.length > ReplayTape.maxSamples) _samples.removeFirst();
  }

  ReplaySample _look() {
    final out = <ReplaySprite>[];
    void put(PositionComponent c, int asset) {
      final p = c.absoluteCenter;
      if (p.x < -120 || p.x > game.size.x + 120) return;
      out.add(ReplaySprite(asset, _id(c), p.x, p.y));
    }

    for (final c in game.children) {
      switch (c) {
        case PlayerBullet(:final active) when active:
          put(c, _asset(c.asset));
        case EnemyBullet(:final active) when active:
          put(c, _asset(c.asset));
        case PlayerMissile():
          put(c, _asset(GameAssets.missilePlayer));
        case EnemyShip():
          put(c, _asset(c.asset, c.type == EnemyType.mine ? 4 : 1));
        case Boss():
          put(c, _asset(c.def.asset));
        case BossPod():
          put(c, _asset(c.asset));
        case PowerUp():
          put(c, _asset(c.kind.asset));
        case TerrainObstacle():
          put(c, _asset(c.spec.asset));
        case LaserEmitter(:final drone) when drone:
          out.add(ReplaySprite(_asset(cannon), _id(c), c.position.x, c.position.y));
        case BossBeam():
          out.add(ReplaySprite(_asset(beam), _id(c), c.fromX, c.rowY));
        default:
      }
    }
    if (!game.player.down) {
      put(game.player, _ship);
      if (game.overdriveActive) {
        final nose = game.player.nose;
        out.add(ReplaySprite(_asset(overdrive), _id(this), nose.x, nose.y));
      }
    }
    return ReplaySample(
      score: game.scoreNotifier.value,
      level: game.levelNotifier.value,
      wave: game.waveNotifier.value,
      hull: (game.healthNotifier.value * 100).round().clamp(0, 100),
      lives: game.livesNotifier.value,
      sprites: out,
    );
  }

  /// The finished recording, or null when nothing was flown.
  GameReplay? finish(GameResult result, {required String id, required String pilot, required String mode}) {
    if (_samples.isEmpty) return null;
    return GameReplay(
      id: id,
      createdAt: DateTime.now(),
      playerName: pilot,
      finalScore: result.score,
      gameTimeSeconds: result.durationSeconds,
      gameMode: mode,
      level: result.stageReached,
      kills: result.enemiesKilled,
      pickups: game.powerUpsCollected,
      shipLost: game.livesNotifier.value <= 0,
      worldWidth: game.size.x,
      worldHeight: game.size.y,
      assets: _assets.keys.toList(),
      tape: ReplayTape.encode(_samples),
    );
  }
}
