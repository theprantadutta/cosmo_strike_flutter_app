import 'package:cosmo_strike_flutter_app/l10n/server_text.dart';
import 'package:cosmo_strike_flutter_app/ui/cs.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/tr.dart';
import '../../models/daily_challenge.dart';
import '../../providers/daily_challenges_provider.dart';
import '../directives_empty_state.dart';
import '../reward_toast.dart';
import 'next_up.dart';

/// Today's daily challenges ("directives") for the pause / game-over
/// overlays: hairline-separated rows with a 2px progress line (mint when
/// complete), optional "+N THIS RUN" deltas and inline CLAIM pills. Renders
/// as a shrink-wrapped column so the caller embeds it in whichever
/// scrollable owns the right-hand region.
///
/// Watches [dailyChallengesProvider], so claims and the post-run progress
/// feed (which lands async from `_submitRun`) rebuild the rows live.
class ChallengePanel extends ConsumerWidget {
  const ChallengePanel({
    super.key,
    this.showRunDelta = false,
    this.runStartProgress,
    this.showClaimAll = true,
    this.entranceDelay,
    this.reduceMotion,
    this.hideFocus = false,
  });

  /// Leave out the directive the game over's NEXT UP strip features
  /// ([NextUp.pickFocus] on the same state), so it isn't listed twice.
  final bool hideFocus;

  /// When set, the rows fade up on mount, starting after this delay and
  /// staggered 55 ms per row (the game-over debrief's beat). Null: no
  /// entrance (pause menu).
  final Duration? entranceDelay;

  /// Overrides [CsReduceMotion.of] for the entrance and fills (tests).
  final bool? reduceMotion;

  /// Show a gold "+N THIS RUN" tag per challenge this run advanced.
  final bool showRunDelta;

  /// Render the in-panel "CLAIM ALL" button. Off when the caller hoists it into
  /// a header instead (see [ChallengeClaimAllButton]).
  final bool showClaimAll;

  /// Per-challenge progress snapshot taken at run start (id → progress);
  /// the delta tags render against this.
  final Map<String, int>? runStartProgress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = context.cs;
    final state = ref.watch(dailyChallengesProvider);

    if (state.isLoading && state.challenges.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: cs(28)),
        child: const CsLoadingState(label: 'Loading directives'),
      );
    }

    if (state.challenges.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: cs(20)),
        // Shared with the Directives hub so both give the same reason.
        child: const DirectivesEmptyState(compact: true),
      );
    }

    final claimable = state.challenges.where((c) => c.canClaim).length;
    final focusId = hideFocus ? NextUp.pickFocus(state.challenges)?.id : null;
    final rows = [
      for (final c in state.challenges)
        if (c.id != focusId) c,
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showClaimAll && claimable > 0)
          Padding(
            padding: EdgeInsets.only(bottom: cs(12)),
            child: const ChallengeClaimAllButton(),
          ),
        for (final (i, c) in rows.indexed)
          _entrance(
            i,
            c.id,
            _ChallengeRow(
              key: ValueKey(c.id),
              challenge: c,
              runDelta: showRunDelta
                  ? (c.currentProgress - (runStartProgress?[c.id] ?? c.currentProgress)).clamp(0, c.currentProgress)
                  : 0,
              // The fill starts from where this run found it, so the run's
              // contribution visibly fills in.
              fillFrom: showRunDelta && c.targetValue > 0
                  ? ((runStartProgress?[c.id] ?? c.currentProgress) / c.targetValue).clamp(0.0, 1.0)
                  : null,
              reduceMotion: reduceMotion,
              onClaim: () async {
                final ok = await ref.read(dailyChallengesProvider.notifier).claimReward(c.id);
                if (ok) {
                  RewardToast.show(title: 'DIRECTIVE COMPLETE', amount: '+${c.coinReward} CR · +${c.xpReward} XP');
                }
              },
            ),
          ),
      ],
    );
  }

  Widget _entrance(int index, String id, Widget row) {
    final delay = entranceDelay;
    if (delay == null) return row;
    return CsFadeUp(
      key: ValueKey('in-$id'),
      delay: delay + CsMotion.stagger(index),
      reduceMotion: reduceMotion,
      child: row,
    );
  }
}

/// Prism-outlined "CLAIM ALL · n" chip made to sit inline in a section header
/// (paired with `ChallengePanel(showClaimAll: false)`). Renders nothing when
/// there's nothing to claim, and watches the provider so it appears/disappears
/// live as directives complete and get claimed.
class ChallengeClaimAllButton extends ConsumerWidget {
  const ChallengeClaimAllButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(dailyChallengesProvider);
    final claimable = state.challenges.where((c) => c.canClaim).length;
    if (claimable == 0) return const SizedBox.shrink();
    return CsButton.prism(
      label: 'Claim all · {n}'.trf({'n': claimable}),
      // CsButton plays its own (Haptics-setting aware) tap.
      onPressed: () async {
        final total = await ref.read(dailyChallengesProvider.notifier).claimAllRewards();
        if (total > 0) {
          RewardToast.show(title: 'ALL DIRECTIVES CLAIMED', amount: '+$total CR');
        }
      },
    );
  }
}

/// One directive: title + difficulty chip + gold reward on top, a 2px progress
/// line, then the mono count (mint "· COMPLETE" when done, gold "+N THIS RUN"
/// when this run advanced it). CLAIM pill on the right when claimable;
/// claimed rows pop once and dim to 45%.
class _ChallengeRow extends StatelessWidget {
  const _ChallengeRow({
    super.key,
    required this.challenge,
    required this.runDelta,
    required this.onClaim,
    this.fillFrom,
    this.reduceMotion,
  });

  final DailyChallenge challenge;
  final int runDelta;
  final VoidCallback onClaim;

  /// Where the progress fill starts on mount (null: at its value).
  final double? fillFrom;
  final bool? reduceMotion;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final t = cs.type;
    final c = challenge;
    final claimed = c.claimedReward;
    final done = c.isCompleted;
    final count = '${c.currentProgress.clamp(0, c.targetValue)} / ${c.targetValue}';

    final status = Text.rich(
      TextSpan(
        text: count,
        children: [
          if (claimed) TextSpan(text: '  ·  ${'CLAIMED'.tr}') else if (done) TextSpan(text: '  ·  ${'COMPLETE'.tr}'),
          if (runDelta > 0 && !done)
            TextSpan(
              text: '  ${'+{n} THIS RUN'.trf({'n': runDelta})}',
              style: const TextStyle(color: CsColors.gold),
            ),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: t.mono(10, em: 0.1, color: done ? CsColors.mint : CsColors.ink45),
    );

    final reward = Text(
      '+${c.coinReward} CR · +${c.xpReward} XP',
      maxLines: 1,
      style: t.mono(11, em: 0.06, color: CsColors.gold),
    );

    final body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Text(serverText(c.displayTitle), maxLines: 1, overflow: TextOverflow.ellipsis, style: t.rowTitle),
                  ),
                  SizedBox(width: cs(8)),
                  CsChip(c.difficulty.name, size: 8),
                ],
              ),
            ),
            // Claimable rows show the reward under the CLAIM pill instead,
            // so the title isn't squeezed to "Casu…" on phones.
            if (!c.canClaim) ...[SizedBox(width: cs(10)), reward],
          ],
        ),
        SizedBox(height: cs(8)),
        _FillLine(value: c.progressPercentage, from: fillFrom, reduceMotion: reduceMotion),
        SizedBox(height: cs(7)),
        status,
      ],
    );

    // Dim through AnimatedOpacity (a composited layer, no per-frame rebuild)
    // and pop once when the claim lands.
    return CsPop(
      trigger: claimed,
      peak: 1.04,
      alignment: Alignment.centerLeft,
      reduceMotion: reduceMotion,
      child: AnimatedOpacity(
        opacity: claimed ? 0.45 : 1,
        duration: CsMotion.base,
        child: Container(
          margin: EdgeInsets.only(top: cs(8)),
          padding: EdgeInsets.symmetric(horizontal: cs(12), vertical: cs(9)),
          decoration: const ShapeDecoration(
            color: CsColors.raised,
            shape: CsBox(side: BorderSide(color: CsColors.lineSubtle, width: 1.3)),
          ),
          child: Row(
            children: [
              Expanded(child: body),
              if (c.canClaim) ...[
                SizedBox(width: cs(14)),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    CsButton.primary(
                      label: 'Claim',
                      size: CsButtonSize.small,
                      // CsButton plays its own (Haptics-setting aware) tap.
                      onPressed: onClaim,
                    ),
                    SizedBox(height: cs(6)),
                    reward,
                  ],
                ),
              ] else if (claimed) ...[
                SizedBox(width: cs(14)),
                Icon(Symbols.check_circle_rounded, size: cs(18), color: CsColors.mint),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The directive's 2px progress line (mint when complete). Fills smoothly
/// from [from] on mount, then glides to each new [value] (900 ms
/// easeOutSoft; 120 ms linear with reduce motion). Animates a scaleX
/// Transform on a cached bar, never layout.
class _FillLine extends StatelessWidget {
  const _FillLine({required this.value, this.from, this.reduceMotion});

  final double value;
  final double? from;
  final bool? reduceMotion;

  @override
  Widget build(BuildContext context) {
    final reduce = CsReduceMotion.of(context, override: reduceMotion);
    final v = value.isNaN ? 0.0 : value.clamp(0.0, 1.0);
    final bar = DecoratedBox(decoration: BoxDecoration(gradient: v >= 1 ? CsGradients.complete : CsGradients.progress));
    return SizedBox(
      height: 2,
      child: DecoratedBox(
        decoration: const BoxDecoration(color: CsColors.track),
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: from ?? v, end: v),
          duration: reduce ? CsMotion.instant : CsMotion.lingering,
          curve: reduce ? Curves.linear : CsMotion.easeOutSoft,
          child: SizedBox.expand(child: bar),
          builder: (_, t, child) => Transform(
            alignment: Alignment.centerLeft,
            transform: Matrix4.diagonal3Values(t.clamp(0.0, 1.0), 1, 1),
            child: child,
          ),
        ),
      ),
    );
  }
}
