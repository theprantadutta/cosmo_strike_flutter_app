import 'package:cosmo_strike_flutter_app/game/exhaust_art.dart';
import 'package:cosmo_strike_flutter_app/models/premium_cosmetics.dart';
import 'package:cosmo_strike_flutter_app/theme/lcd_palette.dart';
import 'package:cosmo_strike_flutter_app/ui/cs.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

/// A tiny flight on an LCD, made of the game's own sprites and exhausts, so a
/// product looks in the shop exactly as it does in a run.
class PixelFlight extends StatefulWidget {
  const PixelFlight({
    super.key,
    this.livery = LiveryType.standard,
    this.exhaust = ExhaustType.stock,
    this.palette,
    this.big = false,
    this.scene = false,
  });

  final LiveryType livery;
  final ExhaustType exhaust;

  /// Show it on this display; null = the one in use.
  final LcdPalette? palette;

  /// The big menu ship (liveries), instead of the one in flight.
  final bool big;

  /// Add shots, an enemy and the ground.
  final bool scene;

  @override
  State<PixelFlight> createState() => _PixelFlightState();
}

class _PixelFlightState extends State<PixelFlight> with SingleTickerProviderStateMixin {
  static const _enemy = 'assets/game/enemies/enemy_drone.png';
  static const _ground = 'assets/game/terrain/terrain_asteroid_floor.png';

  late final Ticker _ticker = createTicker(_tick);
  final ValueNotifier<double> _time = ValueNotifier(.4);
  CsPixelDots? _ship, _foe, _floor;

  static int _framesOf(LiveryType l) => switch (l) {
        LiveryType.ionic => 6,
        LiveryType.prism => 8,
        _ => 1,
      };

  bool get _moves => widget.exhaust != ExhaustType.stock || _framesOf(widget.livery) > 1;

  String get _asset {
    if (widget.livery == LiveryType.standard) {
      return widget.big ? CsPixelArt.ship : 'assets/game/player/flight_ship.png';
    }
    return 'assets/game/player/${widget.big ? 'livery' : 'flight'}_${widget.livery.name}.png';
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _run();
  }

  @override
  void didUpdateWidget(PixelFlight old) {
    super.didUpdateWidget(old);
    if (old.livery != widget.livery || old.big != widget.big || old.scene != widget.scene) _load();
    _run();
  }

  void _run() {
    final go = _moves && !CsReduceMotion.of(context);
    if (go && !_ticker.isActive) _ticker.start();
    if (!go && _ticker.isActive) _ticker.stop();
  }

  /// Steps like a handset (12 a second): cheap, and it looks right.
  void _tick(Duration t) => _time.value = (t.inMilliseconds * 12 ~/ 1000) / 12;

  Future<void> _load() async {
    final asset = _asset;
    final ship = await CsPixelArt.load(asset);
    final foe = widget.scene ? await CsPixelArt.load(_enemy) : null;
    final floor = widget.scene ? await CsPixelArt.load(_ground) : null;
    if (!mounted || asset != _asset) return;
    setState(() {
      _ship = ship;
      _foe = foe;
      _floor = floor;
    });
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: CustomPaint(
          size: Size.infinite,
          painter: _FlightPainter(
            time: _time,
            palette: widget.palette,
            ship: _ship,
            frames: _framesOf(widget.livery),
            foe: _foe,
            floor: _floor,
            exhaust: widget.exhaust,
            big: widget.big,
          ),
        ),
      );
}

class _FlightPainter extends CustomPainter {
  _FlightPainter({
    required this.time,
    required this.palette,
    required this.ship,
    required this.frames,
    required this.foe,
    required this.floor,
    required this.exhaust,
    required this.big,
  }) : super(repaint: time);

  final bool big;

  final ValueNotifier<double> time;
  final LcdPalette? palette;
  final CsPixelDots? ship, foe, floor;
  final int frames;
  final ExhaustType exhaust;

  @override
  void paint(Canvas canvas, Size size) {
    final p = palette ?? LcdPalette.current;
    final rect = Offset.zero & size;
    canvas
      ..save()
      ..clipRect(rect)
      ..drawRect(
          rect,
          Paint()
            ..shader = RadialGradient(radius: .9, colors: [p.glow, p.paper]).createShader(rect));
    final art = ship;
    if (art != null) {
      final w = art.width ~/ frames;
      // The same scale on every exhaust card, stock included.
      final trail = big ? 0 : ExhaustArt.reach;
      final wide = floor != null ? 44 : w + trail + 6;
      final d = (size.width / wide).clamp(1.0, size.height / (art.height + 4));
      final left = floor != null
          ? d * 5
          : (size.width - (w + trail) * d) / 2 + trail * d;
      final top = (size.height - art.height * d) / 2 - (floor != null ? d * 3 : 0);

      void block(double x, double y, double bw, double bh, Color c) => canvas.drawRect(
          Rect.fromLTWH(x, y, bw * d - d * .1, bh * d - d * .1), Paint()..color = c);
      void sprite(CsPixelDots s, double x, double y, int frameWidth, int frame) {
        s.dots.forEach((token, dots) {
          final c = switch (token) {
            LcdToken.ink => p.ink,
            LcdToken.dim => p.dim,
            LcdToken.light => p.light,
            LcdToken.hot => p.hot,
            _ => p.glow,
          };
          for (final o in dots) {
            final ox = o.dx - frame * frameWidth;
            if (ox < 0 || ox >= frameWidth) continue;
            final at = x + ox * d;
            if (at < size.width) block(at, y + o.dy * d, 1, 1, c);
          }
        });
      }

      if (floor case final ground?) sprite(ground, 0, size.height - d * 13, ground.width, 0);
      ExhaustArt.paint(
        exhaust,
        time.value,
        (x, y, bw, bh, ink) {
          final c = switch (ink) {
            ExhaustInk.ink => p.ink,
            ExhaustInk.dim => p.dim,
            ExhaustInk.light => p.light,
          };
          for (var i = 0; i < bw; i++) {
            for (var j = 0; j < bh; j++) {
              block(left + (x + i) * d, top + (art.height ~/ 2 + y + j) * d, 1, 1, c);
            }
          }
        },
      );
      sprite(art, left, top, w, (time.value * 8).floor() % frames);
      if (foe case final enemy?) {
        final y = top + (art.height ~/ 2) * d;
        for (final x in const [21, 30]) {
          block(d * x, y, 5, 1.4, p.ink);
        }
        sprite(enemy, size.width - d * (enemy.width + 2), top - d, enemy.width, 0);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FlightPainter old) =>
      old.palette != palette ||
      old.ship != ship ||
      old.floor != floor ||
      old.exhaust != exhaust ||
      palette == null;
}
