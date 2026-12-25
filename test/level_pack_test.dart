import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cosmo_strike_flutter_app/game/components/boss.dart';
import 'package:cosmo_strike_flutter_app/game/cosmo_strike_game.dart';
import 'package:cosmo_strike_flutter_app/game/levels/backdrop_def.dart';
import 'package:cosmo_strike_flutter_app/game/levels/level_catalog.dart';
import 'package:cosmo_strike_flutter_app/game/levels/level_pack.dart';
import 'package:cosmo_strike_flutter_app/utils/campaign_catalog.dart';
import 'package:flame/components.dart';
import 'package:flame/flame.dart';
import 'package:flutter_test/flutter_test.dart';

import 'level_pack_support.dart';

/// Reads the packs in level_packs/ with the app's own reader and plays every
/// level in them, start to boss kill.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final packs = builtPacks();

  setUpAll(() {
    for (final p in packs) {
      p.register();
    }
  });
  tearDownAll(forgetPacks);

  test('packs follow each other and every level is its own place', () {
    final total = CampaignCatalog.coreLevels + packs.length * 3;
    expect(CampaignCatalog.totalLevels, total);
    expect(LevelCatalog.count, total);
    expect(total, lessThanOrEqualTo(CampaignCatalog.maxStageId));
    final names = <String>{}, skies = <Object>{};
    for (var l = 1; l <= total; l++) {
      expect(LevelCatalog.byIndex(l).index, l);
      names.add(CampaignCatalog.levelNameFor(l));
      final sky = BackdropCatalog.forLevel(l);
      skies.add((sky.landmark, sky.a, sky.b));
      expect(BiomeCatalog.byId(LevelCatalog.byIndex(l).biomeId).id,
          CampaignCatalog.biomeIdFor(l));
    }
    expect(names.length, total);
    expect(skies.length, total);
  });

  test('a pack with something unknown or silly is refused', () {
    final file = (builtManifest()['packs'] as List).first['file'];
    final source = File('level_packs/$file').readAsStringSync();
    String broken(void Function(Map<String, dynamic>) change) {
      final j = jsonDecode(source) as Map<String, dynamic>;
      change(j);
      return jsonEncode(j);
    }

    for (final bad in [
      broken((j) => j['engine'] = LevelPack.engineVersion + 1),
      broken((j) => j['id'] = '../evil'),
      broken((j) => j['levels'][0]['script'][0]['enemy'] = 'dragon'),
      broken((j) => j['levels'][0]['hpScale'] = 900),
      broken((j) => (j['levels'][0]['script'] as List).removeLast()),
      broken((j) => j['boss']['phases'][0]['attacks'][0]['a'] = 'nuke'),
      broken((j) => (j['images'] as Map).remove('boss')),
      source.substring(0, source.length ~/ 2),
    ]) {
      expect(() => LevelPack.parse(bad), throwsA(anything));
    }
  });

  for (var level = CampaignCatalog.coreLevels + 1;
      level <= CampaignCatalog.coreLevels + packs.length * 3;
      level++) {
    testWidgets('level $level plays through', (tester) async {
      await tester.runAsync(() async {
        for (final p in packs) {
          for (final e in p.images.entries) {
            if (Flame.images.containsKey(e.key)) continue;
            final codec =
                await ui.instantiateImageCodec(Uint8List.fromList(e.value));
            Flame.images.add(e.key, (await codec.getNextFrame()).image);
          }
        }
        final game = CosmoStrikeGame(startLevel: level, seed: 5, autopilot: true);
        game.onGameResize(Vector2(890, 400));
        // ignore: invalid_use_of_internal_member
        await game.load();
        // ignore: invalid_use_of_internal_member
        game.mount();
        game.update(0);
        await game.ready();
        const dt = 1 / 60;
        var t = 0.0, bossAt = 0.0, worst = 0.0, mostBullets = 0;
        Boss? boss;
        var last = Vector2.zero(), lastV = Vector2(-120, 0), lastAge = 0.0;
        while (game.phase != GamePhase.levelClear &&
            game.phase != GamePhase.gameOver &&
            t < 420) {
          game.update(dt);
          t += dt;
          if ((t * 60).round() % 120 == 0) await Future<void>.delayed(Duration.zero);
          final bullets = game.pools.enemyBullets.where((b) => b.active).length;
          if (bullets > mostBullets) mostBullets = bullets;
          if (boss == null) {
            for (final c in game.children) {
              if (c is Boss) boss = c;
            }
            if (boss != null) {
              bossAt = t;
              last = boss.position.clone();
              lastAge = boss.age;
            }
            continue;
          }
          if (!boss.isMounted || boss.isRemoving) continue;
          final step = boss.age - lastAge;
          if (step < 0.004) continue;
          final v = (boss.position - last) / step;
          final change = (v - lastV).length;
          if (change > worst) worst = change;
          last = boss.position.clone();
          lastV = v;
          lastAge = boss.age;
        }
        // ignore: avoid_print
        print('L$level: boss at ${bossAt.round()}s, cleared at ${t.round()}s, '
            'worst boss jolt ${worst.round()}, most bullets $mostBullets');
        expect(boss, isNotNull, reason: 'the boss never came');
        expect(t, lessThan(420), reason: 'level $level never ended');
        expect(worst, lessThan(150));
      });
    });
  }
}
