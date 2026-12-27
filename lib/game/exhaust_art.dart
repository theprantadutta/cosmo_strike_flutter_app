import 'dart:math' as math;

import '../models/premium_cosmetics.dart';

/// Shades an exhaust can use, strongest first.
enum ExhaustInk { ink, dim, light }

/// Receives one block of an exhaust, in dots: [x] is behind the nozzle
/// (negative), [y] from the engine line.
typedef ExhaustDots = void Function(
    int x, int y, int width, int height, ExhaustInk ink);

/// Every exhaust as moving pixel shapes. On an LCD colour can't tell them
/// apart, so each has its own outline and movement. Pure function of time: the
/// game and the Armory draw exactly the same thing.
abstract final class ExhaustArt {
  /// The longest exhaust, in dots.
  static const int reach = 20;

  static const _echo = [
    '...######.....', '.##.......#...', '...#..........', '##......#.....', //
    '#............#', '##......#.....', '...#..........', '.##.......#...',
    '...######.....',
  ];

  /// [sway] bends the trail: the engine's height, in dots, when the piece now
  /// [back] dots behind it was made. [power] 0..1 grows it out and in.
  static void paint(ExhaustType type, double time, ExhaustDots out,
      {double Function(int back)? sway, double power = 1}) {
    void put(int x, int y, int w, int h, ExhaustInk ink) {
      if (-x > reach * power + .5) return;
      out(x, y + (sway?.call(-x).round() ?? 0), w, h, ink);
    }

    const ink = ExhaustInk.ink, dim = ExhaustInk.dim, light = ExhaustInk.light;
    // Shapes step like an old handset, not glide.
    final beat = (time * 14).floor();
    switch (type) {
      case ExhaustType.stock:
        return;
      case ExhaustType.ion:
        // One thin line that flickers in length.
        final n = 11 + const [0, 3, 1, 4, 2, 5][beat % 6];
        for (var i = 1; i <= n; i++) {
          put(-i, 0, 1, 1, i < 8 ? ink : i < 12 ? dim : light);
        }
      case ExhaustType.plasma:
        // A fat plume with a rolling edge.
        for (var i = 1; i <= 11; i++) {
          final r = i < 3 ? 1 : i < 8 ? 2 + (i + beat) % 3 ~/ 2 : 11 - i;
          for (var y = -r; y <= r; y++) {
            final edge = y.abs() == r;
            if (edge && (i + y + beat).isOdd) continue;
            put(-i, y, 1, 1, i < 5 && !edge ? ink : i < 9 ? dim : light);
          }
        }
      case ExhaustType.ember:
        // Loose sparks that fall away.
        for (var i = 0; i < 12; i++) {
          final f = (time * 1.3 + i * .383) % 1;
          final spread = (i * 7 % 11 - 5) / 5;
          final x = -1 - (f * 17).floor();
          final y = (spread * 4 * f + 5 * f * f).round();
          final big = f < .3 ? 2 : 1;
          put(x, y, big, big, f < .5 ? ink : f < .8 ? dim : light);
        }
      case ExhaustType.comet:
        // The longest: solid, tapering, breaking up at the end.
        for (var i = 1; i <= reach; i++) {
          final r = i < 7 ? 1 : 0;
          if (i > 13 && (i + beat) % 3 == 0) continue;
          put(-i, -r, 1, r * 2 + 1, i < 9 ? ink : i < 15 ? dim : light);
        }
      case ExhaustType.pulse:
        // Rings that grow as they leave.
        for (var k = 0; k < 3; k++) {
          final f = (time * .9 + k / 3) % 1;
          final x = -2 - (f * 15).floor(), r = 1 + (f * 3).floor();
          final shade = f < .45 ? ink : f < .8 ? dim : light;
          put(x, -r + 1, 1, r * 2 - 1, shade);
          put(x - r - 1, -r + 1, 1, r * 2 - 1, shade);
          put(x - r, -r, r, 1, shade);
          put(x - r, r, r, 1, shade);
        }
      case ExhaustType.quantum:
        // Copies of the ship left behind.
        for (var k = 0; k < 2; k++) {
          final f = (time * 1.6 + k / 2) % 1;
          final x0 = -14 - (f * 8).floor();
          for (var y = 0; y < _echo.length; y++) {
            for (var x = 0; x < 14; x++) {
              if (_echo[y][x] == '#' && x0 + x < -1) {
                put(x0 + x, y - 4, 1, 1, f < .45 ? dim : light);
              }
            }
          }
        }
      case ExhaustType.nova:
        // Two strands winding round each other.
        for (var i = 1; i <= 17; i++) {
          final y = (math.sin(i * .55 - time * 9) * 2.6).round();
          put(-i, y, 1, 1, i < 11 ? ink : dim);
          if (y != 0) put(-i, -y, 1, 1, i < 11 ? dim : light);
          if (i.isEven && y.abs() > 1) put(-i, 0, 1, 1, light);
        }
    }
  }
}
