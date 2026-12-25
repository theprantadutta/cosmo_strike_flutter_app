import 'package:get_it/get_it.dart';

// Database
import 'package:cosmo_strike_flutter_app/data/database/app_database.dart';

// Services
import 'package:cosmo_strike_flutter_app/services/analytics/analytics_facade.dart';
import 'package:cosmo_strike_flutter_app/services/analytics/analytics_gate.dart';
import 'package:cosmo_strike_flutter_app/services/api_service.dart';
import 'package:cosmo_strike_flutter_app/services/offline_cache_service.dart';
import 'package:cosmo_strike_flutter_app/services/connectivity_service.dart';
import 'package:cosmo_strike_flutter_app/services/audio_service.dart';
import 'package:cosmo_strike_flutter_app/services/haptic_service.dart';
import 'package:cosmo_strike_flutter_app/services/preferences_service.dart';
import 'package:cosmo_strike_flutter_app/services/storage_service.dart';
import 'package:cosmo_strike_flutter_app/services/unified_user_service.dart';
import 'package:cosmo_strike_flutter_app/services/achievement_service.dart';
import 'package:cosmo_strike_flutter_app/services/statistics_service.dart';
import 'package:cosmo_strike_flutter_app/services/progression_service.dart';
import 'package:cosmo_strike_flutter_app/services/ads/ad_service.dart';
import 'package:cosmo_strike_flutter_app/services/purchase_service.dart';
import 'package:cosmo_strike_flutter_app/services/app_data_cache.dart';
import 'package:cosmo_strike_flutter_app/services/review_service.dart';
import 'package:cosmo_strike_flutter_app/services/sync/sync_engine.dart';

// Core
import 'package:cosmo_strike_flutter_app/core/network/network_info.dart';

// Data Sources
import 'package:cosmo_strike_flutter_app/data/datasources/local/cache_datasource.dart';
import 'package:cosmo_strike_flutter_app/data/datasources/remote/api_datasource.dart';

// Cubits
import 'package:cosmo_strike_flutter_app/presentation/bloc/theme/theme_cubit.dart';
import 'package:cosmo_strike_flutter_app/presentation/bloc/auth/auth_cubit.dart';
import 'package:cosmo_strike_flutter_app/presentation/bloc/coins/coins_cubit.dart';
import 'package:cosmo_strike_flutter_app/presentation/bloc/game/game_settings_cubit.dart';
import 'package:cosmo_strike_flutter_app/presentation/bloc/tournament/tournament_context_cubit.dart';
import 'package:cosmo_strike_flutter_app/presentation/bloc/premium/premium_cubit.dart';
import 'package:cosmo_strike_flutter_app/presentation/bloc/premium/battle_pass_cubit.dart';
import 'package:cosmo_strike_flutter_app/presentation/bloc/power_up/power_up_cubit.dart';
import 'package:cosmo_strike_flutter_app/services/rebrand/legacy_achievement_migration.dart';
import 'package:cosmo_strike_flutter_app/services/rebrand/legacy_catalog_migration.dart';
import 'package:cosmo_strike_flutter_app/services/rebrand/legacy_mode_migration.dart';
import 'package:cosmo_strike_flutter_app/services/level_pack_service.dart';
import 'package:cosmo_strike_flutter_app/services/run_checkpoint.dart';

/// Global GetIt instance for dependency injection
final getIt = GetIt.instance;

/// Initialize all dependencies
/// Call this in main() before runApp()
Future<void> configureDependencies() async {
  // ==================== Database ====================
  // Register AppDatabase as a singleton (created once, used everywhere)
  final database = AppDatabase();
  getIt.registerSingleton<AppDatabase>(database);

  // Initialize database defaults
  await database.initializeDefaults();

  // Levels 13+ already downloaded to this device (small local files).
  final levelPacks = LevelPackService(database.stageProgressDao);
  getIt.registerSingleton<LevelPackService>(levelPacks);
  await levelPacks.loadInstalled();

  // ==================== External Services ====================
  // These are services that already exist and have their own singleton patterns
  // We register them so other dependencies can use DI

  getIt.registerLazySingleton<ApiService>(() => ApiService());

  // OfflineCacheService needs database initialization
  getIt.registerLazySingleton<OfflineCacheService>(() {
    final service = OfflineCacheService();
    service.initializeWithDatabase(getIt<AppDatabase>());
    return service;
  });

  getIt.registerLazySingleton<ConnectivityService>(() => ConnectivityService());
  getIt.registerLazySingleton<AudioService>(() => AudioService());
  getIt.registerLazySingleton<HapticService>(() => HapticService());
  getIt.registerLazySingleton<PreferencesService>(() => PreferencesService());

  // StorageService needs database initialization
  getIt.registerLazySingleton<StorageService>(() {
    final service = StorageService();
    service.initialize(getIt<AppDatabase>());
    return service;
  });

  getIt.registerLazySingleton<UnifiedUserService>(() => UnifiedUserService());
  getIt.registerLazySingleton<AchievementService>(() => AchievementService());
  getIt.registerLazySingleton<StatisticsService>(() => StatisticsService());
  getIt.registerLazySingleton<ProgressionService>(() => ProgressionService());
  getIt.registerLazySingleton<AdService>(() => AdService());
  getIt.registerLazySingleton<PurchaseService>(() => PurchaseService());
  getIt.registerLazySingleton<AppDataCache>(() => AppDataCache());
  getIt.registerLazySingleton<ReviewService>(
    () => ReviewService(analytics: getIt<AnalyticsFacade>()),
  );

  // ==================== Analytics ====================
  // Debug and DemoMode (autopilot/profiling) builds never hit production
  // Firebase Analytics — they log locally only (AnalyticsGate).
  getIt.registerLazySingleton<AnalyticsFacade>(
    () => AnalyticsFacade(AnalyticsGate.buildClients()),
  );

  // ==================== Core ====================

  getIt.registerLazySingleton<NetworkInfo>(
    () => NetworkInfoImpl(getIt<ConnectivityService>()),
  );

  // ==================== Data Sources ====================

  getIt.registerLazySingleton<CacheDataSource>(
    () => CacheDataSource(getIt<OfflineCacheService>()),
  );

  getIt.registerLazySingleton<ApiDataSource>(
    () => ApiDataSource(getIt<ApiService>()),
  );

  // ==================== Cubits ====================
  // Cubits are registered as factories (new instance each time)
  // This ensures fresh state when navigating to new screens

  getIt.registerLazySingleton<ThemeCubit>(
    () => ThemeCubit(
      getIt<PreferencesService>(),
      getIt<StorageService>(),
      getIt<AnalyticsFacade>(),
    ),
  );

  getIt.registerFactory<AuthCubit>(
    () => AuthCubit(getIt<UnifiedUserService>(), getIt<AnalyticsFacade>()),
  );

  getIt.registerLazySingleton<GameSettingsCubit>(
    () => GameSettingsCubit(getIt<StorageService>()),
  );

  // Register CoinsCubit as singleton so it can be shared across game sessions
  getIt.registerLazySingleton<CoinsCubit>(() => CoinsCubit());

  // Cross-screen tournament context for Flame runs (set by the tournament
  // detail screen, consumed by pre-game loading + gameplay).
  getIt.registerLazySingleton<TournamentContextCubit>(
    () => TournamentContextCubit(),
  );

  getIt.registerLazySingleton<PremiumCubit>(
    () => PremiumCubit(
      purchaseService: getIt<PurchaseService>(),
      storageService: getIt<StorageService>(),
      coinsCubit: getIt<CoinsCubit>(),
      analytics: getIt<AnalyticsFacade>(),
    ),
  );

  getIt.registerLazySingleton<BattlePassCubit>(
    () => BattlePassCubit(
      storageService: getIt<StorageService>(),
      premiumCubit: getIt<PremiumCubit>(),
      analytics: getIt<AnalyticsFacade>(),
      progressionService: getIt<ProgressionService>(),
    ),
  );

  getIt.registerLazySingleton<PowerUpCubit>(() => PowerUpCubit());

  // ==================== Sync ====================
  // SyncEngine owns the outbox drain (Drift SyncQueue → backend
  // batch endpoints). Registered as a lazy singleton; `initialize`
  // is kicked off from main.dart after the DB is ready.
  getIt.registerLazySingleton<SyncEngine>(() => SyncEngine());

  // ==================== 3.2 rebrand data migrations ====================
  // One-time, idempotent rewrites of legacy (pre-3.2) mode, cosmetic,
  // sector, gear and achievement IDs in Drift + prefs. Every registration
  // above is lazy, so this runs before any cubit, service or the SyncEngine
  // reads the data or pushes it. OfflineCacheService is resolved first so
  // the achievement migration can drop its progress cache.
  getIt<OfflineCacheService>();
  await migrateLegacyModes(database);
  await migrateLegacyCatalog(database);
  await migrateLegacyAchievements(database);

  // A run backgrounded and then killed parked its aborted score instead of
  // queueing it (see RunCheckpoint) — queue it now, before the SyncEngine's
  // first drain and before any new run starts.
  await RunCheckpoint.recoverPending(
    (key, payload) => database.enqueueSyncOutbox(
      dataType: SyncDataType.gameScore,
      entityKey: key,
      priority: 1,
      payload: payload,
    ),
  );
}

/// Reset all dependencies (useful for testing)
Future<void> resetDependencies() async {
  await getIt.reset();
}

/// Check if dependencies are registered
bool get dependenciesRegistered => getIt.isRegistered<ApiService>();
