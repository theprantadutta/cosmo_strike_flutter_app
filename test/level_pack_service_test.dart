import 'dart:io';

import 'package:cosmo_strike_flutter_app/data/database/app_database.dart';
import 'package:cosmo_strike_flutter_app/game/levels/level_catalog.dart';
import 'package:cosmo_strike_flutter_app/models/level_run_result.dart';
import 'package:cosmo_strike_flutter_app/services/level_pack_service.dart';
import 'package:cosmo_strike_flutter_app/utils/campaign_catalog.dart';
import 'package:drift/native.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'level_pack_support.dart';

void main() {
  late AppDatabase db;
  late Directory folder;
  late List<String> asked;
  var online = true, corrupt = false;

  LevelPackService service() => LevelPackService(
        db.stageProgressDao,
        folder: folder,
        client: MockClient((request) async {
          if (!online) throw const SocketException('offline');
          final name = request.url.pathSegments.last;
          asked.add(name);
          var bytes = File('level_packs/$name').readAsBytesSync();
          if (corrupt && name != 'manifest.json') {
            bytes = bytes.sublist(0, bytes.length - 40);
          }
          return http.Response.bytes(bytes, 200);
        }),
      );

  Future<void> clear(int from, int to) => db.stageProgressDao.applyRunResults([
        for (var l = from; l <= to; l++)
          LevelRunResult(
              stageId: l,
              cleared: true,
              score: 10,
              timeSeconds: 60,
              waveReached: 3,
              noHit: false),
      ]);

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    dotenv.loadFromString(envString: 'PROD_API_BACKEND_URL=https://x.test\nDEV_API_BACKEND_URL=https://x.test');
    forgetPacks();
    online = true;
    corrupt = false;
    asked = [];
    db = AppDatabase.forTesting(NativeDatabase.memory());
    await db.initializeDefaults();
    folder = await Directory.systemTemp.createTemp('packs');
  });
  tearDown(() async {
    await db.close();
    await folder.delete(recursive: true);
    forgetPacks();
  });

  test('a new player downloads nothing', () async {
    await clear(1, 3);
    await service().sync();
    expect(asked, isEmpty);
    expect(LevelCatalog.count, 12);
  });

  test('areas arrive one by one, ahead of the player', () async {
    final s = service();
    await clear(1, 6);
    await s.sync();
    expect(CampaignCatalog.totalLevels, 15);
    expect((await db.stageProgressDao.getStage(13))!.unlocked, isFalse);
    await clear(7, 9);
    await s.sync();
    expect(CampaignCatalog.totalLevels, 18);
    await clear(10, 12);
    expect((await db.stageProgressDao.getStage(13))!.unlocked, isTrue);
  });

  test('cleared 12 while offline: 13 opens as soon as the pack lands', () async {
    online = false;
    final s = service();
    await clear(1, 12);
    await s.sync();
    expect(CampaignCatalog.totalLevels, 12);
    expect(await db.stageProgressDao.getFurthestUnlocked(), 12);
    online = true;
    await s.sync();
    expect(await db.stageProgressDao.getFurthestUnlocked(), 13);
  });

  test('installed areas load again with no connection', () async {
    await clear(1, 12);
    await service().sync();
    final count = CampaignCatalog.totalLevels;
    expect(count, greaterThan(12));
    forgetPacks();
    online = false;
    await service().loadInstalled();
    expect(CampaignCatalog.totalLevels, count);
  });

  test('a damaged download is never installed', () async {
    corrupt = true;
    await clear(1, 12);
    await service().sync();
    expect(CampaignCatalog.totalLevels, 12);
    expect(folder.listSync(), isEmpty);
  });

  test('restored progress past the installed levels is kept', () async {
    await db.stageProgressDao.applyStageProgressSnapshot([
      {'stage_id': 20, 'unlocked': true, 'cleared': true, 'best_score': 900},
    ]);
    expect((await db.stageProgressDao.getStage(20))!.bestScore, 900);
    expect(await db.stageProgressDao.getFurthestUnlocked(), 12);
    await service().sync();
    expect(CampaignCatalog.totalLevels, 24);
    expect(await db.stageProgressDao.getFurthestUnlocked(), 21);
  });
}
