import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cosmo_strike_flutter_app/game/cosmo_strike_game.dart';
import 'package:cosmo_strike_flutter_app/game/levels/level_catalog.dart';
import 'package:flame/components.dart';
import 'package:flame/flame.dart';
import 'package:flutter_test/flutter_test.dart';

import 'level_pack_support.dart';

/// Not a check: `LEVEL_PREVIEW=<folder>` saves a real game frame (sky, ground,
/// enemies, shots; no HUD) of every level, to look at them side by side.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final folder = Platform.environment['LEVEL_PREVIEW'];

  testWidgets('save a frame of every level', (tester) async {
    await tester.runAsync(() async {
      final packs = builtPacks();
      for (final p in packs) {
        p.register();
        for (final e in p.images.entries) {
          final codec =
              await ui.instantiateImageCodec(Uint8List.fromList(e.value));
          Flame.images.add(e.key, (await codec.getNextFrame()).image);
        }
      }
      addTearDown(forgetPacks);
      for (var level = 1; level <= LevelCatalog.count; level++) {
        final game =
            CosmoStrikeGame(startLevel: level, seed: 5, autopilot: true);
        game.onGameResize(Vector2(890, 400));
        // ignore: invalid_use_of_internal_member
        await game.load();
        // ignore: invalid_use_of_internal_member
        game.mount();
        game.update(0);
        await game.ready();
        for (var i = 0; i < 60 * 11; i++) {
          game.update(1 / 60);
          if (i % 60 == 0) {
            await Future<void>.delayed(const Duration(milliseconds: 4));
          }
        }
        final recorder = ui.PictureRecorder();
        final canvas = ui.Canvas(recorder)..scale(1.5);
        canvas.drawRect(const ui.Rect.fromLTWH(0, 0, 890, 400),
            ui.Paint()..color = game.backgroundColor());
        game.render(canvas);
        final image = await recorder.endRecording().toImage(1335, 600);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$folder/frame_$level.png')
            .writeAsBytesSync(png!.buffer.asUint8List());
        image.dispose();
      }
    });
  }, skip: folder == null);
}
