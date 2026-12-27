import 'dart:io';
import 'dart:math' as math;

import 'package:cosmo_strike_flutter_app/game/cosmo_strike_game.dart';
import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';

/// A beginner: weaves slowly up and down with auto-fire on and never dodges.
/// Plays one level with the real rules and says how it ended.
Future<({bool cleared, double seconds, int shipsLeft})> flyAsBeginner(
    {required int level, required int seed, required bool ease}) async {
  final game = CosmoStrikeGame(startLevel: level, seed: seed, allowRevive: false, easeLevels: ease);
  game.onGameResize(Vector2(890, 400));
  // ignore: invalid_use_of_internal_member
  await game.load();
  // ignore: invalid_use_of_internal_member
  game.mount();
  game.update(0);
  await game.ready();
  const dt = 1 / 60;
  var t = 0.0;
  while (game.phase != GamePhase.levelClear && game.phase != GamePhase.gameOver && t < 300) {
    game.setMoveDirection(Vector2(0, math.sin(t * 1.1 + seed) * .15));
    game.update(dt);
    t += dt;
    if ((t * 60).round() % 120 == 0) await Future<void>.delayed(Duration.zero);
  }
  return (cleared: game.phase == GamePhase.levelClear, seconds: t, shipsLeft: game.livesNotifier.value);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final before = Platform.environment['BEGINNER_BEFORE'] != null;

  // How many of 6 blind flights must clear the level, so a later change can't
  // quietly make the start hard again. Past level 3 the player has to dodge.
  const wanted = {1: 6, 2: 5, 3: 3};

  for (final level in [1, 2, 3, 4, 5, 6, 7, 8]) {
    testWidgets('a beginner on level $level', (tester) async {
      await tester.runAsync(() async {
        var clears = 0;
        final ships = <int>[], times = <int>[];
        for (var seed = 1; seed <= 6; seed++) {
          final r = await flyAsBeginner(level: level, seed: seed, ease: !before);
          if (r.cleared) clears++;
          ships.add(r.shipsLeft);
          times.add(r.seconds.round());
        }
        // ignore: avoid_print
        print('L$level cleared $clears/6, ships left $ships, seconds $times');
        if (!before) expect(clears, greaterThanOrEqualTo(wanted[level] ?? 0));
      });
    });
  }
}
