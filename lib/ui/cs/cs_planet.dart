import 'package:material_ui/material_ui.dart';

import '../../theme/cosmo_theme.dart';

/// A small banded planet with a ring, printed in dots. [dim] fades it for
/// locked states. Static paint.
class CsPlanet extends StatelessWidget {
  const CsPlanet({super.key, required this.size, this.dim = false});
  final double size;
  final bool dim;

  @override
  Widget build(BuildContext context) => Opacity(
        opacity: dim ? 0.4 : 1,
        child: SizedBox.square(
          dimension: size,
          child: const RepaintBoundary(child: CustomPaint(painter: _PlanetPainter())),
        ),
      );
}

class _PlanetPainter extends CustomPainter {
  const _PlanetPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const n = 41; // dots across
    final d = size.shortestSide / n;
    final paint = Paint()..isAntiAlias = d > 2.5;
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        final dx = x - 20.0, dy = y - 20.0;
        final inside = dx * dx + dy * dy <= 13.2 * 13.2;
        // The ring: a flat, tilted ellipse.
        final u = dx * .95 + dy * -.32, v = dx * .32 + dy * .95;
        final e = (u * u) / (19.5 * 19.5) + (v * v) / (4.6 * 4.6);
        final ring = e > .80 && e < 1.12;
        LcdToken? ink;
        if (inside) {
          final shade = (dx * .75 + dy * .62) / 13.2;
          ink = shade > .62 || (shade > .38 && (x + y).isEven)
              ? LcdToken.ink
              : const {-9, -4, -3, 2, 7}.contains(dy.toInt())
                  ? LcdToken.dim
                  : LcdToken.light;
        }
        if (ring && (!inside || v > 0)) ink = LcdToken.ink;
        if (inside && v > 0 && e >= 1.12 && e < 1.45) ink = LcdToken.glow;
        if (ink == null) continue;
        canvas.drawRect(Rect.fromLTWH(x * d, y * d, d * .9, d * .9),
            paint..color = LcdColor(ink));
      }
    }
  }

  @override
  bool shouldRepaint(_PlanetPainter old) => false;
}
