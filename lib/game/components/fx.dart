import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flame/flame.dart';
import 'package:flame/sprite.dart';
import 'package:flutter/animation.dart' show Curves;
import 'package:flutter/painting.dart';

import '../game_assets.dart';
import '../lcd/lcd_screen.dart';

enum CosmoExplosionKind { enemy, player, boss }

/// Builds a non-looping animation from a single-row horizontal strip of
/// square frames (shared by the one-shot components and the FX pools).
SpriteAnimation oneShotAnimation(String sheet, int frames, {double fps = 18}) {
  final image = Flame.images.fromCache(sheet);
  return SpriteAnimation.fromFrameData(
    image,
    SpriteAnimationData.sequenced(
      amount: frames,
      stepTime: 1 / fps,
      textureSize: Vector2(image.width / frames, image.height.toDouble()),
      loop: false,
    ),
  );
}

/// One-shot sprite-sheet animation (explosions, warp flashes). The
/// component removes itself when the loop finishes. High-churn FX
/// (hit sparks, muzzle flashes) go through [PooledFx] instead.
SpriteAnimationComponent oneShotFx(
  String sheet,
  int frames,
  Vector2 at,
  Vector2 size, {
  double fps = 18,
  int priority = 50,
}) {
  final frame = Flame.images.fromCache(sheet).height * LcdScreen.cell;
  // Whole dots only: never stretched by a fraction.
  size = Vector2.all(frame * math.max(1, (size.x / frame).round()));
  return SpriteAnimationComponent(
    animation: oneShotAnimation(sheet, frames, fps: fps),
    position: at.clone(),
    size: size,
    anchor: Anchor.center,
    priority: priority,
    removeOnFinish: true,
  );
}

SpriteAnimationComponent explosionSmall(Vector2 at, {double scale = 1}) =>
    oneShotFx(GameAssets.explosionSmallSheet, 6, at, Vector2.all(48 * scale));

SpriteAnimationComponent explosionBig(Vector2 at, {double scale = 1}) =>
    oneShotFx(GameAssets.explosionBigSheet, 8, at, Vector2.all(96 * scale),
        fps: 16);

/// A reusable one-shot FX slot: stays mounted forever, plays an animation
/// on demand, and parks itself off-screen when the loop completes (never
/// removed/re-added — pooling keeps the FX churn out of the GC and the
/// component lifecycle).
class PooledFx extends PositionComponent {
  PooledFx({super.priority = 50}) : super(anchor: Anchor.center) {
    position.setValues(-9999, -9999);
  }

  bool active = false;
  SpriteAnimationTicker? _ticker;
  Paint? _paint;

  /// [paint] optionally tints the frames (e.g. the theme-accent muzzle
  /// flash); it must be a long-lived cached Paint.
  void play(SpriteAnimation animation, Vector2 at, Vector2 displaySize,
      {Paint? paint}) {
    _paint = paint;
    _ticker = animation.createTicker()..onComplete = stop;
    position.setFrom(at);
    size.setFrom(displaySize);
    active = true;
  }

  void stop() {
    active = false;
    position.setValues(-9999, -9999);
  }

  @override
  void update(double dt) {
    if (!active) return;
    _ticker?.update(dt);
  }

  @override
  void render(Canvas canvas) {
    if (!active) return;
    _ticker?.getSprite().renderDots(canvas, size, paint: _paint);
  }
}

SpriteAnimationComponent warpFlash(Vector2 at) =>
    oneShotFx(GameAssets.warpFlashSheet, 5, at, Vector2.all(64), fps: 20);

/// Looping sprite-sheet animation builder (exhaust trail, mine rotation).
SpriteAnimation loopAnimation(String sheet, int frames, {double fps = 12}) {
  final image = Flame.images.fromCache(sheet);
  return SpriteAnimation.fromFrameData(
    image,
    SpriteAnimationData.sequenced(
      amount: frames,
      stepTime: 1 / fps,
      textureSize: Vector2(image.width / frames, image.height.toDouble()),
    ),
  );
}

/// A thin ring that grows and fades: impacts, a popped shield, a collected
/// orb, the bomb. Two strokes a frame, no images.
class ShockRing extends PositionComponent {
  ShockRing(
    Vector2 at, {
    required this.color,
    this.from = 10,
    this.to = 60,
    this.life = 0.4,
    this.stroke = 3,
  }) : super(position: at.clone(), priority: 49);

  final Color color;
  final double from;
  final double to;
  final double life;
  final double stroke;
  double _age = 0;
  final Paint _paint = Paint()..style = PaintingStyle.stroke;

  @override
  void update(double dt) {
    _age += dt;
    if (_age >= life) removeFromParent();
  }

  @override
  void render(Canvas canvas) {
    final t = (_age / life).clamp(0.0, 1.0);
    final r = from + (to - from) * Curves.easeOutCubic.transform(t);
    final fade = 1 - t;
    _paint
      ..strokeWidth = stroke * 3 * fade
      ..color = color.withValues(alpha: 0.18 * fade);
    canvas.drawCircle(Offset.zero, r, _paint);
    _paint
      ..strokeWidth = stroke * (0.35 + 0.65 * fade)
      ..color = color.withValues(alpha: 0.9 * fade);
    canvas.drawCircle(Offset.zero, r, _paint);
  }
}

/// What is left of something big: its sprite sinks, tilts and fades instead of
/// being gone in one frame.
class SpriteWreck extends PositionComponent {
  SpriteWreck({
    required this.sprite,
    required Vector2 at,
    required Vector2 size,
    this.life = 0.7,
  }) : super(position: at.clone(), size: size, anchor: Anchor.center, priority: 8);

  final Sprite sprite;
  final double life;
  double _age = 0;
  final Paint _paint = Paint();

  @override
  void update(double dt) {
    _age += dt;
    position.y += 40 * dt * _age;
    angle = 0.12 * math.min(1, _age / life);
    if (_age >= life) removeFromParent();
  }

  @override
  void render(Canvas canvas) {
    final t = (_age / life).clamp(0.0, 1.0);
    // Blinks while it sinks, paler every time.
    if (t > 0.25 && (_age * 14).floor().isOdd) return;
    _paint.color = Color.fromRGBO(255, 255, 255, 1 - 0.75 * t);
    sprite.renderDots(canvas, size, paint: _paint);
  }
}

/// Eases 0 → 1 with a small overshoot over [seconds]: how things grow in.
double popIn(double age, double seconds) => age >= seconds
    ? 1
    : Curves.easeOutBack.transform((age / seconds).clamp(0.0, 1.0));
