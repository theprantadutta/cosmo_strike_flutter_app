import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/tr.dart';
import '../../models/ship_coins.dart';
import '../../presentation/bloc/coins/coins_cubit.dart';
import '../../services/ads/ad_service.dart';
import '../../ui/cs.dart';
import '../reward_toast.dart';
import 'rewarded_action_button.dart';
import 'rewarded_offer.dart';

/// Whether the day's earning limit still leaves room for an ad's credits: never
/// let a player watch one for nothing.
bool roomForAdCredits(CoinsState state) {
  final now = DateTime.now().toUtc();
  return state.lastEarningReset.toUtc().isBefore(DateTime.utc(now.year, now.month, now.day)) ||
      state.remainingDailyEarnings >= AdService.freeCoinsPerAd;
}

/// Plays a rewarded ad and pays its credits. [placement] tags the ledger entry.
Future<void> watchAdForCredits(CoinsCubit coins, {required String placement}) async {
  await RewardedOffer.service?.showRewardedForCoins(
    onCoins: (amount) async {
      final paid = await coins.earnCoins(
        CoinEarningSource.watchedAd,
        customAmount: amount,
        itemName: 'Watched ad',
        metadata: {'placement': placement},
      );
      if (paid) RewardToast.show(amount: '+{n} CR'.trf({'n': amount}));
    },
  );
}

/// The player is short of credits for [itemName]: says how many are missing and
/// offers an ad or the Armory's credits ([onGetCredits]) on the spot. True when
/// they can pay [cost] now, so the purchase can go on.
Future<bool> showNeedCredits(
  BuildContext context, {
  required String eyebrow,
  required String itemName,
  required int cost,
  required String placement,
  required VoidCallback onGetCredits,
}) async {
  final result = await showCsDialog<_Next>(
    context,
    builder: (_) => _NeedCreditsDialog(
        eyebrow: eyebrow, itemName: itemName, cost: cost, placement: placement),
  );
  if (result == _Next.store) onGetCredits();
  return result == _Next.buy;
}

enum _Next { buy, store }

class _NeedCreditsDialog extends StatelessWidget {
  const _NeedCreditsDialog({
    required this.eyebrow,
    required this.itemName,
    required this.cost,
    required this.placement,
  });
  final String eyebrow, itemName, placement;
  final int cost;

  @override
  Widget build(BuildContext context) => BlocBuilder<CoinsCubit, CoinsState>(
        builder: (context, state) {
          final cs = context.cs;
          final balance = state.balance.total;
          final missing = cost - balance;
          final enough = missing <= 0;
          return CsDialog(
            maxWidth: 540,
            eyebrow: eyebrow,
            title: enough ? 'You have enough now' : 'Need {n} more CR'.trf({'n': missing}),
            message: 'Fly sorties or grab a Credit Cache in the Armory to afford {name}.'
                .trf({'name': itemName.tr}),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  Expanded(
                    child: SizedBox(
                      height: cs(12),
                      child: CustomPaint(
                        painter: CsBlocksPainter((balance / cost).clamp(0, 1).toDouble(),
                            on: CsColors.ink, off: CsColors.track),
                      ),
                    ),
                  ),
                  SizedBox(width: cs(12)),
                  CsCoins('$balance / $cost', size: 12, roll: false),
                ]),
                if (!enough && roomForAdCredits(state)) ...[
                  SizedBox(height: cs(8)),
                  RewardedActionButton(
                    icon: Symbols.add_rounded,
                    label: 'Watch an ad: +{n} CR'.trf({'n': AdService.freeCoinsPerAd}),
                    capKey: AdService.capFreeCoins,
                    onWatch: () => watchAdForCredits(context.read<CoinsCubit>(), placement: placement),
                  ),
                ],
              ],
            ),
            actions: [
              CsButton.text(label: 'Not now', onPressed: () => Navigator.of(context).pop()),
              if (enough)
                CsButton.primary(label: 'Continue', onPressed: () => Navigator.of(context).pop(_Next.buy))
              else
                CsButton.primary(label: 'Get credits', onPressed: () => Navigator.of(context).pop(_Next.store)),
            ],
          );
        },
      );
}
