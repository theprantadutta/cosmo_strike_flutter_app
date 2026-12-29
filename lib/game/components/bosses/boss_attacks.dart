import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flame/flame.dart';
import 'package:flutter/painting.dart';

import '../../cosmo_palette.dart';
import '../../../l10n/tr.dart';
import '../../cosmo_strike_game.dart';
import '../../game_assets.dart';
import '../../game_audio.dart';
import '../../lcd/lcd_screen.dart';
import '../../levels/level_def.dart';
import '../boss.dart';
import '../bullets.dart';
import '../enemy.dart';
import '../telegraph.dart';
import '../fx.dart';
import 'boss_brain.dart';
import 'boss_laser.dart';

export 'boss_laser.dart';

/// Shared parameterized boss attacks. Tuning numbers (counts, bullet
/// speed, cadence) come from the level's BossDef; shapes come from here.

/// Rings and spirals only go where the player can be: this far to each side
/// of straight ahead. Bullets behind the boss were only noise.
const double _front = 1.4;

/// Angles of an arc in front of the boss, [step] apart, the middle one
/// straight ahead (or half a step off for [shifted]).
Iterable<double> _frontArc(double step, {bool shifted = false}) sync* {
  final first = shifted ? step / 2 : 0.0;
  for (var a = first; a <= _front; a += step) {
    yield math.pi + a;
    if (a > 0) yield math.pi - a;
  }
}

/// How long something fired at [speed] takes from the boss to the ship.
double _travel(Boss boss, CosmoStrikeGame game, double speed) =>
    math.max(0, boss.muzzle.x - game.player.position.x) / speed;

/// Aimed scatter shot. Every lane it will use is shown during the windup, so
/// you can settle between two of them or leave the cone.
class AimedFanAttack extends BossAttack {
  const AimedFanAttack({double telegraph = 0.9, this.spreadDeg = 42})
      : _telegraph = telegraph;

  final double _telegraph;

  /// Half-angle of the cone (degrees) on each side of the captured aim.
  final double spreadDeg;

  @override
  double get telegraphSeconds => _telegraph;

  List<double> _angles(Boss boss) {
    final count = boss.def.sprayCount;
    final base = math.atan2(boss.capturedAim.y, boss.capturedAim.x);
    final spread = spreadDeg * math.pi / 180;
    return [
      for (var i = 0; i < count; i++)
        base + (count <= 1 ? 0 : (i / (count - 1)) * 2 - 1) * spread,
    ];
  }

  @override
  void telegraph(Boss boss, CosmoStrikeGame game) {
    boss.capturedAim
      ..setFrom(game.player.position - boss.muzzle)
      ..normalize();
    game.add(LaneFanMarker(
      origin: boss.muzzle,
      angles: _angles(boss),
      life: telegraphSeconds,
    ));
  }

  @override
  void execute(Boss boss, CosmoStrikeGame game) {
    for (final angle in _angles(boss)) {
      game.pools.enemyBullet(
        spawn: boss.muzzle,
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

/// Leviathan's wall: a full-height curtain with ONE safe gap. It unfolds
/// right out of the mouth and marches as a straight wall, and the gate for
/// its gap stands at the ship's end until the wall has passed.
class BulletWallAttack extends BossAttack {
  const BulletWallAttack({this.gapHalf = 55, this.walls = 1});

  final double gapHalf;
  final int walls;

  /// Seconds the curtain takes to unfold.
  static const double _unfold = 0.4;

  @override
  double get telegraphSeconds => 1.1;

  double _speed(Boss boss, int wall) => boss.def.bulletSpeed * (1 - 0.18 * wall);

  /// The second wall trails behind with its gap shifted: thread one, then
  /// drift to the other.
  double _gapY(Boss boss, CosmoStrikeGame game, int wall) {
    if (wall == 0) return boss.capturedY;
    final top = game.playfieldTop + 10, bottom = game.playfieldBottom - 10;
    final up = boss.capturedY > (top + bottom) / 2;
    return (boss.capturedY + (bottom - top) * (up ? -0.35 : 0.35))
        .clamp(top + gapHalf, bottom - gapHalf);
  }

  @override
  void telegraph(Boss boss, CosmoStrikeGame game) {
    final top = game.playfieldTop + 10;
    final bottom = game.playfieldBottom - 10;
    boss.capturedY = top +
        gapHalf +
        game.rng.nextDouble() * math.max(1, bottom - top - gapHalf * 2);
    _announce(boss, game, 'BULLET WALL'.tr);
    var from = 0.0;
    for (var w = 0; w < walls; w++) {
      final until = telegraphSeconds + _travel(boss, game, _speed(boss, w)) + 0.15;
      game.add(SafeGapMarker(
        centerY: _gapY(boss, game, w),
        bandHeight: gapHalf * 2,
        delay: from,
        life: math.max(0.5, until - from),
      ));
      from = until;
    }
  }

  @override
  void execute(Boss boss, CosmoStrikeGame game) {
    final top = game.playfieldTop + 10;
    final bottom = game.playfieldBottom - 10;
    final muzzle = boss.muzzle;
    const step = 40.0;
    for (var w = 0; w < walls; w++) {
      final gapY = _gapY(boss, game, w);
      for (var y = top; y <= bottom; y += step) {
        if ((y - gapY).abs() < gapHalf) continue;
        game.pools.enemyBullet(
          spawn: muzzle,
          velocity: Vector2(-_speed(boss, w), (y - muzzle.y) / _unfold),
          damage: 0.3,
          fromBoss: true,
          laneY: y,
        );
      }
    }
  }
}

/// One slow wave with generous gaps (Hive Queen's organic pulse).
class PulseRingAttack extends BossAttack {
  const PulseRingAttack({this.count = 12});

  /// Density: bullets of a full circle would be 0.6 of a slot apart.
  final int count;

  @override
  double get telegraphSeconds => 0.8;

  @override
  void telegraph(Boss boss, CosmoStrikeGame game) => game.add(VolleyMarker(
      at: boss.muzzle, cue: VolleyCue.pulse, life: telegraphSeconds));

  @override
  void execute(Boss boss, CosmoStrikeGame game) {
    for (final a in _frontArc(math.pi * 2 / count * 0.6)) {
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

/// Dense volley with one door in it (Mothership desperation). The door is
/// always within reach of the ship and moves with every cast.
class RotatingGapRadialAttack extends BossAttack {
  const RotatingGapRadialAttack({this.count = 22});

  final int count;
  static const double _doorHalf = 0.2;

  @override
  double get telegraphSeconds => 1.0;

  @override
  void telegraph(Boss boss, CosmoStrikeGame game) {
    final ship = game.player.position;
    final top = game.playfieldTop + 50, bottom = game.playfieldBottom - 50;
    // Up or down from the ship, whichever has room.
    final reach = (bottom - top) * (0.3 + 0.2 * game.rng.nextDouble());
    final y = ship.y + reach <= bottom &&
            (ship.y - reach < top || game.rng.nextBool())
        ? ship.y + reach
        : ship.y - reach;
    final to = Vector2(ship.x, y.clamp(top, bottom)) - boss.muzzle;
    boss.scratchAngle = math.atan2(to.y, to.x);
    _announce(boss, game, 'FIND THE DOOR'.tr);
    game.add(DoorMarker(
      origin: boss.muzzle,
      heading: boss.scratchAngle,
      halfAngle: _doorHalf,
      life: telegraphSeconds + _travel(boss, game, boss.def.bulletSpeed * 0.85),
    ));
  }

  @override
  void execute(Boss boss, CosmoStrikeGame game) {
    for (final a in _frontArc(math.pi * 2 / count * 0.55)) {
      var d = (a - boss.scratchAngle).abs() % (math.pi * 2);
      if (d > math.pi) d = math.pi * 2 - d;
      if (d < _doorHalf) continue;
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

/// War Machine artillery: big shells arc over and burst around the ship, at
/// its height. The rings show how far each blast reaches.
class MortarLobAttack extends BossAttack {
  const MortarLobAttack({this.count = 3});

  final int count;
  static const double _flightTime = 1.15;
  static const double _gravity = 540;

  /// The first on the ship, the rest around it; there is always a way out.
  static const _spots = [
    (0.0, 0.0), (130.0, -80.0), (120.0, 85.0), (-10.0, -125.0), //
    (0.0, 130.0), (240.0, 10.0), (-110.0, 60.0),
  ];

  @override
  double get telegraphSeconds => 1.1;

  @override
  void telegraph(Boss boss, CosmoStrikeGame game) {
    boss.capturedPoints.clear();
    final ship = game.player.position;
    for (final (dx, dy) in _spots.take(count)) {
      final p = Vector2(
        (ship.x + dx).clamp(40, game.size.x * 0.62),
        (ship.y + dy).clamp(game.playfieldTop + 30, game.playfieldBottom - 30),
      );
      boss.capturedPoints.add(p);
      game.add(BlastMarker(
        at: p,
        radius: EnemyBullet.blastRadius,
        life: telegraphSeconds + _flightTime,
      ));
    }
    _announce(boss, game, 'MORTARS'.tr);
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
        fuse: _flightTime,
      );
    }
  }
}

/// Dreadnought turret rake: a gun swings out of the bow and combs the field
/// from top to bottom, one shot a row.
class TurretSweepAttack extends BossAttack {
  const TurretSweepAttack({this.rows = 6});

  final int rows;
  static const double _rowInterval = 0.22;

  @override
  double get telegraphSeconds => 0.9;

  @override
  bool get sustained => true;

  double _rowY(Boss boss, CosmoStrikeGame game, double row) {
    final top = game.playfieldTop;
    return top + (row + 0.5 + boss.scratchAngle) * (game.playfieldBottom - top) / rows;
  }

  /// The gun's angle for [row], aiming at the ship's end of the field.
  double _aim(Boss boss, CosmoStrikeGame game, double row) {
    final m = boss.muzzle;
    return math.atan2(_rowY(boss, game, row) - m.y, game.size.x * 0.16 - m.x);
  }

  @override
  void telegraph(Boss boss, CosmoStrikeGame game) {
    // Shift the row grid so one row lands exactly on the ship's current
    // row: the sweep has no permanently safe lane.
    final top = game.playfieldTop;
    final rowPos = (game.player.position.y - top) /
        ((game.playfieldBottom - top) / rows);
    boss.scratchAngle = rowPos - rowPos.floorToDouble() - 0.5;
    boss.scratchCount = 0;
    final m = boss.muzzle;
    // atan2 wraps at straight left: keep both ends on one side of it.
    double unwrap(double a) => a < 0 ? a + math.pi * 2 : a;
    game.add(RakeGun(
      at: m,
      first: unwrap(_aim(boss, game, 0)),
      last: unwrap(_aim(boss, game, rows - 1.0)),
      windup: telegraphSeconds,
      sweep: _rowInterval * (rows - 1),
    ));
  }

  @override
  void execute(Boss boss, CosmoStrikeGame game) => boss.scratchCount = 0;

  @override
  bool updateExecution(Boss boss, CosmoStrikeGame game, double dt) {
    final due = (boss.execClock / _rowInterval).floor() + 1;
    while (boss.scratchCount < due && boss.scratchCount < rows) {
      final a = _aim(boss, game, boss.scratchCount.toDouble());
      final dir = Vector2(math.cos(a), math.sin(a));
      final tip = boss.muzzle + dir * RakeGun.length;
      game.pools.muzzleFlash(tip);
      game.pools.enemyBullet(
        spawn: tip,
        velocity: dir * (boss.def.bulletSpeed + 40),
        damage: 0.25,
        fromBoss: true,
      );
      boss.scratchCount++;
    }
    return boss.scratchCount < rows;
  }
}

/// The gun of [TurretSweepAttack]. In the windup it swings up along the path
/// it is going to take; then it turns down with the shots.
class RakeGun extends PositionComponent with HasGameReference<CosmoStrikeGame> {
  RakeGun({
    required Vector2 at,
    required this.first,
    required this.last,
    required this.windup,
    required this.sweep,
  }) : super(position: at, priority: 13);

  final double first, last, windup, sweep;
  static const double length = 46;
  static const double _away = 0.25;
  double _age = 0;
  static final Paint _barrel = Paint()
    ..color = CosmoPalette.ink
    ..strokeWidth = 12;
  static final Paint _bore = Paint()
    ..color = const Color(0xFF000000)
    ..strokeWidth = 4;
  static final Paint _sight = Paint()
    ..color = CosmoPalette.pink
    ..strokeWidth = 4;

  @override
  void update(double dt) {
    _age += dt * game.enemyTimeScale;
    if (_age >= windup + sweep + _away) removeFromParent();
  }

  @override
  void render(Canvas canvas) {
    // Swings up in the first two thirds, then holds on the first row.
    final up = _smoothstep(_age / (windup * 0.66));
    final down = ((_age - windup) / sweep).clamp(0.0, 1.0);
    final a = last + (first - last) * up + (last - first) * down;
    final out = math.min(1.0, _age / 0.2) *
        (1 - (_age - windup - sweep) / _away).clamp(0.0, 1.0);
    final c = math.cos(a), s = math.sin(a);
    final tip = Offset(c * length * out, s * length * out);
    canvas.drawLine(Offset.zero, tip, _barrel);
    canvas.drawLine(tip * 0.45, tip * 0.9, _bore);
    if (_age > windup + sweep) return;
    final reach = _age < windup ? 1100.0 : 230.0;
    for (var d = length + 12; d < reach; d += 28) {
      canvas.drawLine(Offset(c * d, s * d), Offset(c * (d + 14), s * (d + 14)), _sight);
    }
  }

  static double _smoothstep(double t) {
    final p = t.clamp(0.0, 1.0);
    return p * p * (3 - 2 * p);
  }
}

/// Pops the attack's name up at the boss, so players learn what is coming.
void _announce(Boss boss, CosmoStrikeGame game, String name, {double? y}) {
  // Above the hull, or below it when the boss is close to the top (the popup
  // rises while it shows).
  final reach = boss.size.y * 0.5;
  final above = boss.position.y - reach - 8;
  game.pools.scorePopup(
    Vector2(boss.position.x,
        y ?? (above > 64 ? above : boss.position.y + reach + 30)),
    name,
    color: CosmoPalette.pink,
    scale: 1.4,
    duration: 1.1,
  );
}

/// Seconds the boss takes to line up before its cannons come out.
const double _lineUp = 0.65;

/// The rows of a multi-beam attack are fixed on the screen, so the boss lines
/// up with their middle first: the cannons then come out of its top and bottom
/// alike (owner, Dec 2026: "it was like shuffled").
void _lineUpForLasers(Boss boss, CosmoStrikeGame game, double elapsed) {
  final from = boss.capturedAim.y;
  final middle = (game.playfieldTop + game.playfieldBottom) / 2;
  boss.position.y = from + (middle - from) * _smooth(elapsed / _lineUp);
  boss.rumble = 0.6 * _smooth((elapsed - _lineUp) / 0.8);
}

/// Sends a cannon to every captured row and marks the rows it will burn.
void _aimLasers(
    Boss boss, CosmoStrikeGame game, double windup, double duration) {
  boss.capturedAim.setValues(boss.position.x, boss.position.y);
  final x = boss.muzzle.x;
  for (final p in boss.capturedPoints) {
    game.add(LaserEmitter(
      boss: boss,
      target: Vector2(x, p.y),
      windup: windup,
      duration: duration,
      drone: true,
      outAt: _lineUp * 0.8,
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
    _announce(boss, game, 'LASER'.tr);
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
    _announce(boss, game, 'RAM'.tr);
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

/// Rotating spiral barrage (sustained): [arms] turn like a sprinkler and only
/// spray the player's side. Follow the turn and slip between two arms.
class SpiralBarrageAttack extends BossAttack {
  const SpiralBarrageAttack({this.arms = 3, this.duration = 1.6});

  final int arms;
  final double duration;
  static const double _emitInterval = 0.08;

  /// Slow enough that each arm can be seen as a curve.
  static const double _spin = 0.17;

  @override
  double get telegraphSeconds => 1.0;

  @override
  bool get sustained => true;

  @override
  void telegraph(Boss boss, CosmoStrikeGame game) {
    _announce(boss, game, 'SPIRAL'.tr);
    game.add(VolleyMarker(
        at: boss.muzzle, cue: VolleyCue.spiral, life: telegraphSeconds));
  }

  @override
  void execute(Boss boss, CosmoStrikeGame game) {
    boss.scratchCount = 0;
    boss.scratchAngle = game.rng.nextDouble() * math.pi * 2;
  }

  @override
  bool updateExecution(Boss boss, CosmoStrikeGame game, double dt) {
    final due = (boss.execClock / _emitInterval).floor() + 1;
    while (boss.scratchCount < due && boss.execClock < duration) {
      for (var a = 0; a < arms; a++) {
        final angle = boss.scratchAngle + a * (2 * math.pi / arms);
        if (math.cos(angle) > -math.cos(_front)) continue;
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
  double get telegraphSeconds => 1.7;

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
    _announce(boss, game, 'TWIN LASERS'.tr, y: top + 24);
    _aimLasers(boss, game, telegraphSeconds, duration);
    game.add(SafeGapMarker(
      centerY: top + span * 0.5,
      bandHeight: span * 0.5 - 70,
      life: telegraphSeconds + duration,
    ));
  }

  @override
  void updateTelegraph(Boss boss, CosmoStrikeGame game, double elapsed) =>
      _lineUpForLasers(boss, game, elapsed);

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
  double get telegraphSeconds => 1.8;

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
    _announce(boss, game, 'LASER GRID'.tr, y: top + 24);
    _aimLasers(boss, game, telegraphSeconds, duration);
    game.add(SafeGapMarker(
      centerY: top + (safe + 0.5) * laneH,
      bandHeight: laneH * 0.8,
      life: telegraphSeconds + duration,
    ));
  }

  @override
  void updateTelegraph(Boss boss, CosmoStrikeGame game, double elapsed) =>
      _lineUpForLasers(boss, game, elapsed);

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

/// Bomb run (sustained): a bomber crosses above the field and lets one go
/// over every marked line; the next one covers the gaps. Shoot it down and
/// the rest never falls.
class ShardRainAttack extends BossAttack {
  const ShardRainAttack({this.columns = 5, this.waves = 2});

  final int columns;
  final int waves;
  static const double _waveGap = 1.3;

  /// The first bomber is on its way during the windup.
  @override
  double get telegraphSeconds => 1.1;

  @override
  bool get sustained => true;

  List<double> _xs(Boss boss, CosmoStrikeGame game, int wave) {
    final step = game.size.x * 0.64 / columns;
    return [
      for (var i = columns - 1; i >= 0; i--)
        game.size.x * 0.05 +
            (i + (wave.isEven ? 0.25 : 0.75)) * step +
            boss.scratchAngle,
    ];
  }

  void _send(Boss boss, CosmoStrikeGame game, int wave) => game.add(ShardBomber(
        drops: _xs(boss, game, wave),
        spawn: Vector2(game.size.x + 40, game.playfieldTop + 24),
      ));

  @override
  void telegraph(Boss boss, CosmoStrikeGame game) {
    boss.scratchCount = 1;
    boss.scratchAngle = (game.rng.nextDouble() - 0.5) * 30;
    _announce(boss, game, 'BOMB RUN'.tr);
    _send(boss, game, 0);
  }

  @override
  void execute(Boss boss, CosmoStrikeGame game) {}

  @override
  bool updateExecution(Boss boss, CosmoStrikeGame game, double dt) {
    while (boss.scratchCount < waves &&
        boss.execClock >= boss.scratchCount * _waveGap - 0.4) {
      _send(boss, game, boss.scratchCount);
      boss.scratchCount++;
    }
    return boss.scratchCount < waves;
  }
}

/// The bomber of [ShardRainAttack].
class ShardBomber extends EnemyShip {
  ShardBomber({required List<double> drops, required super.spawn})
      : _drops = [...drops],
        super(
          type: EnemyType.chevron, // carries no gun
          pattern: EnemyPattern.straight,
          hpScale: 3,
          speedScale: _speed / 150,
        );

  @override
  String get asset => GameAssets.shardBomber;

  static const double _speed = 330;
  static const double _fallSpeed = 300;

  /// Still to fall, the nearest first.
  final List<double> _drops;
  final List<DropLineMarker> _lines = [];
  late final Sprite _art =
      Sprite(Flame.images.fromCache(GameAssets.shardBomber));

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    for (final x in _drops) {
      final line = DropLineMarker(column: x, life: (position.x - x) / _speed + 0.25);
      _lines.add(line);
      game.add(line);
    }
  }

  /// The attack is over: fly on without bombing.
  void disarm() {
    _drops.clear();
    for (final l in _lines) {
      l.removeFromParent();
    }
  }

  @override
  void takeDamage(int dmg) {
    super.takeDamage(dmg);
    if (hp <= 0) disarm();
  }

  @override
  void update(double dt) {
    super.update(dt);
    while (_drops.isNotEmpty && position.x <= _drops.first) {
      GameAudio.mortar();
      game.pools.enemyBullet(
        spawn: Vector2(_drops.removeAt(0), position.y + 16),
        velocity: Vector2(0, _fallSpeed),
        damage: 0.3,
        fromBoss: true,
      );
    }
  }

  @override
  void render(Canvas canvas) => _art.renderDots(canvas, size);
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
  void telegraph(Boss boss, CosmoStrikeGame game) {
    _announce(boss, game, 'ECHO'.tr);
    game.add(VolleyMarker(
        at: boss.muzzle, cue: VolleyCue.echo, life: telegraphSeconds));
  }

  @override
  void execute(Boss boss, CosmoStrikeGame game) => boss.scratchCount = 0;

  @override
  bool updateExecution(Boss boss, CosmoStrikeGame game, double dt) {
    while (boss.scratchCount < rings &&
        boss.execClock >= boss.scratchCount * _ringGap) {
      for (final a in _frontArc(math.pi * 2 / count * 0.65,
          shifted: boss.scratchCount.isOdd)) {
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
