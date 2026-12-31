import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart';

import '../cosmo_palette.dart';
import '../cosmo_strike_game.dart';

const Color _warnColor = CosmoPalette.pink;

double _pulse(double age, {double hz = 7}) =>
    0.35 + 0.45 * (0.5 + 0.5 * math.sin(age * hz));

/// Warnings fade in and out at their ends instead of blinking on.
double _edge(double age, double life) =>
    math.min(1, age / 0.12) * ((life - age) / 0.12).clamp(0.0, 1.0);

/// Pulsing chevrons at a screen edge: "something is about to enter from
/// here" (rear ambushes, scripted callouts). One-shot, self-removing.
class EdgeWarningMarker extends PositionComponent
    with HasGameReference<CosmoStrikeGame> {
  EdgeWarningMarker({
    required this.fromLeft,
    required double y,
    this.life = 1.2,
  })  : _y = y,
        super(priority: 55);

  final bool fromLeft;
  final double life;
  final double _y;
  double _age = 0;
  final Paint _paint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 3
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  @override
  void update(double dt) {
    _age += dt;
    if (_age >= life) removeFromParent();
  }

  @override
  void render(Canvas canvas) {
    final x = fromLeft ? 16.0 : game.size.x - 16.0;
    final dir = fromLeft ? 1.0 : -1.0;
    final paint = _paint..color = _warnColor.withValues(alpha: _pulse(_age) * _edge(_age, life));
    // Two chevrons pointing into the field.
    for (var k = 0; k < 2; k++) {
      final cx = x + dir * k * 14;
      canvas.drawPath(
        Path()
          ..moveTo(cx, _y - 14)
          ..lineTo(cx + dir * 12, _y)
          ..lineTo(cx, _y + 14),
        paint,
      );
    }
  }
}

/// A row that is about to burn (lasers, rams). Its rails close in and are
/// exactly around the danger at [armedAt]; arrows run the way the attack
/// will come.
class RowBandMarker extends PositionComponent
    with HasGameReference<CosmoStrikeGame> {
  RowBandMarker({
    required this.centerY,
    this.bandHeight = 46,
    this.life = 1.2,
    this.fromX,
    double? armedAt,
  })  : armedAt = armedAt ?? life,
        super(priority: 4);

  final double centerY;
  final double bandHeight;
  final double life;

  /// Right end of the row; null = the screen edge.
  final double? fromX;
  final double armedAt;
  double _age = 0;
  final Paint _fill = Paint();
  final Paint _rail = Paint()..strokeWidth = 2;
  final Paint _arrow = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 3
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  @override
  void update(double dt) {
    _age += dt * game.enemyTimeScale;
    if (_age >= life) removeFromParent();
  }

  @override
  void render(Canvas canvas) {
    final p = (_age / armedAt).clamp(0.0, 1.0);
    final a = _edge(_age, life);
    final right = fromX ?? game.size.x;
    final open = 1 - p;
    final half = bandHeight / 2 * (1 + 0.7 * open * open);
    _fill.color = _warnColor.withValues(alpha: a * (0.06 + 0.16 * p * p));
    canvas.drawRect(
        Rect.fromLTRB(0, centerY - half, right, centerY + half), _fill);
    _rail.color = _warnColor.withValues(alpha: a * (0.35 + 0.6 * p));
    for (final y in [centerY - half, centerY + half]) {
      canvas.drawLine(Offset(0, y), Offset(right, y), _rail);
    }
    const gap = 96.0;
    final size = math.min(14.0, bandHeight * 0.24);
    // Distance run so far: the arrows speed up towards the attack.
    final run = 120 * _age + 170 * _age * _age / armedAt;
    for (var x = right - run % gap; x > 0; x -= gap) {
      final fade = ((right - x) / 60).clamp(0.0, 1.0);
      _arrow.color = _warnColor.withValues(alpha: a * fade * (0.3 + 0.5 * p));
      canvas.drawPath(
        Path()
          ..moveTo(x + size * 0.7, centerY - size)
          ..lineTo(x, centerY)
          ..lineTo(x + size * 0.7, centerY + size),
        _arrow,
      );
    }
  }
}

/// Dashed aim ray frozen at telegraph start — the exact trajectory the
/// attack will take, shown for the whole windup.
class AimLineMarker extends PositionComponent
    with HasGameReference<CosmoStrikeGame> {
  AimLineMarker({
    required Vector2 origin,
    required Vector2 direction,
    this.life = 1.0,
    this.length = 900,
  })  : _origin = origin.clone(),
        _dir = direction.normalized(),
        super(priority: 55);

  final double life;
  final double length;
  final Vector2 _origin;
  final Vector2 _dir;
  double _age = 0;

  @override
  void update(double dt) {
    _age += dt;
    if (_age >= life) removeFromParent();
  }

  @override
  void render(Canvas canvas) {
    final paint = Paint()
      ..color = _warnColor.withValues(alpha: _pulse(_age) * _edge(_age, life))
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    const dash = 16.0;
    const gapLen = 10.0;
    var d = 0.0;
    while (d < length) {
      final a = _origin + _dir * d;
      final b = _origin + _dir * math.min(d + dash, length);
      canvas.drawLine(Offset(a.x, a.y), Offset(b.x, b.y), paint);
      d += dash + gapLen;
    }
  }
}

/// "Be HERE": a gate at the ship's end of the field, exactly as high as the
/// safe gap, with arrows from the ship to it while the ship is outside.
class SafeGapMarker extends PositionComponent
    with HasGameReference<CosmoStrikeGame> {
  SafeGapMarker({
    required this.centerY,
    this.bandHeight = 110,
    this.life = 1.4,
    this.delay = 0,
  }) : super(priority: 55);

  final double centerY;
  final double bandHeight;
  final double life;

  /// Waits this long before it shows (the gap of a second wall).
  final double delay;
  late double _age = -delay;
  final Paint _paint = Paint()
    ..color = CosmoPalette.mint
    ..strokeWidth = 4;

  @override
  void update(double dt) {
    _age += dt * game.enemyTimeScale;
    if (_age >= life) removeFromParent();
  }

  @override
  void render(Canvas canvas) {
    if (_age < 0) return;
    // Opens from the middle, like a door.
    final half = bandHeight / 2 * math.min(1, _age / 0.18);
    final top = centerY - half, bottom = centerY + half;
    final right = math.min(game.size.x * 0.44, game.player.position.x + 190);
    final step = (_age * 8).floor() % 6;
    for (final (y, inward) in [(top, 1.0), (bottom, -1.0)]) {
      for (var x = -24.0 + step * 4; x < right - 12; x += 24) {
        canvas.drawLine(Offset(x, y), Offset(x + 14, y), _paint);
      }
      // The gate posts, closing brackets like every good thing wears.
      canvas.drawLine(Offset(right - 16, y), Offset(right, y), _paint);
      canvas.drawLine(Offset(right, y - 2 * inward), Offset(right, y + 14 * inward), _paint);
    }
    final ship = game.player.position;
    if (ship.y > top + 8 && ship.y < bottom - 8) return;
    final down = ship.y < centerY ? 1.0 : -1.0;
    for (var i = 0; i < 2; i++) {
      final y = ship.y + down * (30 + i * 14 + (step.isEven ? 4 : 0));
      if ((centerY - y) * down < -half) continue;
      canvas.drawLine(Offset(ship.x - 10, y - 8 * down), Offset(ship.x, y), _paint);
      canvas.drawLine(Offset(ship.x + 10, y - 8 * down), Offset(ship.x, y), _paint);
    }
  }
}

/// Where a shell will burst. The ring is exactly as big as the blast; the
/// inner one closes until it goes off.
class BlastMarker extends PositionComponent
    with HasGameReference<CosmoStrikeGame> {
  BlastMarker({required Vector2 at, required this.radius, this.life = 1.1})
      : super(position: at, anchor: Anchor.center, priority: 4);

  final double radius;
  final double life;
  double _age = 0;
  final Paint _paint = Paint()
    ..color = _warnColor
    ..style = PaintingStyle.stroke
    ..strokeWidth = 4;

  @override
  void update(double dt) {
    _age += dt * game.enemyTimeScale;
    if (_age >= life) removeFromParent();
  }

  @override
  void render(Canvas canvas) {
    final p = (_age / life).clamp(0.0, 1.0);
    final r = radius * math.min(1, _age / 0.15);
    final ring = Rect.fromCircle(center: Offset.zero, radius: r);
    final turn = (_age * 6).floor() * 0.13;
    for (var i = 0; i < 8; i++) {
      canvas.drawArc(ring, turn + i * math.pi / 4, 0.5, false, _paint);
    }
    canvas.drawCircle(Offset.zero, r * (1 - p) + 4, _paint);
  }
}

/// The path of a falling bomb, from the bomber's height to the ground.
class DropLineMarker extends PositionComponent
    with HasGameReference<CosmoStrikeGame> {
  DropLineMarker({required this.column, required this.life, this.delay = 0})
      : super(priority: 4);

  final double column;
  final double life;
  final double delay;
  late double _age = -delay;
  final Paint _paint = Paint()
    ..color = _warnColor
    ..strokeWidth = 4;

  @override
  void update(double dt) {
    _age += dt * game.enemyTimeScale;
    if (_age >= life) removeFromParent();
  }

  @override
  void render(Canvas canvas) {
    if (_age < 0) return;
    final top = game.playfieldTop + 40, bottom = game.playfieldBottom - 6;
    final x = column;
    final reach = top + (bottom - top) * math.min(1, _age / 0.2);
    for (var y = top + (_age * 10).floor() % 6 * 4.0; y < reach; y += 24) {
      canvas.drawLine(Offset(x, y), Offset(x, math.min(y + 9, reach)), _paint);
    }
    // An arrowhead on the ground.
    if (reach < bottom) return;
    canvas.drawLine(Offset(x - 10, bottom - 12), Offset(x, bottom), _paint);
    canvas.drawLine(Offset(x + 10, bottom - 12), Offset(x, bottom), _paint);
  }
}

/// Every path of a scatter shot before it is fired: dots run down each lane,
/// the outer two are drawn solid. Sit between two lanes, or outside.
class LaneFanMarker extends PositionComponent
    with HasGameReference<CosmoStrikeGame> {
  LaneFanMarker({
    required Vector2 origin,
    required this.angles,
    this.life = 1,
  })  : _origin = origin.clone(),
        super(priority: 4);

  final Vector2 _origin;
  final List<double> angles;
  final double life;
  double _age = 0;
  final Paint _paint = Paint()
    ..color = _warnColor
    ..strokeWidth = 4;

  @override
  void update(double dt) {
    _age += dt * game.enemyTimeScale;
    if (_age >= life) removeFromParent();
  }

  @override
  void render(Canvas canvas) {
    final reach = game.size.x * math.min(1, _age / 0.35);
    final run = (_age * 12).floor() % 6 * 6.0;
    for (final (i, a) in angles.indexed) {
      final edge = i == 0 || i == angles.length - 1;
      final c = math.cos(a), s = math.sin(a);
      for (var d = 24 + run; d < reach; d += 36) {
        final len = edge ? 18.0 : 4.0;
        canvas.drawLine(Offset(_origin.x + c * d, _origin.y + s * d),
            Offset(_origin.x + c * (d + len), _origin.y + s * (d + len)), _paint);
      }
    }
  }
}

/// What kind of volley is building up at the boss's mouth.
enum VolleyCue {
  /// One wave runs out: one ring.
  pulse,

  /// Two waves: a second ring follows through the gaps.
  echo,

  /// Turning arms: a spiral.
  spiral,
}

/// Shows the shape of the next volley in front of the boss's mouth.
class VolleyMarker extends PositionComponent
    with HasGameReference<CosmoStrikeGame> {
  VolleyMarker({required Vector2 at, required this.cue, this.life = 1})
      : super(position: at, priority: 14);

  final VolleyCue cue;
  final double life;
  double _age = 0;
  final Paint _paint = Paint()
    ..color = _warnColor
    ..style = PaintingStyle.stroke
    ..strokeWidth = 4;

  @override
  void update(double dt) {
    _age += dt * game.enemyTimeScale;
    if (_age >= life) removeFromParent();
  }

  void _arc(Canvas canvas, double r) {
    if (r < 10) return;
    canvas.drawArc(Rect.fromCircle(center: Offset.zero, radius: r),
        math.pi - 1.1, 2.2, false, _paint);
  }

  @override
  void render(Canvas canvas) {
    if (cue == VolleyCue.spiral) {
      final grow = math.min(1, _age / 0.5);
      for (var arm = 0; arm < 3; arm++) {
        for (var r = 22.0; r < 22 + 78 * grow; r += 10) {
          final a = arm * math.pi * 2 / 3 + _age * 4 - r * 0.018;
          if (math.cos(a) > 0.2) continue;
          canvas.drawRect(
              Rect.fromCenter(
                  center: Offset(math.cos(a) * r, math.sin(a) * r),
                  width: 7,
                  height: 7),
              _paint);
        }
      }
      return;
    }
    // Waves run out in steps, three times during the windup.
    final p = (_age * 3 / life) % 1.0;
    final r = 20 + (p * 6).floor() * 16.0;
    _arc(canvas, r);
    if (cue == VolleyCue.echo) _arc(canvas, r - 22);
  }
}

/// The open door in a dense volley: two solid rails from the boss to the
/// ship's end, arrows running down the middle.
class DoorMarker extends PositionComponent
    with HasGameReference<CosmoStrikeGame> {
  DoorMarker({
    required Vector2 origin,
    required this.heading,
    required this.halfAngle,
    this.life = 1.4,
  })  : _origin = origin.clone(),
        super(priority: 4);

  final Vector2 _origin;
  final double heading;
  final double halfAngle;
  final double life;
  double _age = 0;
  final Paint _paint = Paint()
    ..color = CosmoPalette.mint
    ..strokeWidth = 4;

  @override
  void update(double dt) {
    _age += dt * game.enemyTimeScale;
    if (_age >= life) removeFromParent();
  }

  Offset _at(double a, double d) =>
      Offset(_origin.x + math.cos(a) * d, _origin.y + math.sin(a) * d);

  @override
  void render(Canvas canvas) {
    final reach = game.size.x * math.min(1, _age / 0.3);
    for (final a in [heading - halfAngle, heading + halfAngle]) {
      for (var d = 60.0; d < reach; d += 26) {
        canvas.drawLine(_at(a, d), _at(a, d + 16), _paint);
      }
    }
    for (var d = 110.0 + (_age * 10).floor() % 8 * 12; d < reach; d += 96) {
      final tip = _at(heading, d);
      final back = halfAngle * 0.28;
      canvas.drawLine(_at(heading - back, d - 14), tip, _paint);
      canvas.drawLine(_at(heading + back, d - 14), tip, _paint);
    }
  }
}

/// The way shots will take that bounce between ceiling and ground.
class BouncePathMarker extends PositionComponent
    with HasGameReference<CosmoStrikeGame> {
  BouncePathMarker({
    required Vector2 origin,
    required this.angles,
    this.life = 1,
  })  : _origin = origin.clone(),
        super(priority: 4);

  final Vector2 _origin;
  final List<double> angles;
  final double life;
  double _age = 0;
  final Paint _paint = Paint()
    ..color = _warnColor
    ..strokeWidth = 4;

  @override
  void update(double dt) {
    _age += dt * game.enemyTimeScale;
    if (_age >= life) removeFromParent();
  }

  @override
  void render(Canvas canvas) {
    final top = game.playfieldTop + 10, bottom = game.playfieldBottom - 10;
    final span = math.max(1.0, bottom - top);
    final reach = game.size.x * 1.4 * math.min(1, _age / 0.45);
    final run = (_age * 12).floor() % 6 * 6.0;
    // Folds the straight line back into the field.
    double fold(double y) {
      final d = (y - top) % (2 * span);
      return top + (d <= span ? d : 2 * span - d);
    }

    for (final a in angles) {
      final c = math.cos(a), s = math.sin(a);
      for (var d = 24 + run; d < reach; d += 36) {
        final x = _origin.x + c * d;
        if (x < 0) break;
        canvas.drawRect(
            Rect.fromCenter(
                center: Offset(x, fold(_origin.y + s * d)), width: 8, height: 8),
            _paint);
      }
    }
  }
}
