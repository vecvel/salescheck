import 'dart:convert';
import 'dart:typed_data';

import 'export_table.dart';

/// UTF-8 byte order mark: without it Excel reads the file as ANSI and the
/// ₹ sign and non-Latin names come out garbled.
const List<int> utf8Bom = [0xEF, 0xBB, 0xBF];

/// The table as an RFC 4180 CSV file (CRLF line ends, fields with a comma,
/// quote or line break quoted, quotes doubled), UTF-8 with a BOM. Money
/// and number columns are plain numbers so sheets can add them up; code
/// columns are written so sheets keep them as text (see [csvCode]).
Uint8List buildCsv(ExportTable table) {
  final out = StringBuffer();
  void writeRow(Iterable<String> fields) {
    out
      ..write(fields.map(csvField).join(','))
      ..write('\r\n');
  }

  writeRow(table.columns.map((c) => c.header));
  for (final row in table.rows) {
    writeRow([
      for (var i = 0; i < table.columns.length; i++)
        csvValue(i < row.length ? row[i] : null, table.columns[i].kind),
    ]);
  }
  return Uint8List.fromList([...utf8Bom, ...utf8.encode(out.toString())]);
}

/// One cell's text before quoting.
String csvValue(Object? value, ExportColumnKind kind) {
  if (value == null) return '';
  if (value is num) {
    return kind == ExportColumnKind.money
        ? plainMoney(value)
        : plainNumber(value);
  }
  final text = value.toString();
  return kind == ExportColumnKind.code ? csvCode(text) : formulaSafe(text);
}

/// An identifier a sheet would read as a number or date ("0401",
/// "8901234567890", "1-2") as `="0401"`, which Excel and Google Sheets
/// show as the text 0401 instead of 401 (or 8.90123E+12 for a barcode).
/// Other identifiers ("B-12") are plain text, as [formulaSafe] writes
/// them. Excel refuses strings over 255 characters in a formula; those are
/// left to [formulaSafe] too.
String csvCode(String text) {
  if (text.length > 255 || !_numberLike.hasMatch(text)) {
    return formulaSafe(text);
  }
  return '="$text"';
}

/// Digits with only separators a sheet may read as part of a number or
/// date.
final _numberLike = RegExp(r'^[\s.,:/+\-eE]*\d[\d\s.,:/+\-eE]*$');

/// Text a sheet would run as a formula (=, +, -, @, tab or CR first) gets
/// a leading apostrophe, so a customer named "=HYPERLINK(…)" stays text.
String formulaSafe(String text) =>
    text.isNotEmpty && '=+-@\t\r'.contains(text[0]) ? "'$text" : text;

/// [field] quoted when it holds a comma, quote or line break.
String csvField(String field) {
  if (field.contains(RegExp(r'[",\r\n]'))) {
    return '"${field.replaceAll('"', '""')}"';
  }
  return field;
}
