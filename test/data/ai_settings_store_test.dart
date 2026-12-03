import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:salescheck_ai/salescheck_ai.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vecvel_daily_sales/data/ai/ai_settings_store.dart';

class MemoryKeyStore implements AiKeyStore {
  final Map<String, String> keys = {};

  @override
  Future<String?> read(String providerId) async => keys[providerId];

  @override
  Future<void> write(String providerId, String key) async =>
      keys[providerId] = key;

  @override
  Future<void> delete(String providerId) async => keys.remove(providerId);
}

AiProviderConfig provider(String id, AiProviderKind kind) => AiProviderConfig(
      id: id,
      kind: kind,
      name: AiProviderPreset.of(kind).label,
      baseUrl: AiProviderPreset.of(kind).baseUrl,
      model: 'model-$id',
    );

void main() {
  late SharedPreferences prefs;
  late MemoryKeyStore keys;

  Future<AiSettingsStore> store() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    keys = MemoryKeyStore();
    return AiSettingsStore(prefs, keys: keys, random: Random(1));
  }

  test('starts with no provider; install id is made once', () async {
    final s = await store();
    expect(s.settings.value.providers, isEmpty);
    expect(s.settings.value.activeProvider, isNull);
    final id = s.installId();
    expect(id, matches(RegExp(r'^[0-9a-f]{32}$')));
    expect(s.installId(), id);
  });

  test('saving a provider keeps the key out of preferences', () async {
    final s = await store();
    await s.saveProvider(provider('a', AiProviderKind.claude), apiKey: ' sk-ant-1 ');
    expect(keys.keys['a'], 'sk-ant-1');
    for (final k in prefs.getKeys()) {
      expect('${prefs.get(k)}', isNot(contains('sk-ant-1')), reason: k);
    }
    // The first saved provider becomes the active one.
    expect(s.settings.value.activeProviderId, 'a');

    // Saving again without a key keeps the stored key.
    await s.saveProvider(provider('a', AiProviderKind.claude).copyWith(name: 'Work'));
    expect(keys.keys['a'], 'sk-ant-1');
    expect(s.settings.value.providers.single.name, 'Work');
  });

  test('choosing a provider makes it the active one', () async {
    final s = await store();
    await s.saveProvider(provider('a', AiProviderKind.gemini), apiKey: 'k1');
    await s.saveProvider(provider('b', AiProviderKind.grok), apiKey: 'k2');
    expect(s.settings.value.activeProvider!.id, 'a');
    await s.setActive('b');
    expect(s.settings.value.activeProvider!.id, 'b');
  });

  test('deleting the active provider moves on, then leaves none',
      () async {
    final s = await store();
    await s.saveProvider(provider('a', AiProviderKind.gemini), apiKey: 'k1');
    await s.saveProvider(provider('b', AiProviderKind.grok), apiKey: 'k2');
    await s.setActive('a');

    await s.deleteProvider('a');
    expect(keys.keys.containsKey('a'), isFalse);
    expect(s.settings.value.activeProviderId, 'b');

    await s.deleteProvider('b');
    expect(s.settings.value.providers, isEmpty);
    expect(s.settings.value.activeProviderId, isNull);
  });

  test('activeModel needs a provider with a key', () async {
    final s = await store();
    expect(await s.activeModel(), isNull);

    await s.saveProvider(provider('c', AiProviderKind.claude), apiKey: 'k');
    expect(await s.activeModel(), isA<AnthropicModel>());
    keys.keys.remove('c');
    expect(await s.activeModel(), isNull);
  });

  test('a provider saved by an older version for the Salescheck AI is '
      'dropped', () async {
    SharedPreferences.setMockInitialValues({
      'ai_providers':
          '[{"id":"salescheck","kind":"salescheck","name":"Salescheck"}]',
    });
    final p = await SharedPreferences.getInstance();
    final s = AiSettingsStore(p, keys: MemoryKeyStore());
    expect(s.settings.value.providers, isEmpty);
    expect(await s.activeModel(), isNull);
  });

  test('a corrupt provider list reads as empty', () async {
    SharedPreferences.setMockInitialValues({'ai_providers': '{not json'});
    final p = await SharedPreferences.getInstance();
    final s = AiSettingsStore(p, keys: MemoryKeyStore());
    expect(s.settings.value.providers, isEmpty);
  });
}
