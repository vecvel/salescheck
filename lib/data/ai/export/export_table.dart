/// How a column's values are written: text as is, money as an amount
/// (plain number in a sheet, formatted with the shop's currency in a PDF),
/// number as a plain quantity or rate, code as an identifier (HSN code,
/// barcode, bill number) that a sheet must keep as text so leading zeros
/// and long digit runs survive; a PDF prints it like text.
enum ExportColumnKind { text, money, number, code }

class ExportColumn {
  final String header;
  final ExportColumnKind kind;

  const ExportColumn(this.header, [this.kind = ExportColumnKind.text]);

  bool get isNumeric =>
      kind == ExportColumnKind.money || kind == ExportColumnKind.number;
}

/// The rows of an export. Each cell is a [String] for text columns and a
/// [num] for money and number columns; `null` is an empty cell.
class ExportTable {
  final List<ExportColumn> columns;
  final List<List<Object?>> rows;

  const ExportTable({required this.columns, required this.rows});
}

/// Everything a PDF export prints: title, shop name, period line, totals
/// and the table.
class ExportReport {
  final String title;

  /// The shop's business name, when it has one.
  final String? shopName;

  /// e.g. ("Period", "1 Oct 2026 to 31 Oct 2026").
  final (String, String) period;

  /// e.g. ("Generated on", "5 Nov 2026").
  final (String, String) generated;

  /// Label of the totals block.
  final String totalsTitle;

  /// Already formatted, e.g. ("Revenue", "₹1,350.00").
  final List<(String, String)> totals;

  final ExportTable table;

  /// Printed instead of an empty table.
  final String noRows;

  /// Page footer, e.g. "Page 1 of 3".
  final String Function(int page, int pages) pageOf;

  const ExportReport({
    required this.title,
    this.shopName,
    required this.period,
    required this.generated,
    required this.totalsTitle,
    required this.totals,
    required this.table,
    required this.noRows,
    required this.pageOf,
  });
}

/// A quantity or rate without trailing zeros: 2, 0.5, 1.25.
String plainNumber(num v) {
  final d = v.toDouble();
  if ((d - d.roundToDouble()).abs() < 1e-9) return d.round().toString();
  return d
      .toStringAsFixed(3)
      .replaceFirst(RegExp(r'0+$'), '')
      .replaceFirst(RegExp(r'\.$'), '');
}

/// An amount as a plain number with two decimals ("1350.00", "-20.50").
String plainMoney(num v) {
  final text = v.toDouble().toStringAsFixed(2);
  return text == '-0.00' ? '0.00' : text;
}

/// A file name without characters phones and computers refuse.
String safeFileName(String name) => name
    .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), '-')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();
