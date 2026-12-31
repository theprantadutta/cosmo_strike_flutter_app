import 'dart:io';
import 'dart:ui' as ui;

import 'package:cosmo_strike_flutter_app/game/cosmo_strike_game.dart';
import 'package:cosmo_strike_flutter_app/game/run_upgrades.dart';
import 'package:cosmo_strike_flutter_app/l10n/tr.dart';
import 'package:cosmo_strike_flutter_app/ui/cs.dart';
import 'package:cosmo_strike_flutter_app/widgets/gameplay/level_complete_overlay.dart';
import 'package:cosmo_strike_flutter_app/widgets/gameplay/upgrade_draft_overlay.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The rewarded-ad keys inside a run fit every screen and language.
/// `OFFERS_PREVIEW=<folder>` saves them as pictures.
void main() {
  final folder = Platform.environment['OFFERS_PREVIEW'];
  setUpAll(() async {
    final loader = FontLoader('JetBrainsMono');
    for (final f in Directory('assets/fonts').listSync(recursive: true).whereType<File>()) {
      if (f.path.contains('JetBrainsMono') && f.path.endsWith('.ttf')) {
        loader.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
      }
    }
    await loader.load();
  });
  tearDown(() => Tr.load('en'));

  for (final (name, size) in const [('small', Size(640, 360)), ('phone', Size(892, 411)), ('tablet', Size(1280, 800))]) {
    for (final code in ['en', 'de', 'ru', 'ar']) {
      testWidgets('ad keys in a run, $name $code', (tester) async {
        await tester.runAsync(() => Tr.load(code));
        tester.view.physicalSize = size * 2;
        tester.view.devicePixelRatio = 2;
        addTearDown(tester.view.reset);
        final key = GlobalKey();
        Future<void> show(String what, Widget child) async {
          await tester.pumpWidget(MaterialApp(
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            theme: buildCosmoTheme(),
            home: Directionality(
              textDirection: code == 'ar' ? TextDirection.rtl : TextDirection.ltr,
              child: RepaintBoundary(key: key, child: Scaffold(body: child)),
            ),
          ));
          await tester.pump(const Duration(seconds: 3));
          expect(tester.takeException(), isNull);
          if (folder == null) return;
          await tester.runAsync(() async {
            final image = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
            final png = await image.toByteData(format: ui.ImageByteFormat.png);
            File('$folder/${what}_${name}_$code.png').writeAsBytesSync(png!.buffer.asUint8List());
          });
        }

        final options = [
          UpgradeCatalog.byId(UpgradeId.rapidServos),
          UpgradeCatalog.byId(UpgradeId.overcharge),
          UpgradeCatalog.byId(UpgradeId.heavyRounds),
        ];
        var watched = 0;
        await show(
          'draft',
          UpgradeDraftOverlay(
            options: options,
            upgrades: RunUpgrades(),
            nextLevel: 3,
            onPick: (_) {},
            offer: CsButton.secondary(
                label: 'Watch ad · take two', icon: Symbols.play_arrow_rounded, onPressed: () => watched++),
          ),
        );
        await tester.tap(find.byType(CsButton));
        await tester.pump(const Duration(seconds: 1));
        expect(watched, 1);
        await show(
          'clear',
          LevelCompleteOverlay(
            game: CosmoStrikeGame(),
            outcome: null,
            priorBest: null,
            runLabel: 'Sortie',
            bonusOffer: CsButton.secondary(
                label: 'Watch ad · +{n} credits'.trf({'n': 100}),
                icon: Symbols.play_arrow_rounded,
                onPressed: () => watched++),
            onContinue: () {},
            onQuit: () {},
          ),
        );
        await tester.tap(find.byType(CsButton).first);
        await tester.pump(const Duration(seconds: 1));
        expect(watched, 2);
      });
    }
  }
}
