import 'package:material_ui/material_ui.dart';
import 'package:cosmo_strike_flutter_app/l10n/tr.dart';
import 'package:cosmo_strike_flutter_app/models/achievement.dart';
import 'package:cosmo_strike_flutter_app/services/achievement_service.dart';
import 'package:cosmo_strike_flutter_app/ui/cs.dart';
import 'package:cosmo_strike_flutter_app/widgets/ads/banner_ad_widget.dart';
import 'package:cosmo_strike_flutter_app/widgets/list_entrance.dart';

enum _AwardFilter { all, unlocked, locked }

class AchievementsScreen extends StatefulWidget {
  const AchievementsScreen({super.key});

  @override
  State<AchievementsScreen> createState() => _AchievementsScreenState();
}

class _AchievementsScreenState extends State<AchievementsScreen> {
  final AchievementService _achievementService = AchievementService();
  _AwardFilter _filter = _AwardFilter.all;

  /// Tiles stagger in on first open only.
  final _entrance = ListEntrance();

  /// Category filter; null = every category.
  CommendationCategory? _category;

  @override
  void initState() {
    super.initState();
    _achievementService.addListener(_onAchievementsChanged);
  }

  @override
  void dispose() {
    _achievementService.removeListener(_onAchievementsChanged);
    super.dispose();
  }

  void _onAchievementsChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  List<Achievement> get _visible {
    final byStatus = switch (_filter) {
      _AwardFilter.all => _achievementService.achievements,
      _AwardFilter.unlocked => _achievementService.getUnlockedAchievements(),
      _AwardFilter.locked => _achievementService.getLockedAchievements(),
    };
    final category = _category;
    if (category == null) return byStatus;
    return byStatus.where((a) => a.category == category).toList();
  }

  @override
  Widget build(BuildContext context) {
    final all = _achievementService.achievements;
    final unlocked = all.where((a) => a.isUnlocked).length;
    return CsScaffold(
      title: 'Commendations',
      washes: const [CsWash.goldTopRight],
      trailing: [CsMeta('{n} / {total} earned'.trf({'n': unlocked, 'total': all.length}))],
      body: CsSplit(
        // Inline banner in the summary column (no full-width banners).
        leftFooter: ColumnBannerAd(maxHeight: context.cs.isTablet ? 100 : 60),
        left: _buildSummary(context),
        right: _buildGridColumn(context),
      ),
    );
  }

  /// LEFT: completion ring + claimed/pending readout + points.
  /// Stat counts use the same logic as the dashboard's AchievementsGrid.
  Widget _buildSummary(BuildContext context) {
    final cs = context.cs;
    final t = cs.type;
    final all = _achievementService.achievements;
    final total = all.length;
    final unlocked = all.where((a) => a.isUnlocked).length;
    final claimed = all.where((a) => a.rewardClaimed).length;
    final pending = all.where((a) => !a.isUnlocked).length;
    final completion = _achievementService.completionPercentage;
    final pct = (completion * 100).round();
    final points = _achievementService.totalAchievementPoints;

    return CsFitColumn(
      alignment: Alignment.centerLeft,
      children: [
        CsRingProgress(
          value: completion,
          size: cs(cs.isTablet ? 150 : 128),
          stroke: 3,
          // Scale down to fit the ring so "28/72" never clips on phones.
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: cs(14)),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('$unlocked/$total', maxLines: 1, style: t.number(28, em: -0.03, height: 1)),
                SizedBox(height: cs(4)),
                Text('EARNED'.tr, style: t.micro),
              ]),
            ),
          ),
        ),
        SizedBox(height: cs(22)),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const CsEmblem(CsEmblemKind.trophy, size: 44),
            SizedBox(width: cs(14)),
            Text('Commendations'.tr, maxLines: 1, style: t.display(36, em: -0.04, height: 1)),
          ]),
        ),
        SizedBox(height: cs(10)),
        Text('{n}% COMPLETE'.trf({'n': pct}), style: t.mono(11, color: CsColors.ink)),
        SizedBox(height: cs(6)),
        Text('{n} CLAIMED · {pending} OUTSTANDING'.trf({'n': claimed, 'pending': pending}), style: t.label),
        SizedBox(height: cs(6)),
        Text('{n} PTS'.trf({'n': points}), style: t.mono(11, color: CsColors.gold)),
      ],
    );
  }

  Widget _buildGridColumn(BuildContext context) {
    final cs = context.cs;
    final all = _achievementService.achievements;
    final unlocked = all.where((a) => a.isUnlocked).length;
    final locked = all.where((a) => !a.isUnlocked).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Status + category filters share one row; it scrolls sideways on
        // narrow phones instead of shrinking the chips. The right edge fades
        // out so a clipped segment reads as "scroll for more", and trailing
        // padding lets the last segment clear the fade once scrolled.
        ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (rect) => const LinearGradient(
            colors: [Colors.white, Colors.white, Colors.transparent],
            stops: [0, 0.9, 1],
          ).createShader(rect),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.only(right: cs(40)),
            child: Row(children: [
              CsSegmented<_AwardFilter>(
                segments: {
                  _AwardFilter.all: 'All {n}'.trf({'n': all.length}),
                  _AwardFilter.unlocked: 'Earned {n}'.trf({'n': unlocked}),
                  _AwardFilter.locked: 'Locked {n}'.trf({'n': locked}),
                },
                selected: _filter,
                onChanged: (f) => setState(() => _filter = f),
              ),
              SizedBox(width: cs(10)),
              CsSegmented<CommendationCategory?>(
                segments: {
                  null: 'Every type',
                  for (final c in CommendationCategory.values) c: c.label,
                },
                selected: _category,
                onChanged: (c) => setState(() => _category = c),
              ),
            ]),
          ),
        ),
        SizedBox(height: cs(14)),
        Expanded(
          child: AnimatedSwitcher(
            duration: CsMotion.base,
            switchInCurve: CsMotion.standard,
            child: KeyedSubtree(
              key: ValueKey((_filter, _category)),
              child: _buildGrid(context, _visible),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildGrid(BuildContext context, List<Achievement> achievements) {
    final cs = context.cs;
    if (achievements.isEmpty) {
      return const CsEmptyState(
        icon: Symbols.workspace_premium_rounded,
        title: 'Nothing on record here',
        compact: true,
      );
    }
    final columns = cs.isTablet ? 3 : (cs.size.width < 700 ? 2 : 3);
    return CsScrollHint(child: GridView.builder(
      padding: EdgeInsets.only(bottom: cs(12)),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        mainAxisSpacing: cs(10),
        crossAxisSpacing: cs(10),
        mainAxisExtent: cs(168),
      ),
      itemCount: achievements.length,
      itemBuilder: (context, i) => _entrance.wrap(
        i,
        _AwardTile(
          achievement: achievements[i],
          onTap: () => _showDetail(achievements[i]),
        ),
      ),
    ));
  }

  void _showDetail(Achievement a) {
    final progress = a.progressPercentage;
    showCsDialog<void>(
      context,
      builder: (ctx) {
        final cs = ctx.cs;
        final t = cs.type;
        return CsDialog(
          icon: a.icon,
          iconColor: a.isUnlocked ? CsColors.gold : CsColors.ink45,
          eyebrow: '${a.category.label.tr} · ${a.rarityName.tr} · ${'{n} pts'.trf({'n': a.points})}',
          title: a.title,
          message: a.description,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!a.isUnlocked) ...[
                CsProgressLine(value: progress),
                SizedBox(height: cs(8)),
                Text('${a.currentProgress} / ${a.targetValue}', style: t.label),
                SizedBox(height: cs(14)),
              ],
              Row(children: [
                Text('+{n} XP'.trf({'n': a.xpReward}), style: t.mono(12, color: CsColors.xp)),
                SizedBox(width: cs(16)),
                CsCoins('+${a.coinReward}', size: 12, suffix: ' ${'CR'.tr}'),
              ]),
              if (a.isUnlocked) ...[
                SizedBox(height: cs(14)),
                Text(
                  [
                    if (a.unlockedAt != null) 'EARNED {time}'.trf({'time': _formatDate(a.unlockedAt!).caps}) else 'EARNED'.tr,
                    (a.rewardClaimed ? 'REWARD CLAIMED' : 'REWARD PENDING').tr,
                  ].join(' · '),
                  style: t.mono(11, color: a.rewardClaimed ? CsColors.mint : CsColors.gold),
                ),
              ],
            ],
          ),
          actions: [CsButton.secondary(label: 'Close', onPressed: () => Navigator.of(ctx).pop())],
        );
      },
    );
  }
}

/// One commendation in the grid. done = unlocked & claimed, current (prism) =
/// unlocked with reward still pending, future = in progress, locked = 0%.
class _AwardTile extends StatelessWidget {
  const _AwardTile({required this.achievement, required this.onTap});
  final Achievement achievement;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final a = achievement;
    final cs = context.cs;
    final t = cs.type;
    final progress = a.progressPercentage;
    final state = a.isUnlocked
        ? (a.rewardClaimed ? CsTileState.done : CsTileState.current)
        : (progress > 0 ? CsTileState.future : CsTileState.locked);
    final locked = state == CsTileState.locked;

    // Locked tiles stay legible (~60% white text) and read as locked via
    // the lock glyph, dim icon and empty progress line — not a 40% fade.
    final titleColor = locked ? CsColors.ink60 : CsColors.ink;

    final Widget status;
    if (a.isUnlocked) {
      status = Text(
        (a.rewardClaimed ? 'CLAIMED' : 'REWARD PENDING').tr,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: t.mono(9, color: a.rewardClaimed ? CsColors.mint : CsColors.gold),
      );
    } else {
      status = Row(children: [
        if (locked) ...[
          Icon(Symbols.lock_rounded, size: cs(11), color: CsColors.ink60),
          SizedBox(width: cs(6)),
        ],
        Expanded(child: CsProgressLine(value: progress)),
        SizedBox(width: cs(8)),
        Text(
          '${a.currentProgress}/${a.targetValue}',
          maxLines: 1,
          style: t.mono(9, color: CsColors.ink60),
        ),
      ]);
    }

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          CsEmblem(CsEmblemKind.values[a.category.index % 3], size: 30, muted: !a.isUnlocked),
          const Spacer(),
          Flexible(
            flex: 4,
            child: Text(
              a.rarityName.tr.caps,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
              style: t.mono(9, color: locked ? CsColors.ink60 : CsColors.ink45),
            ),
          ),
        ]),
        SizedBox(height: cs(8)),
        Expanded(
          child: _WordSafeTitle(
            a.title.tr,
            style: t.display(15, weight: FontWeight.w700, em: 0, height: 1.15, color: titleColor),
          ),
        ),
        // How to earn it, right on the card (the dialog has the full text).
        Text(
          a.description.tr,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: t.display(11, weight: FontWeight.w400, em: 0, height: 1.3, color: CsColors.ink60),
        ),
        SizedBox(height: cs(8)),
        status,
        SizedBox(height: cs(8)),
        Row(children: [
          Text('+{n} XP'.trf({'n': a.xpReward}), maxLines: 1, style: t.mono(9, color: CsColors.xp)),
          SizedBox(width: cs(10)),
          Flexible(child: CsCoins('+${a.coinReward}', size: 9)),
        ]),
      ],
    );

    return CsTile(
      state: state,
      onTap: onTap,
      padding: EdgeInsets.all(cs(12)),
      child: content,
    );
  }
}

String _formatDate(DateTime date) {
  final now = DateTime.now();
  final difference = now.difference(date);

  if (difference.inDays > 0) {
    return '{n}d ago'.trf({'n': difference.inDays});
  } else if (difference.inHours > 0) {
    return '{n}h ago'.trf({'n': difference.inHours});
  } else if (difference.inMinutes > 0) {
    return '{n}m ago'.trf({'n': difference.inMinutes});
  } else {
    return 'just now'.tr;
  }
}

/// Two-line tile title that never breaks inside a word: when the longest
/// word ("Dreadnought") is wider than the tile, the font shrinks until it
/// fits on a line.
class _WordSafeTitle extends StatelessWidget {
  const _WordSafeTitle(this.text, {required this.style});
  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final scaler = MediaQuery.textScalerOf(context);
      var widest = 0.0;
      for (final word in text.split(' ')) {
        final tp = TextPainter(
          text: TextSpan(text: word, style: style),
          textDirection: TextDirection.ltr,
          textScaler: scaler,
          maxLines: 1,
        )..layout();
        if (tp.width > widest) widest = tp.width;
      }
      final fit = widest > box.maxWidth && widest > 0 ? box.maxWidth / widest : 1.0;
      return Text(
        text,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: style.copyWith(fontSize: (style.fontSize ?? 15) * fit * 0.98),
      );
    });
  }
}
