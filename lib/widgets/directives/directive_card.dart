import 'package:material_ui/material_ui.dart';
import 'package:cosmo_strike_flutter_app/l10n/server_text.dart';
import 'package:cosmo_strike_flutter_app/l10n/tr.dart';
import 'package:cosmo_strike_flutter_app/models/daily_challenge.dart';
import 'package:cosmo_strike_flutter_app/ui/cs.dart';

/// Where a directive stands, which decides the card's action.
enum DirectiveCardStatus {
  /// Still flying it: the card offers "Fly".
  inProgress,

  /// Target reached, reward not taken: the card offers "Claim".
  claimable,

  /// Reward taken: mint check, dimmed.
  claimed;

  static DirectiveCardStatus of(DailyChallenge c) {
    if (c.claimedReward) return DirectiveCardStatus.claimed;
    if (c.canClaim) return DirectiveCardStatus.claimable;
    return DirectiveCardStatus.inProgress;
  }
}

/// The type glyph for a directive, from its goal: score, hostiles, time in
/// the fight, sorties flown, mode runs (plus graze / boss wording, which the
/// backend may issue as score or kill directives).
IconData directiveIcon(DailyChallenge c) {
  final text = '${c.title} ${c.description}'.toLowerCase();
  if (text.contains('graze')) return Symbols.bolt_rounded;
  if (text.contains('boss')) return Symbols.skull_rounded;
  return switch (c.type) {
    ChallengeType.score => Symbols.scoreboard_rounded,
    ChallengeType.enemiesKilled => Symbols.crisis_alert_rounded,
    ChallengeType.survival => Symbols.timer_rounded,
    ChallengeType.gamesPlayed => Symbols.rocket_launch_rounded,
    ChallengeType.gameMode => Symbols.speed_rounded,
  };
}

/// One Daily Directive as a full card: type glyph, title + difficulty chip,
/// description, a big rolling "7 / 15", a thick progress line, the reward
/// (gold coin + CR, violet XP) and the state's action: Fly (in progress),
/// Claim (complete) or a mint "Claimed" (done, dimmed).
///
/// The card takes whatever height its parent gives it (the board hands each
/// card an equal share of the column) and decides its own density from that
/// height: on short phones the description and the stacked number/action
/// collapse; on tablets the glyph and number grow and the description gets
/// two lines. It never overflows a height >= [minHeight].
///
/// Motion: the bar fills from empty on first mount (CsProgressLine's 900 ms
/// lingering fill), the number rolls with CsOdometer when progress changes,
/// and the whole card pops once when the reward is claimed. Reduce motion is
/// honoured by those foundation widgets.
class DirectiveCard extends StatefulWidget {
  const DirectiveCard({
    super.key,
    required this.challenge,
    this.onFly,
    this.onClaim,
    this.swapKey,
    this.fillOnMount = true,
  });

  final DailyChallenge challenge;

  /// Starts a sortie (in-progress cards). Null hides the button.
  final VoidCallback? onFly;

  /// Claims the reward (complete cards). Tapping the card also claims.
  final VoidCallback? onClaim;

  /// Sits beside Fly (brings its own gap).
  final Widget? swapKey;

  /// Fill the bar from 0 on first mount (off for cards that mount later,
  /// e.g. after the entrance has settled).
  final bool fillOnMount;

  /// The smallest height the card lays out in without overflowing, in
  /// logical px for this device (the board uses it to decide whether the
  /// Weekly Ops / bonus strips still fit).
  static double minHeight(BuildContext context) {
    final cs = context.cs;
    final s = cs.s;
    // padding + title row + reward line + bar + gaps, OR the Fly/Claim pill.
    final middle = (19.2 * s).ceilToDouble() + _rewardHeight(cs) + 2 * cs(6) + _barHeight(cs);
    final pill = _pillHeight(cs);
    return 2 * cs(5) + 2 + (middle > pill ? middle : pill);
  }

  /// [minHeight] plus one line of description: the board keeps cards at
  /// least this tall before it spends height on the strips below them.
  static double comfortableHeight(BuildContext context) {
    final cs = context.cs;
    return minHeight(context) + 13 * 1.35 * cs.s + cs(4);
  }

  static double _barHeight(CsLayout cs) => cs(4).clamp(3.0, 6.0);
  /// The reward line, from its real style: small text is larger in Hindi and
  /// Arabic, so a fixed number overflows the card there.
  static double _rewardHeight(CsLayout cs) {
    final style = cs.type.mono(10.5, em: 0.06, height: 1.2);
    return (style.fontSize! * 1.2).ceilToDouble();
  }

  static double _pillHeight(CsLayout cs) => cs(34).clamp(34.0, 44.0);

  @override
  State<DirectiveCard> createState() => _DirectiveCardState();
}

class _DirectiveCardState extends State<DirectiveCard> {
  /// False for the first frame when filling on mount, so the bar animates
  /// from empty to the real value.
  bool _filled = true;

  @override
  void initState() {
    super.initState();
    if (widget.fillOnMount) {
      _filled = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _filled = true);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.challenge;
    final status = DirectiveCardStatus.of(c);
    final claimed = status == DirectiveCardStatus.claimed;
    final claimable = status == DirectiveCardStatus.claimable;

    final card = LayoutBuilder(
      builder: (context, box) => _CardBody(
        challenge: c,
        status: status,
        height: box.maxHeight,
        width: box.maxWidth,
        barValue: _filled ? c.progressPercentage : 0,
        onFly: widget.onFly,
        onClaim: widget.onClaim,
        swapKey: widget.swapKey,
      ),
    );

    // The pop is the claim moment; the RewardToast brings the success
    // haptic, so none is added here.
    return CsPop(
      trigger: claimed,
      peak: 1.03,
      child: Semantics(
        container: true,
        button: claimable,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: claimable ? widget.onClaim : null,
          child: card,
        ),
      ),
    );
  }
}

class _CardBody extends StatelessWidget {
  const _CardBody({
    required this.challenge,
    required this.status,
    required this.height,
    required this.width,
    required this.barValue,
    required this.onFly,
    required this.onClaim,
    required this.swapKey,
  });

  final DailyChallenge challenge;
  final DirectiveCardStatus status;
  final double height;
  final double width;
  final double barValue;
  final VoidCallback? onFly;
  final VoidCallback? onClaim;
  final Widget? swapKey;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final t = cs.type;
    final s = cs.s;
    final c = challenge;
    final claimed = status == DirectiveCardStatus.claimed;
    final claimable = status == DirectiveCardStatus.claimable;
    final done = claimed || claimable;

    // ── Density, from the height this card was given ──────────────────────
    final h = height.isFinite ? height : cs(150);
    final roomy = h >= cs(130);
    final padV = roomy ? cs(18) : (h >= cs(110) ? cs(14) : cs(5));
    final padH = roomy ? cs(22) : cs(16);
    // A pixel spare: text lines round up to whole pixels.
    final inner = h - 2 * padV - 2;

    final barH = DirectiveCard._barHeight(cs);
    final pillH = DirectiveCard._pillHeight(cs);
    final titleSize = roomy ? 20.0 : 16.0;
    final titleH = (titleSize * 1.2 * s).ceilToDouble();
    final rewardH = DirectiveCard._rewardHeight(cs);
    // From the real style: a line that is a hair taller overflows the card.
    final descLineH = (t.body.fontSize! * (t.body.height ?? 1.35)).ceilToDouble();
    final gapS = cs(4);
    final gapM = cs(6);
    // Title row + reward + bar and their gaps (the minimum middle column).
    final base = titleH + gapM + rewardH + gapM + barH;
    final descLines = inner >= base + gapS + 2 * descLineH
        ? 2
        : (inner >= base + gapS + descLineH ? 1 : 0);

    // Number grows with the card (22 → 44 design px).
    final numberSize = (inner / s * 0.3).clamp(22.0, 44.0);
    final numberH = numberSize * s;
    // Stack the number over the action when both fit; side by side if not.
    final stacked = inner >= numberH + cs(8) + pillH;
    final iconSize = (inner * 0.5).clamp(cs(30), cs(60)).toDouble();

    // ── Colours by state ─────────────────────────────────────────────────
    final titleColor = claimed ? CsColors.ink45 : CsColors.ink;
    final Color numberColor = switch (status) {
      DirectiveCardStatus.claimed => CsColors.ink45,
      DirectiveCardStatus.claimable => CsColors.mint,
      DirectiveCardStatus.inProgress => CsColors.ink,
    };
    final Gradient barGradient;
    if (claimed) {
      barGradient = LinearGradient(colors: [
        CsColors.mint.withValues(alpha: .4),
        CsColors.mint.withValues(alpha: .4),
      ]);
    } else if (done) {
      barGradient = CsGradients.complete;
    } else if (c.progressPercentage >= 0.75) {
      // Nearly there: the one place the prism earns its keep.
      barGradient = CsGradients.prism;
    } else {
      barGradient = const LinearGradient(colors: [CsColors.ink70, CsColors.ink70]);
    }

    // ── Pieces ───────────────────────────────────────────────────────────
    final glyph = SizedBox.square(
      dimension: iconSize,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: claimed ? null : CsColors.raised,
          border: Border.all(
            color: claimable ? CsColors.mint.withValues(alpha: .5) : CsColors.hairline,
          ),
        ),
        child: Icon(
          claimed ? Symbols.check_rounded : directiveIcon(c),
          size: iconSize * 0.5,
          fill: 1,
          color: switch (status) {
            DirectiveCardStatus.claimed => CsColors.mint.withValues(alpha: .7),
            DirectiveCardStatus.claimable => CsColors.mint,
            DirectiveCardStatus.inProgress => CsColors.ink,
          },
        ),
      ),
    );

    final titleRow = Row(
      children: [
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              serverText(c.displayTitle),
              maxLines: 1,
              style: t.display(titleSize, weight: FontWeight.w700, em: -0.01, height: 1.2, color: titleColor),
            ),
          ),
        ),
        SizedBox(width: cs(8)),
        FittedBox(fit: BoxFit.scaleDown, child: CsChip(c.difficulty.displayName)),
      ],
    );

    final xpColor = claimed ? CsColors.ink45 : CsColors.violet;
    final coinColor = claimed ? CsColors.ink45 : CsColors.gold;
    final reward = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const CsCoinGlyph(size: 12),
        SizedBox(width: cs(5)),
        Text(
          '+{n} CR'.trf({'n': c.coinReward}),
          maxLines: 1,
          style: t.mono(10.5, weight: FontWeight.w600, em: 0.06, color: coinColor, height: 1.2),
        ),
        SizedBox(width: cs(10)),
        Text(
          '+{n} XP'.trf({'n': c.xpReward}),
          maxLines: 1,
          style: t.mono(10.5, weight: FontWeight.w600, em: 0.06, color: xpColor, height: 1.2),
        ),
      ],
    );

    final description = Text(
      serverText(c.displayDescription),
      maxLines: descLines == 0 ? 1 : descLines,
      overflow: TextOverflow.ellipsis,
      style: t.body.copyWith(color: claimed ? CsColors.ink30 : CsColors.ink60),
    );

    final middle = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // The difficulty tag must not make the row taller than the title.
        SizedBox(height: titleH, child: titleRow),
        if (descLines > 0) ...[
          SizedBox(height: gapS),
          // A fixed height: on a device a line can come out a pixel taller
          // than its style says (Hindi, Arabic), which overflowed the card.
          SizedBox(
            height: descLines * descLineH,
            child: descLines == 1
                ? FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: description)
                : OverflowBox(alignment: Alignment.topLeft, maxHeight: double.infinity, child: description),
          ),
        ],
        SizedBox(height: gapM),
        // A visible track so an untouched (0) directive still reads as a bar
        // to fill; the shared 12% track vanished on the raised card.
        CsProgressLine(
          value: barValue,
          // Without an explicit width the line's track collapses to the
          // filled fraction inside a start-aligned Column (so 0 = no bar).
          width: double.infinity,
          height: barH,
          gradient: barGradient,
          trackColor: CsColors.lineSubtle,
        ),
        SizedBox(height: gapM),
        SizedBox(
          height: rewardH,
          child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: reward),
        ),
      ],
    );

    final current = c.currentProgress.clamp(0, c.targetValue);
    final timed = c.type == ChallengeType.survival;
    final number = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerRight,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          CsOdometer(
            value: current,
            style: t.number(numberSize, em: -0.04, height: 1, color: numberColor),
            semanticsLabel: (timed ? '{n} of {total} s' : '{n} of {total}').trf({'n': current, 'total': c.targetValue}),
          ),
          Text(
            ' / ${timed ? '{n}s'.trf({'n': formatDirectiveCount(c.targetValue)}) : formatDirectiveCount(c.targetValue)}',
            maxLines: 1,
            style: t.number(numberSize * 0.5, height: 1, color: CsColors.ink45),
          ),
        ],
      ),
    );

    final Widget? action = switch (status) {
      DirectiveCardStatus.claimable => CsButton.primary(
          label: 'Claim',
          icon: Symbols.redeem_rounded,
          size: CsButtonSize.small,
          onPressed: onClaim,
        ),
      DirectiveCardStatus.claimed =>
        const CsChip('Claimed', kind: CsChipKind.mint, icon: Symbols.check_rounded),
      DirectiveCardStatus.inProgress => onFly == null
          ? null
          : FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ?swapKey,
                  CsButton.secondary(
                    label: 'Fly',
                    icon: Symbols.rocket_launch_rounded,
                    size: CsButtonSize.small,
                    onPressed: onFly,
                  ),
                ],
              ),
            ),
    };

    // A fixed share of the card (not the content's width) so the middle
    // columns, and so the progress lines, line up across the three cards.
    final trailingWidth = width.isFinite ? width * (stacked ? 0.3 : 0.44) : cs(200);
    final Widget trailing = SizedBox(
      width: trailingWidth,
      child: stacked
          ? Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                number,
                if (action != null) ...[SizedBox(height: cs(8)), action],
              ],
            )
          : Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Flexible(flex: 2, child: number),
                if (action != null) ...[SizedBox(width: cs(10)), Flexible(flex: 5, child: action)],
              ],
            ),
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        color: claimed ? null : CsColors.fill03,
        borderRadius: BorderRadius.circular(cs(CsRadius.tile)),
        border: Border.all(
          color: claimable ? CsColors.mint.withValues(alpha: .35) : CsColors.hairline,
        ),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: padH, vertical: padV),
        child: Row(
          children: [
            glyph,
            SizedBox(width: roomy ? cs(20) : cs(14)),
            Expanded(child: middle),
            SizedBox(width: roomy ? cs(24) : cs(16)),
            trailing,
          ],
        ),
      ),
    );
  }
}
