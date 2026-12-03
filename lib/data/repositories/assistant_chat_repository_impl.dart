import 'package:drift/drift.dart';

import '../../domain/entities/assistant_chat.dart';
import '../../domain/repositories/assistant_chat_repository.dart';
import '../datasources/local/app_database.dart';

class AssistantChatRepositoryImpl implements AssistantChatRepository {
  final AppDatabase db;

  AssistantChatRepositoryImpl(this.db);

  $AssistantChatsTable get _t => db.assistantChats;

  /// Only the list columns: the JSON payloads are never read for the list.
  Selectable<AssistantChatSummary> _summaries() {
    final q = db.selectOnly(_t)
      ..addColumns([_t.id, _t.title, _t.preview, _t.createdAt, _t.updatedAt])
      ..orderBy([OrderingTerm.desc(_t.updatedAt), OrderingTerm.desc(_t.id)]);
    return q.map((r) => AssistantChatSummary(
          id: r.read(_t.id)!,
          title: r.read(_t.title)!,
          preview: r.read(_t.preview)!,
          createdAt: DateTime.fromMillisecondsSinceEpoch(r.read(_t.createdAt)!),
          updatedAt: DateTime.fromMillisecondsSinceEpoch(r.read(_t.updatedAt)!),
        ));
  }

  @override
  Future<List<AssistantChatSummary>> getChats() => _summaries().get();

  @override
  Stream<List<AssistantChatSummary>> watchChats() => _summaries().watch();

  @override
  Future<AssistantChat?> getChat(int id) async {
    final r = await (db.select(_t)..where((t) => t.id.equals(id))).getSingleOrNull();
    if (r == null) return null;
    return AssistantChat(
      id: r.id,
      title: r.title,
      preview: r.preview,
      createdAt: DateTime.fromMillisecondsSinceEpoch(r.createdAt),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(r.updatedAt),
      entriesJson: r.entriesJson,
      historyJson: r.historyJson,
    );
  }

  AssistantChatsCompanion _companion(AssistantChat c) => AssistantChatsCompanion(
        title: Value(c.title),
        preview: Value(c.preview),
        createdAt: Value(c.createdAt.millisecondsSinceEpoch),
        updatedAt: Value(c.updatedAt.millisecondsSinceEpoch),
        entriesJson: Value(c.entriesJson),
        historyJson: Value(c.historyJson),
      );

  @override
  Future<int> saveChat(AssistantChat chat) async {
    final id = chat.id;
    if (id == null) return db.into(_t).insert(_companion(chat));
    // A chat deleted meanwhile stays deleted (nothing is written).
    await (db.update(_t)..where((t) => t.id.equals(id))).write(_companion(chat));
    return id;
  }

  @override
  Future<void> deleteChats(Iterable<int> ids) async {
    final list = ids.toSet().toList();
    if (list.isEmpty) return;
    const chunk = 500;
    await db.transaction(() async {
      for (var i = 0; i < list.length; i += chunk) {
        final part = list.sublist(i, i + chunk > list.length ? list.length : i + chunk);
        await (db.delete(_t)..where((t) => t.id.isIn(part))).go();
      }
    });
  }

  @override
  Future<void> deleteAllChats() => db.delete(_t).go();
}
