import 'dart:io';
import 'dart:ui' as ui;

import 'package:cosmo_strike_flutter_app/models/premium_power_up.dart';
import 'package:cosmo_strike_flutter_app/models/ship_coins.dart';
import 'package:cosmo_strike_flutter_app/screens/privacy_consent_screen.dart';
import 'package:cosmo_strike_flutter_app/screens/privacy_policy_screen.dart';
import 'package:cosmo_strike_flutter_app/services/ads/ad_service.dart';
import 'package:cosmo_strike_flutter_app/ui/cs.dart';
import 'package:cosmo_strike_flutter_app/widgets/ads/banner_ad_widget.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:material_ui/material_ui.dart';

class _FakeAds implements AdService {
  _FakeAds({this.shouldReserveBannerSpace = true});
  @override
  final bool shouldReserveBannerSpace;
  @override
  bool get adsEnabled => false;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

final _shot = GlobalKey();

Future<void> _pump(WidgetTester tester, Size size, Widget child) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(RepaintBoundary(
    key: _shot,
    child: MaterialApp(
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: child,
    ),
  ));
  await tester.pump();
}

void main() {
  tearDown(GetIt.I.reset);

  const split = CsScaffold(
    body: CsSplit(left: SizedBox.expand(key: Key('summary')), right: SizedBox(), leftFooter: ColumnBannerAd()),
  );

  testWidgets('a tablet keeps the banner space free before any ad arrives', (tester) async {
    GetIt.I.registerSingleton<AdService>(_FakeAds());
    await _pump(tester, const Size(1280, 800), split);
    expect(tester.getSize(find.byType(ColumnBannerAd)).height, greaterThanOrEqualTo(100));
    final before = tester.getSize(find.byKey(const Key('summary')));
    await tester.pump(const Duration(seconds: 5));
    expect(tester.getSize(find.byKey(const Key('summary'))), before);
  });

  testWidgets('phones and All Access give no space to a banner', (tester) async {
    GetIt.I.registerSingleton<AdService>(_FakeAds());
    await _pump(tester, const Size(860, 390), split);
    expect(tester.getSize(find.byType(ColumnBannerAd)).height, 0);
    await GetIt.I.reset();
    GetIt.I.registerSingleton<AdService>(_FakeAds(shouldReserveBannerSpace: false));
    await _pump(tester, const Size(1280, 800), split);
    expect(tester.getSize(find.byType(ColumnBannerAd)).height, 0);
  });

  testWidgets('a dialog has a close key that closes it', (tester) async {
    late BuildContext home;
    await _pump(tester, const Size(860, 390), Builder(builder: (c) {
      home = c;
      return const SizedBox.expand();
    }));
    showCsDialog<void>(home, builder: (_) => const CsDialog(title: 'Which briefing?'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(CsCloseButton));
    await tester.pumpAndSettle();
    expect(find.byType(CsDialog), findsNothing);
  });

  test('Supply Drop only promises gear the game can hand over', () {
    final week = DailyLoginBonus.getWeeklyBonuses();
    expect([for (final d in week) if (d.gear != null) d.day], [3, 5, 7]);
    for (final d in week) {
      expect(d.bonusItem, d.gear?.displayName);
      expect(DailyLoginBonus.fromJson(d.toJson()).gear, d.gear);
      if (d.gear != null) expect(PremiumPowerUpType.fromKey(d.gear!.inventoryKey), d.gear);
    }
  });

  for (final size in const [Size(640, 360), Size(860, 390), Size(1280, 800)]) {
    for (final consent in [false, true]) {
      testWidgets('privacy ${consent ? 'consent' : 'policy'} fits ${size.width.toInt()}', (tester) async {
        final folder = Platform.environment['PRIVACY_PREVIEW'];
        if (folder != null) {
          for (final f in const ['JetBrainsMono']) {
            for (final e in Directory('assets/fonts').listSync(recursive: true).whereType<File>()) {
              if (!e.path.endsWith('.ttf') || !e.path.contains(f)) continue;
              final bytes = e.readAsBytesSync();
              await tester.runAsync(() =>
                  (FontLoader(f)..addFont(Future.value(ByteData.view(bytes.buffer)))).load());
            }
          }
        }
        await tester.runAsync(() async {
          await _pump(tester, size, consent ? const PrivacyConsentScreen() : const PrivacyPolicyScreen());
          await Future<void>.delayed(const Duration(milliseconds: 200));
        });
        for (var i = 0; i < 12; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(tester.takeException(), isNull);
        final text = tester.getRect(find.byType(CsMarkdown));
        expect(text.width, greaterThan(size.width * .55));
        if (folder != null) {
          final b = _shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          await tester.runAsync(() async {
            final img = await b.toImage();
            final png = await img.toByteData(format: ui.ImageByteFormat.png);
            File('$folder/privacy_${consent}_${size.width.toInt()}.png').writeAsBytesSync(png!.buffer.asUint8List());
          });
        }
      });
    }
  }
}
