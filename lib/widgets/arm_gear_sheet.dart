import 'dart:math' as math;

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/tr.dart';
import '../models/premium_power_up.dart';
import '../presentation/bloc/power_up/power_up_cubit.dart';
import '../router/routes.dart';
import '../services/ads/ad_service.dart';
import '../ui/cs.dart';
import 'ads/rewarded_offer.dart';
import 'reward_toast.dart';

/// Opens the equipment screen. [freePick] starts it in "pick one for an ad".
Future<void> showArmGear(BuildContext context, {bool freePick = false}) {
  final router = GoRouter.of(context);
  return showCsDialog<void>(
    context,
    builder: (sheet) => ArmGearSheet(
      freePick: freePick,
      onArmory: () {
        Navigator.of(sheet).pop();
        router.push('${AppRoutes.store}?tab=5');
      },
    ),
  );
}

/// The equipment screen: the ship with its one gear slot on the left, every
/// kind of gear on the right. Tap to arm, tap again to put it back; gear that
/// has run out stays on show and leads to the Armory.
class ArmGearSheet extends StatefulWidget {
  const ArmGearSheet({super.key, required this.onArmory, this.freePick = false});
  final VoidCallback onArmory;
  final bool freePick;

  @override
  State<ArmGearSheet> createState() => _ArmGearSheetState();
}

class _ArmGearSheetState extends State<ArmGearSheet> {
  /// The next tap on a tile plays an ad and gives that gear.
  late bool _picking = widget.freePick;
  bool _watching = false;

  Future<void> _takeFree(PremiumPowerUpType gear) async {
    final ads = RewardedOffer.service;
    if (ads == null || _watching) return;
    final cubit = context.read<PowerUpCubit>();
    setState(() => _watching = true);
    final shown = await ads.showRewardedCapped(
      capKey: AdService.capFreeGear,
      onReward: () {
        cubit.grant(gear.inventoryKey, 1);
        if (cubit.state.armed == null) cubit.arm(gear.inventoryKey);
        RewardToast.show(
          icon: gear.icon,
          amount: '+1 {name}'.trf({'name': gear.displayName.tr.caps}),
        );
      },
    );
    if (!mounted) return;
    setState(() {
      _watching = false;
      if (shown) _picking = false;
    });
    if (!shown) showCsToast(context, 'Ad not ready. Try again shortly.');
  }

  void _tap(PremiumPowerUpType gear, PowerUpState state) {
    if (_picking) {
      _takeFree(gear);
      return;
    }
    final cubit = context.read<PowerUpCubit>();
    if (state.armed == gear.inventoryKey) {
      cubit.unarm();
    } else if (state.countFor(gear.inventoryKey) > 0) {
      cubit.arm(gear.inventoryKey);
    } else {
      widget.onArmory();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: cs(20), vertical: cs(10)),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: cs(860), maxHeight: math.max(cs(cs.isTablet ? 480 : 400), 340)),
          child: Material(
            color: CsColors.raised,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(CsRadius.card),
              side: const BorderSide(color: CsColors.lineSubtle, width: 1.5),
            ),
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: EdgeInsets.all(cs(16)),
              child: BlocBuilder<PowerUpCubit, PowerUpState>(
                builder: (context, state) => RewardedOffer(
                  capKey: AdService.capFreeGear,
                  always: true,
                  builder: (context, ready, left) => _content(context, state, ready, left ?? 0),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _content(BuildContext context, PowerUpState state, bool ready, int left) {
    final cs = context.cs;
    final t = cs.type;
    final picking = _picking && (ready || _watching);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Text((picking ? 'Free gear' : 'Arm gear').tr, maxLines: 1, style: t.display(22, em: -.02, height: 1.1)),
          SizedBox(width: cs(16)),
          Expanded(
            child: Text(
              (picking
                      ? 'Pick any piece. A short ad plays, then it is yours.'
                      : 'One piece per flight. Tap it again to put it back.')
                  .tr,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
              style: t.body.copyWith(height: 1.15),
            ),
          ),
        ]),
        SizedBox(height: cs(10)),
        Expanded(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(flex: 9, child: _Bay(gear: PremiumPowerUpType.fromKey(state.armed))),
            SizedBox(width: cs(12)),
            Expanded(flex: 20, child: _grid(context, state, picking)),
          ]),
        ),
        SizedBox(height: cs(10)),
        Row(children: [
          Expanded(
            child: Row(children: [
              if (picking)
                CsButton.secondary(
                    label: 'Cancel', onPressed: _watching ? null : () => setState(() => _picking = false))
              else if (ready) ...[
                Flexible(
                  child: CsButton.secondary(
                    label: 'Watch an ad: free gear',
                    icon: Symbols.play_circle_rounded,
                    onPressed: () => setState(() => _picking = true),
                  ),
                ),
                SizedBox(width: cs(12)),
                Text('{n} left today'.trf({'n': left}), maxLines: 1, style: t.body),
              ],
            ]),
          ),
          SizedBox(width: cs(12)),
          CsButton.primary(label: 'Done', onPressed: () => Navigator.of(context).pop()),
        ]),
      ],
    );
  }

  Widget _grid(BuildContext context, PowerUpState state, bool picking) {
    const gear = PremiumPowerUpType.values;
    final gap = context.cs(7);
    return Column(children: [
      for (var i = 0; i < gear.length; i += 2) ...[
        if (i > 0) SizedBox(height: gap),
        Expanded(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final g in gear.sublist(i, i + 2)) ...[
              if (g != gear[i]) SizedBox(width: gap),
              Expanded(
                child: _GearKey(
                  gear: g,
                  count: state.countFor(g.inventoryKey),
                  armed: state.armed == g.inventoryKey,
                  free: picking,
                  onTap: _watching ? null : () => _tap(g, state),
                ),
              ),
            ],
          ]),
        ),
      ],
    ]);
  }
}

/// One kind of gear. Solid = armed, boxed = in stock, dotted = none left.
class _GearKey extends StatelessWidget {
  const _GearKey({
    required this.gear,
    required this.count,
    required this.armed,
    required this.free,
    required this.onTap,
  });
  final PremiumPowerUpType gear;
  final int count;
  final bool armed, free;
  final VoidCallback? onTap;

  static final _afterNumber = RegExp('(?<=[0-9]\u2069?) ');

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final t = cs.type;
    final empty = count == 0 && !free;
    final fg = armed ? CsColors.onLight : (empty ? CsColors.ink70 : CsColors.ink);
    final small = math.max(cs(11.5), 9.5);

    final Widget stock;
    if (free) {
      stock = Text('FREE'.tr, maxLines: 1, style: t.mono(11, weight: FontWeight.w800, em: .04, color: fg));
    } else if (armed) {
      stock = Text('Armed'.tr.caps, maxLines: 1, style: t.mono(11, weight: FontWeight.w800, em: .04, color: fg));
    } else if (empty) {
      stock = CsCoins(gear.creditCost, size: 11, color: CsColors.ink70);
    } else {
      stock = Text('×$count', maxLines: 1, style: t.mono(15, weight: FontWeight.w800, em: 0, height: 1, color: fg));
    }

    final name = gear.displayName.tr;
    return CsPressable(
      onTap: onTap,
      haptic: CsHaptic.selection,
      semanticLabel: [
        name,
        gear.description.tr,
        if (free)
          'Watch an ad: free {name}'.trf({'name': name})
        else if (armed)
          'Armed'.tr
        else if (empty)
          'None left. Open the Armory'.tr
        else
          'In stock · {n}'.trf({'n': count}),
      ].join(', '),
      child: ExcludeSemantics(
        child: CustomPaint(
          painter: _KeyPainter(solid: armed, dotted: empty),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: cs(10), vertical: cs(5)),
            child: Row(children: [
              Opacity(
                opacity: empty ? .5 : 1,
                child: _Well(armed: armed, art: gear.pixelArt, dot: cs(3)),
              ),
              SizedBox(width: cs(10)),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(children: [
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(name, maxLines: 1, style: t.rowTitle.copyWith(color: fg)),
                        ),
                      ),
                      SizedBox(width: cs(6)),
                      stock,
                    ]),
                    SizedBox(height: cs(2)),
                    Flexible(
                      child: Text(
                        // "15 s" stays on one line.
                        gear.effect.tr.replaceAll(_afterNumber, '\u00A0'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: t.body.copyWith(
                            fontSize: small, height: 1.2, color: armed ? CsColors.onLight : CsColors.ink70),
                      ),
                    ),
                  ],
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// The badge in its hole, so it reads the same on a solid key.
class _Well extends StatelessWidget {
  const _Well({required this.art, required this.dot, this.armed = false});
  final String art;
  final double dot;
  final bool armed;

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.all(dot),
        decoration: armed
            ? BoxDecoration(color: CsColors.raised2, borderRadius: BorderRadius.circular(CsRadius.chip))
            : null,
        child: CsPixelArt(art, dot: dot),
      );
}

class _KeyPainter extends CustomPainter {
  const _KeyPainter({required this.solid, required this.dotted});
  final bool solid, dotted;

  @override
  void paint(Canvas canvas, Size size) {
    final box = RRect.fromRectAndRadius(
        (Offset.zero & size).deflate(.75), const Radius.circular(CsRadius.tile));
    if (solid) {
      canvas.drawRRect(box, Paint()..color = CsColors.ink);
      return;
    }
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = CsColors.lineSubtle;
    if (!dotted) {
      canvas
        ..drawRRect(box, Paint()..color = CsColors.raised2)
        ..drawRRect(box, line);
      return;
    }
    for (final m in (Path()..addRRect(box)).computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 6) {
        canvas.drawPath(m.extractPath(d, d + 3), line);
      }
    }
  }

  @override
  bool shouldRepaint(_KeyPainter old) => old.solid != solid || old.dotted != dotted;
}

/// The ship in its bay, wired to the slot that holds the armed gear.
class _Bay extends StatelessWidget {
  const _Bay({required this.gear});
  final PremiumPowerUpType? gear;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final t = cs.type;
    final gear = this.gear;
    return ClipRRect(
      borderRadius: BorderRadius.circular(CsRadius.tile),
      child: CustomPaint(
        painter: const CsLcdPanelPainter(),
        child: Padding(
          padding: EdgeInsets.all(cs(12)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              child: FittedBox(
                child: SizedBox(
                  width: 33 * 4,
                  height: 31 * 4,
                  child: Stack(children: [
                    const Positioned(left: 0, top: 0, child: CsFlight(dot: 4)),
                    Positioned.fill(child: CustomPaint(painter: _SlotPainter(filled: gear != null))),
                    if (gear != null)
                      Positioned(
                        left: 17.5 * 4,
                        top: 17 * 4,
                        child: CsPop(
                          trigger: gear.index,
                          child: CsPixelArt(gear.pixelArt, dot: 4),
                        ),
                      ),
                  ]),
                ),
              ),
            ),
            SizedBox(height: cs(8)),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text((gear?.displayName ?? 'Slot empty').tr, maxLines: 1, style: t.display(18, em: 0, height: 1.15)),
            ),
            SizedBox(height: cs(3)),
            // Three lines whatever is armed, so the ship never moves.
            SizedBox(
              height: MediaQuery.textScalerOf(context).scale(t.body.fontSize!) * 1.35 * 3,
              child: Text(
                (gear?.description ?? 'Tap a piece of gear. It works as soon as the flight starts.').tr,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: t.body,
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Brackets around the slot and the dotted wire up to the ship's belly.
class _SlotPainter extends CustomPainter {
  const _SlotPainter({required this.filled});
  final bool filled;

  @override
  void paint(Canvas canvas, Size size) {
    const d = 4.0;
    final ink = Paint()..color = filled ? CsColors.ink : CsColors.lineStrong;
    void dot(num x, num y, [num w = 1, num h = 1]) =>
        canvas.drawRect(Rect.fromLTWH(x * d, y * d, w * d - .4, h * d - .4), ink);

    const l = 15, t = 15, side = 17;
    for (final x in const [l, l + side - 1]) {
      for (final y in const [t, t + side - 1]) {
        dot(x == l ? x : x - 3, y, 4);
        dot(x, y == t ? y : y - 3, 1, 4);
      }
    }
    // The wire leaves the hull, turns and enters the slot from the left.
    for (final (x, y) in const [(9, 17), (9, 19), (9, 21), (9, 23), (11, 23), (13, 23)]) {
      dot(x, y);
    }
    if (filled) return;
    dot(l + 8, t + 6, 1, 5);
    dot(l + 6, t + 8, 5);
  }

  @override
  bool shouldRepaint(_SlotPainter old) => old.filled != filled;
}
