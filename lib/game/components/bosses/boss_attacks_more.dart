import 'dart:math' as math;

import 'package:flame/components.dart';

import '../../../l10n/tr.dart';
import '../../cosmo_strike_game.dart';
import '../../game_audio.dart';
import '../../levels/level_def.dart';
import '../boss.dart';
import '../bullets.dart';
import '../enemy.dart';
import '../telegraph.dart';
import 'boss_attacks.dart';
import 'boss_brain.dart';

// Attacks added after the owner's play test (Dec 2026: "same things happen
// again and again"). Each asks for a different move.

/// Seconds a shot takes from the mouth to its own row.
const double _unfold = 0.35;

void _rowShot(Boss boss, CosmoStrikeGame game, double y, double speed,
    {double damage = 0.25}) {
  final m = boss.muzzle;
  game.pools.enemyBullet(
    spawn: m,
    velocity: Vector2(-speed, (y - m.y) / _unfold),
    damage: damage,
    fromBoss: true,
    laneY: y,
  );
}

/// Half a wall from above, half a wall from below, and so on: weave.
class SlalomAttack extends BossAttack {
  const SlalomAttack({this.gates = 3});

  final int gates;
  static const double _every = 1.25, _cover = 0.52;

  @override
  double get telegraphSeconds => 1.1;

  @override
  bool get sustained => true;

  double _speed(Boss boss) => boss.def.bulletSpeed * 0.95;

  bool _above(Boss boss, int gate) => (gate + boss.scratchAngle.round()).isEven;

  @override
  void telegraph(Boss boss, CosmoStrikeGame game) {
    final top = game.playfieldTop, h = game.playfieldBottom - top;
    // The first half wall comes on the ship's side.
    boss.scratchAngle = game.player.position.y < top + h / 2 ? 0 : 1;
    announceAttack(boss, game, 'SLALOM'.tr);
    final travel = shotTravel(boss, game, _speed(boss));
    var from = 0.0;
    for (var i = 0; i < gates; i++) {
      final until = telegraphSeconds + i * _every + travel + 0.12;
      game.add(SafeGapMarker(
        centerY: top + h * (_above(boss, i) ? 0.5 + _cover / 2 : 0.5 - _cover / 2),
        bandHeight: h * (1 - _cover) - 20,
        delay: from,
        life: until - from,
      ));
      from = until;
    }
  }

  @override
  void execute(Boss boss, CosmoStrikeGame game) => boss.scratchCount = 0;

  @override
  bool updateExecution(Boss boss, CosmoStrikeGame game, double dt) {
    while (boss.scratchCount < gates &&
        boss.execClock >= boss.scratchCount * _every) {
      final top = game.playfieldTop + 10, bottom = game.playfieldBottom - 10;
      final reach = (bottom - top) * _cover;
      for (var d = 0.0; d <= reach; d += 36) {
        _rowShot(boss, game, _above(boss, boss.scratchCount) ? top + d : bottom - d,
            _speed(boss));
      }
      GameAudio.telegraph();
      boss.scratchCount++;
    }
    return boss.scratchCount < gates;
  }
}

/// Rows light up one after another, like keys being pressed, and each fires a
/// quick salvo. Leave the row, then the next one.
class KeypadAttack extends BossAttack {
  const KeypadAttack({this.keys = 5, this.rows = 5});

  final int keys, rows;
  static const double _every = 0.62, _warn = 0.85;
  static const int _salvo = 3;

  @override
  double get telegraphSeconds => 0.5;

  @override
  bool get sustained => true;

  double _y(CosmoStrikeGame game, int row) =>
      game.playfieldTop +
      (row + 0.5) * (game.playfieldBottom - game.playfieldTop) / rows;

  @override
  void telegraph(Boss boss, CosmoStrikeGame game) {
    boss.capturedPoints.clear();
    announceAttack(boss, game, 'KEYPAD'.tr);
    _press(boss, game);
  }

  void _press(Boss boss, CosmoStrikeGame game) {
    final h = (game.playfieldBottom - game.playfieldTop) / rows;
    // Mostly the ship's own row, so standing still never works.
    var row = ((game.player.position.y - game.playfieldTop) / h)
        .floor()
        .clamp(0, rows - 1);
    if (boss.capturedPoints.isNotEmpty && game.rng.nextDouble() < 0.3) {
      row = game.rng.nextInt(rows);
    }
    final y = _y(game, row);
    boss.capturedPoints.add(Vector2(0, y));
    game.add(RowBandMarker(
      centerY: y,
      bandHeight: math.min(40, h * 0.7),
      fromX: boss.muzzle.x,
      life: _warn + 0.2,
      armedAt: _warn,
    ));
  }

  @override
  void execute(Boss boss, CosmoStrikeGame game) => boss.scratchCount = 0;

  @override
  bool updateExecution(Boss boss, CosmoStrikeGame game, double dt) {
    final clock = boss.execClock + telegraphSeconds;
    while (boss.capturedPoints.length < keys &&
        clock >= boss.capturedPoints.length * _every) {
      _press(boss, game);
    }
    while (boss.scratchCount < keys * _salvo) {
      final key = boss.scratchCount ~/ _salvo;
      final due = key * _every + _warn + (boss.scratchCount % _salvo) * 0.07;
      if (clock < due || key >= boss.capturedPoints.length) break;
      if (boss.scratchCount % _salvo == 0) game.pools.muzzleFlash(boss.muzzle);
      _rowShot(boss, game, boss.capturedPoints[key].y, boss.def.bulletSpeed + 110);
      boss.scratchCount++;
    }
    return boss.scratchCount < keys * _salvo;
  }
}

/// Two walls of shots with a winding way between them. Stay in the tunnel.
class TunnelAttack extends BossAttack {
  const TunnelAttack({this.duration = 2.6});

  final double duration;
  static const double _emit = 0.17, _half = 62;

  @override
  double get telegraphSeconds => 1.2;

  @override
  bool get sustained => true;

  @override
  void telegraph(Boss boss, CosmoStrikeGame game) {
    final top = game.playfieldTop + 115, bottom = game.playfieldBottom - 115;
    boss.capturedY = top < bottom
        ? game.player.position.y.clamp(top, bottom).toDouble()
        : (top + bottom) / 2;
    boss.scratchAngle = game.rng.nextBool() ? 1 : -1;
    announceAttack(boss, game, 'TUNNEL'.tr);
    game.add(SafeGapMarker(
      centerY: boss.capturedY,
      bandHeight: _half * 2 - 12,
      life: telegraphSeconds +
          shotTravel(boss, game, boss.def.bulletSpeed * 0.9) +
          0.4,
    ));
  }

  @override
  void execute(Boss boss, CosmoStrikeGame game) => boss.scratchCount = 0;

  @override
  bool updateExecution(Boss boss, CosmoStrikeGame game, double dt) {
    while (boss.scratchCount * _emit <= boss.execClock &&
        boss.scratchCount * _emit < duration) {
      final t = boss.scratchCount * _emit;
      final y = boss.capturedY + boss.scratchAngle * 50 * math.sin(t * 1.5);
      for (final d in const [_half, _half + 44]) {
        for (final side in const [-1, 1]) {
          final row = y + side * d;
          if (row < game.playfieldTop + 6 || row > game.playfieldBottom - 6) continue;
          _rowShot(boss, game, row, boss.def.bulletSpeed * 0.9, damage: 0.22);
        }
      }
      boss.scratchCount++;
    }
    return boss.execClock < duration;
  }
}

/// Shots that bounce off the ground and the ceiling. Their whole path shows.
class RicochetAttack extends BossAttack {
  const RicochetAttack({this.salvos = 2});

  final int salvos;
  static const double _every = 1.0;
  static const _angles = [
    [0.35, -0.35, 0.75, -0.75],
    [0.2, -0.2, 0.55, -0.55],
  ];

  @override
  double get telegraphSeconds => 1.2;

  @override
  bool get sustained => true;

  @override
  void telegraph(Boss boss, CosmoStrikeGame game) {
    announceAttack(boss, game, 'RICOCHET'.tr);
    game.add(BouncePathMarker(
      origin: boss.muzzle,
      angles: [for (final a in _angles.first) math.pi + a],
      life: telegraphSeconds,
    ));
  }

  @override
  void execute(Boss boss, CosmoStrikeGame game) => boss.scratchCount = 0;

  @override
  bool updateExecution(Boss boss, CosmoStrikeGame game, double dt) {
    while (boss.scratchCount < salvos &&
        boss.execClock >= boss.scratchCount * _every) {
      final set = _angles[boss.scratchCount % _angles.length];
      for (final a in set) {
        game.pools.enemyBullet(
          spawn: boss.muzzle,
          velocity: Vector2(-math.cos(a), math.sin(a)) * boss.def.bulletSpeed,
          damage: 0.25,
          fromBoss: true,
          bounces: true,
        );
      }
      boss.scratchCount++;
      if (boss.scratchCount < salvos) {
        game.add(BouncePathMarker(
          origin: boss.muzzle,
          angles: [
            for (final a in _angles[boss.scratchCount % _angles.length]) math.pi + a,
          ],
          life: _every,
        ));
      }
    }
    return boss.scratchCount < salvos;
  }
}

/// A slow, fat shell that bursts into a fan half way. The fan is drawn from
/// the start.
class SplitShellAttack extends BossAttack {
  const SplitShellAttack({this.shells = 1, this.pieces = 5});

  final int shells, pieces;
  static const double _flight = 1.0;

  @override
  double get telegraphSeconds => 0.9;

  @override
  void telegraph(Boss boss, CosmoStrikeGame game) {
    final m = boss.muzzle, ship = game.player.position;
    final top = game.playfieldTop + 40, bottom = game.playfieldBottom - 40;
    final x = math.max(ship.x + 230, m.x - 190);
    boss.capturedPoints.clear();
    for (var i = 0; i < shells; i++) {
      final off = shells == 1 ? 0.0 : (i.isEven ? -1 : 1) * (bottom - top) * 0.3;
      final p = Vector2(x, (ship.y + off).clamp(top, bottom));
      boss.capturedPoints.add(p);
      game.add(LaneFanMarker(
        origin: p,
        angles: EnemyBullet.splitAngles(pieces),
        life: telegraphSeconds + _flight,
      ));
    }
    announceAttack(boss, game, 'SPLIT SHELL'.tr);
  }

  @override
  void execute(Boss boss, CosmoStrikeGame game) {
    GameAudio.mortar();
    for (final p in boss.capturedPoints) {
      game.pools.enemyBullet(
        spawn: boss.muzzle,
        velocity: (p - boss.muzzle) / _flight,
        damage: 0.3,
        fromBoss: true,
        fuse: _flight,
        split: pieces,
      );
    }
  }
}

/// Small hunters leave the hull and come for the ship. Shoot them down.
class HuntersAttack extends BossAttack {
  const HuntersAttack({this.count = 3});

  final int count;
  static const double _every = 0.6;

  @override
  double get telegraphSeconds => 0.8;

  @override
  bool get sustained => true;

  @override
  void telegraph(Boss boss, CosmoStrikeGame game) {
    announceAttack(boss, game, 'HUNTERS'.tr);
    game.add(VolleyMarker(
        at: boss.muzzle, cue: VolleyCue.pulse, life: telegraphSeconds));
  }

  @override
  void execute(Boss boss, CosmoStrikeGame game) => boss.scratchCount = 0;

  @override
  bool updateExecution(Boss boss, CosmoStrikeGame game, double dt) {
    while (boss.scratchCount < count &&
        boss.execClock >= boss.scratchCount * _every) {
      final side = boss.scratchCount.isEven ? -1 : 1;
      game.add(EnemyShip(
        type: EnemyType.kamikaze,
        spawn: boss.muzzle + Vector2(0, side * boss.size.y * 0.28),
        hpScale: 0.1,
        speedScale: 0.85,
      ));
      boss.scratchCount++;
    }
    return boss.scratchCount < count;
  }
}
