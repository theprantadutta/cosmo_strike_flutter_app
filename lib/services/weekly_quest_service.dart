import 'dart:async';
import 'dart:math' show max;

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:get_it/get_it.dart';
import 'package:cosmo_strike_flutter_app/data/database/app_database.dart' as db;
import 'package:cosmo_strike_flutter_app/models/ship_coins.dart';
import 'package:cosmo_strike_flutter_app/models/weekly_quest.dart';
import 'package:cosmo_strike_flutter_app/presentation/bloc/coins/coins_cubit.dart';
import 'package:cosmo_strike_flutter_app/presentation/bloc/premium/battle_pass_cubit.dart';
import 'package:cosmo_strike_flutter_app/services/api_service.dart';
import 'package:cosmo_strike_flutter_app/services/local_weekly_ops.dart';
import 'package:cosmo_strike_flutter_app/services/storage_service.dart';
import 'package:cosmo_strike_flutter_app/utils/logger.dart';
import 'package:cosmo_strike_flutter_app/utils/constants.dart' show GameMode;

/// Weekly quests service.
///
/// Every pilot always has a set for this week, straight from Drift
/// ([ensureWeek]): the backend's when it is on the device, else a client-side
/// one from [LocalWeeklyOps]. The backend's set (Hangfire
/// `generate-weekly-quests`, [refresh]) takes over when it arrives, unless the
/// local set already has progress or a claim: then the local set stays for the
/// rest of the week, so a week never pays two sets.
///
/// Modelled tightly on [DailyChallengeService] — same shape, same lifecycle,
/// same Drift + sync queue choreography.
class WeeklyQuestService extends ChangeNotifier {
  static final WeeklyQuestService _instance = WeeklyQuestService._internal();
  factory WeeklyQuestService() => _instance;
  WeeklyQuestService._internal();

  final StorageService _storageService = StorageService();

  List<WeeklyQuest> _quests = [];
  bool _isLoading = false;
  DateTime? _lastSuccessfulRefresh;

  /// The user id whose quests are currently hydrated in memory. This is a
  /// singleton, so on a user switch (sign-out → sign-in) we must re-hydrate
  /// instead of serving the previous user's stale list.
  String? _hydratedUserId;
  Future<void>? _ensuring;
  bool _loadFailed = false;

  List<WeeklyQuest> get quests => List.unmodifiable(_quests);
  bool get isLoading => _isLoading;

  /// The local database could not be read: the only way to have no set.
  bool get loadFailed => _loadFailed && _quests.isEmpty;

  static bool _isThisWeek(DateTime weekStartDate) =>
      LocalWeeklyOps.weekStart(weekStartDate) ==
      LocalWeeklyOps.weekStart(DateTime.now());

  /// Whether the list in memory is this week's, for this user.
  bool get hasThisWeek =>
      _quests.isNotEmpty &&
      _hydratedUserId == ApiService().currentUserId &&
      _isThisWeek(_quests.first.weekStartDate);

  int get completedCount => _quests.where((q) => q.isCompleted).length;
  int get claimableCount => _quests.where((q) => q.canClaim).length;
  bool get hasUnclaimedRewards =>
      _quests.any((q) => q.isCompleted && !q.claimedReward);

  /// True when the cached quest list is older than 12h. The screen uses
  /// this to hint at a stale state without forcing a blocking refresh.
  bool get isStale {
    final last = _lastSuccessfulRefresh;
    if (last == null) return true;
    return DateTime.now().difference(last) > const Duration(hours: 12);
  }

  /// Idempotent. Loads this week's set from Drift and asks the backend for its
  /// own in the background. Cheap when the set is already there.
  Future<void> initialize() async {
    if (hasThisWeek) return;
    await ensureWeek();
    // Fire-and-forget: never block UI on the network round-trip.
    unawaited(refresh());
  }

  /// Makes sure the list is this week's set. Reads only Drift.
  Future<void> ensureWeek() async {
    if (hasThisWeek) return;
    await (_ensuring ??= _loadWeek().whenComplete(() => _ensuring = null));
  }

  Future<void> _loadWeek() async {
    try {
      final dao = _storageService.gameDao;
      final rows = await dao.getWeeklyQuestsForWeek(reference: DateTime.now());
      final own = [for (final r in rows) if (_isThisWeek(r.weekStartDate)) _fromRow(r)];
      final showLocal = _showsLocalSet(own);
      if (showLocal) {
        // No outbox row for an untouched op; progress and claims bring theirs.
        final known = {for (final q in own) q.id};
        for (final q in _localSet(own)) {
          if (known.contains(q.id)) continue;
          await dao.upsertWeeklyQuest(_toCompanion(q), enqueueSync: false);
        }
      }
      _setWeek(showLocal
          ? _localSet(own)
          : [for (final q in own) if (!LocalWeeklyOps.isLocalId(q.id)) q]);
    } catch (e) {
      _loadFailed = true;
      AppLogger.error('WeeklyQuestService: loading this week failed', e);
      notifyListeners();
    }
  }

  /// Forgets what is in memory, like a restart. Drift keeps everything.
  @visibleForTesting
  void forget() {
    _quests = [];
    _loadFailed = false;
  }

  void _setWeek(List<WeeklyQuest> quests) {
    _quests = quests;
    _hydratedUserId = ApiService().currentUserId;
    _loadFailed = false;
    notifyListeners();
  }

  static bool _isTouched(WeeklyQuest q) =>
      q.currentProgress > 0 || q.isCompleted || q.claimedReward;

  /// Same rule as the daily set: the backend's as soon as it is here, unless
  /// the pilot already worked on the local one. A set claimed on another device
  /// wins over local progress, so its rewards aren't paid again.
  static bool _showsLocalSet(Iterable<WeeklyQuest> known) {
    final backend = known.where((q) => !LocalWeeklyOps.isLocalId(q.id));
    if (backend.isEmpty) return true;
    final local = known.where((q) => LocalWeeklyOps.isLocalId(q.id));
    return local.any((q) => q.claimedReward) ||
        (local.any(_isTouched) && !backend.any((q) => q.claimedReward));
  }

  /// This week's five local ops, with whatever [known] has of them.
  static List<WeeklyQuest> _localSet(List<WeeklyQuest> known) => [
        for (final fresh in LocalWeeklyOps.forWeek(DateTime.now()))
          known.firstWhere((q) => q.id == fresh.id, orElse: () => fresh),
      ];

  /// Pull-to-refresh entry point: this week's set from Drift, then the
  /// backend's on top when there is one. A failed request or an empty answer
  /// leaves the list as it is.
  Future<void> refresh() async {
    await ensureWeek();
    if (!ApiService().isAuthenticated) return;
    _isLoading = true;
    notifyListeners();
    try {
      final body = await ApiService().getCurrentWeeklyQuestsRemote();
      if (body == null) return;
      final raw = body['quests'] ?? body['weekly_quests'] ?? body['data'];
      if (raw is! List) {
        AppLogger.warning(
          'WeeklyQuestService.refresh: missing quests list in response',
        );
        return;
      }

      final parsed = <WeeklyQuest>[];
      for (final entry in raw) {
        if (entry is! Map<String, dynamic>) continue;
        try {
          parsed.add(WeeklyQuest.fromJson(entry));
        } catch (e) {
          AppLogger.warning(
            'WeeklyQuestService.refresh: skipping malformed entry: $e',
          );
        }
      }

      await setQuestsFromBackend(parsed);
      _lastSuccessfulRefresh = DateTime.now();
    } catch (e) {
      AppLogger.error('WeeklyQuestService.refresh errored', e);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Puts the backend's ops in place, on top of what this device already knows
  /// about them. Keeps the current set when the backend has none for this local
  /// week (its week turns at UTC midnight) or the pilot is already working on
  /// the local one.
  Future<void> setQuestsFromBackend(List<WeeklyQuest> fromBackend) async {
    final ops = [for (final q in fromBackend) if (_isThisWeek(q.weekStartDate)) q];
    if (ops.isEmpty) return;
    await ensureWeek();
    // Throws when Drift can't be read: with unknown claims, taking the set over
    // could pay them again.
    final rows = await _storageService.gameDao
        .getWeeklyQuestsForWeek(reference: DateTime.now());

    // Memory can be a moment ahead of Drift. No await between here and the
    // switch, so progress can't slip in between.
    final known = [
      for (final r in rows) if (_isThisWeek(r.weekStartDate)) _fromRow(r),
      if (hasThisWeek) ..._quests,
    ];
    if (known.any((q) => LocalWeeklyOps.isLocalId(q.id) && _isTouched(q)) &&
        _showsLocalSet([...known, ...ops])) {
      return;
    }
    _setWeek([
      for (final q in ops) known.where((k) => k.id == q.id).fold(q, _merge),
    ]);

    // enqueueSync: false: any client-ahead delta already carries its own
    // outbox row from reportProgressBatch.
    for (final q in _quests) {
      await _storageService.gameDao
          .upsertWeeklyQuest(_toCompanion(q), enqueueSync: false);
    }
  }

  /// The backend's copy with this device's own knowledge: MAX on the monotonic
  /// progress (offline gains win), OR on completed / claimed.
  static WeeklyQuest _merge(WeeklyQuest backend, WeeklyQuest own) {
    final progress = max(own.currentProgress, backend.currentProgress);
    final claimed = backend.claimedReward || own.claimedReward;
    return backend.copyWith(
      currentProgress: progress,
      isCompleted: claimed ||
          backend.isCompleted ||
          own.isCompleted ||
          progress >= backend.targetValue,
      claimedReward: claimed,
      completedAt: own.completedAt,
    );
  }

  /// Single-type progress increment — used when only one quest type can
  /// possibly match the event. Most game-end paths use the batch variant.
  Future<void> reportProgress({
    required WeeklyQuestType type,
    required int incrementBy,
    String? gameMode,
  }) async {
    if (incrementBy <= 0) return;
    await reportProgressBatch([
      (type: type, incrementBy: incrementBy, gameMode: gameMode),
    ]);
  }

  /// Batched per-game progress events. Offline-first: the canonical write
  /// is Drift (which enqueues a sync_outbox row), so progress survives an
  /// app-kill or offline window and the SyncEngine pushes the live snapshot
  /// to the backend's UserWeeklyQuestClaim mirror on the next online tick.
  /// The in-memory list is updated optimistically so the UI reflects the
  /// gain immediately.
  Future<void> reportProgressBatch(
    List<({WeeklyQuestType type, int incrementBy, String? gameMode})> updates,
  ) async {
    final positive = updates.where((u) => u.incrementBy > 0).toList();
    if (positive.isEmpty) return;
    if (!hasThisWeek) await ensureWeek();

    // 1. Optimistic in-memory update — apply the deltas so the user sees the
    //    bump right away, and collect the quests that actually changed.
    final changed = <String, WeeklyQuest>{};
    for (final u in positive) {
      for (final q
          in _applyLocalProgress(u.type, u.incrementBy, gameMode: u.gameMode)) {
        changed[q.id] = q; // last state wins if several updates touch one quest
      }
    }
    notifyListeners();
    if (changed.isEmpty) return;

    // 2. Canonical write: persist each changed quest to Drift. upsertWeeklyQuest
    //    enqueues a weekly_quest_claim outbox row in the same transaction, so
    //    the SyncEngine drains it and pushes the snapshot when online. This is
    //    the offline-durable source of truth — no SharedPreferences, no direct
    //    API dependency for the write to land.
    for (final quest in changed.values) {
      try {
        await _storageService.gameDao.upsertWeeklyQuest(_toCompanion(quest));
      } catch (e) {
        AppLogger.error(
          'WeeklyQuestService.reportProgressBatch: Drift persist failed',
          e,
        );
      }
    }

    // 3. Best-effort duplicate signal to the legacy /weekly-quests/progress
    //    endpoint, which keeps the gameplay-side UserWeeklyQuest table warm.
    //    NOT the canonical path (that's Drift + outbox above) — purely a
    //    redundant nudge, safely skipped when offline / unauthenticated.
    //    Skipped for a local set too: it would fill the backend's ops, which
    //    another device could then claim on top of these.
    if (ApiService().isAuthenticated && !_isLocalSet) {
      try {
        await ApiService().updateWeeklyQuestProgressBatch(
          positive
              .map((u) => {
                    'type': u.type.apiValue,
                    'increment_by': u.incrementBy,
                    if (u.gameMode != null) 'game_mode': u.gameMode,
                  })
              .toList(),
        );
      } catch (e) {
        AppLogger.error(
          'WeeklyQuestService.reportProgressBatch: legacy progress push errored',
          e,
        );
      }
    }
  }

  bool get _isLocalSet => _quests.any((q) => LocalWeeklyOps.isLocalId(q.id));

  /// Applies the delta to matching in-memory quests and returns the quests
  /// that actually changed, so the caller can persist exactly those to Drift.
  List<WeeklyQuest> _applyLocalProgress(WeeklyQuestType type, int incrementBy,
      {String? gameMode}) {
    final changed = <WeeklyQuest>[];
    for (int i = 0; i < _quests.length; i++) {
      final quest = _quests[i];
      if (quest.type != type) continue;
      if (quest.isCompleted) continue;
      if (type == WeeklyQuestType.gameMode &&
          quest.requiredGameMode != null &&
          gameMode != null &&
          GameMode.tryFromWire(quest.requiredGameMode) !=
              GameMode.tryFromWire(gameMode)) {
        continue;
      }

      int newProgress;
      if (type == WeeklyQuestType.score || type == WeeklyQuestType.survival) {
        // Max-wins semantics for high-water-mark quest types.
        newProgress = incrementBy > quest.currentProgress
            ? incrementBy
            : quest.currentProgress;
      } else {
        newProgress = quest.currentProgress + incrementBy;
      }
      final isNowCompleted = newProgress >= quest.targetValue;

      // Skip no-op updates (e.g. a lower score for a max-wins quest) so we
      // don't churn the Drift row / sync outbox for nothing.
      if (newProgress == quest.currentProgress &&
          isNowCompleted == quest.isCompleted) {
        continue;
      }

      final updated = quest.copyWith(
        currentProgress: newProgress,
        isCompleted: isNowCompleted,
      );
      _quests[i] = updated;
      changed.add(updated);
    }
    return changed;
  }

  /// Claim a completed quest. Writes the row to Drift (the sync engine
  /// drains it to the backend's UserWeeklyQuestClaim), credits coins +
  /// battle-pass XP via the in-app cubits, and returns true on success.
  Future<bool> claimReward(String questId) async {
    if (!hasThisWeek) {
      // Monday came with last week's set still in memory.
      await ensureWeek();
      return false;
    }
    final index = _quests.indexWhere((q) => q.id == questId);
    if (index < 0) return false;

    final quest = _quests[index];
    if (!quest.isCompleted || quest.claimedReward) return false;

    final claimed = quest.copyWith(
      claimedReward: true,
      completedAt: quest.completedAt ?? DateTime.now(),
    );
    _quests[index] = claimed;
    await _persistClaim(claimed);

    // Optimistic credit — the backend's /weekly-quests/claim endpoint is
    // the authoritative source for the actual coin transfer, but we
    // credit locally so the UI doesn't lag waiting on the network.
    if (claimed.coinReward > 0 && GetIt.I.isRegistered<CoinsCubit>()) {
      await GetIt.I<CoinsCubit>().earnCoins(
        CoinEarningSource.dailyChallenge, // closest existing source
        customAmount: claimed.coinReward,
        itemName: claimed.title,
      );
    }

    _grantBattlePassXp(claimed.battlePassXpReward);

    // Server-side acknowledgement — fire-and-forget. If the server
    // disagrees (already claimed elsewhere, expired, etc.) the next
    // refresh will reconcile the local state. It knows nothing of local ops:
    // their claim travels through the outbox alone.
    if (ApiService().isAuthenticated && !LocalWeeklyOps.isLocalId(claimed.id)) {
      unawaited(ApiService().claimWeeklyQuestRewardRemote(claimed.id));
    }

    notifyListeners();
    return true;
  }

  Future<void> _persistClaim(WeeklyQuest quest) async {
    try {
      await _storageService.gameDao.upsertWeeklyQuest(
        _toCompanion(quest),
      );
    } catch (e) {
      AppLogger.error('Error persisting claimed weekly quest to Drift', e);
    }
  }

  void _grantBattlePassXp(int xp) {
    if (xp <= 0) return;
    if (!GetIt.I.isRegistered<BattlePassCubit>()) return;
    final cubit = GetIt.I<BattlePassCubit>();
    // bufferXP source is a free-form string used for analytics/audit;
    // mirrors the daily_challenge source string used elsewhere.
    cubit.bufferXP(xp, source: 'weekly_quest');
    cubit.flushXP();
  }

  // ---------------------------------------------------------------------------
  // Drift <-> model conversions
  // ---------------------------------------------------------------------------

  static WeeklyQuest _fromRow(db.WeeklyQuest row) {
    final type = WeeklyQuestType.fromString(row.questType);
    return WeeklyQuest(
      id: row.questId,
      weekStartDate: row.weekStartDate,
      type: type,
      difficulty: LocalWeeklyOps.difficultyOf(type, row.targetValue),
      title: row.title,
      description: row.description,
      targetValue: row.targetValue,
      currentProgress: row.currentProgress,
      isCompleted: row.isCompleted,
      claimedReward: row.claimedReward,
      coinReward: row.coinReward,
      battlePassXpReward: row.battlePassXpReward,
      completedAt: row.completedAt,
    );
  }

  db.WeeklyQuestsCompanion _toCompanion(WeeklyQuest q) {
    return db.WeeklyQuestsCompanion(
      questId: Value(q.id),
      questType: Value(q.type.apiValue),
      title: Value(q.title),
      description: Value(q.description),
      currentProgress: Value(q.currentProgress),
      targetValue: Value(q.targetValue),
      coinReward: Value(q.coinReward),
      battlePassXpReward: Value(q.battlePassXpReward),
      isCompleted: Value(q.isCompleted),
      claimedReward: Value(q.claimedReward),
      weekStartDate: Value(q.weekStartDate),
      completedAt: Value(q.completedAt),
    );
  }
}
