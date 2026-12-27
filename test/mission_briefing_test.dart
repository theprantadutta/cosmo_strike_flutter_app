import 'package:cosmo_strike_flutter_app/game/levels/level_catalog.dart';
import 'package:cosmo_strike_flutter_app/utils/constants.dart';
import 'package:cosmo_strike_flutter_app/widgets/mission_briefing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('every built-in level has a boss picture and hostiles to show', () {
    for (var l = 1; l <= LevelCatalog.levels.length; l++) {
      final intel = MissionIntel.of(l);
      expect(intel.bossArt, isNotNull, reason: 'level $l');
      expect(intel.enemies, isNotEmpty, reason: 'level $l');
    }
  });

  for (final size in const [Size(640, 360), Size(780, 360), Size(1005, 600), Size(1376, 1032)]) {
    testWidgets('fits $size on every level', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      for (var l = 1; l <= LevelCatalog.levels.length; l++) {
        await tester.pumpWidget(MaterialApp(
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.fromLTRB(24, 76, 24, 20),
              child: MissionBriefing(
                key: ValueKey(l),
                level: l,
                mode: GameMode.values[l % GameMode.values.length],
                controlsLabel: 'Joystick',
                bestScore: 1234567,
                stars: 3,
                bottom: const SizedBox(height: 80),
              ),
            ),
          ),
        ));
        await tester.pump(const Duration(seconds: 1));
        expect(tester.takeException(), isNull, reason: 'level $l');
      }
      await tester.pumpWidget(const SizedBox());
    });
  }
}
