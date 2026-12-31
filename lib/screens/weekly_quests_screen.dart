import 'package:material_ui/material_ui.dart';
import 'package:cosmo_strike_flutter_app/l10n/tr.dart';
import 'package:cosmo_strike_flutter_app/models/weekly_quest.dart';
import 'package:cosmo_strike_flutter_app/screens/daily_challenges_screen.dart'
    show ChallengeRow, ChallengeSummary;
import 'package:cosmo_strike_flutter_app/services/weekly_quest_service.dart';
import 'package:cosmo_strike_flutter_app/ui/cs.dart';
import 'package:cosmo_strike_flutter_app/widgets/directives/directives_status.dart';
import 'package:cosmo_strike_flutter_app/widgets/list_entrance.dart';
import 'package:cosmo_strike_flutter_app/widgets/reward_toast.dart';
import 'package:cosmo_strike_flutter_app/widgets/ads/banner_ad_widget.dart';

/// The Weekly tab of the challenges hub (ChallengesHubScreen owns the
/// CsScaffold + tab chrome; this renders only the two-region body).
/// Mirrors DailyChallengesBody: LEFT = the week's progress ring + rules,
/// RIGHT = the hairline-separated quest list.
class WeeklyQuestsBody extends StatefulWidget {
  const WeeklyQuestsBody({super.key});

  @override
  State<WeeklyQuestsBody> createState() => _WeeklyQuestsBodyState();
}

class _WeeklyQuestsBodyState extends State<WeeklyQuestsBody> {
  final WeeklyQuestService _service = WeeklyQuestService();

  /// Rows stagger in on first open only.
  final _entrance = ListEntrance();

  @override
  void initState() {
    super.initState();
    // No-op when this week's set is already loaded.
    WidgetsBinding.instance.addPostFrameCallback((_) => _service.initialize());
  }

  Future<void> _claimReward(WeeklyQuest quest) async {
    final success = await _service.claimReward(quest.id);
    if (!success || !mounted) return;

    // Credits + Frontline XP are paid inside WeeklyQuestService.claimReward;
    // paying here again doubled the reward.
    // The toast brings its own coin sound + haptic.
    RewardToast.show(
      title: 'OP COMPLETE'.tr,
      amount: '+{n} CR · +{xp} FRONTLINE XP'.trf({
        'n': quest.coinReward,
        'xp': quest.battlePassXpReward,
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _service,
      builder: (context, _) {
        final cs = context.cs;
        final quests = _service.quests;
        final claimable = _service.claimableCount;

        return CsSplit(
          // Inline banner in the summary column (no full-width banners).
          leftFooter: ColumnBannerAd(maxHeight: context.cs.isTablet ? 100 : 60),
          left: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ChallengeSummary(
                  completed: _service.completedCount,
                  total: quests.length,
                  ringLabel: 'This week',
                  note: claimable > 0
                      ? CsMeta(
                          (claimable == 1
                                  ? '1 reward ready to claim'
                                  : '{n} rewards ready to claim')
                              .trf({'n': claimable}),
                          color: CsColors.mint,
                          icon: Symbols.redeem_rounded,
                        )
                      : null,
                  rules: const [
                    'New ops every Monday',
                    'Bigger targets, bigger credit payouts',
                    'Ops pay Frontline XP too',
                  ],
                ),
              ),
              const DirectivesOfflineNote(),
            ],
          ),
          right: quests.isEmpty
              ? (_service.loadFailed
                    ? DirectivesLoadError(onRetry: _service.refresh)
                    : const DirectivesSkeleton(count: 5))
              : RefreshIndicator(
                  onRefresh: _service.refresh,
                  color: CsColors.ink,
                  backgroundColor: CsColors.raised,
                  child: ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.only(bottom: cs(12)),
                    itemCount: quests.length + 1,
                    itemBuilder: (context, i) {
                      if (i == 0) return const CsHairline();
                      final quest = quests[i - 1];
                      return _entrance.wrap(
                        i - 1,
                        key: ValueKey(quest.id),
                        ChallengeRow(
                          title: quest.displayTitle,
                          description: quest.displayDescription,
                          difficulty: quest.difficulty,
                          currentProgress: quest.currentProgress,
                          targetValue: quest.targetValue,
                          progress: quest.progressPercentage,
                          isCompleted: quest.isCompleted,
                          claimed: quest.claimedReward,
                          canClaim: quest.canClaim,
                          coinReward: quest.coinReward,
                          xpReward: quest.battlePassXpReward,
                          xpText: '{n} FL XP',
                          onClaim: () => _claimReward(quest),
                        ),
                      );
                    },
                  ),
                ),
        );
      },
    );
  }
}
