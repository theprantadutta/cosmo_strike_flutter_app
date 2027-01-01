import 'dart:async';
import 'dart:math' as math;

import 'package:cosmo_strike_flutter_app/l10n/tr.dart';
import 'package:cosmo_strike_flutter_app/models/control_settings.dart';
import 'package:cosmo_strike_flutter_app/presentation/bloc/game/game_settings_cubit.dart';
import 'package:cosmo_strike_flutter_app/services/analytics/analytics_facade.dart';
import 'package:cosmo_strike_flutter_app/services/control_settings_service.dart';
import 'package:cosmo_strike_flutter_app/ui/cs.dart';
import 'package:cosmo_strike_flutter_app/widgets/flight_pad.dart';
import 'package:flutter/scheduler.dart';
import 'package:get_it/get_it.dart';
import 'package:material_ui/material_ui.dart';

/// Pick how to fly: four cards, then a safe place to try and adjust them.
/// Opened from Settings, from Pause (the run waits) and once after the first
/// run. Nothing changes until the player keeps it.
class FlightControlsScreen extends StatefulWidget {
  const FlightControlsScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(context).push(
        PageRouteBuilder<void>(
          transitionDuration: CsMotion.base,
          reverseTransitionDuration: CsMotion.fast,
          pageBuilder: (_, _, _) => const FlightControlsScreen(),
          transitionsBuilder: (_, a, _, child) =>
              FadeTransition(opacity: a, child: child),
        ),
      );

  @override
  State<FlightControlsScreen> createState() => _FlightControlsScreenState();
}

class _FlightControlsScreenState extends State<FlightControlsScreen> {
  final _service = ControlSettingsService.instance;
  late ControlSettings _draft = _service.value;
  bool _trying = false;

  void _pick(ControlScheme scheme) => setState(() {
        _draft = _draft.copyWith(
          scheme: scheme,
          // The middle is only a place for a pad.
          placement: scheme == ControlScheme.drag &&
                  _draft.placement == DPadPosition.bottomCenter
              ? DPadPosition.bottomLeft
              : _draft.placement,
        );
      });

  Future<void> _keep() async {
    final kept = _draft;
    unawaited(_service.save(kept));
    // The old synced setting follows along, for other devices.
    if (GetIt.I.isRegistered<GameSettingsCubit>()) {
      final cubit = GetIt.I<GameSettingsCubit>();
      unawaited(cubit.setDPadEnabled(kept.scheme.hasPad));
      if (kept.scheme.hasPad) unawaited(cubit.setDPadPosition(kept.placement));
    }
    if (GetIt.I.isRegistered<AnalyticsFacade>()) {
      GetIt.I<AnalyticsFacade>().trackSettingChanged(
          settingName: 'control_scheme', value: kept.scheme.name);
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return PopScope(
      canPop: !_trying,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _trying = false);
      },
      child: CsScaffold(
        title: _trying ? 'Try {controls}'.trf({'controls': _draft.scheme.label.tr}) : 'Choose your controls',
        trailing: [
          _trying
              ? _keepButton(CsButtonSize.small)
              : const CsLabel('Change anytime'),
        ],
        onBack: () => Navigator.of(context).maybePop(),
        body: Padding(
          padding: EdgeInsets.only(top: cs(16)),
          child: _trying ? _tryIt(cs) : _choose(cs),
        ),
      ),
    );
  }

  Widget _keepButton([CsButtonSize size = CsButtonSize.regular]) =>
      CsButton.primary(
        size: size,
        label: _draft.scheme == _service.value.scheme
            ? 'Keep {controls}'.trf({'controls': _draft.scheme.label.tr})
            : 'Use {controls}'.trf({'controls': _draft.scheme.label.tr}),
        trailingIcon: Symbols.chevron_right_rounded,
        onPressed: _keep,
      );

  Widget _choose(CsLayout cs) {
    final fire = _draft.autoFire
        ? 'Auto-fire is on.'.tr
        : _draft.scheme == ControlScheme.keypad
            ? 'Hold 5 to fire.'.tr
            : 'Hold FIRE to shoot.'.tr;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final s in ControlScheme.values) ...[
                if (s != ControlScheme.drag) SizedBox(width: cs(14)),
                Expanded(
                  child: _SchemeCard(
                    scheme: s,
                    selected: s == _draft.scheme,
                    onTap: () => _pick(s),
                  ),
                ),
              ],
            ],
          ),
        ),
        SizedBox(height: cs(16)),
        Row(
          children: [
            Expanded(
              child: Text('${_draft.scheme.help.tr} $fire',
                  // Two sentences: in Arabic the second follows on the left.
                  textDirection: Tr.sentenceDirection,
                  textAlign: TextAlign.left,
                  maxLines: 2, style: cs.type.body.copyWith(color: CsColors.ink)),
            ),
            SizedBox(width: cs(16)),
            CsButton.secondary(
                label: 'Try it', onPressed: () => setState(() => _trying = true)),
            SizedBox(width: cs(12)),
            _keepButton(),
          ],
        ),
      ],
    );
  }

  Widget _tryIt(CsLayout cs) {
    final d = _draft, scheme = d.scheme;
    void set(ControlSettings next) => setState(() => _draft = next);

    Widget option(String label, Widget child) => Padding(
          padding: EdgeInsets.only(bottom: cs(9)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
          CsLabel(label),
          SizedBox(height: cs(4)),
          FittedBox(fit: BoxFit.scaleDown, child: child),
        ],
          ),
        );
    Widget slider(String label, double value, (double, double) range,
            ControlSettings Function(double) change) =>
        SizedBox(
          height: math.max(36, cs(40)),
          child: Row(
            children: [
              SizedBox(
                  width: cs(122),
                  child: CsLabel('${label.tr} ${(value * 100).round()}%')),
              Expanded(
                child: Slider(
                  value: value.clamp(range.$1, range.$2),
                  min: range.$1,
                  max: range.$2,
                  divisions: ((range.$2 - range.$1) * 20).round(),
                  semanticFormatterCallback: (v) =>
                      '{label} {n} percent'.trf({'label': label.tr, 'n': (v * 100).round()}),
                  onChanged: (v) => set(change(v)),
                ),
              ),
            ],
          ),
        );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: cs(260),
          child: CsScrollHint(child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      option(
                        'Guns',
                        CsSegmented<bool>(
                          segments: const {true: 'Auto', false: 'Manual'},
                          selected: d.autoFire,
                          onChanged: (v) => set(d.copyWith(autoFire: v)),
                        ),
                      ),
                      option(
                        scheme.hasPad ? 'Pad' : 'Buttons',
                        CsSegmented<DPadPosition>(
                          segments: scheme.hasPad
                              ? {for (final p in DPadPosition.values) p: p.displayName}
                              : const {
                                  DPadPosition.bottomRight: 'Left',
                                  DPadPosition.bottomLeft: 'Right',
                                },
                          selected: d.placement,
                          onChanged: (v) => set(d.copyWith(placement: v)),
                        ),
                      ),
                      slider(
                          scheme.isDigital ? 'Speed' : 'Response',
                          scheme.hasPad ? d.padSpeed : d.sensitivity,
                          scheme.isDigital
                              ? (ControlSettings.sensitivityRange.$1, 1.0)
                              : ControlSettings.sensitivityRange,
                          (v) => d.copyWith(sensitivity: v)),
                      if (scheme.hasPad) ...[
                        slider('Size', d.size, ControlSettings.sizeRange,
                            (v) => d.copyWith(size: v)),
                        slider('Visible', d.opacity, ControlSettings.opacityRange,
                            (v) => d.copyWith(opacity: v)),
                      ],
                    ],
                  ),
                )),
        ),
        SizedBox(width: cs(20)),
        Expanded(child: FlightTestRange(settings: d)),
      ],
    );
  }
}

class _SchemeCard extends StatelessWidget {
  const _SchemeCard({required this.scheme, required this.selected, required this.onTap});
  final ControlScheme scheme;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final color = selected ? CsColors.onLight : CsColors.ink;
    return Semantics(
      button: true,
      selected: selected,
      label: scheme.label.tr,
      excludeSemantics: true,
      child: CsPressable(
        onTap: onTap,
        haptic: CsHaptic.selection,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: selected ? CsColors.ink : CsColors.raised,
            shape: CsBox(
                side: BorderSide(color: selected ? CsColors.ink : CsColors.lineStrong)),
          ),
          child: Padding(
            padding: EdgeInsets.all(cs(18)),
            child: Column(
              children: [
                Expanded(
                  child: Center(
                    child: AspectRatio(
                      aspectRatio: 1,
                      child: scheme == ControlScheme.drag
                          ? _DragPicture(color: color)
                          : CustomPaint(
                              painter: FlightPadPainter(
                                scheme: scheme,
                                inverted: selected,
                                direction: scheme == ControlScheme.joystick
                                    ? const Offset(.45, -.5)
                                    : Offset.zero,
                              ),
                            ),
                    ),
                  ),
                ),
                SizedBox(height: cs(12)),
                FittedBox(
                  child: Text(scheme.label.tr.caps,
                      style: cs.type.mono(19, em: .04, color: color, weight: FontWeight.w800)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DragPicture extends StatelessWidget {
  const _DragPicture({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (_, box) {
          final dot = box.maxWidth / 30;
          return Stack(
            children: [
              for (var i = 0; i < 4; i++)
                Positioned(
                  left: dot * (1 + i * 2.2),
                  top: dot * (21 - i * 1.4),
                  child: ColoredBox(color: color, child: SizedBox.square(dimension: dot)),
                ),
              Positioned(
                right: 0,
                top: dot * 8,
                child: CsPixelArt(CsPixelArt.ship, dot: dot, tint: color),
              ),
            ],
          );
        },
      );
}

/// An empty sky with the ship in it: nothing here can hurt, score or be lost.
class FlightTestRange extends StatefulWidget {
  const FlightTestRange({super.key, required this.settings});
  final ControlSettings settings;

  @override
  State<FlightTestRange> createState() => FlightTestRangeState();
}

@visibleForTesting
class FlightTestRangeState extends State<FlightTestRange>
    with SingleTickerProviderStateMixin {
  static const Size _ship = Size(56, 36);
  static const double _speed = 300;

  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  Size _area = Size.zero;
  Offset? ship;
  Offset _dir = Offset.zero;
  bool _trigger = false;
  double _cooldown = 0;
  final List<Offset> shots = [];

  @override
  void initState() {
    super.initState();
    _ticker.start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _tick(Duration now) {
    final dt = math.min(.05, (now - _last).inMicroseconds / 1e6);
    _last = now;
    final at = ship;
    if (at == null || _area.isEmpty) return;
    final moved = _clamp(at + _dir * (_speed * dt));
    _cooldown -= dt;
    final fire = (widget.settings.autoFire || _trigger) && _cooldown <= 0;
    if (moved == at && !fire && shots.isEmpty) return;
    setState(() {
      ship = moved;
      for (var i = 0; i < shots.length; i++) {
        shots[i] += Offset(480 * dt, 0);
      }
      shots.removeWhere((s) => s.dx > _area.width);
      if (fire) {
        shots.add(moved + Offset(_ship.width / 2, 0));
        _cooldown = .28;
      }
    });
  }

  Offset _clamp(Offset p) => Offset(
      p.dx.clamp(_ship.width / 2, math.max(_ship.width / 2, _area.width - _ship.width / 2)),
      p.dy.clamp(_ship.height / 2, math.max(_ship.height / 2, _area.height - _ship.height / 2)));

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final s = widget.settings;
    return LayoutBuilder(builder: (_, box) {
      _area = box.biggest;
      final at = ship = _clamp(ship ?? Offset(_area.width * .4, _area.height * .3));
      return ClipRect(
        child: DecoratedBox(
          decoration: const ShapeDecoration(
              shape: CsBox(side: BorderSide(color: CsColors.lineStrong))),
          child: Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanUpdate: s.scheme == ControlScheme.drag
                      ? (d) => setState(() =>
                          ship = _clamp(ship! + d.delta * (1.3 * s.sensitivity)))
                      : null,
                ),
              ),
              for (final shot in shots)
                Positioned(
                  left: shot.dx,
                  top: shot.dy - 4,
                  child: const IgnorePointer(
                    child: ColoredBox(color: CsColors.ink, child: SizedBox(width: 24, height: 8)),
                  ),
                ),
              Positioned(
                left: at.dx - _ship.width / 2,
                top: at.dy - _ship.height / 2,
                child: const IgnorePointer(
                  child: CsPixelArt('assets/game/player/flight_ship.png', dot: 4),
                ),
              ),
              if (s.scheme.hasPad)
                Align(
                  alignment: padAlignment(s.placement),
                  child: Padding(
                    padding: EdgeInsets.all(cs(14)),
                    child: FlightPad(
                      settings: s,
                      onDirection: (d) => _dir = d,
                      onTrigger: (on) => _trigger = on,
                      onMissile: () {},
                    ),
                  ),
                ),
              if (!s.autoFire && s.scheme != ControlScheme.keypad)
                Align(
                  alignment: s.actionsOnLeft ? Alignment.bottomLeft : Alignment.bottomRight,
                  child: Padding(
                    padding: EdgeInsets.all(cs(14)),
                    child: FireButton(onHeld: (on) => _trigger = on),
                  ),
                ),
            ],
          ),
        ),
      );
    });
  }
}

Alignment padAlignment(DPadPosition p) => switch (p) {
      DPadPosition.bottomLeft => Alignment.bottomLeft,
      DPadPosition.bottomCenter => Alignment.bottomCenter,
      DPadPosition.bottomRight => Alignment.bottomRight,
    };
