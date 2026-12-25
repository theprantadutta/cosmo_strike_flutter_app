import 'dart:io';
import 'dart:ui' as ui;

import 'package:cosmo_strike_flutter_app/game/components/backdrop_painter.dart';
import 'package:cosmo_strike_flutter_app/game/cosmo_palette.dart';
import 'package:cosmo_strike_flutter_app/game/levels/backdrop_def.dart';
import 'package:cosmo_strike_flutter_app/game/levels/level_catalog.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

import 'level_pack_support.dart';

/// `BACKDROP_PREVIEW=<folder>` also saves each sky as a PNG.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every level has its own sky', () {
    expect(BackdropCatalog.levels.length, LevelCatalog.levels.length);
    final looks = {
      for (final d in BackdropCatalog.levels) (d.landmark, d.a, d.b),
    };
    expect(looks.length, LevelCatalog.levels.length);
    expect({for (final d in BackdropCatalog.levels) d.landmark}.length,
        LevelCatalog.levels.length);
  });

  testWidgets('skies stay dim enough to read bullets on', (tester) async {
    await tester.runAsync(() async {
      const size = Size(890, 400);
      for (final p in builtPacks()) {
        p.register();
      }
      addTearDown(forgetPacks);
      final tooBright = <int>[];
      final folder = Platform.environment['BACKDROP_PREVIEW'];
      for (var level = 1; level <= LevelCatalog.count; level++) {
        final def = BackdropCatalog.forLevel(level);
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder)
          ..drawRect(Offset.zero & size, Paint()..color = CosmoPalette.bgDeep);
        BackdropPainter.nebula(canvas, size, def, level);
        // Pinpricks: only for the pictures, the limit is about large areas.
        if (folder != null) BackdropPainter.stars(canvas, size, def, level);
        final side = size.height * def.scale;
        canvas.save();
        canvas.translate(
            size.width * def.x - side / 2, size.height * def.y - side / 2);
        BackdropPainter.landmark(canvas, side, def, level);
        canvas.restore();
        const tile = Size(748, 68);
        for (var d = 0; d < 2; d++) {
          canvas.save();
          canvas.translate(0,
              size.height * (1 - BackdropPainter.ridgeLift[d]) - tile.height);
          BackdropPainter.ridge(canvas, tile, def, level, d);
          canvas.translate(tile.width, 0);
          BackdropPainter.ridge(canvas, tile, def, level, d);
          canvas.restore();
        }
        final image =
            await recorder.endRecording().toImage(size.width.toInt(), 400);
        final bytes = (await image.toByteData())!.buffer.asUint8List();
        var brightest = 0.0, total = 0.0;
        for (var i = 0; i < bytes.length; i += 4) {
          final l = (bytes[i] * 0.299 + bytes[i + 1] * 0.587 + bytes[i + 2] * 0.114) / 255;
          if (l > brightest) brightest = l;
          total += l;
        }
        final average = total / (bytes.length / 4);
        if (folder != null) {
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$folder/sky_$level.png')
              .writeAsBytesSync(png!.buffer.asUint8List());
        }
        printOnFailure('level $level: brightest $brightest average $average');
        // Shots and pink bolts sit at 0.6 and up.
        if ((folder == null && brightest >= 0.45) || average >= 0.16) tooBright.add(level);
        image.dispose();
      }
      expect(tooBright, isEmpty);
    });
  });
}
