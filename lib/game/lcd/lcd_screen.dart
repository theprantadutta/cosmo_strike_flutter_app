import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/sprite.dart';
import 'package:flutter/foundation.dart';
import 'package:flame/components.dart' show Vector2;

import '../../theme/lcd_palette.dart';

/// Shows the playfield as an old phone's LCD. The scene is drawn once at one
/// texel per [cell] and a shader turns it into dots, four inks and the theme's
/// colours. Drawing only: positions and hitboxes keep their full precision.
class LcdScreen {
  /// Side of one LCD dot in game units.
  static const double cell = 4;

  static ui.FragmentProgram? _program;
  static Future<void>? _loading;

  static Future<void> load() => _loading ??= () async {
        try {
          _program = await ui.FragmentProgram.fromAsset('shaders/lcd.frag');
        } catch (e) {
          debugPrint('LCD shader unavailable, drawing without it: $e');
        }
      }();

  ui.FragmentShader? _shader;
  ui.Image? _last;
  final ui.Paint _paint = ui.Paint();
  final ui.Paint _black = ui.Paint()..color = const ui.Color(0xFF000000);

  void draw(
      ui.Canvas canvas, Vector2 size, void Function(ui.Canvas) drawScene) {
    final program = _program;
    if (program == null || size.x < 1 || size.y < 1) {
      drawScene(canvas);
      return;
    }
    final w = (size.x / cell).ceil(), h = (size.y / cell).ceil();
    final recorder = ui.PictureRecorder();
    final small = ui.Canvas(recorder);
    final rect = ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble());
    small
      ..clipRect(rect)
      ..drawRect(rect, _black)
      ..scale(1 / cell);
    drawScene(small);
    final picture = recorder.endRecording();
    final image = picture.toImageSync(w, h);
    picture.dispose();

    final shader = _shader ??= program.fragmentShader();
    final p = LcdPalette.current;
    var i = 0;
    void set(double v) => shader.setFloat(i++, v);
    void color(ui.Color c) {
      set(c.r);
      set(c.g);
      set(c.b);
    }

    set(w * cell);
    set(h * cell);
    set(w.toDouble());
    set(h.toDouble());
    [p.glow, p.edge, p.light, p.dim, p.ink, p.hot].forEach(color);
    // Never thinner than a real pixel, or some lines vanish on small screens.
    final view = ui.PlatformDispatcher.instance.implicitView?.physicalSize;
    final dot = (view?.longestSide ?? 0) / w;
    set(dot > 4 ? math.max(0.09, 1 / dot) : 0.09);
    shader.setImageSampler(0, image);
    canvas.drawRect(
        ui.Rect.fromLTWH(0, 0, size.x, size.y), _paint..shader = shader);
    _last?.dispose();
    _last = image;
  }

  void dispose() {
    _last?.dispose();
    _last = null;
    _shader?.dispose();
    _shader = null;
  }
}

/// Lifts dark painted art (level packs) into the range of the four inks.
const ui.ColorFilter lcdArtBoost = ui.ColorFilter.matrix([
  .75, 1.5, .25, 0, 14, //
  .75, 1.5, .25, 0, 14, //
  .75, 1.5, .25, 0, 14, //
  0, 0, 0, 1, 0,
]);

/// Hard edges: a dot is on or off, never half covered.
final ui.Paint _crisp = ui.Paint()..isAntiAlias = false;
final ui.Paint _smooth = ui.Paint()..filterQuality = ui.FilterQuality.medium;

/// Pixel art is authored at one texel per LCD dot, so it is drawn at exactly
/// that size around the middle of its component, whatever the component's
/// (hitbox) size is. Big art from level packs is scaled into [size] instead.
extension LcdSprite on Sprite {
  bool get isPixelArt => srcSize.x <= 64 && srcSize.y <= 64;

  void renderDots(ui.Canvas canvas, Vector2 size,
      {ui.Paint? paint, double scale = 1}) {
    final Vector2 to;
    if (isPixelArt) {
      to = srcSize * (LcdScreen.cell * scale);
      paint?.isAntiAlias = false;
    } else {
      to = size * scale;
      paint?.filterQuality = ui.FilterQuality.medium;
    }
    render(canvas,
        position: (size - to) / 2,
        size: to,
        overridePaint: paint ?? (isPixelArt ? _crisp : _smooth));
  }
}
