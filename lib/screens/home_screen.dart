import 'dart:math' as math;

import '../debug/demo_mode.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cosmo_strike_flutter_app/screens/flight_controls_screen.dart';
import 'package:cosmo_strike_flutter_app/services/control_settings_service.dart';
import 'package:cosmo_strike_flutter_app/presentation/bloc/auth/auth_cubit.dart';
import 'package:cosmo_strike_flutter_app/presentation/bloc/coins/coins_cubit.dart';
import 'package:cosmo_strike_flutter_app/presentation/bloc/game/game_settings_cubit.dart';
import 'package:cosmo_strike_flutter_app/presentation/bloc/power_up/power_up_cubit.dart';
import 'package:cosmo_strike_flutter_app/presentation/bloc/theme/theme_cubit.dart';
import 'package:cosmo_strike_flutter_app/providers/walkthrough_provider.dart';
import 'package:cosmo_strike_flutter_app/router/routes.dart';
import 'package:cosmo_strike_flutter_app/widgets/notification_soft_ask.dart';
import 'package:cosmo_strike_flutter_app/utils/privacy_policy.dart';
import 'package:cosmo_strike_flutter_app/services/first_run_service.dart';
import 'package:cosmo_strike_flutter_app/services/in_app_update_service.dart';
import 'package:cosmo_strike_flutter_app/services/update_policy.dart';
import 'package:cosmo_strike_flutter_app/widgets/play_update_offer_dialog.dart';
import 'package:cosmo_strike_flutter_app/router/app_router.dart' show appRouteObserver;
import 'package:cosmo_strike_flutter_app/core/di/injection.dart';
import 'package:cosmo_strike_flutter_app/data/database/app_database.dart';
import 'package:cosmo_strike_flutter_app/services/analytics/analytics_facade.dart';
import 'package:cosmo_strike_flutter_app/providers/daily_challenges_provider.dart';
import 'package:cosmo_strike_flutter_app/services/notification_service.dart';
import 'package:cosmo_strike_flutter_app/services/daily_run_service.dart';
import 'package:cosmo_strike_flutter_app/services/share_service.dart';
import 'package:cosmo_strike_flutter_app/services/storage_service.dart';
import 'package:cosmo_strike_flutter_app/services/walkthrough_service.dart';
import 'package:cosmo_strike_flutter_app/ui/cs.dart';
import 'package:cosmo_strike_flutter_app/presentation/bloc/premium/battle_pass_cubit.dart';
import 'package:cosmo_strike_flutter_app/services/progression_service.dart';
import 'package:cosmo_strike_flutter_app/utils/campaign_catalog.dart';
import 'package:cosmo_strike_flutter_app/utils/constants.dart';
import 'package:cosmo_strike_flutter_app/utils/logger.dart';
import 'package:cosmo_strike_flutter_app/models/ship_coins.dart';
import 'package:cosmo_strike_flutter_app/services/ads/ad_service.dart';
import 'package:cosmo_strike_flutter_app/widgets/ads/rewarded_action_button.dart';
import 'package:cosmo_strike_flutter_app/widgets/credits_dialog.dart';
import 'package:cosmo_strike_flutter_app/widgets/daily_bonus_popup.dart';
import 'package:cosmo_strike_flutter_app/widgets/home_nav_bar.dart';
import 'package:cosmo_strike_flutter_app/widgets/reward_toast.dart';
import 'package:cosmo_strike_flutter_app/widgets/walkthrough/home_walkthrough.dart';
import 'package:cosmo_strike_flutter_app/widgets/walkthrough/walkthrough_overlay.dart';
import 'package:talker_flutter/talker_flutter.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> with RouteAware {
  bool _queueRunning = false;
  bool _policyNotice = false;
  ModalRoute<void>? _route;

  @override
  void initState() {
    super.initState();
    // Short settle so Home finishes its first layout before anything pops.
    Future.delayed(const Duration(milliseconds: 800), () {
      if (mounted) _runPromptQueue();
    });
    // Wire notifications WITHOUT the OS permission dialog: the ask is
    // deferred to the soft-ask in the prompt queue (after onboarding).
    if (!NotificationService().initialized) {
      NotificationService().initialize().catchError((Object e) {
        AppLogger.error('Notification service init failed', e);
      });
    }
    _refreshPolicyNotice();
    // Play in-app update (Android; a no-op elsewhere): one check per
    // process, after Home is up rather than in the bootstrap. Urgent
    // releases and finished downloads are handled inside the service; a
    // routine release resolves to the offer the prompt queue shows first.
    // A finished download only installs (restarting the app) while Home is
    // still on top, so a player who already tapped Play keeps their run.
    if (!DemoMode.enabled) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        InAppUpdateService().checkForUpdate(canRestartNow: () => mounted && _onTop);
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route != _route && route != null) {
      if (_route != null) appRouteObserver.unsubscribe(this);
      _route = route;
      appRouteObserver.subscribe(this, route);
    }
  }

  @override
  void dispose() {
    appRouteObserver.unsubscribe(this);
    super.dispose();
  }

  /// Back on Home (e.g. after a run): offer whatever is now due.
  @override
  void didPopNext() {
    _refreshPolicyNotice();
    Future.delayed(const Duration(milliseconds: 600), () {
      if (mounted) _runPromptQueue();
    });
  }

  void _refreshPolicyNotice() {
    PrivacyPolicy.isCurrentVersionAccepted().then((accepted) {
      if (mounted && _policyNotice == accepted) setState(() => _policyNotice = !accepted);
    });
  }

  bool get _onTop => _route?.isCurrent ?? true;

  /// Home's interruptions, strictly one at a time: Play update offer
  /// (Android, not before the first run; ends the queue for that visit) ->
  /// walkthrough (first visit; ends the queue for that visit) -> daily
  /// bonus -> controls picker (after the first run) -> game-mode picker (after the first run) -> notification
  /// soft-ask (after onboarding). Each step is a no-op once done, so re-running on every
  /// return to Home is cheap.
  Future<void> _runPromptQueue() async {
    // Demo / profiling build: no prompts, straight into the autopilot run.
    if (DemoMode.enabled) {
      context.push(AppRoutes.playLoading, extra: DemoMode.startLevel);
      return;
    }
    if (_queueRunning || !mounted || !_onTop) return;
    _queueRunning = true;
    try {
      if (await _maybeShowUpdateOffer()) return;
      if (!mounted || !_onTop) return;
      if (await _checkWalkthrough()) {
        // Let the tour finish; the bonus waits for the next visit.
        await ref.read(walkthroughProvider.notifier).stream.firstWhere((s) => !s.isActive);
        return;
      }
      if (!mounted || !_onTop) return;
      await _checkDailyBonus();
      if (!mounted || !_onTop) return;
      final firstRun = FirstRunService.instance;
      if (firstRun.gamesStarted >= 1 && await _maybeOfferControls()) return;
      if (!mounted || !_onTop) return;
      if (firstRun.gamesStarted >= 1 && await _maybeShowGameModePrompt()) return;
      if (!mounted || !_onTop || !firstRun.hasCompletedOnboarding) return;
      await NotificationSoftAsk.maybeShow(context);
    } catch (e) {
      AppLogger.error('Home prompt queue failed', e);
    } finally {
      _queueRunning = false;
    }
  }

  /// Step 0: the Play update offer. Before the install's first run the
  /// check is not even awaited (the policy never offers then, and the
  /// walkthrough shouldn't wait on Play's up-to-5 s answer). When the offer
  /// shows it is the visit's only popup: "Update now" restarts the app
  /// anyway, and after "Later" one more dialog would be too much. True when
  /// it was shown.
  Future<bool> _maybeShowUpdateOffer() async {
    if (FirstRunService.instance.isFirstGame) return false;
    final updates = InAppUpdateService();
    final flow = await updates.checkForUpdate(canRestartNow: () => mounted && _onTop);
    if (flow != UpdateFlow.offer || !updates.offerPending) return false;
    if (!mounted || !_onTop) return false;
    await showPlayUpdateOfferDialog(context);
    return true;
  }

  /// The controls picker, once, after a new pilot's first run (never for
  /// someone who already chose, or who was here before the four schemes).
  Future<bool> _maybeOfferControls() async {
    final controls = ControlSettingsService.instance;
    if (FirstRunService.instance.hasCompletedOnboarding || !controls.pickerDue) {
      return false;
    }
    await controls.markPickerOffered();
    if (!mounted) return false;
    await FlightControlsScreen.open(context);
    return true;
  }

  /// One-time game-mode picker, offered after the first run (never in
  /// front of the first Play). Returns true when it was shown.
  Future<bool> _maybeShowGameModePrompt() async {
    if (!mounted) return false;
    final settingsCubit = context.read<GameSettingsCubit>();

    // Read the flag with a short hydration window. If the cubit is
    // already ready (overwhelmingly the case by the time the user taps
    // Play), this returns immediately. Falls back to direct storage on
    // a timeout so we never nag a user who already chose.
    bool alreadyPrompted;
    if (settingsCubit.state.isReady) {
      alreadyPrompted = settingsCubit.state.gameModeFirstLaunchPrompted;
    } else {
      try {
        final ready = await settingsCubit.stream
            .firstWhere((s) => s.isReady)
            .timeout(const Duration(seconds: 2));
        alreadyPrompted = ready.gameModeFirstLaunchPrompted;
      } catch (_) {
        alreadyPrompted = await getIt<StorageService>()
            .hasGameModeBeenPrompted();
      }
    }

    if (!mounted || alreadyPrompted) return false;

    final selected = await showCsDialog<GameMode>(
      context,
      barrierDismissible: false,
      builder: (sheetContext) =>
          _GameModeFirstLaunchSheet(initialMode: settingsCubit.state.gameMode),
    );

    if (selected != null) {
      await settingsCubit.setGameMode(selected);
    }
    await settingsCubit.markGameModePrompted();
    return true;
  }

  /// Starts the home walkthrough if it hasn't been completed. True when it
  /// started.
  Future<bool> _checkWalkthrough() async {
    final walkthroughNotifier = ref.read(walkthroughProvider.notifier);
    final isComplete = await walkthroughNotifier.isWalkthroughComplete(
      WalkthroughService.homeWalkthroughId,
    );

    if (!isComplete && mounted) {
      getIt<AnalyticsFacade>().trackWalkthroughStarted();
      walkthroughNotifier.start(
        walkthroughId: WalkthroughService.homeWalkthroughId,
        steps: HomeWalkthrough.getSteps(),
      );
      return true;
    }
    return false;
  }

  /// Reads the Drift daily-bonus row directly and applies the same
  /// local-day rule as [CoinsState.wasDailyBonusClaimedToday].
  Future<bool> _bonusClaimedTodayInDrift() async {
    try {
      final storage = StorageService();
      if (!storage.isInitialized) return false;
      final row = await storage.storeDao.getDailyBonusRow();
      if (row?.lastClaimUtcMs == null) return false;
      return CoinsState.initial()
          .copyWith(
            dailyBonusLastClaimUtcMs: row!.lastClaimUtcMs,
            dailyBonusLastClaimTzOffsetMinutes: row.lastClaimTzOffsetMinutes,
          )
          .wasDailyBonusClaimedToday;
    } catch (e) {
      AppLogger.error('Daily bonus Drift check failed', e);
      return false;
    }
  }

  /// Check and show daily bonus popup if available.
  /// Offline-first: reads CoinsCubit's local state. No network call.
  static bool _bonusOfferedThisSession = false;

  Future<void> _checkDailyBonus() async {
    if (!mounted) return;

    // Wait until CoinsCubit has hydrated from Drift. Before that its state
    // is the "never claimed" default, so checking early (slow cold start,
    // debug builds) popped the bonus again for a day already claimed.
    final coinsCubit = context.read<CoinsCubit>();
    if (!coinsCubit.state.isReady) {
      try {
        await coinsCubit.stream
            .firstWhere((s) => s.isReady)
            .timeout(const Duration(seconds: 10));
      } catch (_) {
        return; // Not ready (or errored): never risk a duplicate prompt.
      }
      if (!mounted) return;
    }

    // Frontend gate: already claimed today, skip everything. Drift is the
    // source of truth, so re-read the row directly rather than trusting
    // cubit state alone.
    if (coinsCubit.wasDailyBonusClaimedToday) return;
    if (await _bonusClaimedTodayInDrift()) return;
    if (!mounted) return;

    try {
      DailyBonusStatus? status;

      if (coinsCubit.state.canCollectDailyBonus) {
        final localBonus = coinsCubit.state.availableDailyBonus;
        if (localBonus != null) {
          status = DailyBonusStatus(
            canClaim: true,
            currentStreak: localBonus.day,
            todayReward: DailyBonusReward(
              day: localBonus.day,
              coins: localBonus.coins,
              bonusItem: localBonus.bonusItem,
            ),
            weekRewards: coinsCubit.state.dailyBonuses
                .map(
                  (b) => DailyBonusReward(
                    day: b.day,
                    coins: b.coins,
                    bonusItem: b.bonusItem,
                    claimed: b.isCollected,
                  ),
                )
                .toList(),
          );
        }
      }

      if (status == null || !status.canClaim || !mounted) return;
      // Offer the drop once per app session: the queue re-runs every time
      // Home comes back on top, and a dismissed drop popping up on each
      // return reads as nagging. It's offered again on the next launch.
      if (_bonusOfferedThisSession) return;
      _bonusOfferedThisSession = true;

      final theme = context.read<ThemeCubit>().state.currentTheme;

      // Offer a "claim 2×" via rewarded ad (players who see ads). Ads start
      // after Home, so the ad usually arrives while the popup is open.
      final bonusCoins = status.todayReward?.coins ?? 0;
      final ads = getIt.isRegistered<AdService>() ? getIt<AdService>() : null;
      final offerDouble = ads != null && ads.shouldReserveBannerSpace;

      await DailyBonusPopup.show(
        context: context,
        theme: theme,
        status: status,
        onClaim: () async {
          if (!mounted) return false;
          final success = await context.read<CoinsCubit>().collectDailyBonus();
          if (success) {
            getIt<AnalyticsFacade>().trackDailyBonusCollected();
            RewardToast.show(
              title: 'SUPPLY DROP',
              amount: '+$bonusCoins CR',
            );
          }
          return success;
        },
        canDouble: () => ads?.isRewardedReady ?? false,
        doubleReadiness: ads?.rewardedReadiness,
        onClaimDoubled: offerDouble
            ? () async {
                if (!mounted) return;
                final coins = context.read<CoinsCubit>();
                final ok = await coins.collectDailyBonus();
                if (!ok) return;
                getIt<AnalyticsFacade>().trackDailyBonusCollected();
                RewardToast.show(
                  title: 'SUPPLY DROP',
                  amount: '+$bonusCoins CR',
                );
                // Grant the same amount again on ad completion → 2× total.
                await ads.showRewarded(
                  onReward: () {
                    coins.earnCoins(
                      CoinEarningSource.dailyLogin,
                      customAmount: bonusCoins,
                      itemName: 'Supply Drop 2x',
                    );
                    RewardToast.show(
                      title: 'DROP DOUBLED',
                      amount: '+$bonusCoins CR',
                    );
                  },
                );
              }
            : null,
      );
    } catch (e) {
      AppLogger.error('Error checking daily bonus', e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final walkthroughState = ref.watch(walkthroughProvider);
    final theme = context.watch<ThemeCubit>().state.currentTheme;
    final authState = context.watch<AuthCubit>().state;

    return Stack(
      children: [
        Scaffold(
          backgroundColor: CsColors.bg,
          body: CsBackground(
            stars: true,
            child: SafeArea(
              bottom: false,
              child: Padding(
                // Leave room under the nav for the policy notice line so
                // the two don't overlap on short (landscape phone) screens.
                padding: context.cs.screenPadding +
                    EdgeInsets.only(bottom: _policyNotice ? context.cs(22) : 0),
                child: _HomeLayout(
                  topBar: _buildTopBar(context, authState),
                  hero: _buildHero(context, theme),
                  nav: _buildNav(context),
                ),
              ),
            ),
          ),
        ),

        // First-run privacy notice (notice-and-continue, like Snake
        // Classic): acceptance is recorded when the first run starts.
        if (_policyNotice)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SafeArea(
              top: false,
              child: Center(child: _PolicyNotice(onTap: () => context.push(AppRoutes.privacyPolicy))),
            ),
          ),

        // Walkthrough overlay
        if (walkthroughState.isActive && walkthroughState.currentStep != null)
          WalkthroughOverlay(
            step: walkthroughState.currentStep!,
            theme: theme,
            currentStepIndex: walkthroughState.currentStepIndex,
            totalSteps: walkthroughState.steps.length,
            onNext: () => ref.read(walkthroughProvider.notifier).next(),
            onSkip: () => ref.read(walkthroughProvider.notifier).skip(),
          ),

        // Sync restore overlay is mounted globally in
        // CosmoStrikeApp.builder so it appears regardless
        // of which screen is active during the pull.
      ],
    );
  }

  /// Top bar: lockup left; telemetry, overflow tools, settings and the
  /// prism-ringed avatar right.
  Widget _buildTopBar(BuildContext context, AuthState authState) {
    final cs = context.cs;
    final t = cs.type;
    final meta = t.mono(12, color: CsColors.ink, weight: FontWeight.w700, em: 0.06);
    final adsOn = getIt.isRegistered<AdService>() && getIt<AdService>().adsEnabled;

    Widget tapText(
      String text,
      VoidCallback onTap, {
      Key? key,
      TextStyle? style,
      String? semanticLabel,
      String? tooltip,
      Widget? child,
    }) {
      final w = CsPressable(
        key: key,
        onTap: onTap,
        semanticLabel: semanticLabel ?? text,
        child: SizedBox(
          height: 44,
          child: Center(
            child: ExcludeSemantics(child: child ?? Text(text, maxLines: 1, style: style ?? meta)),
          ),
        ),
      );
      return tooltip == null ? w : Tooltip(message: tooltip, excludeFromSemantics: true, child: w);
    }

    return Container(
      height: 50,
      padding: const EdgeInsets.only(bottom: 6),
      decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: CsColors.lineSubtle, width: 1.5))),
      child: Row(
        children: [
          Expanded(flex: 2, child: _buildMission(context)),
          SizedBox(width: cs(16)),
          Expanded(
            flex: 5,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  tapText(
                    'BEST ${_formatCoins(context.watch<GameSettingsCubit>().state.highScore)}',
                    () => context.push(AppRoutes.statistics),
                    semanticLabel:
                        'Best score '
                        '${context.watch<GameSettingsCubit>().state.highScore}. Open Service Record',
                  ),
                  SizedBox(width: cs(22)),
                  BlocBuilder<CoinsCubit, CoinsState>(
                    builder: (context, coinsState) => tapText(
                      'CR ${_formatCoins(coinsState.total)}',
                      () => context.push(AppRoutes.store),
                      key: HomeWalkthrough.coinsKey,
                      tooltip: 'Credits',
                      semanticLabel: 'Credits: ${coinsState.total}. Open Armory',
                      // Rolls when the balance changes (claims, buys, ads).
                      child: CsOdometer(
                        value: coinsState.total,
                        format: (v) => 'CR ${_formatCoins(v)}',
                        style: meta,
                      ),
                    ),
                  ),
                  // EARN — rewarded ad for free coins, free users only.
                  if (adsOn) ...[
                    SizedBox(width: cs(12)),
                    Tooltip(
                      message: 'Watch an ad for ${AdService.freeCoinsPerAd} credits',
                      excludeFromSemantics: true,
                      child: CsPressable(
                        onTap: () => _watchForCoins(context),
                        semanticLabel: 'Watch an ad for ${AdService.freeCoinsPerAd} credits',
                        child: SizedBox(
                          height: 44,
                          child: Center(
                            child: ExcludeSemantics(
                              child: CsChip(
                                '+${AdService.freeCoinsPerAd} CR',
                                kind: CsChipKind.outline,
                                icon: Symbols.play_circle_rounded,
                                size: 10,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                  SizedBox(width: cs(22)),
                  ListenableBuilder(
                    listenable: getIt<ProgressionService>(),
                    builder: (context, _) => tapText(
                      'LV ${getIt<ProgressionService>().level.toString().padLeft(2, '0')}',
                      () => context.push(AppRoutes.profile),
                      style: meta.copyWith(color: CsColors.ink),
                      semanticLabel: 'Pilot Rank ${getIt<ProgressionService>().level}. Open Pilot File',
                      child: CsOdometer(
                        value: getIt<ProgressionService>().level,
                        format: (v) => 'LV ${v.toString().padLeft(2, '0')}',
                        style: meta.copyWith(color: CsColors.ink),
                      ),
                    ),
                  ),
                  SizedBox(width: cs(14)),
                  _HomeMoreMenu(
                    onShare: () => ShareService().shareApp(),
                    onAbout: () => showCreditsDialog(context, context.read<ThemeCubit>().state.currentTheme),
                    onHelp: () => context.push(AppRoutes.instructions),
                    onDebugLogs: kDebugMode
                        ? () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (context) => TalkerScreen(talker: AppLogger.instance),
                              ),
                            )
                        : null,
                  ),
                  CsIconButton(
                    key: HomeWalkthrough.settingsKey,
                    icon: Symbols.settings_rounded,
                    size: 38,
                    color: CsColors.ink70,
                    tooltip: 'Settings',
                    onPressed: () => context.push(AppRoutes.settings),
                  ),
                  SizedBox(width: cs(8)),
                  CsPressable(
                    key: HomeWalkthrough.profileKey,
                    semanticLabel: 'Pilot File',
                    onTap: () => context.push(AppRoutes.profile),
                    child: CsAvatarRing(
                      name: authState.displayName,
                      size: 34,
                      image: authState.isSignedIn && (authState.photoURL?.isNotEmpty ?? false)
                          ? NetworkImage(authState.photoURL!)
                          : null,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  int _nextLevel(List<StageProgressRow> rows) => rows
      .where((r) => r.unlocked)
      .fold(1, (best, r) => r.stageId > best ? r.stageId : best);

  /// "10 / CRYSTAL EXPANSE": where the next launch goes.
  Widget _buildMission(BuildContext context) => StreamBuilder<List<StageProgressRow>>(
        stream: _stagesStream,
        builder: (context, snap) {
          final level = _nextLevel(snap.data ?? const []);
          return Text(
            '${level.toString().padLeft(2, '0')}  /  ${CampaignCatalog.biomeNameFor(level)}'.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.type.mono(12, color: CsColors.ink, weight: FontWeight.w700, em: .08),
          );
        },
      );

  /// The game's name beside the logo ship, then one row of big keys.
  Widget _buildHero(BuildContext context, GameTheme theme) {
    final cs = context.cs;
    final played = !FirstRunService.instance.isFirstGame;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Row(children: [
            Expanded(
              flex: 9,
              child: CsFadeUp(
                child: const SizedBox.expand(
                  // Fills the space a tablet has instead of floating in it.
                  child: FittedBox(
                    fit: BoxFit.contain,
                    alignment: Alignment.centerLeft,
                    child: CsHeroWordmark(),
                  ),
                ),
              ),
            ),
            const Expanded(flex: 11, child: _HeroShip()),
          ]),
        ),
        SizedBox(height: cs(10)),
        CsFadeUp(
          index: 3,
          child: Row(children: [
            Expanded(
              flex: 27,
              child: _HomeKey(
                key: HomeWalkthrough.playButtonKey,
                label: played ? 'Launch' : 'First flight',
                primary: true,
                onTap: () => _launch(context),
              ),
            ),
            SizedBox(width: cs(12)),
            // Daily Run: today's seeded run, scored on the daily board.
            Expanded(
              flex: 20,
              child: _HomeKey(
                label: 'Daily run',
                loading: _dailyLoading,
                onTap: _dailyLoading ? null : _launchDailyRun,
              ),
            ),
            SizedBox(width: cs(12)),
            Expanded(
              flex: 20,
              child: _HomeKey(label: 'Campaign', onTap: () => context.push(AppRoutes.levelSelect)),
            ),
            SizedBox(width: cs(12)),
            Expanded(
              flex: 20,
              child: _HomeKey(
                key: HomeWalkthrough.cosmeticsKey,
                label: 'Hangar',
                onTap: () => context.push(AppRoutes.hangar),
              ),
            ),
            SizedBox(width: cs(12)),
            Expanded(flex: 10, child: _HomeKey(label: 'Mode', onTap: _pickMode)),
            _buildGearKey(theme),
          ]),
        ),
        SizedBox(height: cs(12)),
      ],
    );
  }

  Future<void> _pickMode() async {
    final settings = context.read<GameSettingsCubit>();
    final picked = await showCsDialog<GameMode>(
      context,
      builder: (_) => _GameModeFirstLaunchSheet(initialMode: settings.state.gameMode),
    );
    if (picked != null) await settings.setGameMode(picked);
  }

  bool _dailyLoading = false;

  Future<void> _launchDailyRun() async {
    setState(() => _dailyLoading = true);
    try {
      await DailyRunService.launch(context);
    } finally {
      if (mounted) setState(() => _dailyLoading = false);
    }
  }

  Future<void> _launch(BuildContext context) async {
    // Drop STRAIGHT into the next unlocked level — the "continue"
    // target — so the most common intent (just keep playing) is a
    // single tap with no campaign screen in the way. Routes through the
    // pre-game loader (which pushReplacements to /game so back from the
    // game lands here).
    final startLevel = await getIt<AppDatabase>().stageProgressDao.getFurthestUnlocked();
    if (!context.mounted) return;
    context.push(AppRoutes.playLoading, extra: startLevel);
  }

  late final Stream<List<StageProgressRow>> _stagesStream =
      getIt<AppDatabase>().stageProgressDao.watchAll();


  /// "GEAR 03" / "ARMED". Hidden with no inventory.
  Widget _buildGearKey(GameTheme theme) => BlocBuilder<PowerUpCubit, PowerUpState>(
        builder: (context, state) {
          if (state.totalOwned == 0) return const SizedBox.shrink();
          final armed = state.armed;
          return Padding(
            padding: EdgeInsets.only(left: context.cs(12)),
            child: SizedBox(
              width: context.cs(100),
              child: _HomeKey(
                label: armed != null ? 'Armed' : 'Gear ${state.totalOwned.toString().padLeft(2, '0')}',
                semanticLabel: armed != null
                    ? 'Tactical Gear, ${CsIcons.powerUpLabel(armed)} armed'
                    : 'Tactical Gear, ${state.totalOwned} in stock',
                onTap: () => _openLoadoutSheet(theme, state),
              ),
            ),
          );
        },
      );

  void _openLoadoutSheet(GameTheme theme, PowerUpState state) {
    showCsDialog(
      context,
      builder: (sheetContext) => _LoadoutSheet(theme: theme),
    );
  }

  /// Rewarded "watch for coins" from the home top bar. Honours the daily
  /// cap; credits offline-first via CoinsCubit.
  Future<void> _watchForCoins(BuildContext context) async {
    final ads = getIt<AdService>();
    if (!ads.canShowFreeCoinAd) {
      showCsToast(
        context,
        ads.freeCoinAdsRemainingToday == 0
            ? "Daily free-credit limit reached. Back tomorrow."
            : 'No ad available. Try again shortly.',
      );
      return;
    }
    final coins = context.read<CoinsCubit>();
    await ads.showRewardedForCoins(
      onCoins: (amount) async {
        // Deposit first (offline-first via CoinsCubit), confirm after.
        await coins.earnCoins(
          CoinEarningSource.watchedAd,
          customAmount: amount,
          itemName: 'Watched ad',
          metadata: const {'placement': 'home_free_coins'},
        );
        RewardToast.show(amount: '+$amount CR');
      },
    );
  }

  /// Bottom nav: six primary destinations, icon over label, each a full
  /// ≥48dp cell. Standings, Squadron, Service Record and Commendations live
  /// in the Pilot File (avatar, top right).
  Widget _buildNav(BuildContext context) {
    final daily = ref.watch(dailyChallengesProvider);
    final unclaimed = _getDailyChallengesBadge();
    final passTier = context.watch<BattlePassCubit>().state.currentTier;
    final dailyProgress = daily.totalCount > 0 ? '${daily.completedCount}/${daily.totalCount}' : null;

    final items = <Widget>[
      HomeNavItem(
        key: HomeWalkthrough.dailyChallengesKey,
        icon: Symbols.task_alt_rounded,
        label: 'Directives',
        badge: dailyProgress,
        dot: unclaimed != null,
        semanticLabel: [
          'Daily Directives',
          if (dailyProgress != null) '${daily.completedCount} of ${daily.totalCount} complete',
          if (unclaimed != null) 'reward ready',
        ].join(', '),
        onTap: () => context.push(AppRoutes.dailyChallenges),
      ),
      HomeNavItem(
        icon: Symbols.military_tech_rounded,
        label: 'Frontline',
        badge: 'T$passTier',
        semanticLabel: 'Frontline, tier $passTier',
        onTap: () => context.push(AppRoutes.battlePass),
      ),
      HomeNavItem(
        icon: Symbols.trophy_rounded,
        label: 'Cups',
        semanticLabel: 'Sector Cups',
        onTap: () => context.push(AppRoutes.tournaments),
      ),
      HomeNavItem(
        icon: Symbols.leaderboard_rounded,
        label: 'Ranks',
        semanticLabel: 'Standings',
        onTap: () => context.push(AppRoutes.leaderboard),
      ),
      HomeNavItem(
        icon: Symbols.workspace_premium_rounded,
        label: 'All access',
        onTap: () => context.push(AppRoutes.premiumBenefits),
      ),
      HomeNavItem(
        key: HomeWalkthrough.storeKey,
        icon: Symbols.storefront_rounded,
        label: 'Armory',
        onTap: () => context.push(AppRoutes.store),
      ),
    ];

    return HomeNavBar(items: items);
  }

  /// Format coin balance for display (e.g., 1.2K, 1.5M)
  String _formatCoins(int coins) {
    if (coins >= 1000000) {
      final value = coins / 1000000;
      return '${value.toStringAsFixed(value >= 10 ? 0 : 1)}M';
    } else if (coins >= 1000) {
      final value = coins / 1000;
      return '${value.toStringAsFixed(value >= 10 ? 0 : 1)}K';
    }
    return '$coins';
  }

  /// Get the badge count for daily challenges (unclaimed rewards).
  /// Watches the Riverpod provider so the home screen rebuilds and the
  /// badge updates the moment a reward is claimed elsewhere.
  int? _getDailyChallengesBadge() {
    final count = ref.watch(unclaimedRewardsCountProvider);
    return count > 0 ? count : null;
  }
}

/// Lays out the menu: top bar, hero, bottom nav, standing on a strip of the
/// game's own ground.
class _HomeLayout extends StatelessWidget {
  const _HomeLayout({required this.topBar, required this.hero, required this.nav});
  final Widget topBar;
  final Widget hero;
  final Widget nav;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final pad = cs.screenPadding;
    final safe = MediaQuery.paddingOf(context);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: -pad.left - safe.left,
          right: -pad.right - safe.right,
          bottom: -pad.bottom - safe.bottom - cs(26),
          height: cs(104) + safe.bottom,
          child: const IgnorePointer(child: ExcludeSemantics(child: CsPixelGround())),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [topBar, SizedBox(height: cs(6)), Expanded(child: hero), nav],
        ),
      ],
    );
  }
}

/// A big key in Home's action row.
class _HomeKey extends StatelessWidget {
  const _HomeKey({
    super.key,
    required this.label,
    required this.onTap,
    this.primary = false,
    this.loading = false,
    this.semanticLabel,
  });
  final String label;
  final VoidCallback? onTap;
  final bool primary;
  final bool loading;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final fg = primary ? CsColors.onLight : CsColors.ink;
    return CsPressable(
      onTap: onTap,
      haptic: CsHaptic.light,
      semanticLabel: semanticLabel ?? label,
      child: Container(
        height: cs(58).clamp(48.0, 84.0),
        padding: EdgeInsets.symmetric(horizontal: cs(8)),
        alignment: Alignment.center,
        decoration: ShapeDecoration(
          color: primary ? CsColors.ink : CsColors.raised,
          shape: CsBox(
              side: BorderSide(color: primary ? CsColors.ink : CsColors.lineSubtle, width: 1.3)),
        ),
        child: ExcludeSemantics(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(
                loading ? 'LOADING' : label.toUpperCase(),
                maxLines: 1,
                style: cs.type.display(primary ? 20 : 16,
                    weight: FontWeight.w700, em: .05, height: 1, color: fg),
              ),
              if (primary)
                Icon(Symbols.chevron_right_rounded, size: cs(28), weight: 700, color: fg),
            ]),
          ),
        ),
      ),
    );
  }
}

/// The Twin Engine inside its fading frames, engine running, firing dashes.
/// Moves in whole dots, a few times a second, like an old screen saver.
class _HeroShip extends StatefulWidget {
  const _HeroShip();

  @override
  State<_HeroShip> createState() => _HeroShipState();
}

class _HeroShipState extends State<_HeroShip> with SingleTickerProviderStateMixin {
  late final AnimationController _clock =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (CsReduceMotion.of(context)) {
      _clock.stop();
    } else if (!_clock.isAnimating) {
      _clock.repeat();
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: LayoutBuilder(builder: (context, c) {
          final dot = math.min(c.maxWidth / 38, c.maxHeight / 19);
          return Stack(alignment: Alignment.center, children: [
            Positioned.fill(child: CustomPaint(painter: _FramesPainter(dot))),
            AnimatedBuilder(
              animation: _clock,
              builder: (context, _) {
                final step = (_clock.value * 16).floor();
                final bob = const [0, 0, 1, 1, 1, 1, 0, 0][step ~/ 2] * dot;
                return Transform.translate(
                  offset: Offset(0, bob),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    CsPixelArt('assets/game/player/player_exhaust_sheet.png',
                        dot: dot, frames: 3, frame: step),
                    CsPixelArt(CsPixelArt.ship, dot: dot),
                    SizedBox(
                      width: dot * 10,
                      height: dot,
                      child: CustomPaint(painter: _ShotsPainter(dot, step)),
                    ),
                  ]),
                );
              },
            ),
          ]);
        }),
      );
}

class _FramesPainter extends CustomPainter {
  _FramesPainter(this.dot);
  final double dot;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    for (var i = 0; i < 4; i++) {
      final r = Rect.fromCenter(
          center: c, width: dot * (17 + i * 5.5), height: dot * (9.5 + i * 3));
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(5)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = CsColors.lineSubtle.withValues(alpha: .8 - i * .17),
      );
    }
  }

  @override
  bool shouldRepaint(_FramesPainter old) => old.dot != dot;
}

class _ShotsPainter extends CustomPainter {
  _ShotsPainter(this.dot, this.step);
  final double dot;
  final int step;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = CsColors.ink;
    for (var i = 0; i < 3; i++) {
      final x = ((i * 4 + step) % 12 - 1) * dot;
      if (x < 0 || x > size.width - dot * 2) continue;
      canvas.drawRect(Rect.fromLTWH(x, 0, dot * 2, dot * .9), p);
    }
  }

  @override
  bool shouldRepaint(_ShotsPainter old) => old.step != step || old.dot != dot;
}

class _HomeMoreMenu extends StatelessWidget {
  const _HomeMoreMenu({required this.onShare, required this.onAbout, required this.onHelp, this.onDebugLogs});
  final VoidCallback onShare;
  final VoidCallback onAbout;
  final VoidCallback onHelp;

  /// Debug builds only: opens the Talker log viewer.
  final VoidCallback? onDebugLogs;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<int>(
      tooltip: 'More',
      padding: EdgeInsets.zero,
      offset: const Offset(0, 44),
      onSelected: (v) => switch (v) {
        0 => onHelp(),
        1 => onShare(),
        3 => onDebugLogs?.call(),
        _ => onAbout(),
      },
      itemBuilder: (context) {
        PopupMenuItem<int> row(int v, IconData icon, String label) => PopupMenuItem(
              value: v,
              child: Row(children: [
                Icon(icon, size: 18, color: CsColors.ink60),
                const SizedBox(width: 12),
                Text(label, style: context.type.rowTitle.copyWith(fontSize: 14)),
              ]),
            );
        return [
          row(0, Symbols.help_rounded, 'How to play'),
          row(1, Symbols.share_rounded, 'Share the game'),
          row(2, Symbols.info_rounded, 'About'),
          if (onDebugLogs != null) row(3, Symbols.bug_report_rounded, 'Debug logs'),
        ];
      },
      child: SizedBox(
        width: 44,
        height: 44,
        child: Center(
          child: Container(
            width: context.cs(38),
            height: context.cs(38),
            decoration: const ShapeDecoration(
                color: CsColors.raised,
                shape: CsBox(side: BorderSide(color: CsColors.lineSubtle, width: 1.3))),
            child: Icon(Symbols.more_horiz_rounded, size: context.cs(22), color: CsColors.ink),
          ),
        ),
      ),
    );
  }
}

/// Shared centred-dialog frame for the first-launch choosers.
class _ChoiceDialog extends StatelessWidget {
  const _ChoiceDialog({
    required this.eyebrow,
    required this.title,
    required this.options,
    required this.footer,
    required this.cta,
  });

  final String eyebrow;
  final String title;
  final Widget options;
  final Widget footer;
  final Widget cta;

  @override
  Widget build(BuildContext context) {
    return CsDialog(
      maxWidth: 640,
      eyebrow: eyebrow,
      title: title,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [options, SizedBox(height: context.cs(14)), footer],
      ),
      actions: [cta],
    );
  }
}

/// First-launch control chooser: touch-drag steering vs on-screen D-pad.
/// Pops `true` for D-pad, `false` for touch.
class _GameModeFirstLaunchSheet extends StatefulWidget {
  const _GameModeFirstLaunchSheet({required this.initialMode});

  final GameMode initialMode;

  @override
  State<_GameModeFirstLaunchSheet> createState() => _GameModeFirstLaunchSheetState();
}

class _GameModeFirstLaunchSheetState extends State<_GameModeFirstLaunchSheet> {
  late GameMode _selected = widget.initialMode;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final t = cs.type;
    const modes = GameMode.values;
    const cols = 4;
    return _ChoiceDialog(
      eyebrow: 'Flight mode',
      title: 'Choose your mode',
      options: Column(mainAxisSize: MainAxisSize.min, children: [
        for (var r = 0; r * cols < modes.length; r++) ...[
          if (r > 0) SizedBox(height: cs(8)),
          Row(children: [
            for (var c = 0; c < cols; c++) ...[
              if (c > 0) SizedBox(width: cs(8)),
              Expanded(
                child: r * cols + c < modes.length ? _modeTile(modes[r * cols + c]) : const SizedBox.shrink(),
              ),
            ],
          ]),
        ],
      ]),
      footer: SizedBox(
        height: cs(34),
        child: Text(_selected.description, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.body),
      ),
      cta: CsButton.primary(
        label: 'Lock in',
        onPressed: () => Navigator.of(context).pop(_selected),
      ),
    );
  }

  Widget _modeTile(GameMode mode) {
    final cs = context.cs;
    final on = _selected == mode;
    return CsTile(
      state: on ? CsTileState.current : CsTileState.future,
      onTap: () => setState(() => _selected = mode),
      height: cs(64).clamp(48.0, 96.0),
      padding: EdgeInsets.symmetric(horizontal: cs(10), vertical: cs(8)),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(CsIcons.mode(mode), size: cs(18), color: on ? CsColors.ink : CsColors.ink45),
        SizedBox(height: cs(6)),
        Text(
          mode.name.toUpperCase(),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: cs.type.mono(9, color: on ? CsColors.ink : CsColors.ink55),
        ),
      ]),
    );
  }
}

/// Pre-game power-up loadout. Lists every type the user owns, highlights
/// the armed one, and lets them switch / unarm. Closing leaves the previous
/// selection intact — a passive viewer/editor, not a wizard.
class _LoadoutSheet extends StatelessWidget {
  const _LoadoutSheet({required this.theme});
  final GameTheme theme;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<PowerUpCubit, PowerUpState>(
      builder: (context, state) {
        final cs = context.cs;
        final t = cs.type;
        final entries = state.inventory.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
        return CsDialog(
          maxWidth: 600,
          eyebrow: 'Tactical Gear',
          title: 'Arm gear',
          message: 'Arm one piece of gear. It engages 5 seconds into your next run.',
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Rewarded — grab a free Afterburner without spending credits.
              RewardedActionButton(
                theme: theme,
                icon: Symbols.bolt_rounded,
                label: 'Watch ad · free Afterburner',
                capKey: AdService.capFreePowerUp,
                onWatch: () async {
                  final powerUps = context.read<PowerUpCubit>();
                  await getIt<AdService>().showRewardedCapped(
                    capKey: AdService.capFreePowerUp,
                    onReward: () {
                      powerUps.grantFreePowerUp();
                      RewardToast.show(icon: Symbols.bolt_rounded, amount: '+1 AFTERBURNER');
                    },
                  );
                },
              ),
              SizedBox(height: cs(8)),
              if (entries.isEmpty)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: cs(20)),
                  child: Text('No gear in stock. Resupply at the Armory.',
                      textAlign: TextAlign.center, style: t.body),
                )
              else
                for (final e in entries)
                  CsListRow(
                    title: CsIcons.powerUpLabel(e.key),
                    subtitle: 'In stock · ${e.value}',
                    leading: CsIconDisc(
                      CsIcons.powerUp(e.key),
                      color: state.armed == e.key ? CsColors.gold : CsColors.ink60,
                    ),
                    trailing: state.armed == e.key
                        ? const CsChip('Armed', kind: CsChipKind.gold)
                        : Icon(Symbols.add_circle_rounded, size: cs(22), color: CsColors.ink45),
                    onTap: () {
                      final cubit = context.read<PowerUpCubit>();
                      state.armed == e.key ? cubit.unarm() : cubit.arm(e.key);
                    },
                  ),
            ],
          ),
          actions: [CsButton.primary(label: 'Done', onPressed: () => Navigator.of(context).pop())],
        );
      },
    );
  }
}

/// One mono line under the nav: "By playing you agree to our Privacy Policy".
class _PolicyNotice extends StatelessWidget {
  const _PolicyNotice({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    // Positioned in Home's Stack outside the Scaffold, so it needs its own
    // Material — without one the text inherits Flutter's fallback style
    // (yellow double underline).
    return Material(
      type: MaterialType.transparency,
      child: CsPressable(
        onTap: onTap,
        semanticLabel: 'Read the Privacy Policy',
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: context.cs(12), vertical: context.cs(6)),
          child: Text.rich(
            TextSpan(style: t.micro, children: [
              const TextSpan(text: 'BY PLAYING YOU AGREE TO OUR '),
              TextSpan(
                text: 'PRIVACY POLICY',
                style: t.micro.copyWith(color: CsColors.ink70, decoration: TextDecoration.underline),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
