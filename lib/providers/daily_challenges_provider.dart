import 'dart:async';
import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:cosmo_strike_flutter_app/models/daily_challenge.dart';
import 'package:cosmo_strike_flutter_app/services/daily_challenge_service.dart';
import 'package:cosmo_strike_flutter_app/providers/providers.dart';

/// State for daily challenges data
class DailyChallengesState {
  final List<DailyChallenge> challenges;
  final int completedCount;
  final int totalCount;
  final bool allCompleted;
  final int bonusCoins;
  final bool isBonusClaimed;
  final bool isLoading;
  final bool hasUnclaimedRewards;
  final String? error;

  const DailyChallengesState({
    this.challenges = const [],
    this.completedCount = 0,
    this.totalCount = 0,
    this.allCompleted = false,
    this.bonusCoins = 0,
    this.isBonusClaimed = false,
    this.isLoading = false,
    this.hasUnclaimedRewards = false,
    this.error,
  });

  DailyChallengesState copyWith({
    List<DailyChallenge>? challenges,
    int? completedCount,
    int? totalCount,
    bool? allCompleted,
    int? bonusCoins,
    bool? isBonusClaimed,
    bool? isLoading,
    bool? hasUnclaimedRewards,
    String? error,
  }) {
    return DailyChallengesState(
      challenges: challenges ?? this.challenges,
      completedCount: completedCount ?? this.completedCount,
      totalCount: totalCount ?? this.totalCount,
      allCompleted: allCompleted ?? this.allCompleted,
      bonusCoins: bonusCoins ?? this.bonusCoins,
      isBonusClaimed: isBonusClaimed ?? this.isBonusClaimed,
      isLoading: isLoading ?? this.isLoading,
      hasUnclaimedRewards: hasUnclaimedRewards ?? this.hasUnclaimedRewards,
      error: error,
    );
  }
}

/// Notifier for daily challenges with TTL-based auto-refresh
class DailyChallengesNotifier extends StateNotifier<DailyChallengesState> {
  final Ref _ref;
  final DailyChallengeService _service;
  Timer? _ttlTimer;
  VoidCallback? _serviceListener;

  static const _ttl = Duration(minutes: 30);

  DailyChallengesNotifier(this._ref)
    : _service = DailyChallengeService(),
      super(const DailyChallengesState(isLoading: true)) {
    _initialize();
  }

  void _initialize() {
    // Listen to service changes
    _serviceListener = _onServiceChanged;
    _service.addListener(_serviceListener!);

    // Usually preloaded before Home: show it straight away.
    if (_service.hasToday) state = _fromService();
    refreshQuietly();

    // Set up TTL-based refresh
    _startTtlTimer();

    // Listen for connectivity changes - refresh when coming online
    _ref.listen<AsyncValue<bool>>(isOnlineProvider, (previous, next) {
      final wasOffline = previous?.value == false;
      final isNowOnline = next.value == true;
      if (wasOffline && isNowOnline) {
        // Stagger connectivity-restore refreshes to avoid API stampede
        Future.delayed(const Duration(seconds: 4), refreshQuietly);
      }
    });
  }

  /// Today's set from Drift at once, then the backend's if there is one.
  /// No loading indicator.
  Future<void> refreshQuietly() async {
    if (!_service.hasToday) await _service.initialize();
    await _service.refreshChallenges();
  }

  void _onServiceChanged() {
    _syncStateFromService();
  }

  void _syncStateFromService() {
    if (mounted) state = _fromService();
  }

  DailyChallengesState _fromService() => DailyChallengesState(
        challenges: _service.challenges,
        completedCount: _service.completedCount,
        totalCount: _service.totalCount,
        allCompleted: _service.allCompleted,
        bonusCoins: _service.bonusCoins,
        isBonusClaimed: _service.isBonusClaimed,
        // Only until Drift answers; the network never holds the set back.
        isLoading: _service.challenges.isEmpty && !_service.loadFailed,
        hasUnclaimedRewards: _service.hasUnclaimedRewards,
        error: _service.loadFailed ? 'Local database failed' : null,
      );

  void _startTtlTimer() {
    _ttlTimer?.cancel();
    // Also rolls a long-open session over to the new day, offline too.
    _ttlTimer = Timer.periodic(_ttl, (_) => refreshQuietly());
  }

  /// Refresh from the hub's button or a pull: shows the loading indicator.
  Future<void> refresh() async {
    state = state.copyWith(isLoading: true);
    try {
      await _service.refreshChallenges();
    } finally {
      _syncStateFromService();
    }
  }

  /// Update progress for a challenge type (called after game ends)
  Future<void> updateProgress(
    ChallengeType type,
    int value, {
    String? gameMode,
  }) async {
    await _service.updateProgress(type, value, gameMode: gameMode);
    _syncStateFromService();
  }

  /// Claim reward for a specific challenge
  Future<bool> claimReward(String challengeId) async {
    final success = await _service.claimReward(challengeId);
    if (success) {
      _syncStateFromService();
    }
    return success;
  }

  /// Claim all unclaimed rewards
  Future<int> claimAllRewards() async {
    final totalClaimed = await _service.claimAllRewards();
    _syncStateFromService();
    return totalClaimed;
  }

  @override
  void dispose() {
    _ttlTimer?.cancel();
    if (_serviceListener != null) {
      _service.removeListener(_serviceListener!);
    }
    super.dispose();
  }
}

/// Provider for daily challenges state
final dailyChallengesProvider =
    StateNotifierProvider<DailyChallengesNotifier, DailyChallengesState>((ref) {
      return DailyChallengesNotifier(ref);
    });

/// Convenience provider for just the challenges list
final dailyChallengesListProvider = Provider<List<DailyChallenge>>((ref) {
  return ref.watch(dailyChallengesProvider).challenges;
});

/// Convenience provider for loading state
final dailyChallengesLoadingProvider = Provider<bool>((ref) {
  return ref.watch(dailyChallengesProvider).isLoading;
});

/// Convenience provider for unclaimed rewards
final hasUnclaimedRewardsProvider = Provider<bool>((ref) {
  return ref.watch(dailyChallengesProvider).hasUnclaimedRewards;
});

/// Number of completed challenges whose reward hasn't been claimed yet.
/// Watch this to keep badges in sync with claim/state changes.
final unclaimedRewardsCountProvider = Provider<int>((ref) {
  final challenges = ref.watch(dailyChallengesProvider).challenges;
  return challenges.where((c) => c.isCompleted && !c.claimedReward).length;
});
