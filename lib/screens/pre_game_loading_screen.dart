import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:cosmo_strike_flutter_app/data/database/app_database.dart';
import 'package:cosmo_strike_flutter_app/services/control_settings_service.dart';
import 'package:cosmo_strike_flutter_app/game/game_assets.dart';
import 'package:cosmo_strike_flutter_app/l10n/tr.dart';
import 'package:cosmo_strike_flutter_app/presentation/bloc/game/game_settings_cubit.dart';
import 'package:cosmo_strike_flutter_app/presentation/bloc/tournament/tournament_context_cubit.dart';
import 'package:cosmo_strike_flutter_app/router/routes.dart';
import 'package:cosmo_strike_flutter_app/services/audio_service.dart';
import 'package:cosmo_strike_flutter_app/services/first_run_service.dart';
import 'package:cosmo_strike_flutter_app/ui/cs.dart';
import 'package:cosmo_strike_flutter_app/utils/campaign_catalog.dart';
import 'package:cosmo_strike_flutter_app/utils/title_case.dart';
import 'package:cosmo_strike_flutter_app/widgets/mission_briefing.dart';

/// Pre-game loading screen shown between level select / Home LAUNCH and the
/// Game screen.
///
/// Its job is two-fold:
///   1. Decode the gameplay sprite atlas into Flame's cache (and touch the
///      audio singleton) so the game starts without a hitch.
///   2. Frame the jump with the mission title, a progress line and a tip,
///      on screen only until the assets are ready, with a short
///      [_minDuration] floor so it never flashes.
///
/// The very first run skips the theatre entirely (a brand-new player's
/// first tap on Play goes straight into the game; the game awaits the same
/// memoized preload in onLoad).
///
/// [MissionBriefing] is the content (mission, boss, hostiles, your record); this
/// screen adds the ship flying along the loading bar, the status and a tip.
///
/// When both the floor and the preload are done, the screen does a
/// `pushReplacement` to
/// `AppRoutes.game` so back navigation from the game returns to Home, not
/// to this screen.
class PreGameLoadingScreen extends StatefulWidget {
  const PreGameLoadingScreen({super.key, this.startLevel = 1});

  /// 1-based campaign level to launch into (forwarded to the game route).
  final int startLevel;

  @override
  State<PreGameLoadingScreen> createState() => _PreGameLoadingScreenState();
}

class _PreGameLoadingScreenState extends State<PreGameLoadingScreen>
    with SingleTickerProviderStateMixin {
  // Shortest time the loader is on screen (polish floor; the real wait is
  // the sprite preload). Long enough to read the briefing; a tap skips it.
  static const Duration _minDuration = Duration(milliseconds: 2400);
  // Safety cap on waiting for the preload: past this the game takes over
  // (CosmoStrikeGame.onLoad awaits the same memoized future).
  static const Duration _maxAssetWait = Duration(seconds: 6);
  // Beat at 100% / "GO!" before leaving, so the bar visibly completes.
  static const Duration _goBeat = Duration(milliseconds: 150);
  // Progress the bar holds at while the assets are still decoding.
  static const double _holdProgress = 0.9;
  // How often the tip rotates.
  static const Duration _tipRotation = Duration(milliseconds: 2600);

  /// Stage milestones — each step drives the status label. Pairs are
  /// (fractional progress, status label). The bar runs to [_holdProgress]
  /// over [_minDuration] and completes when the assets are ready; the label
  /// is picked by finding the largest stage we've crossed.
  static const List<_Stage> _stages = [
    _Stage(0.00, 'Initializing flight systems'),
    _Stage(0.30, 'Arming weapons'),
    _Stage(0.60, 'Scanning for hostiles'),
    _Stage(_holdProgress, 'Clear for launch'),
    _Stage(1.00, 'Go!'),
  ];

  static const List<String> _tips = [
    'Chain kills without taking a hit to climb the ×4 combo.',
    'Skim enemy fire to graze. Grazes fill the Overdrive meter.',
    'Full Overdrive: tap it for a piercing beam and double score.',
    'Wipe a whole formation fast for a bonus and a pickup.',
    'Every boss attack telegraphs. Watch the windup, then move.',
    'Pick an upgrade after each clear. It stacks for the run.',
    'Hangar upgrades are permanent. Spend credits between runs.',
    'Blitz gives you three minutes. Score everything.',
    'Cruise: enemies hold fire. Learn the patterns.',
    'Knife Edge: one hit ends the run. Fly clean.',
    'Drag, D-pad, joystick or keypad: pick yours in Settings.',
    'Pause anytime from the HUD. The clock holds with you.',
  ];

  late final AnimationController _progressController;

  final Random _random = Random();

  int _tipIndex = 0;
  bool _navigated = false;

  /// Brand-new player: no theatre, straight into the game.
  late final bool _skipTheatre = FirstRunService.instance.isFirstGame;

  /// Flips when the sprite preload settles (or times out).
  final ValueNotifier<bool> _assetsReady = ValueNotifier(false);
  bool _floorDone = false;

  /// This level's best score and stars, from this device.
  StageProgressRow? _record;

  @override
  void initState() {
    super.initState();

    // Runs 0 -> [_holdProgress] over the floor; the last stretch to 100%
    // is shown once the assets are ready (see [_displayProgress]).
    _progressController = AnimationController(
      vsync: this,
      duration: Duration(
        milliseconds: (_minDuration.inMilliseconds / _holdProgress).round(),
      ),
      upperBound: _holdProgress,
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          setState(() => _floorDone = true);
          _maybeGo();
        }
      });

    _tipIndex = _random.nextInt(_tips.length);

    // Cycle tips while the progress bar fills.
    _scheduleTipRotation();

    // Warm any singletons that are cheap to touch. Audio is preloaded in
    // main(); this just guarantees the instance is alive before gameplay.
    AudioService();

    // Decode the gameplay sprite atlas into Flame's image cache. The loader
    // waits for it (capped); CosmoStrikeGame.onLoad awaits the same memoized
    // future, so the game never races a slow decode either way.
    final preload = GameAssets.preload();
    if (_skipTheatre) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _goToGame());
      return;
    }
    unawaited(
      preload
          .timeout(_maxAssetWait)
          .catchError((Object _) {})
          .whenComplete(() {
        if (!mounted) return;
        _assetsReady.value = true;
        _maybeGo();
      }),
    );

    unawaited(_loadRecord());

    // Kick off the visual progress AFTER the first frame so the entrance
    // animations get a clean start.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _progressController.forward();
    });
  }

  Future<void> _loadRecord() async {
    final row = await GetIt.I<AppDatabase>().stageProgressDao.getStage(widget.startLevel);
    if (mounted && row != null) setState(() => _record = row);
  }

  /// A tap means "I've read it": the bar runs out and the flight starts as
  /// soon as the art is ready.
  void _skip() {
    if (_floorDone) return;
    _progressController.animateTo(_holdProgress, duration: const Duration(milliseconds: 120));
  }

  /// Leaves once the polish floor has run AND the assets are ready.
  void _maybeGo() {
    if (!_floorDone || !_assetsReady.value || _navigated || !mounted) return;
    Future.delayed(_goBeat, _goToGame);
  }

  /// What the bar and status show: the floor animation, held at
  /// [_holdProgress] until the assets are ready, then complete.
  double get _displayProgress =>
      _floorDone && _assetsReady.value ? 1.0 : _progressController.value;

  void _scheduleTipRotation() {
    Future.delayed(_tipRotation, () {
      if (!mounted || _navigated) return;
      setState(() {
        _tipIndex = (_tipIndex + 1) % _tips.length;
      });
      _scheduleTipRotation();
    });
  }

  void _goToGame() {
    if (_navigated || !mounted) return;
    _navigated = true;
    context.pushReplacement(AppRoutes.game, extra: widget.startLevel);
  }

  @override
  void dispose() {
    _progressController.dispose();
    _assetsReady.dispose();
    super.dispose();
  }

  String _statusFor(double progress) {
    // Largest stage whose threshold has been crossed.
    var label = _stages.first.label;
    for (final stage in _stages) {
      if (progress >= stage.threshold) label = stage.label;
    }
    return label;
  }

  @override
  Widget build(BuildContext context) {
    if (_skipTheatre) return const ColoredBox(color: CsColors.bg);
    // Active mode = the player's settings choice unless a tournament
    // override is staged on the context (set before they tapped Play).
    final tournamentMode = context
        .select<TournamentContextCubit, GameMode?>((c) => c.state.mode);
    final settingsMode =
        context.select<GameSettingsCubit, GameMode>((c) => c.state.gameMode);
    final activeMode = tournamentMode ?? settingsMode;
    final isOverride = activeMode != settingsMode;
    final isDaily =
        context.select<TournamentContextCubit, bool>((c) => c.state.isDailyRun);
    final controls = ControlSettingsService.instance.value.scheme;

    return PopScope(
      // Allow Android back to bail out to Home — there's no game state
      // to protect yet. _navigated guards against double navigation.
      canPop: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _skip,
        child: CsScaffold(
          title: isDaily ? 'Daily run' : 'Mission briefing',
          trailing: [
            CsLabel('Level {level} / {sector}'.trf({
              'level': widget.startLevel.toString().padLeft(2, '0'),
              'sector': titleCaseName(CampaignCatalog.biomeNameFor(widget.startLevel)).tr,
            })),
          ],
          body: MissionBriefing(
            level: widget.startLevel,
            mode: activeMode,
            controlsLabel: controls.label,
            bestScore: _record?.bestScore ?? 0,
            stars: _record?.stars ?? 0,
            daily: isDaily,
            cupMode: isOverride,
            bottom: _buildStatus(),
          ),
        ),
      ),
    );
  }

  // ---- BOTTOM: the ship flies along the loading bar, with a tip under it ----

  Widget _buildStatus() {
    final cs = context.cs;
    final t = cs.type;
    // Looked up once: the bar below rebuilds every frame.
    final labels = {for (final s in _stages) s.label: s.label.tr};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedBuilder(
          animation: Listenable.merge([_progressController, _assetsReady]),
          child: CsFlight(dot: cs(1.6)),
          builder: (context, ship) {
            final p = _displayProgress;
            final status = labels[_statusFor(p)]!;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Align(alignment: Alignment(p * 2 - 1, 0), child: ship),
                SizedBox(height: cs(6)),
                CsProgressLine(value: p, gradient: CsGradients.prism, animate: false),
                SizedBox(height: cs(10)),
                Row(children: [
                  Expanded(
                    child: Text(
                      status.toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.mono(11, em: 0.16, color: CsColors.ink),
                    ),
                  ),
                  SizedBox(width: cs(12)),
                  Text(
                    '${(p * 100).round().toString().padLeft(2, '0')}%',
                    style: t.mono(11, color: CsColors.ink).copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ]),
              ],
            );
          },
        ),
        SizedBox(height: cs(6)),
        // Rotating tip with a short fade; the fixed height stops jumps.
        SizedBox(
          height: cs(20),
          child: AnimatedSwitcher(
            duration: CsMotion.slow,
            layoutBuilder: (current, _) =>
                Align(alignment: Alignment.centerLeft, child: current),
            child: Text(
              _tips[_tipIndex].tr,
              key: ValueKey<int>(_tipIndex),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: t.body,
            ),
          ),
        ),
      ],
    );
  }
}

class _Stage {
  final double threshold;
  final String label;
  const _Stage(this.threshold, this.label);
}
