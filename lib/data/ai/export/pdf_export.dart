import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart' show PdfGoogleFonts;

import 'export_table.dart';

/// Loads the fonts export PDFs are drawn with. `null` means the PDF's
/// built-in Helvetica (no ₹ glyph: amounts then print "Rs.").
typedef PdfThemeLoader = Future<pw.ThemeData?> Function();

pw.ThemeData? _figtree;

/// The bundled Figtree, as the invoice and statement PDFs use (it has the
/// ₹ sign but no Indic glyphs); `null` when the font can't be loaded.
/// [fallback] fonts (e.g. a Noto font for Devanagari) are tried for
/// characters Figtree lacks.
Future<pw.ThemeData?> loadFigtreeTheme({
  List<pw.Font> fallback = const [],
}) async {
  try {
    if (_figtree == null) {
      final regular = pw.Font.ttf(
        await rootBundle.load('assets/fonts/Figtree-Regular.ttf'),
      );
      final bold = pw.Font.ttf(
        await rootBundle.load('assets/fonts/Figtree-Bold.ttf'),
      );
      _figtree = pw.ThemeData.withFont(base: regular, bold: bold);
    }
    if (fallback.isEmpty) return _figtree;
    return withFontFallback(_figtree!, fallback);
  } catch (_) {
    return null;
  }
}

/// [theme] with [fallback] fonts tried for characters its fonts lack.
pw.ThemeData withFontFallback(pw.ThemeData theme, List<pw.Font> fallback) {
  final base = theme.defaultTextStyle;
  return pw.ThemeData.withFont(
    base: base.font,
    bold: base.fontBold,
    italic: base.fontItalic,
    boldItalic: base.fontBoldItalic,
    fontFallback: fallback,
  );
}

/// Loads fonts for the scripts in [text] that Figtree lacks; empty when
/// none is needed or none could be loaded.
typedef PdfFallbackLoader = Future<List<pw.Font>> Function(String text);

/// Indic scripts names may be typed in, with the Noto font that draws them
/// (Assamese is written in the Bengali script).
final Map<String, (RegExp, Future<pw.Font> Function())> indicScripts = {
  'Devanagari': (
    RegExp(r'[\u0900-\u097F\uA8E0-\uA8FF]'),
    PdfGoogleFonts.notoSansDevanagariRegular,
  ),
  'Bengali': (
    RegExp(r'[\u0980-\u09FF]'),
    PdfGoogleFonts.notoSansBengaliRegular,
  ),
};

/// How long [loadIndicFallback] waits for each font.
const indicFontTimeout = Duration(seconds: 4);

final Map<String, pw.Font> _indicFonts = {};

/// Forgets the fonts [loadIndicFallback] loaded.
void clearIndicFontCache() => _indicFonts.clear();

/// Best effort: Noto Sans Devanagari and Noto Sans Bengali (downloaded by
/// the printing package, then cached) for the scripts in [text]. A font
/// that fails or takes longer than [timeout] (offline) is left out, and
/// the PDF falls back to Figtree alone. The pdf package doesn't shape
/// Indic text, so conjuncts print as separate letters, but they print.
///
/// [loaders] replaces a script's font loader (tests).
Future<List<pw.Font>> loadIndicFallback(
  String text, {
  Map<String, Future<pw.Font> Function()> loaders = const {},
  Duration timeout = indicFontTimeout,
}) async {
  final fonts = <pw.Font>[];
  for (final MapEntry(key: script, value: (chars, load))
      in indicScripts.entries) {
    if (!chars.hasMatch(text)) continue;
    var font = _indicFonts[script];
    if (font == null) {
      try {
        font = await (loaders[script] ?? load)().timeout(timeout);
      } catch (_) {
        continue;
      }
      _indicFonts[script] = font;
    }
    fonts.add(font);
  }
  return fonts;
}

/// No fallback fonts.
Future<List<pw.Font>> noPdfFallback(String text) async => const [];

/// Most rows a PDF export holds; above it ask for a shorter period or a
/// sheet.
const maxPdfRows = 1000;

/// Pages a report PDF may take: every row fits on a page (text cells are
/// cut at [maxPdfCellChars]), so [maxPdfRows] rows fit in this many.
const reportPdfMaxPages = maxPdfRows + 10;

/// Longest text cell printed in a PDF, so no row grows taller than a page.
const maxPdfCellChars = 200;

/// [text] cut to [maxPdfCellChars] characters, with "..." when cut.
String pdfCellText(String text) {
  if (text.runes.length <= maxPdfCellChars) return text;
  return '${String.fromCharCodes(text.runes.take(maxPdfCellChars - 3))}...';
}

/// Every piece of text [report] prints, to find the scripts it needs.
String reportText(ExportReport report) => [
  report.title,
  ?report.shopName,
  report.period.$1,
  report.period.$2,
  report.generated.$1,
  report.generated.$2,
  report.totalsTitle,
  for (final (label, value) in report.totals) ...[label, value],
  for (final c in report.table.columns) c.header,
  for (final row in report.table.rows)
    for (final cell in row)
      if (cell is String) cell,
  report.noRows,
].join('\n');

/// Text the built-in font can draw: the ₹ sign becomes "Rs. ".
String helveticaSafe(String text) => text.replaceAll('₹', 'Rs. ');

/// The report as A4 PDF bytes: shop name, title, period, totals, then the
/// table (header row repeated on every page) and page numbers.
///
/// [money] formats money cells (the shop's currency format); [number]
/// formats number cells. Without a [theme] the built-in font is used and
/// ₹ is written "Rs. ". With a [theme], [fallback] is asked for fonts for
/// the scripts the report holds (e.g. a Hindi customer name).
///
/// Text cells are cut at [maxPdfCellChars]. Throws
/// [PdfTooBigPageException] when the table needs more than [maxPages]
/// pages.
Future<Uint8List> buildReportPdf(
  ExportReport report, {
  required String Function(double amount) money,
  String Function(num value) number = plainNumber,
  pw.ThemeData? theme,
  PdfFallbackLoader fallback = noPdfFallback,
  int maxPages = reportPdfMaxPages,
}) async {
  if (theme != null) {
    final fonts = await fallback(reportText(report));
    if (fonts.isNotEmpty) theme = withFontFallback(theme, fonts);
  }
  final helvetica = theme == null;
  String t(String s) => helvetica ? helveticaSafe(s) : s;

  const ink = PdfColors.grey900;
  const muted = PdfColors.grey700;
  const line = PdfColors.grey400;
  const small = pw.TextStyle(fontSize: 9, color: muted);
  const cellStyle = pw.TextStyle(fontSize: 8.5, color: ink);
  final headerStyle = pw.TextStyle(
    fontSize: 8.5,
    color: ink,
    fontWeight: pw.FontWeight.bold,
  );

  final columns = report.table.columns;
  String cellText(Object? v, ExportColumn c) {
    if (v == null) return '';
    if (v is num) {
      return t(
        c.kind == ExportColumnKind.money ? money(v.toDouble()) : number(v),
      );
    }
    return t(pdfCellText(v.toString()));
  }

  pw.Widget cell(String text, ExportColumn c, pw.TextStyle style) =>
      pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
        alignment: c.isNumeric
            ? pw.Alignment.centerRight
            : pw.Alignment.centerLeft,
        child: pw.Text(
          text,
          style: style,
          textAlign: c.isNumeric ? pw.TextAlign.right : pw.TextAlign.left,
        ),
      );

  final table = pw.Table(
    border: const pw.TableBorder(
      horizontalInside: pw.BorderSide(color: line, width: 0.4),
      bottom: pw.BorderSide(color: line, width: 0.4),
    ),
    columnWidths: {
      for (var i = 0; i < columns.length; i++)
        i: columns[i].isNumeric
            ? const pw.IntrinsicColumnWidth()
            : const pw.FlexColumnWidth(),
    },
    children: [
      pw.TableRow(
        repeat: true,
        decoration: const pw.BoxDecoration(color: PdfColors.grey200),
        children: [for (final c in columns) cell(t(c.header), c, headerStyle)],
      ),
      for (final row in report.table.rows)
        pw.TableRow(
          children: [
            for (var i = 0; i < columns.length; i++)
              cell(
                cellText(i < row.length ? row[i] : null, columns[i]),
                columns[i],
                cellStyle,
              ),
          ],
        ),
    ],
  );

  final doc = pw.Document(theme: theme, title: report.title);
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      maxPages: maxPages,
      margin: const pw.EdgeInsets.all(32),
      footer: (context) => pw.Container(
        alignment: pw.Alignment.centerRight,
        margin: const pw.EdgeInsets.only(top: 8),
        child: pw.Text(
          t(report.pageOf(context.pageNumber, context.pagesCount)),
          style: small,
        ),
      ),
      build: (context) => [
        if (report.shopName != null)
          pw.Text(
            t(report.shopName!),
            style: pw.TextStyle(
              fontSize: 12,
              color: muted,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        pw.Text(
          t(report.title),
          style: pw.TextStyle(
            fontSize: 18,
            color: ink,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        pw.SizedBox(height: 4),
        pw.Text('${t(report.period.$1)}: ${t(report.period.$2)}', style: small),
        pw.Text(
          '${t(report.generated.$1)}: ${t(report.generated.$2)}',
          style: small,
        ),
        pw.SizedBox(height: 14),
        if (report.totals.isNotEmpty) ...[
          pw.Text(
            t(report.totalsTitle),
            style: pw.TextStyle(
              fontSize: 11,
              color: ink,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
          pw.SizedBox(height: 6),
          pw.Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (label, value) in report.totals)
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: line, width: 0.6),
                    borderRadius: const pw.BorderRadius.all(
                      pw.Radius.circular(4),
                    ),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(t(label), style: small),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        t(value),
                        style: pw.TextStyle(
                          fontSize: 12,
                          color: ink,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          pw.SizedBox(height: 16),
        ],
        if (report.table.rows.isEmpty)
          pw.Text(t(report.noRows), style: small)
        else
          table,
      ],
    ),
  );
  return doc.save();
}
