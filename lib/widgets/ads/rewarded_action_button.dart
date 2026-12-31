import 'package:material_ui/material_ui.dart';
import 'package:cosmo_strike_flutter_app/l10n/tr.dart';
import 'package:cosmo_strike_flutter_app/ui/cs.dart';
import 'package:cosmo_strike_flutter_app/utils/constants.dart';
import 'package:cosmo_strike_flutter_app/widgets/ads/rewarded_offer.dart';

/// Generic "watch an ad for X" row, used by the rewarded placements. Hides for
/// All Access players and while ads are off, dims when no ad is loaded or the
/// daily limit is reached, and turns on the moment an ad arrives.
///
/// [onWatch] shows the ad and gives the reward (typically
/// `AdService.showRewardedCapped(...)`); the button handles gating and looks.
class RewardedActionButton extends StatelessWidget {
  /// Kept for API compatibility; the button is always styled like the display.
  final GameTheme? theme;
  final IconData icon;
  final String label;

  /// AdService cap key (e.g. `AdService.capFreePowerUp`). When set, the button
  /// gates on the daily cap and shows "N left today". Null → gate only on a
  /// loaded ad.
  final String? capKey;

  /// Does the ad + grant. Should call AdService.showRewarded(Capped).
  final Future<void> Function() onWatch;

  const RewardedActionButton({
    super.key,
    this.theme,
    required this.icon,
    required this.label,
    required this.onWatch,
    this.capKey,
  });

  @override
  Widget build(BuildContext context) =>
      RewardedOffer(capKey: capKey, builder: _build);

  Widget _build(BuildContext context, bool enabled, int? remaining) {
    final cs = context.cs;
    final t = cs.type;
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
          onTap: enabled ? onWatch : null,
          semanticLabel: label.tr,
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
                        label.tr,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.display(13, weight: FontWeight.w700, em: 0.02, height: 1.2),
                      ),
                      SizedBox(height: cs(2)),
                      Text(
                        subtitle.tr.caps,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.mono(9.5, color: CsColors.ink45),
                      ),
                    ],
                  ),
                ),
                SizedBox(width: cs(10)),
                Icon(icon, size: cs(20), color: CsColors.ink60),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
