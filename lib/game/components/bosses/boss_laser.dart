import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart';

import '../../cosmo_palette.dart';
import '../../cosmo_strike_game.dart';
import '../boss.dart';

double _smooth(double t) {
  final p = t.clamp(0.0, 1.0);
  return p * p * (3 - 2 * p);
}

const Color _hot = Color(0xFFFFF1FA);

/// Where a laser comes from. It gathers light for the whole windup, blooms
/// while the beam is on and goes dark after it. At the boss's own mouth it is
/// just the light; for any other row the boss sends out a small gun
/// ([drone]) that flies to its row on a tether first, so no beam ever starts
/// in empty space.
class LaserEmitter extends PositionComponent
    with HasGameReference<CosmoStrikeGame> {
  LaserEmitter({
    required this.boss,
    required Vector2 target,
    required this.windup,
    required this.duration,
    this.drone = false,
  })  : _target = target.clone(),
        super(position: drone ? boss.muzzle : target, priority: 13);

  final Boss boss;
  final double windup;
  final double duration;
  final bool drone;
  final Vector2 _target;

  static const double _flyOut = 0.55;
  static const double _flyHome = 0.35;
  static const int _sparks = 10;

  double _age = 0;
  double _home = 0;
  bool _dismissed = false;
  final Vector2 _from = Vector2.zero();

  final Paint _glow = Paint()
    ..shader = ui.Gradient.radial(Offset.zero, 1, [
      _hot,
      CosmoPalette.pink.withValues(alpha: 0.75),
      CosmoPalette.pink.withValues(alpha: 0),
    ], [0, 0.35, 1]);
  final Paint _line = Paint()..strokeCap = StrokeCap.round;
  static final Paint _body = Paint()..color = const Color(0xFF17171F);
  final Paint _rim = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2;
  static final Path _gun = Path()
    ..moveTo(-15, 0)
    ..lineTo(-3, -11)
    ..lineTo(13, -8)
    ..lineTo(8, 0)
    ..lineTo(13, 8)
    ..lineTo(-3, 11)
    ..close();

  /// The attack was cancelled: no more light, go home.
  void dismiss() => _dismissed = true;

  @override
  void update(double dt) {
    dt *= game.enemyTimeScale;
    _age += dt;
    if (_dismissed || _age >= windup + duration) {
      if (_home == 0) _from.setFrom(position);
      _home += dt;
      if (drone && boss.isMounted) {
        final t = _smooth(_home / _flyHome);
        position
          ..setFrom(boss.muzzle)
          ..sub(_from)
          ..scale(t)
          ..add(_from);
      }
      if (_home >= _flyHome) removeFromParent();
      return;
    }
    if (drone) {
      final t = _smooth(_age / _flyOut);
      final m = boss.muzzle;
      position.setValues(
          m.x + (_target.x - m.x) * t, m.y + (_target.y - m.y) * t);
    }
  }

  @override
  void render(Canvas canvas) {
    final leave = (1 - _home / _flyHome).clamp(0.0, 1.0);
    final firing = _home == 0 && _age >= windup;
    final charge = (_age / windup).clamp(0.0, 1.0);

    if (drone) {
      final m = boss.muzzle - position;
      _line
        ..strokeWidth = 1.5
        ..color = CosmoPalette.violet.withValues(alpha: 0.55 * leave);
      canvas.drawLine(Offset(m.x, m.y), Offset.zero, _line);
      final grow = math.min(1.0, _age / 0.25) * (0.3 + 0.7 * leave);
      canvas.save();
      canvas.scale(grow);
      canvas.drawPath(_gun, _body);
      canvas.drawPath(_gun, _rim..color = CosmoPalette.pink);
      canvas.restore();
    }

    // Light streams in from all around, faster and faster.
    if (!firing && _home == 0) {
      for (var i = 0; i < _sparks; i++) {
        final a = i * 2.399963; // golden angle: even, never a pattern
        final p = (_age * (0.9 + 0.9 * charge) + i / _sparks) % 1.0;
        final r = 46 * (1 - p * p) + 5;
        final len = 5 + 9 * p;
        final c = math.cos(a), s = math.sin(a);
        _line
          ..strokeWidth = 1.8
          ..color = Color.lerp(CosmoPalette.pink, _hot, p)!
              .withValues(alpha: 0.85 * p * charge);
        canvas.drawLine(Offset(-6 + c * r, s * r),
            Offset(-6 + c * (r + len), s * (r + len)), _line);
      }
    }

    // The light itself.
    final flicker = 1 + 0.08 * math.sin(_age * 55);
    final radius = firing
        ? 34 * flicker
        : (5 + 19 * charge * charge) * flicker * leave;
    canvas.save();
    canvas.translate(-6, 0);
    canvas.scale(radius);
    canvas.drawCircle(Offset.zero, 1, _glow);
    canvas.restore();
  }
}

/// A boss laser along one row. It shoots out of its emitter, swells, hums and
/// collapses to a thread. It hurts exactly while it is wide, at most once per
/// 0.45 s.
class BossBeam extends PositionComponent
    with HasGameReference<CosmoStrikeGame> {
  BossBeam({
    required this.rowY,
    required this.fromX,
    this.duration = 0.8,
  }) : super(priority: 12);

  final double rowY;
  final double fromX;
  final double duration;

  static const double _halfBand = 22;
  static const double _reachTime = 0.1;
  static const double _collapseTime = 0.18;

  double _age = 0;
  double _damageCd = 0;

  double get _headX => fromX * (1 - (_age / _reachTime).clamp(0.0, 1.0));

  // Drawn one unit tall and stretched to the beam's width.
  static final Paint _haze = Paint()
    ..shader = ui.Gradient.linear(const Offset(0, -1), const Offset(0, 1), [
      CosmoPalette.pink.withValues(alpha: 0),
      CosmoPalette.pink.withValues(alpha: 0.55),
      CosmoPalette.violet.withValues(alpha: 0.75),
      CosmoPalette.pink.withValues(alpha: 0.55),
      CosmoPalette.pink.withValues(alpha: 0),
    ], [0, 0.3, 0.5, 0.7, 1]);
  static final Paint _core = Paint()
    ..shader = ui.Gradient.linear(const Offset(0, -1), const Offset(0, 1), [
      CosmoPalette.pink,
      _hot,
      const Color(0xFFFFFFFF),
      _hot,
      CosmoPalette.pink,
    ], [0, 0.3, 0.5, 0.7, 1]);
  static final Paint _pulse = Paint()
    ..strokeCap = StrokeCap.round
    ..strokeWidth = 2;

  @override
  void update(double dt) {
    dt *= game.enemyTimeScale;
    _age += dt;
    if (_age >= duration) {
      removeFromParent();
      return;
    }
    if (_damageCd > 0) _damageCd -= dt;
    if (_age > duration - _collapseTime) return;
    final p = game.player;
    if (_damageCd <= 0 &&
        !p.down &&
        p.position.x < fromX &&
        p.position.x > _headX &&
        (p.position.y - rowY).abs() < _halfBand + p.size.y * 0.35) {
      _damageCd = 0.45;
      game.onPlayerHit(0.4);
    }
  }

  @override
  void render(Canvas canvas) {
    // Swells past its width for a blink, settles, ends as a thread.
    final open = _age < 0.16
        ? 1.25 * _smooth(_age / 0.1) - 0.25 * _smooth((_age - 0.08) / 0.08)
        : 1.0;
    final close = ((duration - _age) / _collapseTime).clamp(0.0, 1.0);
    final hum = 1 + 0.05 * math.sin(_age * 60);
    final w = open * close * close * hum;
    if (w <= 0.01) return;
    final x0 = _headX;

    void band(double half, Paint paint) {
      canvas.save();
      canvas.translate(0, rowY);
      canvas.scale(1, half);
      canvas.drawRect(Rect.fromLTRB(x0, -1, fromX, 1), paint);
      canvas.restore();
    }

    band(_halfBand * 1.15 * w, _haze);
    band(math.max(0.8, 8 * w), _core);

    // Energy runs along it, so it has a direction.
    _pulse.color = CosmoPalette.ink.withValues(alpha: 0.55 * close);
    for (var i = 0; i < 9; i++) {
      final side = i.isEven ? -1 : 1;
      final p = (_age * 2.6 + i * 0.37) % 1.0;
      final x = fromX * (1 - p);
      if (x < x0) continue;
      final y = rowY + side * (11 + 3 * math.sin(i * 2.1 + _age * 14)) * w;
      canvas.drawLine(
          Offset(x, y), Offset(math.min(fromX, x + 34), y), _pulse);
    }
  }
}
