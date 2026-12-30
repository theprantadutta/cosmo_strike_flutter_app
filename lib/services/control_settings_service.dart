import 'dart:async';
import 'package:get_it/get_it.dart';
import 'package:cosmo_strike_flutter_app/services/analytics/analytics_facade.dart';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/control_settings.dart';
import '../utils/constants.dart';
import '../utils/logger.dart';

/// Holds [ControlSettings] for this device and tells a running game when they
/// change. SharedPreferences, not Drift: pads are per device, never synced.
///
/// Until the player picks something here, the old synced D-pad setting decides
/// (so nobody's controls change with the update).
class ControlSettingsService extends ValueNotifier<ControlSettings> {
  ControlSettingsService._() : super(const ControlSettings());
  static final ControlSettingsService instance = ControlSettingsService._();

  static const _key = 'control_settings_v1';
  static const _offeredKey = 'control_picker_offered';

  bool _chosen = false;
  bool _offered = false;

  /// The player picked controls on this device.
  bool get chosen => _chosen;

  /// The picker after the first run is due only once, and never for someone
  /// who already chose.
  bool get pickerDue => !_chosen && !_offered;

  Future<void> load({
    required bool legacyDPad,
    required DPadPosition legacyPosition,
  }) async {
    var next = ControlSettings.fromLegacy(
        dPadEnabled: legacyDPad, position: legacyPosition);
    _chosen = false;
    _offered = legacyDPad;
    try {
      final prefs = await SharedPreferences.getInstance();
      _offered = _offered || (prefs.getBool(_offeredKey) ?? false);
      final saved = prefs.getString(_key);
      if (saved != null) {
        next = ControlSettings.fromJson(
            jsonDecode(saved) as Map<String, dynamic>);
        _chosen = true;
      }
    } catch (e) {
      AppLogger.error('Control settings load failed', e);
    }
    value = next;
    _report();
  }

  void _report() {
    if (GetIt.I.isRegistered<AnalyticsFacade>()) {
      unawaited(GetIt.I<AnalyticsFacade>().setControls(value.scheme.name));
    }
  }

  Future<void> save(ControlSettings next) async {
    value = next;
    _chosen = true;
    _report();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, jsonEncode(next.toJson()));
    } catch (e) {
      AppLogger.error('Control settings save failed', e);
    }
  }

  Future<void> markPickerOffered() async {
    _offered = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_offeredKey, true);
    } catch (_) {}
  }
}
