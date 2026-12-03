import 'dart:async';

import 'package:vecvel_daily_sales/domain/entities/assistant_chat.dart';
import 'package:vecvel_daily_sales/domain/repositories/assistant_chat_repository.dart';

/// Saved chats in memory, with the same rules as the real store: newest
/// first, and a deleted chat stays deleted when saved again.
class MemoryChats implements AssistantChatRepository {
  final Map<int, AssistantChat> rows = {};
  final _changes = StreamController<void>.broadcast();
  var _next = 1;

  List<AssistantChatSummary> _list() {
    final all = rows.values.toList()
      ..sort((a, b) {
        final byTime = b.updatedAt.compareTo(a.updatedAt);
        return byTime != 0 ? byTime : b.id!.compareTo(a.id!);
      });
    return [
      for (final c in all)
        AssistantChatSummary(
          id: c.id!,
          title: c.title,
          preview: c.preview,
          createdAt: c.createdAt,
          updatedAt: c.updatedAt,
        ),
    ];
  }

  @override
  Future<List<AssistantChatSummary>> getChats() async => _list();

  @override
  Stream<List<AssistantChatSummary>> watchChats() async* {
    yield _list();
    await for (final _ in _changes.stream) {
      yield _list();
    }
  }

  @override
  Future<AssistantChat?> getChat(int id) async => rows[id];

  @override
  Future<int> saveChat(AssistantChat chat) async {
    final id = chat.id;
    if (id == null) {
      final newId = _next++;
      rows[newId] = chat.copyWith(id: newId);
      _changes.add(null);
      return newId;
    }
    if (rows.containsKey(id)) {
      rows[id] = chat;
      _changes.add(null);
    }
    return id;
  }

  @override
  Future<void> deleteChats(Iterable<int> ids) async {
    ids.forEach(rows.remove);
    _changes.add(null);
  }

  @override
  Future<void> deleteAllChats() async {
    rows.clear();
    _changes.add(null);
  }
}
