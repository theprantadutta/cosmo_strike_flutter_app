// Every pilot always has today's directives and this week's ops, from Drift:
// guest or signed in, online or not. The backend's set takes over without
// wiping progress, and no switch or swap ever pays a day or week twice.
// The "server" is a tiny one on this machine.

import 'dart:convert';
import 'dart:io';

import 'package:cosmo_strike_flutter_app/data/database/app_database.dart' show AppDatabase, SyncDataType;
import 'package:cosmo_strike_flutter_app/models/daily_challenge.dart';
import 'package:cosmo_strike_flutter_app/models/weekly_quest.dart';
import 'package:cosmo_strike_flutter_app/services/api_service.dart';
import 'package:cosmo_strike_flutter_app/services/daily_challenge_service.dart';
import 'package:cosmo_strike_flutter_app/services/local_directives.dart';
import 'package:cosmo_strike_flutter_app/services/local_weekly_ops.dart';
import 'package:cosmo_strike_flutter_app/services/storage_service.dart';
import 'package:cosmo_strike_flutter_app/services/weekly_quest_service.dart';
import 'package:drift/drift.dart' show DatabaseConnection, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final daily = DailyChallengeService();
final weekly = WeeklyQuestService();

/// What the fake server answers.
List<Map<String, dynamic>> serverDaily = [];
List<Map<String, dynamic>> serverWeekly = [];
final requests = <String>[];

Map<String, dynamic> _daily(String id, ChallengeDifficulty d, {int progress = 0, bool claimed = false}) => {
      'id': id,
      'title': 'Trigger Warmup',
      'description': 'Destroy 15 hostiles today',
      'type': 'EnemiesKilled',
      'difficulty': d.name,
      'target_value': 15,
      'current_progress': progress,
      'is_completed': claimed,
      'claimed_reward': claimed,
      'coin_reward': 8,
      'xp_reward': 20,
    };

List<Map<String, dynamic>> _backendDay() =>
    [for (final d in ChallengeDifficulty.values) _daily('srv-${d.name}', d)];

List<Map<String, dynamic>> _backendWeek([DateTime? monday]) {
  final start = monday ?? LocalWeeklyOps.weekStart(DateTime.now());
  return [
    for (var i = 1; i <= 5; i++)
      {
        'id': 'srv-week-$i',
        'week_start_date': start.toIso8601String().split('T').first,
        'type': 'GamesPlayed',
        'difficulty': 'Easy',
        'title': 'Five-a-Week',
        'description': 'Fly 5 sorties this week',
        'target_value': 5,
        'coin_reward': 30,
        'battle_pass_xp_reward': 100,
      },
  ];
}

Future<void> _signIn() async {
  String part(Map<String, dynamic> m) => base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
  final exp = DateTime.now().add(const Duration(days: 1)).millisecondsSinceEpoch ~/ 1000;
  SharedPreferences.setMockInitialValues({
    'jwt_access_token': '${part({'alg': 'none'})}.${part({'exp': exp})}.x',
    'backend_user_id': 'user-1',
  });
  await ApiService().initialize();
  expect(ApiService().isAuthenticated, isTrue);
}

Future<void> _signOut() async {
  SharedPreferences.setMockInitialValues({});
  await ApiService().initialize();
}

/// Enough of everything to finish any directive or op.
Future<void> _finishDay() => daily.updateProgressBatch([
      for (final c in daily.challenges) (type: c.type, value: c.targetValue, gameMode: c.requiredGameMode),
    ]);

Future<void> _finishWeek() => weekly.reportProgressBatch([
      for (final q in weekly.quests) (type: q.type, incrementBy: q.targetValue, gameMode: null),
    ]);

bool get _localDay => daily.challenges.every((c) => LocalDirectives.isLocalId(c.id));
bool get _localWeek => weekly.quests.every((q) => LocalWeeklyOps.isLocalId(q.id));

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  late HttpServer server;

  Future<void> goOffline() => server.close(force: true);

  setUp(() async {
    requests.clear();
    serverDaily = [];
    serverWeekly = [];
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((r) async {
      requests.add('${r.method} ${r.uri.path}');
      r.response.headers.contentType = ContentType.json;
      r.response.write(jsonEncode(r.uri.path.contains('weekly')
          ? {'quests': serverWeekly}
          : {'challenges': serverDaily}));
      await r.response.close();
    });
    dotenv.loadFromString(envString: 'DEV_API_BACKEND_URL=http://127.0.0.1:${server.port}');
    db = AppDatabase.forTesting(DatabaseConnection(NativeDatabase.memory()));
    await StorageService().initialize(db);
    DailyChallengeService.isBackendDayToday = () => true;
    daily.forget();
    weekly.forget();
    await _signOut();
  });

  tearDown(() async {
    await server.close(force: true);
    await pumpEventQueue();
    await db.close();
  });

  group('daily', () {
    test('a guest gets the local set, kept in Drift', () async {
      await daily.initialize();
      expect(daily.challenges, hasLength(3));
      expect(_localDay, isTrue);
      expect(await db.gameDao.getTodaysChallenges(), hasLength(3));
      expect(requests, isEmpty);
    });

    test('signed in, backend empty: the local set stays', () async {
      await _signIn();
      await daily.initialize();
      expect(daily.challenges, hasLength(3), reason: 'before any request');
      await daily.refreshChallenges();
      expect(requests, contains('GET /api/v1/daily-challenges'));
      expect(daily.challenges, hasLength(3));
      expect(_localDay, isTrue);
    });

    test('signed in, offline on a new day: a full set', () async {
      await _signIn();
      await goOffline();
      await daily.refreshChallenges();
      expect(daily.challenges, hasLength(3));
      expect(daily.loadFailed, isFalse);
    });

    test('the backend set replaces an untouched local one and is cached', () async {
      await _signIn();
      await daily.initialize();
      serverDaily = _backendDay();
      await daily.refreshChallenges();
      expect(daily.challenges.map((c) => c.id), ['srv-easy', 'srv-medium', 'srv-hard']);

      await goOffline();
      daily.forget();
      await daily.initialize();
      expect(daily.challenges.map((c) => c.id), ['srv-easy', 'srv-medium', 'srv-hard']);
    });

    test('the backend set never replaces local progress', () async {
      await _signIn();
      await daily.initialize();
      final first = daily.challenges.first;
      await daily.updateProgress(first.type, 1, gameMode: first.requiredGameMode);
      serverDaily = _backendDay();
      await daily.refreshChallenges();
      expect(_localDay, isTrue);
      expect(daily.challenges.first.currentProgress, 1);

      daily.forget();
      await daily.initialize();
      expect(_localDay, isTrue);
      expect(daily.challenges.first.currentProgress, 1);
    });

    test('a claimed local day cannot be claimed again from the backend set', () async {
      await _signIn();
      await daily.initialize();
      await _finishDay();
      expect(await daily.claimAllRewards(), 8 + 15 + 30);
      expect(daily.isBonusClaimed, isTrue);

      serverDaily = _backendDay();
      for (var i = 0; i < 2; i++) {
        await daily.refreshChallenges();
        expect(_localDay, isTrue);
        expect(await daily.claimAllRewards(), 0);
        expect(await daily.claimAllCompleteBonus(), isFalse);
        daily.forget();
        await daily.initialize();
      }
    });

    test('a set already claimed on another device wins over local progress', () async {
      await _signIn();
      await daily.initialize();
      final first = daily.challenges.first;
      await daily.updateProgress(first.type, 1, gameMode: first.requiredGameMode);
      serverDaily = [
        _daily('srv-easy', ChallengeDifficulty.easy, progress: 15, claimed: true),
        ..._backendDay().skip(1),
      ];
      await daily.refreshChallenges();
      expect(daily.challenges.first.id, 'srv-easy');
      expect(daily.challenges.first.canClaim, isFalse);
      daily.forget();
      await daily.initialize();
      expect(daily.challenges.first.id, 'srv-easy');
    });

    test("the backend's other day (time zones) is left alone", () async {
      DailyChallengeService.isBackendDayToday = () => false;
      await _signIn();
      serverDaily = _backendDay();
      await daily.refreshChallenges();
      expect(_localDay, isTrue);
      expect(requests, isEmpty);
    });

    test('a cleared directive counts for the weekly op', () async {
      await daily.initialize();
      await weekly.initialize();
      final before = {for (final q in weekly.quests) q.id: q.currentProgress};
      final easy = daily.challenges.first;
      await daily.updateProgress(easy.type, easy.targetValue, gameMode: easy.requiredGameMode);
      final cleared = daily.challenges.where((c) => c.isCompleted).length;
      await pumpEventQueue();
      for (final q in weekly.quests.where((q) => q.type == WeeklyQuestType.dailyChallengesCompleted)) {
        expect(q.currentProgress - before[q.id]!, cleared);
      }
    });

    test('only a broken database counts as failed, and retry recovers', () async {
      await db.close();
      await daily.initialize();
      expect(daily.loadFailed, isTrue);
      db = AppDatabase.forTesting(DatabaseConnection(NativeDatabase.memory()));
      await StorageService().initialize(db);
      await daily.refreshChallenges();
      expect(daily.loadFailed, isFalse);
      expect(daily.challenges, hasLength(3));
    });
  });

  group('swap', () {
    test('gives another directive of the same difficulty and reward', () {
      for (var d = 1; d <= 60; d++) {
        for (final c in LocalDirectives.forDay(DateTime(2026, 1, d))) {
          final seen = {c.title};
          var id = c.id;
          for (var n = 0; n < 4; n++) {
            final next = LocalDirectives.swapFor(id)!;
            expect(next.difficulty, c.difficulty);
            expect(next.coinReward, c.coinReward);
            expect(next.xpReward, c.xpReward);
            expect(seen.add(next.title), isTrue);
            expect(LocalDirectives.byId(next.id)!.title, next.title);
            id = next.id;
          }
          expect(LocalDirectives.swapFor(id), isNull);
        }
      }
    });

    test('survives a restart and the backend set, pays the day once', () async {
      await _signIn();
      await daily.initialize();
      final old = daily.challenges[1];
      final next = await daily.swapDirective(old.id);
      expect(next, isNotNull);
      expect(daily.challenges, hasLength(3));
      expect(daily.challenges[1].id, next!.id);

      serverDaily = _backendDay();
      await daily.refreshChallenges();
      daily.forget();
      await daily.initialize();
      expect(daily.challenges[1].id, next.id);
      expect(daily.challenges, hasLength(3));

      await _finishDay();
      expect(await daily.claimAllRewards(), 8 + 15 + 30);
      for (final c in daily.challenges) {
        expect(daily.canSwap(c), isFalse);
        expect(await daily.swapDirective(c.id), isNull);
      }
      expect(await daily.swapDirective(old.id), isNull, reason: 'the old id must not reopen the place');
    });

    test('is not offered for backend directives', () async {
      await _signIn();
      serverDaily = _backendDay();
      await daily.refreshChallenges();
      expect(daily.challenges.any(daily.canSwap), isFalse);
      expect(await daily.swapDirective('srv-easy'), isNull);
    });
  });

  group('weekly', () {
    test('the local mix is 2 easy, 2 medium, 1 hard, winnable for guests', () {
      for (var w = 0; w < 80; w++) {
        final day = DateTime(2026, 1, 1 + w * 7);
        final set = LocalWeeklyOps.forWeek(day);
        expect(set.map((q) => q.difficulty.name), ['easy', 'easy', 'medium', 'medium', 'hard']);
        expect(set.map((q) => q.id).toSet(), hasLength(5));
        expect(set.map((q) => q.title).toSet(), hasLength(5));
        expect(set.any((q) => q.type == WeeklyQuestType.tournamentParticipation), isFalse);
        for (final q in set) {
          expect(LocalWeeklyOps.difficultyOf(q.type, q.targetValue), q.difficulty);
        }
        final sunday = LocalWeeklyOps.weekStart(day).add(const Duration(days: 6, hours: 12));
        expect(LocalWeeklyOps.forWeek(sunday).map((q) => q.id), set.map((q) => q.id));
      }
    });

    test('a guest gets ops, progress and one claim, across a restart', () async {
      await weekly.initialize();
      expect(weekly.quests, hasLength(5));
      expect(_localWeek, isTrue);
      await _finishWeek();
      final op = weekly.quests.first;
      expect(await weekly.claimReward(op.id), isTrue);
      expect(await weekly.claimReward(op.id), isFalse);
      weekly.forget();
      await weekly.initialize();
      expect(await weekly.claimReward(op.id), isFalse);
      expect(weekly.quests.first.claimedReward, isTrue);
      expect(weekly.quests.map((q) => q.difficulty.name), ['easy', 'easy', 'medium', 'medium', 'hard']);
      expect(requests, isEmpty);
    });

    test('signed in: empty backend and offline both keep the local ops', () async {
      await _signIn();
      await weekly.refresh();
      expect(requests, contains('GET /api/v1/weekly-quests/current'));
      expect(weekly.quests, hasLength(5));
      expect(_localWeek, isTrue);
      await goOffline();
      await weekly.refresh();
      expect(weekly.quests, hasLength(5));
    });

    test('the backend ops replace untouched local ones only', () async {
      await _signIn();
      await weekly.ensureWeek();
      serverWeekly = _backendWeek();
      await weekly.refresh();
      expect(weekly.quests.first.id, 'srv-week-1');
      weekly.forget();
      await goOffline();
      await weekly.ensureWeek();
      expect(weekly.quests.map((q) => q.id), [for (var i = 1; i <= 5; i++) 'srv-week-$i']);
    });

    test('a claimed local week cannot be claimed again; local ids go out by sync only', () async {
      await _signIn();
      await weekly.ensureWeek();
      await _finishWeek();
      for (final q in weekly.quests) {
        expect(await weekly.claimReward(q.id), isTrue);
      }
      serverWeekly = _backendWeek();
      await weekly.refresh();
      expect(_localWeek, isTrue);
      expect(weekly.claimableCount, 0);
      await pumpEventQueue();
      expect(requests.where((r) => r.startsWith('POST')), isEmpty);
      final outbox = await db.select(db.syncQueue).get();
      expect({for (final o in outbox) if (o.dataType == SyncDataType.weeklyQuestClaim) o.data}, hasLength(5));
    });

    test("the backend's other week (time zones) is left alone", () async {
      await _signIn();
      final monday = LocalWeeklyOps.weekStart(DateTime.now());
      serverWeekly = _backendWeek(DateTime(monday.year, monday.month, monday.day + 7));
      await weekly.refresh();
      expect(_localWeek, isTrue);
    });
  });
}
