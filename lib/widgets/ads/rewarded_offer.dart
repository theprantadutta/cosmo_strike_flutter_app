import 'package:get_it/get_it.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/ads/ad_service.dart';

/// Rebuilds an offer as rewarded ads come and go. [builder] gets `ready` (an ad
/// is loaded and today's limit is not used up) and how many are `left` today.
/// Builds nothing for All Access players and while ads are off, unless
/// [always], which then says "not ready".
class RewardedOffer extends StatefulWidget {
  const RewardedOffer({super.key, required this.capKey, required this.builder, this.always = false});

  /// An AdService cap, e.g. [AdService.capFreeGear]; null = no daily limit.
  final String? capKey;
  final Widget Function(BuildContext context, bool ready, int? left) builder;
  final bool always;

  static AdService? get service =>
      GetIt.I.isRegistered<AdService>() ? GetIt.I<AdService>() : null;

  @override
  State<RewardedOffer> createState() => _RewardedOfferState();
}

class _RewardedOfferState extends State<RewardedOffer> {
  final AdService? _ads = RewardedOffer.service;

  @override
  void initState() {
    super.initState();
    _ads?.preloadRewarded();
  }

  @override
  Widget build(BuildContext context) {
    final ads = _ads;
    if (ads == null) return _off(context);
    return ListenableBuilder(
      listenable: ads.rewardedReadiness,
      builder: (context, _) {
        if (!ads.adsEnabled) return _off(context);
        final cap = widget.capKey;
        return cap == null
            ? widget.builder(context, ads.isRewardedReady, null)
            : widget.builder(context, ads.canShowCapped(cap), ads.dailyRemaining(cap));
      },
    );
  }

  Widget _off(BuildContext context) =>
      widget.always ? widget.builder(context, false, 0) : const SizedBox.shrink();
}
