import 'package:cosmo_strike_flutter_app/ui/cs.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/tr.dart';
import '../../game/run_upgrades.dart';
import 'run_stat_tiles.dart';

/// After a level clear: pick 1 of 3 upgrades that stack for the rest of the
/// run. Three tall cards (rarity-coloured, current stacks shown) deal in on
/// a stagger; the run's build so far sits underneath. Tapping a card picks
/// it — there is no skip, the choice IS the reward.
class UpgradeDraftOverlay extends StatefulWidget {
  const UpgradeDraftOverlay({
    super.key,
    required this.options,
    required this.upgrades,
    required this.nextLevel,
    required this.onPick,
    this.offer,
    this.pickTwo = false,
  });

  final List<UpgradeDef> options;
  final RunUpgrades upgrades;
  final int nextLevel;
  final ValueChanged<UpgradeId> onPick;

  /// Beside the title: the rewarded-ad key for a second pick.
  final Widget? offer;

  /// Two cards may be taken from this deal.
  final bool pickTwo;

  @override
  State<UpgradeDraftOverlay> createState() => _UpgradeDraftOverlayState();
}

class _UpgradeDraftOverlayState extends State<UpgradeDraftOverlay> {
  UpgradeId? _picked;

  void _pick(UpgradeId id) {
    if (_picked != null) return;
    // The card's CsPressable already played its (Haptics-setting aware)
    // medium tap.
    setState(() => _picked = id);
    // Let the chosen card's confirm pulse land before moving on.
    Future.delayed(const Duration(milliseconds: 420), () {
      if (mounted) widget.onPick(id);
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final t = cs.type;
    return GameplayOverlayFrame(
      scrim: CsColors.scrim,
      washes: const [CsWash.violetTopRight, CsWash.cyanBottomLeft],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CsLabel('Upgrade · before level {level}'.trf({'level': widget.nextLevel.toString().padLeft(2, '0')}),
              color: CsColors.violet),
          SizedBox(height: cs(6)),
          Row(children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: CsHeadline(
                    widget.pickTwo ? const ['Choose ', 'two'] : const ['Choose your ', 'edge'],
                    prismIndex: 1,
                    maxLines: 1,
                    style: t.display(40, em: -0.04, height: 1)),
              ),
            ),
            if (_picked == null && widget.offer != null) ...[
              SizedBox(width: cs(14)),
              widget.offer!,
            ],
          ]),
          SizedBox(height: cs(18)),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < widget.options.length; i++) ...[
                  if (i > 0) SizedBox(width: cs(14)),
                  Expanded(
                    child: _DealIn(
                      index: i,
                      child: _UpgradeCard(
                        def: widget.options[i],
                        owned: widget.upgrades.stacks(widget.options[i].id),
                        state: _picked == null
                            ? _CardState.idle
                            : (_picked == widget.options[i].id ? _CardState.picked : _CardState.dimmed),
                        onTap: () => _pick(widget.options[i].id),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          SizedBox(height: cs(14)),
          _BuildStrip(upgrades: widget.upgrades),
        ],
      ),
    );
  }
}

enum _CardState { idle, picked, dimmed }

class _UpgradeCard extends StatelessWidget {
  const _UpgradeCard({required this.def, required this.owned, required this.state, required this.onTap});
  final UpgradeDef def;
  final int owned;
  final _CardState state;
  final VoidCallback onTap;

  static Color rarityColor(UpgradeRarity r) => switch (r) {
        UpgradeRarity.common => CsColors.ink60,
        UpgradeRarity.rare => CsColors.cyan,
        UpgradeRarity.epic => CsColors.gold,
      };

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final t = cs.type;
    final rc = rarityColor(def.rarity);
    final content = Padding(
      padding: EdgeInsets.all(cs(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Text(def.category.tr.caps, style: t.mono(9, color: CsColors.ink45)),
            const Spacer(),
            Text(def.rarity.name.tr.caps, style: t.mono(9, color: rc)),
          ]),
          const Spacer(),
          Icon(upgradeIcon(def.id), size: cs(34), color: def.rarity == UpgradeRarity.common ? CsColors.ink : rc),
          SizedBox(height: cs(12)),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(def.name.tr, maxLines: 1, style: t.display(20, em: -0.02, height: 1.05)),
          ),
          SizedBox(height: cs(6)),
          Text(def.blurb.tr, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.body),
          const Spacer(),
          _StackPips(owned: owned, max: def.maxStacks),
        ],
      ),
    );
    final Widget card = switch (state) {
      _CardState.picked => CsPrismRing(radius: CsRadius.card, rotate: true, width: 2, child: content),
      _ => CsTile(
          state: def.rarity == UpgradeRarity.epic ? CsTileState.pro : CsTileState.selected,
          radius: CsRadius.card,
          padding: EdgeInsets.zero,
          child: content,
        ),
    };
    return AnimatedOpacity(
      duration: CsMotion.base,
      opacity: state == _CardState.dimmed ? 0.3 : 1,
      child: AnimatedScale(
        duration: CsMotion.base,
        curve: CsMotion.emphasis,
        scale: state == _CardState.picked ? 1.04 : 1,
        child: CsPressable(
          onTap: state == _CardState.idle ? onTap : null,
          haptic: CsHaptic.medium,
          semanticLabel: def.name.tr,
          // The picked card's prism ring turns; keep its repaint to itself.
          child: RepaintBoundary(child: card),
        ),
      ),
    );
  }
}

/// Owned stacks (filled) + this pick (prism) + remaining (outline).
class _StackPips extends StatelessWidget {
  const _StackPips({required this.owned, required this.max});
  final int owned;
  final int max;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return Row(children: [
      for (var i = 0; i < max; i++) ...[
        if (i > 0) SizedBox(width: cs(5)),
        Container(
          width: cs(18),
          height: 3,
          decoration: BoxDecoration(
            color: i < owned ? CsColors.ink : (i == owned ? null : CsColors.track),
            gradient: i == owned ? CsGradients.prism : null,
          ),
        ),
      ],
      SizedBox(width: cs(8)),
      Text(owned == 0 ? 'NEW'.tr : 'LV {n}'.trf({'n': owned + 1}), style: cs.type.mono(9, color: CsColors.ink45)),
    ]);
  }
}

/// The run's build so far: one chip per owned upgrade with its level.
class _BuildStrip extends StatelessWidget {
  const _BuildStrip({required this.upgrades});
  final RunUpgrades upgrades;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final owned = UpgradeCatalog.all.where((u) => upgrades.stacks(u.id) > 0).toList();
    return SizedBox(
      height: cs(30).clamp(28.0, 40.0),
      child: Row(children: [
        CsLabel('Your build', size: 10),
        SizedBox(width: cs(12)),
        Expanded(
          child: owned.isEmpty
              ? Text('Your first pick starts your build.'.tr, style: cs.type.mono(10, color: CsColors.ink30))
              : ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: owned.length,
                  separatorBuilder: (_, _) => SizedBox(width: cs(8)),
                  itemBuilder: (_, i) => Center(
                    child: CsChip(
                      '${owned[i].name.tr} ${upgrades.stacks(owned[i].id)}',
                      icon: upgradeIcon(owned[i].id),
                    ),
                  ),
                ),
        ),
      ]),
    );
  }
}

/// Deals card [index] in: drops 28 px onto its slot on `dropIn` while it
/// fades (CsFadeUp: FadeTransition + a Transform on the cached card, no
/// Opacity rebuilds), 120 ms after the previous card. Reduce motion: a plain
/// 120 ms fade, no drop or stagger.
class _DealIn extends StatelessWidget {
  const _DealIn({required this.index, required this.child});
  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return CsFadeUp(
      delay: Duration(milliseconds: 120 * index),
      distance: -28,
      duration: CsMotion.gentle,
      curve: CsMotion.dropIn,
      child: child,
    );
  }
}

/// Glyph per upgrade (shared with the game-over build summary).
IconData upgradeIcon(UpgradeId id) => switch (id) {
      UpgradeId.twinCannon => Symbols.stacks_rounded,
      UpgradeId.wideSpread => Symbols.call_split_rounded,
      UpgradeId.rapidServos => Symbols.speed_rounded,
      UpgradeId.piercingRounds => Symbols.arrow_right_alt_rounded,
      UpgradeId.heavyRounds => Symbols.weight_rounded,
      UpgradeId.wingman => Symbols.flight_rounded,
      UpgradeId.shieldRegen => Symbols.shield_rounded,
      UpgradeId.hullPlating => Symbols.security_rounded,
      UpgradeId.magnetField => Symbols.attractions_rounded,
      UpgradeId.missileRack => Symbols.rocket_rounded,
      UpgradeId.grazeField => Symbols.radar_rounded,
      UpgradeId.siphon => Symbols.bolt_rounded,
      UpgradeId.overcharge => Symbols.electric_bolt_rounded,
      UpgradeId.chainLink => Symbols.link_rounded,
    };
