import 'dart:math' as math;

import 'package:flame/collisions.dart';
import 'package:flame/components.dart';
import 'package:flame/flame.dart';
import 'package:flutter/painting.dart';

import '../cosmo_strike_game.dart';
import '../game_assets.dart';
import '../game_audio.dart';
import '../lcd/lcd_screen.dart';
import 'boss.dart';
import 'bosses/boss_pod.dart';
import 'enemy.dart';
import 'fx.dart';
import 'player_ship.dart';
import 'terrain.dart';

/// A pooled bullet fired by the player. Travels right; damages enemies,
/// bosses, and destructible obstacles. Never removed from the tree —
/// [activate]/[deactivate] recycle it through [GamePools].
class PlayerBullet extends PositionComponent
    with CollisionCallbacks, HasGameReference<CosmoStrikeGame> {
  PlayerBullet()
      : super(size: Vector2(22, 8), anchor: Anchor.center, priority: 5) {
    position.setValues(-9999, -9999);
  }

  bool active = false;
  double speed = 520;
  int damage = 1;

  /// Laser-tier shots use the heavy bolt sprite.
  bool heavy = false;

  /// Vertical drift for the spread fan.
  double driftY = 0;

  /// Enemies this shot can still pass through (Piercing Rounds).
  int pierceLeft = 0;

  late final RectangleHitbox _hitbox =
      RectangleHitbox(collisionType: CollisionType.inactive);

  /// The picture it flies with (flight recorder).
  String get asset => heavy ? GameAssets.bulletPlayerHeavy : GameAssets.bulletPlayer;

  static Sprite? _normalSprite;
  static Sprite? _heavySprite;

  Sprite get _sprite => heavy
      ? (_heavySprite ??=
          Sprite(Flame.images.fromCache(GameAssets.bulletPlayerHeavy)))
      : (_normalSprite ??=
          Sprite(Flame.images.fromCache(GameAssets.bulletPlayer)));

  @override
  Future<void> onLoad() async {
    add(_hitbox);
  }

  void activate({
    required Vector2 spawn,
    double speed = 520,
    int damage = 1,
    bool heavy = false,
    double driftY = 0,
    int pierce = 0,
  }) {
    pierceLeft = pierce;
    this.speed = speed;
    this.damage = damage;
    this.heavy = heavy;
    this.driftY = driftY;
    size.setValues(heavy ? 25 : 22, heavy ? 10 : 8);
    position.setFrom(spawn);
    active = true;
    _hitbox.collisionType = CollisionType.active;
  }

  void deactivate() {
    if (!active) return;
    active = false;
    _hitbox.collisionType = CollisionType.inactive;
    position.setValues(-9999, -9999);
  }

  @override
  void update(double dt) {
    if (!active) return;
    position.x += speed * dt;
    if (driftY != 0) position.y += driftY * dt;
    if (position.x > game.size.x + 20) deactivate();
  }

  @override
  void render(Canvas canvas) {
    if (!active) return;
    // A solid dash: ours. Hostile fire is always a pointed star.
    _sprite.renderDots(canvas, size);
  }

  @override
  void onCollisionStart(Set<Vector2> intersectionPoints, PositionComponent other) {
    super.onCollisionStart(intersectionPoints, other);
    if (!active) return;
    if (other is EnemyShip) {
      game.pools.hitSpark(position);
      other.takeDamage(damage);
      if (pierceLeft > 0) {
        pierceLeft--;
      } else {
        deactivate();
      }
    } else if (other is EnemyBullet) {
      // Intercept: only HEAVY shots (laser tier, Overdrive) shoot incoming
      // fire out of the sky (+10 pts). The regular gun passes through it,
      // so dodging is the player's job. Regular shots pop on the first
      // hit; boss energy bolts take a few hits (hitsRequired).
      if (heavy && other.active && other.canBeShotDown) {
        game.pools.hitSpark(other.position);
        other.hitsTaken++;
        if (other.hitsTaken >= other.hitsRequired) {
          game.addScore(10);
          other.deactivate();
        } else {
          other.flashHit();
        }
      }
    } else if (other is Boss) {
      game.pools.hitSpark(position);
      other.takeDamage(damage);
      deactivate();
    } else if (other is BossPod) {
      game.pools.hitSpark(position);
      other.takeDamage(damage);
      deactivate();
    } else if (other is TerrainObstacle && other.destructible) {
      game.pools.hitSpark(position);
      other.takeDamage(damage);
      deactivate();
    }
  }
}

/// The special weapon: a missile with a small area-of-effect blast.
/// Big damage on direct hit + splash to everything nearby. Rare enough
/// to stay unpooled.
class PlayerMissile extends PositionComponent
    with CollisionCallbacks, HasGameReference<CosmoStrikeGame> {
  PlayerMissile({required Vector2 spawn})
      : super(
          position: spawn,
          size: Vector2(29, 12),
          anchor: Anchor.center,
          priority: 6,
        );

  static const int directDamage = 8;
  static const int splashDamage = 3;
  static const double splashRadius = 80;

  double _speed = 320;

  late final Sprite _sprite =
      Sprite(Flame.images.fromCache(GameAssets.missilePlayer));

  @override
  Future<void> onLoad() async {
    add(RectangleHitbox(collisionType: CollisionType.active));
  }

  @override
  void update(double dt) {
    _speed += 900 * dt; // accelerates after launch
    position.x += _speed * dt;
    if (position.x > game.size.x + 30) removeFromParent();
  }

  @override
  void render(Canvas canvas) {
    _sprite.renderDots(canvas, size);
  }

  void _detonate(PositionComponent directTarget) {
    game.add(explosionBig(position));
    // Direct hit.
    if (directTarget is EnemyShip) directTarget.takeDamage(directDamage);
    if (directTarget is Boss) directTarget.takeDamage(directDamage);
    if (directTarget is BossPod) directTarget.takeDamage(directDamage);
    if (directTarget is TerrainObstacle && directTarget.destructible) {
      directTarget.takeDamage(directDamage);
    }
    // Splash to everything else nearby.
    for (final e in game.children.whereType<EnemyShip>().toList()) {
      if (!identical(e, directTarget) &&
          e.position.distanceTo(position) <= splashRadius) {
        e.takeDamage(splashDamage);
      }
    }
    for (final p in game.children.whereType<BossPod>().toList()) {
      if (!identical(p, directTarget) &&
          p.position.distanceTo(position) <= splashRadius) {
        p.takeDamage(splashDamage);
      }
    }
    for (final b in game.children.whereType<Boss>().toList()) {
      if (!identical(b, directTarget) &&
          b.position.distanceTo(position) <= splashRadius + 40) {
        b.takeDamage(splashDamage);
      }
    }
    // The blast also sweeps incoming fire (ALL of it, boss bolts
    // included) — missiles double as a panic button.
    game.pools.clearEnemyBulletsWithin(position, splashRadius);
    removeFromParent();
  }

  @override
  void onCollisionStart(Set<Vector2> intersectionPoints, PositionComponent other) {
    super.onCollisionStart(intersectionPoints, other);
    if (other is EnemyShip ||
        other is Boss ||
        other is BossPod ||
        (other is TerrainObstacle && other.destructible)) {
      _detonate(other);
    }
  }
}

/// A pooled bullet fired by an enemy/boss. Travels along [velocity];
/// damages the player. Slow-mo scales its time; a ghosted player phases
/// through it.
class EnemyBullet extends PositionComponent
    with CollisionCallbacks, HasGameReference<CosmoStrikeGame> {
  EnemyBullet()
      : super(size: Vector2.all(14), anchor: Anchor.center, priority: 5) {
    position.setValues(-9999, -9999);
  }

  bool active = false;
  final Vector2 velocity = Vector2.zero();
  double damage = 0.34;
  bool fromBoss = false;

  /// Mortar lobs: vertical acceleration giving an arcing trajectory.
  double gravity = 0;

  /// Shells burst when this runs out (0 = never), hurting within
  /// [blastRadius].
  double _fuse = 0;
  static const double blastRadius = 46;

  /// Curtain shots: fly out to this row, then straight on.
  double? _laneY;
  double? get laneY => _laneY;
  bool _grazed = false;

  /// Turns back at the top and bottom of the field.
  bool bounces = false;

  /// When the fuse runs out: this many shots, fanned out around straight left.
  int split = 0;
  static const double splitSpread = 0.5;

  /// Intercept durability. Regular enemy shots and mortar shells pop on the
  /// first player hit; boss energy bolts are tougher and take several hits
  /// before they break, so countering boss fire is a deliberate effort.
  int hitsTaken = 0;
  int get hitsRequired => (fromBoss && gravity == 0) ? 3 : 1;

  /// Brief per-hit feedback timer (set by [flashHit]) — drives a flash/swell
  /// in render so a bolt that's been hit-but-not-destroyed reads as damaged.
  double _hitFlash = 0;

  /// All incoming fire can now be shot down — boss energy bolts just take
  /// [hitsRequired] hits. (Charge beams are a separate BossBeam component,
  /// not an EnemyBullet, so they stay unblockable.)
  bool get canBeShotDown => true;

  /// Register a non-lethal intercept hit for the flash feedback.
  void flashHit() => _hitFlash = 0.12;

  // Graze ring: closer than the outer radius but not dead-center (a
  // straight hit is a hit, not a graze). Center-to-center, squared.
  static const double _grazeOuter = 48;
  static const double _grazeInner2 = 24 * 24;

  late final CircleHitbox _hitbox =
      CircleHitbox(collisionType: CollisionType.inactive);

  static final Paint _hitFlashPaint = Paint();
  static final Paint _shellBlink = Paint()
    ..colorFilter =
        const ColorFilter.mode(Color(0x90000000), BlendMode.srcATop);
  static Sprite? _enemySprite;
  static Sprite? _bossSprite;
  static Sprite? _mortarSprite;

  bool get _isMortar => gravity != 0 || split > 0;

  /// The picture it flies with (flight recorder).
  String get asset => _isMortar
      ? GameAssets.mortarShell
      : fromBoss
          ? GameAssets.bulletBoss
          : GameAssets.bulletEnemy;

  Sprite get _sprite => _isMortar
      ? (_mortarSprite ??=
          Sprite(Flame.images.fromCache(GameAssets.mortarShell)))
      : fromBoss
          ? (_bossSprite ??=
              Sprite(Flame.images.fromCache(GameAssets.bulletBoss)))
          : (_enemySprite ??=
              Sprite(Flame.images.fromCache(GameAssets.bulletEnemy)));

  @override
  Future<void> onLoad() async {
    add(_hitbox);
  }

  void activate({
    required Vector2 spawn,
    required Vector2 velocity,
    double damage = 0.34,
    bool fromBoss = false,
    double gravity = 0,
    double fuse = 0,
    double? laneY,
    bool bounces = false,
    int split = 0,
  }) {
    this.bounces = bounces;
    this.split = split;
    _fuse = fuse;
    _laneY = laneY;
    this.velocity.setFrom(velocity);
    this.damage = damage;
    this.fromBoss = fromBoss;
    this.gravity = gravity;
    _grazed = false;
    _fade = 0;
    hitsTaken = 0;
    _hitFlash = 0;
    final side = gravity != 0 || split > 0 ? 30.0 : (fromBoss ? 18.0 : 14.0);
    size.setValues(side, side);
    position.setFrom(spawn);
    active = true;
    _hitbox.collisionType = CollisionType.active;
  }

  void deactivate() {
    if (!active) return;
    active = false;
    _hitbox.collisionType = CollisionType.inactive;
    position.setValues(-9999, -9999);
  }

  /// Harmless at once, but fades out where it is (cleared bullets).
  void vanish() {
    if (!active) return;
    active = false;
    _hitbox.collisionType = CollisionType.inactive;
    _fade = _fadeSeconds;
  }

  static const double _fadeSeconds = 0.22;
  double _fade = 0;
  static final Paint _fadePaint = Paint();

  @override
  void update(double dt) {
    if (!active) {
      if (_fade > 0) {
        _fade -= dt;
        if (_fade <= 0) position.setValues(-9999, -9999);
      }
      return;
    }
    // Slow-mo power-up stretches enemy time.
    final scaledDt = dt * game.enemyTimeScale;
    if (_hitFlash > 0) _hitFlash -= dt;
    position += velocity * scaledDt;
    if (gravity != 0) {
      // Exact, so a shell comes down on its mark at any frame rate.
      position.y += gravity * scaledDt * scaledDt / 2;
      velocity.y += gravity * scaledDt;
    }
    if (bounces &&
        ((position.y < game.playfieldTop + 10 && velocity.y < 0) ||
            (position.y > game.playfieldBottom - 10 && velocity.y > 0))) {
      velocity.y = -velocity.y;
    }
    final lane = _laneY;
    if (lane != null && (lane - position.y) * velocity.y <= 0) {
      position.y = lane;
      velocity.y = 0;
      _laneY = null;
    }
    if (_fuse > 0) {
      _fuse -= scaledDt;
      if (_fuse <= 0) {
        _burst();
        return;
      }
    }
    // Graze: once per bullet, while the player can actually be hit (no
    // free meter during ghost/invuln windows).
    if (!_grazed) {
      final p = game.player;
      if (!p.ghosted && !p.isInvulnerable) {
        final d2 = position.distanceToSquared(p.position);
        final outer = _grazeOuter * game.upgrades.grazeRangeScale;
        if (d2 < outer * outer && d2 > _grazeInner2) {
          _grazed = true;
          game.onGraze(position.clone());
        }
      }
    }
    if (position.x < -20 ||
        position.x > game.size.x + 30 ||
        // A shell may arc over the top of the screen on its way.
        (position.y < -20 && _fuse <= 0) ||
        position.y > game.size.y + 20) {
      deactivate();
    }
  }

  /// The angles a split shell throws its shots at.
  static List<double> splitAngles(int count) => [
        for (var i = 0; i < count; i++)
          math.pi + (count <= 1 ? 0 : (i / (count - 1)) * 2 - 1) * splitSpread,
      ];

  void _burst() {
    if (split > 0) {
      final at = position.clone();
      final speed = velocity.length * 1.25;
      final shots = splitAngles(split);
      game.add(explosionSmall(at, scale: 1.2));
      GameAudio.enemyDown();
      deactivate();
      for (final a in shots) {
        game.pools.enemyBullet(
          spawn: at,
          velocity: Vector2(math.cos(a), math.sin(a)) * speed,
          damage: 0.25,
          fromBoss: true,
        );
      }
      return;
    }
    final p = game.player;
    final near = position.distanceTo(p.position) < blastRadius + 8;
    game.add(explosionBig(position.clone()));
    GameAudio.enemyDown();
    if (near && !p.ghosted && !p.down) game.onPlayerHit(damage, cause: HitCause.mortar);
    deactivate();
  }

  @override
  void render(Canvas canvas) {
    if (!active) {
      if (_fade <= 0) return;
      final t = _fade / _fadeSeconds;
      _sprite.renderDots(canvas, size,
          paint: _fadePaint..color = Color.fromRGBO(255, 255, 255, t));
      return;
    }
    if (_isMortar) {
      // Blinks, faster and faster, until it goes off.
      final blink = (_fuse < 0.4 ? _fuse * 16 : _fuse * 7).floor().isOdd;
      _sprite.renderDots(canvas, size, paint: blink ? _shellBlink : null);
      return;
    }
    // Damaged-but-alive boss bolt: a brief white swell so the player sees
    // their hits landing on the way to the 3-hit break.
    if (_hitFlash > 0) {
      final t = (_hitFlash / 0.12).clamp(0.0, 1.0);
      final swell = 1.0 + 0.28 * t;
      canvas.save();
      canvas.translate(size.x / 2, size.y / 2);
      canvas.scale(swell);
      canvas.translate(-size.x / 2, -size.y / 2);
      _sprite.renderDots(canvas, size);
      _hitFlashPaint.color = Color.fromRGBO(255, 255, 255, 0.55 * t);
      canvas.drawCircle(
        Offset(size.x / 2, size.y / 2),
        size.x / 2,
        _hitFlashPaint,
      );
      canvas.restore();
      return;
    }
    _sprite.renderDots(canvas, size);
  }

  @override
  void onCollisionStart(Set<Vector2> intersectionPoints, PositionComponent other) {
    super.onCollisionStart(intersectionPoints, other);
    if (!active) return;
    if (other is PlayerShip) {
      // Ghost mode: shots pass straight through the phased-out ship.
      if (game.player.ghosted || game.player.down) return;
      if (_isMortar) {
        _burst();
        return;
      }
      game.onPlayerHit(damage);
      deactivate();
    }
  }
}
