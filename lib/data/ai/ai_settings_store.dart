import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:salescheck_ai/salescheck_ai.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Where API keys live. The real one is the Keychain / Keystore; tests use
/// a map.
abstract interface class AiKeyStore {
  Future<String?> read(String providerId);
  Future<void> write(String providerId, String key);
  Future<void> delete(String providerId);
}

class SecureAiKeyStore implements AiKeyStore {
  final FlutterSecureStorage _storage;
  SecureAiKeyStore([FlutterSecureStorage? storage])
    : _storage =
          storage ??
          // On the Mac the login keychain: the data protection keychain
          // needs a keychain-sharing entitlement tied to a signing team.
          const FlutterSecureStorage(
            mOptions: MacOsOptions(usesDataProtectionKeychain: false),
          );

  static String _name(String providerId) => 'ai_api_key_$providerId';

  /// A key that can't be decrypted (e.g. storage copied from another
  /// phone) reads as missing, so the user is asked for it again instead
  /// of the app failing.
  @override
  Future<String?> read(String providerId) async {
    try {
      return await _storage.read(key: _name(providerId));
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String providerId, String key) =>
      _storage.write(key: _name(providerId), value: key);

  @override
  Future<void> delete(String providerId) =>
      _storage.delete(key: _name(providerId));
}

/// The assistant's provider choice.
@immutable
class AiSettings {
  /// The user's own provider the assistant uses, one of [providers].
  final String? activeProviderId;
  final List<AiProviderConfig> providers;

  /// Save chats on this phone so they can be reopened from Chats.
  final bool keepHistory;

  const AiSettings({
    this.activeProviderId,
    this.providers = const [],
    this.keepHistory = true,
  });

  AiProviderConfig? get activeProvider {
    for (final p in providers) {
      if (p.id == activeProviderId) return p;
    }
    return null;
  }
}

/// Saves the provider list and choice in preferences, and API keys in
/// secure storage. Keys never go into preferences, logs or backups.
class AiSettingsStore {
  static const _activeKey = 'ai_active_provider';
  static const _providersKey = 'ai_providers';
  static const _installIdKey = 'ai_install_id';
  static const _keepHistoryKey = 'ai_keep_history';

  final SharedPreferences _prefs;
  final AiKeyStore _keys;
  final Random _random;

  late final ValueNotifier<AiSettings> settings = ValueNotifier(_load());

  AiSettingsStore(
    this._prefs, {
    AiKeyStore? keys,
    Random? random,
  }) : _keys = keys ?? SecureAiKeyStore(),
       _random = random ?? Random.secure();

  /// A random id for this install, made once. RevenueCat uses it to tell
  /// installs apart; it identifies no person.
  String installId() {
    final existing = _prefs.getString(_installIdKey);
    if (existing != null && existing.length >= 32) return existing;
    final id = _hex(16);
    _prefs.setString(_installIdKey, id);
    return id;
  }

  /// A new provider id, used as the secure-storage name of its key.
  String newProviderId() => _hex(8);

  Future<String?> readKey(String providerId) => _keys.read(providerId);

  Future<void> setKeepHistory(bool value) async {
    await _prefs.setBool(_keepHistoryKey, value);
    _emit();
  }

  /// Makes [providerId] the active one.
  Future<void> setActive(String providerId) async {
    await _prefs.setString(_activeKey, providerId);
    _emit();
  }

  /// Adds or replaces [config]. A non-null [apiKey] replaces the stored
  /// key. The first saved provider becomes the active one.
  Future<void> saveProvider(AiProviderConfig config, {String? apiKey}) async {
    final list = [...settings.value.providers];
    final at = list.indexWhere((p) => p.id == config.id);
    if (at >= 0) {
      list[at] = config;
    } else {
      list.add(config);
    }
    if (apiKey != null) await _keys.write(config.id, apiKey.trim());
    await _saveList(list);
    if (settings.value.activeProviderId == null ||
        settings.value.activeProvider == null) {
      await _prefs.setString(_activeKey, config.id);
    }
    _emit();
  }

  /// Removes the provider and its key. If it was active, the next saved one
  /// takes over; with none left, the assistant is not set up.
  Future<void> deleteProvider(String providerId) async {
    final list = [
      for (final p in settings.value.providers)
        if (p.id != providerId) p,
    ];
    await _keys.delete(providerId);
    await _saveList(list);
    if (_prefs.getString(_activeKey) == providerId) {
      if (list.isEmpty) {
        await _prefs.remove(_activeKey);
      } else {
        await _prefs.setString(_activeKey, list.first.id);
      }
    }
    _emit();
  }

  /// The chat model the assistant should use now, or null when nothing
  /// usable is set up (no provider, or the chosen one has no key).
  Future<AiChatModel?> activeModel() async {
    final provider = settings.value.activeProvider;
    if (provider == null) return null;
    final key = await _keys.read(provider.id);
    if (key == null || key.isEmpty) return null;
    return buildChatModel(provider, apiKey: key);
  }

  Future<void> _saveList(List<AiProviderConfig> list) => _prefs.setString(
    _providersKey,
    jsonEncode([for (final p in list) p.toJson()]),
  );

  void _emit() => settings.value = _load();

  AiSettings _load() {
    final providers = <AiProviderConfig>[];
    final raw = _prefs.getString(_providersKey);
    if (raw != null) {
      try {
        final list = jsonDecode(raw);
        if (list is List) {
          for (final item in list) {
            final config = AiProviderConfig.fromJson(item);
            if (config != null) providers.add(config);
          }
        }
      } on FormatException {
        // A corrupt list reads as empty; the user can add providers again.
      }
    }
    return AiSettings(
      activeProviderId: _prefs.getString(_activeKey),
      providers: List.unmodifiable(providers),
      keepHistory: _prefs.getBool(_keepHistoryKey) ?? true,
    );
  }

  String _hex(int bytes) => [
    for (var i = 0; i < bytes; i++)
      _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
}
