import '../../debug/demo_mode.dart';
import 'dart:math' as math;

import 'package:flame/collisions.dart';
import 'package:flame/components.dart';
import 'package:flame/flame.dart';
import 'package:flutter/painting.dart';

import '../../l10n/tr.dart';
import '../../theme/lcd_palette.dart';
import '../cosmo_palette.dart';
import '../cosmo_strike_game.dart';
import '../game_assets.dart';
import '../lcd/lcd_screen.dart';
import 'fx.dart';
import 'player_ship.dart';
import '../tuning.dart';

/// The ten pickup orbs, mapped 1:1 onto the powerup_* sprites.
enum PowerUpKind {
  /// Tiers the primary weapon up: single → rapid → spread → laser.
  weapon,

  /// One-hit energy bubble.
  shield,

  /// +1 life.
  life,

  /// Screen-clear blast (also chunks the boss).
  bomb,

  /// Score x2 for a while.
  x2,

  /// +3 missile ammo for the special weapon.
  missiles,

  /// Faster movement + slightly faster fire for a while.
  speed,

  /// Slows enemies / enemy bullets / obstacles for a while.
  slowmo,

  /// Nearby orbs home toward the ship for a while.
  magnet,

  /// Phase out: enemies and their bullets pass through for a while.
  ghost;

  /// Weighted random drop — combat upgrades common, life/bomb rare.
  static PowerUpKind random(math.Random rng) {
    const weighted = [
      weapon, weapon, weapon,
      missiles, missiles,
      speed, speed,
      shield, shield,
      x2, x2,
      slowmo,
      magnet,
      ghost,
      bomb,
      life,
    ];
    return weighted[rng.nextInt(weighted.length)];
  }

  /// Shown for a moment when collected.
  String get label => switch (this) {
        PowerUpKind.weapon => 'WEAPON UP',
        PowerUpKind.shield => 'SHIELD',
        PowerUpKind.life => '+1 SHIP',
        PowerUpKind.bomb => 'BOMB',
        PowerUpKind.x2 => 'SCORE ×2',
        PowerUpKind.missiles => '+3 MISSILES',
        PowerUpKind.speed => 'SPEED',
        PowerUpKind.slowmo => 'SLOW TIME',
        PowerUpKind.magnet => 'MAGNET',
        PowerUpKind.ghost => 'GHOST',
      };

  /// Its name on screen, under the badge while it floats by.
  String get tag => switch (this) {
        PowerUpKind.weapon => 'WEAPON',
        PowerUpKind.life => 'SHIP',
        PowerUpKind.x2 => 'SCORE ×2',
        PowerUpKind.missiles => 'MISSILES',
        _ => label,
      };

  String get asset => switch (this) {
        PowerUpKind.weapon => GameAssets.powerupWeapon,
        PowerUpKind.shield => GameAssets.powerupShield,
        PowerUpKind.life => GameAssets.powerupLife,
        PowerUpKind.bomb => GameAssets.powerupBomb,
        PowerUpKind.x2 => GameAssets.powerupX2,
        PowerUpKind.missiles => GameAssets.powerupMissiles,
        PowerUpKind.speed => GameAssets.powerupSpeed,
        PowerUpKind.slowmo => GameAssets.powerupSlowmo,
        PowerUpKind.magnet => GameAssets.powerupMagnet,
        PowerUpKind.ghost => GameAssets.powerupGhost,
      };
}

class PowerUp extends PositionComponent
    with CollisionCallbacks, HasGameReference<CosmoStrikeGame> {
  PowerUp({required this.kind, required Vector2 spawn})
      : super(
          position: spawn,
          size: Vector2(40, 40),
          anchor: Anchor.center,
          priority: 8,
        );

  final PowerUpKind kind;
  double _age = 0;

  /// Vertical drift (px/s); flips at the playfield edges. Orbs move off the
  /// row they spawned on, so collecting one is a deliberate move.
  late double _vy = (game.rng.nextBool() ? 1 : -1) * GameTuning.dropDriftY;

  late final Sprite _sprite = Sprite(Flame.images.fromCache(kind.asset));

  @override
  Future<void> onLoad() async {
    add(CircleHitbox(collisionType: CollisionType.passive));
  }

  @override
  void update(double dt) {
    _age += dt;

    // Magnet effect: home toward the ship when it's close enough.
    final radius =
        game.player.magnetActive ? 260.0 : game.magnetRadius;
    if (radius > 0 && position.distanceTo(game.player.position) < radius) {
      final dir = (game.player.position - position)..normalize();
      position += dir * 240 * dt;
    } else {
      position.x -= 90 * dt;
      position.y += _vy * dt;
      final top = game.playfieldTop + 24;
      final bottom = game.playfieldBottom - 24;
      if (position.y < top) {
        position.y = top;
        _vy = _vy.abs();
      } else if (position.y > bottom) {
        position.y = bottom;
        _vy = -_vy.abs();
      }
    }
    if (position.x < -30) removeFromParent();
  }

  @override
  void render(Canvas canvas) {
    if (!game.lcdPass) {
      _renderTag(canvas);
      return;
    }
    // A solid badge inside brackets that keep closing in on it: "take me".
    _sprite.renderDots(canvas, size, scale: popIn(_age, 0.3));
    const dot = LcdScreen.cell;
    final r = (_age * 2.5 % 1 < 0.5 ? 9 : 8) * dot;
    final c = size.x / 2;
    for (final sx in const [-1.0, 1.0]) {
      for (final sy in const [-1.0, 1.0]) {
        for (final (dx, dy) in const [(0, 0), (1, 0), (2, 0), (0, 1), (0, 2)]) {
          canvas.drawRect(
              Rect.fromCenter(
                  center: Offset(
                      c + sx * (r - dx * dot), c + sy * (r - dy * dot)),
                  width: dot,
                  height: dot),
              _bracket);
        }
      }
    }
  }

  static final Paint _bracket = Paint()
    ..isAntiAlias = false
    ..color = const Color(0xFFFFFFFF);

  late final TextPaint _tag = _tagStyle();

  static TextPaint _tagStyle() => TextPaint(
    style: TextStyle(
      fontFamily: 'JetBrainsMono',
      color: LcdPalette.current.ink,
      fontSize: 12,
      fontWeight: FontWeight.w800,
      letterSpacing: Tr.joinedScript ? 0 : 0.6,
    ),
  );

  /// Built once: the tag is drawn every frame.
  late final String _tagText = '+${kind.tag.tr}';

  /// Drawn over the LCD, not through it: dots would eat the letters.
  void _renderTag(Canvas canvas) {
    if (_age < 0.25) return;
    // Above the badge when the ground is right below.
    final low = position.y > game.playfieldBottom - 70;
    (DemoMode.shotTour ? _tagStyle() : _tag).render(canvas, DemoMode.shotTour ? '+${kind.tag.tr}' : _tagText,
        Vector2(size.x / 2, low ? -28 : size.y + 28),
        anchor: Anchor.center);
  }

  @override
  void onCollisionStart(Set<Vector2> intersectionPoints, PositionComponent other) {
    super.onCollisionStart(intersectionPoints, other);
    if (other is PlayerShip && !other.down) {
      game.add(ShockRing(position,
          color: CosmoPalette.accent, from: 12, to: 40, life: 0.35));
      game.pools.scorePopup(position + Vector2(8, -30), kind.label.tr,
          color: CosmoPalette.accent, duration: 0.9);
      game.applyPowerUp(kind);
      removeFromParent();
    }
  }
}
