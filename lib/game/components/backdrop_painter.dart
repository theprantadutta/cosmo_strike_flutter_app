import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../cosmo_palette.dart';
import '../levels/backdrop_def.dart';

/// Draws the pieces of a [BackdropDef]. Each piece is painted ONCE per level
/// into an image (see `Backdrop`), so blurs and gradients here cost nothing
/// while playing.
///
/// Everything stays dim and soft on purpose: bullets are small and bright,
/// and nothing back here may compete with them or look like a target.
abstract final class BackdropPainter {
  /// Skyline height and how far each layer sits off the bottom edge, as
  /// shares of the screen height.
  static const double ridgeHeight = 0.17;
  static const List<double> ridgeLift = [0.09, 0.05];

  static Color _dim(Color c, double t) =>
      Color.lerp(CosmoPalette.bgDeep, _rich(c), math.min(1, t * 1.18))!;

  /// More colour without more light: darkened pastels turn grey, so push the
  /// saturation up first.
  static Color _rich(Color c) {
    final hsl = HSLColor.fromColor(c);
    return hsl
        .withSaturation(math.min(1, hsl.saturation * 1.35))
        .withLightness(hsl.lightness * 0.92)
        .toColor();
  }

  /// Open space: one tilted band of nebula in the level's two colours, with
  /// dark dust through it. Everything outside the band stays black, so it reads
  /// as space and not as coloured fog.
  static void nebula(Canvas canvas, Size size, BackdropDef def, int seed) {
    final rng = math.Random(seed * 7919);
    final w = size.width, h = size.height;
    void puff(Offset c, double r, Color color, double alpha, double tilt) {
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(tilt);
      canvas.scale(1.6, 0.8);
      canvas.drawCircle(
        Offset.zero,
        r,
        Paint()
          ..shader = ui.Gradient.radial(Offset.zero, r, [
            color.withValues(alpha: alpha),
            color.withValues(alpha: alpha * 0.4),
            color.withValues(alpha: 0),
          ], const [0, 0.45, 1]),
      );
      canvas.restore();
    }

    // The band passes behind the landmark, leaning a different way per level.
    final slope = (seed.isEven ? -1 : 1) * (0.28 + rng.nextDouble() * 0.3);
    final tilt = math.atan(slope);
    Offset onBand(double t, double off) {
      final x = w * (t * 1.2 - 0.1);
      return Offset(x, h * def.y + (x - w * def.x) * slope + off * h);
    }

    double spread() => rng.nextDouble() + rng.nextDouble() - 1;
    for (var i = 0; i < 46; i++) {
      final off = spread() * 0.2;
      puff(
        onBand((i + rng.nextDouble()) / 46, off),
        h * (0.07 + rng.nextDouble() * 0.17),
        _rich(off > 0.02 ? def.b : def.a),
        0.07 + rng.nextDouble() * 0.1,
        tilt + spread() * 0.6,
      );
    }
    for (var i = 0; i < 16; i++) {
      puff(
        onBand((i + rng.nextDouble()) / 16, spread() * 0.09),
        h * (0.04 + rng.nextDouble() * 0.09),
        CosmoPalette.bgDeep,
        0.35 + rng.nextDouble() * 0.3,
        tilt + spread() * 0.4,
      );
    }
  }

  /// Fixed far stars: many pinpricks, a
  /// few bright ones with a soft halo and a thin cross. Neutral and tiny, so
  /// they never read as shots (those are coloured, bigger and moving).
  static void stars(Canvas canvas, Size size, BackdropDef def, int seed) {
    final rng = math.Random(seed * 15485863);
    final w = size.width, h = size.height;
    final count = (w * h / 900).round();
    for (var i = 0; i < count; i++) {
      final m = math.pow(rng.nextDouble(), 3).toDouble();
      canvas.drawCircle(
          Offset(rng.nextDouble() * w, rng.nextDouble() * h),
          0.35 + m * 0.55,
          Paint()
            ..color = Color.lerp(const Color(0xFFFFFFFF),
                    rng.nextBool() ? def.a : const Color(0xFFFFE9D0), 0.3)!
                .withValues(alpha: 0.2 + m * 0.5));
    }
    for (var i = 0; i < 9; i++) {
      final c = Offset(rng.nextDouble() * w, rng.nextDouble() * h * 0.75);
      final k = 0.6 + rng.nextDouble() * 0.6;
      canvas.drawCircle(
          c,
          7 * k,
          Paint()
            ..shader = ui.Gradient.radial(c, 7 * k, [
              def.a.withValues(alpha: 0.28),
              def.a.withValues(alpha: 0),
            ]));
      final ray = Paint()
        ..strokeWidth = 0.5
        ..color = const Color(0xFFFFFFFF).withValues(alpha: 0.28);
      canvas.drawLine(c.translate(-6 * k, 0), c.translate(6 * k, 0), ray);
      canvas.drawLine(c.translate(0, -6 * k), c.translate(0, 6 * k), ray);
      canvas.drawCircle(
          c,
          0.9 * k,
          Paint()
            ..color = const Color(0xFFFFFFFF).withValues(alpha: 0.75));
    }
  }

  /// The landmark, in a square of side [side] (centred, body radius ~0.55).
  static void landmark(Canvas canvas, double side, BackdropDef def, int seed) {
    final rng = math.Random(seed * 104729);
    canvas.save();
    canvas.translate(side / 2, side / 2);
    canvas.scale(side / 2);
    switch (def.landmark) {
      case Landmark.ringedPlanet:
        _ring(canvas, def, front: false);
        _sphere(canvas, Offset.zero, 0.5, def.a);
        _bands(canvas, 0.5, def.b, rng);
        _ring(canvas, def, front: true);
      case Landmark.shatteredMoon:
        _shatteredMoon(canvas, def, rng);
      case Landmark.dyingSun:
        _glow(canvas, Offset.zero, 0.98, def.a, 0.3);
        canvas.drawCircle(
          Offset.zero,
          0.5,
          Paint()
            ..shader = ui.Gradient.radial(Offset.zero, 0.5, [
              _dim(def.a, 0.5),
              _dim(def.a, 0.4),
              _dim(def.b, 0.26),
            ], const [0, 0.7, 1]),
        );
        _bands(canvas, 0.5, def.b, rng, wavy: true);
        _craters(canvas, 0.5, def.b, rng, 9);
      case Landmark.crescentMoon:
        _glow(canvas, const Offset(-0.15, 0), 0.85, def.a, 0.16);
        _sphere(canvas, Offset.zero, 0.52, def.a, lit: 0.5);
        canvas.save();
        canvas.clipPath(_disc(Offset.zero, 0.525));
        canvas.drawCircle(
            const Offset(0.24, 0.1),
            0.55,
            Paint()
              ..color = _dim(def.b, 0.05)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.03));
        canvas.restore();
        _sphere(canvas, const Offset(0.7, -0.42), 0.08, def.b);
      case Landmark.orbitalRing:
        _sphere(canvas, const Offset(0, 0.1), 0.34, def.b);
        _station(canvas, def);
      case Landmark.forgeMoon:
        _glow(canvas, Offset.zero, 0.9, def.a, 0.15);
        _sphere(canvas, Offset.zero, 0.54, def.b, lit: 0.26);
        _cracks(canvas, 0.54, def.a, rng, count: 9);
        final gear = Paint()..color = _dim(def.a, 0.12);
        for (var i = 0; i < 16; i++) {
          canvas.save();
          canvas.rotate(i * math.pi / 8);
          canvas.drawRect(const Rect.fromLTRB(0.6, -0.045, 0.7, 0.045), gear);
          canvas.restore();
        }
        canvas.drawCircle(
            Offset.zero,
            0.61,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 0.045
              ..color = _dim(def.a, 0.16));
      case Landmark.hiveCluster:
        _hiveCluster(canvas, def, rng);
      case Landmark.sporeWorld:
        _glow(canvas, Offset.zero, 0.85, def.a, 0.14);
        _sphere(canvas, Offset.zero, 0.48, def.a, lit: 0.3);
        _craters(canvas, 0.48, def.b, rng, 12);
        for (var i = 0; i < 26; i++) {
          final t = rng.nextDouble() * math.pi * 2;
          final d = 0.56 + rng.nextDouble() * 0.36;
          canvas.drawCircle(
              Offset(math.cos(t) * d, math.sin(t) * d),
              0.008 + rng.nextDouble() * 0.022,
              Paint()..color = _dim(def.a, 0.14 + rng.nextDouble() * 0.14));
        }
      case Landmark.veinedWorld:
        _glow(canvas, Offset.zero, 0.95, def.a, 0.18);
        _sphere(canvas, Offset.zero, 0.56, def.a, lit: 0.24);
        _cracks(canvas, 0.56, def.a, rng, count: 14);
        _cracks(canvas, 0.56, def.b, rng, count: 6);
      case Landmark.crystalStar:
        _crystalStar(canvas, def, rng);
      case Landmark.oceanWorld:
        _glow(canvas, Offset.zero, 0.85, def.b, 0.16);
        _sphere(canvas, Offset.zero, 0.58, def.a, lit: 0.4);
        _bands(canvas, 0.58, def.b, rng, wavy: true);
        for (final s in [-1.0, 1.0]) {
          canvas.drawArc(
              Rect.fromCenter(
                  center: Offset(0.02, s * 0.47), width: 0.5, height: 0.13),
              0,
              math.pi * 2,
              false,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 0.028
                ..color = def.b.withValues(alpha: 0.28)
                ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.014));
        }
      case Landmark.blackHole:
        _blackHole(canvas, def);
      case Landmark.frozenComet:
        // The tail is soft puffs: a blurred gradient path leaves grey dashes
        // on real devices.
        canvas.save();
        canvas.translate(-0.37, 0.2);
        canvas.rotate(-0.5);
        for (var i = 0; i < 26; i++) {
          final t = i / 25;
          final r = 0.12 + t * 0.2;
          canvas.save();
          canvas.translate(t * 1.05, (rng.nextDouble() - 0.5) * t * 0.22);
          canvas.scale(1.8, 0.7);
          canvas.drawCircle(
              Offset.zero,
              r,
              Paint()
                ..shader = ui.Gradient.radial(Offset.zero, r, [
                  Color.lerp(def.a, def.b, t)!
                      .withValues(alpha: 0.085 * (1 - t)),
                  def.b.withValues(alpha: 0),
                ]));
          canvas.restore();
        }
        canvas.restore();
        _glow(canvas, const Offset(-0.37, 0.2), 0.42, def.a, 0.12);
        _sphere(canvas, const Offset(-0.37, 0.2), 0.2, def.a, lit: 0.4);
      case Landmark.iceMoons:
        _sphere(canvas, const Offset(-0.22, 0.12), 0.46, def.a, lit: 0.36);
        canvas.save();
        canvas.translate(-0.22, 0.12);
        _cracks(canvas, 0.46, _dim(def.b, 0.65), rng, count: 8);
        canvas.restore();
        _sphere(canvas, const Offset(0.52, -0.42), 0.2, def.b, lit: 0.34);
        _sphere(canvas, const Offset(0.66, 0.24), 0.1, def.a, lit: 0.4);
      case Landmark.frostGate:
        _glow(canvas, Offset.zero, 0.8, def.a, 0.18);
        for (final (r, w, t) in [(0.72, 0.13, 0.2), (0.6, 0.03, 0.36)]) {
          canvas.drawCircle(
              Offset.zero,
              r,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = w
                ..color = _dim(def.a, t));
        }
        for (var i = 0; i < 12; i++) {
          canvas.save();
          canvas.rotate(i * math.pi / 6);
          canvas.drawPath(
              Path()
                ..moveTo(0.66, -0.07)
                ..lineTo(i.isEven ? 0.96 : 0.86, 0)
                ..lineTo(0.66, 0.07)
                ..close(),
              Paint()..color = _dim(i.isEven ? def.a : def.b, 0.26));
          canvas.restore();
        }
      case Landmark.twinSuns:
        _glow(canvas, const Offset(-0.25, 0.1), 0.72, def.a, 0.26);
        _glow(canvas, const Offset(0.45, -0.3), 0.45, def.b, 0.26);
        _sphere(canvas, const Offset(-0.25, 0.1), 0.38, def.a, lit: 0.46);
        _sphere(canvas, const Offset(0.45, -0.3), 0.2, def.b, lit: 0.46);
      case Landmark.flareSun:
        _glow(canvas, Offset.zero, 0.98, def.a, 0.26);
        for (var i = 0; i < 9; i++) {
          canvas.save();
          canvas.rotate(i / 9 * math.pi * 2 + rng.nextDouble() * 0.4);
          final reach = 0.12 + rng.nextDouble() * 0.24;
          canvas.drawOval(
              Rect.fromCenter(
                  center: const Offset(0.5, 0), width: reach * 2, height: 0.2),
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 0.03
                ..color = def.b.withValues(alpha: 0.22)
                ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.012));
          canvas.restore();
        }
        _sphere(canvas, Offset.zero, 0.5, def.a, lit: 0.42);
        _bands(canvas, 0.5, def.b, rng, wavy: true);
      case Landmark.nova:
        _glow(canvas, Offset.zero, 0.98, def.b, 0.22);
        for (var i = 0; i < 4; i++) {
          canvas.drawCircle(
              Offset.zero,
              0.34 + i * 0.15,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 0.05 - i * 0.008
                ..color = Color.lerp(def.a, def.b, i / 3)!
                    .withValues(alpha: 0.2 - i * 0.035)
                ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.02));
        }
        _glow(canvas, Offset.zero, 0.34, def.a, 0.2);
      case Landmark.stormGiant:
        _glow(canvas, Offset.zero, 0.85, def.a, 0.14);
        _sphere(canvas, Offset.zero, 0.58, def.a, lit: 0.34);
        _bands(canvas, 0.58, def.b, rng, wavy: true);
        _bands(canvas, 0.58, def.a, rng, wavy: true);
        for (final k in [1.0, 0.68, 0.36]) {
          canvas.drawOval(
              Rect.fromCenter(
                  center: const Offset(-0.14, 0.16),
                  width: 0.32 * k,
                  height: 0.17 * k),
              Paint()..color = _dim(k == 0.68 ? def.a : def.b, 0.34 - k * 0.12));
        }
      case Landmark.thunderhead:
        // A dark world wrapped in storms: swirls, and lightning lit from below.
        _glow(canvas, Offset.zero, 0.95, def.a, 0.2);
        _sphere(canvas, Offset.zero, 0.56, def.b, lit: 0.34);
        _bands(canvas, 0.56, def.a, rng, wavy: true);
        canvas.save();
        canvas.clipPath(_disc(Offset.zero, 0.56));
        for (final (x, y, r) in [
          (0.2, 0.18, 0.2),
          (-0.24, 0.26, 0.15),
          (0.3, -0.2, 0.13),
        ]) {
          final c = Offset(x, y);
          _glow(canvas, c, r * 1.5, def.a, 0.2);
          final bolt = Path()..moveTo(x - r, y);
          for (var i = 1; i <= 11; i++) {
            bolt.lineTo(x - r + i * r / 5.5,
                y + (i / 11 - 0.5) * r * 0.8 + (rng.nextDouble() - 0.5) * r * 0.3);
          }
          canvas.drawPath(
              bolt,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 0.009
                ..strokeJoin = StrokeJoin.round
                ..color = _dim(def.a, 0.55));
        }
        canvas.restore();
      case Landmark.eclipse:
        _glow(canvas, Offset.zero, 0.98, def.a, 0.3);
        canvas.drawCircle(
            Offset.zero,
            0.47,
            Paint()
              ..color = _dim(def.b, 0.36)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.03));
        canvas.drawCircle(const Offset(0.025, 0.02), 0.45,
            Paint()..color = _dim(def.b, 0.03));
      case Landmark.galaxy:
        canvas.save();
        canvas.rotate(-0.35);
        canvas.scale(1, 0.46);
        _glow(canvas, Offset.zero, 0.98, def.b, 0.16);
        for (var arm = 0; arm < 2; arm++) {
          for (var i = 0; i < 90; i++) {
            final t = i / 90;
            final angle = arm * math.pi + t * 5.2;
            final d = 0.12 + t * 0.78 + (rng.nextDouble() - 0.5) * 0.1;
            canvas.drawCircle(
                Offset(math.cos(angle) * d, math.sin(angle) * d),
                0.05 + rng.nextDouble() * 0.05,
                Paint()
                  ..color = Color.lerp(def.a, def.b, t)!
                      .withValues(alpha: 0.052 * (1 - t * 0.5))
                  ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.03));
          }
        }
        _glow(canvas, Offset.zero, 0.24, def.a, 0.09);
        canvas.restore();
      case Landmark.citadel:
        _glow(canvas, Offset.zero, 0.9, def.a, 0.15);
        for (final (x, w, top, bottom, t) in [
          (-0.62, 0.16, -0.16, 0.2, 0.12),
          (0.62, 0.16, -0.24, 0.2, 0.12),
          (-0.34, 0.22, -0.46, 0.38, 0.17),
          (0.34, 0.22, -0.4, 0.38, 0.17),
          (0.0, 0.32, -0.84, 0.72, 0.24),
        ]) {
          canvas.drawPath(
              Path()
                ..moveTo(x, top)
                ..lineTo(x + w / 2, top + 0.2)
                ..lineTo(x + w / 2, bottom - 0.18)
                ..lineTo(x, bottom)
                ..lineTo(x - w / 2, bottom - 0.18)
                ..lineTo(x - w / 2, top + 0.2)
                ..close(),
              Paint()
                ..shader = ui.Gradient.linear(
                    Offset(x - w / 2, 0), Offset(x + w / 2, 0), [
                  _dim(def.a, t),
                  _dim(def.b, t * 0.4),
                ]));
        }
        canvas.drawRect(const Rect.fromLTRB(-0.78, -0.02, 0.78, 0.06),
            Paint()..color = _dim(def.a, 0.14));
      case Landmark.riftEye:
        _glow(canvas, Offset.zero, 0.98, def.b, 0.2);
        for (var i = 0; i < 6; i++) {
          final k = 1 - i * 0.15;
          canvas.drawPath(
              Path()
                ..moveTo(0, -0.92 * k)
                ..quadraticBezierTo(0.36 * k, 0, 0, 0.92 * k)
                ..quadraticBezierTo(-0.36 * k, 0, 0, -0.92 * k),
              Paint()
                ..color = Color.lerp(def.b, def.a, i / 5)!
                    .withValues(alpha: 0.09)
                ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.02));
        }
    }
    canvas.restore();
  }

  /// One skyline tile, [size] wide and tall, that repeats seamlessly.
  /// [depth] 0 = farthest layer, 1 = the nearer one.
  static void ridge(
      Canvas canvas, Size size, BackdropDef def, int seed, int depth) {
    final rng = math.Random(seed * 31 + depth * 1009);
    final h = size.height, w = size.width;
    final fill = Paint()
      ..shader = ui.Gradient.linear(Offset.zero, Offset(0, h), [
        _dim(depth == 0 ? def.b : def.a, depth == 0 ? 0.12 : 0.08),
        _dim(def.b, depth == 0 ? 0.05 : 0.02),
      ]);
    final light = Paint()..color = _dim(def.a, 0.26);

    /// Paints [draw] at x, and again one tile over on both sides, so whatever
    /// hangs over an edge continues in the next tile.
    void wrapped(double x, void Function(Canvas c) draw) {
      for (final dx in [x - w, x, x + w]) {
        canvas.save();
        canvas.translate(dx, 0);
        draw(canvas);
        canvas.restore();
      }
    }

    // Rolling ground under every skyline, so it never looks cut out.
    final surface = Path();
    for (var i = 0; i <= 96; i++) {
      final t = i / 96 * math.pi * 2;
      final y = h *
          (0.72 +
              0.05 * math.sin(t * 2 + depth) +
              0.03 * math.sin(t * 5 + depth * 2));
      i == 0 ? surface.moveTo(0, y) : surface.lineTo(w * i / 96, y);
    }
    canvas.drawPath(
        Path.from(surface)
          ..lineTo(w, h)
          ..lineTo(0, h)
          ..close(),
        fill);
    // Starlight along the top of the bare ground.
    canvas.drawPath(
        surface,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8
          ..color = _dim(depth == 0 ? def.b : def.a, 0.22));

    // Thin tall things packed side by side read as trees or grass, so those
    // stand alone on open ground.
    final perScreen = switch (def.ridge) {
      Ridge.wrecks => depth == 0 ? 0.8 : 0.5,
      Ridge.rocks ||
      Ridge.glaciers ||
      Ridge.volcanoes ||
      Ridge.clouds =>
        depth == 0 ? 3.0 : 2.0,
      _ => depth == 0 ? 0.9 : 0.6,
    };
    final count = (w / h * perScreen).round();
    for (var i = 0; i < count; i++) {
      final x = (i + 0.15 + rng.nextDouble() * 0.7) / count * w;
      final tall = h * (0.4 + rng.nextDouble() * 0.55);
      final top = h - tall;
      final r1 = rng.nextDouble(), r2 = rng.nextDouble(), r3 = rng.nextDouble();
      wrapped(x, (c) {
        switch (def.ridge) {
          case Ridge.rocks:
            final half = tall * (0.7 + r1 * 0.5);
            c.drawPath(
                Path()
                  ..moveTo(-half, h)
                  ..lineTo(-half * 0.55, h - tall * (0.4 + r2 * 0.2))
                  ..lineTo(-half * 0.2, top + tall * 0.1)
                  ..lineTo(half * 0.12, top)
                  ..lineTo(half * 0.4, h - tall * (0.5 + r3 * 0.25))
                  ..lineTo(half, h)
                  ..close(),
                fill);
          case Ridge.wrecks:
            // A dead warship, nose up in the haze: long hull, bridge tower,
            // a gun barrel and bare ribs where the stern broke off.
            final len = h * (0.95 + r3 * 0.35);
            c.save();
            c.translate(0, h * (0.78 + r1 * 0.1));
            if (r2 > 0.5) c.scale(-1, 1);
            c.rotate(-0.18 - r1 * 0.22);
            c.drawPath(
                Path()
                  ..moveTo(-len * 0.45, -h * 0.13)
                  ..lineTo(-len * 0.12, -h * 0.15)
                  ..lineTo(-len * 0.08, -h * 0.34)
                  ..lineTo(len * 0.05, -h * 0.34)
                  ..lineTo(len * 0.12, -h * 0.16)
                  ..lineTo(len * 0.6, -h * 0.1)
                  ..lineTo(len * 0.95, h * 0.02)
                  ..lineTo(len * 0.55, h * 0.16)
                  ..lineTo(-len * 0.38, h * 0.16)
                  ..lineTo(-len * 0.32, h * 0.02)
                  ..close(),
                fill);
            c.drawRect(
                Rect.fromLTRB(len * 0.1, -h * 0.25, len * 0.4, -h * 0.215), fill);
            for (var k = 0; k < 3; k++) {
              c.drawRect(
                  Rect.fromLTWH(-len * (0.52 + k * 0.08), -h * (0.12 - k * 0.02),
                      h * 0.022, h * 0.3),
                  fill);
            }
            c.restore();
          case Ridge.towers || Ridge.ruins:
            final half = h * (0.08 + r1 * 0.1);
            final broken = def.ridge == Ridge.ruins;
            c.drawPath(
                Path()
                  ..moveTo(-half, h)
                  ..lineTo(-half, top + (broken ? tall * 0.3 * r2 : 0))
                  ..lineTo(-half * 0.2, top + (broken ? tall * 0.12 : 0))
                  ..lineTo(half * 0.3, top + (broken ? tall * 0.28 : 0))
                  ..lineTo(half, top + (broken ? tall * 0.05 : tall * 0.1))
                  ..lineTo(half, h)
                  ..close(),
                fill);
            if (!broken) {
              c.drawRect(
                  Rect.fromLTWH(-half * 0.3, top - h * 0.06, h * 0.012, h * 0.08),
                  fill);
            }
            if (depth == 1) {
              final windows = math.Random((r3 * 100000).toInt());
              for (var k = 0; k < 5; k++) {
                c.drawRect(
                    Rect.fromLTWH(
                        -half * 0.7 + windows.nextDouble() * half * 1.2,
                        h - tall * (0.35 + windows.nextDouble() * 0.3),
                        h * 0.018,
                        h * 0.012),
                    light);
              }
            }
          case Ridge.foundry:
            final half = h * (0.12 + r1 * 0.12);
            c.drawRect(
                Rect.fromLTRB(-half, h - tall * 0.55, half, h), fill);
            for (final s in [-0.6, 0.15]) {
              c.drawRect(
                  Rect.fromLTWH(half * s, top + r2 * tall * 0.2, half * 0.32, h),
                  fill);
            }
            if (depth == 1) {
              c.drawRect(
                  Rect.fromLTWH(-half * 0.5, h - tall * 0.42, half * 0.8,
                      h * 0.014),
                  light);
            }
          case Ridge.hive:
            // Leaning spires with a bulb near the top.
            final lean = (r1 - 0.5) * tall * 0.5;
            final foot = h * (0.1 + r2 * 0.08);
            c.drawPath(
                Path()
                  ..moveTo(-foot, h)
                  ..quadraticBezierTo(-foot * 0.2, h - tall * 0.5, lean, top)
                  ..quadraticBezierTo(foot * 0.6, h - tall * 0.4, foot, h)
                  ..close(),
                fill);
            c.drawOval(
                Rect.fromCenter(
                    center: Offset(lean * 0.72, h - tall * 0.74),
                    width: foot * (0.8 + r3 * 0.6),
                    height: foot * (1.1 + r3 * 0.7)),
                fill);
          case Ridge.glaciers:
            // Slabs of ice with sheer faces.
            final half = tall * (0.45 + r1 * 0.4);
            c.drawPath(
                Path()
                  ..moveTo(-half, h)
                  ..lineTo(-half * 0.8, h - tall * (0.55 + r2 * 0.2))
                  ..lineTo(-half * 0.1, top)
                  ..lineTo(half * 0.25, top + tall * 0.08)
                  ..lineTo(half * 0.35, h - tall * 0.5)
                  ..lineTo(half * 0.85, h - tall * (0.4 + r3 * 0.1))
                  ..lineTo(half, h)
                  ..close(),
                fill);
          case Ridge.volcanoes:
            final half = tall * (0.75 + r1 * 0.35);
            c.drawPath(
                Path()
                  ..moveTo(-half, h)
                  ..quadraticBezierTo(-half * 0.4, h - tall * 0.3, -half * 0.2,
                      top + tall * 0.12)
                  ..lineTo(half * 0.2, top + tall * 0.12)
                  ..quadraticBezierTo(half * 0.4, h - tall * 0.3, half, h)
                  ..close(),
                fill);
            if (depth == 1 && r2 > 0.4) {
              c.drawRect(
                  Rect.fromLTRB(-half * 0.17, top + tall * 0.12, half * 0.17,
                      top + tall * 0.12 + h * 0.014),
                  light);
            }
          case Ridge.clouds:
            // The flat top of a gas giant's cloud deck, not fluffy clouds.
            c.drawOval(
                Rect.fromCenter(
                    center: Offset(0, h * 0.74),
                    width: tall * (4 + r1 * 3),
                    height: h * (0.16 + r2 * 0.2)),
                fill);
          case Ridge.spires:
            // Leaning slabs with a slanted cut, like broken monoliths.
            final half = h * (0.09 + r1 * 0.12);
            final lean = (r3 - 0.5) * tall * 0.35;
            c.drawPath(
                Path()
                  ..moveTo(-half, h)
                  ..lineTo(-half + lean, top + tall * 0.25 * r2)
                  ..lineTo(half + lean, top + tall * 0.25 * (1 - r2))
                  ..lineTo(half, h)
                  ..close(),
                fill);
          case Ridge.crystals:
            for (final (dx, k, half) in [
              (-0.16, 0.62, 0.06),
              (0.14, 0.75, 0.07),
              (0.0, 1.0, 0.09),
            ]) {
              final lean = (r1 - 0.5 + dx) * tall * 0.45;
              final t = tall * k, hw = h * half * (0.8 + r2 * 0.5);
              final cx = dx * h;
              c.drawPath(
                  Path()
                    ..moveTo(cx - hw, h)
                    ..lineTo(cx - hw + lean, h - t * 0.8)
                    ..lineTo(cx + lean * 1.1, h - t)
                    ..lineTo(cx + hw + lean, h - t * 0.72)
                    ..lineTo(cx + hw, h)
                    ..close(),
                  fill);
            }
        }
      });
    }
  }

  // ---- landmark parts (unit space: the image is -1..1) ----

  static Path _disc(Offset c, double r) =>
      Path()..addOval(Rect.fromCircle(center: c, radius: r));

  static void _glow(Canvas canvas, Offset c, double r, Color color, double a) {
    canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = ui.Gradient.radial(c, r, [
            color.withValues(alpha: a),
            color.withValues(alpha: a * 0.35),
            color.withValues(alpha: 0),
          ], const [0.45, 0.7, 1]));
  }

  /// A solid ball lit from the upper left.
  static void _sphere(Canvas canvas, Offset c, double r, Color color,
      {double lit = 0.36}) {
    canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = ui.Gradient.radial(c + Offset(-r * 0.45, -r * 0.5), r * 1.6, [
            _dim(color, lit),
            _dim(color, lit * 0.55),
            _dim(color, lit * 0.12),
          ], const [0, 0.45, 1]));
  }

  static void _ring(Canvas canvas, BackdropDef def, {required bool front}) {
    canvas.save();
    canvas.rotate(-0.32);
    for (final (r, width, t) in [
      (0.72, 0.05, 0.3),
      (0.81, 0.07, 0.2),
      (0.91, 0.025, 0.26),
    ]) {
      canvas.drawArc(
          Rect.fromCenter(
              center: Offset.zero, width: r * 2, height: r * 2 * 0.26),
          front ? 0 : math.pi,
          math.pi,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = width
            // Fades from the far side to the near one, so the halves meet.
            ..shader = ui.Gradient.linear(
                Offset(0, -r * 0.26), Offset(0, r * 0.26),
                [_dim(def.b, t * 0.5), _dim(def.b, t)]));
    }
    canvas.restore();
  }

  static void _bands(Canvas canvas, double r, Color color, math.Random rng,
      {bool wavy = false}) {
    canvas.save();
    canvas.clipPath(_disc(Offset.zero, r));
    canvas.rotate(-0.32);
    for (var i = 0; i < 7; i++) {
      final y = -r + (i + rng.nextDouble()) / 7 * r * 2;
      final path = Path()..moveTo(-r, y);
      for (var x = -r; x <= r; x += r / 12) {
        path.lineTo(x, y + (wavy ? 0.03 : 0.006) * math.sin(x * 9 + i * 2));
      }
      canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.02 + rng.nextDouble() * 0.06
            ..color = color.withValues(alpha: 0.08)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.012));
    }
    canvas.restore();
  }

  static void _craters(
      Canvas canvas, double r, Color color, math.Random rng, int count) {
    canvas.save();
    canvas.clipPath(_disc(Offset.zero, r));
    for (var i = 0; i < count; i++) {
      final t = rng.nextDouble() * math.pi * 2;
      final d = math.sqrt(rng.nextDouble()) * r * 0.9;
      final c = Offset(math.cos(t) * d, math.sin(t) * d);
      final cr = r * (0.05 + rng.nextDouble() * 0.13);
      canvas.drawCircle(c, cr, Paint()..color = color.withValues(alpha: 0.1));
      canvas.drawCircle(c + Offset(cr * 0.18, cr * 0.2), cr * 0.8,
          Paint()..color = CosmoPalette.bgDeep.withValues(alpha: 0.3));
    }
    canvas.restore();
  }

  /// Glowing veins wandering out from the middle of a ball.
  static void _cracks(Canvas canvas, double r, Color color, math.Random rng,
      {required int count}) {
    canvas.save();
    canvas.clipPath(_disc(Offset.zero, r * 0.98));
    for (var i = 0; i < count; i++) {
      var heading = i / count * math.pi * 2 + rng.nextDouble();
      var p = Offset(math.cos(heading), math.sin(heading)) * r * 0.18;
      final path = Path()..moveTo(p.dx, p.dy);
      for (var k = 0; k < 7; k++) {
        heading += (rng.nextDouble() - 0.5) * 1.1;
        p += Offset(math.cos(heading), math.sin(heading)) * r * 0.16;
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.03
            ..color = color.withValues(alpha: 0.12)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.02));
      canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.007
            ..strokeJoin = StrokeJoin.round
            ..color = color.withValues(alpha: 0.2));
    }
    canvas.restore();
  }

  static void _shatteredMoon(Canvas canvas, BackdropDef def, math.Random rng) {
    // The whole part, bitten off along a jagged line on the right.
    final bite = Path()..moveTo(-1, -1);
    bite.lineTo(0.12, -1);
    for (var i = 0; i <= 9; i++) {
      final y = -0.6 + i * 0.133;
      bite.lineTo(0.08 + (i.isEven ? 0.13 : -0.05) + y * 0.12, y);
    }
    bite
      ..lineTo(0.12, 1)
      ..lineTo(-1, 1)
      ..close();
    canvas.save();
    canvas.clipPath(bite);
    _sphere(canvas, const Offset(-0.06, 0), 0.54, def.a);
    canvas.translate(-0.06, 0);
    _craters(canvas, 0.54, def.b, rng, 14);
    canvas.restore();
    for (var i = 0; i < 24; i++) {
      final t = rng.nextDouble();
      final c = Offset(0.3 + t * 0.6, (rng.nextDouble() - 0.5) * (0.9 - t * 0.3));
      final r = (0.09 - t * 0.065) * (0.35 + rng.nextDouble() * 0.9);
      final path = Path();
      for (var k = 0; k < 6; k++) {
        final a = k / 6 * math.pi * 2 + rng.nextDouble() * 0.6;
        final p = c + Offset(math.cos(a), math.sin(a)) * r;
        k == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(
          path..close(), Paint()..color = _dim(def.a, 0.26 - t * 0.13));
    }
  }

  static void _station(Canvas canvas, BackdropDef def) {
    canvas.save();
    canvas.rotate(0.28);
    final rect =
        Rect.fromCenter(center: Offset.zero, width: 1.8, height: 0.66);
    canvas.drawOval(
        rect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.075
          ..color = _dim(def.a, 0.13));
    canvas.drawOval(
        rect.inflate(0.02),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.012
          ..color = _dim(def.a, 0.32));
    for (var i = 0; i < 28; i++) {
      final a = i / 28 * math.pi * 2;
      final p = Offset(math.cos(a) * 0.9, math.sin(a) * 0.33);
      canvas.drawRect(
          Rect.fromCenter(center: p, width: 0.05, height: 0.05),
          Paint()..color = _dim(def.a, i % 4 == 0 ? 0.34 : 0.2));
    }
    canvas.restore();
  }

  /// A world built over with hexagonal cells, some lit, some broken away.
  static void _hiveCluster(Canvas canvas, BackdropDef def, math.Random rng) {
    const body = 0.56, r = 0.085;
    _glow(canvas, Offset.zero, 0.9, def.a, 0.16);
    _sphere(canvas, Offset.zero, body, def.a, lit: 0.34);
    canvas.save();
    canvas.clipPath(_disc(Offset.zero, body));
    for (var q = -5; q <= 5; q++) {
      for (var s = -8; s <= 8; s++) {
        final flat = Offset(r * 1.5 * q, r * math.sqrt(3) * (s + q / 2));
        final d = flat.distance / body;
        if (d > 1.15) continue;
        final path = Path();
        for (var i = 0; i < 6; i++) {
          final a = i * math.pi / 3;
          final p = flat + Offset(math.cos(a), math.sin(a)) * r * 0.86;
          // Bend the flat grid round the ball.
          final t = math.min(1.0, p.distance / (body * 1.15));
          final q2 = p.distance == 0
              ? p
              : p / p.distance * body * math.sin(t * math.pi / 2);
          i == 0 ? path.moveTo(q2.dx, q2.dy) : path.lineTo(q2.dx, q2.dy);
        }
        final roll = rng.nextDouble();
        canvas.drawPath(
            path..close(),
            Paint()
              ..color = roll < 0.12
                  ? def.a.withValues(alpha: 0.2)
                  : CosmoPalette.bgDeep.withValues(alpha: 0.2 + roll * 0.3));
      }
    }
    canvas.restore();
    _nightSide(canvas, body);
  }

  /// The unlit lower right of a ball of radius [r].
  static void _nightSide(Canvas canvas, double r) {
    canvas.drawCircle(
        Offset.zero,
        r * 1.01,
        Paint()
          ..shader = ui.Gradient.radial(Offset(-r * 0.45, -r * 0.5), r * 1.75, [
            CosmoPalette.bgDeep.withValues(alpha: 0),
            CosmoPalette.bgDeep.withValues(alpha: 0.35),
            CosmoPalette.bgDeep.withValues(alpha: 0.9),
          ], const [0.2, 0.6, 1]));
  }

  /// A cut-gem planet with splinters in orbit.
  static void _crystalStar(Canvas canvas, BackdropDef def, math.Random rng) {
    const body = 0.52;
    _glow(canvas, Offset.zero, 0.9, def.a, 0.16);
    List<Offset> loop(int n, double r, double turn) => [
          for (var i = 0; i < n; i++)
            Offset(math.cos(turn + i / n * math.pi * 2) * r,
                math.sin(turn + i / n * math.pi * 2) * r),
        ];
    void facet(List<Offset> points) {
      canvas.drawPath(
          Path()..addPolygon(points, true),
          Paint()
            ..color = _dim(rng.nextDouble() < 0.22 ? def.b : def.a,
                0.14 + rng.nextDouble() * 0.24));
    }

    final outer = loop(12, body, 0), inner = loop(6, body * 0.55, 0.26);
    for (var i = 0; i < 6; i++) {
      final n = (i + 1) % 6;
      facet([const Offset(-0.05, -0.05), inner[i], inner[n]]);
      facet([inner[i], outer[i * 2], outer[i * 2 + 1]]);
      facet([inner[i], outer[i * 2 + 1], outer[(i * 2 + 2) % 12], inner[n]]);
    }
    _nightSide(canvas, body);
    for (var i = 0; i < 18; i++) {
      final a = rng.nextDouble() * math.pi * 2;
      final d = 0.64 + rng.nextDouble() * 0.26;
      canvas.save();
      canvas.rotate(-0.3);
      canvas.translate(math.cos(a) * d, math.sin(a) * d * 0.45);
      canvas.rotate(rng.nextDouble() * math.pi);
      final k = 0.014 + rng.nextDouble() * 0.026;
      canvas.drawPath(
          Path()
            ..addPolygon([
              Offset(-k * 1.8, 0),
              Offset(0, -k * 0.6),
              Offset(k * 1.8, 0),
              Offset(0, k * 0.6),
            ], true),
          Paint()..color = _dim(def.a, 0.2 + rng.nextDouble() * 0.16));
      canvas.restore();
    }
  }

  static void _blackHole(Canvas canvas, BackdropDef def) {
    _glow(canvas, Offset.zero, 0.98, def.b, 0.15);
    canvas.save();
    canvas.rotate(-0.2);
    void disc({required bool front}) {
      for (var i = 0; i < 7; i++) {
        final r = 0.5 + i * 0.065;
        canvas.drawArc(
            Rect.fromCenter(
                center: Offset.zero, width: r * 2, height: r * 2 * 0.24),
            front ? 0 : math.pi,
            math.pi,
            false,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 0.05
              ..color = Color.lerp(def.a, def.b, i / 6)!
                  .withValues(alpha: 0.13 - i * 0.015)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.012));
      }
    }

    disc(front: false);
    // Light bent over the top, then the hole itself.
    canvas.drawCircle(
        Offset.zero,
        0.37,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.05
          ..color = def.a.withValues(alpha: 0.13)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.016));
    canvas.drawCircle(
        Offset.zero, 0.35, Paint()..color = const Color(0xFF020204));
    disc(front: true);
    canvas.restore();
  }
}
