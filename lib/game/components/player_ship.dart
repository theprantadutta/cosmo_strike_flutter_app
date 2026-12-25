import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/collisions.dart';
import 'package:flame/components.dart';
import 'package:flame/flame.dart';
import 'package:flame/sprite.dart';
import 'package:flutter/animation.dart' show Curves;
import 'package:flutter/painting.dart';

import '../../models/premium_cosmetics.dart' show LiveryDecal, LiveryType;
import '../cosmo_palette.dart';
import '../cosmo_strike_game.dart';
import '../game_assets.dart';
import '../game_audio.dart';
import '../livery_decals.dart';
import 'enemy.dart';
import 'fx.dart';
import 'power_up.dart';
import '../tuning.dart';

enum WeaponMode { single, rapid, spread, laser }

/// The player's ship. Confined to the left portion of the screen, moves
/// toward the drag target (or by d-pad direction), and auto-fires forward.
/// Rendered as one hull that tilts with the climb, plus a looping exhaust animation, shield bubble, and muzzle flashes.
class PlayerShip extends PositionComponent
    with CollisionCallbacks, HasGameReference<CosmoStrikeGame> {
  PlayerShip()
      : super(size: Vector2(51, 34), anchor: Anchor.center, priority: 10);

  double health = 1.0;
  bool shielded = false;

  // ---- weapon ----
  WeaponMode weapon = WeaponMode.single;
  double _weaponTimer = 0;
  double _fireCooldown = 0;

  // ---- timed effects (power-ups / armed loadout) ----
  double _invuln = 0;
  double speedTimer = 0;
  double ghostTimer = 0;
  double magnetTimer = 0;

  // Granted duration of each timed effect, so the HUD chip's countdown
  // fraction is normalized against whichever grant is actually running —
  // orb pickups (10/5/8s) and the armed loadout (15/12/60s) differ, and a
  // fixed divisor made orb chips start part-empty.
  double weaponTimeTotal = 10;
  double speedTimeTotal = 15;
  double ghostTimeTotal = 12;
  double magnetTimeTotal = 60;

  /// Post-revive protection: a timed shield that keeps the ship fully
  /// invulnerable AND renders the shield bubble for its whole duration, so the
  /// player can clearly see they can't die for the next few seconds. Distinct
  /// from the one-hit [shielded] power-up; surfaced as a HUD effect chip.
  double protectTimer = 0;

  /// Red hull flash on landed hits — the ship itself must scream "hit".
  double _damageFlash = 0;
  static final Paint _damagePaint = Paint();

  /// A landed hit: red hull, a jolt backwards and the hull bar by the ship.
  void flashDamage() {
    _damageFlash = _damageFlashTotal;
    _hullBar = _hullBarSeconds;
  }

  static const double _damageFlashTotal = 0.35;

  // ---- coming and going ----
  /// Seconds until the next ship flies in; infinity while the last ship's
  /// explosion plays (the game decides what happens next).
  double _downTimer = 0;

  /// Destroyed and not back yet: invisible, untouchable, not firing.
  bool get down => _downTimer > 0;

  /// Fly-in progress in seconds; at [GameTuning.flyInSeconds] it is over.
  double _flyIn = GameTuning.flyInSeconds;
  bool get flyingIn => _flyIn < GameTuning.flyInSeconds;
  double _graceAfterFlyIn = GameTuning.flyInGraceSeconds;

  /// Grows from 0 after a warp.
  double _warpAge = 1;

  /// What is left of a push away from the ground, spread over a few frames.
  final Vector2 _knock = Vector2.zero();

  // ---- hull bar beside the ship, shown for a moment after a hit ----
  static const double _hullBarSeconds = 1.6;
  double _hullBar = 0;
  double _hullShown = 1;
  final Paint _hullPaint = Paint()..strokeCap = StrokeCap.round;

  // ---- shield bubble ----
  double _shieldAge = 0;
  double _shieldFade = 0;
  final Paint _shieldPaint = Paint();

  /// 0..1, eases in and out of the ghost phase.
  double _ghost01 = 0;
  double _fxTime = 0;

  // ---- livery (tint + glow + hull decal) ----
  // srcATop at partial alpha tints the hull in the livery's palette while
  // keeping ~45% of the sprite's own shading (full alpha would flatten
  // it to a silhouette; modulate would multiply dark palettes to mud).
  // Standard Issue = null paints = bitwise-identical stock render.
  static const double _skinTintAlpha = 0.55;
  static const double _skinGlowAlpha = 0.30;
  static const double _decalAlpha = 0.8;
  LiveryType _livery = LiveryType.standard;
  Paint? _skinPaint;
  Paint? _skinGlowPaint;
  double _skinTime = 0;

  // Decal pattern clipped to the hull silhouette (geometry shared with the
  // Armory preview, see livery_decals.dart). Paths are identical for every
  // ship, so they're built once per pattern and cached statically.
  static final Path _hullClip = LiveryDecals.hull(_k);
  static final Path _splitEdgePath = LiveryDecals.splitEdge(_k);
  static final Rect _pulseRect = LiveryDecals.pulseBand(_k);
  static final Map<LiveryDecal, Path> _decalPaths = {};
  static const double _pulsePeriod = 2.4; // s per sweep cycle
  static const double _pulseTravel = 1.4; // s the band is on the hull
  Path? _decalPath;
  Paint? _decalPaint;
  Paint? _decalEdgePaint;
  double _pulseX = LiveryDecals.pulseStart;
  double _pulseTime = 0;

  // ---- static render paints (no per-frame allocation) ----
  static final Paint _fadePaint = Paint();
  static final Paint _lowHullPaint = Paint()
    ..shader = ui.Gradient.radial(Offset.zero, 1, [
      CosmoPalette.danger,
      CosmoPalette.danger.withValues(alpha: 0),
    ]);

  // ---- prism stripe (theme-tinted, drawn over the hull sprite) ----
  // Geometry mirrors the sprite generator: a wedge along the centreline
  // from the tail (x=10) to the nose (x=186) in 192x128 sprite space,
  // skipping the cockpit canopy (x 106–150). Scaled to the 51x34 hull.
  static const double _k = 51 / 192;
  static final Path _stripePath = () {
    double hw(double x) => 5.4 * (186 - x) / 176;
    Offset p(double x, double y) => Offset(x * _k, y * _k);
    return Path()
      ..moveTo(p(10, 64 - hw(10)).dx, p(10, 64 - hw(10)).dy)
      ..lineTo(p(106, 64 - hw(106)).dx, p(106, 64 - hw(106)).dy)
      ..lineTo(p(106, 64 + hw(106)).dx, p(106, 64 + hw(106)).dy)
      ..lineTo(p(10, 64 + hw(10)).dx, p(10, 64 + hw(10)).dy)
      ..close()
      ..moveTo(p(150, 64 - hw(150)).dx, p(150, 64 - hw(150)).dy)
      ..lineTo(p(186, 64).dx, p(186, 64).dy)
      ..lineTo(p(150, 64 + hw(150)).dx, p(150, 64 + hw(150)).dy)
      ..close();
  }();
  final Paint _stripePaint = Paint()..isAntiAlias = true;
  int _stripeSkinVersion = -1;

  /// Steepest bank while climbing or diving (radians).
  static const double _bankAngle = 7 * math.pi / 180;

  final Vector2 _exhaustPos = Vector2.zero();
  final Vector2 _exhaustSize = Vector2.all(26);
  final Vector2 _shieldPos = Vector2.zero();
  final Vector2 _shieldSize = Vector2.zero();

  // ---- one-shot charges (armed loadout) ----
  /// First lethal-or-not hit is negated by warping back to spawn.
  int teleportCharges = 0;

  /// When health would hit zero, restore to 0.5 instead of losing a life.
  int scoreShieldCharges = 0;

  bool get isInvulnerable => _invuln > 0 || down || flyingIn;
  bool get ghosted => ghostTimer > 0;
  bool get magnetActive => magnetTimer > 0;
  bool get speedBoosted => speedTimer > 0;
  bool get protected => protectTimer > 0;

  double get weaponTimeLeft => _weaponTimer;
  double get speedTimeLeft => speedTimer;
  double get ghostTimeLeft => ghostTimer;
  double get magnetTimeLeft => magnetTimer;
  double get protectTimeLeft => protectTimer;

  double get _moveSpeed => speedBoosted ? 700 : 520;

  /// Where shots leave the hull.
  Vector2 get nose => position + Vector2(size.x / 2, 0);

  // ---- input ----
  Vector2? _target; // pan-steer destination
  Vector2 moveDir = Vector2.zero(); // d-pad analog direction

  /// Smoothed velocity (≈110 ms response): the ship eases into and out of
  /// motion instead of snapping to max speed, so flight reads smooth.
  final Vector2 _vel = Vector2.zero();

  double get _leftBound => game.size.x * 0.04 + size.x / 2;
  // The classic Space Impact stance: hold the LEFT lane and shoot across
  // the field. The band is deliberately tight (~4%–20% of the width) so
  // the game is about vertical dodging, not roaming the screen. Kept
  // proportional to the shorter dimension so an ultra-wide (21:9+)
  // landscape screen doesn't hand the player half the field. The
  // BoundaryGlow component lights this wall up when the ship presses
  // against it.
  double get _rightBound => math.min(game.size.x * 0.20, game.size.y * 0.9);

  /// Public for the boundary glow renderer.
  double get rightBound => _rightBound;
  // Vertical limits span the full field — terrain is reachable (and
  // dangerous); the crash rule in TerrainStrip handles the consequences.
  double get _topBound => size.y / 2 + 4;
  double get _bottomBound => game.size.y - size.y / 2 - 4;

  // ---- sprites ----
  late final Sprite _spriteLevel =
      Sprite(Flame.images.fromCache(GameAssets.playerShip));
  late final Sprite _shieldSprite =
      Sprite(Flame.images.fromCache(GameAssets.shieldBubble));
  late final SpriteAnimationTicker _exhaust =
      loopAnimation(GameAssets.playerExhaustSheet, 3, fps: 14).createTicker();

  /// Smoothed vertical velocity driving the banking pose.
  double _vySmoothed = 0;
  double _lastY = 0;

  @override
  Future<void> onLoad() async {
    add(RectangleHitbox(
      collisionType: CollisionType.active,
      size: Vector2(size.x * 0.7, size.y * 0.7),
      position: size * 0.15,
    ));
    flyIn();

    // Equipped livery → tint + glow + decal paints (Standard stays null).
    // fromId folds pre-3.2 skin IDs onto the new catalog.
    _livery = LiveryType.fromId(game.selectedSkinId);
    if (_livery != LiveryType.standard) _buildLiveryPaints();
  }

  void _buildLiveryPaints() {
    final c = _livery.hullColor;
    _skinPaint = Paint()
      ..colorFilter = ColorFilter.mode(
          c.withValues(alpha: _skinTintAlpha), BlendMode.srcATop);
    // Pre-shaped soft halo (radial falloff) instead of a per-frame
    // MaskFilter blur; the colour rides a modulate filter so cycling
    // liveries only swap an immutable ColorFilter. A near-black hull
    // (Vanta) glows in its decal colour instead of an invisible black.
    final glow = c.computeLuminance() < 0.05 ? _livery.decalColor : c;
    _skinGlowPaint = Paint()
      ..shader = ui.Gradient.radial(
        Offset(size.x / 2, size.y / 2),
        size.x * 0.62,
        [
          const Color(0xFFFFFFFF).withValues(alpha: _skinGlowAlpha),
          const Color(0x00FFFFFF),
        ],
      )
      ..colorFilter = ColorFilter.mode(glow, BlendMode.modulate);

    final decal = _livery.decal;
    final dc = _livery.decalColor;
    switch (decal) {
      case LiveryDecal.none:
        break;
      case LiveryDecal.pulse:
        // White band shader tinted by a modulate filter (palette cycling
        // swaps the filter, never the shader).
        _decalPaint = Paint()
          ..shader = LiveryDecals.pulseShader(_k)
          ..colorFilter = ColorFilter.mode(dc, BlendMode.modulate);
      case LiveryDecal.stripe:
      case LiveryDecal.chevron:
      case LiveryDecal.split:
      case LiveryDecal.hex:
        _decalPath = _decalPaths.putIfAbsent(
            decal, () => LiveryDecals.pattern(decal, _k));
        _decalPaint = Paint()
          ..isAntiAlias = true
          ..color = dc.withValues(
              alpha: decal == LiveryDecal.split ? 0.5 : _decalAlpha);
        if (LiveryDecals.isStroked(decal)) {
          _decalPaint!
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.4 * _k;
        }
        if (decal == LiveryDecal.split) {
          _decalEdgePaint = Paint()
            ..isAntiAlias = true
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3 * _k
            ..color = dc;
        }
    }
  }

  Vector2 get _home => Vector2(game.size.x * 0.16,
      (game.playfieldTop + game.playfieldBottom) / 2);

  /// The ship was destroyed. A new one flies in after [seconds]; null = the
  /// last ship, stay gone until [flyIn] is called.
  void goDown({double? seconds}) {
    _downTimer = seconds ?? double.infinity;
    moveDir = Vector2.zero();
    _vel.setZero();
    _knock.setZero();
    _damageFlash = 0;
    _hullBar = 0;
  }

  /// Enter from beyond the left edge. Untouchable on the way in and for
  /// [grace] seconds after; steering already works vertically.
  void flyIn({double grace = GameTuning.flyInGraceSeconds}) {
    _downTimer = 0;
    _flyIn = 0;
    _graceAfterFlyIn = grace;
    _target = _home;
    position = Vector2(-size.x, _home.y);
    _lastY = position.y;
    _vySmoothed = 0;
    moveDir = Vector2.zero();
    _vel.setZero();
    _knock.setZero();
    _damageFlash = 0;
    _hullBar = 0;
    _hullShown = health;
    _invuln = GameTuning.flyInSeconds + grace;
  }

  /// Bounce away from a terrain surface: a quick push, kill the steer target
  /// so a held drag doesn't immediately re-enter, and grant anti-grind
  /// invulnerability (handled by the caller via [grantInvuln]).
  void bounce(Vector2 displacement) {
    _knock.setFrom(displacement);
    _target = position + displacement;
    moveDir = Vector2.zero();
    _vel.setZero();
  }

  void grantInvuln(double seconds) {
    if (_invuln < seconds) _invuln = seconds;
  }

  /// Timed protective shield (used on revive): the ship can't be hit for
  /// [seconds] and the shield bubble renders the whole time so the grace
  /// window reads clearly. The bubble and invulnerability expire together.
  void grantProtection(double seconds) {
    if (protectTimer < seconds) protectTimer = seconds;
    grantInvuln(seconds);
  }

  /// Terrain rising under/over the ship displaces it without damage
  /// (the fairness rule for animated corridors).
  void pushOutY(double y) {
    position.y = y.clamp(_topBound, _bottomBound);
    _vel.y = 0;
  }

  void steerTo(Vector2 target) {
    _target = target.clone();
    moveDir = Vector2.zero();
  }

  /// Relative-drag input: shift the steer destination by [delta]
  /// (already sensitivity-scaled). The destination clamps to the
  /// movement bounds so dragging past a wall doesn't bank up overshoot.
  void nudgeTarget(Vector2 delta) {
    final base = _target ?? position.clone();
    base.add(delta);
    base.x = base.x.clamp(_leftBound, _rightBound).toDouble();
    base.y = base.y.clamp(_topBound, _bottomBound).toDouble();
    _target = base;
    moveDir = Vector2.zero();
  }

  /// D-pad analog input; latest input wins over pan-steer.
  void setMoveDirection(Vector2 dir) {
    moveDir = dir.clone();
    if (!dir.isZero()) _target = null;
  }

  /// One step up the weapon ladder (weapon orb). Re-pickup at the top
  /// tier just refreshes the timer.
  void tierUpWeapon() {
    weapon = switch (weapon) {
      WeaponMode.single => WeaponMode.rapid,
      WeaponMode.rapid => WeaponMode.spread,
      WeaponMode.spread => WeaponMode.laser,
      WeaponMode.laser => WeaponMode.laser,
    };
    _weaponTimer = 10;
    weaponTimeTotal = 10;
  }

  void applyPowerUp(PowerUpKind kind) {
    switch (kind) {
      case PowerUpKind.weapon:
        tierUpWeapon();
        break;
      case PowerUpKind.shield:
        shielded = true;
        break;
      // Timed orbs top up to the orb duration but never shorten a longer
      // running grant (e.g. the 15s/60s armed-loadout versions); the total
      // follows the timer only when the grant actually took effect.
      case PowerUpKind.speed:
        if (speedTimer < 10) {
          speedTimer = 10;
          speedTimeTotal = 10;
        }
        break;
      case PowerUpKind.ghost:
        if (ghostTimer < 5) {
          ghostTimer = 5;
          ghostTimeTotal = 5;
        }
        break;
      case PowerUpKind.magnet:
        if (magnetTimer < 8) {
          magnetTimer = 8;
          magnetTimeTotal = 8;
        }
        break;
      case PowerUpKind.life:
      case PowerUpKind.bomb:
      case PowerUpKind.x2:
      case PowerUpKind.missiles:
      case PowerUpKind.slowmo:
        // Handled by the game (lives / screen-clear / score / ammo / time).
        break;
    }
  }

  void popShield() {
    shielded = false;
    game.add(ShockRing(position,
        color: CosmoPalette.cyan, from: 30, to: 74, life: 0.45));
    _invuln = 0.8;
  }

  /// Armed-loadout teleport: negate the incoming hit by warping home.
  /// Returns true when a charge was consumed.
  bool consumeTeleportCharge() {
    if (teleportCharges <= 0) return false;
    teleportCharges--;
    // Out in one flash, in with another; the ship grows out of the second.
    game.add(warpFlash(position));
    position = _home;
    _lastY = position.y;
    _target = position.clone();
    moveDir = Vector2.zero();
    _vel.setZero();
    _warpAge = 0;
    game.add(warpFlash(position));
    _invuln = 1.5;
    return true;
  }

  /// Armed-loadout score shield: returns true when a charge absorbed the
  /// would-be-lethal hit (caller restores health to 0.5).
  bool consumeScoreShieldCharge() {
    if (scoreShieldCharges <= 0) return false;
    scoreShieldCharges--;
    return true;
  }

  @override
  void update(double dt) {
    _fxTime += dt;
    if (down) {
      _downTimer -= dt;
      if (_downTimer <= 0) {
        flyIn();
        game.onShipReplaced();
      }
      return;
    }
    if (_invuln > 0) _invuln -= dt;
    if (protectTimer > 0) protectTimer -= dt;
    if (_warpAge < 1) _warpAge += dt;
    if (_hullBar > 0) _hullBar -= dt;
    _hullShown += (health.clamp(0.0, 1.0) - _hullShown) * math.min(1, dt * 9);
    final bubble = shielded || protectTimer > 0;
    _shieldAge = bubble ? _shieldAge + dt : 0;
    _shieldFade += ((bubble ? 1 : 0) - _shieldFade) * math.min(1, dt * 14);
    _ghost01 += ((ghosted ? 1 : 0) - _ghost01) * math.min(1, dt * 10);
    if (_damageFlash > 0) _damageFlash -= dt;
    if (speedTimer > 0) speedTimer -= dt;
    if (ghostTimer > 0) ghostTimer -= dt;
    if (magnetTimer > 0) magnetTimer -= dt;
    if (_weaponTimer > 0) {
      _weaponTimer -= dt;
      if (_weaponTimer <= 0) weapon = WeaponMode.single;
    }
    _exhaust.update(dt);
    if (_stripeSkinVersion != CosmoPalette.skinVersion) _rebuildStripe();

    // Multi-stop liveries (Prism) cycle their palette: lerp between
    // consecutive stops, one second per stop; the decal runs half a cycle
    // ahead so it always contrasts the hull. Re-targets the existing Paint
    // objects — no per-frame allocation beyond the immutable ColorFilter.
    if (_skinPaint != null && _livery.cycles) {
      final colors = _livery.colors;
      _skinTime += dt;
      final c = _paletteAt(colors, _skinTime);
      _skinPaint!.colorFilter = ColorFilter.mode(
          c.withValues(alpha: _skinTintAlpha), BlendMode.srcATop);
      _skinGlowPaint!.colorFilter = ColorFilter.mode(c, BlendMode.modulate);
      final d = _paletteAt(colors, _skinTime + colors.length / 2);
      final decalPaint = _decalPaint;
      if (decalPaint != null) {
        if (decalPaint.shader != null) {
          decalPaint.colorFilter = ColorFilter.mode(d, BlendMode.modulate);
        } else {
          decalPaint.color = d.withValues(alpha: decalPaint.color.a);
        }
      }
    }
    // Pulse decal: the band sweeps tail → nose, then rests off-hull.
    if (_livery.decal == LiveryDecal.pulse) {
      _pulseTime = (_pulseTime + dt) % _pulsePeriod;
      final f = math.min(1.0, _pulseTime / _pulseTravel);
      _pulseX = LiveryDecals.pulseStart +
          (LiveryDecals.pulseEnd - LiveryDecals.pulseStart) * f;
    }

    // ---- movement: smoothed velocity toward the desired vector ----
    // (d-pad direction OR pan-steer target with proportional braking)
    final desired = _desiredVelocity();
    final blend = math.min(1.0, dt * 9);
    _vel.x += (desired.x - _vel.x) * blend;
    _vel.y += (desired.y - _vel.y) * blend;
    position.y += _vel.y * dt;
    if (flyingIn) {
      _flyIn += dt;
      final t = (_flyIn / GameTuning.flyInSeconds).clamp(0.0, 1.0);
      final to = (_target?.x ?? _home.x).clamp(_leftBound, _rightBound);
      position.x = -size.x + (to + size.x) * Curves.easeOutCubic.transform(t);
      _vel.x = 0;
      if (!flyingIn) _invuln = math.max(_invuln, _graceAfterFlyIn);
    } else {
      position.x += _vel.x * dt;
    }
    if (!_knock.isZero()) {
      final step = _knock * math.min(1.0, dt * 16);
      position += step;
      _knock.sub(step);
      if (_knock.length2 < 0.25) _knock.setZero();
    }
    final cx = flyingIn
        ? position.x
        : position.x.clamp(_leftBound, _rightBound).toDouble();
    final cy = position.y.clamp(_topBound, _bottomBound).toDouble();
    if (cx != position.x) {
      position.x = cx;
      _vel.x = 0;
    }
    if (cy != position.y) {
      position.y = cy;
      _vel.y = 0;
    }

    // Banking pose from smoothed vertical velocity.
    if (dt > 0) {
      final vy = (position.y - _lastY) / dt;
      _vySmoothed += (vy - _vySmoothed) * math.min(1, dt * 10);
      _lastY = position.y;
    }

    _fireCooldown -= dt;
    if (game.autoFire &&
        _fireCooldown <= 0 &&
        !flyingIn &&
        game.phase == GamePhase.playing) {
      fire();
    }
  }

  static Color _paletteAt(List<Color> colors, double time) {
    final t = time % colors.length;
    final i = t.floor();
    return Color.lerp(colors[i], colors[(i + 1) % colors.length], t - i)!;
  }

  void _rebuildStripe() {
    _stripeSkinVersion = CosmoPalette.skinVersion;
    _stripePaint.shader = ui.Gradient.linear(
      const Offset(10 * _k, 0),
      const Offset(186 * _k, 0),
      [CosmoPalette.accent, CosmoPalette.secondary],
    );
  }

  /// The velocity the ship is trying to reach this frame.
  Vector2 _desiredVelocity() {
    if (!moveDir.isZero()) return moveDir * _moveSpeed;
    final target = _target;
    if (target == null) return Vector2.zero();
    final dest = Vector2(
      target.x.clamp(_leftBound, _rightBound).toDouble(),
      target.y.clamp(_topBound, _bottomBound).toDouble(),
    );
    final delta = dest - position;
    final dist = delta.length;
    if (dist < 2) return Vector2.zero();
    // Proportional braking near the destination — smooth arrival, no
    // overshoot jitter.
    final speed = math.min(_moveSpeed, dist * 10);
    return delta..scale(speed / dist);
  }

  void fire() {
    if (_fireCooldown > 0 || down) return;
    final up = game.upgrades;
    final cooldownScale = (speedBoosted ? 0.85 : 1.0) * game.fireCooldownScale;
    final spawnNose = nose;
    final dmg = 1 + up.bonusDamage;
    if (game.overdriveActive) {
      // Overdrive: a dense, piercing three-lane beam.
      for (final dy in const [-26.0, 0.0, 26.0]) {
        game.pools.playerBullet(
          spawn: spawnNose + Vector2(0, dy * 0.3),
          speed: 980,
          damage: GameTuning.overdriveDamage + up.bonusDamage,
          heavy: true,
          driftY: dy,
          pierce: up.pierce,
        );
      }
      _fireCooldown = GameTuning.overdriveFireCooldown;
      game.pools.muzzleFlash(spawnNose + Vector2(6, 0));
      GameAudio.shoot();
      return;
    }
    var speed = 520.0;
    switch (weapon) {
      case WeaponMode.single:
        game.pools.playerBullet(spawn: spawnNose, damage: dmg, pierce: up.pierce);
        _fireCooldown = 0.28 * cooldownScale;
        break;
      case WeaponMode.rapid:
        speed = 620;
        game.pools.playerBullet(
            spawn: spawnNose, speed: speed, damage: dmg, pierce: up.pierce);
        _fireCooldown = 0.12 * cooldownScale;
        break;
      case WeaponMode.spread:
        for (final dy in const [-90.0, 0.0, 90.0]) {
          game.pools.playerBullet(
              spawn: spawnNose, driftY: dy, damage: dmg, pierce: up.pierce);
        }
        _fireCooldown = 0.26 * cooldownScale;
        break;
      case WeaponMode.laser:
        speed = 820;
        game.pools.playerBullet(
          spawn: spawnNose,
          speed: speed,
          damage: 3 + up.bonusDamage,
          heavy: true,
          pierce: up.pierce,
        );
        _fireCooldown = 0.2 * cooldownScale;
        break;
    }
    // Run upgrades stack on top of whatever weapon is equipped.
    for (var i = 1; i <= up.extraParallelShots; i++) {
      final dy = (i.isOdd ? -1 : 1) * 9.0 * ((i + 1) ~/ 2);
      game.pools.playerBullet(
          spawn: spawnNose + Vector2(-4, dy), speed: speed, damage: dmg, pierce: up.pierce);
    }
    for (var i = 1; i <= up.sideShotPairs; i++) {
      final drift = 55.0 * i;
      game.pools.playerBullet(
          spawn: spawnNose, speed: speed, damage: dmg, driftY: -drift, pierce: up.pierce);
      game.pools.playerBullet(
          spawn: spawnNose, speed: speed, damage: dmg, driftY: drift, pierce: up.pierce);
    }
    game.pools.muzzleFlash(spawnNose + Vector2(6, 0));
    GameAudio.shoot();
  }

  @override
  void render(Canvas canvas) {
    if (down) return;
    final center = Offset(size.x / 2, size.y / 2);

    // Low hull: a red glow that beats behind the ship until it is repaired.
    if (health <= GameTuning.lowHull && !ghosted) {
      final beat = 0.5 + 0.5 * math.sin(_fxTime * 7);
      _lowHullPaint.color =
          Color.fromRGBO(255, 255, 255, 0.35 + 0.35 * beat);
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.scale(size.x * (0.8 + 0.1 * beat));
      canvas.drawCircle(Offset.zero, 1, _lowHullPaint);
      canvas.restore();
    }

    // Paint priority: ghost phase > fresh-damage red flash > the soft pulse
    // while untouchable > livery tint. Feedback always reads over the cosmetic.
    final pulsing = _invuln > 0 && protectTimer <= 0;
    var alpha = 1 - 0.5 * _ghost01;
    if (pulsing) {
      alpha *= 0.72 + 0.28 * math.cos(_invuln * math.pi * 2 * 3.5);
    }
    final Paint? feedback;
    if (_ghost01 < 0.05 && _damageFlash > 0) {
      feedback = _damagePaint
        ..colorFilter = ColorFilter.mode(
            CosmoPalette.danger.withValues(
                alpha: 0.85 * (_damageFlash / _damageFlashTotal)),
            BlendMode.srcATop);
    } else if (alpha < 0.98) {
      feedback = _fadePaint..color = Color.fromRGBO(255, 255, 255, alpha);
    } else {
      feedback = null;
    }
    final paint = feedback ?? _skinPaint;

    // Hull pose: banks with the climb, jolts back and rocks on a hit, grows
    // out of a warp.
    final hit = _damageFlash > 0 ? _damageFlash / _damageFlashTotal : 0.0;
    final angle = _bankAngle * (_vySmoothed / 320).clamp(-1.0, 1.0) +
        0.16 * hit * math.sin(_damageFlash * 46);
    final grow = popIn(_warpAge, 0.3);
    canvas.save();
    canvas.translate(center.dx - 7 * hit * hit, center.dy);
    canvas.rotate(angle);
    if (grow != 1) canvas.scale(grow);
    canvas.translate(-center.dx, -center.dy);

    // Livery glow halo behind everything.
    if (_skinGlowPaint != null) {
      canvas.drawCircle(center, size.x * 0.62, _skinGlowPaint!);
    }

    // Thrust behind the tail nozzle — neutral white art tinted with the
    // theme accent (gameplay feedback paints win while active). Full burn on
    // the way in.
    final burn = flyingIn ? 1.5 : 1.0;
    _exhaustSize.setValues(26 * burn, 26);
    _exhaustPos.setValues(9 - 26 * burn, size.y / 2 - 13);
    _exhaust.getSprite().render(
      canvas,
      position: _exhaustPos,
      size: _exhaustSize,
      overridePaint: feedback ?? CosmoPalette.accentTint,
    );

    _spriteLevel.render(canvas, size: size, overridePaint: paint);

    // Livery decal, clipped to the hull. Skipped while any gameplay
    // feedback paint is active so hits / ghost / pulse read clearly.
    final decalPaint = _decalPaint;
    if (decalPaint != null && feedback == null) {
      canvas.save();
      canvas.clipPath(_hullClip);
      final decalPath = _decalPath;
      if (decalPath != null) {
        canvas.drawPath(decalPath, decalPaint);
        final edge = _decalEdgePaint;
        if (edge != null) canvas.drawPath(_splitEdgePath, edge);
      } else {
        canvas.translate(_pulseX * _k, 0);
        canvas.drawRect(_pulseRect, decalPaint);
      }
      canvas.restore();
    }

    // Theme-tinted prism stripe along the hull centreline.
    _stripePaint.color = Color.fromRGBO(255, 255, 255, alpha);
    canvas.drawPath(_stripePath, _stripePaint);
    canvas.restore();

    // Shield bubble: the one-hit [shielded] power-up OR the timed post-revive
    // protection window. Swells in, fades out, flickers before it runs out.
    if (_shieldFade > 0.02) {
      var a = _shieldFade;
      if (!shielded && protectTimer > 0 && protectTimer < 1) {
        a *= 0.65 + 0.35 * math.cos(protectTimer * math.pi * 2 * 4);
      }
      final k = shielded || protectTimer > 0 ? popIn(_shieldAge, 0.3) : 1.0;
      final w = (size.x + 14) * k, h = (size.y + 20) * k;
      _shieldPos.setValues(center.dx - w / 2, center.dy - h / 2);
      _shieldSize.setValues(w, h);
      _shieldSprite.render(
        canvas,
        position: _shieldPos,
        size: _shieldSize,
        overridePaint: _shieldPaint
          ..color = Color.fromRGBO(255, 255, 255, a.clamp(0.0, 1.0)),
      );
    }

    _renderHullBar(canvas);
  }

  /// Hull left, right where the player is looking. Stays while it is low.
  void _renderHullBar(Canvas canvas) {
    final low = health <= GameTuning.lowHull;
    final a = low ? 1.0 : (_hullBar / 0.4).clamp(0.0, 1.0);
    if (a <= 0 || flyingIn) return;
    const w = 40.0;
    final x = (size.x - w) / 2, y = size.y + 9;
    _hullPaint
      ..strokeWidth = 3
      ..color = Color.fromRGBO(244, 243, 247, 0.22 * a);
    canvas.drawLine(Offset(x, y), Offset(x + w, y), _hullPaint);
    if (_hullShown <= 0.02) return;
    _hullPaint.color =
        (low ? CosmoPalette.danger : CosmoPalette.ink).withValues(alpha: a);
    canvas.drawLine(Offset(x, y), Offset(x + w * _hullShown, y), _hullPaint);
  }

  @override
  void onCollisionStart(Set<Vector2> intersectionPoints, PositionComponent other) {
    super.onCollisionStart(intersectionPoints, other);
    if (down || flyingIn) return;
    if (other is EnemyShip) {
      // Ghost mode: pass straight through hostiles.
      if (ghosted) return;
      if (_invuln <= 0) game.onPlayerHit(other.contactDamage);
      other.takeDamage(2);
    }
  }
}

/// A faint neon wall that fades in only while the ship presses against
/// its right movement bound — the engagement zone reads as "my zone"
/// instead of the controls feeling stuck, with no permanent line on the
/// clean playfield.
class BoundaryGlow extends PositionComponent
    with HasGameReference<CosmoStrikeGame> {
  BoundaryGlow() : super(priority: 3);

  double _intensity = 0;
  double _age = 0;

  final Paint _halo = Paint()
    ..strokeWidth = 12
    ..strokeCap = StrokeCap.round;
  final Paint _core = Paint()..strokeWidth = 1.5;

  @override
  void update(double dt) {
    _age += dt;
    final p = game.player;
    final pressing = p.position.x >= p.rightBound - 6;
    final target = pressing ? 1.0 : 0.0;
    _intensity +=
        (target - _intensity) * math.min(1, dt * (pressing ? 12 : 4));
  }

  @override
  void render(Canvas canvas) {
    if (_intensity < 0.04) return;
    final p = game.player;
    final x = p.rightBound + p.size.x / 2 + 6;
    final top = game.playfieldTop + 6;
    final bottom = game.playfieldBottom - 6;
    final shimmer = 0.8 + 0.2 * math.sin(_age * 9);
    // Soft halo + crisp core line.
    _halo.color =
        CosmoPalette.accent.withValues(alpha: 0.08 * _intensity * shimmer);
    _core.color =
        CosmoPalette.accent.withValues(alpha: 0.45 * _intensity * shimmer);
    canvas.drawLine(Offset(x, top), Offset(x, bottom), _halo);
    canvas.drawLine(Offset(x, top), Offset(x, bottom), _core);
  }
}
