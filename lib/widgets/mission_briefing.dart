import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../game/game_assets.dart';
import '../game/levels/level_catalog.dart';
import '../game/levels/level_def.dart';
import '../game/levels/level_script.dart';
import '../l10n/tr.dart';
import '../utils/constants.dart';
import '../ui/cs.dart';
import '../utils/campaign_catalog.dart';
import '../utils/title_case.dart';

/// What waits in one level, read from the level's own script so the briefing
/// can never promise something that isn't there.
class MissionIntel {
  MissionIntel._(this.boss, this.enemies);

  factory MissionIntel.of(int level) {
    final def = LevelCatalog.byIndex(level);
    final types = <EnemyType>{};
    for (final e in def.script.events) {
      if (e is! FormationEvent) continue;
      types.add(e.spec.type);
      final second = e.spec.secondaryType;
      if (second != null) types.add(second);
    }
    return MissionIntel._(def.boss, types.toList());
  }

  final BossDef boss;

  /// In the order the player meets them.
  final List<EnemyType> enemies;

  /// Bundled boss picture; null when the art came with a level pack.
  String? get bossArt =>
      GameAssets.all.contains(boss.asset) ? '${GameAssets.prefix}${boss.asset}' : null;
}

/// The page between Launch and the flight: where you're going, what you're
/// hunting, who is in the way and your record there.
class MissionBriefing extends StatelessWidget {
  const MissionBriefing({
    super.key,
    required this.level,
    required this.mode,
    required this.controlsLabel,
    required this.bestScore,
    required this.stars,
    required this.bottom,
    this.daily = false,
    this.cupMode = false,
  });

  final int level;
  final GameMode mode;
  final String controlsLabel;

  /// This level's best and stars, 0 when never cleared.
  final int bestScore, stars;
  final bool daily, cupMode;

  /// The loading bar.
  final Widget bottom;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final intel = MissionIntel.of(level);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: 5, child: _Entrance(child: _mission(context))),
              SizedBox(width: cs(20)),
              const VerticalDivider(width: 1.5, thickness: 1.5, color: CsColors.lineSubtle),
              SizedBox(width: cs(20)),
              Expanded(flex: 4, child: _Entrance(delay: .25, child: _target(context, intel))),
            ],
          ),
        ),
        SizedBox(height: cs(10)),
        bottom,
      ],
    );
  }

  Widget _mission(BuildContext context) {
    final cs = context.cs;
    final t = cs.type;
    final par = CampaignCatalog.parTimeSeconds(level);
    return CsFitColumn(
      alignment: Alignment.centerLeft,
      children: [
        Text(
          daily ? 'SAME SKY FOR EVERY PILOT TODAY'.tr : (cupMode ? 'CUP RUN'.tr : 'YOUR MISSION'.tr),
          maxLines: 1,
          style: t.mono(11, em: .16, color: CsColors.ink55),
        ),
        SizedBox(height: cs(8)),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            titleCaseName(CampaignCatalog.levelNameFor(level)).tr,
            maxLines: 1,
            style: t.display(44, em: -.03, height: 1.05),
          ),
        ),
        SizedBox(height: cs(14)),
        Row(children: [
          CsIconDisc(CsIcons.mode(mode), size: 36),
          SizedBox(width: cs(12)),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('{mode} / {controls} controls'.trf({'mode': mode.name.tr, 'controls': controlsLabel.tr}),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: t.rowTitle),
              SizedBox(height: cs(3)),
              Text(mode.description.tr, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.body),
            ]),
          ),
        ]),
        SizedBox(height: cs(18)),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _stat(context, 'Your best', Text(bestScore == 0 ? '--' : _thousands(bestScore), style: t.mono(20, em: 0, color: CsColors.ink))),
          _stat(context, 'Par time', Text('${par ~/ 60}:${(par % 60).toString().padLeft(2, '0')}', style: t.mono(20, em: 0, color: CsColors.ink))),
          _stat(
            context,
            'Stars',
            SizedBox(height: cs(24), child: Align(alignment: Alignment.centerLeft, child: CsStars(stars, size: 16))),
          ),
        ]),
      ],
    );
  }

  Widget _stat(BuildContext context, String label, Widget value) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CsLabel(label),
          SizedBox(height: context.cs(4)),
          value,
        ]),
      );

  Widget _target(BuildContext context, MissionIntel intel) {
    final cs = context.cs;
    final t = cs.type;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: _TargetFrame(
            child: Column(children: [
              Expanded(
                child: Padding(
                  padding: EdgeInsets.all(cs(6)),
                  child: LayoutBuilder(builder: (_, c) {
                    final art = intel.bossArt;
                    if (art == null) return Center(child: CsPlanet(size: c.biggest.shortestSide));
                    return Center(
                      child: SizedBox(
                        width: math.min(c.maxWidth, cs(230)),
                        height: c.maxHeight,
                        child: FittedBox(child: CsPixelArt(art, dot: 4)),
                      ),
                    );
                  }),
                ),
              ),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                const CsLabel('Target'),
                SizedBox(width: cs(10)),
                Flexible(
                  child: Text(intel.boss.name.tr,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: t.rowTitle),
                ),
              ]),
            ]),
          ),
        ),
        SizedBox(height: cs(10)),
        Row(children: [
          const CsLabel('Hostiles'),
          SizedBox(width: cs(14)),
          Expanded(child: _HostileParade(intel.enemies)),
        ]),
      ],
    );
  }

  static String _thousands(int n) =>
      '$n'.replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');
}

/// Corner brackets that lock onto the boss, blinking like a targeting screen.
class _TargetFrame extends StatefulWidget {
  const _TargetFrame({required this.child});
  final Widget child;

  @override
  State<_TargetFrame> createState() => _TargetFrameState();
}

class _TargetFrameState extends State<_TargetFrame> with SingleTickerProviderStateMixin {
  late final AnimationController _lock =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 700));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    CsReduceMotion.of(context) ? _lock.value = 1 : _lock.forward();
  }

  @override
  void dispose() {
    _lock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: _BracketPainter(CurvedAnimation(parent: _lock, curve: Curves.easeOutCubic), context.cs(14)),
        child: Padding(padding: EdgeInsets.all(context.cs(8)), child: widget.child),
      );
}

class _BracketPainter extends CustomPainter {
  _BracketPainter(this.lock, this.arm) : super(repaint: lock);
  final Animation<double> lock;
  final double arm;

  @override
  void paint(Canvas canvas, Size size) {
    // Close in from outside.
    final r = (Offset.zero & size).inflate((1 - lock.value) * arm).deflate(1);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..color = CsColors.ink;
    for (final (c, sx, sy) in [
      (r.topLeft, 1.0, 1.0),
      (r.topRight, -1.0, 1.0),
      (r.bottomLeft, 1.0, -1.0),
      (r.bottomRight, -1.0, -1.0),
    ]) {
      canvas.drawPath(
        Path()
          ..moveTo(c.dx + arm * sx, c.dy)
          ..lineTo(c.dx, c.dy)
          ..lineTo(c.dx, c.dy + arm * sy),
        p,
      );
    }
  }

  @override
  bool shouldRepaint(_BracketPainter old) => old.lock != lock || old.arm != arm;
}

/// The level's enemies marching on the spot, two frames each, like the old
/// handset games.
class _HostileParade extends StatefulWidget {
  const _HostileParade(this.types);
  final List<EnemyType> types;

  @override
  State<_HostileParade> createState() => _HostileParadeState();
}

class _HostileParadeState extends State<_HostileParade> {
  bool _step = false;
  Timer? _timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _timer?.cancel();
    if (!CsReduceMotion.of(context)) {
      _timer = Timer.periodic(const Duration(milliseconds: 380), (_) => setState(() => _step = !_step));
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return SizedBox(
      height: cs(42),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Row(children: [
          for (final type in widget.types)
            Padding(padding: EdgeInsets.only(right: cs(14)), child: _enemy(type, cs(2.7))),
        ]),
      ),
    );
  }

  Widget _enemy(EnemyType type, double dot) {
    final step = GameAssets.enemyStep(type.asset);
    final asset = _step && step != null ? step : type.asset;
    return CsPixelArt('${GameAssets.prefix}$asset',
        dot: dot, frames: type == EnemyType.mine ? 4 : 1, frame: _step ? 1 : 0);
  }
}

/// One-shot fade and small rise. [delay] is a share of the run.
class _Entrance extends StatelessWidget {
  const _Entrance({required this.child, this.delay = 0});
  final Widget child;
  final double delay;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: CsMotion.countUp,
        curve: Interval(delay, 1, curve: CsMotion.standard),
        builder: (_, v, c) => Opacity(
          opacity: v,
          child: Transform.translate(offset: Offset(0, 12 * (1 - v)), child: c),
        ),
        child: child,
      );
}
