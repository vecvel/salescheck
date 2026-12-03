import '../entities/assistant_chat.dart';

/// Saved Assistant conversations. Local only: not part of the backup.
abstract class AssistantChatRepository {
  /// Newest (updatedAt) first.
  Future<List<AssistantChatSummary>> getChats();
  Stream<List<AssistantChatSummary>> watchChats();
  Future<AssistantChat?> getChat(int id);

  /// Inserts when chat.id is null, else updates that row. Returns the id.
  Future<int> saveChat(AssistantChat chat);
  Future<void> deleteChats(Iterable<int> ids);
  Future<void> deleteAllChats();
}
