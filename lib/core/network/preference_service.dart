import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/entities/product_entity.dart';
import '../../domain/entities/stock_settings.dart';

class PreferenceService {
  final SharedPreferences _prefs;

  PreferenceService(this._prefs);

  static const String _currencyKey = 'currency';
  static const String _autoSyncIntervalKey = 'auto_sync_interval'; // 'off', 'daily', 'weekly', 'monthly'
  static const String _languageKey = 'app_language';
  static const String _isFirstLaunchKey = 'is_first_launch';
  static const String _lastSyncTimeKey = 'last_sync_time';
  static const String _numberFormatKey = 'number_format'; // 'indian' (K, L, Cr), 'international' (K, M, B)
  static const String _stockRuleKey = 'stock_default_rule'; // 'allow' | 'block'
  static const String _stockLowKey = 'stock_default_low_threshold';
  static const String _stockReserveKey = 'stock_default_reserve';
  static const String _stockShowHomeKey = 'stock_show_low_on_home';
  static const String _stockTrackDefaultKey = 'stock_track_by_default';
  static const String _productsHintSeenKey = 'products_hint_seen';

  ValueNotifier<StockSettings>? _stockSettingsNotifier;

  String getCurrency() {
    return _prefs.getString(_currencyKey) ?? 'INR';
  }

  Future<void> setCurrency(String currency) async {
    await _prefs.setString(_currencyKey, currency);
  }

  String getNumberFormat() {
    return _prefs.getString(_numberFormatKey) ?? 'indian';
  }

  Future<void> setNumberFormat(String format) async {
    await _prefs.setString(_numberFormatKey, format);
  }

  String getLanguageCode() {
    return _prefs.getString(_languageKey) ?? 'en';
  }

  Future<void> setLanguageCode(String languageCode) async {
    await _prefs.setString(_languageKey, languageCode);
  }

  bool isFirstLaunch() {
    return _prefs.getBool(_isFirstLaunchKey) ?? true;
  }

  Future<void> setFirstLaunchCompleted() async {
    await _prefs.setBool(_isFirstLaunchKey, false);
  }

  String getAutoSyncInterval() {
    return _prefs.getString(_autoSyncIntervalKey) ?? 'off';
  }

  Future<void> setAutoSyncInterval(String interval) async {
    await _prefs.setString(_autoSyncIntervalKey, interval);
  }

  DateTime? getLastSyncTime() {
    final timestamp = _prefs.getInt(_lastSyncTimeKey);
    return timestamp != null ? DateTime.fromMillisecondsSinceEpoch(timestamp) : null;
  }

  Future<void> setLastSyncTime(DateTime time) async {
    await _prefs.setInt(_lastSyncTimeKey, time.millisecondsSinceEpoch);
  }

  // Stock settings (Products tab only)

  StockSettings getStockSettings() {
    const d = StockSettings();
    return StockSettings(
      defaultRule: _prefs.getString(_stockRuleKey) == 'block'
          ? OutOfStockRule.block
          : OutOfStockRule.allow,
      defaultLowThreshold: _prefs.getDouble(_stockLowKey) ?? d.defaultLowThreshold,
      defaultReserve: _prefs.getDouble(_stockReserveKey) ?? d.defaultReserve,
      showLowStockOnHome: _prefs.getBool(_stockShowHomeKey) ?? d.showLowStockOnHome,
      trackStockByDefault: _prefs.getBool(_stockTrackDefaultKey) ?? d.trackStockByDefault,
    );
  }

  Future<void> setStockSettings(StockSettings settings) async {
    await _prefs.setString(
      _stockRuleKey,
      settings.defaultRule == OutOfStockRule.block ? 'block' : 'allow',
    );
    await _prefs.setDouble(_stockLowKey, settings.defaultLowThreshold);
    await _prefs.setDouble(_stockReserveKey, settings.defaultReserve);
    await _prefs.setBool(_stockShowHomeKey, settings.showLowStockOnHome);
    await _prefs.setBool(_stockTrackDefaultKey, settings.trackStockByDefault);
    _stockSettingsNotifier?.value = getStockSettings();
  }

  /// Notifies when [setStockSettings] saves new values (e.g. so Home can
  /// show or hide the low-stock card without a restart).
  ValueListenable<StockSettings> get stockSettingsListenable =>
      _stockSettingsNotifier ??= ValueNotifier(getStockSettings());

  /// The shop's own preferences, for a backup file. Device state (first
  /// launch, last sync, auto-sync, hints seen) stays on the device.
  static const _backupKeys = [
    _currencyKey,
    _numberFormatKey,
    _languageKey,
    _stockRuleKey,
    _stockLowKey,
    _stockReserveKey,
    _stockShowHomeKey,
    _stockTrackDefaultKey,
  ];

  Map<String, Object> backupSettings() => {
        for (final key in _backupKeys)
          if (_prefs.get(key) case final Object value) key: value,
      };

  /// Applies preferences read from a backup. One the backup doesn't have was
  /// at its default there, so it goes back to its default here. Values of an
  /// unexpected type are skipped.
  Future<void> restoreBackupSettings(Map<String, Object?> values) async {
    for (final key in _backupKeys) {
      switch (values[key]) {
        case null:
          await _prefs.remove(key);
        case final String v:
          await _prefs.setString(key, v);
        case final bool v:
          await _prefs.setBool(key, v);
        case final int v when key == _stockLowKey || key == _stockReserveKey:
          await _prefs.setDouble(key, v.toDouble());
        case final double v:
          await _prefs.setDouble(key, v);
      }
    }
    _stockSettingsNotifier?.value = getStockSettings();
  }

  bool get productsHintSeen => _prefs.getBool(_productsHintSeenKey) ?? false;

  Future<void> setProductsHintSeen() async {
    await _prefs.setBool(_productsHintSeenKey, true);
  }
}
