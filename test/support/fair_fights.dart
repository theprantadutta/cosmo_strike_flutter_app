import 'dart:io';

import 'package:cosmo_strike_flutter_app/game/components/boss.dart';
import 'package:cosmo_strike_flutter_app/game/components/bullets.dart';
import 'package:cosmo_strike_flutter_app/game/components/popups.dart';
import 'package:cosmo_strike_flutter_app/game/cosmo_strike_game.dart';
import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';

import 'careful_pilot.dart';

/// Owner, Dec 2026: "I can't do anything at all, I just have to take the hit".
/// A careful pilot flies whole boss fights on several screens; the hits it
/// takes are the unfair ones.
/// How many such hits a whole fight may have, by level.
void fairFights(Map<int, double> allowed) {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<(int, double, Map<String, int>)> fight(int level, int seed, Vector2 size) async {
    final game = CosmoStrikeGame(startLevel: level, seed: seed, easeLevels: true);
    game.onGameResize(CosmoStrikeGame.fieldFor(size.x, size.y));
    // ignore: invalid_use_of_internal_member
    await game.load();
    // ignore: invalid_use_of_internal_member
    game.mount();
    game.update(0);
    await game.ready();
    for (var i = 0; i < 60 * 2.4; i++) {
      game.update(1 / 60);
    }
    // Straight to the boss, the way the script gets there.
    game.debugSkipToBoss();
    game.update(0);
    await game.ready();
    final boss = game.children.whereType<Boss>().single;
    final pilot = CarefulPilot(game);
    var hits = 0;
    final by = <String, int>{};
    game.hitPulseNotifier.addListener(() {
      hits++;
      final name = '${boss.lastAttack?.runtimeType}'.replaceAll('Attack', '');
      by[name] = (by[name] ?? 0) + 1;
      if (Platform.environment['FAIR_DEBUG'] != null) {
        final p = game.player.position;
        final near = [
          for (final c in game.children.whereType<PositionComponent>())
            if (c != game.player && c.position.distanceTo(p) < 90 && c is! ScorePopup)
              '${c.runtimeType} ${(c.position - p).x.round()},${(c.position - p).y.round()}'
                  '${c is EnemyBullet ? ' v${c.velocity.x.round()},${c.velocity.y.round()} boss=${c.fromBoss} act=${c.active}' : ''}'
        ];
        // ignore: avoid_print
        print('HIT L$level $name at y ${p.y.round()} goal ${pilot.goal.round()} field ${game.playfieldTop.round()}-${game.playfieldBottom.round()} known ${pilot.debugNear()}: $near');
      }
    });
    var t = 0.0, tick = 0.0;
    while (boss.isMounted && !boss.isRemoving && t < 75) {
      pilot.update(1 / 60);
      game.update(1 / 60);
      game.player.health = 1;
      t += 1 / 60;
      tick += 1 / 60;
      if (tick > 0.5) {
        tick = 0;
        for (final pod in boss.pods.toList()) {
          pod.takeDamage(3);
        }
        boss.takeDamage((boss.maxHp * 0.009).ceil());
      }
      if ((t * 60).round() % 30 == 0) await Future<void>.delayed(Duration.zero);
    }
    return (hits, t, by);
  }

  final screens = {
    '890x400': Vector2(890, 400),
    '640x360': Vector2(640, 360),
    '1024x768': Vector2(1024, 768),
  };
  for (final MapEntry(key: level, value: most) in allowed.entries) {
    testWidgets('level $level boss can be dodged', (tester) async {
      await tester.runAsync(() async {
        final tooMany = <String>[];
        for (final MapEntry(key: name, value: size) in screens.entries) {
          var hits = 0;
          var seconds = 0.0;
          final by = <String, int>{};
          for (final seed in [1, 2, 3, 4]) {
            final (h, t, b) = await fight(level, seed, size);
            hits += h;
            seconds += t;
            b.forEach((k, v) => by[k] = (by[k] ?? 0) + v);
          }
          // ignore: avoid_print
          print('L$level $name: ${(hits / 4).toStringAsFixed(1)} hits a fight, ${(seconds / 4).round()}s $by');
          if (hits / 4 > most) tooMany.add('$name: ${hits / 4} $by');
        }
        expect(tooMany, isEmpty, reason: 'level $level');
      });
    });
  }
}
