import '../../data/datasources/local/app_database.dart';

abstract class SettingsRepository {
  Future<Setting?> getSettings();
  Future<void> saveSettings({String? shopOwnerName, String? businessName});
}
