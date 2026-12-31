// The real hub and the pause / game-over panel, as a guest without a server:
// full sets on both tabs plus the quiet offline line, at phone and tablet size.

import 'package:cosmo_strike_flutter_app/data/database/app_database.dart' show AppDatabase;
import 'package:cosmo_strike_flutter_app/providers/providers.dart';
import 'package:cosmo_strike_flutter_app/screens/challenges_hub_screen.dart';
import 'package:cosmo_strike_flutter_app/screens/daily_challenges_screen.dart' show ChallengeRow;
import 'package:cosmo_strike_flutter_app/services/connectivity_service.dart';
import 'package:cosmo_strike_flutter_app/services/daily_challenge_service.dart';
import 'package:cosmo_strike_flutter_app/services/storage_service.dart';
import 'package:cosmo_strike_flutter_app/services/weekly_quest_service.dart';
import 'package:cosmo_strike_flutter_app/widgets/directives/directive_card.dart';
import 'package:cosmo_strike_flutter_app/widgets/gameplay/challenge_panel.dart';
import 'package:drift/drift.dart' show DatabaseConnection, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _offline = 'Not connected to the server. Progress is saved on this device.';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  Future<void> pump(WidgetTester tester, Widget child, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      final db = AppDatabase.forTesting(DatabaseConnection(NativeDatabase.memory()));
      await StorageService().initialize(db);
      DailyChallengeService().forget();
      WeeklyQuestService().forget();
      await DailyChallengeService().initialize();
      await WeeklyQuestService().ensureWeek();
    });
    await tester.pumpWidget(ProviderScope(
      overrides: [connectivityServiceProvider.overrideWithValue(ConnectivityService())],
      child: MaterialApp(
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: child,
      ),
    ));
    await tester.pump(const Duration(seconds: 2));
  }

  for (final size in const [Size(640, 360), Size(1366, 1024)]) {
    testWidgets('hub at $size', (tester) async {
      await pump(tester, const ChallengesHubScreen(), size);
      expect(find.byType(DirectiveCard), findsNWidgets(3));
      expect(find.text(_offline), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox());
      await pump(tester, const ChallengesHubScreen(initialTab: 1), size);
      expect(find.byType(ChallengeRow), findsWidgets);
      expect(find.text(_offline), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  }

  testWidgets('pause / game-over panel', (tester) async {
    await pump(tester, const Material(child: SingleChildScrollView(child: ChallengePanel())), const Size(640, 360));
    for (final c in DailyChallengeService().challenges) {
      expect(find.text(c.title), findsOneWidget);
    }
    expect(find.text(_offline), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
