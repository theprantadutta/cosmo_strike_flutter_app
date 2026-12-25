import 'package:cosmo_strike_flutter_app/game/components/boss.dart';
import 'package:cosmo_strike_flutter_app/game/components/bosses/boss_attacks.dart';
import 'package:cosmo_strike_flutter_app/game/components/telegraph.dart';
import 'package:cosmo_strike_flutter_app/game/cosmo_strike_game.dart';
import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';

/// Flies whole boss fights through the real game and measures how the hull
/// moves. A jump shows up as a big change of speed between two frames.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<(CosmoStrikeGame, Boss)> startFight(int level, int seed) async {
    final game = CosmoStrikeGame(
      startLevel: level,
      seed: seed,
      autopilot: true,
      autoFire: false,
    );
    game.onGameResize(Vector2(890, 400));
    // ignore: invalid_use_of_internal_member
    await game.load();
    // ignore: invalid_use_of_internal_member
    game.mount();
    game.update(0);
    game.spawnBoss();
    game.update(0);
    await game.ready();
    return (game, game.children.whereType<Boss>().single);
  }

  // One level per boss type, early and late.
  for (final level in [1, 3, 6, 8, 9, 10, 11, 12]) {
    testWidgets('level $level boss never jumps', (tester) async {
      await tester.runAsync(() async {
        for (final seed in [1, 2, 3]) {
          final (game, boss) = await startFight(level, seed);
          const dt = 1 / 60;
          var last = boss.position.clone();
          var lastAge = boss.age;
          var lastV = Vector2(-120, 0);
          var lastAnchored = false;
          var worst = 0.0, worstAt = 0.0, t = 0.0, sinceHit = 0.0;
          while (boss.isMounted && t < 70) {
            game.update(dt);
            t += dt;
            sinceHit += dt;
            if (sinceHit > 0.5) {
              sinceHit = 0;
              for (final pod in boss.pods.toList()) {
                pod.takeDamage(4);
              }
              boss.takeDamage((boss.maxHp * 0.01).ceil());
              if (!boss.isMounted || boss.isRemoving) break;
            }
            // The boss's own clock: hit-stops slow it down on purpose.
            final step = boss.age - lastAge;
            if (step <= 0) continue;
            lastAge = boss.age;
            final v = (boss.position - last) / step;
            // Beams and aim lines are drawn from where the hull stood.
            final anchored = game.children.any((c) =>
                !c.isRemoving && (c is BossBeam || c is AimLineMarker));
            if (anchored && lastAnchored) {
              expect(v.length, lessThan(15),
                  reason: 'level $level moved while firing at $t');
            }
            lastAnchored = anchored;
            final change = (v - lastV).length;
            if (change > worst) {
              worst = change;
              worstAt = t;
            }
            last = boss.position.clone();
            lastV = v;
          }
          printOnFailure('level $level seed $seed: worst $worst at $worstAt');
          expect(worst, lessThan(130), reason: 'level $level seed $seed at ${worstAt.toStringAsFixed(2)}s');
        }
      });
    });
  }
}
