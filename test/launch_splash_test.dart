import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cosmo_strike_flutter_app/ui/cs.dart';
import 'package:cosmo_strike_flutter_app/widgets/launch_splash.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The start of the game. `SPLASH_PREVIEW=<folder>` saves what it looks like.
void main() {
  final out = Platform.environment['SPLASH_PREVIEW'];

  setUpAll(() async {
    if (out == null) return;
    for (final (family, files) in [
      ('JetBrainsMono', Directory('assets/fonts').listSync(recursive: true)),
    ]) {
      final loader = FontLoader(family);
      for (final f in files.whereType<File>().where((f) => f.path.contains('JetBrains'))) {
        loader.addFont(f.readAsBytes().then((b) => ByteData.sublistView(b)));
      }
      await loader.load();
    }
  });

  for (final (name, size) in [
    ('small-phone', const Size(640, 360)),
    ('phone', const Size(832, 384)),
    ('tablet', const Size(1072, 640)),
    ('ipad', const Size(1366, 1024)),
  ]) {
    testWidgets('fits, fills up and clears on a $name', (tester) async {
      LaunchSplash.reset();
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.runAsync(
          () => CsPixelArt.load('assets/game/terrain/terrain_asteroid_floor.png'));
      final key = GlobalKey();
      await tester.pumpWidget(RepaintBoundary(
        key: key,
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: LaunchSplash.over(const ColoredBox(color: Color(0xFF88AA66))),
        ),
      ));

      Future<void> run(int ms, String shot) async {
        for (var t = 0; t < ms; t += 25) {
          await tester.pump(const Duration(milliseconds: 25));
        }
        expect(tester.takeException(), isNull);
        if (out == null) return;
        await tester.runAsync(() async {
          final box = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final png = await (await box.toImage()).toByteData(format: ui.ImageByteFormat.png);
          File('$out/$name-$shot.png').writeAsBytesSync(png!.buffer.asUint8List());
        });
      }

      LaunchSplash.report(.6, 'Loading mission data…');
      await run(100, '1');
      await run(1300, '2');
      expect(find.text('LOADING MISSION DATA'), findsOneWidget);
      expect(find.byType(LaunchSplash), findsOneWidget);
      var gone = false;
      unawaited(LaunchSplash.gone.then((_) => gone = true));
      LaunchSplash.leave();
      await run(500, '3');
      await run(900, '4');
      expect(find.byType(LaunchSplash), findsNothing);
      expect(gone, isTrue);
    });
  }
}
