import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';

import '../data/database/app_database.dart';
import '../l10n/tr.dart';
import '../models/premium_power_up.dart';
import '../presentation/bloc/power_up/power_up_cubit.dart';
import '../router/routes.dart';
import '../services/ads/ad_service.dart';
import '../services/audio_service.dart';
import '../services/first_run_service.dart';
import '../services/level_pack_service.dart';
import '../ui/cs.dart';
import '../utils/campaign_catalog.dart';
import '../utils/title_case.dart';
import '../widgets/ads/rewarded_offer.dart';
import '../widgets/arm_gear_sheet.dart';

/// Campaign level select (Prism Noir, mock 06).
///
/// Top bar: CAMPAIGN · acts (once there is more than one) · ★ stars / total ·
/// CLEARED n / total. An act is four sectors (12 levels); one shows at a time.
/// Upper-left: the act's four sectors (biomes) as big Syne type — the selected one
/// at full ink, the others fading by distance (30% / 15%). Tapping a sector
/// selects its furthest playable level. Upper-right: planet, selected level
/// name + stars + mono meta (best, time, par) and the white CONTINUE pill.
/// Bottom: the act's 12 level tiles in one row, grouped by sector — done = bordered
/// tile with gold stars, next = prism ring + "NEXT →", locked = lock at 25%.
///
/// Data: a single Drift watch on StageProgressDao — offline-first, always
/// live (a finished run updates the tiles the moment it persists).
class LevelSelectScreen extends StatefulWidget {
  const LevelSelectScreen({super.key});

  @override
  State<LevelSelectScreen> createState() => _LevelSelectScreenState();
}

class _LevelSelectScreenState extends State<LevelSelectScreen> {
  int? _selected;
  bool _autoSelected = false;

  late final Stream<List<StageProgressRow>> _stream = GetIt.I<AppDatabase>()
      .stageProgressDao
      .watchAll();

  @override
  void initState() {
    super.initState();
    // A new area may land while this screen is open.
    CampaignCatalog.revision.addListener(_onNewLevels);
    unawaited(GetIt.I<LevelPackService>().sync());
  }

  @override
  void dispose() {
    CampaignCatalog.revision.removeListener(_onNewLevels);
    super.dispose();
  }

  void _onNewLevels() {
    if (mounted) setState(() {});
  }

  void _launch(int level) {
    AudioService().playSound('button_click');
    context.push(AppRoutes.playLoading, extra: level);
  }

  static bool _isUnlocked(Map<int, StageProgressRow> byStage, int level) =>
      byStage[level]?.unlocked ?? (level == 1);

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<StageProgressRow>>(
      stream: _stream,
      builder: (context, snapshot) {
        final rows = snapshot.data ?? const <StageProgressRow>[];
        final byStage = {
          for (final r in rows)
            // Restored progress can be ahead of the levels on this device.
            if (r.stageId <= CampaignCatalog.totalLevels) r.stageId: r,
        };

        // Furthest unlocked level — the default selection, so the CTA is
        // "continue" out of the box.
        var furthest = 1;
        for (final r in byStage.values) {
          if (r.unlocked && r.stageId > furthest) furthest = r.stageId;
        }
        if (!_autoSelected && rows.isNotEmpty) {
          _autoSelected = true;
          _selected = furthest;
        }
        final selected = (_selected ?? 1).clamp(1, CampaignCatalog.totalLevels);
        final selectedBiome = (selected - 1) ~/ CampaignCatalog.levelsPerBiome;
        final act = selectedBiome ~/ _sectorsPerAct;
        final acts =
            (CampaignCatalog.biomeIds.length / _sectorsPerAct).ceil();

        final clearedCount = byStage.values.where((r) => r.cleared).length;
        final totalStars = byStage.values.fold<int>(
            0, (sum, r) => sum + r.stars);

        final selRow = byStage[selected];
        final selUnlocked = _isUnlocked(byStage, selected);
        final selCleared = selRow?.cleared ?? false;
        final launchLabel = !selUnlocked
            ? 'Locked'
            : (selected == furthest && !selCleared ? 'Continue' : 'Launch');

        void selectBiome(int b) {
          // Show the sector's furthest playable level (or its first level
          // when the whole sector is still locked → "clear N to unlock").
          final first = b * CampaignCatalog.levelsPerBiome + 1;
          var pick = first;
          for (var l = first; l < first + CampaignCatalog.levelsPerBiome; l++) {
            if (_isUnlocked(byStage, l)) pick = l;
          }
          AudioService().playSound('button_click');
          setState(() => _selected = pick);
        }

        void onLevelTap(int level) {
          // Tap-to-play: an unlocked tile launches straight into that level.
          // A locked tile just selects, so the side panel shows the
          // "clear N to unlock" hint.
          if (_isUnlocked(byStage, level)) {
            _launch(level);
          } else {
            setState(() => _selected = level);
          }
        }

        final cs = context.cs;
        return CsScaffold(
          title: 'Campaign',
          washes: const [CsWash.violetTopRight],
          trailing: [
            if (acts > 1)
              _ActTabs(
                count: acts,
                selected: act,
                onSelect: (a) => selectBiome(a * _sectorsPerAct),
              ),
            CsMeta(
              '${_pad(totalStars)} / ${CampaignCatalog.totalStars}',
              icon: Symbols.star_rounded,
            ),
            CsMeta(
              'Cleared {done} / {total}'.trf({
                'done': _pad(clearedCount),
                'total': _pad(CampaignCatalog.totalLevels),
              }),
            ),
          ],
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _SectorList(
                        act: act,
                        selectedBiome: selectedBiome,
                        byStage: byStage,
                        onSelect: selectBiome,
                      ),
                    ),
                    SizedBox(width: cs(24)),
                    SizedBox(
                      width: cs(cs.isTablet ? 300 : 260),
                      child: _LevelPanel(
                        level: selected,
                        row: selRow,
                        unlocked: selUnlocked,
                        cta: Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            // Not in the first runs: nothing to decide yet.
                            if (selUnlocked && FirstRunService.instance.hasCompletedOnboarding) ...[
                              const _GearSlot(),
                              SizedBox(width: cs(10)),
                            ],
                            Flexible(
                              child: CsButton.primary(
                                label: launchLabel,
                                trailingIcon: selUnlocked
                                    ? Symbols.arrow_forward_rounded
                                    : Symbols.lock_rounded,
                                onPressed: selUnlocked
                                    ? () => _launch(selected)
                                    : null,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: cs(14)),
              _LevelRow(
                act: act,
                byStage: byStage,
                selected: selected,
                furthest: furthest,
                selectedBiome: selectedBiome,
                onTap: onLevelTap,
                onLongPress: (l) => setState(() => _selected = l),
              ),
            ],
          ),
        );
      },
    );
  }
}

const int _sectorsPerAct = 4;

/// The sectors of [act] that are on this device.
Iterable<int> _sectorsOf(int act) sync* {
  final total = CampaignCatalog.biomeIds.length;
  for (var b = act * _sectorsPerAct; b < (act + 1) * _sectorsPerAct; b++) {
    if (b < total) yield b;
  }
}

const List<String> _roman = ['I', 'II', 'III', 'IV', 'V', 'VI', 'VII', 'VIII'];

/// ACT I · II · III in the top bar.
class _ActTabs extends StatelessWidget {
  const _ActTabs({
    required this.count,
    required this.selected,
    required this.onSelect,
  });

  final int count;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('ACT'.tr, style: cs.type.mono(11, color: CsColors.ink45)),
        for (var a = 0; a < count; a++)
          CsPressable(
            onTap: () => onSelect(a),
            semanticLabel: 'Act {n}'.trf({'n': a + 1}),
            child: Padding(
              // Generous target around a small label.
              padding: EdgeInsets.symmetric(
                  horizontal: cs(10), vertical: cs(5)),
              child: Text(
                a < _roman.length ? _roman[a] : '${a + 1}',
                style: cs.type.mono(
                  13,
                  color: a == selected ? CsColors.ink : CsColors.ink30,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

String _pad(int n) => n.toString().padLeft(2, '0');


String _time(int seconds) =>
    '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

String _thousands(int n) {
  final s = n.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}

/// The act's four sectors as a phone menu: one key each, the open one solid.
class _SectorList extends StatelessWidget {
  const _SectorList({
    required this.act,
    required this.selectedBiome,
    required this.byStage,
    required this.onSelect,
  });

  final int act;
  final int selectedBiome;
  final Map<int, StageProgressRow> byStage;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return LayoutBuilder(builder: (context, box) {
      final gap = cs(8);
      final height = ((box.maxHeight - gap * (_sectorsPerAct - 1)) / _sectorsPerAct)
          .clamp(24.0, cs(60));
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, b) in _sectorsOf(act).indexed) ...[
            if (i > 0) SizedBox(height: gap),
            _row(context, b, height),
          ],
        ],
      );
    });
  }

  Widget _row(BuildContext context, int b, double height) {
    final cs = context.cs;
    const per = CampaignCatalog.levelsPerBiome;
    var stars = 0;
    for (var l = b * per + 1; l <= (b + 1) * per; l++) {
      stars += byStage[l]?.stars ?? 0;
    }
    final open = b == selectedBiome;
    final fg = open ? CsColors.onLight : CsColors.ink;
    final name = titleCaseName(CampaignCatalog.biomeName(CampaignCatalog.biomeIds[b])).tr;
    return CsPressable(
      onTap: () => onSelect(b),
      semanticLabel: name.caps,
      child: Container(
        height: height,
        padding: EdgeInsets.symmetric(horizontal: cs(16)),
        decoration: ShapeDecoration(
          color: open ? CsColors.ink : CsColors.raised,
          shape: CsBox(
              side: BorderSide(color: open ? CsColors.ink : CsColors.lineSubtle, width: 1.3)),
        ),
        child: Row(children: [
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                name,
                maxLines: 1,
                style: cs.type.display(18, weight: FontWeight.w700, em: 0, height: 1.1, color: fg),
              ),
            ),
          ),
          SizedBox(width: cs(12)),
          Text('$stars / ${per * 3}',
              style: cs.type.mono(13, weight: FontWeight.w700, em: 0, color: fg)),
        ]),
      ),
    );
  }
}

/// Right column: planet, selected level name/stars/meta (scales down, never
/// scrolls) and the primary pill kept at full size beneath it.
class _LevelPanel extends StatelessWidget {
  const _LevelPanel({
    required this.level,
    required this.row,
    required this.unlocked,
    required this.cta,
  });

  final int level;
  final StageProgressRow? row;
  final bool unlocked;
  final Widget cta;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final t = cs.type;
    final stars = row?.stars ?? 0;
    final best = row?.bestScore ?? 0;
    final bestTime = row?.bestTimeSeconds ?? 0;
    final meta = t.mono(11, color: CsColors.ink55);

    final metaLine = [
      'LEVEL {level}'.trf({'level': _pad(level)}),
      if (unlocked) 'BEST {score}'.trf({'score': best > 0 ? _thousands(best) : '—'}),
      if (unlocked) 'TIME {time}'.trf({'time': bestTime > 0 ? _time(bestTime) : '—'}),
    ].join(' · ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) {
              // The planet takes whatever height the text doesn't need, so on
              // short phones the level details stay full size instead of the
              // whole column being scaled down to fit a fixed-size planet.
              final planet = (box.maxHeight - cs(118)).clamp(
                0.0,
                cs(cs.isTablet ? 132 : 100),
              );
              return CsFitColumn(
                alignment: Alignment.centerRight,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (planet >= cs(36)) ...[
                    CsPlanet(size: planet, dim: !unlocked),
                    SizedBox(height: cs(14)),
                  ],
                  // Selecting another level / sector cross-fades the details
                  // with a short slide instead of an instant swap.
                  _DetailSwitcher(
                    level: level,
                    child: Column(
                    key: ValueKey(level),
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                  // Scale down rather than ellipsize: long names ("Shattered
                  // Light") don't fit the narrow phone column at full size.
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      titleCaseName(CampaignCatalog.levelNameFor(level)).tr,
                      maxLines: 1,
                      textAlign: TextAlign.right,
                      style: t.display(
                        22,
                        em: -0.02,
                        height: 1.1,
                        color: unlocked ? CsColors.ink : CsColors.ink45,
                      ),
                    ),
                  ),
                  SizedBox(height: cs(8)),
                  CsStars(stars, size: 14),
                  SizedBox(height: cs(10)),
                  Text(
                    metaLine,
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: meta,
                  ),
                  SizedBox(height: cs(6)),
                  if (unlocked) ...[
                    Text(
                      'PAR {time} · {score} PTS'.trf({
                        'time': _time(CampaignCatalog.parTimeSeconds(level)),
                        'score': _thousands(CampaignCatalog.parScore(level)),
                      }),
                      textAlign: TextAlign.right,
                      maxLines: 1,
                      style: t.mono(10, color: CsColors.ink30),
                    ),
                    if (row?.clearedNoHit ?? false) ...[
                      SizedBox(height: cs(6)),
                      Text(
                        'NO-HIT CLEAR'.tr,
                        style: t.mono(10, color: CsColors.mint),
                      ),
                    ],
                  ] else
                    Text(
                      'CLEAR LEVEL {level} TO UNLOCK'.trf({'level': _pad(level - 1)}),
                      textAlign: TextAlign.right,
                      maxLines: 1,
                      style: t.mono(10, color: CsColors.pink),
                    ),
                    ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        SizedBox(height: cs(12)),
        cta,
      ],
    );
  }
}

/// The gear slot beside Launch: what is armed, or a free piece for an ad when
/// nothing is. Same size in every state. Opens the equipment screen.
class _GearSlot extends StatelessWidget {
  const _GearSlot();

  @override
  Widget build(BuildContext context) => RewardedOffer(
        capKey: AdService.capFreeGear,
        always: true,
        builder: (context, ready, _) => BlocBuilder<PowerUpCubit, PowerUpState>(
          builder: (context, state) {
            final cs = context.cs;
            final armed = PremiumPowerUpType.fromKey(state.armed);
            final free = armed == null && ready;
            final label = free ? 'Free gear'.tr : 'Gear'.tr;
            return CsPressable(
              onTap: () => showArmGear(context, freePick: free),
              haptic: CsHaptic.light,
              semanticLabel: armed != null
                  ? 'Tactical Gear, {name} armed'.trf({'name': armed.displayName.tr})
                  : (free ? 'Watch an ad: free gear'.tr : 'Tactical Gear'.tr),
              child: Container(
                width: cs(84),
                height: cs(48).clamp(44.0, 64.0),
                padding: EdgeInsets.symmetric(horizontal: cs(6), vertical: cs(4)),
                decoration: const ShapeDecoration(
                  color: CsColors.raised,
                  shape: CsBox(side: BorderSide(color: CsColors.lineSubtle, width: 1.3)),
                ),
                child: ExcludeSemantics(
                  child: armed != null
                      ? FittedBox(child: CsPixelArt(armed.pixelArt, dot: 3))
                      : Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Icon(free ? Symbols.play_circle_rounded : Symbols.add_box_rounded,
                              size: cs(18), color: CsColors.ink),
                          SizedBox(height: cs(2)),
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(label.caps,
                                  maxLines: 1,
                                  style: cs.type.mono(10,
                                      em: .04, height: 1, weight: FontWeight.w700, color: CsColors.ink)),
                            ),
                          ),
                        ]),
                ),
              ),
            );
          },
        ),
      );
}

/// The act's 12 levels in one row, grouped by sector (wider gap between sectors;
/// the selected sector's group carries a brighter top rule).
class _LevelRow extends StatelessWidget {
  const _LevelRow({
    required this.act,
    required this.byStage,
    required this.selected,
    required this.furthest,
    required this.selectedBiome,
    required this.onTap,
    required this.onLongPress,
  });

  final int act;
  final Map<int, StageProgressRow> byStage;
  final int selected;
  final int furthest;
  final int selectedBiome;
  final ValueChanged<int> onTap;
  final ValueChanged<int> onLongPress;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final tileH = cs(cs.isTablet ? 100 : 84).clamp(56.0, 140.0);
    final gap = cs(8);
    final groupGap = cs(18);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var slot = 0; slot < _sectorsPerAct; slot++) ...[
          if (slot > 0) SizedBox(width: groupGap),
          Expanded(
            child: _sector(context, act * _sectorsPerAct + slot, tileH, gap),
          ),
        ],
      ],
    );
  }

  /// One sector's rule and three tiles; empty when its pack isn't here yet.
  Widget _sector(BuildContext context, int b, double tileH, double gap) {
    final cs = context.cs;
    const per = CampaignCatalog.levelsPerBiome;
    if (b >= CampaignCatalog.biomeIds.length) return const SizedBox.shrink();
    return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AnimatedContainer(
                  duration: CsMotion.base,
                  curve: CsMotion.standard,
                  height: b == selectedBiome ? 2 : 1,
                  color: b == selectedBiome
                      ? CsColors.ink60
                      : CsColors.hairline,
                ),
                SizedBox(height: cs(12)),
                SizedBox(
                  height: tileH,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < per; i++) ...[
                        if (i > 0) SizedBox(width: gap),
                        Expanded(
                          // Tiles stagger in once, when the screen opens.
                          child: CsFadeUp(
                            index: (b % _sectorsPerAct) * per + i,
                            child: _LevelTile(
                              level: b * per + i + 1,
                              row: byStage[b * per + i + 1],
                              isSelected: b * per + i + 1 == selected,
                              isNext: b * per + i + 1 == furthest,
                              onTap: () => onTap(b * per + i + 1),
                              onLongPress: () => onLongPress(b * per + i + 1),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
    );
  }
}

class _LevelTile extends StatelessWidget {
  const _LevelTile({
    required this.level,
    required this.row,
    required this.isSelected,
    required this.isNext,
    required this.onTap,
    required this.onLongPress,
  });

  final int level;
  final StageProgressRow? row;
  final bool isSelected;
  final bool isNext;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final t = cs.type;
    final unlocked = row?.unlocked ?? (level == 1);
    final cleared = row?.cleared ?? false;
    final stars = row?.stars ?? 0;
    final current = isNext && unlocked && !cleared;

    final state = current
        ? CsTileState.solid
        : isSelected
        ? CsTileState.selected
        : !unlocked
        ? CsTileState.locked
        : cleared
        ? CsTileState.done
        : CsTileState.future;

    final numColor = current
        ? CsColors.onLight
        : !unlocked
            ? CsColors.ink25
            : CsColors.ink;

    final Widget foot;
    if (!unlocked) {
      foot = Icon(Symbols.lock_rounded, size: cs(16), color: CsColors.ink25);
    } else if (current) {
      foot = Text(
        'NEXT'.tr,
        maxLines: 1,
        style: t.display(11, weight: FontWeight.w700, em: 0.08, height: 1, color: CsColors.onLight),
      );
    } else if (cleared) {
      foot = CsStars(stars, size: 12);
    } else {
      foot = Icon(
        Symbols.play_arrow_rounded,
        size: cs(16),
        color: CsColors.ink45,
      );
    }

    final reduce = CsReduceMotion.of(context);
    final tile = CsPressable(
      onTap: onTap,
      onLongPress: onLongPress,
      semanticLabel: (unlocked ? 'Level {level}' : 'Level {level}, locked').trf({'level': level}),
      child: CsTile(
        state: state,
        padding: EdgeInsets.all(cs(9)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              _pad(level),
              maxLines: 1,
              style: t.mono(17, weight: FontWeight.w700, em: 0, color: numColor),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.bottomLeft,
              // Cross-fade the foot when the tile's state changes (cleared,
              // unlocked, becomes NEXT).
              child: AnimatedSwitcher(
                duration: reduce ? CsMotion.instant : CsMotion.base,
                switchInCurve: CsMotion.easeOutSoft,
                switchOutCurve: CsMotion.exit,
                child: KeyedSubtree(key: ValueKey((unlocked, current, cleared, stars)), child: foot),
              ),
            ),
          ],
        ),
      ),
    );
    // The selected tile lifts a touch on a soft spring.
    return AnimatedScale(
      scale: isSelected && !current ? 1.04 : 1,
      duration: reduce ? Duration.zero : CsMotion.release,
      curve: CsMotion.springSoft,
      child: tile,
    );
  }
}

/// Right-panel level details: when [level] changes the old details fade out
/// and the new ones fade in while sliding a few px in from the side of
/// travel. Reduce motion: a plain 120 ms cross-fade.
class _DetailSwitcher extends StatefulWidget {
  const _DetailSwitcher({required this.level, required this.child});
  final int level;
  final Widget child;

  @override
  State<_DetailSwitcher> createState() => _DetailSwitcherState();
}

class _DetailSwitcherState extends State<_DetailSwitcher> {
  /// +1 when moving to a later level (slide in from the right), -1 earlier.
  double _dir = 1;

  @override
  void didUpdateWidget(_DetailSwitcher old) {
    super.didUpdateWidget(old);
    if (old.level != widget.level) _dir = widget.level > old.level ? 1 : -1;
  }

  @override
  Widget build(BuildContext context) {
    final reduce = CsReduceMotion.of(context);
    final dir = _dir;
    return AnimatedSwitcher(
      duration: reduce ? CsMotion.instant : CsMotion.slow,
      reverseDuration: reduce ? CsMotion.instant : CsMotion.quick,
      switchInCurve: reduce ? Curves.linear : CsMotion.easeOutSoft,
      switchOutCurve: reduce ? Curves.linear : CsMotion.exit,
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.centerRight,
        children: [...previous, ?current],
      ),
      transitionBuilder: (child, animation) {
        final fade = FadeTransition(opacity: animation, child: child);
        if (reduce) return fade;
        // The incoming child slides in along the travel direction; the
        // outgoing one (animation reversing) slides back the same way.
        final incoming = child.key == ValueKey(widget.level);
        final from = Offset((incoming ? 0.08 : -0.08) * dir, 0);
        return SlideTransition(
          position: Tween(begin: from, end: Offset.zero)
              .animate(CurvedAnimation(parent: animation, curve: CsMotion.travel)),
          child: fade,
        );
      },
      child: widget.child,
    );
  }
}
