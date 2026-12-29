import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:cosmo_strike_flutter_app/l10n/tr.dart';
import 'package:cosmo_strike_flutter_app/ui/cs.dart';

/// Home's bottom navigation: equal-width [HomeNavItem] cells in
/// one panel, split by short rules, standing on Home's strip of ground.
///
/// The cells fade up in a short stagger when the bar first mounts. Home
/// stays mounted under pushed routes, so coming back never replays it.
class HomeNavBar extends StatelessWidget {
  const HomeNavBar({super.key, required this.items});
  final List<Widget> items;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const ShapeDecoration(
        color: CsColors.raised,
        shape: CsBox(side: BorderSide(color: CsColors.lineSubtle, width: 1.3)),
      ),
      child: Row(
        children: [
          for (final (i, item) in items.indexed) ...[
            if (i > 0) Container(width: 1.3, height: context.cs(20), color: CsColors.lineSubtle),
            Expanded(child: CsFadeUp(index: i, distance: 8, child: item)),
          ],
        ],
      ),
    );
  }
}

/// One Home nav destination: a label with an optional badge and "ready"
/// block, filling its cell with a ≥48dp touch target.
class HomeNavItem extends StatelessWidget {
  const HomeNavItem({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.badge,
    this.dot = false,
    this.semanticLabel,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final String? badge;
  final bool dot;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final t = cs.type;
    return CsPressable(
      onTap: onTap,
      semanticLabel: semanticLabel ?? label.tr,
      // Fixed height (FittedBox needs a bounded box, or it grows to keep
      // the content's aspect ratio across the full cell width).
      child: SizedBox(
        height: math.max(48.0, cs(50)),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: cs(4), vertical: cs(5)),
          // The pressable carries the full semantic label (badge included).
          child: ExcludeSemantics(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (dot) ...[
                    // Pops in when a reward becomes ready.
                    CsPop(
                      trigger: dot,
                      playOnMount: true,
                      peak: 1.4,
                      child: Container(width: cs(8), height: cs(8), color: CsColors.pink),
                    ),
                    SizedBox(width: cs(6)),
                  ],
                  Text(label.tr.toUpperCase(),
                      maxLines: 1, style: t.mono(13, weight: FontWeight.w700, em: .05, color: CsColors.ink)),
                  if (badge != null) ...[
                    SizedBox(width: cs(6)),
                    // Pops when the progress / tier changes.
                    CsPop(
                      trigger: badge,
                      peak: 1.18,
                      child: Text(badge!, maxLines: 1, style: t.mono(11, color: CsColors.ink70, em: 0)),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
