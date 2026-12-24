import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';

import 'package:cosmo_strike_flutter_app/utils/logger.dart';

import 'analytics_client.dart';
import 'analytics_params.dart';

/// Firebase Analytics implementation of [AnalyticsClient].
///
/// Uses Firebase's built-in methods where available (screen view, user ID,
/// user properties) and custom `logEvent` for everything else.
///
/// This client is only registered for release builds (see injection.dart), so
/// it doubles as the single release-only chokepoint for setting the Crashlytics
/// user identifier — keeping crash reports attributable without scattering
/// `kDebugMode` guards across every auth call site.
class FirebaseAnalyticsClient implements AnalyticsClient {
  // A getter (not a field) so constructing the client never touches the
  // Firebase plugin; tests can build it without Firebase.
  FirebaseAnalytics get _analytics => FirebaseAnalytics.instance;

  @override
  Future<void> setUserId(String? userId) {
    // Mirror the identity onto Crashlytics so crashes are attributable.
    FirebaseCrashlytics.instance.setUserIdentifier(userId ?? '');
    return _analytics.setUserId(id: userId);
  }

  @override
  Future<void> setUserProperties({String? authMethod, bool? isPremium}) async {
    if (authMethod != null) {
      await _analytics.setUserProperty(name: 'auth_method', value: authMethod);
    }
    if (isPremium != null) {
      await _analytics.setUserProperty(
        name: 'is_premium',
        value: isPremium.toString(),
      );
    }
  }

  @override
  Future<void> trackAppOpened() {
    return _analytics.logAppOpen();
  }

  @override
  Future<void> setUserProperty(String name, String? value) {
    return _analytics.setUserProperty(name: name, value: value);
  }

  @override
  Future<void> setCollectionEnabled(bool enabled) {
    return _analytics.setAnalyticsCollectionEnabled(enabled);
  }

  @override
  Future<void> trackEvent(String name, Map<String, Object> parameters) async {
    // Callers fire and forget: a rejected event must not surface as an
    // uncaught (fatal in Crashlytics) error.
    try {
      await _analytics.logEvent(
        name: name,
        parameters: parameters.isEmpty ? null : parameters,
      );
    } catch (e) {
      AppLogger.warning('Analytics event "$name" failed: $e');
    }
  }

  @override
  Future<void> trackScreenView(String screenName) {
    return _analytics.logScreenView(screenName: screenName);
  }

  @override
  Future<void> trackSignInGoogle() {
    return _analytics.logLogin(loginMethod: 'google');
  }

  @override
  Future<void> trackSignInAnonymous() {
    return _analytics.logLogin(loginMethod: 'anonymous');
  }

  @override
  Future<void> trackSignInEmail() {
    return _analytics.logLogin(loginMethod: 'email');
  }

  @override
  Future<void> trackSignInApple() {
    return _analytics.logLogin(loginMethod: 'apple');
  }

  @override
  Future<void> trackSignOut() {
    return _analytics.logEvent(name: 'sign_out');
  }

  @override
  Future<void> trackUsernameSet() {
    return _analytics.logEvent(name: 'username_set');
  }

  @override
  Future<void> trackGameStarted({
    required String gameMode,
    required int startLevel,
  }) {
    return _analytics.logEvent(
      name: 'game_started',
      parameters: {'game_mode': gameMode, 'start_level': startLevel},
    );
  }

  @override
  Future<void> trackGamePaused() {
    return _analytics.logEvent(name: 'game_paused');
  }

  @override
  Future<void> trackGameResumed() {
    return _analytics.logEvent(name: 'game_resumed');
  }

  @override
  Future<void> trackGameOver({
    required int score,
    required int durationSeconds,
    required int stageReached,
    required int levelsCleared,
    required int enemiesKilled,
    required int maxCombo,
    required bool victory,
    required String gameMode,
    int? runNumber,
    bool? onboarding,
    String? endTrigger,
  }) {
    return _analytics.logEvent(
      name: 'game_over',
      parameters: AnalyticsParams.gameOver(
        score: score,
        durationSeconds: durationSeconds,
        stageReached: stageReached,
        levelsCleared: levelsCleared,
        enemiesKilled: enemiesKilled,
        maxCombo: maxCombo,
        victory: victory,
        gameMode: gameMode,
        runNumber: runNumber,
        onboarding: onboarding,
        endTrigger: endTrigger,
      ),
    );
  }

  @override
  Future<void> trackLevelUp(int level) {
    return _analytics.logLevelUp(level: level);
  }

  @override
  Future<void> trackPowerUpUsed(String powerUpType) {
    return _analytics.logEvent(
      name: 'power_up_used',
      parameters: {'power_up_type': powerUpType},
    );
  }

  @override
  Future<void> trackMultiplayerQueueJoined() {
    return _analytics.logEvent(name: 'multiplayer_queue_joined');
  }

  @override
  Future<void> trackMultiplayerGameStarted() {
    return _analytics.logEvent(name: 'multiplayer_game_started');
  }

  @override
  Future<void> trackMultiplayerGameEnded({
    required int score,
    required String result,
  }) {
    return _analytics.logEvent(
      name: 'multiplayer_game_ended',
      parameters: {'score': score, 'result': result},
    );
  }

  @override
  Future<void> trackAchievementUnlocked({
    required String achievementId,
    required String achievementName,
  }) {
    return _analytics.logUnlockAchievement(id: achievementId);
  }

  @override
  Future<void> trackDailyChallengeCompleted(String challengeId) {
    return _analytics.logEvent(
      name: 'daily_challenge_completed',
      parameters: {'challenge_id': challengeId},
    );
  }

  @override
  Future<void> trackDailyChallengeRewardClaimed() {
    return _analytics.logEvent(name: 'daily_challenge_reward_claimed');
  }

  @override
  Future<void> trackBattlePassTierReached(int tier) {
    return _analytics.logEvent(
      name: 'battle_pass_tier_reached',
      parameters: {'tier': tier},
    );
  }

  @override
  Future<void> trackBattlePassRewardClaimed({
    required int tier,
    required String rewardType,
  }) {
    return _analytics.logEvent(
      name: 'battle_pass_reward_claimed',
      parameters: {'tier': tier, 'reward_type': rewardType},
    );
  }

  @override
  Future<void> trackStoreTabViewed(String tabName) {
    return _analytics.logEvent(
      name: 'store_tab_viewed',
      parameters: {'tab_name': tabName},
    );
  }

  @override
  Future<void> trackItemPurchased({
    required String itemId,
    required String itemType,
    required String price,
  }) {
    return _analytics.logEvent(
      name: 'item_purchased',
      parameters: {'item_id': itemId, 'item_type': itemType, 'price': price},
    );
  }

  @override
  Future<void> trackPurchaseInitiated({
    required String productId,
    required String productType,
  }) {
    return _analytics.logEvent(
      name: 'purchase_initiated',
      parameters: {'product_id': productId, 'product_type': productType},
    );
  }

  @override
  Future<void> trackPurchaseCancelled({required String productId}) {
    return _analytics.logEvent(
      name: 'purchase_cancelled',
      parameters: {'product_id': productId},
    );
  }

  @override
  Future<void> trackPurchaseFailed({
    required String productId,
    String? errorCode,
  }) {
    return _analytics.logEvent(
      name: 'purchase_failed',
      parameters: {'product_id': productId, 'error_code': ?errorCode},
    );
  }

  @override
  Future<void> trackPremiumSubscriptionStarted() {
    return _analytics.logEvent(name: 'premium_subscription_started');
  }

  @override
  Future<void> trackCosmeticEquipped({
    required String cosmeticType,
    required String cosmeticId,
  }) {
    return _analytics.logEvent(
      name: 'cosmetic_equipped',
      parameters: {'cosmetic_type': cosmeticType, 'cosmetic_id': cosmeticId},
    );
  }

  @override
  Future<void> trackThemeSelected(String themeName) {
    return _analytics.logEvent(
      name: 'theme_selected',
      parameters: {'theme_name': themeName},
    );
  }

  @override
  Future<void> trackSettingChanged({
    required String settingName,
    required String value,
  }) {
    return _analytics.logEvent(
      name: 'setting_changed',
      parameters: {'setting_name': settingName, 'value': value},
    );
  }

  @override
  Future<void> trackLeaderboardViewed(String type) {
    return _analytics.logEvent(
      name: 'leaderboard_viewed',
      parameters: {'type': type},
    );
  }

  @override
  Future<void> trackFriendAdded() {
    return _analytics.logEvent(name: 'friend_added');
  }

  @override
  Future<void> trackFriendRemoved() {
    return _analytics.logEvent(name: 'friend_removed');
  }

  @override
  Future<void> trackTournamentEntered({
    required String tournamentId,
    required String tier,
  }) {
    return _analytics.logEvent(
      name: 'tournament_entered',
      parameters: {'tournament_id': tournamentId, 'tier': tier},
    );
  }

  @override
  Future<void> trackReplayViewed() {
    return _analytics.logEvent(name: 'replay_viewed');
  }

  @override
  Future<void> trackReplayShared() {
    return _analytics.logEvent(name: 'replay_shared');
  }

  @override
  Future<void> trackDailyBonusCollected() {
    return _analytics.logEvent(name: 'daily_bonus_collected');
  }

  @override
  Future<void> trackWalkthroughStarted() {
    return _analytics.logTutorialBegin();
  }

  @override
  Future<void> trackWalkthroughCompleted() {
    return _analytics.logTutorialComplete();
  }

  @override
  Future<void> trackGameTutorialStarted() {
    return _analytics.logEvent(name: 'game_tutorial_started');
  }

  @override
  Future<void> trackGameTutorialCompleted() {
    return _analytics.logEvent(name: 'game_tutorial_completed');
  }

  @override
  Future<void> trackGameTutorialSkipped() {
    return _analytics.logEvent(name: 'game_tutorial_skipped');
  }

  @override
  Future<void> trackAdLoad({
    required String format,
    required int requests,
    required int filled,
    required int failed,
    required String errorCodes,
  }) {
    return _analytics.logEvent(
      name: 'ad_load',
      parameters: {
        'ad_format': format,
        'requests': requests,
        'filled': filled,
        'failed': failed,
        // GA4 caps string params at 100 chars.
        if (errorCodes.isNotEmpty)
          'error_codes': errorCodes.length > 100
              ? errorCodes.substring(0, 100)
              : errorCodes,
      },
    );
  }

  @override
  Future<void> trackAdRevenue({
    required String format,
    required int valueMicros,
    required String currencyCode,
    required String precision,
  }) {
    return _analytics.logEvent(
      name: 'ad_revenue',
      parameters: {
        'ad_format': format,
        'value': valueMicros / 1000000.0,
        'currency': currencyCode,
        'precision': precision,
      },
    );
  }

  @override
  Future<void> trackRewardedResult({
    required String placement,
    required String outcome,
  }) {
    return _analytics.logEvent(
      name: 'rewarded_result',
      parameters: {'placement': placement, 'outcome': outcome},
    );
  }

  @override
  Future<void> trackReviewRequested(String trigger) {
    return _analytics.logEvent(
      name: 'review_requested',
      parameters: {'trigger': trigger},
    );
  }

  // ==================== First-run funnel ====================

  @override
  Future<void> trackOnboardingStepShown(String step) {
    return _analytics.logEvent(
      name: 'onboarding_step_shown',
      parameters: {'step': step},
    );
  }

  @override
  Future<void> trackOnboardingStepCompleted(String step, {bool skipped = false}) {
    return _analytics.logEvent(
      name: 'onboarding_step_completed',
      parameters: {'step': step, 'skipped': skipped ? 1 : 0},
    );
  }

  @override
  Future<void> trackFirstGameStarted({
    required int secondsSinceInstall,
    required String gameMode,
  }) {
    return _analytics.logEvent(
      name: 'first_game_started',
      parameters: {
        'seconds_since_install': secondsSinceInstall,
        'game_mode': gameMode,
      },
    );
  }

  @override
  Future<void> trackSecondGameStarted({
    required int secondsSinceInstall,
    required int secondsSinceFirstGame,
  }) {
    return _analytics.logEvent(
      name: 'second_game_started',
      parameters: {
        'seconds_since_install': secondsSinceInstall,
        'seconds_since_first_game': secondsSinceFirstGame,
      },
    );
  }

  @override
  Future<void> trackOnboardingRunEnded({
    required int runNumber,
    required String outcome,
    required int score,
    required int levelReached,
    required int levelsCleared,
    required int durationSeconds,
    required bool eased,
  }) {
    return _analytics.logEvent(
      name: 'onboarding_run_ended',
      parameters: {
        'run_number': runNumber,
        'outcome': outcome,
        'score': score,
        'level_reached': levelReached,
        'levels_cleared': levelsCleared,
        'duration_seconds': durationSeconds,
        'eased': eased ? 1 : 0,
      },
    );
  }
}
