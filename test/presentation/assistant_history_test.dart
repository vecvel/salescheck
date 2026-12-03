import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salescheck_ai/salescheck_ai.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vecvel_daily_sales/core/di/injection.dart';
import 'package:vecvel_daily_sales/core/network/preference_service.dart';
import 'package:vecvel_daily_sales/data/ai/ai_settings_store.dart';
import 'package:vecvel_daily_sales/domain/entities/assistant_chat.dart';
import 'package:vecvel_daily_sales/l10n/gen_l10n/app_localizations.dart';
import 'package:vecvel_daily_sales/presentation/assistant/assistant_controller.dart';
import 'package:vecvel_daily_sales/presentation/assistant/assistant_page.dart';
import 'package:vecvel_daily_sales/presentation/assistant/chats_page.dart';

import '../data/ai_settings_store_test.dart' show MemoryKeyStore;
import 'assistant_page_test.dart' show FakeSpeech, ScriptedModel;
import 'memory_chats.dart';

const _l10n = [
  AppLocalizations.delegate,
  GlobalMaterialLocalizations.delegate,
  GlobalWidgetsLocalizations.delegate,
  GlobalCupertinoLocalizations.delegate,
];

void main() {
  late AiSettingsStore store;
  late MemoryChats chats;
  final now = DateTime(2026, 11, 5, 18);

  setUp(() async {
    await sl.reset();
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    sl.registerLazySingleton(() => PreferenceService(prefs));
    store = AiSettingsStore(
      prefs,
      keys: MemoryKeyStore(),
      random: Random(5),
    );
    chats = MemoryChats();
  });

  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  Future<int> saveChat(
    String title, {
    String preview = '',
    required DateTime at,
    List<ChatEntry> entries = const [],
  }) => chats.saveChat(
    AssistantChat(
      title: title,
      preview: preview,
      createdAt: at,
      updatedAt: at,
      entriesJson: encodeEntries(
        entries.isEmpty ? [UserEntry(title), AssistantEntry(preview)] : entries,
      ),
      historyJson: '[]',
    ),
  );

  Future<void> pumpAssistant(
    WidgetTester tester, {
    Future<AiChatModel?> Function()? model,
  }) async {
    phone(tester);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: _l10n,
        supportedLocales: AppLocalizations.supportedLocales,
        home: AssistantPage(
          store: store,
          model: model,
          tools: () => const [],
          speech: FakeSpeech(),
          chats: chats,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> pumpChats(WidgetTester tester, {int? currentId}) async {
    phone(tester);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: _l10n,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ChatsPage(chats: chats, currentId: currentId, now: () => now),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder row(int id) => find.byKey(Key('chat-row-$id'));

  group('Chats list', () {
    testWidgets('newest first, with time, Yesterday or the date',
        (tester) async {
      await saveChat('Old one', preview: 'From March', at: DateTime(2025, 3, 2));
      final y = await saveChat('Dues', preview: 'Ritu owes ₹600.', at: now.subtract(const Duration(days: 1)));
      final t = await saveChat('Sales today', preview: '₹4,200 so far.', at: DateTime(2026, 11, 5, 9, 15));
      await pumpChats(tester, currentId: t);

      final ys = [
        for (final id in [t, y])
          tester.getTopLeft(row(id)).dy,
      ];
      expect(ys[0] < ys[1], isTrue);
      expect(find.textContaining(RegExp(r'^9:15\sAM$')), findsOneWidget);
      expect(find.text('Yesterday'), findsOneWidget);
      expect(find.text('2 Mar 2025'), findsOneWidget);
      expect(find.text('Ritu owes ₹600.'), findsOneWidget);
      // The chat on the Assistant screen is marked.
      expect(
        find.descendant(of: row(t), matching: find.byKey(const Key('chat-row-current'))),
        findsOneWidget,
      );
    });

    testWidgets('search filters by title and last line', (tester) async {
      await saveChat('Sales today', preview: '₹4,200', at: now);
      await saveChat('Dues', preview: 'Ritu owes ₹600.', at: now);
      await pumpChats(tester);

      await tester.enterText(find.byKey(const Key('chats-search')), 'ritu');
      await tester.pumpAndSettle();
      expect(find.text('Dues'), findsOneWidget);
      expect(find.text('Sales today'), findsNothing);

      await tester.enterText(find.byKey(const Key('chats-search')), 'zzz');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('chats-empty')), findsOneWidget);
    });

    testWidgets('no chats shows the graphic only', (tester) async {
      await pumpChats(tester);
      expect(find.byKey(const Key('chats-empty')), findsOneWidget);
      expect(find.byKey(const Key('chats-select')), findsNothing);
      expect(find.byKey(const Key('chats-search')), findsNothing);
    });

    testWidgets('long-press selects; Select all, then delete after asking',
        (tester) async {
      final a = await saveChat('A', at: now);
      final b = await saveChat('B', at: now.subtract(const Duration(minutes: 1)));
      final c = await saveChat('C', at: now.subtract(const Duration(minutes: 2)));
      await pumpChats(tester);

      await tester.longPress(row(b));
      await tester.pumpAndSettle();
      expect(find.text('1 selected'), findsOneWidget);
      await tester.tap(row(c));
      await tester.pumpAndSettle();
      expect(find.text('2 selected'), findsOneWidget);

      await tester.tap(find.byKey(const Key('chats-select-all')));
      await tester.pumpAndSettle();
      expect(find.text('3 selected'), findsOneWidget);
      expect(find.text('Deselect all'), findsOneWidget);
      await tester.tap(find.byKey(const Key('chats-select-all')));
      await tester.pumpAndSettle();
      expect(find.text('0 selected'), findsOneWidget);

      await tester.tap(row(a));
      await tester.tap(row(c));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chats-delete')));
      await tester.pumpAndSettle();
      expect(find.text('Delete 2 chats?'), findsOneWidget);

      // Cancel keeps everything.
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();
      expect(chats.rows.keys, unorderedEquals([a, b, c]));

      await tester.tap(find.byKey(const Key('chats-delete')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chats-delete-confirm')));
      await tester.pumpAndSettle();
      expect(chats.rows.keys, [b]);
      expect(find.text('Chats'), findsOneWidget); // out of selection
      expect(row(b), findsOneWidget);
    });

    testWidgets('Select, then back leaves selection instead of the page',
        (tester) async {
      await saveChat('A', at: now);
      await pumpChats(tester);
      await tester.tap(find.byKey(const Key('chats-select')));
      await tester.pumpAndSettle();
      expect(find.text('0 selected'), findsOneWidget);
      expect(find.byKey(const Key('chats-delete')), findsOneWidget);

      await tester.tap(find.byKey(const Key('chats-stop-selecting')));
      await tester.pumpAndSettle();
      expect(find.text('Chats'), findsOneWidget);
      expect(find.byKey(const Key('chats-delete')), findsNothing);
    });

    testWidgets('swipe a chat away to delete it', (tester) async {
      final a = await saveChat('A', at: now);
      final b = await saveChat('B', at: now.subtract(const Duration(minutes: 1)));
      await pumpChats(tester);

      await tester.drag(row(a), const Offset(-600, 0));
      await tester.pumpAndSettle();
      expect(find.text('Delete 1 chat?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('chats-delete-confirm')));
      await tester.pumpAndSettle();
      expect(chats.rows.keys, [b]);
      expect(row(a), findsNothing);
    });
  });

  group('Assistant screen', () {
    testWidgets('a reply is saved, and the chat reopens from Chats',
        (tester) async {
      final model = ScriptedModel([
        (_) => const AiReply(text: 'You sold ₹4,200.'),
      ]);
      await pumpAssistant(tester, model: () async => model);
      await tester.enterText(find.byKey(const Key('assistant-input')), 'Sales today?');
      await tester.pump();
      await tester.tap(find.byKey(const Key('assistant-send')));
      await tester.pumpAndSettle();
      expect(chats.rows, hasLength(1));

      // New chat clears the screen.
      await tester.tap(find.byKey(const Key('assistant-new-chat')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('assistant-empty')), findsOneWidget);

      await tester.tap(find.byKey(const Key('assistant-chats')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sales today?'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('assistant-messages')), findsOneWidget);
      expect(find.text('You sold ₹4,200.'), findsOneWidget);
    });

    testWidgets('a reopened change shows as expired', (tester) async {
      final id = await saveChat(
        'Ritu paid 600',
        at: now,
        entries: [
          const UserEntry('Ritu paid 600'),
          ProposalEntry([
            const AiProposal(
              call: AiToolCall(id: 'w', name: 'record_payment'),
              preview: AiPreview(title: 'Record payment', rows: [('Amount', '₹600')]),
            ),
          ]),
        ],
      );
      await pumpAssistant(tester);
      await tester.tap(find.byKey(const Key('assistant-chats')));
      await tester.pumpAndSettle();
      await tester.tap(row(id));
      await tester.pumpAndSettle();

      expect(find.text('Record payment'), findsOneWidget);
      expect(find.text('Expired: nothing was changed'), findsOneWidget);
      expect(find.byKey(const Key('assistant-confirm')), findsNothing);
      expect(
        tester.widget<TextField>(find.byKey(const Key('assistant-input'))).enabled,
        isTrue,
      );
    });

    testWidgets('deleting the open chat from the list starts afresh',
        (tester) async {
      final id = await saveChat('Dues', preview: 'Ritu owes ₹600.', at: now);
      await pumpAssistant(tester);
      await tester.tap(find.byKey(const Key('assistant-chats')));
      await tester.pumpAndSettle();
      await tester.tap(row(id));
      await tester.pumpAndSettle();
      expect(find.text('Ritu owes ₹600.'), findsOneWidget);

      await tester.tap(find.byKey(const Key('assistant-chats')));
      await tester.pumpAndSettle();
      await tester.longPress(row(id));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chats-delete')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chats-delete-confirm')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chats-back')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('assistant-empty')), findsOneWidget);
    });
  });

  group('Assistant settings', () {
    Future<void> openSettings(WidgetTester tester) async {
      await pumpAssistant(tester);
      await tester.tap(find.byKey(const Key('assistant-settings')));
      await tester.pumpAndSettle();
    }

    testWidgets('title, Your providers, history on by default',
        (tester) async {
      await openSettings(tester);
      expect(find.text('Assistant settings'), findsOneWidget);
      expect(find.text('Your providers'), findsOneWidget);
      expect(find.text('Keep chat history'), findsOneWidget);
      expect(store.settings.value.keepHistory, isTrue);
      // Nothing saved yet: no Delete all.
      expect(find.byKey(const Key('ai-history-delete-all')), findsNothing);
    });

    testWidgets('turning history off with no chats just stops saving',
        (tester) async {
      await openSettings(tester);
      await tester.tap(find.byKey(const Key('ai-keep-history')));
      await tester.pumpAndSettle();
      expect(store.settings.value.keepHistory, isFalse);
      expect(find.text('Stop saving chats?'), findsNothing);
      // With nothing saved, the Chats button goes away.
      await tester.tap(find.byKey(const Key('ai-provider-done')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('assistant-chats')), findsNothing);
    });

    testWidgets('turning history off asks about saved chats; Keep keeps them',
        (tester) async {
      await saveChat('A', at: now);
      await openSettings(tester);
      await tester.tap(find.byKey(const Key('ai-keep-history')));
      await tester.pumpAndSettle();
      expect(find.text('Stop saving chats?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('ai-history-keep-saved')));
      await tester.pumpAndSettle();
      expect(store.settings.value.keepHistory, isFalse);
      expect(chats.rows, hasLength(1));
      await tester.tap(find.byKey(const Key('ai-provider-done')));
      await tester.pumpAndSettle();
      // Saved chats stay reachable.
      expect(find.byKey(const Key('assistant-chats')), findsOneWidget);
    });

    testWidgets('…or deletes them', (tester) async {
      await saveChat('A', at: now);
      await saveChat('B', at: now);
      await openSettings(tester);
      await tester.tap(find.byKey(const Key('ai-keep-history')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('ai-history-delete-saved')));
      await tester.pumpAndSettle();
      expect(chats.rows, isEmpty);
      expect(find.byKey(const Key('ai-history-delete-all')), findsNothing);
    });

    testWidgets('Delete all chats asks first', (tester) async {
      await saveChat('A', at: now);
      await openSettings(tester);
      await tester.tap(find.byKey(const Key('ai-history-delete-all')));
      await tester.pumpAndSettle();
      expect(find.text('Delete all chats?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('ai-history-delete-all-confirm')));
      await tester.pumpAndSettle();
      expect(chats.rows, isEmpty);
      expect(store.settings.value.keepHistory, isTrue);
    });
  });
}
