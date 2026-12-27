import 'dart:io';
import 'dart:ui' as ui;

import 'package:cosmo_strike_flutter_app/game/cosmo_strike_game.dart';
import 'package:cosmo_strike_flutter_app/game/components/power_up.dart';
import 'package:cosmo_strike_flutter_app/theme/lcd_palette.dart';
import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';

/// Not a check: `RETRO_PREVIEW=<folder>` saves real frames of the LCD
/// playfield (formation and boss) in every display, to look at them.
/// `RETRO_LEVELS=1,4,7` picks the levels.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final folder = Platform.environment['RETRO_PREVIEW'];
  final levels = (Platform.environment['RETRO_LEVELS'] ?? '1')
      .split(',')
      .map(int.parse);

  final themes = Platform.environment['RETRO_ALL'] == null
      ? [LcdPalette.handset, LcdPalette.afterburn]
      : LcdPalette.all;
  testWidgets('save LCD frames', (tester) async {
    await tester.runAsync(() async {
      addTearDown(() => LcdPalette.use(LcdPalette.handset));
      for (final level in levels) {
        final game =
            CosmoStrikeGame(startLevel: level, seed: 5, autopilot: true);
        game.onGameResize(Vector2(890, 400));
        // ignore: invalid_use_of_internal_member
        await game.load();
        // ignore: invalid_use_of_internal_member
        game.mount();
        game.update(0);
        await game.ready();

        Future<void> fly(double seconds) async {
          for (var i = 0; i < 60 * seconds; i++) {
            game.update(1 / 60);
            if (i % 60 == 0) {
              await Future<void>.delayed(const Duration(milliseconds: 4));
            }
          }
        }

        Future<void> save(String name) async {
          for (final p in themes) {
            LcdPalette.use(p);
            final recorder = ui.PictureRecorder();
            game.render(ui.Canvas(recorder)..scale(2));
            final image = await recorder.endRecording().toImage(1780, 800);
            final png = await image.toByteData(format: ui.ImageByteFormat.png);
            File('$folder/L${level}_${name}_${p.id}.png')
                .writeAsBytesSync(png!.buffer.asUint8List());
            image.dispose();
          }
        }

        await fly(11);
        if (Platform.environment['RETRO_PICKUPS'] != null) {
          for (final (i, k) in PowerUpKind.values.indexed) {
            game.add(PowerUp(kind: k, spawn: Vector2(330.0 + (i % 5) * 110, 130.0 + (i ~/ 5) * 130)));
          }
          await fly(.5);
        }
        await save('wave');
        game.spawnBoss();
        await fly(5.4);
        await save('boss');
      }
    });
  }, skip: folder == null);
}
