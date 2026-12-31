import 'dart:io';
import 'dart:ui' as ui;

import 'package:cosmo_strike_flutter_app/data/database/app_database.dart';
import 'package:cosmo_strike_flutter_app/models/level_run_result.dart';
import 'package:cosmo_strike_flutter_app/presentation/bloc/power_up/power_up_cubit.dart';
import 'package:cosmo_strike_flutter_app/screens/level_select_screen.dart';
import 'package:cosmo_strike_flutter_app/services/level_pack_service.dart';
import 'package:cosmo_strike_flutter_app/ui/cs.dart';
import 'package:cosmo_strike_flutter_app/utils/campaign_catalog.dart';
import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:material_ui/material_ui.dart';

import 'level_pack_support.dart';

class _NoPacks extends LevelPackService {
  _NoPacks(super.stages);

  @override
  Future<void> sync() async {}
}

/// The campaign screen from 12 up to 96 levels, on small phones and tablets.
/// An overflow fails the test. `SELECT_PREVIEW=<folder>` saves pictures.
void main() {
  final folder = Platform.environment['SELECT_PREVIEW'];

  Future<void> font(String family, List<String> paths) async {
    final loader = FontLoader(family);
    for (final p in paths) {
      loader.addFont(
          Future.value(ByteData.sublistView(File(p).readAsBytesSync())));
    }
    await loader.load();
  }

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await font('JetBrainsMono', [
      for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold'])
        'assets/fonts/JetBrainsMono-$w.ttf'
    ]);
  });
  tearDown(() async {
    forgetPacks();
    await GetIt.I.reset();
  });

  for (final total in [12, 15, 24, 96]) {
    for (final (name, size) in [
      ('small', const Size(640, 360)),
      ('phone', const Size(832, 384)),
      ('tablet', const Size(1340, 800)),
    ]) {
      testWidgets('$total levels on $name', (tester) async {
        for (var a = 5; a <= total ~/ 3; a++) {
          CampaignCatalog.addArea(PackArea(
            biomeId: 'a$a',
            name: ['FROZEN REACH', 'SOLAR FORGE', 'TEMPEST BELT', 'VOID CITADEL']
                [(a - 5) % 4],
            levelNames: const ['COLD SILENCE', 'THUNDERHEAD', 'FROST WARDEN'],
          ));
        }
        late final AppDatabase db;
        await tester.runAsync(() async {
          db = AppDatabase.forTesting(DatabaseConnection(
              NativeDatabase.memory(),
              closeStreamsSynchronously: true));
          await db.initializeDefaults();
          await db.stageProgressDao.applyRunResults([
            for (var l = 1; l < total - 1; l++)
              LevelRunResult(
                  stageId: l,
                  cleared: true,
                  score: 90000,
                  timeSeconds: 80 + l,
                  waveReached: 5,
                  noHit: l.isEven),
          ]);
        });
        GetIt.I.registerSingleton<AppDatabase>(db);
        GetIt.I.registerSingleton<LevelPackService>(
            _NoPacks(db.stageProgressDao));
        tester.view.physicalSize = size * 2;
        tester.view.devicePixelRatio = 2;
        addTearDown(tester.view.reset);
        final key = GlobalKey();
        await tester.pumpWidget(RepaintBoundary(
          key: key,
          child: MaterialApp(
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            debugShowCheckedModeBanner: false,
            theme: buildCosmoTheme(),
            home: BlocProvider(create: (_) => PowerUpCubit(), child: const LevelSelectScreen()),
          ),
        ));
        for (var i = 0; i < 6; i++) {
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 20)));
          await tester.pump(const Duration(milliseconds: 400));
        }
        Future<void> save(String file) async {
          if (folder == null) return;
          await tester.runAsync(() async {
            final image = await (key.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary)
                .toImage(pixelRatio: 1.5);
            final png = await image.toByteData(format: ui.ImageByteFormat.png);
            File('$folder/$file.png')
                .writeAsBytesSync(png!.buffer.asUint8List());
          });
        }

        await save('select_${total}_$name');
        expect(find.text('${total - 1}'), findsWidgets,
            reason: 'opens on the act of the next level to play');
        if (total > 12) {
          await tester.tap(find.text('I'));
          await tester.pump(const Duration(milliseconds: 500));
          expect(find.text('12'), findsWidgets);
        }
        await tester.pumpWidget(const SizedBox());
        await tester.runAsync(db.close);
        await tester.pump(const Duration(seconds: 1));
      });
    }
  }
}
