import '../ai/export/export_table.dart';
import 'csv_reader.dart';

/// What is wrong with one row of an imported sheet. The screen words it.
enum BulkIssue {
  /// The sheet has no header row this import knows.
  noHeader,
  missingName,
  missingPhone,
  missingItem,

  /// A number cell that isn't a number ([BulkRowIssue.column] says which).
  badNumber,
  badDate,

  /// A pay-later sale needs the customer's phone to keep the due.
  payLaterNeedsPhone,

  /// The same product or customer appears earlier in the sheet.
  duplicateInSheet,

  /// The barcode belongs to another product already.
  barcodeTaken,

  /// Saving failed for another reason.
  failed,
}

class BulkRowIssue {
  /// The line in the sheet, counting the header as line 1.
  final int line;
  final BulkIssue issue;
  final String? column;

  const BulkRowIssue(this.line, this.issue, [this.column]);

  @override
  String toString() => 'line $line: ${issue.name}${column == null ? '' : ' ($column)'}';
}

/// What an import will do, worked out before anything is saved, so the
/// person can look first.
class BulkPlan {
  final int toAdd;
  final int toUpdate;

  /// Rows already in the app (e.g. a sale whose invoice exists) that are
  /// left alone, so importing the same sheet twice adds nothing.
  final int unchanged;
  final List<BulkRowIssue> issues;
  final List<Future<void> Function()> _steps;
  final List<int> _stepLines;

  BulkPlan({
    required this.toAdd,
    required this.toUpdate,
    this.unchanged = 0,
    required this.issues,
    List<Future<void> Function()> steps = const [],
    List<int> stepLines = const [],
  }) : _steps = steps,
       _stepLines = stepLines;

  bool get hasWork => _steps.isNotEmpty;

  /// Saves the planned rows one by one; a row that fails is reported and
  /// the rest still go in.
  Future<BulkResult> apply() async {
    var saved = 0;
    final failed = <BulkRowIssue>[];
    for (var i = 0; i < _steps.length; i++) {
      try {
        await _steps[i]();
        saved++;
      } on BulkStepException catch (e) {
        failed.add(BulkRowIssue(_stepLines[i], e.issue));
      } catch (_) {
        failed.add(BulkRowIssue(_stepLines[i], BulkIssue.failed));
      }
    }
    return BulkResult(saved: saved, failed: failed);
  }
}

class BulkResult {
  final int saved;
  final List<BulkRowIssue> failed;
  const BulkResult({required this.saved, required this.failed});
}

/// Thrown by a planned step to report a known problem.
class BulkStepException implements Exception {
  final BulkIssue issue;
  const BulkStepException(this.issue);
}

/// One column of a bulk sheet: the header written in templates and
/// exports, and other headers accepted on import.
class BulkColumn {
  final String header;
  final ExportColumnKind kind;
  final List<String> aliases;
  const BulkColumn(this.header, [this.kind = ExportColumnKind.text, this.aliases = const []]);

  ExportColumn get export => ExportColumn(header, kind);
}

String _key(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9%]'), '');

/// The rows of a sheet under its header, read by column.
class BulkSheet {
  final List<List<String>> _rows;
  final Map<BulkColumn, int> _index;

  BulkSheet._(this._rows, this._index);

  /// Finds the header row (the first row naming at least [required]
  /// columns) in [text]. Null when there is none.
  static BulkSheet? read(String text, List<BulkColumn> columns, {required BulkColumn required}) {
    final rows = readCsv(text);
    if (rows.isEmpty) return null;
    final header = rows.first;
    final index = <BulkColumn, int>{};
    for (final c in columns) {
      final names = {_key(c.header), ...c.aliases.map(_key)};
      for (var i = 0; i < header.length; i++) {
        if (names.contains(_key(header[i]))) {
          index[c] = i;
          break;
        }
      }
    }
    if (!index.containsKey(required)) return null;
    return BulkSheet._(rows.sublist(1), index);
  }

  int get length => _rows.length;

  /// The sheet line of row [i] (the header is line 1).
  int lineOf(int i) => i + 2;

  bool has(BulkColumn c) => _index.containsKey(c);

  /// The cell of row [i] in column [c]; empty when the column is missing.
  String cell(int i, BulkColumn c) {
    final at = _index[c];
    final row = _rows[i];
    return at == null || at >= row.length ? '' : row[at];
  }

  String? text(int i, BulkColumn c) {
    final v = cell(i, c);
    return v.isEmpty ? null : v;
  }
}

/// A number from a cell: currency signs, spaces and thousands separators
/// are ignored. Null for an empty cell; throws [FormatException] for text.
double? parseBulkNumber(String cell) {
  final v = cell.replaceAll(RegExp(r'[₹$€£,\s%]'), '').replaceAll(RegExp(r'^(Rs\.?|INR)', caseSensitive: false), '');
  if (v.isEmpty) return null;
  final n = double.tryParse(v);
  if (n == null || !n.isFinite) throw const FormatException();
  return n;
}

/// A date (and optional time) from a cell: `2026-11-13`, `2026-11-13 14:05`,
/// or day first as Indian sheets write it, `13/11/2026` or `13-11-2026`.
/// Null for an empty cell; throws [FormatException] otherwise.
DateTime? parseBulkDate(String cell) {
  final v = cell.trim();
  if (v.isEmpty) return null;
  final iso = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})(?:[ T](\d{1,2}):(\d{2})(?::(\d{2}))?)?$').firstMatch(v);
  final dmy = RegExp(r'^(\d{1,2})[/.-](\d{1,2})[/.-](\d{4})(?:\s+(\d{1,2}):(\d{2})(?::(\d{2}))?)?$').firstMatch(v);
  int g(RegExpMatch m, int i) => int.tryParse(m.group(i) ?? '') ?? 0;
  int y, mo, d;
  RegExpMatch m;
  if (iso != null) {
    m = iso;
    (y, mo, d) = (g(m, 1), g(m, 2), g(m, 3));
  } else if (dmy != null) {
    m = dmy;
    (y, mo, d) = (g(m, 3), g(m, 2), g(m, 1));
  } else {
    throw const FormatException();
  }
  if (mo < 1 || mo > 12 || d < 1 || d > 31) throw const FormatException();
  final at = DateTime(y, mo, d, g(m, 4), g(m, 5), g(m, 6));
  if (at.month != mo) throw const FormatException();
  return at;
}

/// Writes [at] as `2026-11-13 14:05`, which [parseBulkDate] reads back.
String bulkDate(DateTime at) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${at.year}-${two(at.month)}-${two(at.day)} ${two(at.hour)}:${two(at.minute)}';
}
