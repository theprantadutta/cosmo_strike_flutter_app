import 'dart:math' as math;

import '../debug/demo_mode.dart';
import '../utils/title_case.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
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
  /// bonus -> game-mode picker (after the first run) -> notification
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
    final meta = t.mono(11, color: CsColors.ink60, em: 0.12);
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

    return SizedBox(
      height: 44,
      child: Row(
        children: [
          const CsLogoLockup(),
          const Spacer(),
          Flexible(
            flex: 0,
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
                    bordered: false,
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

  /// Hero: mission label, the next level's name set huge with the prism on
  /// its tail, and the LAUNCH pill + loadout + campaign access.
  Widget _buildHero(BuildContext context, GameTheme theme) {
    final cs = context.cs;
    final t = cs.type;
    return StreamBuilder<List<StageProgressRow>>(
      stream: _stagesStream,
      builder: (context, snap) {
        final rows = snap.data ?? const <StageProgressRow>[];
        final unlocked = rows.where((r) => r.unlocked).map((r) => r.stageId);
        final level = unlocked.isEmpty ? 1 : unlocked.reduce((a, b) => a > b ? a : b);
        final name = titleCaseName(CampaignCatalog.levelNameFor(level));
        final biome = CampaignCatalog.biomeNameFor(level);

        // Entrance: mission label -> title -> actions fade up in sequence.
        // Home stays mounted under pushed routes, so this plays on first
        // mount only, never when the player comes back from a screen.
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CsFadeUp(
              child: Text(
                'MISSION ${level.toString().padLeft(2, '0')} / $biome',
                style: t.mono(11, em: 0.16, color: CsColors.ink55),
              ),
            ),
            SizedBox(height: cs(16)),
            CsFadeUp(index: 2, distance: 14, child: _HeroTitle(name: name)),
            SizedBox(height: cs(22)),
            CsFadeUp(index: 4, child: Wrap(
              spacing: cs(14),
              runSpacing: cs(8),
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                CsButton.primary(
                  key: HomeWalkthrough.playButtonKey,
                  label: 'Launch',
                  trailingIcon: Symbols.arrow_forward_rounded,
                  onPressed: () => _launch(context),
                ),
                // Daily Run: today's seeded run, scored on the daily board.
                CsButton.secondary(
                  label: 'Daily run',
                  icon: Symbols.event_rounded,
                  loading: _dailyLoading,
                  onPressed: _dailyLoading ? null : _launchDailyRun,
                ),
                _buildLoadoutChip(theme),
                CsButton.text(
                  label: 'Campaign',
                  size: CsButtonSize.small,
                  icon: Symbols.grid_view_rounded,
                  onPressed: () => context.push(AppRoutes.levelSelect),
                ),
              ],
            )),
          ],
        );
      },
    );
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


  /// "GEAR · 03 ▾" / "ARMED · AFTERBURNER ▾". Hidden with no inventory.
  Widget _buildLoadoutChip(GameTheme theme) {
    return BlocBuilder<PowerUpCubit, PowerUpState>(
      builder: (context, powerUpState) {
        if (powerUpState.totalOwned == 0) return const SizedBox.shrink();
        final cs = context.cs;
        final armed = powerUpState.armed;
        final label = armed != null
            ? 'ARMED · ${CsIcons.powerUpLabel(armed).toUpperCase()}'
            : 'GEAR · ${powerUpState.totalOwned.toString().padLeft(2, '0')}';
        return CsPressable(
          onTap: () => _openLoadoutSheet(theme, powerUpState),
          semanticLabel: 'Tactical Gear',
          child: SizedBox(
            height: 44,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (armed != null) ...[
                Icon(CsIcons.powerUp(armed), size: cs(16), color: CsColors.gold),
                SizedBox(width: cs(6)),
              ],
              Text(label,
                  style: cs.type.mono(12, em: 0.08, color: armed != null ? CsColors.gold : CsColors.ink60)),
              SizedBox(width: cs(4)),
              Icon(Symbols.expand_more_rounded, size: cs(16), color: CsColors.ink45),
            ]),
          ),
        );
      },
    );
  }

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
        badgeColor: CsColors.pink,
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
        key: HomeWalkthrough.cosmeticsKey,
        icon: Symbols.rocket_rounded,
        label: 'Hangar',
        onTap: () => context.push(AppRoutes.hangar),
      ),
      HomeNavItem(
        icon: Symbols.workspace_premium_rounded,
        label: 'Command',
        semanticLabel: 'Strike Command',
        onTap: () => context.push(AppRoutes.premiumBenefits),
      ),
      HomeNavItem(
        key: HomeWalkthrough.storeKey,
        icon: Symbols.storefront_rounded,
        label: 'Armory',
        color: CsColors.gold,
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

/// Lays out the menu: top bar, hero (vertically centred in the free space),
/// bottom nav, with the eclipse scene bleeding off the right edge behind the
/// content. Works from a 640x360 phone up to a 13" iPad: the scene is sized
/// from the available height.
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
    return LayoutBuilder(builder: (context, c) {
      return Stack(
        clipBehavior: Clip.none,
        children: [
          // Behind everything; bleeds past the screen padding to the edges.
          Positioned(
            left: -pad.left - safe.left,
            top: -pad.top - safe.top,
            right: -pad.right - safe.right,
            bottom: -pad.bottom - safe.bottom,
            child: const IgnorePointer(child: _EclipseHero()),
          ),
          // Full-bleed fade under the nav: the eclipse art dissolves into
          // the canvas so the labels sit on near-black without a box.
          Positioned(
            left: -pad.left - safe.left,
            right: -pad.right - safe.right,
            bottom: -pad.bottom - safe.bottom,
            height: cs(150) + pad.bottom + safe.bottom,
            child: const IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [0, 0.45, 1],
                    colors: [Color(0x000A0A0D), Color(0xB30A0A0D), Color(0xF50A0A0D)],
                  ),
                ),
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              topBar,
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: c.maxWidth * 0.82),
                    child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: hero),
                  ),
                ),
              ),
              nav,
            ],
          ),
        ],
      );
    });
  }
}

/// Two-line hero name: all but the last word on line 1, the last word on
/// line 2 with its second half in prism ("Iron / Dread·nought").
class _HeroTitle extends StatelessWidget {
  const _HeroTitle({required this.name});
  final String name;

  @override
  Widget build(BuildContext context) {
    final st = context.type.hero;
    final words = name.split(' ');
    final last = words.removeLast();
    final cut = (last.length / 2).floor().clamp(1, last.length - 1);
    final line2a = last.length > 1 ? last.substring(0, cut) : last;
    final line2b = last.length > 1 ? last.substring(cut) : '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (words.isNotEmpty) Text(words.join(' '), maxLines: 1, style: st),
        Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic, children: [
          Text(line2a, maxLines: 1, style: st),
          if (line2b.isNotEmpty) CsPrismText(line2b, style: st, maxLines: 1),
        ]),
      ],
    );
  }
}

/// Home hero art: a near-black planet sinking off the bottom-right corner,
/// its limb lit by a thin prism rim (an eclipse), a faint orbit line, and the
/// player ship gliding over it with a lit engine. Black canvas + prism as the
/// accent — the planet is painted once; only the ship animates.
class _EclipseHero extends StatefulWidget {
  const _EclipseHero();

  @override
  State<_EclipseHero> createState() => _EclipseHeroState();
}

class _EclipseHeroState extends State<_EclipseHero> with SingleTickerProviderStateMixin {
  late final AnimationController _drift =
      AnimationController(vsync: this, duration: const Duration(seconds: 6));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Respect the system "reduce motion" setting.
    if (MediaQuery.of(context).disableAnimations) {
      _drift.stop();
    } else if (!_drift.isAnimating) {
      _drift.repeat();
    }
  }

  @override
  void dispose() {
    _drift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth, h = c.maxHeight;
      final geo = _EclipseGeometry(Size(w, h));
      final shipW = math.min(w * 0.2, h * 0.3);
      return Stack(clipBehavior: Clip.none, children: [
        Positioned.fill(
          child: RepaintBoundary(child: CustomPaint(painter: _EclipsePainter(geo))),
        ),
        AnimatedBuilder(
          animation: _drift,
          builder: (context, child) {
            final t = _drift.value * 2 * math.pi;
            final bob = math.sin(t) * h * 0.012;
            final sway = math.sin(t * 0.5) * w * 0.008;
            return Positioned(
              left: geo.ship.dx - shipW / 2 + sway,
              top: geo.ship.dy - shipW * 0.33 + bob,
              width: shipW,
              child: Transform.rotate(
                angle: -0.06 + math.cos(t) * 0.012,
                child: CustomPaint(
                  painter: _ThrustPainter(pulse: 0.75 + 0.25 * math.sin(t * 4)),
                  child: child,
                ),
              ),
            );
          },
          child: Image.asset('assets/images/ui/ship-hero.png', fit: BoxFit.contain),
        ),
      ]);
    });
  }
}

/// Shared layout for the scene so the painter and the ship agree.
class _EclipseGeometry {
  _EclipseGeometry(this.size)
      : r = _radius(size),
        center = Offset(size.width * 0.80, size.height * 0.44 + _radius(size)),
        ship = Offset(size.width * 0.66, size.height * 0.30);

  // The scene spans the whole screen; the planet lives in the right ~40%.
  static double _radius(Size s) => math.min(s.height * 0.72, s.width * 0.42);

  final Size size;
  final double r;
  final Offset center;
  final Offset ship;

  /// Direction the light comes from (top-left), as a unit vector.
  static const light = Offset(-0.62, -0.78);
}

class _EclipsePainter extends CustomPainter {
  _EclipsePainter(this.g);
  final _EclipseGeometry g;

  @override
  void paint(Canvas canvas, Size size) {
    final c = g.center, r = g.r;
    final bounds = Offset.zero & size;
    final litPoint = c + _EclipseGeometry.light * r;

    // Fades anything on the dark (bottom-right) side of the planet.
    Shader litMask(double reach) => LinearGradient(
          begin: Alignment(
            (litPoint.dx / size.width) * 2 - 1,
            (litPoint.dy / size.height) * 2 - 1,
          ),
          end: Alignment(
            ((c.dx - _EclipseGeometry.light.dx * r * reach) / size.width) * 2 - 1,
            ((c.dy - _EclipseGeometry.light.dy * r * reach) / size.height) * 2 - 1,
          ),
          colors: const [Color(0xFFFFFFFF), Color(0x00FFFFFF)],
        ).createShader(bounds);

    // 1. Atmosphere: soft prism-violet halo hugging the lit limb.
    canvas.saveLayer(bounds, Paint());
    final haloR = r * 1.32;
    canvas.drawCircle(
      c,
      haloR,
      Paint()
        ..shader = RadialGradient(
          colors: const [Color(0x00A78BFA), Color(0x55A78BFA), Color(0x22FF8AD8), Color(0x00FF8AD8)],
          stops: [r / haloR - 0.02, r / haloR, (r / haloR + 1) / 2, 1],
        ).createShader(Rect.fromCircle(center: c, radius: haloR)),
    );
    canvas.drawRect(bounds, Paint()..shader = litMask(0.6)..blendMode = BlendMode.dstIn);
    canvas.restore();

    // 2. Orbit, back half (hidden behind the planet's body below).
    final orbit = Rect.fromCenter(center: c, width: r * 3.1, height: r * 0.62);
    final orbitPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = const Color(0x33FFFFFF);
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(-0.2);
    canvas.translate(-c.dx, -c.dy);
    canvas.drawArc(orbit, math.pi, math.pi, false, orbitPaint);
    canvas.restore();

    // 3. Body: graphite sphere, faintly lit from the top-left.
    final body = Rect.fromCircle(center: c, radius: r);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.55, -0.7),
          radius: 1.05,
          colors: [Color(0xFF22222B), Color(0xFF121218), Color(0xFF09090C)],
          stops: [0, 0.45, 1],
        ).createShader(body),
    );

    // 4. Surface texture: a few faint latitude bands, clipped to the body.
    canvas.save();
    canvas.clipPath(Path()..addOval(body));
    canvas.translate(c.dx, c.dy);
    canvas.rotate(-0.2);
    final band = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = const Color(0x08FFFFFF);
    for (final k in [-0.55, -0.25, 0.1]) {
      canvas.drawOval(Rect.fromCenter(center: Offset(0, r * k), width: r * 2.4, height: r * 0.34), band);
    }
    canvas.restore();

    // 5. Rim light: prism stroke + soft glow, fading round to the dark side.
    canvas.saveLayer(bounds, Paint());
    final sweep = SweepGradient(
      colors: const [CsColors.cyan, CsColors.violet, CsColors.pink, CsColors.gold, CsColors.cyan],
      transform: GradientRotation(math.atan2(_EclipseGeometry.light.dy, _EclipseGeometry.light.dx) - 1.2),
    ).createShader(body);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.03
        ..shader = sweep
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.035),
    );
    canvas.drawCircle(
      c,
      r - 0.75,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..shader = sweep,
    );
    canvas.drawRect(bounds, Paint()..shader = litMask(0.35)..blendMode = BlendMode.dstIn);
    canvas.restore();

    // 6. Orbit, front half (crosses in front of the planet).
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(-0.2);
    canvas.translate(-c.dx, -c.dy);
    canvas.drawArc(
      orbit,
      0,
      math.pi,
      false,
      orbitPaint
        ..shader = LinearGradient(
          colors: const [Color(0x00FFFFFF), Color(0x66FFFFFF), Color(0x00FFFFFF)],
          stops: const [0.1, 0.45, 0.9],
        ).createShader(orbit),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_EclipsePainter old) => old.g.size != g.size;
}

/// Engine glow + a short fading prism trail behind the ship's tail.
class _ThrustPainter extends CustomPainter {
  _ThrustPainter({required this.pulse});
  final double pulse;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final tail = Offset(size.width * 0.06, size.height * 0.5);
    final trailRect = Rect.fromLTWH(tail.dx - size.width * 1.1, tail.dy - 1, size.width * 1.1, 2);
    canvas.drawRect(
      trailRect,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0x007CF5FF), Color(0x337CF5FF), Color(0x99A78BFA)],
          stops: [0, 0.6, 1],
        ).createShader(trailRect),
    );
    final glowR = size.height * 0.42 * pulse;
    canvas.drawCircle(
      tail,
      glowR,
      Paint()
        ..shader = RadialGradient(
          colors: [CsColors.cyan.withValues(alpha: 0.85 * pulse), const Color(0x007CF5FF)],
        ).createShader(Rect.fromCircle(center: tail, radius: glowR)),
    );
  }

  @override
  bool shouldRepaint(_ThrustPainter old) => old.pulse != pulse;
}

/// Overflow for the secondary tools that used to crowd the top bar.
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
          row(1, Symbols.share_rounded, 'Share Cosmo Strike'),
          row(2, Symbols.info_rounded, 'About'),
          if (onDebugLogs != null) row(3, Symbols.bug_report_rounded, 'Debug logs'),
        ];
      },
      child: SizedBox(
        width: 44,
        height: 44,
        child: Icon(Symbols.more_horiz_rounded, size: context.cs(22), color: CsColors.ink70),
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
