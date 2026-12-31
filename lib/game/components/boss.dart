import 'dart:math' as math;

import 'package:flame/collisions.dart';
import 'package:flame/components.dart';
import 'package:flame/flame.dart';
import 'package:flutter/painting.dart';

import '../cosmo_palette.dart';
import '../../l10n/tr.dart';
import '../cosmo_strike_game.dart';
import '../game_audio.dart';
import '../lcd/lcd_screen.dart';
import '../levels/level_def.dart';
import '../tuning.dart';
import 'bosses/boss_attacks.dart';
import 'bosses/boss_brain.dart';
import 'bosses/boss_pod.dart';
import 'enemy.dart';
import 'formation_unit.dart';
import 'fx.dart';
import 'player_ship.dart';
import 'telegraph.dart';

/// End-of-level boss: a thin shell (hp, hitbox, render, HUD, contact
/// damage) running its type's [BossBrain] through a readable state
/// machine — entering → idle → TELEGRAPHING (hull pulses red, aim is
/// frozen, markers show exactly what's coming) → executing. Phases flip
/// at hp thresholds with a flash + hit-stop + bullet clear so pattern
/// switches never cheap-shot the player.
class Boss extends PositionComponent
    with CollisionCallbacks, HasGameReference<CosmoStrikeGame> {
  Boss({
    required this.def,
    double hpScale = 1,
    required Vector2 spawn,
  })  : maxHp = (def.baseHp * hpScale * GameTuning.bossHullScale).round(),
        super(
          position: spawn,
          size: Vector2(def.width, def.height),
          anchor: Anchor.center,
          priority: 9,
        );

  final BossDef def;
  final int maxHp;
  late int hp = maxHp;
  late final List<BossPhase> phases =
      def.customPhases ?? BossBrain.forType(def.type).phases;

  // ---- state machine ----
  bool _entered = false;
  int _phaseIndex = 0;

  /// The phase's attacks in the order they will come: first as written, then
  /// shuffled, never the same one twice in a row.
  final List<BossAttack> _bag = [];

  /// Chosen before it starts, so the boss can fly to where it begins.
  BossAttack? _next;
  double? _stationY;
  double _idleTimer = 1.5;
  double _telegraphLeft = 0;
  bool _executing = false;
  BossAttack? _current;
  BossAttack? _lastAttack;
  double _age = 0;
  double _phaseFlash = 0;
  double _shieldPopupCd = 0;

  /// Weave/sweep oscillator phase. Advances ONLY while the boss is free
  /// to move — never while telegraph-frozen — so resuming never jumps.
  double _weavePhase = 0;

  /// The hull has momentum: it speeds up, slows down and brakes before it
  /// aims, whatever its pattern, phase or attack asks for. Never write
  /// [position] in a way that skips this (test/boss_motion_test.dart flies
  /// whole fights and fails on any jump).
  final Vector2 _velocity = Vector2(-_entrySpeed, 0);
  final Vector2 _lastPosition = Vector2.zero();
  static const double _entrySpeed = 120;
  static const double _maxVerticalSpeed = 170;
  static const double _maxReturnSpeed = 520;

  /// Before each windup the boss brakes to a stop over this long, inside the
  /// idle gap, so attacks come no later than they used to.
  static const double _brakeSeconds = 0.25;

  // ---- attack scratchpad (attacks are const + shared; their transient
  // state lives here) ----
  final Vector2 capturedAim = Vector2(-1, 0);
  double capturedY = 0;
  final List<Vector2> capturedPoints = [];
  double execClock = 0;
  double scratchAngle = 0;
  int scratchCount = 0;

  final List<BossPod> pods = [];

  // ---- pose, drawing only (attacks set it, it relaxes by itself) ----
  /// 1 = nose left, -1 = turned round.
  double facing = 1;

  /// 0..1 engines at full power (streaks and bow wave). The hull itself never
  /// changes shape or shakes: on dots that looks like a layout jump.
  double power = 0;

  /// Leaves afterimages while true.
  bool trailing = false;

  static const int _echoes = 6;
  static const double _echoLife = 0.26;
  final List<Vector2> _echoAt = List.generate(_echoes, (_) => Vector2.zero());
  final List<double> _echoAge = List.filled(_echoes, _echoLife);
  int _echoNext = 0;
  double _echoClock = 0;
  final Paint _echoPaint = Paint()
    ..colorFilter = ColorFilter.mode(
        CosmoPalette.pink.withValues(alpha: 0.75), BlendMode.srcATop);
  final Paint _streak = Paint()..strokeCap = StrokeCap.round;
  final Paint _bow = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;

  void _updatePose(double dt) {
    if (_current == null) {
      final k = math.min(1.0, dt * 9);
      facing += (1 - facing) * k;
      power -= power * k;
      trailing = false;
    }
    for (var i = 0; i < _echoes; i++) {
      _echoAge[i] += dt;
    }
    if (!trailing) return;
    _echoClock += dt;
    if (_echoClock < 0.04) return;
    _echoClock = 0;
    _echoAt[_echoNext].setFrom(position);
    _echoAge[_echoNext] = 0;
    _echoNext = (_echoNext + 1) % _echoes;
  }

  late final double _stationX = game.size.x * 0.78;
  // The centre of the vertical weave. Mutable: later levels relocate it
  // between attacks (see _scheduleNext) so the boss doesn't fire from a
  // predictable height.
  late double _baseY = game.size.y / 2;
  late final Sprite _sprite = Sprite(Flame.images.fromCache(def.asset));

  /// Seconds the boss has lived in its own time (hit-stops and slow-mo
  /// stretch it), for measuring its motion.
  double get age => _age;

  BossPhase get phase => phases[_phaseIndex];
  bool get shieldedByPods => phase.invulnerableWhilePods && pods.isNotEmpty;

  /// The boss's firing point — the front-centre of the hull (it faces and
  /// fires LEFT). Projectile attacks originate here so volleys read as
  /// leaving the boss's mouth instead of its geometric centre. Returns a
  /// fresh vector each call, safe to hand straight to the bullet pool.
  Vector2 get muzzle => position + Vector2(-size.x * 0.4, 0);

  @override
  Future<void> onLoad() async {
    add(CircleHitbox(
      collisionType: CollisionType.passive,
      radius: size.x * 0.32,
      position: Vector2(size.x * 0.18, size.y / 2 - size.x * 0.32),
    ));
  }

  @override
  void update(double dt) {
    // Slow-mo power-up stretches enemy time.
    dt *= game.enemyTimeScale;
    _age += dt;
    if (_phaseFlash > 0) _phaseFlash -= dt;
    if (_shieldPopupCd > 0) _shieldPopupCd -= dt;
    _updatePose(dt);

    if (!_entered) {
      position.x -= _entrySpeed * dt;
      if (position.x <= _stationX) {
        _entered = true;
        _enterPhase(0, initial: true);
      }
      return;
    }

    final movementOwned =
        _executing && (_current?.controlsMovement ?? false);
    // A sustained attack that doesn't drive its own movement (turret rake,
    // beam) must hold the hull still while it fires — otherwise the boss
    // weaves away from where the volley/beam originates (the "layout shift"
    // where the special appears to fire from a different place than the
    // boss). Attacks like the dash own their movement and are unaffected.
    final firingSustained =
        _executing && !(_current?.controlsMovement ?? false);
    final frozen =
        _telegraphLeft > 0 || firingSustained; // hold still: winding up OR firing
    // Fly to where the next attack begins; from there on the hull holds still.
    if (_idleTimer <= _lineUpSeconds && _idleTimer > _lockSeconds) {
      _stationY = _next?.stationY(this, game);
    }
    final braking = game.mode.enemiesFire &&
        _idleTimer <= _brakeSeconds &&
        (position.x - _stationX).abs() < 8;
    if (movementOwned || _telegraphLeft > 0) {
      _lastPosition.setFrom(position);
    } else if (!frozen) {
      _updateMovement(dt, braking: braking);
    }

    // Zen mode: the boss doesn't attack — it's a moving obstacle.
    if (!game.mode.enemiesFire) return;

    if (_executing) {
      execClock += dt;
      final busy = _current!.updateExecution(this, game, dt);
      if (movementOwned) _trackVelocity(dt);
      if (!busy) {
        _executing = false;
        _current = null;
        _scheduleNext();
      }
      return;
    }

    if (_telegraphLeft > 0) {
      _telegraphLeft -= dt;
      final attack = _current!;
      if (_telegraphLeft <= 0) {
        execClock = 0;
        attack.execute(this, game);
        if (attack.sustained) {
          _executing = true;
        } else {
          _current = null;
          _scheduleNext();
        }
      }
      return;
    }

    _idleTimer -= dt;
    // Stopped and back at its station first: a windup freezes the hull.
    if (_idleTimer <= 0 &&
        braking &&
        _velocity.length < 8 &&
        (_stationY == null || (position.y - _stationY!).abs() < 1.5) &&
        !_signUp &&
        (!_fieldBusy || _idleTimer < -_longestWait)) {
      _begin(_next ?? _pick());
    }
  }

  /// Seconds before an attack when the boss starts lining up for it, and when
  /// it stops following a moving mark.
  static const double _lineUpSeconds = 1.1, _lockSeconds = 0.35;
  static const double _longestWait = 4;

  /// Between an attack's warning and its last shot.
  bool get attacking => _current != null;

  /// Helpers hold their fire around a boss attack: one thing to dodge at a time.
  bool get holdsFire => _entered && (_current != null || _idleTimer < 0.9);

  /// Something of the last attack is still on its way to the ship.
  bool get _fieldBusy {
    final ship = game.player.position;
    // Late bosses may press on a little earlier.
    final soon = 0.35 + 0.35 * _chaos;
    for (final b in game.pools.enemyBullets) {
      if (!b.active) continue;
      if (b.velocity.x > -20) {
        if (b.position.y < ship.y) return true;
      } else if ((b.position.x - ship.x) / -b.velocity.x > soon) {
        return true;
      }
    }
    return game.children.any((c) =>
        c is ShardBomber || c is BlastMarker || c is BossBeam || c is EnemyShip);
  }

  /// Keeps the momentum of moves an attack drives itself, so a phase flip in
  /// the middle of one carries on from there.
  void _trackVelocity(double dt) {
    if (dt <= 0) return;
    _velocity
      ..setFrom(position)
      ..sub(_lastPosition)
      ..scale(1 / dt);
  }

  void _updateMovement(double dt, {required bool braking}) {
    if (dt <= 0) return;
    position.x = _glide(
        position.x, _stationX, _velocity, 0, dt, _maxReturnSpeed, 0.7);
    final station = _stationY;
    if (station != null) {
      position.y = _glide(
          position.y, station, _velocity, 1, dt, _maxLineUpSpeed, 0.24);
      return;
    }
    if (braking) {
      _velocity.y *= math.exp(-14 * dt);
      position.y += _velocity.y * dt;
      return;
    }

    final halfH = size.y / 2;
    final top = game.playfieldTop + halfH;
    final bottom = game.playfieldBottom - halfH;
    final amplitude = math.max(20.0, (bottom - top) / 2);
    final double targetY;
    switch (phase.movement) {
      case BossMovement.weave:
        _weavePhase += dt * 1.2;
        targetY =
            (_baseY + math.sin(_weavePhase) * amplitude).clamp(top, bottom);
      case BossMovement.station:
        targetY = _baseY.clamp(top, bottom);
      case BossMovement.sweepVertical:
        _weavePhase += dt * 2.1;
        targetY =
            (_baseY + math.sin(_weavePhase) * amplitude).clamp(top, bottom);
    }
    position.y = _glide(
        position.y, targetY, _velocity, 1, dt, _maxVerticalSpeed, 0.35);
  }

  static const double _maxLineUpSpeed = 300;
  static const double _maxBraking = 6200;

  /// Critically damped spring toward [target] on one [axis] of [velocity]:
  /// eases in and out, keeps momentum, never overshoots from rest.
  static double _glide(double current, double target, Vector2 velocity,
      int axis, double dt, double maxSpeed, double smoothTime) {
    final omega = 2 / smoothTime;
    final x = omega * dt;
    final decay = 1 / (1 + x + 0.48 * x * x + 0.235 * x * x * x);
    final maxChange = maxSpeed * smoothTime;
    final change = (current - target).clamp(-maxChange, maxChange).toDouble();
    final v = velocity[axis];
    final step = (v + omega * change) * dt;
    final next = (v - omega * step) * decay;
    // A ram cut short by a phase change still carries all its speed: brake as
    // hard as a ram itself does, never harder.
    final limit = _maxBraking * dt;
    if ((next - v).abs() > limit) {
      velocity[axis] = v + limit * (next - v).sign;
      return current + velocity[axis] * dt;
    }
    velocity[axis] = next;
    return current - change + (change + step) * decay;
  }

  BossAttack _pick() {
    if (_bag.isEmpty) {
      _bag.addAll(phase.attacks);
      _bag.shuffle(game.rng);
      if (_bag.length > 1 && _bag.last.runtimeType == _lastAttack?.runtimeType) {
        _bag.insert(0, _bag.removeLast());
      }
    }
    return _bag.removeLast();
  }

  /// A gate or a door is still showing the player where to go. One at a time.
  bool get _signUp =>
      game.children.any((c) => c is SafeGapMarker || c is DoorMarker);

  /// The attack going on, or the one before it (tests, replays).
  BossAttack? get lastAttack => _lastAttack;

  /// At its station, between two attacks.
  bool get ready => _entered && _current == null && _velocity.length < 8;

  /// Starts [attack] as soon as the boss is where it has to be for it.
  void startAttack(BossAttack attack) {
    final y = attack.stationY(this, game);
    if (y == null || (y - position.y).abs() < 1.5) {
      _begin(attack);
      return;
    }
    _next = attack;
    _stationY = y;
    _idleTimer = 0;
  }

  void _begin(BossAttack attack) {
    _next = null;
    _stationY = null;
    _velocity.setZero();
    _lastAttack = attack;
    _current = attack;
    _telegraphLeft = attack.telegraphSeconds;
    GameAudio.telegraph();
    attack.telegraph(this, game);
  }

  /// 0 in the first biome (levels 1–3) → ramps to 1 by the final levels.
  /// Drives how unpredictable the boss's cadence, attack order, and firing
  /// height get — early bosses stay readable; late bosses keep you guessing.
  double get _chaos => ((game.levelIndex - 3) / 7).clamp(0.0, 1.0).toDouble();

  /// Gap before the next attack. Later levels tighten it slightly AND
  /// jitter it so the rhythm isn't a metronome you can count down.
  double _nextInterval() {
    final base = def.attackInterval * phase.intervalScale;
    final c = _chaos;
    final tighten = 1 - 0.18 * c;
    final jitter = 1 + (game.rng.nextDouble() * 2 - 1) * 0.4 * c;
    return base * tighten * jitter;
  }

  /// Schedule the idle gap and, in later levels, relocate the weave centre
  /// so the next volley — and the beam, which rakes the boss's own row —
  /// originates from an unpredictable height instead of the same band.
  void _scheduleNext() {
    _idleTimer = _nextInterval();
    _next = _pick();
    if (game.rng.nextDouble() < _chaos * 0.6) {
      final halfH = size.y / 2;
      final top = game.playfieldTop + halfH;
      final bottom = game.playfieldBottom - halfH;
      _baseY = top + game.rng.nextDouble() * math.max(1, bottom - top);
    }
  }

  void _enterPhase(int index, {bool initial = false}) {
    _phaseIndex = index;
    _bag
      ..clear()
      ..addAll(phases[index].attacks.reversed);
    _next = _pick();
    _stationY = null;
    _telegraphLeft = 0;
    _executing = false;
    _current = null;
    _idleTimer = initial ? 1.2 : 1.0; // post-flip grace

    if (!initial) {
      _clearAttackFx();
      // Pattern switches never cheap-shot: clear in-flight boss bullets,
      // punctuate with flash + freeze + shake.
      game.pools.clearBossBullets();
      game.hitStop(0.05);
      game.shake(intensity: 8, duration: 0.35);
      GameAudio.bossPhase();
      _phaseFlash = 0.4;
    }

    final addWave = phase.addWave;
    if (addWave != null) game.add(Formation(spec: addWave));

    for (var i = 0; i < phase.podCount; i++) {
      final pod = BossPod(
        boss: this,
        orbitIndex: i,
        orbitCount: phase.podCount,
        hp: (maxHp * 0.1).clamp(6, 40).round(),
        isShieldGenerator: def.podsAreShields,
      );
      pods.add(pod);
      game.add(pod);
    }
  }

  /// A cancelled attack takes its warnings and beams with it: they are drawn
  /// from where the boss was, and it is about to move on.
  void _clearAttackFx() {
    for (final c in game.children.toList()) {
      if (c is RowBandMarker ||
          c is AimLineMarker ||
          c is SafeGapMarker ||
          c is BlastMarker ||
          c is DropLineMarker ||
          c is LaneFanMarker ||
          c is VolleyMarker ||
          c is DoorMarker ||
          c is RakeGun ||
          c is BouncePathMarker ||
          c is BossBeam) {
        c.removeFromParent();
      } else if (c is LaserEmitter) {
        c.dismiss();
      } else if (c is ShardBomber) {
        c.disarm();
      }
    }
  }

  void onPodGone(BossPod pod) {
    pods.remove(pod);
  }

  void takeDamage(int dmg) {
    if (!_entered) return;
    if (shieldedByPods) {
      // Core is gated behind the pods — make the plink readable.
      if (_shieldPopupCd <= 0) {
        _shieldPopupCd = 0.9;
        game.pools.scorePopup(
          position + Vector2(-size.x * 0.3, -size.y * 0.5 - 14),
          'SHIELDED'.tr,
          color: CosmoPalette.violet,
        );
      }
      game.pools.hitSpark(position + Vector2(-size.x * 0.3, 0));
      return;
    }
    hp -= dmg;
    game.bossHealthNotifier.value = (hp / maxHp).clamp(0, 1).toDouble();
    if (hp <= 0) {
      for (final pod in pods.toList()) {
        game.add(explosionSmall(pod.position, scale: 1.2));
        pod.removeFromParent();
      }
      _clearAttackFx();
      game.add(SpriteWreck(sprite: _sprite, at: position, size: size));
      game.onBossDefeated(position.clone());
      removeFromParent();
      return;
    }
    _maybeAdvancePhase();
  }

  void _maybeAdvancePhase() {
    final frac = hp / maxHp;
    var target = _phaseIndex;
    while (target < phases.length - 1 &&
        frac <= phases[target].untilHpFrac) {
      target++;
    }
    if (target != _phaseIndex) _enterPhase(target);
  }

  /// Reused feedback paint (windup pulse / phase flash) — only its
  /// immutable ColorFilter is swapped per frame.
  final Paint _fxPaint = Paint();

  @override
  void render(Canvas canvas) {
    Paint? paint;
    if (_telegraphLeft > 0) {
      // Windup: the hull blinks between full and half ink — an attack is
      // coming.
      _fxPaint.colorFilter = ColorFilter.mode(
        math.sin(_age * 22) > 0
            ? const Color(0x73000000)
            : CosmoPalette.pink.withValues(alpha: 0.5),
        BlendMode.srcATop,
      );
      paint = _fxPaint;
    } else if (_phaseFlash > 0) {
      _fxPaint.colorFilter = ColorFilter.mode(
        Color.fromRGBO(0, 0, 0, (_phaseFlash / 0.4) * 0.8),
        BlendMode.srcATop,
      );
      paint = _fxPaint;
    }
    for (var i = 0; i < _echoes; i++) {
      final left = 1 - _echoAge[i] / _echoLife;
      if (left <= 0) continue;
      _echoPaint.color = Color.fromRGBO(255, 255, 255, 0.4 * left);
      canvas.save();
      canvas.translate(_echoAt[i].x - position.x, _echoAt[i].y - position.y);
      _sprite.renderDots(canvas, size, paint: _echoPaint);
      canvas.restore();
    }

    final w = size.x, h = size.y;
    canvas.save();
    // On whole dots, so the art never crawls while the hull glides.
    double snap(double v) => (v / LcdScreen.cell).round() * LcdScreen.cell;
    canvas.translate(snap(position.x) - position.x + w / 2,
        snap(position.y) - position.y + h / 2);
    canvas.scale(facing < 0 ? -1 : 1, 1);
    canvas.translate(-w / 2, -h / 2);
    if (power > 0.05) _renderLaunch(canvas, power.clamp(0.0, 1.0));
    _sprite.renderDots(canvas, size, paint: paint);
    canvas.restore();
  }

  /// Engine streaks behind the hull and a bow wave in front of it.
  void _renderLaunch(Canvas canvas, double power) {
    final w = size.x, h = size.y;
    for (var i = 0; i < 7; i++) {
      final y = h * (0.2 + 0.1 * i);
      final len = w * power * (0.55 + 0.35 * math.sin(_age * 38 + i * 2.3));
      _streak
        ..strokeWidth = i.isEven ? 3 : 1.6
        ..color = (i.isEven ? CosmoPalette.gold : CosmoPalette.pink)
            .withValues(alpha: 0.75 * power);
      canvas.drawLine(Offset(w * 0.86, y), Offset(w * 0.86 + len, y), _streak);
    }
    for (var i = 0; i < 2; i++) {
      final r = h * (0.52 + 0.14 * i);
      _bow
        ..strokeWidth = 3 - i.toDouble()
        ..color = CosmoPalette.ink.withValues(alpha: (0.7 - 0.35 * i) * power);
      canvas.drawArc(
          Rect.fromCenter(
              center: Offset(w * 0.24 - i * 6, h / 2), width: r * 1.1, height: r * 2),
          math.pi - 1.05,
          2.1,
          false,
          _bow);
    }
  }

  @override
  void onCollisionStart(Set<Vector2> intersectionPoints, PositionComponent other) {
    super.onCollisionStart(intersectionPoints, other);
    if (other is PlayerShip) {
      game.onPlayerHit(0.5, cause: HitCause.bossRam);
    }
  }
}
