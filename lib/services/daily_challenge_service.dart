import 'dart:async';
import 'dart:math' show max;
import 'package:cosmo_strike_flutter_app/services/analytics/analytics_facade.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:get_it/get_it.dart';
import 'package:cosmo_strike_flutter_app/data/database/app_database.dart' as db;
import 'package:cosmo_strike_flutter_app/models/battle_pass.dart';
import 'package:cosmo_strike_flutter_app/models/daily_challenge.dart';
import 'package:cosmo_strike_flutter_app/models/ship_coins.dart';
import 'package:cosmo_strike_flutter_app/models/weekly_quest.dart' show WeeklyQuestType;
import 'package:cosmo_strike_flutter_app/presentation/bloc/coins/coins_cubit.dart';
import 'package:cosmo_strike_flutter_app/presentation/bloc/premium/battle_pass_cubit.dart';
import 'package:cosmo_strike_flutter_app/services/api_service.dart';
import 'package:cosmo_strike_flutter_app/services/directive_streak.dart';
import 'package:cosmo_strike_flutter_app/services/local_directives.dart';
import 'package:cosmo_strike_flutter_app/services/storage_service.dart';
import 'package:cosmo_strike_flutter_app/services/weekly_quest_service.dart';
import 'package:cosmo_strike_flutter_app/utils/logger.dart';
import 'package:cosmo_strike_flutter_app/utils/constants.dart' show GameMode;

/// Daily challenges service.
///
/// Every pilot always has a set for today, straight from Drift ([ensureToday]):
/// the backend's when it is on the device, else a client-side one from
/// [LocalDirectives]. The backend's set (`GET /daily-challenges`,
/// [refreshChallenges]) takes over when it arrives, unless the local set
/// already has progress, a claim or a swap: then the local set stays for the
/// rest of the day, so a day's rewards can never be collected from two sets.
///
/// Offline-first: both progress AND claims are written to Drift, which
/// enqueues a `dailyChallengeClaim` sync_outbox row in the same
/// transaction. So in-session progress survives an app-kill / offline
/// window, and the SyncEngine pushes the live snapshot (progress + claim
/// state) to the backend's UserDailyChallengeClaims mirror on the next
/// online tick. The in-memory list is the optimistic UI mirror that the
/// screen renders; the next backend refresh reconciles it.
class DailyChallengeService extends ChangeNotifier {
  static final DailyChallengeService _instance =
      DailyChallengeService._internal();
  factory DailyChallengeService() => _instance;
  DailyChallengeService._internal();

  final StorageService _storageService = StorageService();

  // Flat coin + XP bonus granted exactly once on the day the player
  // completes every daily challenge. Persisted as a synthetic
  // [DailyChallenge] row in Drift (id = 'all_complete_bonus_$YYYY-MM-DD')
  // so the existing dailyChallengeClaim sync push carries it to the
  // backend mirror automatically — no new outbox dataType needed.
  static const int allCompleteBonusCoins = 50;
  static const int allCompleteBonusXp = 100;

  List<DailyChallenge> _challenges = [];
  int _completedCount = 0;
  int _totalCount = 0;
  bool _allCompleted = false;
  bool _bonusClaimedToday = false;
  // ignore: prefer_final_fields
  bool _isLoading = false;
  String? _lastLoadDate;

  /// The user the list was read for: another account must not see it.
  String? _hydratedUserId;
  Future<void>? _ensuring;
  bool _loadFailed = false;
  // Guards the one-time expired-row cleanup so the periodic re-initialize
  // (preload + screen open) doesn't issue a delete every time.
  bool _didCleanupExpired = false;

  List<DailyChallenge> get challenges => _challenges;
  int get completedCount => _completedCount;
  int get totalCount => _totalCount;
  bool get allCompleted => _allCompleted;
  int get bonusCoins => allCompleteBonusCoins;
  int get bonusXp => allCompleteBonusXp;
  bool get isBonusClaimed => _bonusClaimedToday;
  bool get isLoading => _isLoading;

  /// The local database could not be read: the only way to have no set.
  bool get loadFailed => _loadFailed && _challenges.isEmpty;

  /// Whether the list in memory is today's.
  bool get hasToday =>
      _challenges.isNotEmpty &&
      _lastLoadDate == _todayKey() &&
      _hydratedUserId == ApiService().currentUserId;

  // ---- Daily streak (days in a row with >= 1 completed directive) --------
  // Derived from the retained Drift history (completed rows are kept for
  // [DirectiveStreak.historyWindow] by the startup cleanup). The past run
  // (ending yesterday) is read from Drift by [refreshStreak]; today is live
  // from the in-memory set so a completion lands in the streak immediately.
  int _pastStreak = 0;
  bool _securedTodayInDb = false;
  String? _streakComputedFor;

  static String _todayKey() => DateTime.now().toIso8601String().split('T')[0];

  /// Whether at least one of TODAY's directives is completed.
  bool get streakSecuredToday {
    final today = _todayKey();
    final liveToday = _lastLoadDate == today && _completedCount > 0;
    final dbToday = _streakComputedFor == today && _securedTodayInDb;
    return liveToday || dbToday;
  }

  /// Days in a row (local calendar) the pilot completed at least one
  /// directive. Still counts up to yesterday while today is unsecured.
  int get streakDays {
    // A past run computed on an earlier day is stale (it misses that day);
    // show it until [refreshStreak] recomputes rather than double counting.
    if (_streakComputedFor != _todayKey()) return _pastStreak;
    return _pastStreak + (streakSecuredToday ? 1 : 0);
  }

  /// Recompute the streak's past run from Drift. Cheap (one indexed query);
  /// called by [initialize] and by the Directives goal panel on open and at
  /// the daily rollover.
  Future<void> refreshStreak() async {
    try {
      final now = DateTime.now();
      final days = await _storageService.gameDao.getCompletedChallengeDays(
        since: now.subtract(DirectiveStreak.historyWindow),
      );
      _pastStreak = DirectiveStreak.pastRun(days, now);
      _securedTodayInDb = DirectiveStreak.securedToday(days, now);
      _streakComputedFor = _todayKey();
      notifyListeners();
    } catch (e) {
      AppLogger.error('DailyChallengeService.refreshStreak failed', e);
    }
  }

  /// Whether the all-complete bonus can be claimed right now.
  bool get isBonusClaimable =>
      _allCompleted && !_bonusClaimedToday && _totalCount > 0;

  /// Explicit "Claim bonus" path for the Directives goal panel: claims any
  /// directive rewards still outstanding (the existing claim-all path, which
  /// already auto-credits the bonus) and then credits the bonus itself if it
  /// is still pending (e.g. every directive was claimed but the bonus write
  /// failed earlier). Returns true when this call moved the bonus from
  /// unclaimed to claimed.
  Future<bool> claimAllCompleteBonus() async {
    if (await _rolledOver() || !isBonusClaimable) return false;
    await claimAllRewards();
    await _tryAutoClaimAllCompleteBonus();
    notifyListeners();
    return _bonusClaimedToday;
  }

  bool get hasUnclaimedRewards =>
      _challenges.any((c) => c.isCompleted && !c.claimedReward) ||
      (_allCompleted && !_bonusClaimedToday);

  int get unclaimedRewardsCount =>
      _challenges.where((c) => c.isCompleted && !c.claimedReward).length;

  Future<void> initialize() async {
    try {
      // Prune yesterday's expired rows once per session so the Drift table
      // doesn't grow unbounded over months of play.
      if (!_didCleanupExpired) {
        _didCleanupExpired = true;
        // Completed rows are kept (hidden from today's set) as the streak
        // history; everything else expired is pruned.
        await _storageService.gameDao.cleanupExpiredChallenges(
          keepCompletedFor: DirectiveStreak.historyWindow,
        );
      }
    } catch (e) {
      AppLogger.error('DailyChallengeService: cleanup failed', e);
    }
    await _load();
    await refreshStreak();
  }

  /// Makes sure the list is today's set for this user. Reads only Drift.
  Future<void> ensureToday() async {
    if (!hasToday) await _load();
  }

  Future<void> _load() => _ensuring ??=
      _loadToday().whenComplete(() => _ensuring = null);

  /// Midnight passed with yesterday's set still in memory: load today's, and
  /// tell the caller its tap was meant for a set that is gone.
  Future<bool> _rolledOver() async {
    if (hasToday) return false;
    await ensureToday();
    return true;
  }

  Future<void> _loadToday() async {
    try {
      final dao = _storageService.gameDao;
      var rows = await dao.getTodaysChallenges();
      if (_showsLocalSet(rows)) {
        // Fill the places that have no row yet (all three on a new day). No
        // outbox row for an untouched one; progress and claims bring their own.
        final known = {for (final r in rows) r.challengeId};
        final missing = _localSet(rows).where((c) => !known.contains(c.id)).toList();
        for (final c in missing) {
          await dao.upsertDailyChallenge(_toCompanion(c), enqueueSync: false);
        }
        if (missing.isNotEmpty) rows = await dao.getTodaysChallenges();
      }
      _show(rows);
    } catch (e) {
      _loadFailed = true;
      AppLogger.error('DailyChallengeService: loading today failed', e);
      notifyListeners();
    }
  }

  void _show(List<db.DailyChallenge> rows) {
    _setToday(
      _showsLocalSet(rows)
          ? _localSet(rows)
          : [for (final r in rows) if (_isBackendRow(r)) _fromRow(r)],
      bonusClaimed: _bonusClaimedIn(rows),
    );
  }

  /// Forgets what is in memory, like a restart. Drift keeps everything.
  @visibleForTesting
  void forget() {
    _challenges = [];
    _lastLoadDate = null;
    _loadFailed = false;
  }

  void _setToday(List<DailyChallenge> challenges, {required bool bonusClaimed}) {
    _challenges = challenges;
    _totalCount = challenges.length;
    _completedCount = challenges.where((c) => c.isCompleted).length;
    _allCompleted = _completedCount == _totalCount && _totalCount > 0;
    _bonusClaimedToday = bonusClaimed;
    _lastLoadDate = _todayKey();
    _hydratedUserId = ApiService().currentUserId;
    _loadFailed = false;
    notifyListeners();
  }

  static bool _bonusClaimedIn(Iterable<db.DailyChallenge> rows) => rows
      .any((r) => r.challengeId == _todayBonusId() && r.rewardClaimed);

  /// A catalog row from the backend (not the synthetic bonus row).
  static bool _isBackendRow(db.DailyChallenge r) =>
      !LocalDirectives.isLocalId(r.challengeId) &&
      ChallengeType.tryParse(r.challengeType) != null;

  static bool _isTouched(DailyChallenge c) =>
      c.currentProgress > 0 ||
      c.isCompleted ||
      c.claimedReward ||
      LocalDirectives.swapsOf(c.id) > 0;

  /// Which set today belongs to: the backend's as soon as it is here, unless
  /// the pilot already worked on the local one. A set claimed on another
  /// device wins over local progress, so its rewards aren't paid again.
  static bool _showsLocalSet(List<db.DailyChallenge> rows) {
    final backend = rows.where(_isBackendRow);
    if (backend.isEmpty) return true;
    final local = _localSet(rows);
    if (!local.any(_isTouched)) return false;
    return local.any((c) => c.claimedReward) ||
        !backend.any((r) => r.rewardClaimed);
  }

  /// Today's local set as far as [rows] know it, one directive per difficulty.
  /// After a swap the newest one counts; a finished one always stays.
  static List<DailyChallenge> _localSet(List<db.DailyChallenge> rows) {
    final today = DateTime.now();
    int rank(DailyChallenge c) => c.claimedReward
        ? 2000
        : (c.isCompleted ? 1000 : 0) + LocalDirectives.swapsOf(c.id);
    return [
      for (final fresh in LocalDirectives.forDay(today))
        [
          for (final r in rows)
            if (LocalDirectives.slotOf(r.challengeId, today) ==
                    fresh.difficulty &&
                ChallengeType.tryParse(r.challengeType) != null)
              _fromRow(r),
        ].fold(fresh, (best, c) => rank(c) >= rank(best) ? c : best),
    ];
  }

  static DailyChallenge _fromRow(db.DailyChallenge row) {
    // A row restored from the backend lacks these three.
    final local = LocalDirectives.byId(row.challengeId);
    return DailyChallenge(
      id: row.challengeId,
      title: row.title,
      description: row.description,
      type: ChallengeType.tryParse(row.challengeType)!,
      difficulty: local?.difficulty ??
          ChallengeDifficulty.fromString(row.difficulty ?? 'medium'),
      targetValue: row.targetProgress,
      currentProgress: row.currentProgress,
      isCompleted: row.isCompleted,
      coinReward: row.rewardCoins,
      xpReward: row.rewardXp > 0 ? row.rewardXp : (local?.xpReward ?? 0),
      requiredGameMode: row.requiredGameMode ?? local?.requiredGameMode,
      claimedReward: row.rewardClaimed,
    );
  }

  /// Whether [c] can be swapped: only unfinished directives of a local set.
  /// Backend ones stay, the server and other devices know them by their id.
  bool canSwap(DailyChallenge c) =>
      hasToday &&
      !c.isCompleted &&
      !c.claimedReward &&
      LocalDirectives.swapFor(c.id) != null;

  /// Replaces the unfinished local directive [id] by another one of the same
  /// difficulty and returns it. The new one starts at zero and takes the old
  /// one's place, so a day still pays three directives.
  Future<DailyChallenge?> swapDirective(String id) async {
    await ensureToday();
    final slot = LocalDirectives.slotOf(id, DateTime.now());
    if (slot == null) return null;
    try {
      final dao = _storageService.gameDao;
      final rows = await dao.getTodaysChallenges();
      final current = _localSet(rows).firstWhere((c) => c.difficulty == slot);
      final next =
          current.isCompleted ? null : LocalDirectives.swapFor(current.id);
      if (next == null) return null;
      await dao.upsertDailyChallenge(_toCompanion(next));
      _show(await dao.getTodaysChallenges());
      return next;
    } catch (e) {
      AppLogger.error('DailyChallengeService: swap failed', e);
      return null;
    }
  }

  /// Whether the backend's day (UTC) is the pilot's day right now. Near
  /// midnight it serves yesterday's or tomorrow's set, which would pay a second
  /// set on one local day, so that one is left alone. Overridable for tests.
  static bool Function() isBackendDayToday = _defaultIsBackendDayToday;

  static bool _defaultIsBackendDayToday() {
    final now = DateTime.now();
    return now.day == now.toUtc().day;
  }

  /// Today's set from Drift, then the backend's on top when there is one. A
  /// failed request or an empty answer leaves the list as it is.
  Future<void> refreshChallenges() async {
    await ensureToday();
    if (!ApiService().isAuthenticated || !isBackendDayToday()) return;
    _isLoading = true;
    notifyListeners();
    try {
      final body = await ApiService().getTodaysChallengesRemote();
      if (body == null) return;
      final raw = body['challenges'];
      if (raw is! List) {
        AppLogger.warning(
          'DailyChallengeService.refreshChallenges: missing challenges list',
        );
        return;
      }
      final parsed = <DailyChallenge>[];
      for (final entry in raw) {
        if (entry is! Map<String, dynamic>) continue;
        try {
          final challenge = DailyChallenge.fromJson(entry);
          // Reject nonsensical definitions (a non-positive target is
          // unwinnable; negative rewards would mis-credit). Skip rather than
          // surface an impossible challenge.
          if (challenge.targetValue <= 0 ||
              challenge.coinReward < 0 ||
              challenge.xpReward < 0) {
            AppLogger.warning(
              'DailyChallengeService.refreshChallenges: skipping invalid '
              'challenge ${challenge.id} '
              '(target=${challenge.targetValue}, coins=${challenge.coinReward})',
            );
            continue;
          }
          parsed.add(challenge);
        } catch (e) {
          AppLogger.warning(
            'DailyChallengeService.refreshChallenges: skipping malformed entry: $e',
          );
        }
      }
      await setChallengesFromBackend(parsed);
    } catch (e) {
      AppLogger.error('DailyChallengeService.refreshChallenges errored', e);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Puts the backend's set for today in place, on top of what this device
  /// already knows about it. Keeps the current set when [fromBackend] is empty
  /// or the pilot is already working on the local one (unless another device
  /// already claimed from the backend's: one day pays one set).
  Future<void> setChallengesFromBackend(
    List<DailyChallenge> fromBackend,
  ) async {
    if (fromBackend.isEmpty) return;
    await ensureToday();
    final List<db.DailyChallenge> rows;
    try {
      rows = await _storageService.gameDao.getTodaysChallenges();
    } catch (e) {
      // Unknown claims: taking the set over could pay them again.
      AppLogger.error('DailyChallengeService: reading today failed', e);
      return;
    }
    // Memory can be a moment ahead of Drift. No await between here and the
    // switch, so progress can't slip in between.
    final shown = hasToday ? _challenges : const <DailyChallenge>[];
    final local = [
      ..._localSet(rows),
      ...shown.where((c) => LocalDirectives.isLocalId(c.id)),
    ];
    final paidElsewhere = fromBackend.any((c) => c.claimedReward) ||
        rows.any((r) => _isBackendRow(r) && r.rewardClaimed);
    if (local.any((c) => c.claimedReward) ||
        (local.any(_isTouched) && !paidElsewhere)) {
      return;
    }

    final known = <DailyChallenge>[
      for (final r in rows) if (_isBackendRow(r)) _fromRow(r),
      ...shown,
    ];
    _setToday(
      [
        for (final c in fromBackend)
          known.where((k) => k.id == c.id).fold(c, _merge),
      ],
      bonusClaimed: _bonusClaimedIn(rows) || (hasToday && _bonusClaimedToday),
    );

    // enqueueSync: false: any client-ahead delta already carries its own
    // outbox row from updateProgress.
    for (final c in _challenges) {
      try {
        await _storageService.gameDao
            .upsertDailyChallenge(_toCompanion(c), enqueueSync: false);
      } catch (e) {
        AppLogger.error('DailyChallengeService: refresh persist failed', e);
      }
    }
  }

  /// The backend's copy with this device's own knowledge: MAX on the monotonic
  /// progress (offline gains win), OR on completed / claimed.
  static DailyChallenge _merge(DailyChallenge backend, DailyChallenge own) {
    final progress = max(own.currentProgress, backend.currentProgress);
    final claimed = backend.claimedReward || own.claimedReward;
    return backend.copyWith(
      currentProgress: progress,
      isCompleted: claimed ||
          backend.isCompleted ||
          own.isCompleted ||
          progress >= backend.targetValue,
      claimedReward: claimed,
    );
  }

  /// Synthetic challenge id for today's all-complete bonus. Local-day
  /// anchored so a new day creates a new claim row even if the user
  /// completed yesterday's challenges. Stays stable across app launches
  /// within the same calendar day.
  static String _todayBonusId() {
    final today = DateTime.now();
    final y = today.year.toString().padLeft(4, '0');
    final m = today.month.toString().padLeft(2, '0');
    final d = today.day.toString().padLeft(2, '0');
    return 'all_complete_bonus_$y-$m-$d';
  }

  /// Auto-credit the all-complete bonus on the first claim that lands
  /// after every daily challenge is completed. Idempotent — the Drift
  /// upsert + the in-memory flag guarantee at-most-once per local day.
  Future<void> _tryAutoClaimAllCompleteBonus() async {
    if (!_allCompleted || _bonusClaimedToday) return;
    if (_totalCount == 0) return; // sanity: never bonus on an empty set

    // Claim the in-memory guard *synchronously*, before any await. Dart is
    // single-threaded, so setting the flag here closes the interleaving window
    // where two near-simultaneous claims both pass the guard above and each
    // credit the bonus. Reset it if the write fails so a retry can recover.
    _bonusClaimedToday = true;
    try {
      final today = DateTime.now();
      final startOfDay = DateTime(today.year, today.month, today.day);
      final endOfDay = startOfDay.add(const Duration(days: 1));
      final bonusId = _todayBonusId();

      // Durable idempotency: if a claimed bonus row already exists in Drift
      // (e.g. another device synced it in, or a prior session), don't
      // re-credit — just keep the flag set.
      final existingBonus = await _storageService.gameDao.getTodaysChallenges();
      final alreadyClaimed = existingBonus.any(
        (r) => r.challengeId == bonusId && r.rewardClaimed,
      );
      if (alreadyClaimed) {
        AppLogger.info('All-challenges bonus already claimed (bonusId=$bonusId)');
        return;
      }

      // Drift gate + sync push in one shot. The existing
      // dailyChallengeClaim outbox dataType carries this row to the
      // backend's UserDailyChallengeClaims mirror table, so the
      // dashboard sees the bonus as a regular claimed row and other
      // devices pick it up on their next pull.
      await _storageService.gameDao.upsertDailyChallenge(
        db.DailyChallengesCompanion(
          challengeId: Value(bonusId),
          challengeType: const Value('bonus'),
          title: const Value('All Challenges Bonus'),
          description: const Value(
            'Completed every daily challenge today.',
          ),
          currentProgress: const Value(1),
          targetProgress: const Value(1),
          rewardCoins: const Value(allCompleteBonusCoins),
          rewardXp: const Value(allCompleteBonusXp),
          isCompleted: const Value(true),
          rewardClaimed: const Value(true),
          challengeDate: Value(startOfDay),
          expiresAt: Value(endOfDay),
          completedAt: Value(today),
        ),
      );

      if (GetIt.I.isRegistered<CoinsCubit>()) {
        await GetIt.I<CoinsCubit>().earnCoins(
          CoinEarningSource.dailyChallenge,
          customAmount: allCompleteBonusCoins,
          itemName: 'All Challenges Bonus',
          metadata: {'bonus_id': bonusId},
        );
      }

      // Grant the dedicated all-complete bonus XP (not the per-challenge
      // 'daily_challenge' amount, which is far smaller). bonusXp == 100.
      if (GetIt.I.isRegistered<BattlePassCubit>()) {
        final cubit = GetIt.I<BattlePassCubit>();
        cubit.bufferXP(allCompleteBonusXp, source: 'all_complete_bonus');
        cubit.flushXP();
      }

      AppLogger.info(
        'All-challenges bonus auto-claimed: +$allCompleteBonusCoins coins '
        '(bonusId=$bonusId)',
      );
    } catch (e) {
      // Roll back the guard so a later claim attempt can retry the credit.
      _bonusClaimedToday = false;
      AppLogger.error('Failed to auto-claim all-complete bonus', e);
    }
  }

  /// Update progress for a specific challenge type. Offline-first: the
  /// in-memory list is updated optimistically and the changed challenges
  /// are persisted to Drift (which enqueues a sync_outbox row), so the
  /// gain survives an app-kill / offline window and reaches the backend
  /// mirror via the SyncEngine.
  Future<void> updateProgress(
    ChallengeType type,
    int value, {
    String? gameMode,
  }) async {
    await updateProgressBatch([(type: type, value: value, gameMode: gameMode)]);
  }

  /// Batched per-game progress update.
  Future<void> updateProgressBatch(
    List<({ChallengeType type, int value, String? gameMode})> updates,
  ) async {
    if (updates.isEmpty) return;
    if (!hasToday) await ensureToday();
    final changed = <String, DailyChallenge>{};
    for (final update in updates) {
      if (update.value <= 0) continue;
      for (final c in _updateLocalProgress(update.type, update.value,
          gameMode: update.gameMode)) {
        changed[c.id] = c; // last state wins if updates touch the same one
      }
    }
    notifyListeners();
    final cleared = changed.values.where((c) => c.isCompleted).length;
    if (cleared > 0) unawaited(_reportToWeeklyOps(cleared));
    await _persistProgress(changed.values);
  }

  /// "Clear 3 Daily Directives this week" counts here; nothing else reports it.
  Future<void> _reportToWeeklyOps(int cleared) async {
    final weekly = WeeklyQuestService();
    await weekly.initialize();
    await weekly.reportProgress(
      type: WeeklyQuestType.dailyChallengesCompleted,
      incrementBy: cleared,
    );
  }

  /// Applies the delta to matching in-memory challenges and returns the
  /// ones that actually changed, so the caller can persist exactly those.
  List<DailyChallenge> _updateLocalProgress(ChallengeType type, int value,
      {String? gameMode}) {
    final changed = <DailyChallenge>[];
    for (int i = 0; i < _challenges.length; i++) {
      final challenge = _challenges[i];

      if (challenge.type != type) continue;
      if (challenge.isCompleted) continue;

      if (type == ChallengeType.gameMode &&
          challenge.requiredGameMode != null &&
          gameMode != null &&
          GameMode.tryFromWire(challenge.requiredGameMode) !=
              GameMode.tryFromWire(gameMode)) {
        continue;
      }

      int newProgress;
      if (type == ChallengeType.score || type == ChallengeType.survival) {
        // Take max value for score/survival — keep the user's actual peak
        // because "scored 230 against a 200 target" is a meaningful flex
        // worth preserving in the mirror.
        newProgress = value > challenge.currentProgress
            ? value
            : challenge.currentProgress;
      } else {
        // Cumulative challenges (games played, foods eaten, etc.) — cap at
        // target so the synced mirror doesn't end up with values like
        // "125 / 10" once the user keeps playing after the daily goal hits.
        // Overshoot has no semantic value here (challenge is done at first
        // crossing) and reads as a bug on the admin dashboard.
        final raw = challenge.currentProgress + value;
        newProgress =
            raw > challenge.targetValue ? challenge.targetValue : raw;
      }

      final isNowCompleted = newProgress >= challenge.targetValue;

      // Skip no-op updates (e.g. a lower score for a max-wins challenge) so
      // we don't churn the Drift row / sync outbox for nothing.
      if (newProgress == challenge.currentProgress &&
          isNowCompleted == challenge.isCompleted) {
        continue;
      }

      final updated = challenge.copyWith(
        currentProgress: newProgress,
        isCompleted: isNowCompleted,
      );
      _challenges[i] = updated;
      changed.add(updated);
      if (isNowCompleted && GetIt.I.isRegistered<AnalyticsFacade>()) {
        unawaited(GetIt.I<AnalyticsFacade>().trackDirectiveCompleted(type.name));
      }
    }

    _completedCount = _challenges.where((c) => c.isCompleted).length;
    _allCompleted = _completedCount == _totalCount && _totalCount > 0;
    return changed;
  }

  /// Persist changed challenges to Drift. upsertDailyChallenge enqueues a
  /// dailyChallengeClaim outbox row in the same transaction, so the
  /// SyncEngine drains it and pushes the snapshot when online. This is the
  /// offline-durable source of truth for in-progress challenges.
  Future<void> _persistProgress(Iterable<DailyChallenge> challenges) async {
    for (final c in challenges) {
      try {
        await _storageService.gameDao.upsertDailyChallenge(_toCompanion(c));
      } catch (e) {
        AppLogger.error(
          'DailyChallengeService: progress persist to Drift failed',
          e,
        );
      }
    }
  }

  /// Build a Drift companion from a challenge's current state. The day
  /// anchors (challengeDate / expiresAt) mirror [_persistClaim]; rewardClaimed
  /// and completedAt reflect the live challenge rather than being forced.
  db.DailyChallengesCompanion _toCompanion(DailyChallenge c) {
    final today = DateTime.now();
    final startOfDay = DateTime(today.year, today.month, today.day);
    final endOfDay = startOfDay.add(const Duration(days: 1));
    return db.DailyChallengesCompanion(
      challengeId: Value(c.id),
      challengeType: Value(c.type.apiValue),
      title: Value(c.title),
      description: Value(c.description),
      currentProgress: Value(c.currentProgress),
      targetProgress: Value(c.targetValue),
      rewardCoins: Value(c.coinReward),
      rewardXp: Value(c.xpReward),
      isCompleted: Value(c.isCompleted),
      rewardClaimed: Value(c.claimedReward),
      difficulty: Value(c.difficulty.name),
      requiredGameMode: Value(c.requiredGameMode),
      challengeDate: Value(startOfDay),
      expiresAt: Value(endOfDay),
      completedAt: c.isCompleted ? Value(today) : const Value.absent(),
    );
  }

  /// Claim a single completed challenge. Writes the row to Drift (the
  /// only thing that *does* get persisted locally), credits the coin
  /// reward, and grants battle-pass XP.
  Future<bool> claimReward(String challengeId) async {
    if (await _rolledOver()) return false;
    final index = _challenges.indexWhere((c) => c.id == challengeId);
    if (index < 0) return false;

    final challenge = _challenges[index];
    if (!challenge.isCompleted || challenge.claimedReward) return false;

    _challenges[index] = challenge.copyWith(claimedReward: true);
    await _persistClaim(_challenges[index]);

    if (challenge.coinReward > 0 && GetIt.I.isRegistered<CoinsCubit>()) {
      await GetIt.I<CoinsCubit>().earnCoins(
        CoinEarningSource.dailyChallenge,
        customAmount: challenge.coinReward,
        itemName: challenge.title,
      );
    }

    _grantBattlePassXp(['daily_challenge']);

    // If this claim made the user all-complete (or they already were
    // and this is the first claim since), credit the bonus too.
    await _tryAutoClaimAllCompleteBonus();

    notifyListeners();
    return true;
  }

  /// Claim every unclaimed-but-completed challenge in one go.
  Future<int> claimAllRewards() async {
    if (await _rolledOver()) return 0;
    final claimable = _challenges.where((c) => c.canClaim).toList();
    if (claimable.isEmpty) return 0;

    int totalClaimed = 0;
    for (final challenge in claimable) {
      final index = _challenges.indexWhere((c) => c.id == challenge.id);
      if (index < 0) continue;
      _challenges[index] = challenge.copyWith(claimedReward: true);
      await _persistClaim(_challenges[index]);
      totalClaimed += challenge.coinReward;
    }

    if (totalClaimed > 0 && GetIt.I.isRegistered<CoinsCubit>()) {
      await GetIt.I<CoinsCubit>().earnCoins(
        CoinEarningSource.dailyChallenge,
        customAmount: totalClaimed,
        itemName: 'Daily challenges',
      );
    }

    _grantBattlePassXp(
      List<String>.filled(claimable.length, 'daily_challenge'),
    );

    // Auto-claim the all-complete bonus if every challenge is done.
    await _tryAutoClaimAllCompleteBonus();

    notifyListeners();
    return totalClaimed;
  }

  Future<void> _persistClaim(DailyChallenge challenge) async {
    try {
      final today = DateTime.now();
      final startOfDay = DateTime(today.year, today.month, today.day);
      final endOfDay = startOfDay.add(const Duration(days: 1));
      await _storageService.gameDao.upsertDailyChallenge(
        db.DailyChallengesCompanion(
          challengeId: Value(challenge.id),
          challengeType: Value(challenge.type.apiValue),
          title: Value(challenge.title),
          description: Value(challenge.description),
          currentProgress: Value(challenge.currentProgress),
          targetProgress: Value(challenge.targetValue),
          rewardCoins: Value(challenge.coinReward),
          rewardXp: Value(challenge.xpReward),
          isCompleted: Value(challenge.isCompleted),
          rewardClaimed: const Value(true),
          difficulty: Value(challenge.difficulty.name),
          requiredGameMode: Value(challenge.requiredGameMode),
          challengeDate: Value(startOfDay),
          expiresAt: Value(endOfDay),
          completedAt: Value(today),
        ),
      );
    } catch (e) {
      AppLogger.error('Error persisting claimed challenge to Drift', e);
    }
  }

  /// Buffer + flush battle-pass XP for one or more claim sources.
  /// Fire-and-forget: failure here must not roll back the user-visible claim.
  void _grantBattlePassXp(List<String> sources) {
    if (sources.isEmpty) return;
    if (!GetIt.I.isRegistered<BattlePassCubit>()) return;
    final cubit = GetIt.I<BattlePassCubit>();
    for (final source in sources) {
      final xp = BattlePassXpSource.getXpForAction(source);
      if (xp > 0) cubit.bufferXP(xp, source: source);
    }
    cubit.flushXP();
  }

  /// Legacy entry point. In the offline-first build "sync" = re-fetch
  /// from the backend, so this is a thin alias for [refreshChallenges].
  Future<void> syncWithBackend() async {
    await refreshChallenges();
  }

  DailyChallenge? getChallengeById(String id) {
    try {
      return _challenges.firstWhere((c) => c.id == id);
    } catch (e) {
      return null;
    }
  }
}
