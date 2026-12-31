import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cosmo_strike_flutter_app/data/database/app_database.dart';
import 'package:cosmo_strike_flutter_app/l10n/tr.dart';
import 'package:cosmo_strike_flutter_app/models/premium_power_up.dart';
import 'package:cosmo_strike_flutter_app/models/ship_coins.dart';
import 'package:cosmo_strike_flutter_app/presentation/bloc/coins/coins_cubit.dart';
import 'package:cosmo_strike_flutter_app/presentation/bloc/power_up/power_up_cubit.dart';
import 'package:cosmo_strike_flutter_app/screens/settings_screen.dart';
import 'package:cosmo_strike_flutter_app/services/ads/ad_service.dart';
import 'package:cosmo_strike_flutter_app/theme/lcd_palette.dart';
import 'package:cosmo_strike_flutter_app/theme/lcd_repaint.dart';
import 'package:cosmo_strike_flutter_app/ui/cs.dart';
import 'package:cosmo_strike_flutter_app/widgets/ads/credits_offer.dart';
import 'package:cosmo_strike_flutter_app/widgets/arm_gear_sheet.dart';
import 'package:drift/drift.dart' show DatabaseConnection, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Rewarded ads that are always watched to the end.
class _FakeAds implements AdService {
  final readiness = ValueNotifier(0);
  bool ready = true;
  int left = 2;
  final shown = <String>[];

  void setReady(bool value) {
    ready = value;
    readiness.value++;
  }

  @override
  bool get adsEnabled => true;
  @override
  bool get isRewardedReady => ready;
  @override
  Listenable get rewardedReadiness => readiness;
  @override
  void preloadRewarded() {}
  @override
  int dailyRemaining(String capKey) => left;
  @override
  bool canShowCapped(String capKey) => ready && left > 0;
  @override
  Future<bool> showRewardedCapped({required String capKey, required VoidCallback onReward}) async {
    if (!canShowCapped(capKey)) return false;
    shown.add(capKey);
    left--;
    onReward();
    readiness.value++;
    return true;
  }

  @override
  Future<bool> showRewardedForCoins({required void Function(int coins) onCoins}) =>
      showRewardedCapped(capKey: AdService.capFreeCoins, onReward: () => onCoins(AdService.freeCoinsPerAd));

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FakeCoins extends CoinsCubit {
  _FakeCoins() {
    pay(0);
  }

  void pay(int total) => emit(state.copyWith(balance: state.balance.copyWith(total: total)));

  @override
  Future<bool> earnCoins(CoinEarningSource source,
      {int? customAmount, String? itemName, Map<String, dynamic>? metadata}) async {
    pay(state.balance.total + customAmount!);
    return true;
  }
}

const _sizes = {
  'small': Size(640, 360),
  'phone': Size(892, 411),
  'tablet': Size(1280, 800),
};

void main() {
  final folder = Platform.environment['MENUS_PREVIEW'];
  final boundary = GlobalKey();
  late AppDatabase db;
  late _FakeAds ads;
  late PowerUpCubit gear;
  late _FakeCoins coins;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    Future<void> font(String family, List<String> paths) async {
      final loader = FontLoader(family);
      for (final p in paths) {
        loader.addFont(Future.value(ByteData.sublistView(File(p).readAsBytesSync())));
      }
      await loader.load();
    }

    await font('JetBrainsMono', [
      for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold'])
        'assets/fonts/JetBrainsMono-$w.ttf'
    ]);
    final config = File('.dart_tool/package_config.json');
    final packages = (jsonDecode(config.readAsStringSync()) as Map)['packages'] as List;
    final icons = packages.firstWhere((p) => p['name'] == 'material_symbols_icons')['rootUri'] as String;
    final dir = Directory.fromUri(config.absolute.uri.resolve('$icons/'));
    for (final f in dir.listSync(recursive: true).whereType<File>()) {
      if (f.path.endsWith('MaterialSymbolsRounded.ttf')) {
        await font('packages/material_symbols_icons/MaterialSymbolsRounded', [f.path]);
      }
    }
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forTesting(
        DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true));
    ads = _FakeAds();
    GetIt.I
      ..registerSingleton<AppDatabase>(db)
      ..registerSingleton<AdService>(ads);
    gear = PowerUpCubit();
    coins = _FakeCoins();
  });
  tearDown(() async {
    await gear.close();
    await coins.close();
    await GetIt.I.reset();
    await Tr.load('en');
    LcdPalette.use(LcdPalette.handset);
  });

  Future<void> pump(WidgetTester tester, Size size, Widget child, {double textScale = 1}) async {
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      for (final a in [
        CsPixelArt.ship,
        CsCoinGlyph.asset,
        'assets/game/player/player_exhaust_sheet.png',
        for (final g in PremiumPowerUpType.values) g.pixelArt,
      ]) {
        await CsPixelArt.load(a);
      }
    });
    await tester.pumpWidget(MultiBlocProvider(
      providers: [
        BlocProvider<PowerUpCubit>.value(value: gear),
        BlocProvider<CoinsCubit>.value(value: coins),
      ],
      child: RepaintBoundary(
        key: boundary,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          scrollBehavior: const CsScrollBehavior(),
          theme: buildCosmoTheme(),
          builder: (context, app) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale), disableAnimations: true),
            child: app!,
          ),
          home: Scaffold(body: CsBackground(child: child)),
        ),
      ),
    ));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> save(WidgetTester tester, String name) async {
    if (folder == null) return;
    await tester.runAsync(() async {
      final image = await (boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary)
          .toImage(pixelRatio: 2);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$folder/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  /// Lets reward toasts and presses run out.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
  }

  group('Arm gear', () {
    testWidgets('tap arms, tap again puts it back, none left opens the Armory', (tester) async {
      var armory = 0;
      gear.grant('gear_chrono', 2);
      gear.grant('gear_lure', 1);
      await pump(tester, _sizes['small']!, ArmGearSheet(onArmory: () => armory++));
      await tester.tap(find.text('Chrono Field'));
      await tester.pump();
      expect(gear.state.armed, 'gear_chrono');
      await tester.tap(find.text('Grav Lure'));
      await tester.pump();
      expect(gear.state.armed, 'gear_lure', reason: 'one slot');
      await tester.tap(find.text('Grav Lure').last);
      await tester.pump();
      expect(gear.state.armed, isNull);
      expect(gear.state.countFor('gear_lure'), 1, reason: 'arming uses nothing up');
      await tester.tap(find.text('Aegis Shell'));
      await tester.pump();
      expect(armory, 1);
      expect(ads.shown, isEmpty, reason: 'never an ad without being asked');
      await settle(tester);
    });

    testWidgets('a free pick gives and arms the chosen gear, twice a day', (tester) async {
      await pump(tester, _sizes['phone']!, ArmGearSheet(onArmory: () {}));
      for (final name in ['Phase Cloak', 'Phase Cloak']) {
        await tester.tap(find.text('WATCH AN AD: FREE GEAR'));
        await tester.pump();
        expect(find.text('FREE'), findsNWidgets(8));
        await tester.tap(find.text(name).last);
        await tester.pump();
        await tester.pump();
      }
      expect(gear.state.countFor('gear_cloak'), 2);
      expect(gear.state.armed, 'gear_cloak');
      expect(ads.shown, [AdService.capFreeGear, AdService.capFreeGear]);
      expect(find.text('WATCH AN AD: FREE GEAR'), findsNothing);
      final saved = await tester.runAsync(() => db.storeDao.getPowerUpInventory());
      expect(saved, {'gear_cloak': 2});
      await settle(tester);
    });

    testWidgets('the offer shows up when an ad arrives', (tester) async {
      ads.ready = false;
      await pump(tester, _sizes['phone']!, ArmGearSheet(onArmory: () {}, freePick: true));
      expect(find.text('WATCH AN AD: FREE GEAR'), findsNothing);
      expect(find.text('FREE'), findsNothing);
      ads.setReady(true);
      await tester.pump();
      expect(find.text('FREE'), findsNWidgets(8));
      await settle(tester);
    });
  });

  for (final code in ['en', 'de', 'ru', 'ar']) {
    for (final MapEntry(key: name, value: size) in {..._sizes, 'ipad': const Size(1366, 1024)}.entries) {
      testWidgets('nothing overflows: $code on $name', (tester) async {
        await tester.runAsync(() => Tr.load(code));
        gear.grant('gear_afterburner', 3);
        gear.grant('gear_aegis', 12);
        gear.grant('gear_warp', 1);
        final text = code == 'en' ? 1.0 : 1.15;
        await pump(tester, size, ArmGearSheet(onArmory: () {}), textScale: text);
        await save(tester, 'gear_${name}_${code}_empty');
        gear.arm('gear_warp');
        await tester.pump(const Duration(seconds: 1));
        await save(tester, 'gear_${name}_$code');
        if (folder != null && code == 'en') {
          LcdPalette.use(LcdPalette.afterburn);
          boundary.currentContext!.findRenderObject()!.markNeedsPaint();
          LcdRepaint.all();
          await tester.pump();
          await save(tester, 'gear_${name}_afterburn');
          LcdPalette.use(LcdPalette.handset);
          LcdRepaint.all();
        }
        for (final g in PremiumPowerUpType.values) {
          expect(tester.getSize(find.text(g.displayName.tr).last).height, greaterThan(6));
        }
        await tester.pumpWidget(const SizedBox());
        await pump(tester, size, ArmGearSheet(onArmory: () {}, freePick: true), textScale: text);
        await save(tester, 'gear_${name}_${code}_free');

        for (final fromRun in [false, true]) {
          await tester.pumpWidget(const SizedBox());
          await pump(
            tester,
            size,
            CsScaffold(
              title: 'Settings',
              body: SettingsLayout(
                selected: 3,
                onSelect: (_) {},
                onBackToFlight: fromRun ? () {} : null,
                pane: CsScrollHint(
                  child: ListView(children: [
                    Builder(builder: (c) => Text('Visual'.tr, style: c.type.display(30, em: -.03, height: 1.05))),
                    for (var i = 0; i < 14; i++)
                      CsListRow(
                        title: 'Screen Shake',
                        subtitle: 'Jolt the view when you take hits, lose a ship, or down a boss',
                        trailing: CsSwitch(value: i.isEven, onChanged: (_) {}),
                      ),
                  ]),
                ),
              ),
            ),
            textScale: text,
          );
          await save(tester, 'settings_${name}_$code${fromRun ? '_run' : ''}');
          final keys = find.byType(CsNavKey);
          expect(keys, findsNWidgets(fromRun ? 10 : 9));
          for (var i = 0; i < (fromRun ? 10 : 9); i++) {
            final r = tester.getRect(keys.at(i));
            expect(tester.getSize(keys.at(i)).height, greaterThanOrEqualTo(44));
            expect(r.bottom, lessThanOrEqualTo(size.height), reason: 'the rail fits without scrolling');
          }
        }
        await settle(tester);
      });
    }
  }

  testWidgets('the "more" sign goes away at the end of the list', (tester) async {
    await pump(tester, _sizes['small']!, CsScrollHint(
      child: ListView(children: [for (var i = 0; i < 30; i++) CsListRow(title: 'Row $i')]),
    ));
    List<double> signs() => tester
        .widgetList<AnimatedOpacity>(
            find.descendant(of: find.byType(CsScrollHint), matching: find.byType(AnimatedOpacity)))
        .map((o) => o.opacity)
        .toList();
    expect(signs(), [0, 1]);
    await tester.drag(find.byType(ListView), const Offset(0, -200));
    await tester.pump(const Duration(seconds: 1));
    expect(signs(), [1, 1]);
    await tester.drag(find.byType(ListView), const Offset(0, -5000));
    await tester.pump(const Duration(seconds: 1));
    expect(signs(), [1, 0]);
  });

  testWidgets('no scrollbar on desktops either', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    await pump(tester, _sizes['phone']!, ListView(children: [for (var i = 0; i < 40; i++) Text('$i')]));
    final bars = find.byWidgetPredicate((w) => w is RawScrollbar || w is Scrollbar).evaluate().length;
    debugDefaultTargetPlatformOverride = null;
    expect(bars, 0);
  });

  test('no Scrollbar in lib/', () {
    final bar = RegExp(r'\b(Raw|Cupertino)?Scrollbar\s*\(');
    final found = [
      for (final f in Directory('lib').listSync(recursive: true).whereType<File>())
        if (f.path.endsWith('.dart') && bar.hasMatch(f.readAsStringSync())) f.path,
    ];
    expect(found, isEmpty);
  });

  testWidgets('short of credits: says how many, an ad covers it, then goes on', (tester) async {
    late BuildContext ctx;
    coins.pay(180);
    await pump(tester, _sizes['small']!, Builder(builder: (c) {
      ctx = c;
      return const SizedBox.expand();
    }));
    bool? result;
    var store = 0;
    Future<void> open() async {
      showNeedCredits(ctx,
              eyebrow: 'Hangar upgrade', itemName: 'Reinforced hull', cost: 200, placement: 'test',
              onGetCredits: () => store++)
          .then((v) => result = v);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    await open();
    expect(find.text('Need 20 more CR'), findsOneWidget);
    await save(tester, 'credits_small');
    await tester.tap(find.text('Watch an ad: +30 CR'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(coins.state.balance.total, 210);
    await tester.tap(find.text('CONTINUE'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(result, isTrue);
    expect(store, 0);
    await settle(tester);
  });
}
