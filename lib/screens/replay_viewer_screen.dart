import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../game/game_assets.dart';
import '../game/replay_recorder.dart';
import '../l10n/tr.dart';
import '../models/game_replay.dart';
import '../services/storage_service.dart';
import '../ui/cs.dart';

/// Plays a recorded run on the full screen, drawn with the same dots the game
/// uses, with one control strip along the bottom.
class ReplayViewerScreen extends StatefulWidget {
  const ReplayViewerScreen({super.key, required this.replayId, this.replay});

  final String replayId;

  /// Already loaded (from the list). Null = read [replayId] from the device.
  final GameReplay? replay;

  @override
  State<ReplayViewerScreen> createState() => _ReplayViewerScreenState();
}

class _ReplayViewerScreenState extends State<ReplayViewerScreen> with SingleTickerProviderStateMixin {
  static const List<double> _speeds = [1, 2, .5];

  ReplayScene? _scene;
  bool _missing = false;

  /// Seconds into the tape.
  final ValueNotifier<double> _at = ValueNotifier(0);
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  double _speed = 1;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      var replay = widget.replay;
      if (replay == null) {
        final json = await StorageService().getReplay(widget.replayId);
        if (json != null) replay = GameReplay.fromJsonString(json);
      }
      if (replay == null || replay.tape.isEmpty) throw StateError('no tape');
      final scene = await ReplayScene.load(replay);
      if (!mounted) return;
      setState(() => _scene = scene);
      _play();
    } catch (_) {
      if (mounted) setState(() => _missing = true);
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _at.dispose();
    super.dispose();
  }

  void _tick(Duration now) {
    final scene = _scene!;
    final dt = (now - _last).inMicroseconds / 1e6;
    _last = now;
    _at.value = math.min(scene.seconds, _at.value + dt * _speed);
    if (_at.value >= scene.seconds) setState(() => _ticker.stop());
  }

  void _play() {
    if (_at.value >= _scene!.seconds) _at.value = 0;
    _last = Duration.zero;
    _ticker.start();
    setState(() {});
  }

  void _toggle() => _ticker.isActive ? setState(() => _ticker.stop()) : _play();

  @override
  Widget build(BuildContext context) {
    final scene = _scene;
    if (scene == null) {
      return CsScaffold(
        title: 'Flight recorder',
        body: _missing
            ? CsEmptyState.error(
                title: 'Recording not found',
                action: CsButton.secondary(
                  label: 'Back',
                  icon: Symbols.arrow_back_rounded,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              )
            : const CsLoadingState(label: 'Loading recording'),
      );
    }
    final cs = context.cs;
    return CsScaffold(
      showTopBar: false,
      padding: EdgeInsets.zero,
      body: Stack(children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _toggle,
            child: RepaintBoundary(child: CustomPaint(painter: ReplayPainter(scene, _at))),
          ),
        ),
        SafeArea(
          minimum: EdgeInsets.fromLTRB(cs(24), cs(14), cs(24), cs(14)),
          child: Column(children: [
            _hud(context, scene),
            const Spacer(),
            _controls(context, scene),
          ]),
        ),
      ]),
    );
  }

  Widget _hud(BuildContext context, ReplayScene scene) {
    final cs = context.cs;
    final t = cs.type;
    return Row(children: [
      CsIconButton(
        icon: Symbols.chevron_left_rounded,
        tooltip: 'Back'.tr,
        onPressed: () => Navigator.of(context).pop(),
      ),
      SizedBox(width: cs(12)),
      Expanded(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: ValueListenableBuilder(
            valueListenable: _at,
            builder: (_, at, _) {
              final s = scene.sampleAt(at);
              return Row(children: [
                Text('${s.score}', style: t.display(28, em: -.02, height: 1)),
                SizedBox(width: cs(22)),
                const CsLabel('Hull'),
                SizedBox(width: cs(8)),
                SizedBox(
                  width: cs(90),
                  height: cs(12),
                  child: CustomPaint(painter: _HullPainter((s.hull / 100 * 9).ceil())),
                ),
                SizedBox(width: cs(22)),
                Text(
                  'L${s.level.toString().padLeft(2, '0')} / W${s.wave.toString().padLeft(2, '0')}',
                  style: t.mono(12, color: CsColors.ink),
                ),
              ]);
            },
          ),
        ),
      ),
      SizedBox(width: cs(12)),
      CsChip('Replay', icon: Symbols.videocam_rounded),
    ]);
  }

  Widget _controls(BuildContext context, ReplayScene scene) {
    final cs = context.cs;
    final t = cs.type;
    final playing = _ticker.isActive;
    String clock(double s) => '${s ~/ 60}:${(s.floor() % 60).toString().padLeft(2, '0')}';
    return Container(
      padding: EdgeInsets.all(cs(8)),
      decoration: csRowBoxOn,
      child: Row(children: [
        CsPressable(
          onTap: _toggle,
          semanticLabel: playing ? 'Pause'.tr : 'Play'.tr,
          child: Container(
            width: math.max(48, cs(52)),
            height: math.max(44, cs(44)),
            decoration: csRowBoxSolid,
            child: Icon(playing ? Symbols.pause_rounded : Symbols.play_arrow_rounded,
                size: cs(24), color: CsColors.onLight),
          ),
        ),
        SizedBox(width: cs(14)),
        Expanded(
          child: ValueListenableBuilder(
            valueListenable: _at,
            builder: (_, at, _) => Row(children: [
              Expanded(
                child: LayoutBuilder(builder: (_, c) {
                  void seek(double x) => _at.value = (x / c.maxWidth).clamp(0.0, 1.0) * scene.seconds;
                  return Semantics(
                    slider: true,
                    label: 'Position'.tr,
                    value: clock(at),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: (d) => seek(d.localPosition.dx),
                      onHorizontalDragUpdate: (d) => seek(d.localPosition.dx),
                      child: SizedBox(
                        height: math.max(44, cs(44)),
                        child: Center(
                          child: CsProgressLine(
                              value: scene.seconds == 0 ? 1 : at / scene.seconds,
                              gradient: CsGradients.prism,
                              animate: false),
                        ),
                      ),
                    ),
                  );
                }),
              ),
              SizedBox(width: cs(14)),
              Text('${clock(at)} / ${clock(scene.seconds)}', style: t.mono(12, color: CsColors.ink)),
            ]),
          ),
        ),
        SizedBox(width: cs(14)),
        CsButton.secondary(
          label: _speed == .5 ? '0.5×' : '${_speed.round()}×',
          size: CsButtonSize.small,
          onPressed: () => setState(() => _speed = _speeds[(_speeds.indexOf(_speed) + 1) % _speeds.length]),
        ),
      ]),
    );
  }
}

class _HullPainter extends CustomPainter {
  _HullPainter(this.lit);
  final int lit;

  @override
  void paint(Canvas canvas, Size size) {
    final step = size.width / 9;
    for (var i = 0; i < 9; i++) {
      canvas.drawRect(Rect.fromLTWH(i * step, 0, step - 2, size.height),
          Paint()..color = i < lit ? CsColors.ink : CsColors.track);
    }
  }

  @override
  bool shouldRepaint(_HullPainter old) => old.lit != lit;
}

/// One sprite as ready-made paths, one per animation frame and ink, in dots
/// around its own centre.
typedef _Stamp = List<List<(LcdToken, Path)>>;

class _Burst {
  const _Burst(this.sample, this.at, this.big);
  final int sample;
  final Offset at;
  final bool big;
}

/// A recording unpacked and ready to draw.
class ReplayScene {
  ReplayScene._(this.replay, this.samples, this._stamps) {
    // Whatever was shot down is simply gone from the next sample: burst there.
    final explosive = [
      for (final a in replay.assets) a.startsWith('enemies/') || a.startsWith('bosses/') || a.startsWith('obstacles/') || a.startsWith('player/'),
    ];
    for (var i = 0; i + 1 < samples.length; i++) {
      final next = {for (final s in samples[i + 1].sprites) s.id};
      for (final s in samples[i].sprites) {
        if (!explosive[s.asset] || next.contains(s.id)) continue;
        if (s.x < 30 || s.x > replay.worldWidth - 20 || s.y < 10 || s.y > replay.worldHeight - 10) continue;
        _bursts.add(_Burst(i, Offset(s.x, s.y), replay.assets[s.asset].startsWith('bosses/boss_') && !replay.assets[s.asset].contains('pod')));
      }
    }
  }

  final GameReplay replay;
  final List<ReplaySample> samples;
  final Map<int, _Stamp> _stamps;
  final List<_Burst> _bursts = [];

  double get seconds => math.max(0, samples.length - 1) / ReplayTape.samplesPerSecond;

  ReplaySample sampleAt(double seconds) =>
      samples[(seconds * ReplayTape.samplesPerSecond).floor().clamp(0, samples.length - 1)];

  static Future<ReplayScene> load(GameReplay replay) async {
    final samples = ReplayTape.decode(replay.tape);
    if (samples.isEmpty) throw StateError('empty tape');
    final stamps = <int, _Stamp>{};
    for (final (i, name) in replay.assets.indexed) {
      final [path, frames] = name.split('#');
      if (!GameAssets.all.contains(path)) continue;
      final art = await CsPixelArt.load('${GameAssets.prefix}$path');
      final n = int.parse(frames), w = art.width ~/ n;
      stamps[i] = [
        for (var f = 0; f < n; f++)
          [
            for (final MapEntry(key: token, value: dots) in art.dots.entries)
              (
                token,
                Path()
                  ..addDots(
                    dots.where((d) => d.dx >= f * w && d.dx < (f + 1) * w),
                    Offset(-f * w - w / 2, -art.height / 2),
                  ),
              ),
          ],
      ];
    }
    return ReplayScene._(replay, samples, stamps);
  }
}

extension on Path {
  void addDots(Iterable<Offset> dots, Offset shift) {
    for (final d in dots) {
      addRect((d + shift) & const Size(.9, .9));
    }
  }
}

class ReplayPainter extends CustomPainter {
  ReplayPainter(this.scene, this.at) : super(repaint: at);
  final ReplayScene scene;
  final ValueNotifier<double> at;

  /// Game units per dot, as in flight.
  static const double _dot = 4;

  @override
  void paint(Canvas canvas, Size size) {
    final r = scene.replay;
    // The recording's own playfield, fitted to this screen.
    final s = math.min(size.width / r.worldWidth, size.height / r.worldHeight);
    canvas
      ..clipRect(Offset.zero & size)
      ..translate((size.width - r.worldWidth * s) / 2, (size.height - r.worldHeight * s) / 2)
      ..scale(s * _dot);
    final w = r.worldWidth / _dot, h = r.worldHeight / _dot;
    final time = at.value;
    _ground(canvas, w, h, time);

    final pos = time * ReplayTape.samplesPerSecond;
    final i = pos.floor().clamp(0, scene.samples.length - 1);
    final f = pos - i;
    final now = scene.samples[i];
    final next = i + 1 < scene.samples.length
        ? {for (final e in scene.samples[i + 1].sprites) e.id: e}
        : const <int, ReplaySprite>{};
    final ink = Paint()..color = CsColors.ink;

    for (final e in now.sprites) {
      final n = next[e.id];
      // A pooled shot comes back somewhere else: only glide short hops.
      final glide = n != null && n.asset == e.asset && (n.x - e.x).abs() < 130 && (n.y - e.y).abs() < 130;
      final x = (glide ? e.x + (n.x - e.x) * f : e.x) / _dot;
      final y = (glide ? e.y + (n.y - e.y) * f : e.y) / _dot;
      final name = r.assets[e.asset];
      if (name == ReplayRecorder.beam) {
        canvas.drawRect(Rect.fromLTRB(0, y - 3, x, y + 3), ink);
        continue;
      }
      if (name == ReplayRecorder.overdrive) {
        canvas.drawRect(Rect.fromLTRB(x, y - 2, w, y + 2), ink);
        continue;
      }
      if (name == ReplayRecorder.cannon) {
        for (final b in now.sprites) {
          if (!r.assets[b.asset].startsWith('bosses/boss_') || r.assets[b.asset].contains('pod')) continue;
          canvas.drawRect(Rect.fromLTRB(x + 2, math.min(y, b.y / _dot), x + 5, math.max(y, b.y / _dot)), ink);
        }
        canvas.drawRect(Rect.fromLTRB(x - 3, y - 3, x + 7, y + 3), ink);
        continue;
      }
      final stamp = scene._stamps[e.asset];
      if (stamp == null) {
        // Art that came with a level pack.
        canvas.drawRect(Rect.fromCenter(center: Offset(x, y), width: 8, height: 8), ink);
        continue;
      }
      canvas
        ..save()
        ..translate(x, y);
      for (final (token, path) in stamp[(time * 7).floor() % stamp.length]) {
        canvas.drawPath(path, Paint()..color = LcdColor(token));
      }
      canvas.restore();
    }

    for (final b in scene._bursts) {
      final age = (pos - b.sample) / ReplayTape.samplesPerSecond;
      if (age < 0 || age > .45) continue;
      final reach = (b.big ? 26 : 9) * (age / .45);
      for (var k = 0; k < (b.big ? 28 : 12); k++) {
        final a = k * 2.399;
        final d = reach * (.4 + .6 * ((k * 7) % 10) / 10);
        canvas.drawRect(
            Offset(b.at.dx / _dot + math.cos(a) * d, b.at.dy / _dot + math.sin(a) * d) & const Size(.9, .9), ink);
      }
    }
  }

  /// A scrolling ridge along the floor so the ship is going somewhere.
  void _ground(Canvas canvas, double w, double h, double time) {
    final line = Path(), dust = Path();
    final off = (time * 18).floor();
    for (var c = 0; c <= w; c++) {
      final x = c + off;
      final top = h - 5 - (1.6 * math.sin(x * .09) + 1.6 * math.sin(x * .031 + 1)).roundToDouble();
      line.addRect(Rect.fromLTWH(c.toDouble(), top, .9, 1.4));
      for (var y = top + 2; y < h; y++) {
        if ((x * 7 + y.toInt() * 13) % 5 == 0) dust.addRect(Rect.fromLTWH(c.toDouble(), y, .9, .9));
      }
    }
    canvas
      ..drawPath(dust, Paint()..color = CsColors.track)
      ..drawPath(line, Paint()..color = CsColors.ink);
  }

  @override
  bool shouldRepaint(ReplayPainter old) => old.scene != scene;
}
