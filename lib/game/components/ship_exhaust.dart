import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart';

import '../../models/premium_cosmetics.dart';
import '../cosmo_strike_game.dart';
import '../exhaust_art.dart';
import '../lcd/lcd_screen.dart';

/// The equipped exhaust behind the player's ship, drawn dot by dot from
/// [ExhaustArt]. The trail bends with the ship's climbs and dives. No objects
/// or images per frame.
class ShipExhaust extends Component with HasGameReference<CosmoStrikeGame> {
  ShipExhaust(this.type) : super(priority: 9); // just under the ship (10)

  final ExhaustType type;

  /// From the ship's middle to its nozzles, in dots.
  static const int _nozzle = -8;

  /// The ship's recent heights, newest at [_head], one per [_step].
  static const double _step = 1 / 60;
  final List<double> _heights = List.filled(32, 0);
  int _head = 0;
  double _since = 0;
  double _time = 0;
  double _power = 0;

  final List<Paint> _inks = [
    for (final v in const [255, 150, 84])
      Paint()
        ..isAntiAlias = false
        ..color = Color.fromARGB(255, v, v, v),
  ];

  @override
  void update(double dt) {
    _time += dt;
    final on = game.phase == GamePhase.playing && !game.player.down;
    _power = (_power + (on ? dt : -dt) / .25).clamp(0.0, 1.0);
    if (_power == 0 && on == false) {
      _heights.fillRange(0, _heights.length, game.player.position.y);
    }
    _since += dt;
    while (_since >= _step) {
      _since -= _step;
      _head = (_head + 1) % _heights.length;
      _heights[_head] = game.player.position.y;
    }
  }

  @override
  void render(Canvas canvas) {
    if (_power <= 0) return;
    const dot = LcdScreen.cell;
    final ship = game.player.position;
    final x0 = (ship.x / dot).round() + _nozzle;
    ExhaustArt.paint(
      type,
      _time,
      (x, y, w, h, ink) => canvas.drawRect(
          Rect.fromLTWH((x0 + x) * dot, y * dot, w * dot, h * dot),
          _inks[ink.index]),
      sway: (back) {
        final i = math.min(_heights.length - 1, (back * 1.3).round());
        return _heights[(_head - i) % _heights.length] / dot;
      },
      power: _power,
    );
  }
}
