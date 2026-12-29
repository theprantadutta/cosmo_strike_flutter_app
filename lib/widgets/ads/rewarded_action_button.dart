import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:cosmo_strike_flutter_app/l10n/tr.dart';
import 'package:get_it/get_it.dart';
import 'package:cosmo_strike_flutter_app/services/ads/ad_service.dart';
import 'package:cosmo_strike_flutter_app/ui/cs.dart';
import 'package:cosmo_strike_flutter_app/utils/constants.dart';

/// Generic "watch an ad for X" row (secondary outlined pill) used by the
/// rewarded placements (free power-up, bonus XP, …). Self-hides for Pro / when ads are disabled, disables
/// itself when no ad is loaded or the daily cap is hit, and re-checks readiness
/// live (1s ticker) so it enables the moment the rewarded ad finishes loading.
///
/// [onWatch] performs the actual ad show + grant (typically
/// `AdService.showRewardedCapped(...)`); the button just handles gating + UI.
class RewardedActionButton extends StatefulWidget {
  /// Kept for API compatibility; the button is always Prism Noir styled.
  final GameTheme theme;
  final IconData icon;
  final String label;

  /// AdService cap key (e.g. [AdService.capFreePowerUp]). When set, the button
  /// gates on the daily cap and shows "N left today". Null → gate only on a
  /// loaded ad.
  final String? capKey;

  /// Does the ad + grant. Should call AdService.showRewarded(Capped). Awaited so
  /// the button can refresh its "N left" after.
  final Future<void> Function() onWatch;

  const RewardedActionButton({
    super.key,
    required this.theme,
    required this.icon,
    required this.label,
    required this.onWatch,
    this.capKey,
  });

  @override
  State<RewardedActionButton> createState() => _RewardedActionButtonState();
}

class _RewardedActionButtonState extends State<RewardedActionButton> {
  Timer? _ticker;

  AdService? get _ads =>
      GetIt.I.isRegistered<AdService>() ? GetIt.I<AdService>() : null;

  @override
  void initState() {
    super.initState();
    _ads?.preloadRewarded();
    // Re-evaluate readiness/cap periodically so the button enables when the ad
    // loads and the "N left today" updates after a watch.
    _ticker = Timer.periodic(const Duration(seconds: 2), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  bool _enabled(AdService ads) => widget.capKey != null
      ? ads.canShowCapped(widget.capKey!)
      : ads.isRewardedReady;

  Future<void> _onTap() async {
    await widget.onWatch();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final ads = _ads;
    if (ads == null || !ads.adsEnabled) return const SizedBox.shrink();

    final cs = context.cs;
    final t = cs.type;
    final enabled = _enabled(ads);
    final remaining =
        widget.capKey != null ? ads.dailyRemaining(widget.capKey!) : null;
    final subtitle = enabled
        ? (remaining != null ? '{n} left today'.trf({'n': remaining}) : 'Optional. Watch to earn')
        : (remaining == 0
            ? 'Resets tomorrow'
            : 'No ad available');

    // Secondary-pill styling: 1px outlined stadium, play glyph, Syne label
    // with the cap status in mono beneath, the reward glyph trailing.
    return Opacity(
      opacity: enabled ? 1 : 0.4,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: cs(6)),
        child: CsPressable(
          onTap: enabled ? _onTap : null,
          semanticLabel: widget.label.tr,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: EdgeInsets.symmetric(horizontal: cs(18), vertical: cs(8)),
            decoration: const ShapeDecoration(
              shape: CsBox(side: BorderSide(color: CsColors.lineStrong)),
            ),
            child: Row(
              children: [
                Icon(Symbols.play_circle_rounded, size: cs(22), color: CsColors.gold),
                SizedBox(width: cs(12)),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        widget.label.tr,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.display(13, weight: FontWeight.w700, em: 0.02, height: 1.2),
                      ),
                      SizedBox(height: cs(2)),
                      Text(
                        subtitle.tr.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.mono(9.5, color: CsColors.ink45),
                      ),
                    ],
                  ),
                ),
                SizedBox(width: cs(10)),
                Icon(widget.icon, size: cs(20), color: CsColors.ink60),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
