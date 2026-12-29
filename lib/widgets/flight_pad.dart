import 'dart:math' as math;

import 'package:cosmo_strike_flutter_app/l10n/tr.dart';
import 'package:cosmo_strike_flutter_app/models/control_settings.dart';
import 'package:cosmo_strike_flutter_app/services/analytics/run_session.dart';
import 'package:cosmo_strike_flutter_app/ui/cs.dart';
import 'package:material_ui/material_ui.dart';

/// The on-screen D-pad, joystick or keypad. Raw pointers, not gestures: it
/// answers on touch-down, several fingers can hold different keys, and a lost
/// or cancelled finger always lets go.
class FlightPad extends StatefulWidget {
  const FlightPad({
    super.key,
    required this.settings,
    required this.onDirection,
    required this.onTrigger,
    required this.onMissile,
  });

  final ControlSettings settings;

  /// Direction, length ≤ 1 (times the speed setting); zero when let go.
  final ValueChanged<Offset> onDirection;

  /// Keypad "5" held / let go, with manual fire.
  final ValueChanged<bool> onTrigger;

  /// Keypad "5" pressed while the guns fire by themselves.
  final VoidCallback onMissile;

  /// The key (1-9) under [at] on a keypad of side [side]. Outside the pad the
  /// nearest key counts, so a thumb sliding off keeps flying.
  static int keyAt(Offset at, double side) {
    int cell(double v) => (v / side * 3).floor().clamp(0, 2);
    return cell(at.dy) * 3 + cell(at.dx) + 1;
  }

  static Offset keyDirection(int key) => key == 5
      ? Offset.zero
      : Offset(((key - 1) % 3 - 1).toDouble(), ((key - 1) ~/ 3 - 1).toDouble());

  /// Snaps to eight directions with a small dead middle.
  static Offset eightWay(Offset v) {
    if (v.distance < .22) return Offset.zero;
    final step = (v.direction / (math.pi / 4)).round() * math.pi / 4;
    return Offset.fromDirection(step);
  }

  @override
  State<FlightPad> createState() => _FlightPadState();
}

class _FlightPadState extends State<FlightPad> {
  /// Fingers on the pad, oldest first.
  final Map<int, Offset> _touches = {};
  Offset _dir = Offset.zero;
  Set<int> _keys = const {};

  ControlScheme get _scheme => widget.settings.scheme;

  @override
  void didUpdateWidget(FlightPad old) {
    super.didUpdateWidget(old);
    if (old.settings != widget.settings) {
      _touches.clear();
      _apply(rebuild: false);
    }
  }

  @override
  void dispose() {
    _touches.clear();
    _apply(rebuild: false);
    super.dispose();
  }

  void _down(PointerDownEvent e) {
    _touches[e.pointer] = e.localPosition;
    RunSession.current?.markFirstInput(_scheme.name);
    _apply();
  }

  void _move(PointerMoveEvent e) {
    if (!_touches.containsKey(e.pointer)) return;
    _touches[e.pointer] = e.localPosition;
    _apply();
  }

  void _up(PointerEvent e) {
    if (_touches.remove(e.pointer) != null) _apply();
  }

  void _apply({bool rebuild = true}) {
    final side = widget.settings.padSize;
    var dir = Offset.zero;
    var keys = const <int>{};
    if (_touches.isNotEmpty) {
      if (_scheme == ControlScheme.keypad) {
        keys = {for (final at in _touches.values) FlightPad.keyAt(at, side)};
        for (final k in keys) {
          dir += FlightPad.keyDirection(k);
        }
        if (dir.distance > 0) dir /= dir.distance;
      } else {
        dir = (_touches.values.last - Offset(side / 2, side / 2)) / (side / 2);
        if (_scheme == ControlScheme.dpad) {
          dir = FlightPad.eightWay(dir);
        } else if (dir.distance > 1) {
          dir /= dir.distance;
        }
      }
    }

    final fireWas = _keys.contains(5), fire = keys.contains(5);
    final turned = dir != _dir;
    final clicked = _scheme.isDigital &&
        (turned && dir != Offset.zero || keys.difference(_keys).isNotEmpty);
    void set() {
      _dir = dir;
      _keys = keys;
    }

    rebuild ? setState(set) : set();
    if (turned) {
      final v = dir * widget.settings.padSpeed;
      widget.onDirection(v.distance > 1 ? v / v.distance : v);
    }
    if (fire != fireWas) {
      if (widget.settings.autoFire) {
        if (fire) widget.onMissile();
      } else {
        widget.onTrigger(fire);
      }
    }
    if (clicked && rebuild) CsHaptic.selection.play();
  }

  @override
  Widget build(BuildContext context) {
    final side = widget.settings.padSize;
    final held = _touches.isNotEmpty;
    final fireLabel = widget.settings.autoFire ? 'MSL'.tr : 'FIRE'.tr;
    return Semantics(
      label: '{controls} steering'.trf({'controls': _scheme.label.tr}),
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _down,
        onPointerMove: _move,
        onPointerUp: _up,
        onPointerCancel: _up,
        child: RepaintBoundary(
          child: Opacity(
            opacity: held ? 1 : widget.settings.opacity,
            child: TweenAnimationBuilder<Offset>(
              // The stick follows the thumb 1:1 and springs home.
              tween: Tween(end: _dir),
              duration: held || CsReduceMotion.of(context)
                  ? Duration.zero
                  : CsMotion.release,
              curve: CsMotion.springSoft,
              builder: (_, stick, _) => CustomPaint(
                size: Size.square(side),
                painter: FlightPadPainter(
                  scheme: _scheme,
                  direction: _scheme == ControlScheme.joystick ? stick : _dir,
                  keys: _keys,
                  fireLabel: fireLabel,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Draws a pad, both the live one and the picture on the controls screen.
class FlightPadPainter extends CustomPainter {
  const FlightPadPainter({
    required this.scheme,
    this.direction = Offset.zero,
    this.keys = const {},
    this.fireLabel,
    this.inverted = false,
  });

  final ControlScheme scheme;
  final Offset direction;
  final Set<int> keys;

  /// Small word under the keypad's 5.
  final String? fireLabel;

  /// On a filled (selected) card.
  final bool inverted;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final ink = Paint()..color = inverted ? CsColors.onLight : CsColors.ink;
    final panel = Paint()..color = inverted ? CsColors.ink : CsColors.raised;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = inverted ? CsColors.onLight : CsColors.ink;
    switch (scheme) {
      case ControlScheme.drag:
        return;
      case ControlScheme.dpad:
        final arm = s * .36, r = Radius.circular(s * .05);
        final a = (s - arm) / 2;
        canvas.drawPath(
          Path.combine(
            PathOperation.union,
            Path()..addRRect(RRect.fromRectAndRadius(Rect.fromLTWH(a, 0, arm, s), r)),
            Path()..addRRect(RRect.fromRectAndRadius(Rect.fromLTWH(0, a, s, arm), r)),
          ),
          ink,
        );
        final mid = Offset(s / 2, s / 2);
        for (final d in const [Offset(0, -1), Offset(0, 1), Offset(-1, 0), Offset(1, 0)]) {
          final on = d.dx * direction.dx + d.dy * direction.dy > .5;
          final c = mid + d * (s * .345);
          if (on) {
            canvas.drawRRect(
                RRect.fromRectAndRadius(
                    Rect.fromCenter(center: c, width: arm * .82, height: arm * .72), r),
                panel);
          }
          // A pixel arrow: rows of 1, 3 and 5 dots.
          final dot = s * .026;
          final p = on ? ink : panel;
          for (var row = 0; row < 3; row++) {
            for (var i = -row; i <= row; i++) {
              final along = d * (dot * (1 - row));
              final across = Offset(d.dy.abs(), d.dx.abs()) * (dot * i);
              canvas.drawRect(
                  Rect.fromCenter(center: c + along + across, width: dot * .92, height: dot * .92),
                  p);
            }
          }
        }
        canvas.drawRRect(
            RRect.fromRectAndRadius(
                Rect.fromCenter(center: mid, width: s * .17, height: s * .17),
                Radius.circular(s * .03)),
            panel);
      case ControlScheme.joystick:
        final mid = Offset(s / 2, s / 2), nub = s * .26;
        canvas
          ..drawCircle(mid, s / 2 - 1, panel)
          ..drawCircle(mid, s / 2 - 1, line)
          ..drawCircle(mid + direction * (s / 2 - nub - 3), nub, ink);
      case ControlScheme.keypad:
        final gap = s * .035, key = (s - gap * 2) / 3;
        for (var k = 1; k <= 9; k++) {
          final rect = RRect.fromRectAndRadius(
              Rect.fromLTWH((k - 1) % 3 * (key + gap), (k - 1) ~/ 3 * (key + gap), key, key),
              Radius.circular(s * .04));
          // The five main keys are filled; a held key swaps its inks.
          final filled = (k.isEven || k == 5) != keys.contains(k);
          canvas.drawRRect(rect, filled ? ink : panel);
          canvas.drawRRect(rect.deflate(.75), line);
          final word = k == 5 ? fireLabel : null;
          final color = filled ? panel.color : ink.color;
          _text(canvas, '$k', rect.center.translate(0, word == null ? 0 : -key * .12),
              key * .42, color);
          if (word != null) {
            _text(canvas, word, rect.center.translate(0, key * .27), key * .2, color);
          }
        }
    }
  }

  static void _text(Canvas canvas, String text, Offset center, double size, Color color) {
    final p = TextPainter(
      text: TextSpan(
          text: text,
          style: TextStyle(
              fontFamily: 'JetBrainsMono',
              fontSize: size,
              height: 1,
              fontWeight: FontWeight.w800,
              color: color)),
      textDirection: TextDirection.ltr,
    )..layout();
    p.paint(canvas, center - Offset(p.width / 2, p.height / 2));
    p.dispose();
  }

  @override
  bool shouldRepaint(FlightPadPainter old) =>
      old.scheme != scheme ||
      old.direction != direction ||
      old.keys != keys ||
      old.fireLabel != fireLabel ||
      old.inverted != inverted;
}

/// Hold to shoot, for manual fire.
class FireButton extends StatefulWidget {
  const FireButton({super.key, required this.onHeld});
  final ValueChanged<bool> onHeld;

  static double sizeFor(CsLayout cs) => cs(76).clamp(68.0, 100.0);

  @override
  State<FireButton> createState() => _FireButtonState();
}

class _FireButtonState extends State<FireButton> {
  final Set<int> _fingers = {};

  void _set(int pointer, bool down) {
    final was = _fingers.isNotEmpty;
    down ? _fingers.add(pointer) : _fingers.remove(pointer);
    if (_fingers.isNotEmpty == was) return;
    setState(() {});
    widget.onHeld(!was);
    if (!was) CsHaptic.selection.play();
  }

  @override
  void dispose() {
    if (_fingers.isNotEmpty) widget.onHeld(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final side = FireButton.sizeFor(cs);
    final held = _fingers.isNotEmpty;
    return Semantics(
      button: true,
      label: 'Fire'.tr,
      excludeSemantics: true,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) => _set(e.pointer, true),
        onPointerUp: (e) => _set(e.pointer, false),
        onPointerCancel: (e) => _set(e.pointer, false),
        child: Container(
          width: side,
          height: side,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: held ? CsColors.ink : CsColors.raised,
            border: Border.all(color: CsColors.ink, width: 1.5),
          ),
          child: Text('FIRE'.tr,
              style: cs.type.mono(14,
                  em: .06,
                  color: held ? CsColors.onLight : CsColors.ink,
                  weight: FontWeight.w800)),
        ),
      ),
    );
  }
}
