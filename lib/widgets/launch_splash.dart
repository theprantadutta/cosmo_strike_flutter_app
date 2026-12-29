import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import '../l10n/tr.dart';

import '../ui/cs.dart';

/// The start of the game, drawn over everything while it loads: the ship on
/// the left, the name, a loading bar and a tip on the right.
///
/// Phones only allow a centred picture on their own launch screen, so that one
/// shows just the ship ([_dot] a dot, in the middle). This takes over from the
/// same picture and flies the ship to its place. When Home is ready the ship
/// dashes off and the LCD breaks up, block by block, onto Home.
///
/// State is static because it lives through two `runApp` calls: the bare one
/// main.dart starts with, and the real app.
class LaunchSplash extends StatefulWidget {
  const LaunchSplash({super.key});

  static final ValueNotifier<({double value, String message})> _progress =
      ValueNotifier((value: 0, message: 'Switching on'));
  static final ValueNotifier<bool> _over = ValueNotifier(false);

  /// Seconds shown so far. Counts frames, not time: a phone too busy loading to
  /// draw must not skip the entrance.
  static double _shownFor = 0;
  static Completer<void> _gone = Completer<void>();
  static bool _leaving = false;

  /// How far the bar is drawn.
  static double _bar = 0;

  /// What is loading now; [value] 0..1 never goes back.
  static void report(double value, String message) => _progress.value = (
        value: math.max(value, _progress.value.value),
        message: message.replaceAll('…', ''),
      );

  /// The first real screen is there: finish the picture and clear it away.
  static void leave() {
    if (_over.value) return;
    report(1, 'Ready');
    _leaving = true;
  }

  /// Takes it down at once (an error has to be seen).
  static void skip() {
    _over.value = true;
    if (!_gone.isCompleted) _gone.complete();
  }

  /// Completes when it is off the screen, or soon if it was never on it.
  static Future<void> get gone =>
      _gone.future.timeout(const Duration(seconds: 4), onTimeout: () {});

  @visibleForTesting
  static void reset() {
    _progress.value = (value: 0, message: 'Switching on');
    _over.value = false;
    _leaving = false;
    _bar = 0;
    _gone = Completer<void>();
    _shownFor = 0;
  }

  /// [child] with the splash on top for as long as it is needed.
  static Widget over(Widget child) => Stack(
        fit: StackFit.expand,
        children: [
          child,
          ValueListenableBuilder(
            valueListenable: _over,
            builder: (_, over, _) => over ? const SizedBox.shrink() : const LaunchSplash(),
          ),
        ],
      );

  @override
  State<LaunchSplash> createState() => _LaunchSplashState();
}

/// Same as the native launch pictures (tools/retro/build_brand.py).
const double _dot = 7;
const int _cols = 21, _rows = 15;

/// The logo's hull as x, y, width runs on its grid.
const _hull = [
  4, 0, 9, 2, 1, 15, 4, 2, 4, 5, 3, 8, 2, 4, 8, 12, 4, 3, 0, 5, 10, 13, 5, 4, //
  2, 6, 18, 3, 7, 18, 2, 8, 18, 0, 9, 17, 2, 10, 13, 5, 11, 8, 4, 12, 4, 2, 13,
  15, 4, 14, 9,
];

const _tips = [
  'Fly close to bullets to charge Overdrive',
  'Solid badges are good. Open spikes are not',
  'Clear a whole formation for a bonus',
  'Try the Keypad: 2 4 6 8 to fly, 5 to fire',
  'Keep hitting to raise your score chain',
];

class _LaunchSplashState extends State<LaunchSplash> with SingleTickerProviderStateMixin {
  /// The ship waits in the middle until the phone's own picture is gone.
  static const _wait = .3, _fly = .45;

  /// Long enough to read the name; most phones load for longer anyway.
  static const _least = 1.7;
  static const _exit = .56;

  late final Ticker _ticker = createTicker(_tick);
  final _time = ValueNotifier<double>(LaunchSplash._shownFor);
  double _shown = LaunchSplash._bar;
  Duration _last = Duration.zero;
  double? _exitAt;

  /// Static: the same tip through both `runApp` calls.
  static final _tip = _tips[DateTime.now().second % _tips.length];

  @override
  void initState() {
    super.initState();
    _ticker.start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  void _tick(Duration at) {
    final step = ((at - _last).inMicroseconds / 1e6).clamp(0.0, .05);
    _last = at;
    final t = LaunchSplash._shownFor += step;
    final still = CsReduceMotion.of(context, listen: false);
    // The bar follows the real steps, but never jumps.
    final goal = LaunchSplash._progress.value.value;
    LaunchSplash._bar = _shown = math.min(goal, _shown + step * 1.8);
    if (_exitAt == null && LaunchSplash._leaving && t >= _least && _shown >= 1) _exitAt = t;
    _time.value = t;
    if (_exitAt != null && (still || t - _exitAt! >= _exit)) LaunchSplash.skip();
  }

  static double _phase(double t, double from, double to) => ((t - from) / (to - from)).clamp(0, 1);

  @override
  Widget build(BuildContext context) {
    final still = CsReduceMotion.of(context);
    return MediaQuery.withNoTextScaling(
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: DefaultTextStyle(
          style: const TextStyle(decoration: TextDecoration.none),
          child: LayoutBuilder(builder: (context, box) {
            final size = box.biggest;
            final cs = context.cs;
            final safe = MediaQuery.paddingOf(context);
            final dot = math.min(size.width * .33 / _cols, size.height * .44 / _rows);
            final ground = (cs(4)).roundToDouble();
            return ValueListenableBuilder(
              valueListenable: _time,
              builder: (context, now, _) {
                final t = still ? 99.0 : now;
                final out = _exitAt == null ? 0.0 : now - _exitAt!;
                final fly = Curves.easeInOutCubic.transform(_phase(t, _wait, _wait + _fly));
                final d = _dot + (dot - _dot) * fly;
                final middle = Offset(
                  size.width * (.5 - .235 * fly),
                  size.height * (.5 - .05 * fly),
                );
                // Dip back two dots, then go. Whole dots only.
                final go = _phase(out, .09, .42);
                final dash = (-2 * _phase(out, 0, .09) + go * go * size.width / d).floorToDouble() * d;
                final lit = _phase(t, _wait, _wait + .25);
                final bar = LaunchSplash._progress.value;

                Widget scene = ColoredBox(
                  color: const LcdColor(LcdToken.paper),
                  child: Stack(children: [
                    // The screen lights up around the ship.
                    Positioned.fill(
                      child: Opacity(
                        opacity: (lit * 4).floor() / 4,
                        child: const RepaintBoundary(
                          child: Stack(fit: StackFit.expand, children: [
                            CustomPaint(painter: CsLcdPanelPainter()),
                            // No stars behind the text.
                            ClipRect(
                              clipper: _WipeClip(.49),
                              child: CustomPaint(painter: CsLcdPanelPainter(stars: true)),
                            ),
                          ]),
                        ),
                      ),
                    ),
                    Positioned(
                      left: still ? 0.0 : -((t * 10).floor() % 60) * ground,
                      right: -60 * ground,
                      bottom: -cs(30) - ((1 - _phase(t, _wait, _wait + .4)) * 30).floor() * ground,
                      height: cs(118),
                      child: CsPixelGround(dot: ground),
                    ),
                    if (t > _wait) ...[
                      Positioned(
                        left: safe.left + cs(24),
                        top: safe.top + cs(20),
                        child: _Meter(value: _shown, battery: false),
                      ),
                      Positioned(
                        right: safe.right + cs(24),
                        top: safe.top + cs(20),
                        child: _Meter(value: _shown, battery: true),
                      ),
                    ],
                    Positioned(
                      left: size.width * .51,
                      width: size.width * .42,
                      top: size.height * .1,
                      bottom: size.height * .21,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Flexible(
                            child: _Wipe(
                              value: _phase(t, .5, .85),
                              child: const FittedBox(child: CsHeroWordmark(size: 78)),
                            ),
                          ),
                          SizedBox(height: cs(20)),
                          _Wipe(
                            value: _phase(t, .75, .95),
                            child: Column(children: [
                              Row(children: [
                                Expanded(
                                  child: Text(
                                    bar.message.tr.toUpperCase(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: cs.type.mono(14, em: .06, color: CsColors.ink),
                                  ),
                                ),
                                SizedBox(width: cs(12)),
                                Text(
                                  '${(_shown * 100).floor()}%',
                                  style: cs.type.mono(14, em: .06, color: CsColors.ink),
                                ),
                              ]),
                              SizedBox(height: cs(8)),
                              SizedBox(
                                width: double.infinity,
                                height: cs(13),
                                child: CustomPaint(
                                  painter: CsBlocksPainter(_shown,
                                      on: CsColors.ink, off: const LcdColor(LcdToken.light)),
                                ),
                              ),
                            ]),
                          ),
                          SizedBox(height: cs(14)),
                          _Wipe(
                            value: _phase(t, .95, 1.2),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(mainAxisSize: MainAxisSize.min, children: [
                                Container(
                                  color: CsColors.ink,
                                  padding: EdgeInsets.symmetric(horizontal: cs(6), vertical: cs(3)),
                                  child: Text('TIP'.tr,
                                      style: cs.type.mono(12, em: .1, color: CsColors.onLight)),
                                ),
                                SizedBox(width: cs(9)),
                                Text(_tip.tr, maxLines: 1, style: cs.type.body.copyWith(color: CsColors.ink, fontSize: cs(15.5))),
                              ]),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ]),
                );
                final gone = _phase(out, .09, _exit);
                if (gone > 0) {
                  scene = ClipPath(
                    clipBehavior: Clip.hardEdge,
                    clipper: _Blocks(gone),
                    child: scene,
                  );
                }
                return Semantics(
                  label: 'Space Shooter Classic is loading'.tr,
                  excludeSemantics: true,
                  child: IgnorePointer(
                    // Home is live underneath once it starts to clear.
                    ignoring: _exitAt != null,
                    child: AbsorbPointer(
                      child: Stack(fit: StackFit.expand, children: [
                        scene,
                        CustomPaint(
                          painter: _ShipPainter(
                            middle: middle.translate(dash, 0),
                            dot: d,
                            gap: .1 * fly,
                            beat: t < _wait ? -1 : (still ? 0 : (t / .09).floor()),
                            thrust: out > 0,
                          ),
                        ),
                      ]),
                    ),
                  ),
                );
              },
            );
          }),
        ),
      ),
    );
  }
}

/// Prints [child] from left to right in steps, like a slow LCD.
class _Wipe extends StatelessWidget {
  const _Wipe({required this.value, required this.child});
  final double value;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      ClipRect(clipper: value >= 1 ? null : _WipeClip((value * 12).floor() / 12), child: child);
}

class _WipeClip extends CustomClipper<Rect> {
  const _WipeClip(this.value);
  final double value;

  @override
  Rect getClip(Size size) => Rect.fromLTWH(0, 0, size.width * value, size.height);

  @override
  bool shouldReclip(_WipeClip old) => old.value != value;
}

/// The blocks of the screen still on: they go from left to right, a little out
/// of order.
class _Blocks extends CustomClipper<Path> {
  _Blocks(this.gone);
  final double gone;

  @override
  Path getClip(Size size) {
    const side = 28.0;
    final cols = (size.width / side).ceil(), rows = (size.height / side).ceil();
    final path = Path();
    for (var x = 0; x < cols; x++) {
      for (var y = 0; y < rows; y++) {
        final order = (x * 37 + y * 53 + x * y * 7) % 100 / 100;
        if (gone >= x / cols * .7 + order * .3) continue;
        path.addRect(Rect.fromLTWH(x * side, y * side, side, side));
      }
    }
    return path;
  }

  @override
  bool shouldReclip(_Blocks old) => old.gone != gone;
}

/// The signal and battery of an old phone; both fill up as the game loads.
class _Meter extends StatelessWidget {
  const _Meter({required this.value, required this.battery});
  final double value;
  final bool battery;

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: Size(context.cs(battery ? 45 : 38), context.cs(20)),
        painter: _MeterPainter((value * 4).ceil().clamp(1, 4), battery),
      );
}

class _MeterPainter extends CustomPainter {
  _MeterPainter(this.on, this.battery);
  final int on;
  final bool battery;

  @override
  void paint(Canvas canvas, Size size) {
    final d = size.height / 8;
    final ink = Paint()..color = CsColors.ink;
    final off = Paint()..color = const LcdColor(LcdToken.light);
    void box(double x, double y, double w, double h, Paint p) =>
        canvas.drawRect(Rect.fromLTWH(x * d, y * d, w * d, h * d), p);
    if (battery) {
      box(0, 0, 16, 1, ink);
      box(0, 7, 16, 1, ink);
      box(0, 0, 1, 8, ink);
      box(15, 0, 1, 8, ink);
      box(16, 2.5, 1.5, 3, ink);
    }
    for (var i = 0; i < 4; i++) {
      final p = i < on ? ink : off;
      battery ? box(2 + i * 3.1, 2, 2.4, 4, p) : box(i * 4, 6.0 - i * 2, 3, 2 + i * 2, p);
    }
  }

  @override
  bool shouldRepaint(_MeterPainter old) => old.on != on || old.battery != battery;
}

class _ShipPainter extends CustomPainter {
  _ShipPainter({
    required this.middle,
    required this.dot,
    required this.gap,
    required this.beat,
    required this.thrust,
  });
  final Offset middle;
  final double dot, gap;

  /// Which flame is on; -1 = engine off.
  final int beat;
  final bool thrust;

  @override
  void paint(Canvas canvas, Size size) {
    final left = middle.dx - _cols / 2 * dot, top = middle.dy - _rows / 2 * dot;
    final path = Path();
    final side = dot * (1 - gap);
    void dots(int x, int y, int w) {
      if (gap == 0) {
        path.addRect(Rect.fromLTWH(left + x * dot, top + y * dot, w * dot, dot));
        return;
      }
      for (var i = x; i < x + w; i++) {
        path.addRect(Rect.fromLTWH(left + i * dot, top + y * dot, side, side));
      }
    }

    for (var i = 0; i < _hull.length; i += 3) {
      dots(_hull[i], _hull[i + 1], _hull[i + 2]);
    }
    if (thrust) {
      dots(-9, 7, 9);
      dots(-4, 6, 4);
      dots(-4, 8, 4);
    } else if (beat >= 0) {
      if (beat.isEven) {
        dots(-1, 7, 1);
        dots(-3, 7, 1);
      } else {
        dots(-2, 7, 1);
        dots(-1, 6, 1);
        dots(-1, 8, 1);
      }
    }
    canvas.drawPath(
        path,
        Paint()
          ..isAntiAlias = gap > 0
          ..color = CsColors.ink);
  }

  @override
  bool shouldRepaint(_ShipPainter old) =>
      old.middle != middle || old.dot != dot || old.beat != beat || old.thrust != thrust;
}
