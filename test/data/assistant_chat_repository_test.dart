import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:vecvel_daily_sales/data/datasources/local/app_database.dart';
import 'package:vecvel_daily_sales/data/repositories/assistant_chat_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/sales_repository_impl.dart';
import 'package:vecvel_daily_sales/domain/entities/assistant_chat.dart';
import 'package:vecvel_daily_sales/domain/entities/product_entity.dart';

import 'test_helpers.dart';

AssistantChat chat(
  String title, {
  int? id,
  DateTime? created,
  DateTime? updated,
  String preview = 'preview',
  String entries = '[]',
  String history = '[]',
}) =>
    AssistantChat(
      id: id,
      title: title,
      preview: preview,
      createdAt: created ?? t0,
      updatedAt: updated ?? created ?? t0,
      entriesJson: entries,
      historyJson: history,
    );

void main() {
  late AppDatabase db;
  late AssistantChatRepositoryImpl repo;

  setUp(() {
    db = memoryDb();
    repo = AssistantChatRepositoryImpl(db);
  });
  tearDown(() => db.close());

  test('insert then update keeps one row and returns the same id', () async {
    final id = await repo.saveChat(chat('Sales today?'));
    final saved = (await repo.getChat(id))!;
    expect(saved.id, id);

    final later = t0.add(const Duration(minutes: 5));
    final again = await repo.saveChat(saved.copyWith(
      preview: 'You sold ₹1,250 today.',
      updatedAt: later,
      entriesJson: '[1]',
      historyJson: '[2]',
    ));
    expect(again, id);
    expect(await db.select(db.assistantChats).get(), hasLength(1));

    final updated = (await repo.getChat(id))!;
    expect(updated.title, 'Sales today?');
    expect(updated.preview, 'You sold ₹1,250 today.');
    expect(updated.createdAt, t0);
    expect(updated.updatedAt, later);
    expect(updated.entriesJson, '[1]');
    expect(updated.historyJson, '[2]');
  });

  test('getChats orders by updatedAt desc and carries no JSON payload', () async {
    final a = await repo.saveChat(chat('Old', updated: t0));
    final b = await repo.saveChat(chat('Newest', updated: t0.add(const Duration(hours: 2))));
    final c = await repo.saveChat(chat('Middle', updated: t0.add(const Duration(hours: 1))));
    var list = await repo.getChats();
    expect(list.map((s) => s.id), [b, c, a]);
    expect(list.first.title, 'Newest');
    expect(list.first.preview, 'preview');
    expect(list.first.createdAt, t0);
    expect(list.first.updatedAt, t0.add(const Duration(hours: 2)));
    expect(list, everyElement(isA<AssistantChatSummary>()));

    // Touching the oldest chat moves it to the top.
    final old = (await repo.getChat(a))!;
    await repo.saveChat(old.copyWith(updatedAt: t0.add(const Duration(hours: 3))));
    list = await repo.getChats();
    expect(list.map((s) => s.id), [a, b, c]);

    expect(await repo.getChat(9999), isNull);
  });

  test('getChat round-trips both JSON strings exactly', () async {
    final entries = jsonEncode([
      {'role': 'user', 'text': 'आज की बिक्री कितनी हुई?'},
      {'role': 'assistant', 'text': 'আজ ₹3,450 বিক্রি হয়েছে। 🧾', 'cards': [1, 2.5, null]},
      {'role': 'user', 'text': 'Line 1\nLine 2\t"quoted" \\ back'},
    ]);
    final history = '{"messages":[{"role":"user","content":"আশা কত টাকা বাকি?"},'
        '{"role":"model","content":"₹1,125 बाकी है"}],"v":1}  ';
    final id = await repo.saveChat(chat(
      'আশা কত টাকা বাকি?',
      preview: '₹1,125 बाकी है',
      entries: entries,
      history: history,
    ));
    final got = (await repo.getChat(id))!;
    expect(got.entriesJson, entries);
    expect(got.historyJson, history);
    expect(got.title, 'আশা কত টাকা বাকি?');
    expect(got.preview, '₹1,125 बाकी है');
    expect(jsonDecode(got.entriesJson), jsonDecode(entries));
  });

  test('deleteChats deletes only the given ids', () async {
    final ids = [for (var i = 0; i < 4; i++) await repo.saveChat(chat('Chat $i'))];
    await repo.deleteChats([ids[0], ids[2], 9999]);
    expect((await repo.getChats()).map((s) => s.id).toSet(), {ids[1], ids[3]});
    await repo.deleteChats(const []);
    expect(await repo.getChats(), hasLength(2));
    expect(await repo.getChat(ids[0]), isNull);
    expect(await repo.getChat(ids[1]), isNotNull);
  });

  test('deleteAllChats empties the table', () async {
    await repo.saveChat(chat('One'));
    await repo.saveChat(chat('Two'));
    await repo.deleteAllChats();
    expect(await repo.getChats(), isEmpty);
    expect(await db.select(db.assistantChats).get(), isEmpty);
  });

  test('watchChats emits after save and delete', () async {
    final events = <List<AssistantChatSummary>>[];
    final sub = repo.watchChats().listen(events.add);
    addTearDown(sub.cancel);

    Future<void> next(int count) async {
      for (var i = 0; i < 100 && events.length < count; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(events, hasLength(count));
    }

    await next(1);
    expect(events.last, isEmpty);

    final a = await repo.saveChat(chat('First'));
    await next(2);
    expect(events.last.map((s) => s.title), ['First']);

    final b = await repo.saveChat(chat('Second', updated: t0.add(const Duration(minutes: 1))));
    await next(3);
    expect(events.last.map((s) => s.id), [b, a]);

    final first = (await repo.getChat(a))!;
    await repo.saveChat(first.copyWith(preview: 'edited', updatedAt: t0.add(const Duration(minutes: 2))));
    await next(4);
    expect(events.last.map((s) => s.id), [a, b]);
    expect(events.last.first.preview, 'edited');

    await repo.deleteChats([a]);
    await next(5);
    expect(events.last.map((s) => s.id), [b]);

    await repo.deleteAllChats();
    await next(6);
    expect(events.last, isEmpty);
  });

  test('chats are local only: not in the backup, not wiped by a restore', () async {
    final id = await repo.saveChat(chat('আজকের বিক্রি', entries: '["x"]', history: '["y"]'));
    final sales = SalesRepositoryImpl(db);
    final pid = await db.into(db.products).insert(ProductsCompanion.insert(
          name: 'Soap',
          type: ProductType.stock.name,
          createdAt: t0.millisecondsSinceEpoch,
          updatedAt: t0.millisecondsSinceEpoch,
        ));
    await sales.addSale(saleOf([line(product('Soap'), pid, 1)]));

    final backup = await sales.exportBackup();
    final text = jsonEncode(backup);
    expect(text, isNot(contains('আজকের বিক্রি')));
    expect(text.toLowerCase(), isNot(contains('chat')));

    await sales.importBackup(jsonDecode(text));
    expect(await sales.getAllSales(), hasLength(1));
    final kept = (await repo.getChat(id))!;
    expect(kept.title, 'আজকের বিক্রি');
    expect(kept.entriesJson, '["x"]');
    expect(kept.historyJson, '["y"]');
  });
}
