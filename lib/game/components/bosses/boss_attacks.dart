import 'dart:math' as math;

import 'package:flame/components.dart';

import '../../cosmo_palette.dart';
import '../../cosmo_strike_game.dart';
import '../../game_audio.dart';
import '../boss.dart';
import '../telegraph.dart';
import '../fx.dart';
import 'boss_brain.dart';
import 'boss_laser.dart';

export 'boss_laser.dart';

/// Shared parameterized boss attacks. Tuning numbers (counts, bullet
/// speed, cadence) come from the level's BossDef; shapes come from here.

/// Velocity that streams a field-spanning bullet OUT of the boss [muzzle]
/// and fans it to its lane, reconverging to [laneY] at [convergeX] (the
/// player's zone) while keeping a constant horizontal [speed]. This makes
/// curtains/rakes read as leaving the boss's gun instead of materialising
/// across the whole screen — yet they still arrive in their lanes with the
/// same gap, so the dodge geometry near the player is unchanged.
Vector2 _fanFromMuzzle(
  Vector2 muzzle,
  double convergeX,
  double laneY,
  double speed,
) {
  // Horizontal travel time to the convergence column; vy is solved so the
  // bullet is exactly on its lane when it gets there.
  final t = ((muzzle.x - convergeX) / speed).clamp(0.0001, double.infinity);
  return Vector2(-speed, (laneY - muzzle.y) / t);
}

/// Aimed scatter cone: a TIGHT fan of bullets along a ray captured at
/// telegraph start and shown as a dashed aim-line. The spread cousin of
/// [AimedBurstAttack] — you read the cone's direction and sidestep it. This
/// replaced the old blind 180° half-circle spray (which had no telegraph and
/// no aim, the "blind darts" that made the late bosses feel cheap).
class AimedFanAttack extends BossAttack {
  const AimedFanAttack({double telegraph = 0.9, this.spreadDeg = 42})
      : _telegraph = telegraph;

  final double _telegraph;

  /// Half-angle of the cone (degrees) on each side of the captured aim.
  final double spreadDeg;

  @override
  double get telegraphSeconds => _telegraph;

  @override
  void telegraph(Boss boss, CosmoStrikeGame game) {
    boss.capturedAim
      ..setFrom(game.player.position - boss.muzzle)
      ..normalize();
    game.add(AimLineMarker(
      origin: boss.muzzle,
      direction: boss.capturedAim,
      life: telegraphSeconds,
    ));
  }

  @override
  void execute(Boss boss, CosmoStrikeGame game) {
    final count = boss.def.sprayCount;
    final base = math.atan2(boss.capturedAim.y, boss.capturedAim.x);
    final spread = spreadDeg * math.pi / 180;
    final muzzle = boss.muzzle;
    for (var i = 0; i < count; i++) {
      // Even spread across [-spread, +spread] around the captured aim.
      final f = count <= 1 ? 0.0 : (i / (count - 1)) * 2 - 1; // -1..1
      final angle = base + f * spread;
      game.pools.enemyBullet(
        spawn: muzzle,
        velocity: Vector2(math.cos(angle), math.sin(angle)) *
            boss.def.bulletSpeed,
        damage: 0.25,
        fromBoss: true,
      );
    }
  }
}

/// Aimed volley along a ray CAPTURED at telegraph start and shown as a
/// dashed line — sidestep it.
class AimedBurstAttack extends BossAttack {
  const AimedBurstAttack();

  @override
  double get telegraphSeconds => 0.9;

  @override
  void telegraph(Boss boss, CosmoStrikeGame game) {
    boss.capturedAim
      ..setFrom(game.player.position - boss.muzzle)
      ..normalize();
    game.add(AimLineMarker(
      origin: boss.muzzle,
      direction: boss.capturedAim,
      life: telegraphSeconds,
    ));
  }

  @override
  void execute(Boss boss, CosmoStrikeGame game) {
    final half = boss.def.aimedCount ~/ 2;
    for (var i = -half; i <= boss.def.aimedCount - half - 1; i++) {
      game.pools.enemyBullet(
        spawn: boss.muzzle,
        velocity: boss.capturedAim * (boss.def.bulletSpeed + 80) +
            Vector2(0, i * 60.0),
        damage: 0.3,
        fromBoss: true,
      );
    }
  }
}

/// Leviathan's wall: full-height bullet curtain with ONE safe gap —
/// telegraphed green so you can be in position before it arrives.
class BulletWallAttack extends BossAttack {
  const BulletWallAttack({this.gapHalf = 55, this.walls = 1});

  final double gapHalf;
  final int walls;

  @override
  double get telegraphSeconds => 1.1;

  @override
  void telegraph(Boss boss, CosmoStrikeGame game) {
    final top = game.playfieldTop + 10;
    final bottom = game.playfieldBottom - 10;
    boss.capturedY = top +
        gapHalf +
        game.rng.nextDouble() * math.max(1, bottom - top - gapHalf * 2);
    game.add(SafeGapMarker(
      centerY: boss.capturedY,
      bandHeight: gapHalf * 2,
      life: telegraphSeconds + 0.5,
    ));
  }

  @override
  void execute(Boss boss, CosmoStrikeGame game) {
    final top = game.playfieldTop + 10;
    final bottom = game.playfieldBottom - 10;
    final muzzle = boss.muzzle;
    final convergeX = game.size.x * 0.16; // the wall "forms" at the player zone
    const step = 46.0;
    for (var w = 0; w < walls; w++) {
      // The second wall trails behind (slower) with its gap shifted —
      // thread one, then drift to the other.
      final gapY = w == 0
          ? boss.capturedY
          : (boss.capturedY + (bottom - top) * 0.35)
              .clamp(top + gapHalf, bottom - gapHalf);
      final speed = boss.def.bulletSpeed * (1 - 0.18 * w);
      for (double y = top; y <= bottom; y += step) {
        if ((y - gapY).abs() < gapHalf) continue;
        // All bullets leave the boss's muzzle and fan out to the curtain.
        game.pools.enemyBullet(
          spawn: muzzle,
          velocity: _fanFromMuzzle(muzzle, convergeX, y, speed),
          damage: 0.3,
          fromBoss: true,
        );
      }
    }
  }
}

/// Slow expanding ring with generous spacing (Hive Queen's organic pulse).
class PulseRingAttack extends BossAttack {
  const PulseRingAttack({this.count = 12});

  final int count;

  @override
  double get telegraphSeconds => 0.8;

  @override
  void execute(Boss boss, CosmoStrikeGame game) {
    for (var i = 0; i < count; i++) {
      final a = (i / count) * math.pi * 2;
      game.pools.enemyBullet(
        spawn: boss.muzzle,
        velocity:
            Vector2(math.cos(a), math.sin(a)) * (boss.def.bulletSpeed * 0.7),
        damage: 0.25,
        fromBoss: true,
      );
    }
  }
}

/// Dense radial burst with one rotating safe wedge (Mothership
/// desperation): the gap angle advances every cast — follow it around.
class RotatingGapRadialAttack extends BossAttack {
  const RotatingGapRadialAttack({this.count = 22});

  final int count;

  @override
  double get telegraphSeconds => 1.0;

  @override
  void execute(Boss boss, CosmoStrikeGame game) {
    const gapWidth = math.pi / 3;
    final gapCenter = boss.scratchAngle % (math.pi * 2);
    boss.scratchAngle += 0.9;
    for (var i = 0; i < count; i++) {
      final a = (i / count) * math.pi * 2;
      var d = (a - gapCenter).abs() % (math.pi * 2);
      if (d > math.pi) d = math.pi * 2 - d;
      if (d < gapWidth / 2) continue;
      game.pools.enemyBullet(
        spawn: boss.muzzle,
        velocity:
            Vector2(math.cos(a), math.sin(a)) * (boss.def.bulletSpeed * 0.85),
        damage: 0.3,
        fromBoss: true,
      );
    }
  }
}

/// War Machine artillery: arcing shells onto marked landing points.
class MortarLobAttack extends BossAttack {
  const MortarLobAttack({this.count = 3});

  final int count;
  static const double _flightTime = 1.15;
  static const double _gravity = 540;

  @override
  double get telegraphSeconds => 1.1;

  @override
  void telegraph(Boss boss, CosmoStrikeGame game) {
    boss.capturedPoints.clear();
    final floorY = game.playfieldBottom - 14;
    final px = game.player.position.x;
    for (var i = 0; i < count; i++) {
      final x = (px + (i - (count - 1) / 2) * 120 +
              (game.rng.nextDouble() - 0.5) * 60)
          .clamp(game.size.x * 0.08, game.size.x * 0.7);
      final p = Vector2(x, floorY);
      boss.capturedPoints.add(p);
      game.add(LandingRingMarker(at: p, life: telegraphSeconds + _flightTime));
    }
    GameAudio.mortar();
  }

  @override
  void execute(Boss boss, CosmoStrikeGame game) {
    final from = boss.position + Vector2(-boss.size.x * 0.2, -boss.size.y * 0.3);
    for (final target in boss.capturedPoints) {
      // Ballistic solve: reach the marker in _flightTime under _gravity.
      final vx = (target.x - from.x) / _flightTime;
      final vy = (target.y - from.y - 0.5 * _gravity * _flightTime * _flightTime) /
          _flightTime;
      game.pools.enemyBullet(
        spawn: from.clone(),
        velocity: Vector2(vx, vy),
        damage: 0.4,
        fromBoss: true,
        gravity: _gravity,
      );
    }
  }
}

/// Dreadnought turret rake: straight volleys stepping top → bottom — a
/// curtain that combs the field row by row.
class TurretSweepAttack extends BossAttack {
  const TurretSweepAttack({this.rows = 6});

  final int rows;
  static const double _rowInterval = 0.22;

  @override
  double get telegraphSeconds => 0.9;

  @override
  bool get sustained => true;

  @override
  void execute(Boss boss, CosmoStrikeGame game) {
    boss.scratchCount = 0;
    // Shift the row grid so one row lands exactly on the ship's current
    // row: the sweep has no permanently safe lane.
    final top = game.playfieldTop;
    final rowH = (game.playfieldBottom - top) / rows;
    final rowPos = (game.player.position.y - top) / rowH;
    boss.scratchAngle = rowPos - rowPos.floorToDouble() - 0.5;
  }

  @override
  bool updateExecution(Boss boss, CosmoStrikeGame game, double dt) {
    final due = (boss.execClock / _rowInterval).floor() + 1;
    final muzzle = boss.muzzle;
    final convergeX = game.size.x * 0.16;
    final speed = boss.def.bulletSpeed + 40;
    while (boss.scratchCount < due && boss.scratchCount < rows) {
      final top = game.playfieldTop;
      final span = game.playfieldBottom - top;
      final y = top + (boss.scratchCount + 0.5 + boss.scratchAngle) * span / rows;
      // Each successive shot leaves the muzzle and angles to its row, so
      // the rake reads as the boss's turret sweeping top → bottom.
      game.pools.enemyBullet(
        spawn: muzzle,
        velocity: _fanFromMuzzle(muzzle, convergeX, y, speed),
        damage: 0.25,
        fromBoss: true,
      );
      boss.scratchCount++;
    }
    return boss.scratchCount < rows;
  }
}

/// Pops the attack's name up at the boss, so players learn what is coming.
void _announce(Boss boss, CosmoStrikeGame game, String name) {
  // Above the hull, or below it when the boss is close to the top (the popup
  // rises while it shows).
  final reach = boss.size.y * 0.5;
  final above = boss.position.y - reach - 8;
  game.pools.scorePopup(
    Vector2(boss.position.x, above > 64 ? above : boss.position.y + reach + 30),
    name,
    color: CosmoPalette.pink,
    scale: 1.4,
    duration: 1.1,
  );
}

/// Sends a gun to every captured row and marks the rows it will burn.
void _aimLasers(
    Boss boss, CosmoStrikeGame game, double windup, double duration) {
  final x = boss.muzzle.x;
  for (final p in boss.capturedPoints) {
    game.add(LaserEmitter(
      boss: boss,
      target: Vector2(x, p.y),
      windup: windup,
      duration: duration,
      drone: true,
    ));
    game.add(RowBandMarker(
      centerY: p.y,
      bandHeight: 44,
      fromX: x,
      life: windup + 0.15,
      armedAt: windup,
    ));
  }
}

/// Charge beam: rakes ONE telegraphed row for [duration] seconds — get
/// out of the band before it fires.
class BeamRowAttack extends BossAttack {
  const BeamRowAttack({this.duration = 0.8});

  final double duration;

  @override
  double get telegraphSeconds => 1.2;

  @override
  bool get sustained => true;

  @override
  void telegraph(Boss boss, CosmoStrikeGame game) {
    // Fire along the BOSS's own row, not the player's — the boss holds
    // still through the windup + beam (see Boss._updateMovement freeze),
    // so the beam and the hull stay locked together instead of the beam
    // raking the middle of the screen while the boss sits up top.
    boss.capturedY = boss.muzzle.y;
    _announce(boss, game, 'LASER');
    game.add(LaserEmitter(
      boss: boss,
      target: boss.muzzle,
      windup: telegraphSeconds,
      duration: duration,
    ));
    game.add(RowBandMarker(
      centerY: boss.capturedY,
      bandHeight: 44,
      fromX: boss.muzzle.x,
      life: telegraphSeconds + 0.15,
      armedAt: telegraphSeconds,
    ));
  }

  @override
  void updateTelegraph(Boss boss, CosmoStrikeGame game, double elapsed) =>
      boss.rumble = 0.6 * elapsed / telegraphSeconds;

  @override
  void execute(Boss boss, CosmoStrikeGame game) {
    GameAudio.beamFire();
    game.shake(intensity: 4, duration: duration);
    game.add(BossBeam(
      rowY: boss.capturedY,
      fromX: boss.muzzle.x,
      duration: duration,
    ));
  }

  @override
  bool updateExecution(Boss boss, CosmoStrikeGame game, double dt) =>
      boss.execClock < duration;
}

double _smooth(double t) {
  final p = t.clamp(0.0, 1.0);
  return p * p * (3 - 2 * p);
}

/// 0..1 along a launch: quick acceleration, full speed, hard brake.
double _launch(double t) {
  const up = 0.35, down = 0.28;
  const top = 1 / (1 - up / 2 - down / 2);
  if (t <= 0) return 0;
  if (t >= 1) return 1;
  if (t < up) return top * t * t / (2 * up);
  if (t < 1 - down) return top * (t - up / 2);
  final left = 1 - t;
  return 1 - top * left * left / (2 * down);
}

/// Ram: the boss lines up with the ship's row (marked, arrows running along
/// it), shakes and pulls back like a spring, then launches down the lane with
/// a trail behind it, brakes at the left edge, turns round and flies home nose
/// first. Contact does the damage.
class DashSweepAttack extends BossAttack {
  const DashSweepAttack();

  static const double _slideTime = 0.9;
  static const double _coilTime = 0.38;
  static const double _coilBack = 44;
  static const double _dashTime = 0.75;
  static const double _returnTime = 1.1;
  static const double _turnTime = 0.36;

  @override
  double get telegraphSeconds => 1.1;

  @override
  bool get sustained => true;

  @override
  bool get controlsMovement => true;

  @override
  void telegraph(Boss boss, CosmoStrikeGame game) {
    boss.capturedY = game.player.position.y
        .clamp(game.playfieldTop + boss.size.y / 2,
            game.playfieldBottom - boss.size.y / 2)
        .toDouble();
    _announce(boss, game, 'RAM');
    game.add(RowBandMarker(
      centerY: boss.capturedY,
      bandHeight: boss.size.y * 0.9,
      life: telegraphSeconds + _coilTime + _dashTime + _returnTime * 0.5,
      armedAt: telegraphSeconds + _coilTime,
    ));
    boss.capturedAim.setValues(boss.position.x, boss.position.y);
    boss.scratchCount = 0;
  }

  @override
  void updateTelegraph(Boss boss, CosmoStrikeGame game, double elapsed) {
    final startY = boss.capturedAim.y;
    boss.position.y =
        startY + (boss.capturedY - startY) * _smooth(elapsed / _slideTime);
    boss.rumble = 0.5 * _smooth(elapsed / telegraphSeconds);
  }

  @override
  void execute(Boss boss, CosmoStrikeGame game) {}

  @override
  bool updateExecution(Boss boss, CosmoStrikeGame game, double dt) {
    final t = boss.execClock;
    final startX = boss.capturedAim.x;
    const leftX = 70.0;
    final coiledX = startX + _coilBack;
    final dash = t - _coilTime;
    final back = dash - _dashTime;
    final double x;
    if (dash < 0) {
      final p = _smooth(t / _coilTime);
      x = startX + _coilBack * p;
      boss
        ..rumble = 0.5 + 0.5 * p
        ..stretch = -p;
    } else if (back < 0) {
      if (boss.scratchCount == 0) {
        boss.scratchCount = 1;
        GameAudio.missile();
        game.shake(intensity: 7, duration: 0.4);
        game.add(ShockRing(boss.position + Vector2(boss.size.x * 0.35, 0),
            color: CosmoPalette.pink, from: 14, to: 90, life: 0.45));
      }
      x = coiledX + (leftX - coiledX) * _launch(dash / _dashTime);
      boss
        ..rumble = 0
        ..trailing = true
        ..stretch = -1 +
            2 * _smooth(dash / 0.14) -
            _smooth((dash - _dashTime * 0.72) / (_dashTime * 0.28));
    } else {
      x = leftX + (startX - leftX) * _smooth(back / _returnTime);
      final turn = _smooth(back / _turnTime) -
          _smooth((back - _returnTime + _turnTime) / _turnTime);
      boss
        ..stretch = 0
        ..trailing = false
        ..facing = 1 - 2 * turn;
    }
    boss.position.setValues(x, boss.capturedY);
    return back < _returnTime;
  }
}

/// Rotating spiral barrage (sustained): a steady stream of [arms] that
/// sweep a full turn, the gaps between arms rotating each emit. Weave the
/// gaps — it's dense but readable (slow bullets, even spacing), the
/// flagship's "bullet-hell but fair" pressure. The boss holds still while it
/// spins (the sustained-attack freeze keeps the muzzle stable).
class SpiralBarrageAttack extends BossAttack {
  const SpiralBarrageAttack({this.arms = 3, this.duration = 1.6});

  final int arms;
  final double duration;
  static const double _emitInterval = 0.08;
  static const double _spin = 0.42; // radians the arms rotate per emit

  @override
  double get telegraphSeconds => 1.0;

  @override
  bool get sustained => true;

  @override
  void execute(Boss boss, CosmoStrikeGame game) {
    boss.scratchCount = 0;
    // scratchAngle carries over between casts so the spiral doesn't reset to
    // the same orientation every time.
  }

  @override
  bool updateExecution(Boss boss, CosmoStrikeGame game, double dt) {
    final due = (boss.execClock / _emitInterval).floor() + 1;
    while (boss.scratchCount < due && boss.execClock < duration) {
      final base = boss.scratchAngle;
      for (var a = 0; a < arms; a++) {
        final angle = base + a * (2 * math.pi / arms);
        game.pools.enemyBullet(
          spawn: boss.muzzle,
          velocity: Vector2(math.cos(angle), math.sin(angle)) *
              (boss.def.bulletSpeed * 0.7),
          damage: 0.22,
          fromBoss: true,
        );
      }
      boss.scratchAngle += _spin;
      boss.scratchCount++;
    }
    return boss.execClock < duration;
  }
}

/// Twin crossfire beams (sustained): two charge beams rake an UPPER and a
/// LOWER row at once — both telegraphed with row bands — leaving a safe lane
/// down the middle. Hold the centre. Heavy-weapon escalation; reuses the
/// same [BossBeam] + freeze as [BeamRowAttack].
class CrossfireBeamsAttack extends BossAttack {
  const CrossfireBeamsAttack({this.duration = 0.9});

  final double duration;

  @override
  double get telegraphSeconds => 1.2;

  @override
  bool get sustained => true;

  @override
  void telegraph(Boss boss, CosmoStrikeGame game) {
    final top = game.playfieldTop;
    final span = game.playfieldBottom - top;
    // Upper and lower rows ~a quarter in from each edge; the middle ~half
    // of the field stays safe.
    boss.capturedPoints
      ..clear()
      ..add(Vector2(0, top + span * 0.25))
      ..add(Vector2(0, top + span * 0.75));
    _announce(boss, game, 'TWIN LASERS');
    _aimLasers(boss, game, telegraphSeconds, duration);
    game.add(SafeGapMarker(
      centerY: top + span * 0.5,
      bandHeight: span * 0.5 - 70,
      life: telegraphSeconds + duration,
    ));
  }

  @override
  void execute(Boss boss, CosmoStrikeGame game) {
    GameAudio.beamFire();
    final fromX = boss.muzzle.x;
    for (final p in boss.capturedPoints) {
      game.add(BossBeam(rowY: p.y, fromX: fromX, duration: duration));
    }
  }

  @override
  bool updateExecution(Boss boss, CosmoStrikeGame game, double dt) =>
      boss.execClock < duration;
}

/// Beam grid (sustained): the field splits into [lanes] rows and every row
/// but one fires. The rows light up first; get into the dark one.
class GridBeamsAttack extends BossAttack {
  const GridBeamsAttack({this.lanes = 4, this.duration = 0.8});

  final int lanes;
  final double duration;

  @override
  double get telegraphSeconds => 1.5;

  @override
  bool get sustained => true;

  @override
  void telegraph(Boss boss, CosmoStrikeGame game) {
    final top = game.playfieldTop;
    final laneH = (game.playfieldBottom - top) / lanes;
    // The safe row is never far: at most two rows from the ship.
    final mine =
        ((game.player.position.y - top) / laneH).floor().clamp(0, lanes - 1);
    final near = [
      for (var i = 0; i < lanes; i++)
        if (i != mine && (i - mine).abs() <= 2) i,
    ];
    final safe = near.isEmpty ? mine : near[game.rng.nextInt(near.length)];
    boss.capturedPoints.clear();
    for (var i = 0; i < lanes; i++) {
      if (i == safe) continue;
      final y = top + (i + 0.5) * laneH;
      boss.capturedPoints.add(Vector2(0, y));
    }
    _announce(boss, game, 'LASER GRID');
    _aimLasers(boss, game, telegraphSeconds, duration);
    game.add(SafeGapMarker(
      centerY: top + (safe + 0.5) * laneH,
      bandHeight: laneH * 0.8,
      life: telegraphSeconds + duration,
    ));
  }

  @override
  void execute(Boss boss, CosmoStrikeGame game) {
    GameAudio.beamFire();
    for (final p in boss.capturedPoints) {
      game.add(BossBeam(rowY: p.y, fromX: boss.muzzle.x, duration: duration));
    }
  }

  @override
  bool updateExecution(Boss boss, CosmoStrikeGame game, double dt) =>
      boss.execClock < duration;
}

/// Falling shards (sustained): columns drop from above onto marked spots,
/// then a second volley fills the gaps. Stand between the rings, then move.
class ShardRainAttack extends BossAttack {
  const ShardRainAttack({this.columns = 5, this.waves = 2});

  final int columns;
  final int waves;
  static const double _waveGap = 1.0;
  static const double _fallSpeed = 300;

  @override
  double get telegraphSeconds => 1.1;

  @override
  bool get sustained => true;

  double _x(Boss boss, CosmoStrikeGame game, int wave, int i) {
    final span = game.size.x * 0.64;
    final step = span / columns;
    return game.size.x * 0.05 +
        (i + (wave.isEven ? 0.25 : 0.75)) * step +
        boss.scratchAngle;
  }

  @override
  void telegraph(Boss boss, CosmoStrikeGame game) {
    boss.scratchCount = 0;
    boss.scratchAngle = (game.rng.nextDouble() - 0.5) * 30;
    final fall = (game.playfieldBottom - game.playfieldTop) / _fallSpeed;
    for (var w = 0; w < waves; w++) {
      for (var i = 0; i < columns; i++) {
        game.add(LandingRingMarker(
          at: Vector2(_x(boss, game, w, i), game.playfieldBottom - 14),
          life: telegraphSeconds + w * _waveGap + fall,
        ));
      }
    }
  }

  @override
  void execute(Boss boss, CosmoStrikeGame game) => GameAudio.mortar();

  @override
  bool updateExecution(Boss boss, CosmoStrikeGame game, double dt) {
    while (boss.scratchCount < waves &&
        boss.execClock >= boss.scratchCount * _waveGap) {
      for (var i = 0; i < columns; i++) {
        game.pools.enemyBullet(
          spawn: Vector2(
              _x(boss, game, boss.scratchCount, i), game.playfieldTop + 6),
          velocity: Vector2(0, _fallSpeed),
          damage: 0.3,
          fromBoss: true,
        );
      }
      boss.scratchCount++;
    }
    return boss.scratchCount < waves;
  }
}

/// Echo rings (sustained): a ring, then a second one turned by half a slot,
/// so the gap you used closes behind you.
class EchoRingAttack extends BossAttack {
  const EchoRingAttack({this.count = 14, this.rings = 2});

  final int count;
  final int rings;
  static const double _ringGap = 0.55;

  @override
  double get telegraphSeconds => 0.9;

  @override
  bool get sustained => true;

  @override
  void execute(Boss boss, CosmoStrikeGame game) => boss.scratchCount = 0;

  @override
  bool updateExecution(Boss boss, CosmoStrikeGame game, double dt) {
    while (boss.scratchCount < rings &&
        boss.execClock >= boss.scratchCount * _ringGap) {
      for (var i = 0; i < count; i++) {
        final a = (i + (boss.scratchCount.isOdd ? 0.5 : 0)) /
            count *
            math.pi *
            2;
        game.pools.enemyBullet(
          spawn: boss.muzzle,
          velocity: Vector2(math.cos(a), math.sin(a)) *
              (boss.def.bulletSpeed * 0.72),
          damage: 0.25,
          fromBoss: true,
        );
      }
      boss.scratchCount++;
    }
    return boss.scratchCount < rings;
  }
}

/// Whip (sustained): one stream of bolts that sways up and down around the
/// line captured at the windup. Follow the wave instead of outrunning it.
class WhipStreamAttack extends BossAttack {
  const WhipStreamAttack({this.duration = 1.7, this.swayDeg = 34});

  final double duration;
  final double swayDeg;
  static const double _emitInterval = 0.09;

  @override
  double get telegraphSeconds => 0.9;

  @override
  bool get sustained => true;

  @override
  void telegraph(Boss boss, CosmoStrikeGame game) {
    boss.capturedAim
      ..setFrom(game.player.position - boss.muzzle)
      ..normalize();
    game.add(AimLineMarker(
      origin: boss.muzzle,
      direction: boss.capturedAim,
      life: telegraphSeconds,
    ));
  }

  @override
  void execute(Boss boss, CosmoStrikeGame game) => boss.scratchCount = 0;

  @override
  bool updateExecution(Boss boss, CosmoStrikeGame game, double dt) {
    final base = math.atan2(boss.capturedAim.y, boss.capturedAim.x);
    final due = (boss.execClock / _emitInterval).floor() + 1;
    while (boss.scratchCount < due && boss.execClock < duration) {
      final angle = base +
          math.sin(boss.scratchCount * _emitInterval * 4.2) *
              swayDeg *
              math.pi /
              180;
      game.pools.enemyBullet(
        spawn: boss.muzzle,
        velocity: Vector2(math.cos(angle), math.sin(angle)) *
            (boss.def.bulletSpeed * 0.95),
        damage: 0.22,
        fromBoss: true,
      );
      boss.scratchCount++;
    }
    return boss.execClock < duration;
  }
}
