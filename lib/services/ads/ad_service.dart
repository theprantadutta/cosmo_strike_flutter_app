import 'dart:async';

import 'package:app_tracking_transparency/app_tracking_transparency.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:get_it/get_it.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:cosmo_strike_flutter_app/presentation/bloc/premium/premium_cubit.dart';
import 'package:cosmo_strike_flutter_app/services/ads/ad_config.dart';
import 'package:cosmo_strike_flutter_app/services/ads/ad_load_retry.dart';
import 'package:cosmo_strike_flutter_app/services/ads/ad_load_tally.dart';
import 'package:cosmo_strike_flutter_app/services/ads/ad_tuning.dart';
import 'package:cosmo_strike_flutter_app/services/analytics/analytics_facade.dart';
import 'package:cosmo_strike_flutter_app/services/connectivity_service.dart';
import 'package:cosmo_strike_flutter_app/services/review_service.dart';
import 'package:cosmo_strike_flutter_app/utils/logger.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Central AdMob wrapper: owns the SDK init + consent, preloads interstitial /
/// rewarded ads, enforces the **Pro gate** (Pro users never see ads), the
/// **consent gate** (UMP `canRequestAds`), the **connectivity gate**, and an
/// interstitial **frequency cap**.
///
/// Failed loads retry with capped, jittered backoff ([AdLoadRetry]); the
/// backoff is re-armed when the network returns, consent is granted or a
/// subscription lapses, and stopped while ads are off.
///
/// Measurement: load outcomes per format ([loadTally] → `ad_load`, flushed
/// on backgrounding), AdMob paid events (`ad_revenue`) and how each rewarded
/// ad ended (`rewarded_result`).
///
/// Mobile-only: no-ops on web/desktop. Reward grants happen in the calling
/// code (placement-specific), not here — see the rewarded placements.
class AdService with WidgetsBindingObserver {
  // Format names used for retry tracks and analytics.
  static const String formatInterstitial = 'interstitial';
  static const String formatRewarded = 'rewarded';
  static const String formatBanner = 'banner';

  // `rewarded_result` outcomes.
  static const String rewardedCompleted = 'completed';
  static const String rewardedAbandoned = 'abandoned';
  static const String rewardedShowFailed = 'show_failed';
  static const String rewardedNotReady = 'not_ready';

  // Gap between the first request of each format at startup / re-arm.
  // Firing every format on the same frame makes them contend for the SDK's
  // WebView resources and fail together.
  static const Duration _preloadStagger = Duration(milliseconds: 1500);

  // The earn and dismiss callbacks arrive over the platform channel with no
  // ordering guarantee; wait this long after a dismiss before calling a
  // watch "abandoned".
  static const Duration _lateEarnGrace = Duration(milliseconds: 800);

  // ---- tunables ----
  // Live values come from AdTuning (Firebase Remote Config with in-code
  // defaults: every 3 games / every 3 clears / 3-min shared gap), so cadence
  // can be tuned post-launch without a release.

  // SharedPreferences keys (device-only, never synced).
  static const _kGamesSinceInterstitial = 'ads_games_since_interstitial';
  static const _kLevelsSinceInterstitial = 'ads_levels_since_interstitial';
  static const _kLastInterstitialMs = 'ads_last_interstitial_ms';
  static const _kSessionIsFirst = 'ads_first_session_done';

  bool _initialized = false;
  bool _sdkReady = false;
  bool _consentGathered = false;
  // Whether UMP says a privacy-options entry point should be offered. Only
  // true when a consent form is actually available + required for this user —
  // so we never surface a "Privacy & ad choices" button that opens nothing
  // (e.g. when no form is configured in the AdMob console, or consent isn't
  // required in the user's region).
  bool _privacyOptionsRequired = false;
  // UMP's verdict on whether ad requests are allowed at all. Fail-closed:
  // only true once canRequestAds() says so.
  bool _canRequestAds = false;

  final AdLoadRetry _retry = AdLoadRetry(
    maxAttempts: () => AdTuning.loadRetryMaxAttempts,
  );

  /// Per-format load outcomes for this session (banner widgets report into
  /// it too). Flushed as `ad_load` events when the app is backgrounded.
  final AdLoadTally loadTally = AdLoadTally();

  Timer? _preloadTimer;
  ConnectivityService? _connectivity;
  bool _wasOnline = true;
  StreamSubscription<PremiumState>? _premiumSub;
  bool _wasPro = false;
  bool _consentRefreshing = false;

  InterstitialAd? _interstitial;
  bool _interstitialLoading = false;
  RewardedAd? _rewarded;
  bool _rewardedLoading = false;

  SharedPreferences? _prefs;

  bool get _isMobile =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  bool get _isPro {
    if (!GetIt.I.isRegistered<PremiumCubit>()) return false;
    return GetIt.I<PremiumCubit>().state.hasPremium;
  }

  /// Internet access only, NOT [ConnectivityService.isOnline]: that also needs
  /// our own backend to answer, and ads don't come from our backend.
  bool get _isOnline {
    if (!GetIt.I.isRegistered<ConnectivityService>()) return true;
    final c = GetIt.I<ConnectivityService>();
    return c.hasNetworkConnection && c.hasInternetAccess;
  }

  AnalyticsFacade? get _analytics => GetIt.I.isRegistered<AnalyticsFacade>()
      ? GetIt.I<AnalyticsFacade>()
      : null;

  /// The single master switch. Everything checks this.
  bool get adsEnabled => _sdkReady && _isMobile && !_isPro && _canRequestAds;

  /// Whether banner placements should reserve their fixed height up front.
  /// True for any non-Pro mobile user — deliberately independent of SDK
  /// readiness, network state, and whether an ad actually filled — so the
  /// reserved space never collapses. That's what prevents the layout from
  /// shifting when a banner loads late, fails, or the device is offline.
  /// Pro users and non-mobile platforms reserve nothing (full-screen content).
  bool get shouldReserveBannerSpace => _isMobile && !_isPro;

  /// Fires when a rewarded ad becomes ready or is used up, so an offer that
  /// is already on screen (revive) can turn its button on.
  Listenable get rewardedReadiness => _rewardedReadiness;
  final ValueNotifier<int> _rewardedReadiness = ValueNotifier(0);

  /// A rewarded ad is loaded and ready to show right now.
  bool get isRewardedReady => adsEnabled && _rewarded != null;

  // ==================== Init + consent ====================

  Future<void> initialize() async {
    if (_initialized || !_isMobile) return;
    _initialized = true;
    try {
      _prefs = await SharedPreferences.getInstance();
      await _gatherConsentAndAtt();
      await _refreshCanRequestAds();
      await MobileAds.instance.initialize();
      // Family-safe ads only. The app's Play target audience includes 6-12
      // (Families program), and Play rejected an update because served ads
      // didn't match the content rating. G = suitable for general audiences.
      // Emulators/sim are test devices automatically; the empty list covers
      // physical dev phones too so we never serve real impressions in debug.
      await MobileAds.instance.updateRequestConfiguration(
        RequestConfiguration(
          maxAdContentRating: MaxAdContentRating.g,
          testDeviceIds: kDebugMode ? const [] : null,
        ),
      );
      _sdkReady = true;
      _watchStateChanges();
      AppLogger.success(
        'AdService initialized (ads ${adsEnabled ? 'on' : 'off'})',
      );
      if (adsEnabled) _preloadAll();
    } catch (e) {
      AppLogger.error('AdService init failed', e);
    }
  }

  /// Subscribe to the things that can move ads between "can load" and
  /// "can't" (connectivity, the Strike Command subscription), plus app
  /// lifecycle for flushing [loadTally].
  void _watchStateChanges() {
    WidgetsBinding.instance.addObserver(this);
    if (GetIt.I.isRegistered<ConnectivityService>()) {
      final connectivity = GetIt.I<ConnectivityService>();
      _connectivity = connectivity;
      _wasOnline = _isOnline;
      connectivity.addListener(_onConnectivityChanged);
    }
    if (GetIt.I.isRegistered<PremiumCubit>()) {
      final premium = GetIt.I<PremiumCubit>();
      _wasPro = premium.state.hasPremium;
      _premiumSub = premium.stream.listen((state) {
        if (state.hasPremium == _wasPro) return;
        _wasPro = state.hasPremium;
        _onAdsGateChanged();
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) flushLoadStats();
  }

  /// Send this session's per-format load counts as `ad_load` events.
  void flushLoadStats() {
    final analytics = _analytics;
    for (final s in loadTally.drain()) {
      AppLogger.info(
        'Ad loads ${s.format}: requests=${s.requests} filled=${s.filled} '
        'failed=${s.failed} codes=${s.errorCodes}',
      );
      analytics?.trackAdLoad(
        format: s.format,
        requests: s.requests,
        filled: s.filled,
        failed: s.failed,
        errorCodes: s.errorCodes,
      );
    }
  }

  void _onConnectivityChanged() {
    final online = _isOnline;
    final cameBack = online && !_wasOnline;
    _wasOnline = online;
    if (!cameBack) return;
    if (_canRequestAds) {
      AppLogger.info('Network returned — re-arming ad loads');
      _rearmAll();
    } else {
      // A launch without network never got a consent answer, which leaves
      // canRequestAds false for the whole session. Ask again (info only —
      // never pops a form mid-session; a required form shows next launch).
      unawaited(_refreshConsentInfo());
    }
  }

  Future<void> _refreshConsentInfo() async {
    if (_consentRefreshing) return;
    _consentRefreshing = true;
    try {
      final done = Completer<void>();
      ConsentInformation.instance.requestConsentInfoUpdate(
        ConsentRequestParameters(),
        () {
          if (!done.isCompleted) done.complete();
        },
        (FormError error) {
          if (!done.isCompleted) done.complete();
        },
      );
      await done.future.timeout(const Duration(seconds: 10), onTimeout: () {});
      await _refreshCanRequestAds();
      _onAdsGateChanged();
    } catch (e) {
      AppLogger.warning('Consent info refresh failed: $e');
    } finally {
      _consentRefreshing = false;
    }
  }

  /// Something that feeds [adsEnabled] changed (subscription, consent).
  void _onAdsGateChanged() {
    if (adsEnabled) {
      _rearmAll();
    } else {
      // Ads off — stop paying for loads nobody will see.
      _preloadTimer?.cancel();
      _retry.cancelAll();
    }
  }

  /// Ask UMP whether ad requests are allowed. Reads consent cached from
  /// earlier sessions, so a failed network update doesn't land here; only a
  /// genuine platform error does, and then ads stay off (fail-closed).
  Future<void> _refreshCanRequestAds() async {
    try {
      _canRequestAds = await ConsentInformation.instance.canRequestAds();
    } catch (e) {
      AppLogger.warning('UMP canRequestAds failed — ads off: $e');
      _canRequestAds = false;
    }
  }

  /// Rewarded first (it backs player-initiated buttons), the interstitial a
  /// beat later.
  void _preloadAll() {
    _preloadTimer?.cancel();
    _loadRewarded();
    _preloadTimer = Timer(_preloadStagger, _loadInterstitial);
  }

  /// Fresh attempts for every format and a staggered reload. Called on the
  /// transitions from "cannot load" to "can".
  void _rearmAll() {
    if (!adsEnabled) return;
    _retry.resetAll();
    _preloadAll();
  }

  OnPaidEventCallback _paidEventCallback(String format) =>
      (ad, valueMicros, precision, currencyCode) => reportPaidEvent(
        format: format,
        valueMicros: valueMicros,
        precision: precision,
        currencyCode: currencyCode,
      );

  /// Forward one AdMob paid event as `ad_revenue` (also used by banners).
  void reportPaidEvent({
    required String format,
    required double valueMicros,
    required PrecisionType precision,
    required String currencyCode,
  }) {
    _analytics?.trackAdRevenue(
      format: format,
      valueMicros: valueMicros.round(),
      currencyCode: currencyCode,
      precision: precision.name,
    );
  }

  /// UMP (GDPR) consent + iOS ATT. Never throws — ads just stay off on failure.
  Future<void> _gatherConsentAndAtt() async {
    try {
      final params = ConsentRequestParameters();
      final completer = Completer<void>();
      ConsentInformation.instance.requestConsentInfoUpdate(
        params,
        () async {
          try {
            await ConsentForm.loadAndShowConsentFormIfRequired((_) {});
          } catch (_) {}
          if (!completer.isCompleted) completer.complete();
        },
        (FormError error) {
          AppLogger.warning('UMP consent update failed: ${error.message}');
          if (!completer.isCompleted) completer.complete();
        },
      );
      await completer.future;
      _consentGathered = true;
      // Cache whether a privacy-options form should be offered, so the
      // Settings entry point can gate on it synchronously.
      try {
        final status = await ConsentInformation.instance
            .getPrivacyOptionsRequirementStatus();
        _privacyOptionsRequired =
            status == PrivacyOptionsRequirementStatus.required;
      } catch (_) {
        _privacyOptionsRequired = false;
      }
    } catch (e) {
      AppLogger.warning('Consent gathering errored: $e');
    }

    // iOS App Tracking Transparency — request once if undetermined.
    try {
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final status =
            await AppTrackingTransparency.trackingAuthorizationStatus;
        if (status == TrackingStatus.notDetermined) {
          await AppTrackingTransparency.requestTrackingAuthorization();
        }
      }
    } catch (_) {
      /* ATT optional — ignore */
    }
  }

  /// Whether a "Privacy & ad choices" entry point should be shown. False when
  /// no consent form is available/required (so we don't show a dead button).
  bool get privacyOptionsRequired => _privacyOptionsRequired;

  /// Re-show the consent form so users can change their choice (Settings).
  /// Returns true if the form was shown, false if it failed (e.g. no form is
  /// configured for this app ID in the AdMob console).
  Future<bool> showPrivacyOptions() async {
    final completer = Completer<bool>();
    try {
      await ConsentForm.showPrivacyOptionsForm((FormError? error) {
        if (!completer.isCompleted) completer.complete(error == null);
      });
    } catch (e) {
      AppLogger.warning('Privacy options form failed: $e');
      if (!completer.isCompleted) completer.complete(false);
    }
    final shown = await completer.future;
    // The player may have just granted or withdrawn consent.
    await _refreshCanRequestAds();
    _onAdsGateChanged();
    return shown;
  }

  bool get consentGathered => _consentGathered;

  // ==================== Interstitial ====================

  void _loadInterstitial() {
    if (!adsEnabled || _interstitial != null || _interstitialLoading) return;
    if (!_isOnline) return;
    _interstitialLoading = true;
    loadTally.requested(formatInterstitial);
    InterstitialAd.load(
      adUnitId: AdConfig.interstitialUnitId,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          ad.onPaidEvent = _paidEventCallback(formatInterstitial);
          _interstitial = ad;
          _interstitialLoading = false;
          loadTally.filled(formatInterstitial);
          _retry.succeeded(formatInterstitial);
        },
        onAdFailedToLoad: (error) {
          _interstitial = null;
          _interstitialLoading = false;
          loadTally.failed(formatInterstitial, error.code);
          final retryIn = adsEnabled
              ? _retry.schedule(formatInterstitial, _loadInterstitial)
              : null;
          AppLogger.warning(
            'Interstitial failed to load (${error.code}): ${error.message}'
            '${retryIn == null ? '' : ' — retry in ${retryIn.inSeconds}s'}',
          );
        },
      ),
    );
  }

  /// Show an interstitial if the frequency cap allows. Call this on game-over.
  /// Returns true if an ad was shown. Counts the game regardless.
  Future<bool> maybeShowInterstitialOnGameOver() => _maybeShowInterstitial(
    counterKey: _kGamesSinceInterstitial,
    everyN: AdTuning.interstitialEveryNGames,
  );

  /// A game ended but the player is leaving instead of flying again: no ad
  /// on the way out. The game still counts, so the ad it skipped comes before
  /// the next "Fly again" rather than being lost.
  Future<void> countGameWithoutAd() async {
    final prefs = _prefs;
    if (!adsEnabled || prefs == null) return;
    if (!(prefs.getBool(_kSessionIsFirst) ?? false)) {
      await prefs.setBool(_kSessionIsFirst, true);
      return;
    }
    await prefs.setInt(
      _kGamesSinceInterstitial,
      (prefs.getInt(_kGamesSinceInterstitial) ?? 0) + 1,
    );
  }

  /// Any full-screen ad starts the shared gap, so an interstitial never
  /// follows straight after a rewarded ad the player chose to watch.
  void _stampFullScreenAd() => unawaited(
    _prefs?.setInt(
      _kLastInterstitialMs,
      DateTime.now().millisecondsSinceEpoch,
    ),
  );

  /// Show an interstitial when the player continues past a cleared level — the
  /// busiest natural break. Returns true if an ad was shown; counts the clear
  /// regardless. Shares the min-gap + first-session skip with the game-over
  /// interstitial, so the two never fire back-to-back.
  Future<bool> maybeShowInterstitialOnLevelClear() => _maybeShowInterstitial(
    counterKey: _kLevelsSinceInterstitial,
    everyN: AdTuning.interstitialEveryNLevels,
  );

  /// Shared interstitial gate. Counts [counterKey] each call; shows once it
  /// reaches [everyN] AND the shared min-gap has elapsed AND an ad is loaded.
  /// The first session is always ad-light (skipped + marked done). The gap
  /// timestamp ([_kLastInterstitialMs]) and first-session flag are shared
  /// across every placement, so different placements can't stack.
  Future<bool> _maybeShowInterstitial({
    required String counterKey,
    required int everyN,
  }) async {
    if (!adsEnabled) return false;
    final prefs = _prefs;
    if (prefs == null) return false;

    // First session ever → never interrupt; just mark it done.
    if (!(prefs.getBool(_kSessionIsFirst) ?? false)) {
      await prefs.setBool(_kSessionIsFirst, true);
      return false;
    }

    final count = (prefs.getInt(counterKey) ?? 0) + 1;
    final lastMs = prefs.getInt(_kLastInterstitialMs) ?? 0;
    final gapOk =
        DateTime.now().millisecondsSinceEpoch - lastMs >=
        AdTuning.interstitialMinGap.inMilliseconds;

    if (count < everyN || !gapOk || _interstitial == null) {
      await prefs.setInt(counterKey, count);
      _loadInterstitial();
      return false;
    }

    final ad = _interstitial!;
    final shown = Completer<bool>();
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        _interstitial = null;
        if (!shown.isCompleted) shown.complete(true);
        _loadInterstitial();
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        ad.dispose();
        _interstitial = null;
        if (!shown.isCompleted) shown.complete(false);
        _loadInterstitial();
      },
    );
    ReviewService.noteInterruption(); // no review prompt right after an ad
    try {
      await ad.show();
    } catch (e) {
      // The plugin throws when the native ad is already gone.
      AppLogger.warning('Interstitial failed to show: $e');
      ad.dispose();
      _interstitial = null;
      _loadInterstitial();
      return false;
    }
    await prefs.setInt(counterKey, 0);
    await prefs.setInt(
      _kLastInterstitialMs,
      DateTime.now().millisecondsSinceEpoch,
    );
    return shown.future;
  }

  // ==================== Rewarded ====================

  void _loadRewarded() {
    if (!adsEnabled || _rewarded != null || _rewardedLoading) return;
    if (!_isOnline) return;
    _rewardedLoading = true;
    loadTally.requested(formatRewarded);
    RewardedAd.load(
      adUnitId: AdConfig.rewardedUnitId,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          ad.onPaidEvent = _paidEventCallback(formatRewarded);
          _rewarded = ad;
          _rewardedLoading = false;
          _rewardedReadiness.value++;
          loadTally.filled(formatRewarded);
          _retry.succeeded(formatRewarded);
        },
        onAdFailedToLoad: (error) {
          _rewarded = null;
          _rewardedLoading = false;
          loadTally.failed(formatRewarded, error.code);
          final retryIn = adsEnabled
              ? _retry.schedule(formatRewarded, _loadRewarded)
              : null;
          AppLogger.warning(
            'Rewarded failed to load (${error.code}): ${error.message}'
            '${retryIn == null ? '' : ' — retry in ${retryIn.inSeconds}s'}',
          );
        },
      ),
    );
  }

  /// Eagerly (re)load a rewarded ad — call when entering a screen that offers
  /// one, so it's ready by the time the user taps.
  void preloadRewarded() => _loadRewarded();

  /// Eagerly (re)load an interstitial — call when a run starts so the
  /// game-over exit interstitial is ready when the cap allows one.
  void preloadInterstitial() => _loadInterstitial();

  /// Show the rewarded ad. [onReward] fires only if the user earned the reward
  /// (watched to completion) AND **after the ad is dismissed** — never while
  /// it's still on screen. This matters for the revive placement: granting on
  /// the earn callback resumed the game loop behind the ad, so the ship moved
  /// (and re-crashed) before the player closed it. Granting on dismiss means
  /// the player is back in the app when the reward applies.
  ///
  /// The earn callback can land a beat AFTER the dismiss (no ordering
  /// guarantee over the platform channel); a late earn still grants, exactly
  /// once. [placement] tags the `rewarded_result` event.
  ///
  /// Resolves when the ad is closed: true if it was SHOWN (watched to the end
  /// or not), false if there was no ad to show. The plugin's own `show()`
  /// resolves as soon as the ad opens, long before the reward is earned.
  Future<bool> showRewarded({
    required VoidCallback onReward,
    String placement = 'other',
  }) async {
    if (!adsEnabled || _rewarded == null) {
      if (adsEnabled) _reportRewarded(placement, rewardedNotReady);
      _loadRewarded();
      return false;
    }
    final ad = _rewarded!;
    _rewarded = null;
    _rewardedReadiness.value++;
    final closed = Completer<bool>();
    var earned = false;
    var dismissed = false;
    var granted = false;
    var reported = false;

    void report(String outcome) {
      if (reported) return;
      reported = true;
      _reportRewarded(placement, outcome);
    }

    void grant() {
      if (granted) return;
      granted = true;
      report(rewardedCompleted);
      onReward();
    }

    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        dismissed = true;
        _stampFullScreenAd();
        if (!closed.isCompleted) closed.complete(true);
        _loadRewarded();
        if (earned) {
          grant();
        } else {
          Timer(_lateEarnGrace, () {
            if (!earned) report(rewardedAbandoned);
          });
        }
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        ad.dispose();
        report(rewardedShowFailed);
        if (!closed.isCompleted) closed.complete(false);
        _loadRewarded();
      },
    );
    ReviewService.noteInterruption(); // no review prompt right after an ad
    try {
      await ad.show(
        onUserEarnedReward: (_, _) {
          earned = true;
          if (dismissed) grant();
        },
      );
    } catch (e) {
      // The plugin throws when the native ad is already gone.
      AppLogger.warning('Rewarded failed to show: $e');
      if (!closed.isCompleted) {
        ad.dispose();
        report(rewardedShowFailed);
        closed.complete(false);
        _loadRewarded();
      }
    }
    return closed.future;
  }

  void _reportRewarded(String placement, String outcome) =>
      _analytics?.trackRewardedResult(placement: placement, outcome: outcome);

  // ==================== Daily-capped rewarded helpers ====================
  //
  // Per-placement, per-day caps stored device-only (SharedPreferences). These
  // bound how much free currency/XP ad-grinding can produce — it must never be
  // cheaper to grind ads than to buy IAP, so keep the caps modest.

  /// Cap keys + their per-day limits (used by the rewarded placements).
  static const String capFreeCoins = 'free_coins';
  static const String capFreePowerUp = 'free_powerup';
  static const String capBattlePassXp = 'bp_xp';

  /// Game-over "double your run's coins" offer.
  static const String capDoubleCoins = 'double_coins';

  /// Free bronze tournament entry. Capped so the $0.99 bronze entry IAP
  /// keeps a reason to exist — uncapped, the free ad path fully replaced it.
  static const String capTournamentEntry = 'tournament_entry';
  /// Level-clear "2x credits" offer.
  static const String capLevelCredits = 'level_credits';

  /// Upgrade draft: take a second card.
  static const String capExtraUpgrade = 'extra_upgrade';

  /// Swap one Daily Directive for another.
  static const String capDirectiveSwap = 'directive_swap';

  /// A free piece of Tactical Gear, chosen by the player.
  static const String capFreeGear = 'free_gear';
  static const Map<String, int> dailyCaps = {
    capFreeCoins: 5,
    capFreePowerUp: 3,
    capBattlePassXp: 3,
    capDoubleCoins: 5,
    capTournamentEntry: 2,
    capLevelCredits: 5,
    capExtraUpgrade: 5,
    capDirectiveSwap: 3,
    capFreeGear: 2,
  };

  /// Coins granted per "watch for coins" ad.
  static const int freeCoinsPerAd = 30;

  String _todayKey() {
    final n = DateTime.now();
    return '${n.year}-${n.month}-${n.day}';
  }

  int _dailyUsed(String capKey) {
    final prefs = _prefs;
    // Unknown prefs → treat as maxed so we never over-grant before init.
    if (prefs == null) return 1 << 30;
    final usedToday = prefs.getString('ads_cap_${capKey}_date') == _todayKey();
    return usedToday ? (prefs.getInt('ads_cap_${capKey}_count') ?? 0) : 0;
  }

  /// How many of [capKey] ads the user can still watch today.
  int dailyRemaining(String capKey) {
    final max = dailyCaps[capKey] ?? 0;
    return (max - _dailyUsed(capKey)).clamp(0, max);
  }

  /// True when a rewarded ad for [capKey] can be shown now (loaded + under cap).
  bool canShowCapped(String capKey) =>
      isRewardedReady && dailyRemaining(capKey) > 0;

  Future<void> _recordDaily(String capKey) async {
    final prefs = _prefs;
    if (prefs == null) return;
    final used = _dailyUsed(capKey);
    await prefs.setString('ads_cap_${capKey}_date', _todayKey());
    await prefs.setInt('ads_cap_${capKey}_count', used + 1);
  }

  /// Show a rewarded ad for a daily-capped placement. [onReward] fires (on ad
  /// dismiss, via [showRewarded]) only if earned; the cap is then recorded.
  Future<bool> showRewardedCapped({
    required String capKey,
    required VoidCallback onReward,
  }) async {
    if (!canShowCapped(capKey)) {
      if (adsEnabled && dailyRemaining(capKey) > 0) {
        _reportRewarded(capKey, rewardedNotReady);
        _loadRewarded();
      }
      return false;
    }
    return showRewarded(
      placement: capKey,
      onReward: () {
        onReward();
        _recordDaily(capKey);
      },
    );
  }

  /// Convenience wrapper for the free-coins placement.
  Future<bool> showRewardedForCoins({
    required void Function(int coins) onCoins,
  }) => showRewardedCapped(
    capKey: capFreeCoins,
    onReward: () => onCoins(freeCoinsPerAd),
  );

  // Back-compat getters used by RewardedCoinsButton.
  int get freeCoinAdsRemainingToday => dailyRemaining(capFreeCoins);
  bool get canShowFreeCoinAd => canShowCapped(capFreeCoins);

  void dispose() {
    _preloadTimer?.cancel();
    _retry.cancelAll();
    _premiumSub?.cancel();
    _connectivity?.removeListener(_onConnectivityChanged);
    if (_sdkReady) WidgetsBinding.instance.removeObserver(this);
    _interstitial?.dispose();
    _rewarded?.dispose();
    _interstitial = null;
    _rewarded = null;
  }
}
