import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/cosmo_theme.dart';

/// The lit panel behind every menu: brighter in the middle, a hairline grid
/// between the dots and a few faint stars. Static.
class CsLcdPanelPainter extends CustomPainter {
  const CsLcdPanelPainter({this.stars = false});
  final bool stars;

  static const _sky = [
    Offset(.03, .24), Offset(.12, .30), Offset(.26, .76), Offset(.41, .20), //
    Offset(.55, .62), Offset(.72, .62), Offset(.84, .18), Offset(.63, .88),
    Offset(.07, .66), Offset(.93, .45), Offset(.35, .52), Offset(.78, .34),
    Offset(.48, .08), Offset(.19, .12), Offset(.97, .78), Offset(.58, .33),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(.1, -.1),
          radius: 1.15,
          colors: [
            LcdColor(LcdToken.glow),
            LcdColor(LcdToken.paper),
            LcdColor(LcdToken.edge),
          ],
          stops: [0, .55, 1],
        ).createShader(rect),
    );
    // One call for the whole grid.
    const pitch = 4.0;
    final cols = (size.width / pitch).floor();
    final rows = (size.height / pitch).floor();
    final lines = Float32List((cols + rows) * 4);
    var n = 0;
    void line(double x1, double y1, double x2, double y2) {
      lines[n++] = x1;
      lines[n++] = y1;
      lines[n++] = x2;
      lines[n++] = y2;
    }

    for (var i = 1; i <= cols; i++) {
      line(i * pitch, 0, i * pitch, size.height);
    }
    for (var i = 1; i <= rows; i++) {
      line(0, i * pitch, size.width, i * pitch);
    }
    canvas.drawRawPoints(
        ui.PointMode.lines,
        lines,
        Paint()
          ..strokeWidth = .5
          ..color = CsColors.ink70.withValues(alpha: .09));
    if (!stars) return;
    final p = Paint()..color = const LcdColor(LcdToken.light);
    for (final (i, s) in _sky.indexed) {
      final x = (s.dx * cols).floor() * pitch, y = (s.dy * rows).floor() * pitch;
      canvas.drawRect(Rect.fromLTWH(x, y, pitch, pitch), p);
      if (i.isEven) {
        canvas.drawRect(Rect.fromLTWH(x - pitch, y, pitch * 3, pitch), p);
        canvas.drawRect(Rect.fromLTWH(x, y - pitch, pitch, pitch * 3), p);
      }
    }
  }

  @override
  bool shouldRepaint(CsLcdPanelPainter old) => old.stars != stars;
}

/// One dot of pixel art, by the ink it is printed in.
typedef CsPixelDots = ({int width, int height, Map<LcdToken, List<Offset>> dots});

/// Draws a gameplay sprite (one texel per dot) in the current display's inks,
/// as separate little dots like the logo. [frames] square-cut animation frames
/// side by side; [frame] picks one.
class CsPixelArt extends StatefulWidget {
  const CsPixelArt(
    this.asset, {
    super.key,
    required this.dot,
    this.frames = 1,
    this.frame = 0,
    this.gap = .1,
    this.tint,
  });

  /// The player's ship, the logo's Twin Engine.
  static const ship = 'assets/game/player/player_ship.png';

  final String asset;

  /// Side of one dot in logical px.
  final double dot;
  final int frames;
  final int frame;

  /// Share of a dot left empty between dots.
  final double gap;

  /// One ink for everything (e.g. on a filled button).
  final Color? tint;

  static final Map<String, CsPixelDots> _cache = {};

  static Future<CsPixelDots> load(String asset) async {
    final hit = _cache[asset];
    if (hit != null) return hit;
    final data = await rootBundle.load(asset);
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    final image = (await codec.getNextFrame()).image;
    final px = (await image.toByteData())!.buffer.asUint8List();
    final dots = <LcdToken, List<Offset>>{};
    for (var y = 0; y < image.height; y++) {
      for (var x = 0; x < image.width; x++) {
        final i = (y * image.width + x) * 4;
        final r = px[i], b = px[i + 2];
        if (px[i + 3] < 128) continue;
        final token = r - b > 70
            ? LcdToken.hot
            : r > 180
                ? LcdToken.ink
                : r > 115
                    ? LcdToken.dim
                    : r > 45
                        ? LcdToken.light
                        : LcdToken.glow;
        (dots[token] ??= []).add(Offset(x.toDouble(), y.toDouble()));
      }
    }
    final art = (width: image.width, height: image.height, dots: dots);
    image.dispose();
    return _cache[asset] = art;
  }

  @override
  State<CsPixelArt> createState() => _CsPixelArtState();
}

class _CsPixelArtState extends State<CsPixelArt> {
  CsPixelDots? _art;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(CsPixelArt old) {
    super.didUpdateWidget(old);
    if (old.asset != widget.asset) _load();
  }

  Future<void> _load() async {
    final asset = widget.asset;
    _art = CsPixelArt._cache[asset];
    if (_art != null) return;
    final art = await CsPixelArt.load(asset);
    if (mounted && widget.asset == asset) setState(() => _art = art);
  }

  @override
  Widget build(BuildContext context) {
    final art = _art;
    if (art == null) return SizedBox.square(dimension: widget.dot);
    final w = art.width ~/ widget.frames;
    return RepaintBoundary(
      child: CustomPaint(
        size: Size(w * widget.dot, art.height * widget.dot),
        painter: _DotsPainter(art, w, widget.frame % widget.frames, widget.dot,
            widget.gap, widget.tint),
      ),
    );
  }
}

class _DotsPainter extends CustomPainter {
  _DotsPainter(
      this.art, this.width, this.frame, this.dot, this.gap, this.tint);
  final CsPixelDots art;
  final int width, frame;
  final double dot, gap;
  final Color? tint;

  @override
  void paint(Canvas canvas, Size size) {
    // Shrinks to fit when the parent is tighter than the art.
    final d = math.min(size.width / width, size.height / art.height);
    canvas.translate((size.width - d * width) / 2, (size.height - d * art.height) / 2);
    final side = d * (1 - gap);
    final x0 = frame * width;
    art.dots.forEach((token, dots) {
      final path = Path();
      for (final o in dots) {
        final x = o.dx - x0;
        if (x < 0 || x >= width) continue;
        path.addRect(Rect.fromLTWH(x * d, o.dy * d, side, side));
      }
      canvas.drawPath(
          path,
          Paint()
            ..isAntiAlias = d > 2.5
            ..color = tint != null && token != LcdToken.glow ? tint! : LcdColor(token));
    });
  }

  @override
  bool shouldRepaint(_DotsPainter old) =>
      old.art != art || old.frame != frame || old.dot != dot || old.tint != tint;
}

/// A meter made of blocks, like a phone's battery and signal bars.
class CsBlocksPainter extends CustomPainter {
  const CsBlocksPainter(this.value, {required this.on, required this.off});
  final double value;
  final Color on, off;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final pitch = (size.height * 1.25).clamp(4.0, 14.0);
    final n = math.max(1, (size.width / pitch).round());
    final step = size.width / n;
    final gap = math.min(2.0, step * .28);
    // Any progress lights a block; only a full value lights the last one.
    var lit = (value * n).floor();
    if (value > 0) lit = math.max(1, lit);
    if (value < 1) lit = math.min(lit, n - 1);
    final a = Paint()..color = on, b = Paint()..color = off;
    for (var i = 0; i < n; i++) {
      canvas.drawRect(
          Rect.fromLTWH(i * step, 0, step - gap, size.height), i < lit ? a : b);
    }
  }

  @override
  bool shouldRepaint(CsBlocksPainter old) =>
      old.value != value || old.on != on || old.off != off;
}

/// A strip of the game's own ground, tiled along the bottom of a screen.
class CsPixelGround extends StatelessWidget {
  const CsPixelGround({super.key, this.dot = 4});
  final double dot;

  @override
  Widget build(BuildContext context) => ClipRect(
        child: OverflowBox(
          alignment: Alignment.topLeft,
          minWidth: 0,
          maxWidth: double.infinity,
          minHeight: 0,
          maxHeight: double.infinity,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            for (var i = 0; i < 2; i++)
              CsPixelArt('assets/game/terrain/terrain_asteroid_floor.png', dot: dot),
          ]),
        ),
      );
}
