import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vecvel_daily_sales/domain/premium/premium.dart';
import 'package:salescheck_ai/salescheck_ai.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vecvel_daily_sales/core/di/injection.dart';
import 'package:vecvel_daily_sales/core/network/preference_service.dart';
import 'package:vecvel_daily_sales/data/ai/ai_settings_store.dart';
import 'package:vecvel_daily_sales/data/ai/export/export_sink.dart';
import 'package:vecvel_daily_sales/domain/entities/assistant_chat.dart';
import 'package:vecvel_daily_sales/presentation/assistant/assistant_controller.dart';
import 'package:vecvel_daily_sales/l10n/gen_l10n/app_localizations.dart';
import 'package:vecvel_daily_sales/presentation/assistant/assistant_page.dart';
import 'package:vecvel_daily_sales/presentation/assistant/assistant_speech.dart';

import '../data/ai_settings_store_test.dart' show MemoryKeyStore;
import 'fake_premium.dart';
import 'memory_chats.dart';

/// Answers from a script; each step sees the request.
class ScriptedModel implements AiChatModel {
  final List<AiReply Function(AiChatRequest)> steps;
  final List<AiChatRequest> requests = [];
  ScriptedModel(this.steps);

  @override
  Future<AiReply> complete(AiChatRequest request) async {
    requests.add(request);
    return steps.removeAt(0)(request);
  }

  @override
  Future<List<String>> listModels() async => const [];
}

class DuesTool extends AiTool {
  @override
  AiToolSpec get spec =>
      const AiToolSpec(name: 'customer_dues', description: 'Dues.');
  @override
  AiToolKind get kind => AiToolKind.read;
  @override
  Future<Object?> run(Map<String, Object?> args) async => {'due': 600};
}

class PaymentTool extends AiTool {
  final List<Map<String, Object?>> saved = [];
  @override
  AiToolSpec get spec =>
      const AiToolSpec(name: 'record_payment', description: 'Payment.');
  @override
  AiToolKind get kind => AiToolKind.write;
  @override
  Future<AiPreview> preview(Map<String, Object?> args) async => AiPreview(
    title: 'Record payment',
    rows: [('Customer', 'Ritu'), ('Amount', '₹${args['amount']}')],
    warning: 'Clears the full due',
  );
  @override
  Future<Object?> run(Map<String, Object?> args) async {
    saved.add(args);
    return {'ok': true};
  }
}

class FakeSpeech implements AssistantSpeech {
  SpeechProblem? problem;
  String spoken = '';
  String? localeAsked;
  FakeSpeech({this.problem});

  @override
  Future<SpeechProblem?> prepare() async => problem;

  @override
  Future<String?> localeFor(String languageCode) async {
    localeAsked = languageCode;
    return '${languageCode}_IN';
  }

  @override
  Future<void> listen({
    required String? localeId,
    required void Function(String text, bool done) onText,
    required void Function() onStopped,
  }) async {
    onText(spoken.split(' ').first, false);
    onText(spoken, true);
    onStopped();
  }

  @override
  Future<void> stop() async {}
}

void main() {
  late AiSettingsStore store;

  setUp(() async {
    await sl.reset();
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    sl.registerLazySingleton(() => PreferenceService(prefs));
    store = AiSettingsStore(
      prefs,
      keys: MemoryKeyStore(),
      random: Random(3),
    );
  });

  Future<void> pump(
    WidgetTester tester, {
    Future<AiChatModel?> Function()? model,
    List<AiTool> tools = const [],
    AssistantSpeech? speech,
    PremiumService? premium,
    MemoryChats? chats,
    FileShare? shareFile,
    Future<Directory> Function()? documents,
  }) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: AssistantPage(
          store: store,
          model: model,
          tools: () => tools,
          speech: speech ?? FakeSpeech(),
          premium: premium,
          chats: chats,
          shareFile: shareFile,
          documents: documents,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(find.byKey(const Key('assistant-input')), text);
    await tester.pump();
    await tester.tap(find.byKey(const Key('assistant-send')));
    await tester.pumpAndSettle();
  }

  testWidgets('starts empty; the mic becomes send once you type', (
    tester,
  ) async {
    await pump(tester);
    expect(find.byKey(const Key('assistant-empty')), findsOneWidget);
    expect(find.byKey(const Key('assistant-mic')), findsOneWidget);
    expect(find.byKey(const Key('assistant-send')), findsNothing);

    await tester.enterText(find.byKey(const Key('assistant-input')), 'hi');
    await tester.pump();
    expect(find.byKey(const Key('assistant-send')), findsOneWidget);
  });

  testWidgets('with no provider it asks you to choose one', (tester) async {
    await pump(tester);
    await type(tester, 'How much did I sell today?');
    expect(find.text('How much did I sell today?'), findsOneWidget);
    expect(find.byKey(const Key('assistant-not-set-up')), findsOneWidget);

    await tester.tap(find.text('Choose AI provider'));
    await tester.pumpAndSettle();
    expect(find.text('Assistant settings'), findsOneWidget);
  });

  testWidgets('reads answer straight away', (tester) async {
    final model = ScriptedModel([
      (_) => const AiReply(
        toolCalls: [AiToolCall(id: 'c1', name: 'customer_dues')],
        finish: AiFinish.toolCalls,
      ),
      (r) {
        expect(r.messages.last.result, {'due': 600});
        return const AiReply(text: 'Ritu owes ₹600.');
      },
    ]);
    await pump(tester, model: () async => model, tools: [DuesTool()]);
    await type(tester, 'What does Ritu owe?');

    expect(find.text('Ritu owes ₹600.'), findsOneWidget);
    expect(find.byKey(const Key('assistant-proposal')), findsNothing);
    // The system prompt tells the model how changes work here.
    expect(model.requests.first.system, contains('Confirm and Cancel'));
  });

  testWidgets('a change shows a preview and runs only on Confirm', (
    tester,
  ) async {
    final tool = PaymentTool();
    final model = ScriptedModel([
      (_) => const AiReply(
        toolCalls: [
          AiToolCall(
            id: 'w',
            name: 'record_payment',
            arguments: {'amount': 600},
          ),
        ],
        finish: AiFinish.toolCalls,
      ),
      (_) => const AiReply(text: 'Saved ₹600 from Ritu.'),
    ]);
    await pump(tester, model: () async => model, tools: [tool]);
    await type(tester, 'Ritu paid 600');

    expect(find.text('Record payment'), findsOneWidget);
    expect(find.text('₹600'), findsOneWidget);
    expect(find.text('Clears the full due'), findsOneWidget);
    expect(tool.saved, isEmpty);
    // New messages wait until the change is decided.
    final input = tester.widget<TextField>(
      find.byKey(const Key('assistant-input')),
    );
    expect(input.enabled, isFalse);

    await tester.tap(find.byKey(const Key('assistant-confirm')));
    await tester.pumpAndSettle();
    expect(tool.saved, [
      {'amount': 600},
    ]);
    expect(find.text('Confirmed'), findsOneWidget);
    expect(find.text('Saved ₹600 from Ritu.'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('assistant-input')))
          .enabled,
      isTrue,
    );
  });

  testWidgets('Cancel never runs the change', (tester) async {
    final tool = PaymentTool();
    final model = ScriptedModel([
      (_) => const AiReply(
        toolCalls: [
          AiToolCall(id: 'w', name: 'record_payment', arguments: {'amount': 5}),
        ],
        finish: AiFinish.toolCalls,
      ),
      (r) {
        expect((r.messages.last.result as Map)['status'], 'cancelled');
        return const AiReply(text: 'Okay, not saved.');
      },
    ]);
    await pump(tester, model: () async => model, tools: [tool]);
    await type(tester, 'Ritu paid 5');
    await tester.tap(find.byKey(const Key('assistant-cancel')));
    await tester.pumpAndSettle();

    expect(tool.saved, isEmpty);
    expect(find.text('Cancelled'), findsOneWidget);
    expect(find.text('Okay, not saved.'), findsOneWidget);
  });

  testWidgets('a failed request shows Try again, which retries', (
    tester,
  ) async {
    var calls = 0;
    final model = ScriptedModel([
      (_) {
        calls++;
        throw const AiException(AiErrorKind.network, 'offline');
      },
      (_) {
        calls++;
        return const AiReply(text: 'Back online.');
      },
    ]);
    await pump(tester, model: () async => model);
    await type(tester, 'hello');
    expect(find.byKey(const Key('assistant-error')), findsOneWidget);
    expect(find.textContaining("Couldn't connect"), findsOneWidget);

    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(find.byKey(const Key('assistant-error')), findsNothing);
    expect(find.text('Back online.'), findsOneWidget);
  });

  testWidgets('without Premium a message asks for Premium and never reaches '
      'the AI; after buying, the notice goes', (tester) async {
    final model = ScriptedModel([]);
    await pump(tester, model: () async => model, premium: FakePremium());
    await type(tester, 'aaj kitni bikri hui?');

    expect(find.byKey(const Key('assistant-locked')), findsOneWidget);
    expect(find.text('AI chat is part of Salescheck Premium.'), findsOneWidget);
    expect(model.requests, isEmpty);

    await tester.tap(find.text('Upgrade to Premium'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('premium-subscribe')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 6));
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('assistant-locked')), findsNothing);
  });

  testWidgets('a provider problem offers Try again and AI settings', (
    tester,
  ) async {
    final model = ScriptedModel([
      (_) => throw const AiException(
        AiErrorKind.provider,
        'upstream',
        statusCode: 502,
      ),
      (_) => const AiReply(text: 'Here you go.'),
    ]);
    await pump(tester, model: () async => model);
    await type(tester, 'hello');

    expect(find.byKey(const Key('assistant-error-providers')), findsOneWidget);
    await tester.tap(find.byKey(const Key('assistant-error-retry')));
    await tester.pumpAndSettle();
    expect(find.text('Here you go.'), findsOneWidget);
  });

  testWidgets('speaking fills the box and sends when you stop', (tester) async {
    final speech = FakeSpeech()..spoken = 'Ritu ko do kurta';
    final model = ScriptedModel([(_) => const AiReply(text: 'Kitne mein?')]);
    await pump(tester, model: () async => model, speech: speech);

    await tester.tap(find.byKey(const Key('assistant-mic')));
    await tester.pumpAndSettle();

    expect(speech.localeAsked, 'en');
    expect(find.text('Ritu ko do kurta'), findsOneWidget);
    expect(model.requests.single.messages.last.text, 'Ritu ko do kurta');
    expect(find.text('Kitne mein?'), findsOneWidget);
  });

  testWidgets('a refused microphone explains how to allow it', (tester) async {
    await pump(tester, speech: FakeSpeech(problem: SpeechProblem.denied));
    await tester.tap(find.byKey(const Key('assistant-mic')));
    await tester.pump();
    expect(find.textContaining('Allow the microphone'), findsOneWidget);
  });
  group('file card', () {
    const pdf = FileEntry(
      name: 'Sales 1-31 Oct 2026.pdf',
      path: 'exports/Sales 1-31 Oct 2026.pdf',
      mimeType: 'application/pdf',
    );
    const csv = FileEntry(
      name: 'Stock.csv',
      path: 'exports/Stock.csv',
      mimeType: 'text/csv',
    );

    Future<void> pumpCard(
      WidgetTester tester,
      FileEntry entry, {
      required FileShare share,
      required bool Function(String) exists,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AssistantFileCard(
              entry: entry,
              share: share,
              exists: exists,
              root: () async => Directory('/docs'),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('shows the name, a PDF icon and Share', (tester) async {
      final shared = <(ExportedFile, Rect?)>[];
      await pumpCard(
        tester,
        pdf,
        share: (f, origin) async => shared.add((f, origin)),
        exists: (_) => true,
      );
      expect(find.text('Sales 1-31 Oct 2026.pdf'), findsOneWidget);
      expect(find.text('PDF'), findsOneWidget);
      expect(find.byKey(const Key('assistant-file-pdf')), findsOneWidget);
      await tester.tap(find.byKey(const Key('assistant-file-share')));
      await tester.pump();
      expect(shared, hasLength(1));
      final (file, origin) = shared.single;
      expect(file.path, '/docs/exports/Sales 1-31 Oct 2026.pdf');
      expect(file.name, pdf.name);
      expect(file.mimeType, 'application/pdf');
      expect(origin, isNotNull);
    });

    testWidgets('a sheet gets the sheet icon', (tester) async {
      await pumpCard(tester, csv, share: (_, _) async {}, exists: (_) => true);
      expect(find.byKey(const Key('assistant-file-sheet')), findsOneWidget);
      expect(find.text('Sheet'), findsOneWidget);
    });

    testWidgets('a deleted file says so and cannot be shared', (tester) async {
      var shares = 0;
      await pumpCard(
        tester,
        pdf,
        share: (_, _) async => shares++,
        exists: (_) => false,
      );
      expect(find.text('Sales 1-31 Oct 2026.pdf'), findsOneWidget);
      expect(find.text('No longer on this phone'), findsOneWidget);
      expect(find.byKey(const Key('assistant-file-share')), findsNothing);
      expect(shares, 0);
    });

    testWidgets('deleted after it was drawn: Share turns into the notice', (
      tester,
    ) async {
      var there = true;
      var shares = 0;
      await pumpCard(
        tester,
        pdf,
        share: (_, _) async => shares++,
        exists: (_) => there,
      );
      there = false;
      await tester.tap(find.byKey(const Key('assistant-file-share')));
      await tester.pump();
      expect(shares, 0);
      expect(find.text('No longer on this phone'), findsOneWidget);
      expect(find.byKey(const Key('assistant-file-share')), findsNothing);
    });

    testWidgets('a share that fails says so', (tester) async {
      await pumpCard(
        tester,
        pdf,
        share: (_, _) async => throw const FileSystemException('nope'),
        exists: (_) => true,
      );
      await tester.tap(find.byKey(const Key('assistant-file-share')));
      await tester.pump();
      expect(find.text("Couldn't share the file."), findsOneWidget);
      expect(find.byKey(const Key('assistant-file-share')), findsOneWidget);
    });

    testWidgets('a reopened chat shows its files; Share uses the real file', (
      tester,
    ) async {
      // The documents folder is somewhere new, as after an iOS update.
      final docs = Directory.systemTemp.createTempSync('assistant-files');
      addTearDown(() => docs.deleteSync(recursive: true));
      Directory('${docs.path}/exports').createSync();
      final real = File('${docs.path}/exports/Sales.pdf')
        ..writeAsBytesSync([1, 2]);
      final older = File('${docs.path}/exports/Stock.csv')
        ..writeAsBytesSync([3]);
      final chats = MemoryChats();
      final at = DateTime(2026, 11, 5, 10);
      await chats.saveChat(
        AssistantChat(
          title: 'October report',
          preview: 'Sales.pdf',
          createdAt: at,
          updatedAt: at,
          entriesJson: encodeEntries([
            const UserEntry('October report'),
            const AssistantEntry('Here it is.'),
            const FileEntry(
              name: 'Sales.pdf',
              path: 'exports/Sales.pdf',
              mimeType: 'application/pdf',
            ),
            // Saved by an older version with the old folder's full path.
            const FileEntry(
              name: 'Stock.csv',
              path:
                  '/var/mobile/Containers/Data/Application/OLD/Documents/'
                  'exports/Stock.csv',
              mimeType: 'text/csv',
            ),
            const FileEntry(
              name: 'Old stock.csv',
              path: 'exports/gone.csv',
              mimeType: 'text/csv',
            ),
          ]),
          historyJson: '[]',
        ),
      );
      final shared = <String>[];
      await pump(
        tester,
        chats: chats,
        shareFile: (f, _) async => shared.add(f.path),
        documents: () async => docs,
      );
      await tester.tap(find.byKey(const Key('assistant-chats')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('October report'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('assistant-file')), findsNWidgets(3));
      expect(find.text('Sales.pdf'), findsOneWidget);
      expect(find.text('Stock.csv'), findsOneWidget);
      expect(find.text('Old stock.csv'), findsOneWidget);
      expect(find.text('No longer on this phone'), findsOneWidget);
      final shares = find.byKey(const Key('assistant-file-share'));
      expect(shares, findsNWidgets(2));
      await tester.tap(shares.first);
      await tester.pumpAndSettle();
      await tester.tap(shares.last);
      await tester.pumpAndSettle();
      expect(shared, [real.path, older.path]);
    });
  });
}
