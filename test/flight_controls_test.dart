import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cosmo_strike_flutter_app/game/cosmo_strike_game.dart';
import 'package:cosmo_strike_flutter_app/models/control_settings.dart';
import 'package:cosmo_strike_flutter_app/screens/flight_controls_screen.dart';
import 'package:cosmo_strike_flutter_app/services/control_settings_service.dart';
import 'package:cosmo_strike_flutter_app/theme/lcd_palette.dart';
import 'package:cosmo_strike_flutter_app/ui/cs.dart';
import 'package:cosmo_strike_flutter_app/utils/constants.dart';
import 'package:cosmo_strike_flutter_app/widgets/flight_pad.dart';
import 'package:flame/components.dart' show Vector2;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _app(Widget child) => MaterialApp(
      debugShowCheckedModeBanner: false,
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: buildCosmoTheme(),
      home: child,
    );

class _Pad {
  Offset dir = Offset.zero;
  bool trigger = false;
  int missiles = 0;

  Widget build(ControlSettings s) => _app(Center(
        child: FlightPad(
          settings: s,
          onDirection: (d) => dir = d,
          onTrigger: (on) => trigger = on,
          onMissile: () => missiles++,
        ),
      ));
}

Future<void> _load({bool dPad = false, DPadPosition at = DPadPosition.bottomCenter}) =>
    ControlSettingsService.instance.load(legacyDPad: dPad, legacyPosition: at);

void main() {
  final service = ControlSettingsService.instance;
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('saved controls', () {
    test('a new player drags with auto-fire, and gets the picker once', () async {
      await _load();
      expect(service.value, const ControlSettings());
      expect(service.pickerDue, isTrue);
      await service.markPickerOffered();
      await _load();
      expect(service.pickerDue, isFalse);
    });

    test('the old D-pad (an analog stick) lives on as the joystick', () async {
      await _load(dPad: true, at: DPadPosition.bottomRight);
      expect(service.value.scheme, ControlScheme.joystick);
      expect(service.value.placement, DPadPosition.bottomRight);
      expect(service.pickerDue, isFalse);
    });

    test('a choice survives a restart and beats the old setting', () async {
      const mine = ControlSettings(
          scheme: ControlScheme.keypad, autoFire: false, size: 1.2, opacity: .5,
          sensitivity: .8, placement: DPadPosition.bottomRight);
      await _load();
      await service.save(mine);
      await _load(dPad: true);
      expect(service.value, mine);
      expect(service.pickerDue, isFalse);
    });

    test('broken data falls back instead of failing', () async {
      final s = ControlSettings.fromJson(jsonDecode(
              '{"scheme":"telepathy","size":99,"opacity":"x","autoFire":3}')
          as Map<String, dynamic>);
      expect(s, ControlSettings(size: ControlSettings.sizeRange.$2));
      SharedPreferences.setMockInitialValues({'control_settings_v1': '{oops'});
      await _load();
      expect(service.value, const ControlSettings());
    });
  });

  group('pads', () {
    testWidgets('every keypad key flies its own way', (tester) async {
      final pad = _Pad();
      const s = ControlSettings(scheme: ControlScheme.keypad);
      await tester.pumpWidget(pad.build(s));
      final box = tester.getRect(find.byType(FlightPad));
      for (var k = 1; k <= 9; k++) {
        final at = box.topLeft +
            Offset(((k - 1) % 3 + .5) * box.width / 3, ((k - 1) ~/ 3 + .5) * box.height / 3);
        final g = await tester.startGesture(at);
        final want = FlightPad.keyDirection(k);
        expect(pad.dir.dx.sign, want.dx, reason: 'key $k');
        expect(pad.dir.dy.sign, want.dy, reason: 'key $k');
        expect(pad.dir.distance, k == 5 ? 0 : closeTo(1, .001));
        await g.up();
        expect(pad.dir, Offset.zero, reason: 'key $k let go');
      }
      expect(pad.missiles, 1, reason: '5 launches a missile while guns are automatic');
    });

    testWidgets('fly with one thumb and hold 5 with the other', (tester) async {
      final pad = _Pad();
      await tester.pumpWidget(
          pad.build(const ControlSettings(scheme: ControlScheme.keypad, autoFire: false)));
      final box = tester.getRect(find.byType(FlightPad));
      final fly = await tester.startGesture(box.topCenter + const Offset(0, 8));
      final fire = await tester.startGesture(box.center);
      expect(pad.dir, const Offset(0, -1));
      expect(pad.trigger, isTrue);
      await fly.up();
      expect(pad.dir, Offset.zero);
      expect(pad.trigger, isTrue);
      await fire.cancel();
      expect(pad.trigger, isFalse);
    });

    testWidgets('the D-pad has eight directions, the joystick is analog', (tester) async {
      final pad = _Pad();
      await tester.pumpWidget(pad.build(const ControlSettings(scheme: ControlScheme.dpad)));
      var c = tester.getCenter(find.byType(FlightPad));
      var g = await tester.startGesture(c + const Offset(30, 4));
      expect((pad.dir - const Offset(1, 0)).distance, lessThan(.001));
      await g.moveTo(c + const Offset(30, 30));
      expect(pad.dir.dx, closeTo(pad.dir.dy, .001));
      await g.up();

      await tester.pumpWidget(pad.build(const ControlSettings(scheme: ControlScheme.joystick)));
      c = tester.getCenter(find.byType(FlightPad));
      g = await tester.startGesture(c + const Offset(33, 0));
      expect(pad.dir.dx, closeTo(.5, .001));
      await g.moveTo(c + const Offset(500, 0));
      expect(pad.dir.dx, closeTo(1, .001));
      await g.up();
      await tester.pumpAndSettle();
    });

    testWidgets('nothing sticks when the pad changes or goes away mid-hold', (tester) async {
      final pad = _Pad();
      await tester.pumpWidget(pad.build(const ControlSettings(scheme: ControlScheme.dpad)));
      final g = await tester
          .startGesture(tester.getCenter(find.byType(FlightPad)) + const Offset(40, 0));
      expect(pad.dir, isNot(Offset.zero));
      await tester.pumpWidget(pad.build(const ControlSettings(scheme: ControlScheme.keypad)));
      expect(pad.dir, Offset.zero);
      await g.up();
      final again = await tester
          .startGesture(tester.getCenter(find.byType(FlightPad)) + const Offset(60, 0));
      expect(pad.dir, isNot(Offset.zero));
      await tester.pumpWidget(_app(const SizedBox()));
      expect(pad.dir, Offset.zero);
      await again.up();
    });
  });

  testWidgets('in a run: hold to fire, and pausing lets go of everything', (tester) async {
    await tester.runAsync(() async {
      final game = CosmoStrikeGame(startLevel: 1, seed: 3, autoFire: false);
      game.onGameResize(Vector2(890, 400));
      // ignore: invalid_use_of_internal_member
      await game.load();
      // ignore: invalid_use_of_internal_member
      game.mount();
      game.update(0);
      await game.ready();
      void fly(double s) {
        for (var i = 0; i < s * 60; i++) {
          game.update(1 / 60);
        }
      }

      while (game.phase != GamePhase.playing) {
        fly(.1);
      }
      final x = game.player.position.x;
      game
        ..setMoveDirection(Vector2(1, 0))
        ..triggerHeld = true;
      fly(.4);
      expect(game.player.position.x, greaterThan(x));
      game.pauseGame();
      expect(game.triggerHeld, isFalse);
      expect(game.player.moveDir.length, 0);
    });
  });

  for (final size in const [Size(640, 360), Size(853, 393), Size(1340, 800)]) {
    testWidgets('choose, try and keep on $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await _load();
      await tester.pumpWidget(_app(Builder(
        builder: (context) => TextButton(
            onPressed: () => FlightControlsScreen.open(context), child: const Text('go')),
      )));
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      expect(find.text('KEEP DRAG'), findsOneWidget);
      await tester.tap(find.text('KEYPAD'));
      await tester.pumpAndSettle();
      expect(service.value.scheme, ControlScheme.drag, reason: 'not before it is kept');
      await tester.tap(find.text('TRY IT'));
      await tester.pump(const Duration(milliseconds: 500));

      final range = tester.state<FlightTestRangeState>(find.byType(FlightTestRange));
      final before = range.ship!;
      final pad = tester.getRect(find.byType(FlightPad));
      final g = await tester.startGesture(pad.centerRight - const Offset(10, 0));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(range.ship!.dx, greaterThan(before.dx + 40));
      expect(range.shots, isNotEmpty);
      await g.up();

      await tester.tap(find.text('USE KEYPAD'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(service.value.scheme, ControlScheme.keypad);
      expect(find.byType(FlightControlsScreen), findsNothing);
    });
  }

  // CONTROLS_PREVIEW=<folder> saves the screen to look at it.
  final folder = Platform.environment['CONTROLS_PREVIEW'];
  testWidgets('save pictures', (tester) async {
    await tester.runAsync(() async {
      final font = FontLoader('JetBrainsMono');
      for (final f in Directory('assets/fonts').listSync(recursive: true).whereType<File>()) {
        if (f.path.contains('JetBrains')) {
          font.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
        }
      }
      await font.load();
    });
    addTearDown(tester.view.reset);
    addTearDown(() => LcdPalette.use(LcdPalette.handset));
    final key = GlobalKey();
    for (final (name, size) in const [('phone', Size(853, 393)), ('tab', Size(1340, 800))]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      for (final p in [LcdPalette.handset, LcdPalette.afterburn]) {
        LcdPalette.use(p);
        for (final scheme in ControlScheme.values) {
          await service.save(ControlSettings(
              scheme: scheme, autoFire: scheme != ControlScheme.dpad));
          await tester.pumpWidget(const SizedBox());
          await tester.runAsync(() async {
            await CsPixelArt.load(CsPixelArt.ship);
            await CsPixelArt.load('assets/game/player/flight_ship.png');
          });
          await tester.pumpWidget(
              _app(RepaintBoundary(key: key, child: const FlightControlsScreen())));
          await tester.pump(const Duration(seconds: 1));
          for (final step in ['choose', 'try']) {
            if (step == 'try') {
              await tester.tap(find.text('TRY IT'));
              await tester.pump(const Duration(milliseconds: 600));
            }
            final boundary =
                key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
            await tester.runAsync(() async {
              final image = await boundary.toImage();
              final png = await image.toByteData(format: ui.ImageByteFormat.png);
              File('$folder/${name}_${p.id}_${scheme.name}_$step.png')
                  .writeAsBytesSync(png!.buffer.asUint8List());
            });
          }
        }
      }
    }
  }, skip: folder == null);
}
