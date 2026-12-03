import 'package:drift/drift.dart';
import '../../domain/repositories/settings_repository.dart';
import '../datasources/local/app_database.dart';

class SettingsRepositoryImpl implements SettingsRepository {
  final AppDatabase _db;

  SettingsRepositoryImpl(this._db);

  @override
  Future<Setting?> getSettings() {
    return _db.getSettings();
  }

  @override
  Future<void> saveSettings({String? shopOwnerName, String? businessName}) async {
    final current = await _db.getSettings();
    await _db.upsertSettings(
      SettingsCompanion(
        id: Value(current?.id ?? 1),
        shopOwnerName: Value(shopOwnerName ?? current?.shopOwnerName),
        businessName: Value(businessName ?? current?.businessName),
      ),
    );
  }
}
