import 'dart:async';

import 'package:get_it/get_it.dart';
import 'package:material_ui/material_ui.dart';
import 'package:cosmo_strike_flutter_app/l10n/server_text.dart';
import 'package:cosmo_strike_flutter_app/l10n/tr.dart';
import 'package:cosmo_strike_flutter_app/models/daily_challenge.dart';
import 'package:cosmo_strike_flutter_app/services/ads/ad_service.dart';
import 'package:cosmo_strike_flutter_app/services/daily_challenge_service.dart';
import 'package:cosmo_strike_flutter_app/ui/cs.dart';

/// Small key on an unfinished directive card: watch an ad, get another
/// directive of the same difficulty. Hidden for All Access and while ads are
/// off; dimmed until an ad is ready or once today's swaps are used.
class SwapDirectiveButton extends StatefulWidget {
  const SwapDirectiveButton({super.key, required this.challenge});

  final DailyChallenge challenge;

  @override
  State<SwapDirectiveButton> createState() => _SwapDirectiveButtonState();
}

class _SwapDirectiveButtonState extends State<SwapDirectiveButton> {
  AdService? get _ads =>
      GetIt.I.isRegistered<AdService>() ? GetIt.I<AdService>() : null;

  @override
  void initState() {
    super.initState();
    _ads?.preloadRewarded();
  }

  Future<void> _ask(AdService ads) async {
    final yes = await showCsDialog<bool>(
      context,
      builder: (context) => SwapDirectiveDialog(
        remaining: ads.dailyRemaining(AdService.capDirectiveSwap),
      ),
    );
    if (yes != true || !mounted) return;
    final overlay = Navigator.of(context, rootNavigator: true).context;
    final id = widget.challenge.id;
    final shown = await ads.showRewardedCapped(
      capKey: AdService.capDirectiveSwap,
      onReward: () => unawaited(_swap(id, overlay)),
    );
    if (!shown && overlay.mounted) showCsToast(overlay, 'No ad available');
  }

  /// The card (and this button) is gone once the swap lands, so the toast uses
  /// the navigator's context.
  static Future<void> _swap(String id, BuildContext overlay) async {
    final next = await DailyChallengeService().swapDirective(id);
    if (next == null || !overlay.mounted) return;
    showCsToast(
      overlay,
      'New directive: {title}'.trf({'title': serverText(next.displayTitle)}),
      kind: CsToastKind.success,
      icon: Symbols.swap_horiz_rounded,
    );
  }

  @override
  Widget build(BuildContext context) {
    final ads = _ads;
    if (ads == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: ads.rewardedReadiness,
      builder: (context, _) => ads.adsEnabled
          ? SwapKey(
              onTap: ads.canShowCapped(AdService.capDirectiveSwap)
                  ? () => _ask(ads)
                  : null,
            )
          : const SizedBox.shrink(),
    );
  }
}

/// The key itself: swap arrows with a small play mark, as tall as the card's
/// Fly button.
class SwapKey extends StatelessWidget {
  const SwapKey({super.key, this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final h = cs(34).clamp(34.0, 44.0);
    return Padding(
      padding: EdgeInsets.only(right: cs(8)),
      child: Opacity(
        opacity: onTap == null ? 0.4 : 1,
        child: CsPressable(
          onTap: onTap,
          semanticLabel: 'Swap this directive?'.tr,
          child: Container(
            height: h,
            padding: EdgeInsets.symmetric(horizontal: cs(8)),
            decoration: const ShapeDecoration(
              shape: CsBox(side: BorderSide(color: CsColors.lineStrong)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Symbols.play_circle_rounded, size: cs(14), color: CsColors.gold),
                SizedBox(width: cs(3)),
                Icon(Symbols.swap_horiz_rounded, size: cs(18), color: CsColors.ink),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Says what the ad buys. Pops true for "Watch ad".
class SwapDirectiveDialog extends StatelessWidget {
  const SwapDirectiveDialog({super.key, required this.remaining});

  final int remaining;

  @override
  Widget build(BuildContext context) {
    return CsDialog(
      eyebrow: 'Daily Directives',
      title: 'Swap this directive?',
      message: 'Watch an ad to get a different one with the same difficulty and reward. '
          'Progress on this one is lost.',
      content: CsMeta('{n} left today'.trf({'n': remaining})),
      actions: [
        CsButton.secondary(
          label: 'Not now',
          onPressed: () => Navigator.of(context).pop(false),
        ),
        CsButton.primary(
          label: 'Watch ad',
          icon: Symbols.play_circle_rounded,
          onPressed: () => Navigator.of(context).pop(true),
        ),
      ],
    );
  }
}
