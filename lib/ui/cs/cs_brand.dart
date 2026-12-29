import 'package:material_ui/material_ui.dart';

import '../../theme/cosmo_theme.dart';
import 'cs_lcd.dart';

/// The name players see. IDs, links and store entries keep the old one.
const String kGameName = 'Space Shooter Classic';

/// The Twin Engine mark: the ship from the logo, the same art as in the game.
class CsLogoMark extends StatelessWidget {
  const CsLogoMark({super.key, this.size = 26});
  final double size;

  @override
  Widget build(BuildContext context) =>
      CsPixelArt(CsPixelArt.ship, dot: context.cs(size) * 1.25 / 21);
}

/// SPACE / SHOOTER / CLASSIC with the three signal bars, as in the logo.
class CsHeroWordmark extends StatelessWidget {
  const CsHeroWordmark({super.key, this.size = 62});
  final double size;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final type = CsType.latin(cs.s);
    final big = type.display(size, em: -.06, height: .98);
    return Semantics(
      label: kGameName,
      header: true,
      child: ExcludeSemantics(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('SPACE', maxLines: 1, style: big),
            Text('SHOOTER', maxLines: 1, style: big),
            SizedBox(height: cs(size * .1)),
            Row(mainAxisSize: MainAxisSize.min, children: [
              Text('CLASSIC',
                  maxLines: 1,
                  style: type.display(size * .32,
                      weight: FontWeight.w700, em: .28, height: 1)),
              SizedBox(width: cs(size * .16)),
              for (var i = 0; i < 3; i++)
                Container(
                  width: cs(size * .12),
                  height: cs(size * .28),
                  margin: EdgeInsets.only(right: cs(size * .06)),
                  color: CsColors.ink,
                ),
            ]),
          ],
        ),
      ),
    );
  }
}

/// The name on one line.
class CsWordmark extends StatelessWidget {
  const CsWordmark({super.key, this.size = 14, this.spacing = 0.12});
  final double size;
  final double spacing;

  @override
  Widget build(BuildContext context) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(kGameName.toUpperCase(),
            maxLines: 1,
            softWrap: false,
            style: CsType.latin(context.cs.s).display(size, em: spacing, height: 1)),
      );
}

/// Mark + wordmark.
class CsLogoLockup extends StatelessWidget {
  const CsLogoLockup({super.key, this.markSize = 26, this.textSize = 14});
  final double markSize;
  final double textSize;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CsLogoMark(size: markSize),
          SizedBox(width: context.cs(12)),
          CsWordmark(size: textSize),
        ],
      );
}
