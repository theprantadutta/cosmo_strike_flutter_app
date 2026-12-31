import 'package:cosmo_strike_flutter_app/data/database/app_database.dart';
import 'package:cosmo_strike_flutter_app/presentation/bloc/power_up/power_up_cubit.dart';
import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('armed gear stays armed when the list reloads, unless it is gone', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    final db = AppDatabase.forTesting(DatabaseConnection(NativeDatabase.memory()));
    GetIt.I.registerSingleton<AppDatabase>(db);
    final cubit = PowerUpCubit();
    addTearDown(() async {
      await cubit.close();
      await db.close();
      await GetIt.I.reset();
    });

    await db.storeDao.savePowerUpInventory({'gear_bounty': 1});
    await cubit.loadInventory();
    cubit.arm('gear_bounty');
    await cubit.loadInventory();
    expect(cubit.state.armed, 'gear_bounty');

    await db.storeDao.savePowerUpInventory({'gear_lure': 1});
    await cubit.loadInventory();
    expect(cubit.state.armed, isNull);
  });
}
