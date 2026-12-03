import 'messages.dart';

/// Reads run as soon as the model asks. Writes only run after the user
/// confirms the preview.
enum AiToolKind { read, write }

/// What a write tool is about to do, shown to the user before it runs.
class AiPreview {
  /// Short line, e.g. "Add sale".
  final String title;

  /// Label/value rows, e.g. ("Customer", "Ritu"), ("Total", "₹1,350").
  final List<(String, String)> rows;

  /// Optional warning, e.g. "Stock goes below zero".
  final String? warning;

  const AiPreview({required this.title, this.rows = const [], this.warning});

  /// Same title, rows and warning: the user would see the same card.
  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! AiPreview ||
        other.title != title ||
        other.warning != warning ||
        other.rows.length != rows.length) {
      return false;
    }
    for (var i = 0; i < rows.length; i++) {
      if (other.rows[i] != rows[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(title, warning, Object.hashAll(rows));

  Map<String, Object?> toJson() => {
    'title': title,
    'rows': [
      for (final (label, value) in rows) [label, value],
    ],
    if (warning != null) 'warning': warning,
  };

  static AiPreview fromJson(Map<String, Object?> json) {
    final rows = json['rows'];
    return AiPreview(
      title: json['title'] as String? ?? '',
      rows: [
        if (rows is List)
          for (final r in rows)
            if (r is List && r.length == 2) ('${r[0]}', '${r[1]}'),
      ],
      warning: json['warning'] as String?,
    );
  }
}

/// A tool the assistant can use. The app implements these on top of its
/// own repositories, so the assistant goes through the same checks as the
/// screens do.
abstract class AiTool {
  const AiTool();

  AiToolSpec get spec;
  AiToolKind get kind;

  String get name => spec.name;

  /// Runs the tool and returns a JSON-encodable result for the model.
  /// For a write tool this is only called after the user confirms.
  /// Throw [AiToolError] for a problem the model should hear about
  /// (e.g. "customer not found"); it is sent back as the tool result.
  Future<Object?> run(Map<String, Object?> args);

  /// What a write tool will do. Read tools never get here.
  /// Throw [AiToolError] when the arguments can't be previewed (missing
  /// product, bad amount); the model hears why and can ask again.
  Future<AiPreview> preview(Map<String, Object?> args) async =>
      AiPreview(title: name);
}

/// A tool problem to report back to the model instead of crashing.
class AiToolError implements Exception {
  final String message;
  const AiToolError(this.message);

  @override
  String toString() => 'AiToolError: $message';
}

/// A write the model asked for, waiting for the user.
class AiProposal {
  final AiToolCall call;
  final AiPreview preview;

  const AiProposal({required this.call, required this.preview});
}
