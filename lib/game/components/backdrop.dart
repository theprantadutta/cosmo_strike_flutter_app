import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart';

import '../cosmo_strike_game.dart';
import '../lcd/lcd_screen.dart';
import '../levels/backdrop_def.dart';
import 'backdrop_painter.dart';

/// The level's own sky, between the stars and the terrain, in the LCD's
/// faintest ink: one big landmark, two far skylines at different speeds, a
/// rare shooting star or battle flash; it pales while the boss is alive.
///
/// The pieces are painted into three small images when a level starts and only
/// blitted after that (≤ 6 `drawImageRect`s a frame). Purely cosmetic: it has
/// its own [math.Random], so Daily Run layouts never change because of it.
class Backdrop extends PositionComponent
    with HasGameReference<CosmoStrikeGame> {
  Backdrop() : super(priority: -90);

  static const double _landmarkSpeed = 2.2; // px/s
  static const List<double> _ridgeSpeeds = [9, 24];
  static const double _bossShade = 0.42;

  final math.Random _rng = math.Random();
  final Paint _imagePaint = Paint()..isAntiAlias = false;

  /// The painted pieces are rastered at one texel per LCD dot and turned into
  /// strong greys; [_faint] then keeps them all in the scenery tone.
  static const double _dot = 1 / LcdScreen.cell;
  static const double _faint = 0.25;
  static const double _gain = 3.2;
  static const ColorFilter _toGrey = ColorFilter.matrix([
    .3 * _gain, .59 * _gain, .11 * _gain, 0, 0, //
    .3 * _gain, .59 * _gain, .11 * _gain, 0, 0, //
    .3 * _gain, .59 * _gain, .11 * _gain, 0, 0, //
    0, 0, 0, 1, 0,
  ]);
  final Paint _momentPaint = Paint()..strokeCap = StrokeCap.round;

  BackdropDef? _def;
  int _level = 0;

  /// Bumped per build: a slow raster of a level already left is thrown away.
  int _build = 0;
  ui.Image? _landmark;
  final List<ui.Image?> _ridges = [null, null];
  double _ridgeTile = 1;

  double _fade = 0;
  double _landmarkShift = 0;
  final List<double> _ridgeShift = [0, 0];
  double _shade = 0;

  double _nextMoment = 6;
  double _momentAge = -1;
  Offset _momentAt = Offset.zero;
  static const double _starLife = 0.7;
  static const double _flashLife = 0.9;

  /// Switch to [level]'s sky (called on every level start).
  void showLevel(int level) {
    _level = level;
    _def = BackdropCatalog.forLevel(level);
    _landmarkShift = 0;
    _momentAge = -1;
    _nextMoment = 5 + _rng.nextDouble() * 6;
    if (isLoaded) _paintImages();
  }

  @override
  Future<void> onLoad() async {
    size = game.size;
    if (_def != null) _paintImages();
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    final changed = this.size != size;
    this.size = size.clone();
    if (isLoaded && changed && _def != null) _paintImages();
  }

  double get _landmarkSide => size.y * _def!.scale;
  // A low horizon: most of the screen stays open space.
  double get _ridgeHeight => size.y * BackdropPainter.ridgeHeight;

  Future<void> _paintImages() async {
    final build = ++_build;
    final def = _def!;
    final level = _level;
    final w = size.x, h = size.y;
    if (w <= 0 || h <= 0) return;
    _ridgeTile = (_ridgeHeight * 11).ceilToDouble();
    final images = await Future.wait([
      _raster(_landmarkSide, _landmarkSide, _dot,
          (c) => BackdropPainter.landmark(c, _landmarkSide, def, level)),
      for (var d = 0; d < 2; d++)
        _raster(
            _ridgeTile,
            _ridgeHeight,
            _dot,
            (c) => BackdropPainter.ridge(
                c, Size(_ridgeTile, _ridgeHeight), def, level, d)),
    ]);
    if (build != _build || isRemoved) {
      for (final i in images) {
        i.dispose();
      }
      return;
    }
    _disposeImages();
    _landmark = images[0];
    _ridges[0] = images[1];
    _ridges[1] = images[2];
    _fade = 0;
  }

  /// Paints at one texel per dot, then turns brightness into a dither
  /// pattern, the way old handsets faked their greys.
  static Future<ui.Image> _raster(
      double w, double h, double scale, void Function(Canvas) paint) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(scale);
    canvas.saveLayer(null, Paint()..colorFilter = _toGrey);
    paint(canvas);
    canvas.restore();
    final picture = recorder.endRecording();
    final width = (w * scale).ceil(), height = (h * scale).ceil();
    final ui.Image image;
    try {
      image = await picture.toImage(width, height);
    } finally {
      picture.dispose();
    }
    final ByteData? bytes;
    try {
      bytes = await image.toByteData();
    } finally {
      image.dispose();
    }
    final px = bytes!.buffer.asUint8List();
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final i = (y * width + x) * 4;
        final on = px[i] > _bayer[(y & 3) * 4 + (x & 3)] * 13 + 20;
        px[i] = px[i + 1] = px[i + 2] = px[i + 3] = on ? 255 : 0;
      }
    }
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(
        px, width, height, ui.PixelFormat.rgba8888, done.complete);
    return done.future;
  }

  static const List<int> _bayer = [
    0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5, //
  ];

  void _disposeImages() {
    _landmark?.dispose();
    for (final r in _ridges) {
      r?.dispose();
    }
    _landmark = _ridges[0] = _ridges[1] = null;
  }

  @override
  void onRemove() {
    _build++;
    _disposeImages();
    super.onRemove();
  }

  @override
  void update(double dt) {
    if (_landmark == null) return;
    _fade = math.min(1, _fade + dt / 0.8);
    final speed = game.terrainScrollScale;
    _landmarkShift += _landmarkSpeed * speed * dt;
    for (var i = 0; i < 2; i++) {
      _ridgeShift[i] = (_ridgeShift[i] + _ridgeSpeeds[i] * speed * dt) % _ridgeTile;
    }
    // The sky goes dark while the boss is alive.
    final shade = game.bossHealthNotifier.value >= 0 ? _bossShade : 0.0;
    _shade += (shade - _shade) * math.min(1, dt * 1.2);

    if (_momentAge >= 0) {
      _momentAge += dt;
      final life = _def!.moment == SkyMoment.shootingStar ? _starLife : _flashLife;
      if (_momentAge > life) {
        _momentAge = -1;
        _nextMoment = 8 + _rng.nextDouble() * 9;
      }
    } else {
      _nextMoment -= dt;
      if (_nextMoment <= 0) {
        _momentAge = 0;
        _momentAt = _def!.moment == SkyMoment.shootingStar
            ? Offset(size.x * (0.3 + _rng.nextDouble() * 0.6), size.y * 0.08)
            : Offset(size.x * _rng.nextDouble(),
                size.y * (0.62 + _rng.nextDouble() * 0.12));
      }
    }
  }

  void _blit(Canvas canvas, ui.Image image, Rect at) {
    // Whole dots, or the dither pattern would shimmer while it drifts.
    const dot = LcdScreen.cell;
    final dst = Rect.fromLTWH(
        (at.left / dot).roundToDouble() * dot,
        (at.top / dot).roundToDouble() * dot,
        image.width * dot,
        image.height * dot);
    canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        dst,
        _imagePaint);
  }

  @override
  void render(Canvas canvas) {
    final landmark = _landmark;
    if (landmark == null) return;
    // Always the scenery tone, fainter than any object, so scenery can't be taken for a target.
    // It pales further while the boss is alive.
    final light = _faint * (1 - 0.25 * _shade / _bossShade) * _fade;
    _imagePaint.colorFilter = ColorFilter.mode(
        Color.from(alpha: 1, red: light, green: light, blue: light),
        BlendMode.modulate);

    // Drifts by over minutes; once gone it comes round again.
    final side = _landmarkSide;
    final lap = size.x + side;
    final x = (size.x * _def!.x + side / 2 - _landmarkShift) % lap - side / 2;
    _blit(
        canvas,
        landmark,
        Rect.fromCenter(
            center: Offset(x, size.y * _def!.y), width: side, height: side));

    _renderMoment(canvas);

    for (var i = 0; i < 2; i++) {
      final image = _ridges[i]!;
      final top = size.y - _ridgeHeight - size.y * BackdropPainter.ridgeLift[i];
      for (var rx = -_ridgeShift[i]; rx < size.x; rx += _ridgeTile) {
        _blit(canvas, image, Rect.fromLTWH(rx, top, _ridgeTile, _ridgeHeight));
      }
    }

  }

  void _renderMoment(Canvas canvas) {
    if (_momentAge < 0) return;
    if (_def!.moment == SkyMoment.shootingStar) {
      // Steep and grey, so it never reads as a shot.
      final p = _momentAge / _starLife;
      final head = _momentAt + Offset(-size.y * 0.35 * p, size.y * 0.45 * p);
      _momentPaint
        ..shader = null
        ..strokeWidth = 1.3
        ..color = Color.fromRGBO(230, 232, 245, 0.3 * math.sin(p * math.pi));
      canvas.drawLine(
          head, head + Offset(size.y * 0.07, -size.y * 0.09), _momentPaint);
    } else {
      // Two quick flickers far behind the skyline.
      final p = _momentAge / _flashLife;
      final a = 0.2 * (1 - p) * (0.55 + 0.45 * math.cos(p * math.pi * 4));
      final r = size.y * 0.3;
      _momentPaint.shader = ui.Gradient.radial(_momentAt, r, [
        _def!.a.withValues(alpha: a),
        _def!.a.withValues(alpha: 0),
      ]);
      canvas.drawCircle(_momentAt, r, _momentPaint);
    }
  }
}
