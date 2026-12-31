import 'package:cosmo_strike_flutter_app/game/components/boss.dart';
import 'package:cosmo_strike_flutter_app/game/components/bosses/boss_attacks.dart';
import 'package:cosmo_strike_flutter_app/game/components/bosses/boss_brain.dart';
import 'package:cosmo_strike_flutter_app/game/components/bullets.dart';
import 'package:cosmo_strike_flutter_app/game/components/enemy.dart';
import 'package:cosmo_strike_flutter_app/game/components/telegraph.dart';
import 'package:cosmo_strike_flutter_app/game/cosmo_strike_game.dart';
import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';

/// A boss attack has to make sense: it warns first, comes at the player, and
/// what it marks as safe is safe.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> step(CosmoStrikeGame game) async {
    game.update(1 / 60);
    await Future<void>.delayed(Duration.zero);
  }

  Future<(CosmoStrikeGame, Boss)> fight(int level) async {
    final game = CosmoStrikeGame(startLevel: level, seed: 5, autoFire: false);
    game.onGameResize(Vector2(890, 400));
    // ignore: invalid_use_of_internal_member
    await game.load();
    // ignore: invalid_use_of_internal_member
    game.mount();
    game.update(0);
    await game.ready();
    game.spawnBoss();
    game.update(0);
    await game.ready();
    final boss = game.children.whereType<Boss>().single;
    while (!boss.ready) {
      await step(game);
    }
    for (final e in game.children.whereType<EnemyShip>().toList()) {
      e.removeFromParent();
    }
    for (final b in game.pools.enemyBullets) {
      b.deactivate();
    }
    game.player.grantInvuln(60);
    return (game, boss);
  }

  Iterable<EnemyBullet> shots(CosmoStrikeGame game) =>
      game.pools.enemyBullets.where((b) => b.active && b.fromBoss);

  bool warned(CosmoStrikeGame game) => game.children.any((c) =>
      c is AimLineMarker ||
      c is LaneFanMarker ||
      c is SafeGapMarker ||
      c is VolleyMarker ||
      c is DoorMarker ||
      c is BlastMarker ||
      c is RakeGun ||
      c is ShardBomber);

  const attacks = <BossAttack>[
    AimedFanAttack(),
    AimedBurstAttack(),
    BulletWallAttack(walls: 2),
    PulseRingAttack(),
    EchoRingAttack(),
    RotatingGapRadialAttack(),
    SpiralBarrageAttack(),
    MortarLobAttack(count: 5),
    TurretSweepAttack(),
    ShardRainAttack(),
    WhipStreamAttack(),
  ];

  testWidgets('every attack warns first and comes at the player', (tester) async {
    await tester.runAsync(() async {
      final (game, boss) = await fight(6);
      for (final attack in attacks) {
        while (!boss.ready) {
          await step(game);
        }
        for (final b in game.pools.enemyBullets) {
          b.deactivate();
        }
        boss.startAttack(attack);
        await step(game);
        await step(game);
        expect(warned(game), isTrue, reason: '$attack shows no warning');
        expect(shots(game), isEmpty, reason: '$attack fires without a windup');
        var fired = false;
        for (var i = 0; i < 60 * 2.2; i++) {
          await step(game);
          for (final b in shots(game)) {
            fired = true;
            expect(b.velocity.x, lessThan(1), reason: '$attack fires backwards');
          }
        }
        expect(fired, isTrue, reason: '$attack never fires');
      }
    });
  });

  testWidgets('every beam starts at the boss or at a cannon on its arm', (tester) async {
    await tester.runAsync(() async {
      final (game, boss) = await fight(6);
      for (final attack in const <BossAttack>[
        BeamRowAttack(),
        CrossfireBeamsAttack(),
        GridBeamsAttack(),
      ]) {
        while (!boss.ready) {
          await step(game);
        }
        boss.startAttack(attack);
        var beams = 0;
        for (var i = 0; i < 60 * 9; i++) {
          await step(game);
          for (final beam in game.children.whereType<BossBeam>()) {
            beams++;
            final atMouth = (beam.rowY - boss.muzzle.y).abs() < 6;
            final guns = game.children
                .whereType<LaserEmitter>()
                .where((g) => g.drone && (g.position.y - beam.rowY).abs() < 6);
            expect(atMouth || guns.isNotEmpty, isTrue, reason: '$attack fires from nothing');
            expect((beam.fromX - boss.muzzle.x).abs(), lessThan(8), reason: '$attack');
            // As far above the boss as below it.
            if (attack is CrossfireBeamsAttack) {
              final rows = [for (final b in game.children.whereType<BossBeam>()) b.rowY - boss.position.y];
              expect(rows, hasLength(2));
              expect(rows.first + rows.last, closeTo(0, 4));
            }
          }
        }
        expect(beams, greaterThan(0), reason: '$attack never fires');
      }
    });
  });

  testWidgets('the hull holds still from the warning to the last shot', (tester) async {
    await tester.runAsync(() async {
      final (game, boss) = await fight(6);
      for (final attack in const <BossAttack>[
        CrossfireBeamsAttack(),
        GridBeamsAttack(),
        BeamRowAttack(),
        MortarLobAttack(),
        SlalomAttack(),
        KeypadAttack(),
        TunnelAttack(),
        RicochetAttack(),
        SplitShellAttack(),
        HuntersAttack(),
      ]) {
        while (!boss.ready) {
          await step(game);
        }
        boss.startAttack(attack);
        for (var i = 0; i < 240 && !boss.holdsFire; i++) {
          await step(game);
        }
        while (game.children.whereType<RowBandMarker>().isEmpty && !boss.attacking) {
          await step(game);
        }
        final at = boss.position.clone();
        while (boss.attacking) {
          expect(boss.position.distanceTo(at), lessThan(0.01), reason: '$attack moves the boss');
          await step(game);
        }
      }
    });
  });

  testWidgets("the wall leaves the gap its gate shows", (tester) async {
    await tester.runAsync(() async {
      final (game, boss) = await fight(10);
      boss.startAttack(const BulletWallAttack(gapHalf: 50));
      await step(game);
      await step(game);
      final gate = game.children.whereType<SafeGapMarker>().last;
      final passed = <double>[];
      for (var i = 0; i < 60 * 5; i++) {
        await step(game);
        for (final b in shots(game)) {
          if ((b.position.x - game.player.position.x).abs() < 6) passed.add(b.position.y);
        }
        if (passed.length > 12) break;
      }
      expect(passed, isNotEmpty);
      for (final y in passed) {
        expect((y - gate.centerY).abs(), greaterThanOrEqualTo(gate.bandHeight / 2 - 1));
      }
    });
  });

  testWidgets('a shell bursts where its ring was, and only there', (tester) async {
    await tester.runAsync(() async {
      final (game, boss) = await fight(4);
      boss.startAttack(const MortarLobAttack(count: 1));
      await step(game);
      final target = boss.capturedPoints.single.clone();
      // Out of the way: a shell also goes off when it touches the ship.
      game.player.position.y = target.y > 200 ? 60 : 340;
      EnemyBullet? shell;
      var last = Vector2.zero();
      for (var i = 0; i < 60 * 3; i++) {
        await step(game);
        game.player.position.y = target.y > 200 ? 60 : 340;
        final flying = shots(game).where((b) => b.gravity != 0);
        if (flying.isNotEmpty) {
          shell = flying.first;
          last = shell.position.clone();
        } else if (shell != null) {
          break;
        }
      }
      expect(shell, isNotNull);
      expect(shell!.active, isFalse);
      // One frame before the burst.
      final next = last + shell.velocity / 60;
      expect(next.distanceTo(target), lessThan(12));
    });
  });

  testWidgets('shooting the bomber down saves the rest of the field', (tester) async {
    await tester.runAsync(() async {
      final (game, boss) = await fight(10);
      boss.startAttack(const ShardRainAttack(waves: 1));
      await step(game);
      await step(game);
      final bomber = game.children.whereType<ShardBomber>().single;
      expect(game.children.whereType<DropLineMarker>(), hasLength(5));
      bomber.takeDamage(99);
      await step(game);
      await step(game);
      expect(game.children.whereType<DropLineMarker>(), isEmpty);
    });
  });
}
