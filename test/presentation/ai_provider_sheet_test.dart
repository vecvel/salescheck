import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salescheck_ai/salescheck_ai.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vecvel_daily_sales/data/ai/ai_settings_store.dart';
import 'package:vecvel_daily_sales/l10n/gen_l10n/app_localizations.dart';
import 'package:vecvel_daily_sales/presentation/assistant/assistant_page.dart';

import '../data/ai_settings_store_test.dart' show MemoryKeyStore;

/// Lists two models; the connection test calls ping when [tools] is true.
class FakeModel implements AiChatModel {
  final bool tools;
  final List<(AiProviderConfig, String)> builtWith;
  FakeModel({this.tools = true, required this.builtWith});

  @override
  Future<AiReply> complete(AiChatRequest request) async => tools
      ? const AiReply(
          toolCalls: [AiToolCall(id: 'p', name: 'ping', arguments: {'ok': true})],
          finish: AiFinish.toolCalls,
        )
      : const AiReply(text: 'pong');

  @override
  Future<List<String>> listModels() async => ['claude-big', 'claude-small'];
}

void main() {
  late AiSettingsStore store;
  late MemoryKeyStore keys;
  late List<(AiProviderConfig, String)> built;
  var tools = true;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    keys = MemoryKeyStore();
    store = AiSettingsStore(prefs, keys: keys, random: Random(2));
    built = [];
    tools = true;
  });

  Future<void> openSheet(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: AssistantPage(
        store: store,
        modelFactory: (config, key) {
          built.add((config, key));
          return FakeModel(tools: tools, builtWith: built);
        },
      ),
    ));
    await tester.tap(find.byKey(const Key('assistant-settings')));
    await tester.pumpAndSettle();
  }

  testWidgets('starts with no providers and an Add provider row',
      (tester) async {
    await openSheet(tester);
    expect(find.text('Assistant settings'), findsOneWidget);
    expect(find.text('Your providers'), findsOneWidget);
    expect(find.byKey(const Key('ai-provider-add')), findsOneWidget);

    await tester.tap(find.byKey(const Key('ai-provider-done')));
    await tester.pumpAndSettle();
    expect(find.text('Assistant settings'), findsNothing);
  });

  testWidgets('add Claude: validate, load a model, test, save', (tester) async {
    await openSheet(tester);
    await tester.tap(find.byKey(const Key('ai-provider-add')));
    await tester.pumpAndSettle();
    // The form opens over the list, so its title is there twice.
    expect(find.byKey(const Key('ai-provider-kind')), findsOneWidget);

    await tester.tap(find.byKey(const Key('ai-provider-kind')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ai-kind-claude')));
    await tester.pumpAndSettle();
    // Presets take their own name; only Custom asks for one.
    expect(find.byKey(const Key('ai-provider-name')), findsNothing);

    // Save with nothing filled in shows what's missing and saves nothing.
    await tester.tap(find.byKey(const Key('ai-provider-save')));
    await tester.pumpAndSettle();
    expect(find.text('Required'), findsNWidgets(2)); // key and model
    expect(store.settings.value.providers, isEmpty);

    await tester.enterText(find.byKey(const Key('ai-provider-key')), 'sk-ant-xyz');
    await tester.tap(find.byKey(const Key('ai-provider-load-models')));
    await tester.pumpAndSettle();
    expect(find.text('Choose a model'), findsOneWidget);
    await tester.tap(find.byKey(const Key('ai-model-claude-small')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byKey(const Key('ai-provider-model'))).controller!.text,
      'claude-small',
    );

    await tester.tap(find.byKey(const Key('ai-provider-test')));
    await tester.pumpAndSettle();
    expect(find.text("Connected. This model can use the assistant's actions."),
        findsOneWidget);
    expect(built.last.$1.kind, AiProviderKind.claude);
    expect(built.last.$1.baseUrl, 'https://api.anthropic.com');
    expect(built.last.$2, 'sk-ant-xyz');

    await tester.tap(find.byKey(const Key('ai-provider-save')));
    await tester.pumpAndSettle();

    final saved = store.settings.value.providers.single;
    expect(saved.kind, AiProviderKind.claude);
    expect(saved.name, 'Claude');
    expect(saved.model, 'claude-small');
    expect(keys.keys[saved.id], 'sk-ant-xyz');
    expect(store.settings.value.activeProviderId, saved.id);
    // Back on the list, the provider shows with its model.
    expect(find.text('Claude · claude-small'), findsOneWidget);
    expect(find.byKey(const Key('ai-provider-add')), findsOneWidget);
  });

  testWidgets('a model without tool calling gets a warning', (tester) async {
    tools = false;
    await openSheet(tester);
    await tester.tap(find.byKey(const Key('ai-provider-add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('ai-provider-key')), 'k');
    await tester.enterText(find.byKey(const Key('ai-provider-model')), 'tiny');
    await tester.tap(find.byKey(const Key('ai-provider-test')));
    await tester.pumpAndSettle();
    expect(find.textContaining("can't use the assistant's actions"), findsOneWidget);
  });

  testWidgets('custom needs a valid endpoint', (tester) async {
    await openSheet(tester);
    await tester.tap(find.byKey(const Key('ai-provider-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ai-provider-kind')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ai-kind-custom')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('ai-provider-name')), 'Mine');
    await tester.enterText(find.byKey(const Key('ai-provider-endpoint')), 'not a url');
    await tester.enterText(find.byKey(const Key('ai-provider-key')), 'k');
    await tester.enterText(find.byKey(const Key('ai-provider-model')), 'm');
    await tester.tap(find.byKey(const Key('ai-provider-save')));
    await tester.pumpAndSettle();
    expect(find.text('Enter a full address starting with https://'), findsOneWidget);
    expect(store.settings.value.providers, isEmpty);

    await tester.enterText(
        find.byKey(const Key('ai-provider-endpoint')), 'https://llm.example.com/v1');
    await tester.tap(find.byKey(const Key('ai-provider-save')));
    await tester.pumpAndSettle();
    final saved = store.settings.value.providers.single;
    expect(saved.kind, AiProviderKind.custom);
    expect(saved.baseUrl, 'https://llm.example.com/v1');
    expect(saved.name, 'Mine');
  });

  testWidgets('edit keeps the saved key; delete removes provider and key',
      (tester) async {
    await store.saveProvider(
      const AiProviderConfig(
        id: 'g1',
        kind: AiProviderKind.gemini,
        name: 'Gemini',
        baseUrl: 'https://generativelanguage.googleapis.com/v1beta',
        model: 'gemini-x',
      ),
      apiKey: 'g-key',
    );
    await store.setActive('g1');
    await openSheet(tester);

    await tester.tap(find.byKey(const Key('ai-provider-edit-g1')));
    await tester.pumpAndSettle();
    expect(find.text('Edit provider'), findsOneWidget);
    expect(find.text('Saved. Leave empty to keep it.'), findsOneWidget);
    // The provider can't be changed once saved: the field doesn't open.
    await tester.tap(find.byKey(const Key('ai-provider-kind')));
    await tester.pumpAndSettle();
    expect(find.text('Choose a provider'), findsNothing);

    await tester.enterText(find.byKey(const Key('ai-provider-model')), 'gemini-y');
    await tester.tap(find.byKey(const Key('ai-provider-save')));
    await tester.pumpAndSettle();
    expect(store.settings.value.providers.single.model, 'gemini-y');
    expect(keys.keys['g1'], 'g-key');

    await tester.tap(find.byKey(const Key('ai-provider-edit-g1')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('ai-provider-delete')));
    await tester.tap(find.byKey(const Key('ai-provider-delete')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ai-provider-delete-confirm')));
    await tester.pumpAndSettle();

    expect(store.settings.value.providers, isEmpty);
    expect(keys.keys, isEmpty);
    expect(store.settings.value.activeProviderId, isNull);
  });
}
