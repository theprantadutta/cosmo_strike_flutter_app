import '../../debug/demo_mode.dart';
import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart';

import '../../l10n/tr.dart';
import '../../theme/lcd_palette.dart';
import '../cosmo_strike_game.dart';

/// A pooled floating text popup ("+120", "FORMATION WIPE", "COMBO BREAK").
/// Stays mounted forever; [show] re-arms it, then it rises, pops, and
/// parks itself off-screen. One TextPaint per show keeps the laid-out
/// text cached for the popup's whole lifetime.
class ScorePopup extends PositionComponent
    with HasGameReference<CosmoStrikeGame> {
  ScorePopup() : super(anchor: Anchor.center, priority: 60) {
    position.setValues(-9999, -9999);
  }

  static const Color defaultColor = Color(0xFFF4F3F7); // Prism ink

  bool active = false;
  String _text = '';
  TextPaint? _paint;
  double _life = 0;
  double _duration = 0.7;
  double _baseScale = 1;
  static const double _topRow = 64;
  double _riseSpeed = 40;

  /// Solid badge behind the text: for news the player must not miss.
  bool _plate = false;
  final Paint _platePaint = Paint();

  /// [text] comes in the player's language already.
  void show(
    Vector2 at,
    String text, {
    Color color = defaultColor,
    double scale = 1,
    double duration = 0.7,
    double riseSpeed = 40,
    bool plate = false,
  }) {
    _plate = plate;
    _text = text;
    _baseScale = scale;
    _duration = duration;
    _riseSpeed = riseSpeed;
    _life = duration;
    position.setFrom(at);
    _paint = _style();
    active = true;
  }

  TextPaint _style() => TextPaint(
        // Always the theme's full ink; `color` only marks intent.
        style: TextStyle(
          fontFamily: 'JetBrainsMono',
          color: _plate ? LcdPalette.current.glow : LcdPalette.current.ink,
          fontSize: 15,
          fontWeight: FontWeight.w600,
          letterSpacing: Tr.joinedScript ? 0 : 1,
        ),
      );

  void hide() {
    active = false;
    position.setValues(-9999, -9999);
  }

  @override
  void update(double dt) {
    if (!active) return;
    _life -= dt;
    if (_life <= 0) {
      hide();
      return;
    }
    position.y -= _riseSpeed * dt;
    // Stay clear of the HUD's top row.
    final top = _topRow + size.y * (1 - anchor.y);
    if (position.y < top) position.y = top;
  }

  @override
  void render(Canvas canvas) {
    // Text is drawn over the LCD, not through it: dots would eat it.
    if (!active || game.lcdPass) return;
    final paint = DemoMode.shotTour ? _style() : _paint;
    if (paint == null) return;
    // Quick pop-in over the first 0.12 s, gentle shrink over the last 0.15 s.
    final age = _duration - _life;
    final popIn = math.min(1.0, age / 0.12);
    final fadeOut = math.min(1.0, _life / 0.15);
    final s = _baseScale * (0.7 + 0.3 * popIn) * (0.65 + 0.35 * fadeOut);
    canvas.save();
    if (_plate) {
      // Long languages stay on the screen.
      final half = (paint.getLineMetrics(_text).width / 2 + 16) * _baseScale;
      canvas.translate(math.max(0, half - position.x), 0);
    }
    canvas.scale(s, s);
    if (_plate) {
      final m = paint.getLineMetrics(_text);
      final ink = LcdPalette.current.ink;
      final box = Rect.fromCenter(
          center: Offset.zero, width: m.width + 22, height: m.height + 10);
      canvas.drawRect(box.inflate(3), _platePaint..color = LcdPalette.current.glow);
      canvas.drawRect(box, _platePaint..color = ink);
    }
    paint.render(canvas, DemoMode.shotTour ? _text.tr : _text, Vector2.zero(), anchor: Anchor.center);
    canvas.restore();
  }
}
