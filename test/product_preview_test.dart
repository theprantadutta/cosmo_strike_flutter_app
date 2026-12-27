import 'dart:io';
import 'dart:ui' as ui;

import 'package:cosmo_strike_flutter_app/game/exhaust_art.dart';
import 'package:cosmo_strike_flutter_app/models/premium_cosmetics.dart';
import 'package:cosmo_strike_flutter_app/theme/lcd_palette.dart';
import 'package:cosmo_strike_flutter_app/ui/cs.dart';
import 'package:cosmo_strike_flutter_app/widgets/pixel_previews.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// What a player pays for must be visible on four inks: every product has to
/// look unlike every other one.
void main() {
  Set<(int, int)> exhaust(ExhaustType type, double t, {double power = 1}) {
    final dots = <(int, int)>{};
    ExhaustArt.paint(type, t, (x, y, w, h, _) {
      for (var i = 0; i < w; i++) {
        for (var j = 0; j < h; j++) {
          dots.add((x + i, y + j));
        }
      }
    }, power: power);
    return dots;
  }

  test('every paid exhaust shows, moves and has its own shape', () {
    final paid = ExhaustType.values.where((e) => e.isPremium).toList();
    for (final e in paid) {
      final a = exhaust(e, 1), b = exhaust(e, 1.17);
      expect(a.length, greaterThan(9), reason: e.displayName);
      expect(a, isNot(b), reason: '${e.displayName} moves');
      expect(a.every((d) => d.$1 < 3 && d.$2.abs() < 11), isTrue,
          reason: '${e.displayName} stays behind the ship');
      expect(exhaust(e, 1, power: 0).length, lessThan(a.length));
      for (final other in paid.where((o) => o != e)) {
        final o = exhaust(other, 1);
        final same = a.intersection(o).length / a.union(o).length;
        expect(same, lessThan(.6), reason: '${e.displayName} vs ${other.displayName}');
      }
    }
    expect(exhaust(ExhaustType.stock, 1), isEmpty);
  });

  testWidgets('every livery has its own hull, on the menus and in flight', (tester) async {
    await tester.runAsync(() async {
      for (final kind in ['livery', 'flight']) {
        final seen = <String, String>{};
        for (final l in LiveryType.values.where((l) => l.isPremium)) {
          final art = await CsPixelArt.load('assets/game/player/${kind}_${l.name}.png');
          final look = (art.dots.entries.map((e) => '${e.key.name}:${e.value}').toList()..sort())
              .join();
          expect(seen[look], isNull, reason: '${l.displayName} looks like ${seen[look]}');
          seen[look] = l.displayName;
        }
      }
    });
  });

  test('names are unique', () {
    final names = [
      for (final l in LiveryType.values) l.displayName,
      for (final e in ExhaustType.values) e.displayName,
      for (final p in LcdPalette.all) p.name,
    ];
    expect(names.toSet().length, names.length);
  });

  final folder = Platform.environment['PRODUCT_PREVIEW'];
  testWidgets('save a sheet of every product', (tester) async {
    tester.view.physicalSize = const Size(1700, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    Widget cell(Widget child) => SizedBox(width: 184, height: 104, child: child);
    Widget sheet() => MaterialApp(
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: buildCosmoTheme(),
          home: RepaintBoundary(
            key: key,
            child: ColoredBox(
              color: const Color(0xFF000000),
              child: Column(spacing: 4, children: [
                Row(spacing: 4, children: [for (final l in LiveryType.values) cell(PixelFlight(livery: l, big: true))]),
                Row(spacing: 4, children: [for (final l in LiveryType.values) cell(PixelFlight(livery: l, exhaust: ExhaustType.comet))]),
                Row(spacing: 4, children: [for (final e in ExhaustType.values) cell(PixelFlight(exhaust: e))]),
                Row(spacing: 4, children: [for (final p in LcdPalette.all) cell(PixelFlight(palette: p, scene: true))]),
                for (final p in [LcdPalette.neonGrid, LcdPalette.solar, LcdPalette.aurora, LcdPalette.abyss])
                  Row(spacing: 4, children: [for (final l in LiveryType.values) cell(PixelFlight(livery: l, big: true, palette: p))]),
              ]),
            ),
          ),
        );
    await tester.runAsync(() async {
      for (final f in Directory('assets/game').listSync(recursive: true).whereType<File>()) {
        final path = f.path.replaceAll(r'\', '/');
        if (path.contains('/player/') || path.contains('enemy_drone') || path.contains('asteroid_floor')) {
          await CsPixelArt.load(path);
        }
      }
    });
    await tester.pumpWidget(sheet());
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 600));
    final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await boundary.toImage();
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$folder/products.png').writeAsBytesSync(png!.buffer.asUint8List());
    });
    await tester.pumpWidget(const SizedBox());
  }, skip: folder == null);
}
