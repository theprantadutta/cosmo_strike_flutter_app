import 'dart:io';
import 'dart:ui' as ui;

import 'package:cosmo_strike_flutter_app/game/components/boss.dart';
import 'package:cosmo_strike_flutter_app/game/components/bosses/boss_attacks.dart';
import 'package:cosmo_strike_flutter_app/game/components/bosses/boss_brain.dart';
import 'package:cosmo_strike_flutter_app/game/components/enemy.dart';
import 'package:cosmo_strike_flutter_app/game/components/telegraph.dart';
import 'package:cosmo_strike_flutter_app/game/cosmo_strike_game.dart';
import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';

/// `ATTACK_PREVIEW=<folder>` saves frames of every boss attack, a hit and a
/// lost ship.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final folder = Platform.environment['ATTACK_PREVIEW'];

  Future<void> save(CosmoStrikeGame game, String name) async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawRect(const ui.Rect.fromLTWH(0, 0, 890, 400),
        ui.Paint()..color = game.backgroundColor());
    game.render(canvas);
    final image = await recorder.endRecording().toImage(890, 400);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$folder/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
    image.dispose();
  }

  Future<void> step(CosmoStrikeGame game) async {
    game.update(1 / 60);
    await Future<void>.delayed(Duration.zero);
  }

  Future<CosmoStrikeGame> start(int level) async {
    final game = CosmoStrikeGame(startLevel: level, seed: 3, autoFire: false);
    game.onGameResize(Vector2(890, 400));
    // ignore: invalid_use_of_internal_member
    await game.load();
    // ignore: invalid_use_of_internal_member
    game.mount();
    game.update(0);
    await game.ready();
    for (var i = 0; i < 60 * 4; i++) {
      await step(game);
    }
    return game;
  }

  const cases = <(String, int, BossAttack, List<double>)>[
    ('laser', 1, BeamRowAttack(), [0.3, 0.8, 1.15, 1.26, 1.6, 1.92]),
    ('twin', 4, CrossfireBeamsAttack(), [0.3, 0.7, 1.0, 1.65, 1.85, 2.2]),
    ('grid', 6, GridBeamsAttack(), [0.4, 0.8, 1.1, 1.75, 1.95, 2.2]),
    ('ram', 7, DashSweepAttack(), [0.5, 1.4, 1.7, 1.95, 2.2, 2.4, 2.8, 3.2]),
    ('fan', 4, AimedFanAttack(), [0.5, 1.1, 1.6, 2.2]),
    ('burst', 1, AimedBurstAttack(), [0.5, 1.1, 1.6, 2.0]),
    ('wall', 10, BulletWallAttack(), [0.7, 1.3, 1.8, 2.6]),
    ('pulse', 7, PulseRingAttack(), [0.4, 0.7, 1.3, 2.0]),
    ('radial', 12, RotatingGapRadialAttack(), [0.6, 1.2, 1.7, 2.3]),
    ('mortar', 4, MortarLobAttack(), [0.6, 1.5, 2.1, 2.4]),
    ('rake', 1, TurretSweepAttack(), [0.3, 0.8, 1.4, 2.1]),
    ('spiral', 12, SpiralBarrageAttack(), [0.6, 1.5, 2.2, 2.9]),
    ('shards', 10, ShardRainAttack(), [0.6, 1.3, 2.0, 2.8]),
    ('echo', 7, EchoRingAttack(), [0.45, 0.85, 1.7, 2.3]),
    ('whip', 7, WhipStreamAttack(), [0.6, 1.6, 2.4, 2.9]),
    ('slalom', 4, SlalomAttack(), [0.7, 1.6, 2.9, 4.0]),
    ('keypad', 4, KeypadAttack(), [0.4, 0.9, 1.4, 2.2]),
    ('tunnel', 7, TunnelAttack(), [0.7, 1.8, 2.8, 3.6]),
    ('ricochet', 4, RicochetAttack(), [0.7, 1.6, 2.1, 2.8]),
    ('split', 4, SplitShellAttack(), [0.6, 1.4, 2.1, 2.6]),
    ('hunters', 7, HuntersAttack(), [0.6, 1.4, 2.2, 2.9]),
  ];
  testWidgets('save the attacks', (tester) async {
    await tester.runAsync(() async {
      for (final (name, level, attack, times) in cases) {
        final game = await start(level);
        game.spawnBoss();
        game.update(0);
        await game.ready();
        final boss = game.children.whereType<Boss>().single;
        while (!boss.ready ||
            game.children.any((c) =>
                c is SafeGapMarker || c is DoorMarker || c is BlastMarker)) {
          await step(game);
        }
        // Only the attack in the picture.
        for (final e in game.children.whereType<EnemyShip>().toList()) {
          e.removeFromParent();
        }
        for (final b in game.pools.enemyBullets) {
          b.deactivate();
        }
        game.player.grantInvuln(20);
        boss.startAttack(attack);
        while (!boss.attacking) {
          await step(game);
        }
        var t = 0.0;
        for (var i = 0; i < times.length; i++) {
          while (t < times[i]) {
            await step(game);
            t += 1 / 60;
          }
          await save(game, '${name}_$i');
        }
      }
      final game = await start(2);
      game.onPlayerHit(0.34);
      var t = 0.0;
      Future<void> until(double to, String name) async {
        while (t < to) {
          await step(game);
          t += 1 / 60;
        }
        await save(game, name);
      }

      await until(0.1, 'hit_0');
      await until(0.3, 'hit_1');
      game.player.grantInvuln(0);
      await until(1.2, 'hit_2');
      game.player.health = 0.1;
      game.onPlayerHit(0.34);
      t = 0;
      await until(0.15, 'lost_0');
      await until(0.6, 'lost_1');
      await until(1.05, 'lost_2');
      await until(1.4, 'lost_3');
    });
  }, skip: folder == null);
}
