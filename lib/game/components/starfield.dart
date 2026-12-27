import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart';

import '../cosmo_strike_game.dart';
import '../lcd/lcd_screen.dart';

/// A quiet LCD sky: single dots and a few four-point stars drifting left at
/// three speeds. One [Canvas.drawRect] each, no images.
class Starfield extends PositionComponent
    with HasGameReference<CosmoStrikeGame> {
  Starfield() : super(priority: -100);

  static const List<double> _speeds = [8, 20, 40]; // far, mid, near (px/s)
  static const List<int> _counts = [26, 16, 7];
  static const double _dot = LcdScreen.cell;

  final List<double> _offsets = [0, 0, 0];

  /// Fixed places (0..1), the same in every run.
  final List<List<Offset>> _stars = () {
    final rng = math.Random(420);
    return [
      for (final n in _counts)
        [for (var i = 0; i < n; i++) Offset(rng.nextDouble(), rng.nextDouble())],
    ];
  }();

  final Paint _paint = Paint()
    ..isAntiAlias = false
    ..color = const Color(0xFF545454);

  @override
  void update(double dt) {
    final w = game.size.x;
    if (w <= 0) return;
    for (var i = 0; i < 3; i++) {
      _offsets[i] = (_offsets[i] + _speeds[i] * dt) % w;
    }
  }

  @override
  void render(Canvas canvas) {
    final w = game.size.x, h = game.size.y;
    for (var layer = 0; layer < 3; layer++) {
      for (final s in _stars[layer]) {
        final x = ((s.dx * w - _offsets[layer]) % w) ~/ _dot * _dot;
        final y = (s.dy * h * 0.86) ~/ _dot * _dot;
        canvas.drawRect(Rect.fromLTWH(x, y, _dot, _dot), _paint);
        if (layer == 2) {
          canvas.drawRect(Rect.fromLTWH(x - _dot, y, _dot * 3, _dot), _paint);
          canvas.drawRect(Rect.fromLTWH(x, y - _dot, _dot, _dot * 3), _paint);
        }
      }
    }
  }
}
