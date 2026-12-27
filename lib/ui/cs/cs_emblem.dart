import 'package:material_ui/material_ui.dart';

import '../../theme/cosmo_theme.dart';
import 'cs_lcd.dart';
import 'cs_motion.dart';
import 'cs_planet.dart';

/// The three pixel badges of the design.
enum CsEmblemKind { trophy, star, shield }

/// A pixel badge printed in the display's inks.
class CsEmblem extends StatelessWidget {
  const CsEmblem(this.kind, {super.key, this.size = 56, this.color, this.muted = false});
  final CsEmblemKind kind;

  /// Width in design units.
  final double size;
  final Color? color;

  /// Not earned yet: printed in the faint ink.
  final bool muted;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: RepaintBoundary(
          child: CustomPaint(
            size: Size(context.cs(size), context.cs(size) * 9 / 11),
            painter: _EmblemPainter(kind, color, muted),
          ),
        ),
      );
}

class _EmblemPainter extends CustomPainter {
  const _EmblemPainter(this.kind, this.color, this.muted);
  final CsEmblemKind kind;
  final Color? color;
  final bool muted;

  static const _rows = {
    CsEmblemKind.trophy: [
      '##...#...##', '.##.###.##.', '.#########.', '..#######..', '..##o#o##..', //
      '..#######..', '....###....', '....###....', '..#######..',
    ],
    CsEmblemKind.star: [
      '.....#.....', '....###....', '###########', '.#########.', '..#######..', //
      '..###o###..', '.###...###.', '.##.....##.',
    ],
    CsEmblemKind.shield: [
      '###########', '####ooo####', '##oo###oo##', '##o##o##o##', '###o###o###', //
      '.####o####.', '..#######..', '....###....',
    ],
  };

  @override
  void paint(Canvas canvas, Size size) {
    final rows = _rows[kind]!;
    final d = size.width / 11;
    final top = (size.height - rows.length * d) / 2;
    final ink = Paint()
      ..isAntiAlias = d > 2.5
      ..color = color ?? LcdColor(muted ? LcdToken.dim : LcdToken.ink);
    for (var y = 0; y < rows.length; y++) {
      for (var x = 0; x < 11; x++) {
        if (rows[y][x] != '#') continue;
        // Muted ones are hollow checkers, so they read without colour too.
        if (muted && (x + y).isOdd) continue;
        canvas.drawRect(Rect.fromLTWH(x * d, top + y * d, d * .9, d * .9), ink);
      }
    }
  }

  @override
  bool shouldRepaint(_EmblemPainter old) =>
      old.kind != kind || old.color != color || old.muted != muted;
}

/// The ship passing a ringed planet: the picture beside sign-in, naming and
/// privacy.
class CsVoyage extends StatelessWidget {
  const CsVoyage({super.key, this.size = 150});
  final double size;

  @override
  Widget build(BuildContext context) {
    final s = context.cs(size);
    final dot = s / 78;
    return ExcludeSemantics(
      child: SizedBox(
        width: s * 1.12,
        height: s,
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned(right: 0, top: 0, child: CsPlanet(size: s)),
          Positioned(left: 0, bottom: s * .06, child: CsFlight(dot: dot)),
        ]),
      ),
    );
  }
}

/// The player's ship with its engine burning.
class CsFlight extends StatefulWidget {
  const CsFlight({super.key, required this.dot});

  /// Side of one dot in logical px.
  final double dot;

  @override
  State<CsFlight> createState() => _CsFlightState();
}

class _CsFlightState extends State<CsFlight> with SingleTickerProviderStateMixin {
  late final AnimationController _burn =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 480));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (CsReduceMotion.of(context)) {
      _burn.stop();
    } else if (!_burn.isAnimating) {
      _burn.repeat();
    }
  }

  @override
  void dispose() {
    _burn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        AnimatedBuilder(
          animation: _burn,
          builder: (_, _) => CsPixelArt('assets/game/player/player_exhaust_sheet.png',
              dot: widget.dot, frames: 3, frame: (_burn.value * 3).floor()),
        ),
        CsPixelArt(CsPixelArt.ship, dot: widget.dot),
      ]);
}

/// Three ships in formation, for the empty squadron.
class CsSquad extends StatelessWidget {
  const CsSquad({super.key, this.size = 150});
  final double size;

  @override
  Widget build(BuildContext context) {
    final s = context.cs(size), dot = s / 48;
    return ExcludeSemantics(
      child: SizedBox(
        width: s,
        height: s * .62,
        child: Stack(children: [
          Align(alignment: Alignment.topCenter, child: CsPixelArt(CsPixelArt.ship, dot: dot)),
          Align(
              alignment: Alignment.bottomLeft,
              child: CsPixelArt('assets/game/player/livery_vanta.png', dot: dot * .66)),
          Align(
              alignment: Alignment.bottomRight,
              child: CsPixelArt('assets/game/player/livery_redline.png', dot: dot * .66)),
        ]),
      ),
    );
  }
}
