import 'dart:math' as math;

import 'package:cosmo_strike_flutter_app/game/components/boss.dart';
import 'package:cosmo_strike_flutter_app/game/components/bosses/boss_attacks.dart';
import 'package:cosmo_strike_flutter_app/game/components/bullets.dart';
import 'package:cosmo_strike_flutter_app/game/components/enemy.dart';
import 'package:cosmo_strike_flutter_app/game/components/telegraph.dart';
import 'package:cosmo_strike_flutter_app/game/components/terrain.dart';
import 'package:cosmo_strike_flutter_app/game/cosmo_strike_game.dart';
import 'package:flame/components.dart';

/// Flies like a careful person: notices things [reaction] seconds late, moves
/// no faster than [speed], and always looks for a way out. Hits it takes are
/// hits nobody could have avoided.
class CarefulPilot {
  CarefulPilot(this.game, {this.reaction = 0.25, this.speed = 320, this.margin = 6});

  final CosmoStrikeGame game;
  final double reaction, speed, margin;

  static const double _cell = 8, _dt = 0.05;
  static const int _steps = 44;
  final Map<Object, (double, double)> _seen = {};
  double _clock = 0, _next = 0, _goal = -1;


  /// Seconds since [thing] appeared (or was fired again).
  double _known(Object thing, double x, double y) {
    final before = _seen[thing];
    if (before == null || (thing is EnemyBullet && x > before.$2 + 30)) {
      _seen[thing] = (_clock, x);
      return 0;
    }
    _seen[thing] = (before.$1, x);
    return _clock - before.$1;
  }

  void update(double dt) {
    _clock += dt;
    _next -= dt;
    final ship = game.player.position;
    if (_next <= 0) {
      _next = _dt;
      _goal = _plan(ship.x, ship.y);
    }
    // Leans on the stick early: the hull has momentum.
    final v = ((_goal - ship.y) * 11).clamp(-speed * 1.25, speed * 1.25);
    game.setMoveDirection(Vector2(0, v / 520));
  }

  double get goal => _goal;

  /// What it knew about shots close by (debugging).
  List<String> debugNear() => [
        for (final MapEntry(:key, :value) in _seen.entries)
          if (key is EnemyBullet && key.position.distanceTo(game.player.position) < 90)
            '${(_clock - value.$1).toStringAsFixed(2)}s'
      ];

  double _plan(double shipX, double shipY) {
    final top = game.playfieldTop + 22, bottom = game.playfieldBottom - 22;
    final n = ((bottom - top) / _cell).floor() + 1;
    final danger = List.generate(_steps + 1, (_) => List.filled(n, 0.0));
    void block(int t, double y, double half, double cost) {
      final a = ((y - half - top) / _cell).ceil().clamp(0, n);
      final b = ((y + half - top) / _cell).floor().clamp(-1, n - 1);
      for (var i = a; i <= b; i++) {
        danger[t][i] += cost;
      }
    }

    final slow = game.enemyTimeScale;
    void moving(double x, double y, num vx, num vy, double rx, double ry,
        {double? lane, bool bounces = false, double cost = 100}) {
      for (var t = 0; t <= _steps; t++) {
        final s = t * _dt * slow;
        if ((x + vx * s - shipX).abs() > rx + 12.5 + vx.abs() * _dt * 0.5 + 3) continue;
        double at = y + vy * s;
        if (lane != null && (lane - at) * vy <= 0) at = lane;
        if (bounces) {
          final lo = game.playfieldTop + 10, hi = game.playfieldBottom - 10;
          final d = (at - lo) % (2 * (hi - lo));
          at = lo + (d <= hi - lo ? d : 2 * (hi - lo) - d);
        }
        block(t, at, ry + 7 + margin, cost);
      }
    }

    for (final b in game.pools.enemyBullets) {
      if (!b.active) {
        _seen.remove(b);
        continue;
      }
      if (_known(b, b.position.x, b.position.y) < reaction || b.gravity != 0 || b.split > 0) continue;
      moving(b.position.x, b.position.y, b.velocity.x, b.velocity.y, b.size.x / 2, b.size.x / 2,
          lane: b.laneY, bounces: b.bounces);
    }
    for (final c in game.children) {
      if (c is EnemyShip) {
        if (_known(c, c.position.x, c.position.y) < reaction) continue;
        moving(c.position.x, c.position.y, -c.speed, 0, c.size.x * .37, c.size.y * .37, cost: 60);
      } else if (c is TerrainObstacle) {
        if (_known(c, 0, 0) < reaction) continue;
        moving(c.position.x, c.position.y, -game.terrainScrollSpeed, 0, c.size.x / 2, c.size.y / 2, cost: 60);
      } else if (c is RowBandMarker || c is BossBeam) {
        if (_known(c, 0, 0) < reaction) continue;
        final double y = c is RowBandMarker ? c.centerY : (c as BossBeam).rowY;
        final double half = (c is RowBandMarker ? c.bandHeight / 2 : 22) + 13;
        // A warned row is deadly from its shot until that has flown past.
        final age = _clock - _seen[c]!.$1;
        final from = c is RowBandMarker ? c.armedAt - age - 0.1 : 0.0;
        final to = c is RowBandMarker ? c.life - age + 1.2 : 9.0;
        for (var t = 0; t <= _steps; t++) {
          if (t * _dt >= from && t * _dt <= to) block(t, y, half, 100);
        }
      } else if (c is BlastMarker) {
        if (_known(c, 0, 0) < reaction) continue;
        final dx = (c.position.x - shipX).abs(), r = c.radius + 10 + margin;
        if (dx >= r) continue;
        final left = c.life - _clock + _seen[c]!.$1;
        for (var t = 0; t <= _steps; t++) {
          if ((t * _dt - left).abs() < 0.25) block(t, c.position.y, math.sqrt(r * r - dx * dx), 100);
        }
      } else if (c is DropLineMarker) {
        if (_known(c, 0, 0) < reaction) continue;
      } else if (c is Boss && c.position.x < game.size.x * 0.7) {
        moving(c.position.x, c.position.y, 0, 0, c.size.x * .32, c.size.x * .32);
      }
    }
    _seen.removeWhere((k, _) => k is Component && k is! EnemyBullet && !k.isMounted);

    // Cheapest way through, planned backwards from the horizon.
    final reach = (speed * 0.8 * _dt / _cell).round().clamp(1, 9);
    final mid = (n - 1) / 2;
    final plan = List<List<double>>.filled(_steps + 1, const []);
    var cost = [for (var i = 0; i < n; i++) danger[_steps][i] + (i - mid).abs() * 0.02];
    for (var t = _steps - 1; t >= 1; t--) {
      final next = cost;
      cost = [
        for (var i = 0; i < n; i++)
          danger[t][i] +
              (i - mid).abs() * 0.002 +
              [
                for (var j = math.max(0, i - reach); j <= math.min(n - 1, i + reach); j++)
                  next[j] + (j - i).abs() * 0.05
              ].reduce(math.min)
      ];
      plan[t] = cost;
    }
    // Follow the plan a fifth of a second ahead.
    var at = ((shipY - top) / _cell).round().clamp(0, n - 1);
    final here = at;
    for (var t = 1; t <= 4; t++) {
      final now = plan[t];
      var best = at;
      double price(int j) => now[j] + (j - at).abs() * 0.05;
      for (var j = math.max(0, at - reach); j <= math.min(n - 1, at + reach); j++) {
        if (price(j) < price(best)) best = j;
      }
      at = best;
    }
    return at == here ? shipY : top + at * _cell;
  }
}
