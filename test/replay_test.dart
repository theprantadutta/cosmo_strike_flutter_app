import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cosmo_strike_flutter_app/game/cosmo_strike_game.dart';
import 'package:cosmo_strike_flutter_app/game/replay_recorder.dart';
import 'package:cosmo_strike_flutter_app/models/game_replay.dart';
import 'package:cosmo_strike_flutter_app/screens/replay_viewer_screen.dart';
import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Flies level 4 for [seconds] with a recorder watching.
Future<GameReplay> record(double seconds) async {
  final game = CosmoStrikeGame(startLevel: 4, seed: 3, autopilot: true);
  game.onGameResize(Vector2(890, 400));
  // ignore: invalid_use_of_internal_member
  await game.load();
  // ignore: invalid_use_of_internal_member
  game.mount();
  final recorder = ReplayRecorder();
  game.add(recorder);
  game.update(0);
  await game.ready();
  for (var i = 0; i < seconds * 60; i++) {
    game.setMoveDirection(Vector2(0, math.sin(i / 60) * .4));
    game.update(1 / 60);
    if (i % 20 == 0) await Future<void>.delayed(Duration.zero);
  }
  return recorder.finish(
    GameResult(
      score: 12345, stageReached: 4, waveReached: 2, enemiesKilled: 9, bossesKilled: 0, //
      durationSeconds: seconds.round(), cleared: false, startLevel: 4, levelsCleared: 0,
      missilesFired: 0, revivesUsed: 0, levelResults: const [],
    ),
    id: '1',
    pilot: 'Test',
    mode: 'classic',
  )!;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a sample survives packing', () {
    const s = ReplaySample(
      score: 1234567, level: 24, wave: 3, hull: 54, lives: 2, //
      sprites: [ReplaySprite(1, 32767, -50, 399), ReplaySprite(0, 5, 889, 12)],
    );
    final back = ReplayTape.decode(ReplayTape.encode([ReplayTape.pack(s), ReplayTape.pack(s)]));
    expect(back, hasLength(2));
    expect(back.last.score, 1234567);
    expect(back.last.hull, 54);
    expect(back.last.sprites.first.id, 32767);
    expect(back.last.sprites.first.x, -50);
    expect(back.last.sprites.last.y, 12);
  });

  test('old rows without a tape read as empty', () {
    expect(GameReplay.fromJsonString('{"id":"x","frames":[],"finalScore":3}').tape, isEmpty);
  });

  testWidgets('records a flight, keeps the last minute, and plays it', (tester) async {
    late GameReplay replay;
    late ReplayScene scene;
    await tester.runAsync(() async {
      replay = GameReplay.fromJsonString((await record(75)).toJsonString());
      scene = await ReplayScene.load(replay);
    });
    expect(scene.samples.length, ReplayTape.maxSamples);
    // Small enough to keep twenty of them.
    expect(replay.tape.length, lessThan(300 * 1024));
    expect(replay.assets, contains(startsWith('player/')));
    expect(replay.assets, contains(startsWith('enemies/')));

    final out = Platform.environment['REPLAY_PREVIEW'];
    for (final at in [0.0, 12.3, 30.55, 59.9]) {
      final rec = ui.PictureRecorder();
      final canvas = Canvas(rec)..drawColor(const Color(0xFFB4C88C), BlendMode.src);
      ReplayPainter(scene, ValueNotifier(at)).paint(canvas, const Size(890, 400));
      final picture = rec.endRecording();
      if (out == null) continue;
      await tester.runAsync(() async {
        final png = await (await picture.toImage(890, 400)).toByteData(format: ui.ImageByteFormat.png);
        File('$out/replay_${at.round()}.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
    }

    for (final size in const [Size(640, 360), Size(1005, 600)]) {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: ReplayViewerScreen(key: ValueKey(size), replayId: '1', replay: replay),
      ));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('REPLAY'), findsOneWidget);
      // Pause and resume.
      for (var i = 0; i < 2; i++) {
        await tester.tapAt(size.center(Offset.zero));
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(const SizedBox());
  });
}
