import 'dart:math' as math;

import 'package:flame/collisions.dart';
import 'package:flame/components.dart';
import 'package:flame/flame.dart';
import 'package:flutter/animation.dart' show Curves;
import 'package:flutter/painting.dart';

import '../cosmo_strike_game.dart';
import '../game_audio.dart';
import '../lcd/lcd_screen.dart';
import '../levels/level_def.dart';
import '../levels/terrain_profile.dart';
import 'fx.dart';
import 'player_ship.dart';

/// A scrolling, horizontally-tileable terrain band (floor or ceiling)
/// whose height is driven by the level's [TerrainProfile] over playing
/// time — the corridor visibly narrows for tunnels/pinch points and
/// relaxes back.
///
/// Rendering: the strip art tiles with a wrapping scroll offset — the
/// scroll is render-only. Collision: ONE [RectangleHitbox] spanning the
/// full width, inset to the strip's solid band so grazing the jagged
/// silhouette never registers; the hitbox is MUTATED in place as the
/// band animates (no rebuild, no broadphase churn). The crash rule
/// (damage + bounce + anti-grind invulnerability) lives in
/// [CosmoStrikeGame.onTerrainCrash].
///
/// Fairness: band growth is rate-clamped (terrain can never out-run the
/// player) and a band that grows INTO the ship displaces it without
/// damage — only player-initiated contact hurts.
class TerrainStrip extends PositionComponent
    with CollisionCallbacks, HasGameReference<CosmoStrikeGame> {
  TerrainStrip({
    required this.asset,
    this.tallAsset,
    required this.isCeiling,
    required this.bandHeight,
    this.profile = TerrainProfile.neutral,
    this.scrollSpeed = 140,
  })  : _band = bandHeight,
        super(priority: -50);

  final String asset;

  /// Taller art variant used once the band swells past ~1.5x base so
  /// tunnel/canyon squeezes don't stretch-blur the strip.
  final String? tallAsset;
  final bool isCeiling;

  /// The biome's BASE band height; the profile multiplies on top.
  final double bandHeight;
  final TerrainProfile profile;
  final double scrollSpeed;

  /// Maximum growth rate — slower than any player vertical speed.
  static const double _maxGrowPerSecond = 60;
  static const double _maxShrinkPerSecond = 140;

  double _band;
  // Scrolled share of one tile, per art: survives the band changing height.
  double _scroll = 0;
  double _tallScroll = 0;
  late final Sprite _sprite = Sprite(Flame.images.fromCache(asset));
  late final Sprite? _tallSprite = tallAsset == null
      ? null
      : Sprite(Flame.images.fromCache(tallAsset!));

  /// Keeps the art's aspect: the strip is scaled to the band height.
  /// Pixel art is never scaled: the band shows more or less of it.
  double _tileWidth(Sprite s) => _pixelArt
      ? s.image.width * LcdScreen.cell
      : _band * (s.image.width / s.image.height);

  /// Bundled strips are pixel art, 64 dots deep, with the solid edge on this
  /// row; level packs bring large painted strips.
  static const int _solidRow = 10;
  late final bool _pixelArt = _sprite.image.height <= 64;
  late final RectangleHitbox _hitbox;

  /// 0 = normal art, 1 = tall art; crossfades when the band outgrows the first.
  double _tall01 = 0;
  static final Paint _dotPaint = Paint()..isAntiAlias = false;
  final Paint _artPaint = Paint()
    ..filterQuality = FilterQuality.medium
    ..colorFilter = lcdArtBoost;

  /// Level-pack art is painted dark; a full-ink copy peeking out one and a
  /// half dots above it draws the deadly edge as clearly as the pixel strips.
  final Paint _rimPaint = Paint()
    ..filterQuality = FilterQuality.medium
    ..colorFilter =
        const ColorFilter.mode(Color(0xFFFFFFFF), BlendMode.srcIn);

  /// Slides in from outside the screen when a level starts (drawing only).
  double _slideAge = 0;
  static const double _slideSeconds = 0.9;

  /// Current animated band height.
  double get currentBand => _band;

  /// Y of the solid collision edge (top of the floor's solid band /
  /// bottom of the ceiling's) — the live playfield boundary.
  double get solidEdgeY =>
      isCeiling ? _band * 0.65 : game.size.y - _band * 0.65;

  /// Visual surface line — ground units / hazards stand here.
  double get surfaceY => isCeiling ? _band * 0.5 : game.size.y - _band * 0.5;

  /// Live scroll speed including profile + set-piece multipliers.
  double get currentScrollSpeed =>
      scrollSpeed *
      profile.scrollAt(game.levelClock) *
      game.setPieceScrollScale;

  @override
  Future<void> onLoad() async {
    _layout(game.size);
    // Solid band: the art's silhouette occupies roughly the inner 2/3 of
    // the strip; inset the hitbox so only a real-looking impact counts.
    final inset = _band * 0.35;
    _hitbox = RectangleHitbox(
      collisionType: CollisionType.passive,
      position: Vector2(0, isCeiling ? 0 : inset),
      size: Vector2(size.x, _band - inset),
    );
    add(_hitbox);
  }

  void _layout(Vector2 gameSize) {
    size = Vector2(gameSize.x, _band);
    position = Vector2(0, isCeiling ? 0 : gameSize.y - _band);
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    if (isLoaded) _layout(size);
  }

  @override
  void update(double dt) {
    final scaledDt = dt * game.enemyTimeScale;
    final step = currentScrollSpeed * scaledDt;
    _scroll = (_scroll + step / _tileWidth(_sprite)) % 1;
    final tall = _tallSprite;
    if (tall != null) {
      _tallScroll = (_tallScroll + step / _tileWidth(tall)) % 1;
      final to = _band > bandHeight * 1.5 ? 1.0 : 0.0;
      _tall01 += (to - _tall01).clamp(-dt / 0.35, dt / 0.35);
    }
    if (_slideAge < _slideSeconds) _slideAge += dt;

    final clock = game.levelClock;
    final target = bandHeight *
        (isCeiling ? profile.ceilAt(clock) : profile.floorAt(clock)) *
        (isCeiling ? game.setPieceCeilScale : game.setPieceFloorScale);
    if ((target - _band).abs() > 0.01) {
      final prev = _band;
      if (target > _band) {
        _band = math.min(target, _band + _maxGrowPerSecond * scaledDt);
      } else {
        _band = math.max(target, _band - _maxShrinkPerSecond * scaledDt);
      }
      _applyBand();
      if (_band > prev) _pushPlayerOut();
    }
  }

  /// Re-layout the strip + mutate the one hitbox to the animated band.
  void _applyBand() {
    size.setValues(game.size.x, _band);
    position.y = isCeiling ? 0 : game.size.y - _band;
    final inset = _band * 0.35;
    _hitbox.position.setValues(0, isCeiling ? 0 : inset);
    _hitbox.size.setValues(size.x, _band - inset);
  }

  /// A band that grew into the ship displaces it — no damage, no bounce.
  void _pushPlayerOut() {
    final p = game.player;
    final half = p.size.y / 2 + 2;
    if (isCeiling) {
      if (p.position.y - half < solidEdgeY) {
        p.pushOutY(solidEdgeY + half);
      }
    } else {
      if (p.position.y + half > solidEdgeY) {
        p.pushOutY(solidEdgeY - half);
      }
    }
  }

  @override
  void render(Canvas canvas) {
    final slide = 1 -
        Curves.easeOutCubic
            .transform((_slideAge / _slideSeconds).clamp(0.0, 1.0));
    canvas.save();
    if (slide > 0) canvas.translate(0, _band * slide * (isCeiling ? -1 : 1));
    if (isCeiling) {
      // Flip the floor-style art upside down for ceiling bands.
      canvas.translate(0, size.y);
      canvas.scale(1, -1);
    }
    if (_pixelArt) {
      _dots(canvas);
      canvas.restore();
      return;
    }
    // One art fades fully in before the other fades out: no see-through dip.
    final tall = _tallSprite;
    if (_tall01 < 1) {
      _tiles(canvas, _sprite, _scroll, ((1 - _tall01) * 2).clamp(0.0, 1.0));
    }
    if (tall != null && _tall01 > 0) {
      _tiles(canvas, tall, _tallScroll, (_tall01 * 2).clamp(0.0, 1.0));
    }
    canvas.restore();
  }

  /// Hills stand on the solid edge; what is below it only gets uncovered.
  void _dots(Canvas canvas) {
    final width = _tileWidth(_sprite);
    final y = _band * 0.35 - _solidRow * LcdScreen.cell;
    for (double x = -_scroll * width; x < size.x; x += width) {
      _sprite.render(canvas,
          position: Vector2(x, y),
          size: Vector2(width, _sprite.image.height * LcdScreen.cell),
          overridePaint: _dotPaint);
    }
  }

  /// Enough tiles to cover the width plus the wrap seam.
  void _tiles(Canvas canvas, Sprite sprite, double scroll, double alpha) {
    _artPaint.color = Color.fromRGBO(255, 255, 255, alpha);
    _rimPaint.color = _artPaint.color;
    final width = _tileWidth(sprite);
    for (double x = -scroll * width; x < size.x; x += width) {
      final to = Vector2(width, _band);
      sprite.render(canvas,
          position: Vector2(x, -LcdScreen.cell * 1.5),
          size: to,
          overridePaint: _rimPaint);
      sprite.render(canvas,
          position: Vector2(x, 0), size: to, overridePaint: _artPaint);
    }
  }

  @override
  void onCollisionStart(Set<Vector2> intersectionPoints, PositionComponent other) {
    super.onCollisionStart(intersectionPoints, other);
    if (other is PlayerShip) {
      game.onTerrainCrash(this);
    }
  }
}

/// A biome obstacle: grounded hazards ride the floor strip; drifting ones
/// (asteroids) float through open space with a slow sine bob + rotation.
/// Destructible specs (hp > 0) can be shot for points; hp == 0 hazards are
/// indestructible scenery you simply must not touch.
class TerrainObstacle extends PositionComponent
    with CollisionCallbacks, HasGameReference<CosmoStrikeGame> {
  TerrainObstacle({required this.spec, required Vector2 spawn})
      : hp = spec.hp,
        super(
          position: spawn,
          size: Vector2(spec.width, spec.height),
          anchor: Anchor.center,
          priority: 7,
        );

  final ObstacleSpec spec;
  int hp;

  double _age = 0;
  late final double _baseY = position.y;
  late final double _spin =
      spec.grounded ? 0 : (game.rng.nextDouble() - 0.5) * 1.2;
  late final Sprite _sprite = Sprite(Flame.images.fromCache(spec.asset));

  bool get destructible => spec.hp > 0;

  @override
  Future<void> onLoad() async {
    if (spec.grounded) {
      add(RectangleHitbox(
        collisionType: CollisionType.passive,
        size: Vector2(size.x * 0.6, size.y * 0.7),
        position: Vector2(size.x * 0.2, size.y * 0.3),
      ));
    } else {
      add(CircleHitbox(
        collisionType: CollisionType.passive,
        radius: size.x * 0.38,
        position: size / 2 - Vector2.all(size.x * 0.38),
      ));
    }
  }

  @override
  void update(double dt) {
    if (_flash > 0) _flash -= dt;
    dt *= game.enemyTimeScale;
    _age += dt;
    if (spec.grounded) {
      // Ride the floor strip at the live terrain scroll speed.
      position.x -= game.terrainScrollSpeed * dt;
      position.y = game.floorSurfaceY - size.y * 0.42;
    } else {
      position.x -= 126 * game.terrainScrollScale * dt;
      position.y = _baseY + math.sin(_age * 1.4) * 14;
      angle += _spin * dt;
    }
    if (position.x < -size.x) removeFromParent();
  }

  void takeDamage(int dmg) {
    if (!destructible) return;
    hp -= dmg;
    if (hp <= 0) {
      GameAudio.enemyDown();
      game.add(explosionSmall(position));
      game.addScore(spec.points);
      removeFromParent();
    } else {
      _flash = 0.09;
    }
  }

  double _flash = 0;
  static final Vector2 _rimAt = Vector2(0, -LcdScreen.cell);
  static final Paint _rimPaint = Paint()
    ..filterQuality = FilterQuality.medium
    ..colorFilter =
        const ColorFilter.mode(Color(0xFFFFFFFF), BlendMode.srcIn);
  static final Paint _packPaint = Paint()..colorFilter = lcdArtBoost;
  static final Paint _flashPaint = Paint()
    ..colorFilter =
        const ColorFilter.mode(Color(0xB0000000), BlendMode.srcATop);

  @override
  void render(Canvas canvas) {
    if (!_sprite.isPixelArt) {
      _sprite.render(canvas,
          position: _rimAt, size: size, overridePaint: _rimPaint);
    }
    _sprite.renderDots(canvas, size,
        paint: _flash > 0
            ? _flashPaint
            : _sprite.isPixelArt
                ? null
                : _packPaint);
  }

  @override
  void onCollisionStart(Set<Vector2> intersectionPoints, PositionComponent other) {
    super.onCollisionStart(intersectionPoints, other);
    if (other is PlayerShip) {
      game.onTerrainCrash(this);
    }
  }
}

/// Spawns biome obstacles on a density budget ([LevelDef.obstaclesPerTenSeconds]),
/// hard-capped at [maxAlive] live obstacles so terrain never floods the
/// collision broadphase or the screen.
class ObstacleSpawner extends Component with HasGameReference<CosmoStrikeGame> {
  ObstacleSpawner({required this.biome, required this.perTenSeconds});

  final BiomeDef biome;
  final double perTenSeconds;

  static const int maxAlive = 6;

  double _accumulator = 0;

  @override
  void update(double dt) {
    if (game.phase != GamePhase.playing || biome.obstacles.isEmpty) return;
    // The boss is enough to look out for.
    if (game.boss != null) return;
    _accumulator += dt * game.enemyTimeScale * (perTenSeconds / 10);
    if (_accumulator < 1) return;
    _accumulator -= 1;

    if (game.children.whereType<TerrainObstacle>().length >= maxAlive) return;

    final spec = _pickSpec();
    final Vector2 spawn;
    if (spec.grounded) {
      spawn = Vector2(game.size.x + spec.width, game.floorSurfaceY);
    } else {
      final top = game.playfieldTop + spec.height / 2;
      final bottom = game.playfieldBottom - spec.height / 2;
      spawn = Vector2(
        game.size.x + spec.width,
        top + game.rng.nextDouble() * math.max(1, bottom - top),
      );
    }
    game.add(TerrainObstacle(spec: spec, spawn: spawn));
  }

  ObstacleSpec _pickSpec() {
    final total = biome.obstacles.fold<double>(0, (s, o) => s + o.weight);
    var roll = game.rng.nextDouble() * total;
    for (final spec in biome.obstacles) {
      roll -= spec.weight;
      if (roll <= 0) return spec;
    }
    return biome.obstacles.last;
  }
}
