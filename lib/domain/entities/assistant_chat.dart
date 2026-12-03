/// One saved Assistant conversation. The two JSON strings are opaque to the
/// data layer: the chat screen writes and reads them.
class AssistantChat {
  final int? id; // null before first save
  final String title; // first question, trimmed
  final String preview; // last line shown in the list
  final DateTime createdAt;
  final DateTime updatedAt;
  final String entriesJson; // what the chat screen shows
  final String historyJson; // the model conversation

  const AssistantChat({
    this.id,
    required this.title,
    required this.preview,
    required this.createdAt,
    required this.updatedAt,
    required this.entriesJson,
    required this.historyJson,
  });

  AssistantChat copyWith({
    int? id,
    String? title,
    String? preview,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? entriesJson,
    String? historyJson,
  }) =>
      AssistantChat(
        id: id ?? this.id,
        title: title ?? this.title,
        preview: preview ?? this.preview,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        entriesJson: entriesJson ?? this.entriesJson,
        historyJson: historyJson ?? this.historyJson,
      );
}

/// A row in the Chats list (no JSON payloads).
class AssistantChatSummary {
  final int id;
  final String title;
  final String preview;
  final DateTime createdAt;
  final DateTime updatedAt;

  const AssistantChatSummary({
    required this.id,
    required this.title,
    required this.preview,
    required this.createdAt,
    required this.updatedAt,
  });
}
