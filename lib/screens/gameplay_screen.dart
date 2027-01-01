import 'package:cosmo_strike_flutter_app/debug/shot_tour.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flame/game.dart';
import 'package:material_ui/material_ui.dart';
import 'package:cosmo_strike_flutter_app/models/control_settings.dart';
import 'package:cosmo_strike_flutter_app/screens/flight_controls_screen.dart';
import 'package:cosmo_strike_flutter_app/services/control_settings_service.dart';
import 'package:cosmo_strike_flutter_app/widgets/flight_pad.dart';
import 'package:cosmo_strike_flutter_app/game/cosmo_palette.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../l10n/tr.dart';
import '../data/database/app_database.dart';
import '../debug/demo_mode.dart';
import '../game/components/power_up.dart';
import '../game/cosmo_strike_game.dart';
import '../game/replay_recorder.dart';
import '../services/storage_service.dart';
import '../services/unified_user_service.dart';
import '../utils/logger.dart';
import '../game/tuning.dart';
import '../game/tutorial_director.dart';
import '../models/daily_challenge.dart';
import '../models/level_run_result.dart';
import '../models/weekly_quest.dart';
import '../models/ship_coins.dart';
import '../presentation/bloc/coins/coins_cubit.dart';
import '../presentation/bloc/game/game_settings_cubit.dart';
import '../presentation/bloc/power_up/power_up_cubit.dart';
import '../presentation/bloc/premium/battle_pass_cubit.dart';
import '../presentation/bloc/premium/premium_cubit.dart';
import '../presentation/bloc/theme/theme_cubit.dart';
import '../presentation/bloc/tournament/tournament_context_cubit.dart';
import '../router/routes.dart';
import '../models/achievement.dart' show RunCommendationStats;
import '../services/level_pack_service.dart';
import '../services/achievement_service.dart';
import '../utils/campaign_catalog.dart';
import '../utils/title_case.dart';
import '../services/ads/ad_service.dart';
import '../services/analytics/analytics_facade.dart';
import '../services/analytics/run_session.dart';
import '../services/notification_settings_opener.dart';
import '../services/audio_service.dart';
import '../services/daily_challenge_service.dart';
import '../services/statistics_service.dart';
import '../services/tournament_service.dart';
import '../services/weekly_quest_service.dart';
import '../services/hangar_service.dart';
import '../services/notification_service.dart';
import '../services/walkthrough_service.dart';
import '../theme/lcd_palette.dart';
import '../ui/cs.dart';
import '../ui/design/immersive.dart';
import '../widgets/ads/rewarded_offer.dart';
import '../widgets/gameplay/game_over_overlay.dart';
import '../widgets/gameplay/hud_motion.dart';
import '../widgets/gameplay/level_complete_overlay.dart';
import '../widgets/gameplay/new_best_reminder_row.dart';
import '../widgets/gameplay/next_up.dart';
import '../widgets/gameplay/pause_overlay.dart';
import '../widgets/gameplay/run_context.dart';
import '../widgets/gameplay/upgrade_draft_overlay.dart';
import '../game/run_upgrades.dart';
import '../widgets/reward_toast.dart';
import 'package:cosmo_strike_flutter_app/services/first_run_service.dart';
import 'package:cosmo_strike_flutter_app/services/new_best_reminder_ask.dart';
import 'package:cosmo_strike_flutter_app/services/run_checkpoint.dart';
import 'package:cosmo_strike_flutter_app/widgets/deferred_sign_in_prompt.dart';
import 'package:cosmo_strike_flutter_app/utils/privacy_policy.dart';

/// Hosts the Flame shoot-'em-up. Flame is scoped to this screen only; the
/// HUD, pause / level-clear / revive / game-over overlays, d-pad, missile
/// button, and drag input live in Flutter on top of the [GameWidget].
///
/// Campaign wiring: each level clear persists incrementally through
/// StageProgressDao (crash-safe); the final result also submits to the
/// backend score endpoint and feeds coins / battle-pass XP.
class GameplayScreen extends StatefulWidget {
  const GameplayScreen({super.key, this.startLevel = 1, this.onRunComplete});

  /// 1-based campaign level the run starts at (from level select).
  final int startLevel;

  /// Invoked once per run with the final result (score submission hook).
  final void Function(GameResult result)? onRunComplete;

  @override
  State<GameplayScreen> createState() => _GameplayScreenState();
}

class _GameplayScreenState extends State<GameplayScreen>
    with WidgetsBindingObserver {
  late final CosmoStrikeGame _game;
  GameResult? _lastResult;

  // Snapshotted control settings (mid-run changes don't retro-apply).
  final _controls = ControlSettingsService.instance;

  /// Outcomes of the incremental per-level-clear persists, keyed by
  /// stage id — drives the "LEVEL N+1 UNLOCKED" flourish + end rewards.
  final Map<int, StageClearOutcome> _outcomes = {};

  /// Stage ids already persisted incrementally (skip at game over).
  final Set<int> _persistedClears = {};

  /// Per-level persisted best snapshot captured the instant before this run
  /// merged in — lets the level-complete summary show accurate NEW BEST /
  /// FASTEST / FIRST NO-HIT badges (the merge overwrites the stored best).
  final Map<int, StageProgressRow?> _priorBest = {};

  bool _quitPersisted = false;

  /// Captured in initState: the abandon / checkpoint paths also run from
  /// dispose and app-lifecycle callbacks, where reading the tree is unsafe.
  late final GameSettingsCubit _settingsCubit;

  /// Outbox key for this run's parked aborted score (see [_checkpointRun]).
  final String _checkpointKey = const Uuid().v4();

  /// Whether the app went to the background mid-run and parked the run
  /// (cleared on resume).
  bool _checkpointed = false;

  /// The game over offers the new-best comeback reminder ask
  /// ([NewBestReminderAsk]) — decided once, after the run ends.
  bool _offerReminder = false;

  /// The tree-provided tournament context. Captured in initState so we read
  /// THIS run's tournament id and can clear it on dispose — tournament mode
  /// is otherwise never reset and would leak into the next run,
  /// mis-attributing a normal game's score to the tournament.
  TournamentContextCubit? _tournamentContext;

  /// Tournament this run counts toward (null for a normal game). Captured at
  /// run start; the final score is submitted to it in [_submitRun].
  String? _tournamentId;

  /// Game mode name for this run (for the per-mode leaderboard tag). Captured
  /// at run start so the abandoned-run path doesn't need a live context.
  String _gameModeName = GameMode.sortie.wireName;
  GameMode _mode = GameMode.sortie;
  int? _dailySeed;

  /// First-run tutorial: true when this run opened with the guided beats.
  bool _tutorialRun = false;

  /// The run's name in every in-run header ("Daily Run", "Sector Cup" or
  /// the mode), so intro / pause / level clear / game over agree.
  String get _runLabel => RunContext.label(
    mode: _mode,
    dailySeed: _dailySeed,
    tournamentId: _tournamentId,
  );

  /// 1-based run number while this device is still onboarding (first
  /// [FirstRunService.onboardingGameCount] runs); null afterwards. Drives
  /// the first-run funnel analytics.
  int? _onboardingRunNumber;

  /// First-run pressure easing for this run (0 = none), from
  /// [GameTuning.onboardingEase].
  double _onboardingEase = 0;
  bool _easeLevels = false;

  /// The onboarding_run_ended event fires once (game over OR quit).
  bool _onboardingRunEndTracked = false;

  /// Drives the PILOT CERTIFIED celebration overlay after the tutorial's
  /// final beat (auto-dismisses).
  bool _showCertified = false;

  /// Drives the gold REVIVED flourish after a paid continue (auto-dismisses).
  bool _showRevived = false;

  /// The 3 upgrade options shown after CONTINUE on a level clear; null when
  /// the level-complete debrief is showing.
  List<UpgradeDef>? _draft;

  /// An ad was watched for a second upgrade in the open draft.
  bool _secondPick = false;
  int _secondPickUsedOn = 0;

  /// Levels whose clear bonus was already paid for an ad.
  final Set<int> _levelCreditsTaken = {};

  /// Coins granted for finishing the tutorial — the celebration overlay
  /// shows the same number it actually pays out.
  static const int _tutorialRewardCoins = 150;

  /// Coins this run actually earned (set by _submitRun) — the game-over
  /// "watch ad → 2× coins" offer pays out exactly this amount again.
  int _runCoinsEarned = 0;

  /// Overdrive activations this run (counted from [CosmoStrikeGame.onOverdrive]
  /// for lifetime stats + commendations).
  int _runOverdrives = 0;

  /// Whether the double-coins reward was already claimed this run.
  bool _coinsDoubled = false;

  /// High score BEFORE this run submitted — _submitRun overwrites the
  /// stored best, so the NEW RECORD badge compares against this.
  int _prevBestScore = 0;

  /// Battle-pass XP this run buffered (set by _submitRun, shown on the
  /// debrief).
  int _runXpEarned = 0;

  /// Per-challenge progress at run start (id → progress) so the debrief
  /// can tag exactly what THIS run advanced.
  late final Map<String, int> _challengeRunStart;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Full-screen play: hide the status / notification bar.
    Immersive.enterGame();

    _settingsCubit = context.read<GameSettingsCubit>();
    final settings = _settingsCubit.state;

    // Capture the tournament context for this run (set by the tournament
    // detail screen / Daily Run before launching). Held for the screen's
    // lifetime so the game-over submit attributes the score to the right
    // tournament.
    try {
      _tournamentContext = context.read<TournamentContextCubit>();
      _tournamentId = _tournamentContext?.state.tournamentId;
      _dailySeed = _tournamentContext?.state.dailySeed;
    } catch (_) {
      _tournamentContext = null;
      _tournamentId = null;
    }
    // A tournament plays under ITS rules, not the player's chosen mode.
    _mode = _tournamentContext?.state.mode ?? settings.gameMode;
    _gameModeName = _mode.wireName;

    // First-run bookkeeping: counts toward the onboarding window (gates the
    // deferred asks), and starting a run accepts the privacy notice shown
    // on Home (notice-and-continue).
    final firstRun = FirstRunService.instance;
    final runsBefore = firstRun.gamesStarted;
    if (firstRun.isInOnboarding) _onboardingRunNumber = runsBefore + 1;
    unawaited(firstRun.recordGameStarted());
    unawaited(PrivacyPolicy.recordAccepted());

    // Gentler first runs: softer enemy fire for a brand-new pilot, ramping
    // back to normal over the onboarding runs. Never for Daily Runs, Sector
    // Cup runs or Knife Edge — those must fly at the same pressure for all.
    final easeEligible =
        _dailySeed == null &&
        _tournamentId == null &&
        _mode != GameMode.knifeEdge;
    _easeLevels = easeEligible;
    _onboardingEase = easeEligible ? GameTuning.onboardingEase(runsBefore) : 0;
    _trackFunnelStart(firstRun);

    // The debrief shows only THIS run's achievement unlocks and challenge
    // deltas — reset/snapshot both at run start.
    AchievementService().resetLastGameUnlocks();
    _challengeRunStart = {
      for (final c in DailyChallengeService().challenges)
        c.id: c.currentProgress,
    };

    // Armed store loadout: consume the inventory item exactly once and
    // hand the key to the game (applied when the level goes live).
    final powerUps = context.read<PowerUpCubit>();
    final armedKey = powerUps.state.armed;
    String? loadoutKey;
    if (armedKey != null && powerUps.state.countFor(armedKey) > 0) {
      loadoutKey = armedKey;
      unawaited(powerUps.consume(armedKey));
    }

    // Pre-load a rewarded ad so the revive / double-coins offers are
    // ready when needed, and an interstitial for the game-over exit
    // (frequency-capped inside AdService — every 3rd game, 3-min gap,
    // never in the first session, never for Pro).
    GetIt.I<AdService>().preloadRewarded();
    GetIt.I<AdService>().preloadInterstitial();

    // First-run tutorial: only on a Level-1 start, only until completed
    // or skipped once (the flag is prefs-backed and resettable from
    // Settings), and never on a Daily Run or Sector Cup run (competitive,
    // must fly the same for everyone). The service is hydrated in main()
    // so this sync read is always safe.
    final walkthroughs = WalkthroughService();
    _tutorialRun = !DemoMode.enabled &&
        RunContext.runsTutorial(
      startLevel: widget.startLevel,
      tutorialPending:
          walkthroughs.isInitialized &&
          !walkthroughs.isComplete(WalkthroughService.gameTutorialId),
      dailySeed: _dailySeed,
      tournamentId: _tournamentId,
    );
    if (_tutorialRun) {
      unawaited(GetIt.I<AnalyticsFacade>().trackGameTutorialStarted());
    }

    // Engagement funnel: one game_started per run (game_over fires from
    // _submitRun with the run's results).
    unawaited(
      GetIt.I<AnalyticsFacade>().trackGameStarted(
        gameMode: _gameModeName,
        startLevel: widget.startLevel,
      ),
    );

    // Equipped cosmetics (skin tint + trail stream) — snapshot at run
    // start, same as the control settings.
    final premium = context.read<PremiumCubit>().state;
    final themeState = context.read<ThemeCubit>().state;
    // Pre-run best for the game-over NEW RECORD comparison.
    _prevBestScore = settings.highScore;
    // Purchased colour themes tint gameplay only (menus stay Prism Noir):
    // ship stripe, thrust, shots and the battlefield washes.
    CosmoPalette.applyGameTheme(themeState.currentTheme);

    // The selected game mode is a MODIFIER on top of the campaign level
    // (lives, pacing, enemy fire, drops, one-hit, Time Attack clock).
    // Snapshot at run start.
    // Demo / profiling runs (DemoMode) are invincible, so they never
    // report results: no scores, progress, coins or leaderboard entries.
    _game = CosmoStrikeGame(
      onGameOver: DemoMode.enabled ? null : _handleGameOver,
      onLevelCleared: DemoMode.enabled ? null : _handleLevelCleared,
      onShipLost: DemoMode.enabled
          ? null
          : (cause, {required bossFight}) => RunSession.current?.recordShipLost(
              level: _game.levelIndex,
              wave: _game.wave,
              cause: cause.name,
              bossFight: bossFight,
            ),
      warmLevelArt: GetIt.I<LevelPackService>().warmArt,
      autopilot: DemoMode.enabled,
      mode: _mode,
      seed: _dailySeed,
      hangar: HangarService.instance.loadout,
      onboardingEase: _onboardingEase,
      easeLevels: _easeLevels,
      // No continue offer in the onboarding runs: the game over (and its
      // instant Retry) comes straight up.
      allowRevive: RunContext.allowsRevive(
        onboardingRunNumber: _onboardingRunNumber,
      ),
      startLevel: widget.startLevel,
      armedLoadoutKey: loadoutKey,
      screenShake: settings.screenShakeEnabled,
      tutorial: _tutorialRun,
      controls: _controls.value.scheme,
      autoFire: _controls.value.autoFire || DemoMode.enabled,
      onTutorialOutcome: _handleTutorialOutcome,
      selectedSkinId: premium.selectedSkinId,
      selectedTrailId: premium.selectedTrailId,
      trailEffectsEnabled: themeState.trailSystemEnabled,
    );
    if (!DemoMode.enabled) _game.add(_recorder);
    _controls.addListener(_onControlsChanged);
    if (DemoMode.enabled) _game.phaseNotifier.addListener(_demoOnPhase);
    if (ShotTour.flight) unawaited(_shotTour());
    if (ShotTour.video) unawaited(ShotTour.runVideo(() => mounted));
    RunSession.begin(mode: _mode, startLevel: widget.startLevel, controlScheme: _controls.value.scheme.name, previousBest: _prevBestScore, phase: _game.phaseNotifier, score: _game.scoreNotifier);
    if (_tutorialRun) {
      _game.onTutorialStep = (beat, completed) {
        final analytics = GetIt.I<AnalyticsFacade>();
        final step = 'tutorial_$beat';
        unawaited(
          completed
              ? analytics.trackOnboardingStepCompleted(step)
              : analytics.trackOnboardingStepShown(step),
        );
      };
    }
    _game.onOverdrive = () {
      _runOverdrives++;
      unawaited(GetIt.I<AnalyticsFacade>().trackPowerUpUsed('overdrive'));
    };
  }

  /// First-run funnel: first_game_started / second_game_started, measured
  /// from the device-only install stamp.
  void _trackFunnelStart(FirstRunService firstRun) {
    final run = _onboardingRunNumber;
    if (run == null || run > 2) return;
    final sinceInstall = firstRun.secondsSinceInstall();
    if (sinceInstall == null) return;
    final analytics = GetIt.I<AnalyticsFacade>();
    if (run == 1) {
      unawaited(
        analytics.trackFirstGameStarted(
          secondsSinceInstall: sinceInstall,
          gameMode: _gameModeName,
        ),
      );
    } else {
      unawaited(
        analytics.trackSecondGameStarted(
          secondsSinceInstall: sinceInstall,
          secondsSinceFirstGame: firstRun.secondsSinceFirstGame() ?? 0,
        ),
      );
    }
  }

  /// First-run funnel: how an onboarding run ended (once per run).
  void _trackOnboardingRunEnded(GameResult r, {required String outcome}) {
    final run = _onboardingRunNumber;
    if (run == null || _onboardingRunEndTracked) return;
    _onboardingRunEndTracked = true;
    unawaited(
      GetIt.I<AnalyticsFacade>().trackOnboardingRunEnded(
        runNumber: run,
        outcome: outcome,
        score: r.score,
        levelReached: r.stageReached,
        levelsCleared: r.levelsCleared,
        durationSeconds: r.durationSeconds,
        eased: _onboardingEase > 0,
      ),
    );
  }

  /// Tutorial resolved: certified (completed) or skipped. Either way the
  /// flag flips so the beats never replay uninvited; only certification
  /// pays the reward + celebration.
  void _handleTutorialOutcome(bool completed) {
    unawaited(
      WalkthroughService().markComplete(WalkthroughService.gameTutorialId),
    );
    final analytics = GetIt.I<AnalyticsFacade>();
    if (!completed) {
      unawaited(analytics.trackGameTutorialSkipped());
      return;
    }
    unawaited(analytics.trackGameTutorialCompleted());
    if (!mounted) return;
    unawaited(
      context.read<CoinsCubit>().earnCoins(
        CoinEarningSource.achievementUnlocked,
        customAmount: _tutorialRewardCoins,
      ),
    );
    setState(() => _showCertified = true);
    Future.delayed(const Duration(milliseconds: 3200), () {
      if (mounted) setState(() => _showCertified = false);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Android drops immersiveSticky on resume — re-assert it.
      Immersive.enterGame();
      // Back in the run: it will submit itself at game over / quit.
      if (_checkpointed) {
        _checkpointed = false;
        unawaited(RunCheckpoint.clear());
      }
    } else {
      _game.pauseGame();
      if (state == AppLifecycleState.paused ||
          state == AppLifecycleState.hidden ||
          state == AppLifecycleState.detached) {
        _checkpointRun();
      }
    }
  }

  /// The app left the foreground mid-run and may never come back (process
  /// killed, app swiped away): save what the run earned so far WITHOUT
  /// ending it. Safe to repeat on every background:
  /// - the high-score candidate never lowers the stored best;
  /// - stage progress merges monotonically, and a cleared level is marked
  ///   in [_persistedClears] so no later persist counts its clear again;
  /// - the aborted score is parked in [RunCheckpoint] (replaced each time),
  ///   not queued — if the pilot resumes it is dropped and game over / quit
  ///   submit the run once; if the process dies the next launch queues it.
  void _checkpointRun() {
    if (DemoMode.enabled || _quitPersisted) return;
    final phase = _game.phase;
    if (phase == GamePhase.gameOver || phase == GamePhase.ready) return;
    unawaited(_recordRunScore());
    final partial = _game.buildPartialResult();
    _mergeStageProgress(partial.levelResults);
    RunSession.current?.recordBackgrounded(partial);
    if (partial.score <= 0) return;
    _checkpointed = true;
    unawaited(
      RunCheckpoint.stash(
        entityKey: _checkpointKey,
        payload: _scorePayload(partial, _checkpointKey, aborted: true),
      ),
    );
  }

  /// Merges the not-yet-persisted level results (see
  /// [RunCheckpoint.pendingResults]) into Drift. Cleared levels are marked
  /// up front and unmarked if the write fails, so the next persist retries.
  void _mergeStageProgress(List<LevelRunResult> results) {
    final pending = RunCheckpoint.pendingResults(results, _persistedClears);
    if (pending.isEmpty) return;
    final cleared = [
      for (final lr in pending)
        if (lr.cleared) lr.stageId,
    ];
    _persistedClears.addAll(cleared);
    unawaited(
      GetIt.I<AppDatabase>().stageProgressDao
          .applyRunResults(pending)
          .catchError((_) {
        _persistedClears.removeAll(cleared);
        return const <StageClearOutcome>[];
      }),
    );
  }

  @override
  void dispose() {
    _controls.removeListener(_onControlsChanged);
    // Leaving mid-run by any path that didn't already save (no-op after
    // quit / restart / game over).
    _persistAbandonedRun();
    // Restore the menu chrome (status/nav bars) when leaving the game.
    Immersive.enterMenu();
    // Clear tournament mode so it can't leak into the next (possibly normal)
    // run — nothing else resets it. The next tournament run re-sets it from
    // the detail screen.
    _tournamentContext?.exitTournament();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Crash-safe incremental persistence: each level clear merges into
  /// Drift (and enqueues sync) the moment the boss falls.
  void _handleLevelCleared(LevelRunResult result) {
    RunSession.current?.recordLevelCleared(result);
    _persistedClears.add(result.stageId);
    unawaited(HangarService.instance.load()); // new ship frames may unlock
    // The run total so far is a real score the moment a level is cleared —
    // record it now so BEST is right even if the player quits from the
    // level-clear screen (which never reaches game over).
    // updateHighScore never lowers the stored value.
    unawaited(_recordRunScore());
    // Re-warm the interstitial/rewarded the instant the boss falls — the
    // level-clear summary buys a few seconds of lead time before the player
    // taps Continue, so the ad is already loaded at the break instead of
    // starting to load on-demand (no-op if one's already in hand).
    GetIt.I<AdService>().preloadInterstitial();
    GetIt.I<AdService>().preloadRewarded();
    unawaited(() async {
      try {
        final dao = GetIt.I<AppDatabase>().stageProgressDao;
        // Snapshot the prior best BEFORE merging this run, so the
        // level-complete summary can flag genuine new records.
        final prior = await dao.getStage(result.stageId);
        final outcomes = await dao.applyRunResults([result]);
        // Fetch the next area while the player still has levels to go.
        unawaited(GetIt.I<LevelPackService>().sync());
        if (!mounted) return;
        setState(() {
          _priorBest[result.stageId] = prior;
          for (final o in outcomes) {
            _outcomes[o.stageId] = o;
          }
        });
      } catch (_) {
        // Forget the optimistic mark so the game-over apply (which skips
        // stages in _persistedClears) retries this row — otherwise a failed
        // write here silently lost the clear for the whole run.
        _persistedClears.remove(result.stageId);
      }
    }());
  }

  final ReplayRecorder _recorder = ReplayRecorder();

  /// Keeps the run's last minute for the Replays screen. Never in the way of
  /// the game over.
  Future<void> _saveReplay(GameResult result) async {
    try {
      final replay = _recorder.finish(
        result,
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        pilot: GetIt.I<UnifiedUserService>().currentUser?.username ?? '',
        mode: _gameModeName,
      );
      if (replay != null) await StorageService().saveReplay(replay);
    } catch (e) {
      AppLogger.warning('Replay not saved: $e');
    }
  }

  void _handleGameOver(GameResult result) {
    _lastResult = result;
    unawaited(_saveReplay(result));
    RunSession.current?.recordEnd(result);
    // Game over submits the whole run; a parked background checkpoint would
    // count it twice.
    _checkpointed = false;
    unawaited(RunCheckpoint.clear());
    _trackOnboardingRunEnded(
      result,
      outcome: result.cleared ? 'victory' : 'game_over',
    );
    widget.onRunComplete?.call(result);
    // Re-warm both ad types now so the game-over screen's "2× coins" rewarded
    // and the Retry/Exit interstitial are already loaded by the time the
    // player taps — never loaded on-demand at the tap.
    GetIt.I<AdService>().preloadInterstitial();
    GetIt.I<AdService>().preloadRewarded();
    // Arm the one-shot comeback reminder (~20 h out, quiet hours skipped;
    // cancelled when the pilot returns). Quotes the best score on file.
    unawaited(
      NotificationService().scheduleComebackReminder(
        bestScore: math.max(result.score, _prevBestScore),
      ),
    );
    if (!mounted) return;
    // _prevBestScore is the best from BEFORE this run (snapshotted when the
    // run started) — level clears may already have raised the stored value.
    // Capture cubit references synchronously (no BuildContext across awaits).
    _submitRun(
      result,
      context.read<GameSettingsCubit>(),
      context.read<CoinsCubit>(),
      context.read<BattlePassCubit>(),
    );
    // New personal best: after the score reveal, nudge guests to save their
    // progress (budgeted inside the prompt). Skipped if they've already
    // tapped Retry/Exit by then.
    if (result.score > _prevBestScore) {
      Future.delayed(const Duration(milliseconds: 2400), () {
        if (mounted && _game.phaseNotifier.value == GamePhase.gameOver) {
          DeferredSignInPrompt.maybeShow(context);
        }
      });
    }
    // The first new personal best (any run, the first ones included) is the
    // high point to offer tomorrow's reminder: an inline row on the game
    // over, never a dialog, once per install.
    unawaited(() async {
      final offer = await NewBestReminderAsk.shouldOffer(
        isNewBest: result.score > _prevBestScore && result.score > 0,
      );
      if (!offer || !mounted || _game.phase != GamePhase.gameOver) return;
      await NewBestReminderAsk.recordShown();
      NotificationSettingsOpener.track('game_over_new_best', 'soft_shown');
      if (mounted) setState(() => _offerReminder = true);
    }());
  }

  /// Persist campaign progress, submit the run to the backend
  /// (leaderboards + server-side high score / achievements) and feed
  /// local progression (high score, coins, battle-pass XP).
  /// Fire-and-forget; failures are swallowed so the game-over overlay
  /// is never blocked.
  Future<void> _submitRun(
    GameResult r,
    GameSettingsCubit settings,
    CoinsCubit coins,
    BattlePassCubit battlePass,
  ) async {
    // One idempotency key for this run, reused across retries of any submit
    // so a timed-out request that actually landed isn't double-counted.
    final runIdempotencyKey = const Uuid().v4();

    try {
      await settings.updateHighScore(r.score);
    } catch (_) {}

    // Persist the results that didn't already land incrementally (the
    // in-progress level's bestWaveReached; cleared levels were saved on
    // the spot — re-applying them would double-count clearCount).
    var firstClears = 0;
    try {
      final pending = r.levelResults
          .where((lr) => !lr.cleared || !_persistedClears.contains(lr.stageId))
          .toList();
      if (pending.isNotEmpty) {
        final outcomes = await GetIt.I<AppDatabase>().stageProgressDao
            .applyRunResults(pending);
        for (final o in outcomes) {
          _outcomes[o.stageId] = o;
        }
      }
      firstClears = _outcomes.values.where((o) => o.firstClear).length;
    } catch (_) {}

    // Offline-first: queue the run to the sync outbox (drained to
    // /scores/batch by SyncEngine) instead of a live fire-and-forget call, so
    // a run played offline still reaches the leaderboards on reconnect.
    unawaited(_enqueueScore(r, runIdempotencyKey));

    // Tournament run: submit the score to the live leaderboard. Reuses the
    // run's idempotency key so a retry de-dupes server-side (BestScore is
    // max-merged, GamesPlayed is guarded by the key).
    final tournamentId = _tournamentId;
    if (tournamentId != null) {
      unawaited(
        TournamentService().submitScore(tournamentId, r.score, {
          'gameDurationSeconds': r.durationSeconds,
          'enemiesKilled': r.enemiesKilled,
        }, idempotencyKey: runIdempotencyKey),
      );
    }

    try {
      final coinsEarned =
          10 +
          r.enemiesKilled +
          r.bossesKilled * 50 +
          r.levelsCleared * 25 +
          firstClears * 75;
      if (mounted) setState(() => _runCoinsEarned = coinsEarned);
      await coins.earnCoins(
        CoinEarningSource.gameCompleted,
        customAmount: coinsEarned,
      );
      final xp = 20 + r.score ~/ 100 + r.levelsCleared * 15 + firstClears * 40;
      if (mounted) setState(() => _runXpEarned = xp);
      battlePass.bufferXP(xp, source: 'game_completed');
      await battlePass.flushXP();
    } catch (_) {}

    // Feed the run into daily challenges + achievements — the debrief
    // panels watch both and update live as these land. Kills ride the
    // enemies_killed wire type.
    final modeName = _mode.wireName;
    unawaited(
      DailyChallengeService().updateProgressBatch([
        (type: ChallengeType.score, value: r.score, gameMode: null),
        (type: ChallengeType.enemiesKilled, value: r.enemiesKilled, gameMode: null),
        (
          type: ChallengeType.survival,
          value: r.durationSeconds,
          gameMode: null,
        ),
        (type: ChallengeType.gamesPlayed, value: 1, gameMode: null),
        (type: ChallengeType.gameMode, value: 1, gameMode: modeName),
      ]),
    );
    unawaited(() async {
      final weekly = WeeklyQuestService();
      // Hydrate first: reportProgressBatch no-ops on an empty quest list.
      await weekly.initialize();
      await weekly.reportProgressBatch([
        if (r.score > 0)
          (type: WeeklyQuestType.score, incrementBy: r.score, gameMode: null),
        if (r.enemiesKilled > 0)
          (
            type: WeeklyQuestType.enemiesKilled,
            incrementBy: r.enemiesKilled,
            gameMode: null,
          ),
        if (r.durationSeconds > 0)
          (
            type: WeeklyQuestType.survival,
            incrementBy: r.durationSeconds,
            gameMode: null,
          ),
        (type: WeeklyQuestType.gamesPlayed, incrementBy: 1, gameMode: null),
        if (tournamentId != null)
          (
            type: WeeklyQuestType.tournamentParticipation,
            incrementBy: 1,
            gameMode: null,
          ),
      ]);
    }());
    // Engagement funnel: the run's terminal analytics event (pairs with the
    // game_started fired in initState).
    unawaited(
      GetIt.I<AnalyticsFacade>().trackGameOver(
        score: r.score,
        durationSeconds: r.durationSeconds,
        stageReached: r.stageReached,
        levelsCleared: r.levelsCleared,
        enemiesKilled: r.enemiesKilled,
        maxCombo: r.maxCombo,
        victory: r.cleared,
        gameMode: modeName,
      ),
    );

    // Fold this run into lifetime statistics. This is the ONLY place the live
    // single-player shmup records stats — the run lives in Flame, so the
    // legacy GameCubit recording path never fires for it. Writing here keeps
    // totalGamesPlayed / score / enemies / stage / play-time accurate, and
    // StatisticsService persists to Drift + enqueues the statistics sync.
    try {
      final noHitClears = r.levelResults
          .where((lr) => lr.cleared && lr.noHit)
          .length;
      await StatisticsService().recordGameResult(
        score: r.score,
        durationSeconds: r.durationSeconds,
        stageReached: r.stageReached,
        waveReached: r.waveReached,
        enemiesKilled: r.enemiesKilled,
        bossesKilled: r.bossesKilled,
        levelsCleared: r.levelsCleared,
        missilesFired: r.missilesFired,
        revivesUsed: r.revivesUsed,
        victory: r.cleared,
        noHitClears: noHitClears,
        maxCombo: r.maxCombo,
        grazeCount: r.grazeCount,
        overdrives: _runOverdrives,
        formationWipes: _game.formationWipes,
        dailyRun: _dailySeed != null,
        cupRun: tournamentId != null,
        gameMode: modeName,
      );
    } catch (_) {}

    // Commendations: evaluated after the stats fold so lifetime metrics
    // include this run (the debrief watches AchievementService).
    try {
      final cleared = r.levelResults.where((lr) => lr.cleared).toList();
      await AchievementService().evaluateRun(
        RunCommendationStats(
          gameMode: modeName,
          score: r.score,
          kills: r.enemiesKilled,
          bosses: r.bossesKilled,
          maxChain: r.maxCombo,
          grazes: r.grazeCount,
          formationWipes: _game.formationWipes,
          durationSeconds: r.durationSeconds,
          levelsCleared: r.levelsCleared,
          upgradesDrafted: r.upgrades.length,
          flawlessCampaign: cleared.length >= CampaignCatalog.coreLevels &&
              cleared.every((lr) => lr.noHit),
          endedAt: DateTime.now(),
        ),
      );
    } catch (_) {}
  }

  /// Queue a finished/aborted run to the sync outbox (drained to
  /// /scores/batch). Frozen-payload event type — `played_at` is stamped now so
  /// a run synced later still lands in the weekly/daily window it was played
  /// in; the idempotency key dedupes retries server-side.
  Future<void> _enqueueScore(
    GameResult r,
    String idempotencyKey, {
    bool aborted = false,
  }) async {
    try {
      await GetIt.I<AppDatabase>().enqueueSyncOutbox(
        dataType: SyncDataType.gameScore,
        entityKey: idempotencyKey,
        priority: 1,
        payload: _scorePayload(r, idempotencyKey, aborted: aborted),
      );
    } catch (_) {
      // A queue write shouldn't ever fail, but never let it block game-over.
    }
  }

  /// The /scores/batch item for [r] (frozen when queued or parked).
  Map<String, dynamic> _scorePayload(
    GameResult r,
    String idempotencyKey, {
    bool aborted = false,
  }) =>
      {
          'score': r.score,
          'game_duration_seconds': r.durationSeconds,
          'enemies_killed': r.enemiesKilled,
          'stage_reached': r.stageReached,
          'wave_reached': r.waveReached,
          'bosses_killed': r.bossesKilled,
          // Enum identifier: display labels ("Zen Mode") fail backend
          // validation and the score was silently dropped.
          'game_mode': _game.mode.wireName,
          'difficulty': 'Normal',
          'idempotency_key': idempotencyKey,
          'played_at': DateTime.now().toUtc().toIso8601String(),
          'game_data': aborted
              ? const {'aborted': true}
              : {
                  'campaign': {
                    'start_level': r.startLevel,
                    'furthest_level': r.stageReached,
                    'levels_cleared': [
                      for (final lr in r.levelResults.where((lr) => lr.cleared))
                        {
                          'stage_id': lr.stageId,
                          'score': lr.score,
                          'time_seconds': lr.timeSeconds,
                          'no_hit': lr.noHit,
                        },
                    ],
                    'missiles_fired': r.missilesFired,
                    'revives_used': r.revivesUsed,
                    if (r.cleared) 'victory': true,
                  },
                },
      };

  /// Abandon the run mid-game (quit or restart from pause): persist the
  /// partial run so campaign progress (bestWaveReached, cleared levels)
  /// survives, submit the aborted score for forensics. No coin/XP rewards.
  void _persistAbandonedRun() {
    if (DemoMode.enabled) return;
    if (!_quitPersisted && _game.phase != GamePhase.gameOver) {
      _quitPersisted = true;
      // Queued directly below, so a parked background checkpoint goes.
      _checkpointed = false;
      unawaited(RunCheckpoint.clear());
      // Quitting keeps the points earned so far as a high-score candidate.
      unawaited(_recordRunScore());
      final partial = _game.buildPartialResult();
      RunSession.current?.recordQuit(partial);
      _trackOnboardingRunEnded(partial, outcome: 'quit');
      _mergeStageProgress(partial.levelResults);
      unawaited(_enqueueScore(partial, const Uuid().v4(), aborted: true));
    }
  }

  /// Offline-first high-score update from the live run total.
  Future<void> _recordRunScore() async {
    try {
      await _settingsCubit.updateHighScore(_game.scoreNotifier.value);
    } catch (_) {}
  }

  /// Stops the self-flying run every few seconds for the screenshot tour.
  Future<void> _shotTour() async {
    for (var n = 0; mounted; n++) {
      await Future<void>.delayed(const Duration(milliseconds: 4300));
      if (!mounted) return;
      if (_game.phase != GamePhase.playing) continue;
      _game.pauseEngine();
      await ShotTour.cycle('flight_${n.toString().padLeft(2, '0')}', n.isEven ? 'afterburn' : 'handset');
      _game.resumeEngine();
    }
  }

  /// Demo mode drives the between-level flow itself: auto-pick the first
  /// upgrade (no ads), and after the run ends start over so the loop
  /// covers every level indefinitely.
  void _demoOnPhase() {
    final phase = _game.phaseNotifier.value;
    if (phase == GamePhase.levelClear) {
      Future.delayed(const Duration(seconds: DemoMode.clearHoldSeconds), () async {
        if (ShotTour.flight) await ShotTour.cycle('08_level_clear', 'handset');
        if (!mounted || _game.phase != GamePhase.levelClear) return;
        final options = _game.rollDraft();
        if (options.isNotEmpty) _game.takeUpgrade(options.first.id);
        _game.advanceToNextLevel();
      });
    } else if (phase == GamePhase.reviveOffer) {
      _game.declineRevive();
    } else if (phase == GamePhase.gameOver) {
      Future.delayed(const Duration(seconds: 3), () {
        if (mounted) {
          context.pushReplacement(AppRoutes.game, extra: DemoMode.startLevel);
        }
      });
    }
  }

  void _quitToHome() {
    _persistAbandonedRun();
    context.go(AppRoutes.home);
  }

  /// What abandoning keeps, worded from [_persistAbandonedRun]: the score
  /// is recorded as a best candidate and campaign progress merges, but no
  /// credits / XP / directive progress are paid (only game over pays).
  static const String _abandonMessage =
      'Your score still counts toward your best and cleared levels stay '
      'saved. Credits, XP and directive progress from this run are lost.';

  /// QUIT (pause / level clear): confirm first — it sits next to RESTART /
  /// CONTINUE and throws away the run's payout.
  Future<void> _confirmQuit() async {
    final ok = await showCsConfirm(
      context,
      eyebrow: _runLabel,
      title: 'Abandon run?',
      message: _abandonMessage,
      confirmLabel: 'Abandon',
      cancelLabel: 'Keep flying',
      destructive: true,
    );
    if (ok && mounted) _quitToHome();
  }

  /// Restart the run at the same start level (from pause). No interstitial
  /// — the ad cap logic is for game-over exits only.
  void _restartFromPause() {
    _persistAbandonedRun();
    context.pushReplacement(AppRoutes.game, extra: widget.startLevel);
  }

  Future<void> _confirmRestart() async {
    final ok = await showCsConfirm(
      context,
      eyebrow: _runLabel,
      title: 'Restart run?',
      message: _abandonMessage,
      confirmLabel: 'Restart',
      cancelLabel: 'Keep flying',
      destructive: true,
    );
    if (ok && mounted) _restartFromPause();
  }

  /// Relative-drag steering: the ship mirrors the finger's MOVEMENT, not
  /// its position, so the thumb can rest anywhere on screen and never
  /// covers the ship. Sensitivity tuned so a comfortable thumb arc spans
  /// the engagement zone.
  static const double _dragSensitivity = 1.3;

  /// Game units to a point of the screen (more than 1 on small phones).
  double _fieldScale = 1;

  void _steerBy(Offset delta) {
    RunSession.current?.markFirstInput('drag');
    final k = _dragSensitivity * _controls.value.sensitivity * _fieldScale;
    _game.steerBy(Vector2(delta.dx * k, delta.dy * k));
  }

  /// New controls apply to the run in progress.
  void _onControlsChanged() {
    final c = _controls.value;
    _game
      ..releaseInputs()
      ..controls = c.scheme
      ..autoFire = c.autoFire || DemoMode.enabled;
    if (mounted) setState(() {});
  }

  void _holdTrigger(bool on) =>
      _game.triggerHeld = on && _game.phase == GamePhase.playing;

  void _openControls() {
    _game.pauseGame();
    unawaited(FlightControlsScreen.open(context));
  }

  // ---- Revive ----

  /// The continue was paid (ad or coins) and the run is back: a short gold
  /// flourish + sound + haptic so the reward never lands silently.
  void _celebrateRevive() {
    AudioService().playSound('revive');
    CsHaptic.success.play();
    if (!mounted) return;
    setState(() => _showRevived = true);
    Future.delayed(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _showRevived = false);
    });
  }

  /// Premium perk: revive with no ad and no coins (still one-per-run, gated
  /// by the game's `_reviveUsed`). Premium users can't watch ads, so this is
  /// their continue path.
  void _reviveFree() {
    RunSession.current?.recordReviveOffer(ReviveOutcome.free);
    _game.revive();
    _celebrateRevive();
  }

  void _reviveWithAd() {
    GetIt.I<AdService>()
        .showRewarded(
          onReward: () {
            RunSession.current?.recordReviveOffer(ReviveOutcome.ad);
            _game.revive();
            _celebrateRevive();
          },
        )
        .then((shown) {
          // Ad failed to show (expired between readiness check and tap):
          // keep the offer up; the countdown continues.
          if (!shown && mounted) {
            showCsToast(
              context,
              'Ad not ready. Use credits instead.',
              kind: CsToastKind.error,
            );
          }
        });
  }

  /// Game-over "watch ad → 2× coins": pays the run's coin earnings out a
  /// second time. Daily-capped in AdService; reward applies on ad dismiss.
  Future<void> _doubleRunCoins() async {
    final coins = context.read<CoinsCubit>();
    final earned = _runCoinsEarned;
    final shown = await GetIt.I<AdService>().showRewardedCapped(
      capKey: AdService.capDoubleCoins,
      onReward: () {
        unawaited(
          coins.earnCoins(
            CoinEarningSource.watchedAd,
            customAmount: earned,
            itemName: 'Debrief 2× credits',
            metadata: const {'placement': 'game_over_double'},
          ),
        );
        RewardToast.show(title: 'CREDITS DOUBLED', amount: '+$earned CR');
        if (mounted) setState(() => _coinsDoubled = true);
      },
    );
    if (!shown && mounted) {
      showCsToast(
        context,
        'Ad not ready. Try again shortly.',
        kind: CsToastKind.error,
      );
    }
  }

  /// NEXT UP's directive → the Directives hub (Back returns to wherever
  /// the run was launched from).
  void _openDirectivesFromGameOver() {
    unawaited(GetIt.I<AnalyticsFacade>().trackNextGoalTapped(kind: 'directive'));
    _exitWithoutAd(
      () => context.pushReplacement(AppRoutes.dailyChallenges),
    );
  }

  /// Leave game over for Home, the campaign map or Directives: no ad on the
  /// way out. The skipped ad comes before the next Fly again instead.
  void _exitWithoutAd(VoidCallback navigate) {
    unawaited(GetIt.I<AdService>().countGameWithoutAd());
    navigate();
  }

  /// Fly again through the (frequency-capped) interstitial: every 3rd game
  /// with a 3-minute minimum gap, never in the first session, never for Pro,
  /// all enforced inside AdService. The navigation always runs, ad or no ad.
  void _exitWithInterstitial(VoidCallback navigate) {
    GetIt.I<AdService>().maybeShowInterstitialOnGameOver().whenComplete(() {
      if (mounted) navigate();
    });
  }

  /// Continue past a cleared level through the (frequency-capped) level-clear
  /// interstitial — the busiest natural break. Cadence is remote-tunable
  /// (AdTuning; default every 3rd clear), shares the min gap with the
  /// game-over interstitial, never the first session, never for Pro (all
  /// enforced in AdService). The engine is frozen during `levelClear`, so
  /// nothing runs behind the ad; the next level always loads afterwards
  /// whether an ad showed or not.
  /// CONTINUE on the level-clear debrief: offer the upgrade draft first
  /// (skipped only if every upgrade is maxed).
  void _openDraft() {
    final options = _game.rollDraft();
    if (options.isEmpty) {
      _advanceWithInterstitial();
      return;
    }
    setState(() => _draft = options);
  }

  void _onUpgradePicked(UpgradeId id) {
    _game.takeUpgrade(id);
    unawaited(GetIt.I<AnalyticsFacade>().trackPowerUpUsed('upgrade_${id.name}'));
    if (_secondPick) {
      _secondPick = false;
      final rest = [
        for (final u in _draft ?? const <UpgradeDef>[])
          if (u.id != id) u,
      ];
      if (rest.isNotEmpty) {
        setState(() => _draft = rest);
        return;
      }
    }
    setState(() => _draft = null);
    _advanceWithInterstitial();
  }

  void _advanceWithInterstitial() {
    GetIt.I<AdService>().maybeShowInterstitialOnLevelClear().whenComplete(() {
      if (mounted) _game.advanceToNextLevel();
    });
  }

  /// Shows the rewarded ad of [capKey]; a toast says so when none is ready.
  Future<void> _watchAd(String capKey, VoidCallback onReward) async {
    final shown = await GetIt.I<AdService>()
        .showRewardedCapped(capKey: capKey, onReward: onReward);
    if (!shown && mounted) {
      showCsToast(
        context,
        'Ad not ready. Try again shortly.',
        kind: CsToastKind.error,
      );
    }
  }

  /// What clearing [level] pays at the end of the run.
  int _clearCredits(int level) =>
      25 + ((_outcomes[level]?.firstClear ?? false) ? 75 : 0);

  /// Level clear: the same credits once more, right now.
  Future<void> _watchAdForLevelCredits(int level) {
    final coins = context.read<CoinsCubit>();
    final amount = _clearCredits(level);
    return _watchAd(AdService.capLevelCredits, () {
      if (!_levelCreditsTaken.add(level)) return;
      unawaited(
        coins.earnCoins(
          CoinEarningSource.watchedAd,
          customAmount: amount,
          itemName: 'Level clear bonus',
          metadata: const {'placement': 'level_clear'},
        ),
      );
      RewardToast.show(title: 'LEVEL BONUS', amount: '+$amount CR');
      if (mounted) setState(() {});
    });
  }

  /// Draft: take two of the three upgrades.
  Future<void> _watchAdForSecondPick() =>
      _watchAd(AdService.capExtraUpgrade, () {
        _secondPickUsedOn = _game.levelIndex;
        _secondPick = true;
        if (mounted) setState(() {});
      });

  /// Pause-menu opt-in rewarded perk: watch an ad → +1 life. Reuses the
  /// existing power-up grant and the daily-capped power-up placement, so it
  /// can't be ground infinitely. The engine stays frozen on the pause overlay
  /// throughout; the lives HUD animates the gain when play resumes.
  Future<void> _watchAdForLife() async {
    final shown = await GetIt.I<AdService>().showRewardedCapped(
      capKey: AdService.capFreePowerUp,
      onReward: () {
        _game.applyPowerUp(PowerUpKind.life);
        RewardToast.show(title: 'HULL RESTORED', amount: '+1 SHIP'.tr);
      },
    );
    if (!shown && mounted) {
      showCsToast(
        context,
        'Ad not ready. Try again shortly.',
        kind: CsToastKind.error,
      );
    }
  }

  Future<void> _reviveWithCoins() async {
    final coins = context.read<CoinsCubit>();
    final ok = await coins.spendCoins(
      200,
      CoinSpendingCategory.extraLives,
      itemName: 'revive',
    );
    if (ok) {
      RunSession.current?.recordReviveOffer(ReviveOutcome.coins);
      _game.revive();
      _celebrateRevive();
    } else if (mounted) {
      showCsToast(context, 'Not enough credits.', kind: CsToastKind.error);
    }
  }

  /// The full-screen result overlays that replace the playfield.
  static bool _resultOverlayUp(GamePhase phase) =>
      phase == GamePhase.levelClear ||
      phase == GamePhase.reviveOffer ||
      phase == GamePhase.gameOver;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final controls = _controls.value;
    final hasPad = controls.scheme.hasPad;
    final padOnRight =
        hasPad && controls.placement == DPadPosition.bottomRight;
    final padOnLeft = hasPad && controls.placement == DPadPosition.bottomLeft;
    final padCenter =
        hasPad && controls.placement == DPadPosition.bottomCenter;
    // The keypad fires with its own 5.
    final fireButton =
        !controls.autoFire && controls.scheme != ControlScheme.keypad;

    // HUD inset (28 in the design frame) and the bottom-corner controls'
    // footprint, so the boss bar never runs under the missile button or
    // the d-pad.
    final inset = cs(CsSpace.hud);
    final actionsWidth = _OverdriveButton.sizeFor(cs) +
        (fireButton ? FireButton.sizeFor(cs) + cs(14) : 0);
    final pad = controls.padSize;
    final gap = cs(24);
    final leftReserve = controls.actionsOnLeft
        ? actionsWidth + gap
        : (padOnLeft ? pad + gap : 0.0);
    final rightReserve = !controls.actionsOnLeft
        ? actionsWidth + gap
        : (padOnRight ? pad + gap : 0.0);
    final bossLift = padCenter ? pad + cs(12) : 0.0;

    return Scaffold(
      backgroundColor: CsColors.bgGame,
      // NO banner during active play: the steering pan gesture covers the
      // whole screen, so an in-play banner is an accidental-click (invalid
      // traffic) risk and eats vertical dodge space. Banners float INSIDE the
      // pause / level-clear / game-over overlays instead — and because the
      // playfield always gets the full height, the Flame world (which uses
      // the raw widget size for coordinates) never resizes mid-run.
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  // Relative drag: touching down does NOT teleport the steer
                  // target to the finger — only movement steers.
                  onPanUpdate: hasPad ? null : (d) => _steerBy(d.delta),
                  onTapDown: (_) {
                    RunSession.current?.markFirstInput('tap');
                    if (!_game.autoFire && !hasPad) _game.firePrimary();
                  },
                  onDoubleTap: _game.fireMissile,
                  child: LayoutBuilder(builder: (_, box) {
                    final field =
                        CosmoStrikeGame.fieldFor(box.maxWidth, box.maxHeight);
                    _fieldScale = field.x / box.maxWidth;
                    return FittedBox(
                      child: SizedBox(
                        width: field.x,
                        height: field.y,
                        child: GameWidget(game: _game),
                      ),
                    );
                  }),
                ),

                // Pink edge vignette pulse on every landed hit — shake-setting
                // independent, so a hit ALWAYS reads on screen.
                _HitPulse(game: _game),
                // HUD + controls, hidden under the full-screen result
                // overlays (level clear / revive / game over) so nothing —
                // score, KILLS, lives, the missile / Overdrive buttons or
                // the d-pad — ghosts through behind their headers.
                ValueListenableBuilder<GamePhase>(
                  valueListenable: _game.phaseNotifier,
                  builder: (context, phase, hud) {
                    final hidden = _resultOverlayUp(phase);
                    return IgnorePointer(
                      ignoring: hidden,
                      child: AnimatedOpacity(
                        opacity: hidden ? 0 : 1,
                        duration: const Duration(milliseconds: 180),
                        child: hud,
                      ),
                    );
                  },
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      SafeArea(
                        child: _Hud(
                          game: _game,
                          bossLeftReserve: leftReserve,
                          bossRightReserve: rightReserve,
                          bossLift: bossLift,
                        ),
                      ),

                      // The on-screen pad the player chose, if any.
                      if (hasPad)
                        SafeArea(
                          child: Align(
                            alignment: padAlignment(controls.placement),
                            child: Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: inset,
                                vertical: cs(20),
                              ),
                              child: FlightPad(
                                settings: controls,
                                onDirection: (dir) => _game.setMoveDirection(
                                  Vector2(dir.dx, dir.dy),
                                ),
                                onTrigger: _holdTrigger,
                                onMissile: _game.fireMissile,
                              ),
                            ),
                          ),
                        ),

                      // First run only: a way out for anyone who doesn't
                      // like dragging, without a question in front of it.
                      if (_onboardingRunNumber == 1 && !_controls.chosen)
                        SafeArea(
                          child: Align(
                            alignment: Alignment.bottomLeft,
                            child: Padding(
                              padding: EdgeInsets.all(inset),
                              // Hidden in a boss fight: the boss bar needs
                              // the space, and the pause menu has it too.
                              child: ValueListenableBuilder<double>(
                                valueListenable: _game.bossHealthNotifier,
                                builder: (_, boss, button) =>
                                    boss < 0 ? button! : const SizedBox.shrink(),
                                child: CsButton.secondary(
                                  label: 'Controls',
                                  icon: Symbols.gamepad_rounded,
                                  size: CsButtonSize.small,
                                  onPressed: _openControls,
                                ),
                              ),
                            ),
                          ),
                        ),

                      // Missile fire button (docks away from the d-pad).
                      SafeArea(
                        child: Align(
                          alignment: controls.actionsOnLeft
                              ? Alignment.bottomLeft
                              : Alignment.bottomRight,
                          child: Padding(
                            // Same inset on both axes so the cluster sits
                            // square in its corner.
                            padding: EdgeInsets.all(inset),
                            child: _ActionButtons(
                              game: _game,
                              left: controls.actionsOnLeft,
                              onFire: fireButton ? _holdTrigger : null,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // White flash (boss kill, Overdrive).
                ValueListenableBuilder<int>(
                  valueListenable: _game.flashNotifier,
                  builder: (_, n, _) {
                    if (n == 0) return const SizedBox.shrink();
                    return IgnorePointer(
                      child: TweenAnimationBuilder<double>(
                        key: ValueKey(n),
                        tween: Tween(begin: 0.55, end: 0),
                        duration: const Duration(milliseconds: 380),
                        curve: Curves.easeOut,
                        builder: (_, t, _) {
                          if (t <= 0.01) return const SizedBox.shrink();
                          return ColoredBox(
                            color: LcdPalette.current.glow.withValues(alpha: t),
                            child: const SizedBox.expand(),
                          );
                        },
                      ),
                    );
                  },
                ),

                // Boss WARNING banner.
                ValueListenableBuilder<bool>(
                  valueListenable: _game.bossWarningNotifier,
                  builder: (_, on, _) {
                    return _FadeAway(
                      child: on
                          ? IgnorePointer(
                              child: _BossWarning(name: _game.level.boss.name),
                            )
                          : null,
                    );
                  },
                ),

                // Level intro banner (non-blocking).
                // Listens to the phase itself so it can play its exit after
                // the intro ends.
                _LevelIntroBanner(game: _game, runLabel: _runLabel),

                // Set-piece callout ("CANYON RUN") — small banner that never
                // blocks input.
                ValueListenableBuilder<String?>(
                  valueListenable: _game.calloutNotifier,
                  builder: (context, callout, _) {
                    return _FadeAway(
                      child: callout == null
                          ? null
                          : IgnorePointer(
                              key: ValueKey(callout),
                              child: SafeArea(child: _Callout(text: callout)),
                            ),
                    );
                  },
                ),

                // First-run tutorial prompt — a floating instruction caption at
                // the top of the playfield. Input passes straight through to
                // the game except for the Skip button.
                ValueListenableBuilder<TutorialPrompt?>(
                  valueListenable: _game.tutorialNotifier,
                  builder: (context, prompt, _) {
                    return _FadeAway(
                      child: prompt == null
                          ? null
                          : SafeArea(
                              child: _TutorialBanner(
                                prompt: prompt,
                                onSkip: _game.skipTutorial,
                              ),
                            ),
                    );
                  },
                ),

                // PILOT CERTIFIED celebration (tutorial completed) — pure
                // flourish, never blocks input, auto-dismisses.
                _FadeAway(
                  child: !_showCertified
                      ? null
                      : const IgnorePointer(
                          child: _Flourish(
                            icon: Symbols.military_tech_rounded,
                            title: 'Pilot certified',
                            coins: _tutorialRewardCoins,
                          ),
                        ),
                ),

                // REVIVED flourish after a paid continue — pure celebration,
                // never blocks input, auto-dismisses.
                _FadeAway(
                  child: !_showRevived
                      ? null
                      : const IgnorePointer(
                          child: _Flourish(
                            icon: Symbols.rocket_launch_rounded,
                            title: 'Revived',
                            caption: '+1 SHIP',
                          ),
                        ),
                ),

                ValueListenableBuilder<GamePhase>(
                  valueListenable: _game.phaseNotifier,
                  builder: (context, phase, _) {
                    // The overlays bring their own entrance; leaving, they
                    // fade out over the game instead of blinking away.
                    Widget? overlay() {
                      switch (phase) {
                      case GamePhase.paused:
                        return PauseOverlay(
                          game: _game,
                          outcomes: _outcomes,
                          runLabel: _runLabel,
                          onResume: _game.resumeGame,
                          onControls: _openControls,
                          onRestart: _confirmRestart,
                          onQuit: _confirmQuit,
                          // Opt-in rewarded "+1 life" perk — shown only when an ad
                          // is loaded and the daily power-up cap isn't hit.
                          lifeAdReady: GetIt.I<AdService>().canShowCapped(
                            AdService.capFreePowerUp,
                          ),
                          onWatchAdForLife: _watchAdForLife,
                        );
                      case GamePhase.levelClear:
                        final draft = _draft;
                        if (draft != null) {
                          return UpgradeDraftOverlay(
                            // A second pick deals the cards that are left.
                            key: ValueKey('draft${draft.length}'),
                            options: draft,
                            pickTwo: _secondPick,
                            offer: _secondPickUsedOn == _game.levelIndex ||
                                    draft.length < 2
                                ? null
                                : RewardedOffer(
                                    capKey: AdService.capExtraUpgrade,
                                    builder: (_, ready, _) => ready
                                        ? CsButton.secondary(
                                            label: 'Watch ad · take two',
                                            icon: Symbols.play_arrow_rounded,
                                            onPressed: _watchAdForSecondPick,
                                          )
                                        : const SizedBox.shrink(),
                                  ),
                            upgrades: _game.upgrades,
                            nextLevel: _game.levelIndex + 1,
                            onPick: _onUpgradePicked,
                          );
                        }
                        return LevelCompleteOverlay(
                          game: _game,
                          outcome: _outcomes[_game.levelIndex],
                          priorBest: _priorBest[_game.levelIndex],
                          runLabel: _runLabel,
                          bonusOffer: _levelCreditsTaken.contains(_game.levelIndex)
                              ? null
                              : RewardedOffer(
                                  capKey: AdService.capLevelCredits,
                                  builder: (_, ready, _) => ready
                                      ? CsButton.secondary(
                                          label: 'Watch ad · +{n} credits'.trf(
                                              {'n': _clearCredits(_game.levelIndex)}),
                                          icon: Symbols.play_arrow_rounded,
                                          onPressed: () => _watchAdForLevelCredits(
                                              _game.levelIndex),
                                        )
                                      : const SizedBox.shrink(),
                                ),
                          onContinue: _openDraft,
                          onQuit: _confirmQuit,
                        );
                      case GamePhase.reviveOffer:
                        final isPremium =
                            GetIt.I.isRegistered<PremiumCubit>() &&
                            GetIt.I<PremiumCubit>().state.hasPremium;
                        final coinsEnough =
                            context.read<CoinsCubit>().state.balance.total >=
                            200;
                        // Rebuilds when the ad finishes loading, so "loading"
                        // turns into a working button during the countdown.
                        return ListenableBuilder(
                          listenable: GetIt.I<AdService>().rewardedReadiness,
                          builder: (context, _) => _ReviveOverlay(
                            isPremium: isPremium,
                            adReady: GetIt.I<AdService>().isRewardedReady,
                            level: _game.levelIndex,
                            score: _game.scoreNotifier.value,
                            wave: _game.wave,
                            onWatchAd: _reviveWithAd,
                            onFreeRevive: _reviveFree,
                            onSpendCoins: _reviveWithCoins,
                            coinsEnough: coinsEnough,
                            onGiveUp: _game.declineRevive,
                          ),
                        );
                      case GamePhase.gameOver:
                        final r = _lastResult;
                        if (r == null) return null;
                        final victory = r.cleared;
                        final onboarding = _onboardingRunNumber != null;
                        void retry() => context.pushReplacement(
                          AppRoutes.game,
                          extra: widget.startLevel,
                        );
                        final unlocked = _outcomes.values
                            .where((o) => o.unlockedNextStage)
                            .map((o) => o.stageId + 1)
                            .fold<int>(0, (max, s) => s > max ? s : max);
                        return GameOverOverlay(
                          result: r,
                          runLabel: _runLabel,
                          victory: victory,
                          previousBest: _prevBestScore,
                          unlockedLevel: unlocked,
                          runCoinsEarned: _runCoinsEarned,
                          runXpEarned: _runXpEarned,
                          coinsDoubled: _coinsDoubled,
                          // "Watch ad → 2× coins": offered whenever coins were
                          // earned, ads are on (not Pro/offline) and the daily cap
                          // isn't hit. Deliberately NOT gated on the ad being loaded
                          // *this instant* — that snapshot isn't reactive, so the
                          // button could otherwise never appear if the ad finished
                          // loading a beat later. The tap handles a not-yet-ready ad
                          // (retry toast). Swaps to a confirmation once claimed.
                          canDoubleCoins:
                              _runCoinsEarned > 0 &&
                              GetIt.I<AdService>().adsEnabled &&
                              GetIt.I<AdService>().dailyRemaining(
                                    AdService.capDoubleCoins,
                                  ) >
                                  0,
                          onDoubleCoins: _doubleRunCoins,
                          // Onboarding runs retry instantly: no interstitial
                          // round-trip (none would show in the first session
                          // anyway) and the actions arrive early.
                          onRetry: onboarding
                              ? retry
                              : () => _exitWithInterstitial(retry),
                          quickRetry: onboarding,
                          onExit: () => _exitWithoutAd(
                            () => victory
                                ? context.go(AppRoutes.levelSelect)
                                : context.go(AppRoutes.home),
                          ),
                          challengeRunStart: _challengeRunStart,
                          nextUp: NextUp.showsFor(
                                runsStarted: FirstRunService.instance.gamesStarted,
                              )
                              ? GameOverNextUp(
                                  runStartProgress: _challengeRunStart,
                                  onOpenDirectives: _openDirectivesFromGameOver,
                                )
                              : null,
                          reminderAsk: _offerReminder
                              ? NewBestReminderRow(
                                  bestScore: r.score,
                                  onAccept: () {
                                    return NewBestReminderAsk.accept(
                                      bestScore: math.max(r.score, _prevBestScore),
                                    );
                                  },
                                  onDismiss: () {
                                    NotificationSettingsOpener.track('game_over_new_best', 'soft_declined');
                                    unawaited(NewBestReminderAsk.recordAnswered());
                                  },
                                )
                              : null,
                        );
                      case GamePhase.ready:
                      case GamePhase.levelIntro:
                      case GamePhase.playing:
                        return null;
                      }
                    }

                    final shown = overlay();
                    return _FadeAway(
                      child: shown == null
                          ? null
                          : KeyedSubtree(key: ValueKey(phase), child: shown),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

String _two(int v) => v.toString().padLeft(2, '0');

/// The in-play HUD (Prism Noir s03), inset 28 (scaled) inside the landscape
/// SafeArea:
///   top-left     score (Syne 44) · L03 / W04 + KILLS mono, 200×2 hull bar,
///                active power-up chips, chain readout below
///   top-right    ship icons (filled = left, hollow = lost) + 42px pause
///   bottom       boss name + % mono over a 3px prism HP bar (boss alive only)
/// Only the pause button takes input; every readout ignores pointers so taps
/// fall through to the playfield. Each frequently-changing readout listens
/// to its own notifier inside a RepaintBoundary.
class _Hud extends StatelessWidget {
  const _Hud({
    required this.game,
    required this.bossLeftReserve,
    required this.bossRightReserve,
    required this.bossLift,
  });

  final CosmoStrikeGame game;

  /// Horizontal space kept clear of the boss bar for the bottom-corner
  /// controls (missile button / d-pad).
  final double bossLeftReserve;
  final double bossRightReserve;

  /// Extra lift when a bottom-center d-pad occupies the boss bar's lane.
  final double bossLift;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final inset = cs(CsSpace.hud);
    return Stack(
      children: [
        // Score block with the chain readout tucked under it: top-left is
        // the player's side of the screen, so the readout never sits in
        // the enemy lane over incoming sprites (it did at the right edge).
        Positioned(
          left: inset,
          top: cs(12),
          child: IgnorePointer(
            child: ValueListenableBuilder<bool>(
              valueListenable: game.shipUnderScoreNotifier,
              builder: (_, under, child) => AnimatedOpacity(
                opacity: under ? 0.28 : 1,
                duration: const Duration(milliseconds: 180),
                child: child,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ScoreBlock(game: game),
                  SizedBox(height: cs(8)),
                  HudChainReadout(game: game),
                  SizedBox(height: cs(4)),
                  RepaintBoundary(child: HudEffectChips(game: game)),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          right: inset,
          top: cs(12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IgnorePointer(child: _HudPlate(child: HudLifePips(game: game))),
              SizedBox(width: cs(14)),
              CsIconButton(
                icon: Symbols.pause_rounded,
                tooltip: 'Pause'.tr,
                onPressed: game.pauseGame,
              ),
            ],
          ),
        ),
        Positioned(
          left: inset + bossLeftReserve,
          right: inset + bossRightReserve,
          bottom: cs(26) + bossLift,
          child: IgnorePointer(child: _BossBar(game: game)),
        ),
      ],
    );
  }
}

/// A solid piece of panel under a readout, so the ground scrolling behind it
/// never eats the text.
class _HudPlate extends StatelessWidget {
  const _HudPlate({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: LcdColor(LcdToken.glow, .92),
        borderRadius: BorderRadius.all(Radius.circular(4)),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: cs(10), vertical: cs(6)),
        child: child,
      ),
    );
  }
}

/// The top row: score, hull blocks, then level / wave, kills and the Time
/// Attack clock, each on its own plate.
class _ScoreBlock extends StatelessWidget {
  const _ScoreBlock({required this.game});
  final CosmoStrikeGame game;

  static const LinearGradient _lowHull = LinearGradient(
    colors: [CsColors.pink, CsColors.pink],
  );

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final meta = cs.type.mono(13, em: 0.08, color: CsColors.ink, height: 1.2, weight: FontWeight.w700);
    final h = cs(44);
    Widget plate(Widget child) => SizedBox(
          height: h,
          child: _HudPlate(child: Center(widthFactor: 1, child: child)),
        );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        plate(RepaintBoundary(child: HudScore(game: game))),
        SizedBox(width: cs(10)),
        // Hull energy: ten blocks, in the alert ink when low.
        plate(Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('HULL'.tr, style: meta),
            SizedBox(width: cs(10)),
            ValueListenableBuilder<double>(
              valueListenable: game.healthNotifier,
              builder: (_, hp, _) => CsProgressLine(
                value: hp,
                width: cs(120),
                height: cs(15),
                // Live feedback: ease briefly, never trail a hit by ~1 s.
                duration: CsMotion.slow,
                gradient: hp <= 0.3 ? _lowHull : CsGradients.progress,
              ),
            ),
          ],
        )),
        SizedBox(width: cs(10)),
        plate(RepaintBoundary(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListenableBuilder(
                listenable: Listenable.merge([game.levelNotifier, game.waveNotifier]),
                builder: (_, _) => Text(
                  'L${_two(game.levelNotifier.value)} / W${_two(game.waveNotifier.value)}',
                  style: meta,
                ),
              ),
              SizedBox(width: cs(14)),
              // Kill tally: many daily directives are kill-based.
              ValueListenableBuilder<int>(
                valueListenable: game.killsNotifier,
                builder: (_, kills, _) =>
                    Text('KILLS {n}'.trf({'n': kills}), style: meta.copyWith(color: CsColors.ink70)),
              ),
              // Time Attack countdown, hidden in modes without a clock.
              ValueListenableBuilder<int>(
                valueListenable: game.timeRemainingNotifier,
                builder: (_, secs, _) {
                  if (secs < 0) return const SizedBox.shrink();
                  return Padding(
                    padding: EdgeInsets.only(left: cs(14)),
                    child: Text(
                      'TIME {time}'.trf({'time': '${secs ~/ 60}:${_two(secs % 60)}'}),
                      style: meta.copyWith(color: secs <= 30 ? CsColors.pink : CsColors.ink),
                    ),
                  );
                },
              ),
            ],
          ),
        )),
      ],
    );
  }
}

/// Boss name + HP % (mono) over a 3px prism HP bar — only while a boss is
/// alive.
class _BossBar extends StatelessWidget {
  const _BossBar({required this.game});
  final CosmoStrikeGame game;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final style = cs.type.mono(11, em: 0.14, color: CsColors.ink70);
    return RepaintBoundary(
      child: ValueListenableBuilder<double>(
        valueListenable: game.bossHealthNotifier,
        builder: (_, boss, _) {
          if (boss < 0) return const _FadeAway(fadeIn: true);
          final hp = boss.clamp(0.0, 1.0);
          return _FadeAway(
            fadeIn: true,
            child: _HudPlate(child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      game.level.boss.name.tr.caps,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: style,
                    ),
                  ),
                  SizedBox(width: cs(12)),
                  Text('${(hp * 100).round()}%', style: style),
                ],
              ),
              SizedBox(height: cs(8)),
              CsProgressLine(
                value: hp,
                duration: CsMotion.slow,
                height: cs(8),
                gradient: CsGradients.prism,
              ),
            ],
            )),
          );
        },
      ),
    );
  }
}

/// 72px missile button: near-black disc, rocket glyph + "×N" ammo count,
/// ringed by the graze meter as a prism conic arc on a hairline track (a
/// full ring converts to +1 missile).
/// Bottom-corner actions: the Overdrive button (big, ring = meter) with the
/// missile launcher stacked above it.
class _ActionButtons extends StatelessWidget {
  const _ActionButtons({required this.game, this.left = false, this.onFire});
  final CosmoStrikeGame game;

  /// Docked bottom-left (the pad is on the right).
  final bool left;

  /// Manual fire: a third, bigger button in the very corner.
  final ValueChanged<bool>? onFire;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    // The smaller missile chip shares the Overdrive button's centre line;
    // edge-aligning both left them 13pt off-axis in the corner.
    final column = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _MissileChip(game: game),
        SizedBox(height: cs(10)),
        _OverdriveButton(game: game),
      ],
    );
    final onFire = this.onFire;
    if (onFire == null) return column;
    final row = [column, SizedBox(width: cs(14)), FireButton(onHeld: onFire)];
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: left ? row.reversed.toList() : row,
    );
  }
}

/// Opacity of an action button with nothing to fire (missiles ×0, meter
/// not full) — clearly "not yet" next to the fully lit ready state.
const double _emptyActionOpacity = 0.55;

/// Small missile launcher: rocket + ammo; double-tap anywhere also fires.
/// Empty = whole chip at 38%; armed = full ink with a strong rim, and one
/// pop every time the ammo goes up.
class _MissileChip extends StatelessWidget {
  const _MissileChip({required this.game});
  final CosmoStrikeGame game;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final d = cs(46).clamp(44.0, 60.0);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: game.fireMissile,
      child: ValueListenableBuilder<int>(
        valueListenable: game.missileAmmoNotifier,
        builder: (_, ammo, _) {
          final armed = ammo > 0;
          return Semantics(
            button: true,
            label: armed ? 'Missile, {n} ready'.trf({'n': ammo}) : 'Missile, empty'.tr,
            child: HudPopOnRise(
              value: ammo,
              child: AnimatedOpacity(
                opacity: armed ? 1 : _emptyActionOpacity,
                duration: CsMotion.base,
                child: Container(
                  width: d,
                  height: d,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: CsColors.raised,
                    border: Border.all(
                      color: armed ? CsColors.ink : CsColors.lineStrong,
                      width: armed ? 1.5 : 1,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Symbols.rocket_rounded, size: d * 0.36, color: CsColors.ink),
                      Text(
                        '×$ammo',
                        style: cs.type.mono(9, em: 0.04, color: CsColors.ink, height: 1.1),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Overdrive: the ring fills from grazes over a solid disc (the % stays
/// readable over the busy floor) with the contents dimmed while charging;
/// when full it lights up as a white disc in a prism ring ("TAP") with one
/// `springPop` (never a looping pulse); while active the ring drains in
/// gold. The ring fill eases to each new meter value (CsRingProgress tweens
/// it), so grazes never step it.
class _OverdriveButton extends StatelessWidget {
  const _OverdriveButton({required this.game});
  final CosmoStrikeGame game;

  /// Visual size, scaled but kept a comfortable thumb target.
  static double sizeFor(CsLayout cs) => cs(72).clamp(64.0, 96.0);

  static const Color _dim = CsColors.ink70;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final size = sizeFor(cs);
    // Looked up here: the builders below run every frame while it is active.
    final activeText = 'ACTIVE'.tr;
    final activeSemantics = 'Overdrive active'.tr;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: game.activateOverdrive,
      child: RepaintBoundary(
        child: SizedBox.square(
          dimension: size,
          child: ValueListenableBuilder<double>(
            valueListenable: game.overdriveNotifier,
            builder: (_, active, _) => ValueListenableBuilder<double>(
              valueListenable: game.combo.grazeNotifier,
              builder: (_, meter, _) {
                final ready = active <= 0 && meter >= 1;
                final Widget body;
                final String semantics;
                if (active > 0) {
                  semantics = activeSemantics;
                  body = CsRingProgress(
                    value: active,
                    size: size,
                    stroke: 3,
                    trackColor: CsColors.hairline,
                    fill: CsColors.raised,
                    child: _label(cs, size, Symbols.bolt_rounded, activeText, CsColors.gold),
                  );
                } else if (ready) {
                  semantics = 'Overdrive ready, tap to fire'.tr;
                  body = CsPrismRing(
                    circle: true,
                    width: 3,
                    fill: CsColors.ink,
                    child: _label(cs, size, Symbols.bolt_rounded, 'TAP'.tr, CsColors.onLight),
                  );
                } else {
                  final pct = (meter * 100).round();
                  semantics = 'Overdrive charging, {n} percent'.trf({'n': pct});
                  body = CsRingProgress(
                    value: meter,
                    size: size,
                    stroke: 2,
                    trackColor: CsColors.hairline,
                    // Solid disc: the % text sat on 60% black and vanished
                    // over the city floor.
                    fill: CsColors.raised,
                    child: _label(cs, size, Symbols.bolt_rounded, '$pct%', _dim,
                        textColor: CsColors.ink60),
                  );
                }
                return Semantics(
                  button: true,
                  label: semantics,
                  child: HudPopOnRise(value: ready ? 1 : 0, child: body),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  // Centered explicitly: CsPrismRing hands its child tight constraints, so
  // a bare Column would fill the ring and stack from the top.
  Widget _label(CsLayout cs, double size, IconData icon, String text, Color c,
          {Color? textColor}) =>
      Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: size * 0.36, color: c),
            Text(text, style: cs.type.mono(9, em: 0.1, color: textColor ?? c, height: 1.2)),
          ],
        ),
      );
}

/// Boss WARNING: pink hazard rules around a Syne headline with the boss
/// name, sliding in mid-screen for the warning window.
class _BossWarning extends StatelessWidget {
  const _BossWarning({required this.name});
  final String name;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final t = cs.type;
    return Align(
      alignment: const Alignment(0, -0.15),
      child: _Entrance(
        fromScale: 1.15,
        curve: CsMotion.dropIn,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _hazardRule(cs),
            SizedBox(height: cs(12)),
            Text('WARNING'.tr, style: t.display(44, em: 0.12, height: 1, color: CsColors.pink)),
            SizedBox(height: cs(8)),
            Text(name.tr.caps, style: t.mono(13, em: 0.3, color: CsColors.ink)),
            SizedBox(height: cs(12)),
            _hazardRule(cs),
          ],
        ),
      ),
    );
  }

  Widget _hazardRule(CsLayout cs) => Container(
        width: cs(320),
        height: 2,
        decoration: const BoxDecoration(
          gradient: LinearGradient(colors: [
            LcdColor(LcdToken.hot, 0),
            CsColors.pink,
            LcdColor(LcdToken.hot, 0),
          ]),
        ),
      );
}

/// "LEVEL 03" mono + level name headline during the level intro phase.
/// Sits in the upper playfield, right of the ship's spawn column (left
/// edge, vertical centre), so the title card never covers the ship.
///
/// Always mounted; it listens to the phase itself so it can animate out:
/// the title drops in (`dropIn`), the mono line fades up just after, and
/// when the intro ends the card lifts away on the exit curve before it
/// unmounts. Reduce motion: shown and hidden instantly.
class _LevelIntroBanner extends StatefulWidget {
  const _LevelIntroBanner({required this.game, required this.runLabel});
  final CosmoStrikeGame game;

  /// "Daily Run" / "Sector Cup" / mode name, shared with every header.
  final String runLabel;

  @override
  State<_LevelIntroBanner> createState() => _LevelIntroBannerState();
}

class _LevelIntroBannerState extends State<_LevelIntroBanner>
    with TickerProviderStateMixin {
  late final AnimationController _in = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 560),
  );
  late final AnimationController _out =
      AnimationController(vsync: this, duration: CsMotion.quick);

  late final Animation<double> _titleFade = CurvedAnimation(
    parent: _in,
    curve: const Interval(0, 0.55, curve: CsMotion.easeOutSoft),
  );
  late final Animation<double> _titleDrop = CurvedAnimation(
    parent: _in,
    curve: const Interval(0, 0.8, curve: CsMotion.dropIn),
  );
  late final Animation<double> _subFade = CurvedAnimation(
    parent: _in,
    curve: const Interval(0.3, 1, curve: CsMotion.easeOutSoft),
  );
  late final Animation<double> _leave =
      CurvedAnimation(parent: _out, curve: CsMotion.exit);
  late final Animation<double> _leaveFade = ReverseAnimation(_leave);

  /// The card is in the tree (entering, shown or leaving).
  bool _visible = false;

  /// The game is in its intro phase (the card should be showing).
  bool _showing = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    widget.game.phaseNotifier.addListener(_onPhase);
    _onPhase(initial: true);
  }

  @override
  void dispose() {
    widget.game.phaseNotifier.removeListener(_onPhase);
    _in.dispose();
    _out.dispose();
    super.dispose();
  }

  void _onPhase({bool initial = false}) {
    if (!mounted) return;
    // The first sync runs before the first build: assign, don't setState.
    void setVisible(bool v) => initial ? _visible = v : setState(() => _visible = v);
    final intro = widget.game.phaseNotifier.value == GamePhase.levelIntro;
    if (intro == _showing) return;
    _showing = intro;
    final reduce = CsReduceMotion.of(context, listen: false);
    if (intro) {
      setVisible(true);
      _out.value = 0;
      if (reduce) {
        _in.value = 1;
      } else {
        _in.forward(from: 0);
      }
    } else if (reduce) {
      setVisible(false);
    } else {
      _out.forward(from: 0).whenComplete(() {
        if (mounted && !_showing) setState(() => _visible = false);
      });
    }
  }

  /// Translates [child] by `dy * factor()` (a per-frame Transform with the
  /// child cached, never a rebuild of the subtree).
  Widget _shift(Animation<double> a, double Function(double v) dy, Widget child) =>
      AnimatedBuilder(
        animation: a,
        child: child,
        builder: (_, c) => Transform.translate(offset: Offset(0, dy(a.value)), child: c),
      );

  @override
  Widget build(BuildContext context) {
    if (!_visible) return const SizedBox.shrink();
    final cs = context.cs;
    final t = cs.type;
    final game = widget.game;

    final subtitle = ValueListenableBuilder<int>(
      valueListenable: game.levelNotifier,
      builder: (_, level, _) => CsLabel(
        'Level {level} · {run}'.trf({'level': _two(level), 'run': widget.runLabel.tr}),
        color: CsColors.ink60,
        size: 12,
      ),
    );
    final title = ValueListenableBuilder<String>(
      valueListenable: game.levelNameNotifier,
      builder: (_, name, _) => FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          titleCaseName(name).tr.caps,
          maxLines: 1,
          style: t.display(48, em: -0.04, height: 1),
        ),
      ),
    );

    final rise = cs(8);
    final drop = cs(18);
    final lift = cs(10);
    return IgnorePointer(
      child: Container(
        // The left inset clears the ship's spawn column; the upper-third
        // alignment keeps the card above the ship's vertical centre.
        padding: EdgeInsets.only(left: cs(170)),
        alignment: const Alignment(0, -0.42),
        child: FadeTransition(
          opacity: _leaveFade,
          child: _shift(
            _leave,
            (v) => -lift * v,
            Padding(
              padding: EdgeInsets.symmetric(horizontal: cs(48)),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FadeTransition(
                    opacity: _subFade,
                    child: _shift(_subFade, (v) => rise * (1 - v), subtitle),
                  ),
                  SizedBox(height: cs(10)),
                  FadeTransition(
                    opacity: _titleFade,
                    child: _shift(_titleDrop, (v) => -drop * (1 - v), title),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One-shot entrance for the in-run banners (boss warning, callouts,
/// tutorial beats, flourishes): fades in on `easeOutSoft` while it slides
/// from [offset] (design px) and/or scales from [fromScale] on [curve]. Key
/// it to replay for new content. Opacity runs through FadeTransition and
/// motion through a Transform with the child cached, so nothing rebuilds per
/// frame. Reduce motion: a 120 ms fade, no movement.
class _Entrance extends StatefulWidget {
  const _Entrance({
    super.key,
    required this.child,
    this.offset = Offset.zero,
    this.fromScale = 1,
    this.duration = CsMotion.slow,
    this.curve = CsMotion.springSoft,
  });

  final Widget child;
  final Offset offset;
  final double fromScale;
  final Duration duration;
  final Curve curve;

  @override
  State<_Entrance> createState() => _EntranceState();
}

class _EntranceState extends State<_Entrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this);
  late final Animation<double> _fade =
      CurvedAnimation(parent: _c, curve: CsMotion.easeOutSoft);
  late final Animation<double> _move =
      CurvedAnimation(parent: _c, curve: widget.curve);
  bool _reduce = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _reduce = CsReduceMotion.of(context, listen: false);
    _c
      ..duration = _reduce ? CsMotion.instant : widget.duration
      ..forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final faded = FadeTransition(opacity: _fade, child: widget.child);
    if (_reduce) return faded;
    final cs = context.cs;
    final dx = cs(widget.offset.dx);
    final dy = cs(widget.offset.dy);
    final s0 = widget.fromScale;
    return AnimatedBuilder(
      animation: _move,
      child: faded,
      builder: (_, child) {
        final v = _move.value;
        Widget w = child!;
        if (s0 != 1) w = Transform.scale(scale: s0 + (1 - s0) * v, child: w);
        if (dx != 0 || dy != 0) {
          w = Transform.translate(offset: Offset(dx * (1 - v), dy * (1 - v)), child: w);
        }
        return w;
      },
    );
  }
}

/// Shows [child]; when it goes away it fades out instead of vanishing. The
/// leaving child takes no more taps. With [fadeIn] it also fades in (for
/// things without an entrance of their own).
class _FadeAway extends StatelessWidget {
  const _FadeAway({this.child, this.fadeIn = false});
  final Widget? child;
  final bool fadeIn;

  @override
  Widget build(BuildContext context) {
    const fade = Duration(milliseconds: 220);
    return AnimatedSwitcher(
      duration: fadeIn ? fade : Duration.zero,
      reverseDuration: fade,
      transitionBuilder: (child, animation) => AnimatedBuilder(
        animation: animation,
        child: FadeTransition(opacity: animation, child: child),
        builder: (_, child) => IgnorePointer(
          ignoring: animation.status == AnimationStatus.reverse,
          child: child,
        ),
      ),
      child: child ?? const SizedBox.shrink(),
    );
  }
}

/// Red edge vignette pulse on every landed hit; a lost ship gets a stronger
/// and longer one. One controller restarted per hit and a FadeTransition over a const gradient box (drops its layer
/// at 0), instead of a keyed TweenAnimationBuilder + Opacity rebuilt each
/// frame. Gameplay feedback, so it plays under reduce motion too.
class _HitPulse extends StatefulWidget {
  const _HitPulse({required this.game});
  final CosmoStrikeGame game;

  @override
  State<_HitPulse> createState() => _HitPulseState();
}

class _HitPulseState extends State<_HitPulse>
    with SingleTickerProviderStateMixin {
  /// Const so the pulse only animates an opacity, never re-allocates a
  /// gradient per frame.
  static const RadialGradient _hitVignette = RadialGradient(
    radius: 1.15,
    colors: [LcdColor(LcdToken.hot, 0), LcdColor(LcdToken.hot, .7)],
    stops: [0.5, 1.0],
  );

  late final AnimationController _c = AnimationController(
    vsync: this,
    value: 1,
  );
  final Tween<double> _strength = Tween(begin: 1, end: 0);
  late final Animation<double> _opacity =
      _c.drive(CurveTween(curve: Curves.easeOut)).drive(_strength);
  late int _lives = widget.game.livesNotifier.value;

  @override
  void initState() {
    super.initState();
    widget.game.hitPulseNotifier.addListener(_onHit);
    widget.game.livesNotifier.addListener(_onLives);
  }

  @override
  void dispose() {
    widget.game.hitPulseNotifier.removeListener(_onHit);
    widget.game.livesNotifier.removeListener(_onLives);
    _c.dispose();
    super.dispose();
  }

  void _onHit() {
    if (widget.game.hitPulseNotifier.value != 0) _pulse(0.6, 500);
  }

  void _onLives() {
    final lives = widget.game.livesNotifier.value;
    if (lives < _lives) _pulse(1, 1100);
    _lives = lives;
  }

  void _pulse(double strength, int ms) {
    _strength.begin = strength;
    _c
      ..duration = Duration(milliseconds: ms)
      ..forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(
        child: FadeTransition(
          opacity: _opacity,
          child: const SizedBox.expand(
            child: DecoratedBox(
              decoration: BoxDecoration(gradient: _hitVignette),
            ),
          ),
        ),
      ),
    );
  }
}

/// Set-piece callout ("CANYON RUN"): a short pink danger rule over a Syne
/// caption, popping in mid-upper playfield.
class _Callout extends StatelessWidget {
  const _Callout({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return Align(
      alignment: const Alignment(0, -0.4),
      child: _Entrance(
        key: ValueKey(text),
        fromScale: 0.9,
        curve: CsMotion.springSoft,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: cs(28), height: 2, color: CsColors.pink),
            SizedBox(height: cs(10)),
            Text(
              text.tr.caps,
              maxLines: 1,
              style: cs.type.display(24, em: 0.08, height: 1),
            ),
          ],
        ),
      ),
    );
  }
}

/// SHIP DOWN — the one-revive-per-run continue offer, under a decision
/// countdown. Free users revive by watching a rewarded ad; premium users get
/// a free revive (no ad); coins are the universal fallback.
class _ReviveOverlay extends StatefulWidget {
  const _ReviveOverlay({
    required this.isPremium,
    required this.adReady,
    required this.level,
    required this.score,
    required this.wave,
    required this.onWatchAd,
    required this.onFreeRevive,
    required this.onSpendCoins,
    required this.coinsEnough,
    required this.onGiveUp,
  });

  /// Premium users see a free revive instead of the ad path (ads are off
  /// for them).
  final bool isPremium;

  /// A rewarded ad is loaded right now (free users only).
  final bool adReady;

  final int level;
  final int score;
  final int wave;

  final VoidCallback onWatchAd;
  final VoidCallback onFreeRevive;
  final VoidCallback onSpendCoins;
  final bool coinsEnough;
  final VoidCallback onGiveUp;

  @override
  State<_ReviveOverlay> createState() => _ReviveOverlayState();
}

class _ReviveOverlayState extends State<_ReviveOverlay>
    with SingleTickerProviderStateMixin {
  static const int _seconds = 8;
  late final AnimationController _countdown;
  bool _resolved = false;

  /// Whole seconds left, so the digit rebuilds (and pops) once a second
  /// instead of every frame; the ring repaints straight off [_countdown].
  final ValueNotifier<int> _secondsLeft = ValueNotifier(_seconds);

  @override
  void initState() {
    super.initState();
    _countdown =
        AnimationController(
            vsync: this,
            duration: const Duration(seconds: _seconds),
          )
          ..addStatusListener((status) {
            if (status == AnimationStatus.completed && !_resolved) {
              _resolved = true;
              RunSession.current?.recordReviveOffer(ReviveOutcome.timeout);
              widget.onGiveUp();
            }
          })
          ..addListener(() {
            _secondsLeft.value = (_seconds * (1 - _countdown.value)).ceil();
          })
          ..forward();
  }

  @override
  void dispose() {
    _countdown.dispose();
    _secondsLeft.dispose();
    super.dispose();
  }

  void _resolve(VoidCallback action) {
    if (_resolved) return;
    _resolved = true;
    _countdown.stop();
    action();
  }

  /// Watching an ad pauses the countdown but is NOT final — if the ad
  /// fails to show, the offer stays. The countdown does not restart
  /// (the ad flow takes over pacing).
  void _watchAd() {
    if (_resolved) return;
    _countdown.stop();
    widget.onWatchAd();
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final t = cs.type;

    // Primary continue path: premium → free revive; free → watch an ad
    // (kept visible with a spinner while the ad loads, so the path is
    // always discoverable).
    final Widget primary;
    if (widget.isPremium) {
      primary = CsButton.primary(
        label: 'Free revive',
        icon: Symbols.workspace_premium_rounded,
        expand: true,
        onPressed: () => _resolve(widget.onFreeRevive),
      );
    } else if (widget.adReady) {
      primary = CsButton.primary(
        label: 'Watch ad · revive',
        icon: Symbols.play_arrow_rounded,
        expand: true,
        onPressed: _watchAd,
      );
    } else {
      primary = const CsButton.primary(
        label: 'Watch ad · loading',
        loading: true,
        expand: true,
      );
    }

    final status = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // The ring drains continuously (painter repaints off the
        // controller, isolated in its own layer); the digit ticks with a
        // small pop each second.
        RepaintBoundary(
          child: SizedBox.square(
            dimension: cs(96),
            child: CustomPaint(
              painter: _CountdownPainter(_countdown, stroke: cs(3)),
              child: Center(
                child: ValueListenableBuilder<int>(
                  valueListenable: _secondsLeft,
                  builder: (_, secs, _) => CsPop(
                    trigger: secs,
                    peak: 1.1,
                    child: Text('$secs', style: t.display(34, height: 1)),
                  ),
                ),
              ),
            ),
          ),
        ),
        SizedBox(height: cs(18)),
        const CsLabel('Ship down', color: CsColors.pink),
        SizedBox(height: cs(6)),
        Text(
          'Resume level {level}'.trf({'level': widget.level}),
          maxLines: 1,
          style: t.display(36, em: -0.03, height: 1.05),
        ),
        SizedBox(height: cs(10)),
        Text(
          'SCORE {score}  ·  WAVE {wave}'.trf({'score': widget.score, 'wave': widget.wave}),
          maxLines: 1,
          style: t.mono(11, em: 0.12, color: CsColors.ink55),
        ),
      ],
    );

    final actions = SizedBox(
      width: cs(280),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        // Buttons arrive one after another (55 ms stagger) after the status.
        children: [
          CsFadeUp(index: 1, child: primary),
          SizedBox(height: cs(12)),
          // Universal credit fallback.
          CsFadeUp(
            index: 2,
            child: CsButton.secondary(
              label: widget.coinsEnough ? 'Revive' : 'Not enough credits',
              expand: true,
              trailing: const CsCoins(200, size: 11),
              onPressed: widget.coinsEnough
                  ? () => _resolve(widget.onSpendCoins)
                  : null,
            ),
          ),
          SizedBox(height: cs(6)),
          CsFadeUp(
            index: 3,
            child: CsButton.text(
              label: 'Give up',
              expand: true,
              onPressed: () => _resolve(widget.onGiveUp),
            ),
          ),
        ],
      ),
    );

    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {},
            child: const ColoredBox(color: CsColors.scrim),
          ),
        ),
        SafeArea(
          child: Padding(
            padding: EdgeInsets.all(cs(24)),
            child: Center(
              // Landscape: status/countdown LEFT, continue actions RIGHT.
              // FittedBox is a safety net for very short screens.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CsFadeUp(child: status),
                    SizedBox(width: cs(48)),
                    Container(
                      width: 1,
                      height: cs(170),
                      color: CsColors.hairline,
                    ),
                    SizedBox(width: cs(48)),
                    actions,
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Pink countdown arc on a hairline track; repaints straight off the
/// animation (no widget rebuilds, no shader allocation).
class _CountdownPainter extends CustomPainter {
  _CountdownPainter(this.animation, {required this.stroke})
    : super(repaint: animation);

  final Animation<double> animation;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 - stroke / 2;
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = CsColors.track;
    canvas.drawCircle(c, r, track);
    final left = 1 - animation.value;
    if (left <= 0) return;
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = CsColors.pink;
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      -math.pi / 2,
      2 * math.pi * left,
      false,
      arc,
    );
  }

  @override
  bool shouldRepaint(_CountdownPainter old) =>
      old.animation != animation || old.stroke != stroke;
}

/// First-run tutorial caption: a compact raised panel top-center (icon,
/// Syne title, body) with a text-button SKIP under it. The panel ignores
/// pointers so drag-steering and tap-to-fire work straight through it.
class _TutorialBanner extends StatelessWidget {
  const _TutorialBanner({required this.prompt, required this.onSkip});

  final TutorialPrompt prompt;
  final VoidCallback onSkip;

  static const ShapeDecoration _panel = ShapeDecoration(
    color: CsColors.raised,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(CsRadius.tile)),
      side: BorderSide(color: CsColors.lineSubtle),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final t = cs.type;
    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: EdgeInsets.only(top: cs(16)),
        // Each new beat slides down + fades in on springSoft.
        child: _Entrance(
          key: ValueKey(prompt.title),
          offset: const Offset(0, -12),
          duration: CsMotion.gentle,
          curve: CsMotion.springSoft,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              IgnorePointer(
                child: Container(
                  constraints: BoxConstraints(maxWidth: cs(440)),
                  padding: EdgeInsets.symmetric(
                    horizontal: cs(16),
                    vertical: cs(12),
                  ),
                  decoration: _panel,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(prompt.icon, size: cs(20), color: CsColors.cyan),
                      SizedBox(width: cs(12)),
                      Flexible(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              prompt.title.tr.caps,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: t.display(
                                14,
                                weight: FontWeight.w700,
                                em: 0.1,
                                height: 1.2,
                              ),
                            ),
                            SizedBox(height: cs(4)),
                            Text(
                              prompt.body.tr,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: t.body.copyWith(color: CsColors.ink70),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (prompt.showSkip) ...[
                SizedBox(height: cs(4)),
                CsButton.text(
                  label: 'Skip tutorial',
                  size: CsButtonSize.small,
                  onPressed: onSkip,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Celebration flourish (PILOT CERTIFIED / REVIVED): gold glyph, Syne
/// headline and a coin or mono caption that scales in over the playfield;
/// removed by the screen after a beat. Wrapped in IgnorePointer by the caller.
class _Flourish extends StatelessWidget {
  const _Flourish({
    required this.icon,
    required this.title,
    this.coins,
    this.caption,
  });

  final IconData icon;
  final String title;
  final int? coins;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final t = cs.type;
    return Align(
      alignment: const Alignment(0, -0.4),
      child: _Entrance(
        fromScale: 0.85,
        curve: CsMotion.springPop,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: cs(40), color: CsColors.gold),
            SizedBox(height: cs(8)),
            Text(title.tr, maxLines: 1, style: t.display(34, height: 1)),
            SizedBox(height: cs(8)),
            if (coins != null)
              CsCoins(coins!, prefix: '+', suffix: ' CR', size: 12)
            else if (caption != null)
              Text(caption!.tr, style: t.mono(12, em: 0.14, color: CsColors.gold)),
          ],
        ),
      ),
    );
  }
}
