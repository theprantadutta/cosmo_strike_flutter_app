import 'package:cosmo_strike_flutter_app/game/components/boss.dart';
import 'package:cosmo_strike_flutter_app/game/components/fx.dart';
import 'package:cosmo_strike_flutter_app/game/cosmo_strike_game.dart';
import 'package:cosmo_strike_flutter_app/game/tuning.dart';
import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';

/// Hits, lost ships and the way a new ship arrives.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const dt = 1 / 60;

  // New components mount between frames, as in the real app.
  Future<void> step(CosmoStrikeGame game, double dt) async {
    game.update(dt);
    await Future<void>.delayed(Duration.zero);
    game.update(0);
  }

  Future<CosmoStrikeGame> start({bool revive = true}) async {
    final game =
        CosmoStrikeGame(startLevel: 1, seed: 1, autoFire: false, allowRevive: revive);
    game.onGameResize(Vector2(890, 400));
    // ignore: invalid_use_of_internal_member
    await game.load();
    // ignore: invalid_use_of_internal_member
    game.mount();
    game.update(0);
    await game.ready();
    // Level intro, then until the arrival protection is over.
    for (var t = 0.0; t < 3.5; t += dt) {
      await step(game, dt);
    }
    expect(game.phase, GamePhase.playing);
    expect(game.player.isInvulnerable, isFalse);
    return game;
  }

  void kill(CosmoStrikeGame game) {
    game.player.health = 0.1;
    game.onPlayerHit(0.34);
  }

  testWidgets('a hit marks the ship and the screen', (tester) async {
    await tester.runAsync(() async {
      final game = await start();
      final pulses = game.hitPulseNotifier.value;
      game.onPlayerHit(0.34);
      await step(game, 0);
      expect(game.hitPulseNotifier.value, pulses + 1);
      expect(game.children.whereType<ShockRing>(), isNotEmpty);
      expect(game.player.down, isFalse);
      expect(game.livesNotifier.value, greaterThan(1));
    });
  });

  testWidgets('a lost ship is gone, then the next one flies in', (tester) async {
    await tester.runAsync(() async {
      final game = await start();
      final lives = game.livesNotifier.value;
      kill(game);
      expect(game.livesNotifier.value, lives - 1);
      expect(game.player.down, isTrue);
      expect(game.healthNotifier.value, 0);
      // Nothing can hit a ship that is not there.
      game.onPlayerHit(1);
      expect(game.livesNotifier.value, lives - 1);

      var downFor = 0.0;
      while (game.player.down && downFor < 5) {
        await step(game, dt);
        downFor += dt;
      }
      expect(downFor, inInclusiveRange(0.6, 1.2));
      expect(game.healthNotifier.value, 1);
      expect(game.player.position.x, lessThan(0), reason: 'starts off screen');

      var last = game.player.position.clone();
      var arrive = 0.0;
      while (game.player.flyingIn && arrive < 5) {
        await step(game, dt);
        arrive += dt;
        final moved = (game.player.position - last).length;
        expect(moved, lessThan(30), reason: 'jumped at $arrive');
        last = game.player.position.clone();
      }
      expect(arrive, closeTo(GameTuning.flyInSeconds, 0.1));
      expect(game.player.position.x, closeTo(890 * 0.16, 12));
      expect(game.player.isInvulnerable, isTrue);
    });
  });

  for (final revive in [true, false]) {
    testWidgets('last ship: the explosion plays first (revive $revive)',
        (tester) async {
      await tester.runAsync(() async {
        final game = await start(revive: revive);
        game.livesNotifier.value = 1;
        kill(game);
        expect(game.phase, GamePhase.playing);
        var t = 0.0;
        while (game.phase == GamePhase.playing && t < 5) {
          await step(game, dt);
          t += dt;
        }
        expect(t, inInclusiveRange(0.7, 1.8));
        expect(game.livesNotifier.value, 0);
        if (!revive) {
          expect(game.phase, GamePhase.gameOver);
          return;
        }
        expect(game.phase, GamePhase.reviveOffer);
        game.revive();
        expect(game.player.down, isFalse);
        expect(game.player.position.x, lessThan(0));
        for (var i = 0; i < 90; i++) {
          await step(game, dt);
        }
        expect(game.player.position.x, closeTo(890 * 0.16, 12));
        expect(game.player.protected, isTrue);
        expect(game.phase, GamePhase.playing);
      });
    });
  }

  testWidgets('a push off the ground is spread over frames', (tester) async {
    await tester.runAsync(() async {
      final game = await start();
      final y = game.player.position.y;
      game.player.bounce(Vector2(0, -28));
      await step(game, dt);
      expect((game.player.position.y - y).abs(), lessThan(12));
      for (var i = 0; i < 40; i++) {
        await step(game, dt);
      }
      expect(game.player.position.y, closeTo(y - 28, 4));
    });
  });

  testWidgets('a boss leaves a wreck and slow time eases in', (tester) async {
    await tester.runAsync(() async {
      final game = await start();
      game.applySlowmo(3);
      await step(game, dt);
      expect(game.enemyTimeScale, inExclusiveRange(0.7, 1));
      for (var i = 0; i < 60; i++) {
        await step(game, dt);
      }
      expect(game.enemyTimeScale, 0.5);

      game.spawnBoss();
      game.update(0);
      await game.ready();
      final boss = game.children.whereType<Boss>().single;
      for (var t = 0.0; t < 12 && boss.hp == boss.maxHp; t += dt) {
        game.player.grantInvuln(1);
        await step(game, dt);
        boss.takeDamage(1);
      }
      boss.takeDamage(boss.maxHp);
      await step(game, 0);
      expect(game.phase, GamePhase.levelClear);
      expect(game.children.whereType<SpriteWreck>(), hasLength(1));
    });
  });
}
