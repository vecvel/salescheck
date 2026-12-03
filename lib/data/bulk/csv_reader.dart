/// Reads CSV the way spreadsheets write it (RFC 4180): commas, quoted
/// fields with doubled quotes, line breaks inside quotes, CRLF or LF line
/// ends, and a UTF-8 byte order mark. Also undoes the two tricks
/// `buildCsv` uses so sheets keep text as text (`="0401"` and a leading
/// apostrophe), so an exported file reads back as it was.
library;

/// The rows of [text], each a list of cleaned cells. Blank lines are left
/// out. A delimiter of `;` or a tab is used instead of `,` when the first
/// line has more of them (Excel in some locales saves with `;`).
List<List<String>> readCsv(String text) {
  var s = text;
  if (s.startsWith('﻿')) s = s.substring(1);
  final delimiter = _delimiterOf(s);
  final rows = <List<String>>[];
  var row = <String>[];
  final cell = StringBuffer();
  var quoted = false;
  var i = 0;

  void endCell() {
    row.add(cleanCell(cell.toString()));
    cell.clear();
  }

  void endRow() {
    endCell();
    if (row.any((c) => c.isNotEmpty)) rows.add(row);
    row = <String>[];
  }

  while (i < s.length) {
    final c = s[i];
    if (quoted) {
      if (c == '"') {
        if (i + 1 < s.length && s[i + 1] == '"') {
          cell.write('"');
          i += 2;
          continue;
        }
        quoted = false;
      } else {
        cell.write(c);
      }
    } else if (c == '"' && cell.isEmpty) {
      // A quote opens a quoted field only at its start; elsewhere it is
      // kept, as sheets do with `="0401"` typed by hand.
      quoted = true;
    } else if (c == delimiter) {
      endCell();
    } else if (c == '\r' || c == '\n') {
      endRow();
      if (c == '\r' && i + 1 < s.length && s[i + 1] == '\n') i++;
    } else {
      cell.write(c);
    }
    i++;
  }
  if (cell.isNotEmpty || row.isNotEmpty) endRow();
  return rows;
}

String _delimiterOf(String s) {
  final end = s.indexOf('\n');
  final first = end < 0 ? s : s.substring(0, end);
  final counts = {
    ',': ','.allMatches(first).length,
    ';': ';'.allMatches(first).length,
    '\t': '\t'.allMatches(first).length,
  };
  var best = ',';
  counts.forEach((d, n) {
    if (n > counts[best]!) best = d;
  });
  return best;
}

/// A cell as typed: trimmed, with `="…"` and a formula-guard apostrophe
/// removed.
String cleanCell(String raw) {
  var v = raw.trim();
  final code = RegExp(r'^="(.*)"$').firstMatch(v);
  if (code != null) v = code.group(1)!;
  if (v.length > 1 && v.startsWith("'") && '=+-@'.contains(v[1])) {
    v = v.substring(1);
  }
  return v;
}
