import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:cosmo_strike_flutter_app/presentation/bloc/premium/premium_state.dart';
import 'package:cosmo_strike_flutter_app/services/analytics/analytics_facade.dart';
import 'package:cosmo_strike_flutter_app/services/api_service.dart';
import 'package:cosmo_strike_flutter_app/services/preferences_service.dart';
import 'package:cosmo_strike_flutter_app/services/storage_service.dart';
import 'package:cosmo_strike_flutter_app/utils/constants.dart';
import 'package:cosmo_strike_flutter_app/widgets/theme_transition_system.dart';

import 'theme_state.dart';

export 'theme_state.dart';

/// Cubit for managing app theme state
class ThemeCubit extends Cubit<ThemeState> {
  final PreferencesService _preferencesService;

  /// Drift mirror for the SYNCED settings columns. PreferencesService
  /// stays the synchronous read store, but every theme/trail write also
  /// lands in the Drift GameSettings row so the value that rides
  /// /sync/settings is the user's real choice, not the default.
  final StorageService _storageService;
  final AnalyticsFacade _analytics;

  ThemeCubit(this._preferencesService, this._storageService, this._analytics)
      : super(ThemeState.initial());

  /// Initialize the theme cubit by loading saved preferences
  Future<void> initialize() async {
    if (state.status == ThemeStatus.ready) return;

    emit(state.copyWith(status: ThemeStatus.loading));

    try {
      await _preferencesService.initialize();

      final savedTheme = _preferencesService.selectedTheme;
      final trailEnabled = _preferencesService.trailSystemEnabled;

      emit(
        state.copyWith(
          status: ThemeStatus.ready,
          currentTheme: savedTheme,
          trailSystemEnabled: trailEnabled,
        ),
      );
      unawaited(_analytics.setBacklight(savedTheme.name));
    } catch (e) {
      // On error, use defaults and mark as ready
      emit(state.copyWith(status: ThemeStatus.ready));
    }
  }

  /// Set the current theme
  Future<void> setTheme(GameTheme theme) async {
    if (state.currentTheme == theme) return;

    emit(state.copyWith(currentTheme: theme));
    await _preferencesService.setTheme(theme);
    // Mirror into the Drift settings row so the synced theme_index
    // column carries the real choice (and enqueues the outbox push).
    unawaited(_storageService.saveSelectedTheme(theme));
    _analytics.trackThemeSelected(theme.name);
    unawaited(_analytics.setBacklight(theme.name));

    // Push the choice to the backend so it survives reinstall/device-switch.
    // Premium themes are the typical case worth syncing, but we sync all
    // applied themes (including free ones) for simplicity — the value is
    // tiny and the API call is fire-and-forget.
    unawaited(ApiService().setEquippedCosmetics(themeId: theme.name));
  }

  /// Apply a sector from the backend ONLY if the local choice is still the
  /// default (Prism Noir). Called by PremiumCubit during sync to restore
  /// the equipped sector after reinstall/device-switch without overriding
  /// a deliberate local pick. No backend push — the value came FROM there.
  /// Accepts pre-3.2 theme IDs (legacy-mapped by [GameTheme.fromId]).
  Future<void> applyEquippedThemeFromBackend(String themeName) async {
    if (state.currentTheme != GameTheme.prismNoir) return;
    final target = GameTheme.fromId(themeName);
    if (target == null || target == GameTheme.prismNoir) return;
    emit(state.copyWith(currentTheme: target));
    await _preferencesService.setTheme(target);
    // Keep the Drift mirror consistent (echoes a push of a value that
    // came FROM the backend — harmless and idempotent server-side).
    unawaited(_storageService.saveSelectedTheme(target));
  }

  /// Drop back to Prism Noir if the currently-applied premium sector is no
  /// longer in the user's owned set (refund / chargeback / sub lapse).
  /// Strike Command subscribers get all premium sectors implicitly, so this
  /// only fires for free-tier users with a previously-purchased sector that
  /// got revoked.
  Future<void> applyFallbackIfThemeRevoked(PremiumState premiumState) async {
    final current = state.currentTheme;
    if (!PremiumContent.isPremiumTheme(current)) return;
    if (premiumState.isThemeUnlocked(current)) return;
    emit(state.copyWith(currentTheme: GameTheme.prismNoir));
    await _preferencesService.setTheme(GameTheme.prismNoir);
    unawaited(_storageService.saveSelectedTheme(GameTheme.prismNoir));
  }

  /// Cycle to the next sector (only free sectors; premium sectors require
  /// explicit selection). High Contrast is excluded — it's opt-in via
  /// Settings, not part of the casual free rotation.
  void cycleTheme() {
    final themes = GameTheme.values
        .where((t) =>
            !PremiumContent.isPremiumTheme(t) && t != GameTheme.highContrast)
        .toList();
    if (themes.isEmpty) return;
    final currentIndex = themes.indexOf(state.currentTheme);
    final nextIndex = currentIndex == -1 ? 0 : (currentIndex + 1) % themes.length;
    setTheme(themes[nextIndex]);
  }

  /// Get the preferred transition type for a theme
  TransitionType getPreferredTransition(GameTheme theme) {
    return ThemeTransitionPresets.getPreferredTransition(theme);
  }

  /// Set trail system enabled/disabled
  Future<void> setTrailSystemEnabled(bool enabled) async {
    if (state.trailSystemEnabled == enabled) return;

    emit(state.copyWith(trailSystemEnabled: enabled));
    await _preferencesService.setTrailSystemEnabled(enabled);
    // Mirror into the synced Drift column (see _storageService docs).
    unawaited(_storageService.setTrailSystemEnabled(enabled));
  }

  /// Cloud-restore path (SyncEngine first-sign-in pull): the snapshot
  /// apply already wrote Drift, so this only updates state + the
  /// SharedPreferences mirror — no Drift write, no backend echo.
  Future<void> applyRestoredSettings({
    required GameTheme theme,
    required bool trailEnabled,
  }) async {
    emit(state.copyWith(currentTheme: theme, trailSystemEnabled: trailEnabled));
    await _preferencesService.setTheme(theme);
    await _preferencesService.setTrailSystemEnabled(trailEnabled);
  }

  /// Toggle trail system
  Future<void> toggleTrailSystem() async {
    await setTrailSystemEnabled(!state.trailSystemEnabled);
  }
}
