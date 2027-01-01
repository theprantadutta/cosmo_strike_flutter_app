// ignore_for_file: avoid_print
import 'dart:io';

import 'package:flutter/widgets.dart';

import '../l10n/tr.dart';
import '../router/app_router.dart';
import '../router/routes.dart';
import '../screens/flight_controls_screen.dart';
import '../theme/lcd_palette.dart';
import '../theme/lcd_repaint.dart';

/// Store screenshots in every language, hands-free. BUILD time only, like
/// `DemoMode`; never ship it. `tools/marketing/capture_tour.py` runs beside it
/// and saves a picture for every `[SHOT] language/name` line.
///
/// * `COSMO_SHOT_TOUR=menus`: walks the menu screens.
/// * `COSMO_SHOT_TOUR=flight` (with `COSMO_AUTOPILOT=true`): stops the
///   self-flying run every few seconds and shows that same moment in every
///   language, so all languages get the same picture.
/// * `COSMO_SHOT_TOUR=video` (with `COSMO_AUTOPILOT=true`): flies on without
///   stopping, changes the backlight every few seconds and logs every sound,
///   for `tools/marketing/make_preview.py`.
///
/// Language and backlight are only shown, never saved.
abstract final class ShotTour {
  static const String _kind = String.fromEnvironment('COSMO_SHOT_TOUR');
  static const bool enabled = _kind != '';
  static const bool menus = _kind == 'menus';
  static const bool flight = _kind == 'flight';
  static const bool video = _kind == 'video';

  /// Comma-separated codes; all by default.
  static const String _only = String.fromEnvironment('COSMO_SHOT_LANGUAGES');
  static List<String> get _languages =>
      _only.isEmpty ? Tr.languages.keys.toList() : _only.split(',');

  /// Comma-separated menu picture names to retake; all by default.
  static const String _onlyScreens = String.fromEnvironment('COSMO_SHOT_SCREENS');
  static bool _wanted(String name) =>
      _onlyScreens.isEmpty || _onlyScreens.split(',').contains(name);

  /// Overrides the player's backlight while the tour runs.
  static LcdPalette? palette;

  /// iOS simulator only: a file on the Mac where the script writes the name of
  /// the last saved picture (`<output folder>/ack`).
  static const String _ack = String.fromEnvironment('COSMO_SHOT_ACK');

  static const _hold = Duration(milliseconds: 2400);
  static const _backlights = {
    'handset': 'prismNoir',
    'afterburn': 'neonGrid',
    'graphite': 'monochrome',
    'contrast': 'highContrast',
    'crimson': 'crimson',
    'abyss': 'abyss',
    'ion': 'ion',
    'aurora': 'aurora',
    'solar': 'solar',
  };

  /// Raw name -> (backlight, route). The names are those of render_marketing.py.
  static const _screens = <String, (String, String)>{
    '06_controls': ('handset', 'controls'),
    '07_hangar': ('afterburn', AppRoutes.hangar),
    '09_liveries': ('afterburn', '${AppRoutes.store}?tab=2'),
    '10_campaign': ('handset', AppRoutes.levelSelect),
    '11_directives': ('afterburn', AppRoutes.dailyChallenges),
    '12_standings': ('handset', AppRoutes.leaderboard),
    'check_settings': ('handset', AppRoutes.settings),
    'check_profile': ('handset', AppRoutes.profile),
    'check_statistics': ('handset', AppRoutes.statistics),
    'check_menu': ('handset', AppRoutes.menu),
    'check_frontline': ('handset', AppRoutes.battlePass),
    'check_guide': ('handset', AppRoutes.instructions),
    'check_all_access': ('handset', AppRoutes.premiumBenefits),
  };

  static bool _running = false;

  static Future<void> _show(String language, String backlight) async {
    await Tr.load(language);
    palette = LcdPalette.byId(_backlights[backlight]!);
    LcdPalette.use(palette!);
    LcdRepaint.all();
  }

  static Future<void> _shoot(String name) async {
    final shot = '${Tr.language}/$name';
    print('[SHOT] $shot');
    if (_ack == '') return Future<void>.delayed(_hold);
    // Simulator: stay here until the script has saved this picture, however
    // slow the Mac is.
    final saved = File(_ack);
    for (var i = 0; i < 600; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      if (saved.existsSync() && saved.readAsStringSync() == shot) return;
    }
  }

  static Future<void> runMenus(BuildContext home) async {
    if (_running) return;
    _running = true;
    await Future<void>.delayed(const Duration(seconds: 6));
    for (final language in _languages) {
      for (final light in _backlights.keys) {
        if (!_wanted('home_$light')) continue;
        await _show(language, light);
        await Future<void>.delayed(const Duration(milliseconds: 900));
        await _shoot('home_$light');
      }
      for (final MapEntry(key: name, value: (light, route)) in _screens.entries) {
        if (!_wanted(name)) continue;
        await _show(language, light);
        if (!home.mounted) return;
        // The future ends when the screen closes, so it is not awaited.
        // ignore: unawaited_futures
        route == 'controls' ? FlightControlsScreen.open(home) : appRouter.push(route);
        await Future<void>.delayed(const Duration(milliseconds: 3200));
        await _shoot(name);
        if (!home.mounted) return;
        Navigator.of(home).popUntil((r) => r.isFirst);
        await Future<void>.delayed(const Duration(milliseconds: 700));
      }
    }
    print('[SHOT] done');
  }

  static Future<void> runVideo(bool Function() alive) async {
    const lights = ['handset', 'afterburn', 'abyss', 'crimson', 'ion', 'aurora', 'solar', 'graphite'];
    // Called from initState: repainting everything has to wait for the first frame.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    for (var i = 0; alive(); i++) {
      palette = LcdPalette.byId(_backlights[lights[i % lights.length]]!);
      LcdPalette.use(palette!);
      LcdRepaint.all();
      print('[LIGHT] ${lights[i % lights.length]} ${DateTime.now().millisecondsSinceEpoch}');
      await Future<void>.delayed(const Duration(milliseconds: 4500));
    }
  }

  static void logSound(String name) => print('[SFX] $name ${DateTime.now().millisecondsSinceEpoch}');

  /// The moment on screen now, in every language.
  static Future<void> cycle(String name, String backlight) async {
    for (final language in _languages) {
      await _show(language, backlight);
      await Future<void>.delayed(const Duration(milliseconds: 500));
      await _shoot('${name}_$backlight');
    }
  }
}
