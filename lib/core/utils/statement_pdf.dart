import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../domain/entities/customer.dart';
import '../../domain/entities/payment.dart';
import '../../domain/entities/shop_profile.dart';

/// Wording printed on a customer statement.
///
/// The PDF is drawn with the bundled Latin font (Figtree), which has no
/// Indic glyphs, so the document stays in English whatever the app language.
class StatementLabels {
  final String title;
  final String billTo;
  final String period;
  final String allTransactions;
  final String generatedOn;
  final String date;
  final String particulars;
  final String debit;
  final String credit;
  final String balance;
  final String openingBalance;
  final String closingBalance;
  final String totalDebit;
  final String totalCredit;
  final String sale;
  final String paymentReceived;
  final String phone;
  final String email;
  final String gstin;
  final String noTransactions;
  final String advance;

  const StatementLabels({
    this.title = 'Statement of Account',
    this.billTo = 'Customer',
    this.period = 'Period',
    this.allTransactions = 'All transactions',
    this.generatedOn = 'Generated on',
    this.date = 'Date',
    this.particulars = 'Particulars',
    this.debit = 'Debit',
    this.credit = 'Credit',
    this.balance = 'Balance',
    this.openingBalance = 'Opening balance',
    this.closingBalance = 'Closing balance',
    this.totalDebit = 'Total debit',
    this.totalCredit = 'Total credit',
    this.sale = 'Sale',
    this.paymentReceived = 'Payment received',
    this.phone = 'Phone',
    this.email = 'Email',
    this.gstin = 'GSTIN',
    this.noTransactions = 'No transactions in this period.',
    this.advance = 'Advance',
  });
}

/// One printed row of the statement table (already formatted).
class StatementLine {
  final String date;
  final String particulars;
  final String debit;
  final String credit;
  final String balance;

  const StatementLine({
    required this.date,
    required this.particulars,
    required this.debit,
    required this.credit,
    required this.balance,
  });

  List<String> get cells => [date, particulars, debit, credit, balance];
}

/// Opening and closing balance plus the period's totals. The opening line
/// (if any) is not part of [totalDebit] / [totalCredit], so
/// `closing = opening + totalDebit − totalCredit`.
class StatementTotals {
  final double opening;
  final double totalDebit;
  final double totalCredit;
  final double closing;

  const StatementTotals({
    required this.opening,
    required this.totalDebit,
    required this.totalCredit,
    required this.closing,
  });
}

/// Totals of [entries] (as returned by `CustomerRepository.getStatement`,
/// oldest first).
StatementTotals summarizeStatement(List<StatementEntry> entries) {
  var opening = 0.0;
  var debit = 0.0;
  var credit = 0.0;
  for (final e in entries) {
    if (e.kind == StatementEntryKind.opening) {
      opening += e.debit - e.credit;
    } else {
      debit += e.debit;
      credit += e.credit;
    }
  }
  final closing = entries.isEmpty ? 0.0 : entries.last.balance;
  return StatementTotals(
    opening: opening,
    totalDebit: debit,
    totalCredit: credit,
    closing: closing,
  );
}

/// The particulars text of one entry: "Opening balance", "Sale · INV-0007"
/// or "Payment received · INV-0007" (the reference is left out when null).
String statementParticulars(StatementEntry e, StatementLabels labels) {
  final ref = e.reference?.trim();
  String withRef(String label) =>
      ref == null || ref.isEmpty ? label : '$label · $ref';
  switch (e.kind) {
    case StatementEntryKind.opening:
      return labels.openingBalance;
    case StatementEntryKind.sale:
      return withRef(labels.sale);
    case StatementEntryKind.payment:
      return withRef(labels.paymentReceived);
  }
}

/// A balance as printed: the amount, with "(Advance)" when the customer has
/// paid more than they owe.
String statementBalance(
  double balance,
  String Function(double) money,
  StatementLabels labels,
) {
  if (balance < -0.005) return '${money(-balance)} (${labels.advance})';
  return money(balance.abs() < 0.005 ? 0 : balance);
}

/// Table rows for [entries]; zero debits / credits print as blank cells.
List<StatementLine> buildStatementLines(
  List<StatementEntry> entries, {
  required String Function(double) money,
  required String Function(DateTime) date,
  StatementLabels labels = const StatementLabels(),
}) {
  String amount(double v) => v.abs() < 0.005 ? '' : money(v);
  return [
    for (final e in entries)
      StatementLine(
        date: date(e.date),
        particulars: statementParticulars(e, labels),
        debit: amount(e.debit),
        credit: amount(e.credit),
        balance: statementBalance(e.balance, money, labels),
      ),
  ];
}

/// Rupees with 2 decimals and Indian (12,34,567.00) or international
/// (1,234,567.00) grouping.
String statementMoney(double v, {String symbol = '₹', bool indian = true}) {
  final pattern = indian ? '#,##,##0.00' : '#,##0.00';
  return '$symbol${NumberFormat(pattern, 'en_US').format(v)}';
}

/// Builds and shares customer statements as PDF.
class StatementPdf {
  static String _fileDate(DateTime d) => DateFormat('yyyyMMdd', 'en_US').format(d);

  /// The statement as PDF bytes. [regular] / [bold] default to the PDF
  /// built-in Helvetica (no ₹ glyph); the app passes the bundled Figtree.
  static Future<Uint8List> build({
    required ShopProfile shop,
    required Customer customer,
    required List<StatementEntry> entries,
    DateTime? from,
    DateTime? to,
    DateTime? generatedAt,
    String Function(double)? money,
    StatementLabels labels = const StatementLabels(),
    pw.Font? regular,
    pw.Font? bold,
  }) async {
    final fmtMoney = money ?? (v) => statementMoney(v);
    final dateFmt = DateFormat('dd MMM yyyy', 'en_US');
    final lines = buildStatementLines(
      entries,
      money: fmtMoney,
      date: dateFmt.format,
      labels: labels,
    );
    final totals = summarizeStatement(entries);
    final generated = generatedAt ?? DateTime.now();

    final theme = regular != null
        ? pw.ThemeData.withFont(base: regular, bold: bold ?? regular)
        : null;
    final doc = pw.Document(
      theme: theme,
      title: labels.title,
      author: shop.businessName ?? shop.shopOwnerName,
    );

    final shopName = _firstNonBlank([shop.businessName, shop.shopOwnerName]);
    final shopLines = <String>[
      if (_has(shop.address)) shop.address!.trim(),
      if (_has(shop.state)) shop.state!.trim(),
      if (_has(shop.phone)) '${labels.phone}: ${shop.phone!.trim()}',
      if (_has(shop.email)) '${labels.email}: ${shop.email!.trim()}',
      if (_has(shop.gstin)) '${labels.gstin}: ${shop.gstin!.trim()}',
    ];

    final address = [
      customer.billingAddress1,
      customer.billingAddress2,
      [customer.billingCity, customer.billingState, customer.billingPincode]
          .where(_has)
          .map((s) => s!.trim())
          .join(', '),
    ].where(_has).map((s) => s!.trim()).toList();
    final customerLines = <String>[
      if (customer.isBusiness &&
          _has(customer.businessName) &&
          customer.businessName!.trim() != customer.name.trim())
        customer.name.trim(),
      if (customer.phone.isNotEmpty) '${labels.phone}: ${customer.fullPhone}',
      if (_has(customer.email)) '${labels.email}: ${customer.email!.trim()}',
      if (_has(customer.gstin)) '${labels.gstin}: ${customer.gstin!.trim()}',
      ...address,
    ];

    final periodText = from == null && to == null
        ? labels.allTransactions
        : '${from != null ? dateFmt.format(from) : '…'} – '
            '${dateFmt.format(to ?? generated)}';

    const grey = PdfColors.grey700;
    const small = pw.TextStyle(fontSize: 9, color: grey);

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(36, 36, 36, 36),
        footer: (ctx) => pw.Container(
          alignment: pw.Alignment.centerRight,
          margin: const pw.EdgeInsets.only(top: 8),
          child: pw.Text(
            '${ctx.pageNumber} / ${ctx.pagesCount}',
            style: small,
          ),
        ),
        build: (ctx) => [
          // ── Shop header ─────────────────────────────
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    if (shopName != null)
                      pw.Text(
                        shopName,
                        style: pw.TextStyle(
                          fontSize: 18,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    for (final l in shopLines)
                      pw.Padding(
                        padding: const pw.EdgeInsets.only(top: 2),
                        child: pw.Text(l, style: small),
                      ),
                  ],
                ),
              ),
              pw.SizedBox(width: 16),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    labels.title,
                    style: pw.TextStyle(
                      fontSize: 14,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text('${labels.period}: $periodText', style: small),
                  pw.SizedBox(height: 2),
                  pw.Text(
                    '${labels.generatedOn}: ${dateFmt.format(generated)}',
                    style: small,
                  ),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 14),
          pw.Divider(color: PdfColors.grey400, thickness: 0.5),
          pw.SizedBox(height: 8),

          // ── Customer ────────────────────────────────
          pw.Text(labels.billTo.toUpperCase(), style: small),
          pw.SizedBox(height: 3),
          pw.Text(
            customer.displayName,
            style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
          ),
          for (final l in customerLines)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 2),
              child: pw.Text(l, style: small),
            ),
          pw.SizedBox(height: 14),

          // ── Summary ─────────────────────────────────
          pw.Row(
            children: [
              _summaryBox(labels.openingBalance,
                  statementBalance(totals.opening, fmtMoney, labels)),
              pw.SizedBox(width: 8),
              _summaryBox(labels.totalDebit, fmtMoney(totals.totalDebit)),
              pw.SizedBox(width: 8),
              _summaryBox(labels.totalCredit, fmtMoney(totals.totalCredit)),
              pw.SizedBox(width: 8),
              _summaryBox(labels.closingBalance,
                  statementBalance(totals.closing, fmtMoney, labels),
                  strong: true),
            ],
          ),
          pw.SizedBox(height: 14),

          // ── Ledger ──────────────────────────────────
          if (lines.isEmpty)
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(vertical: 12),
              child: pw.Text(labels.noTransactions, style: small),
            )
          else
            _table(lines, labels, totals, fmtMoney),
        ],
      ),
    );
    return doc.save();
  }

  /// Builds the statement with the bundled font and opens the share sheet.
  static Future<void> share({
    required ShopProfile shop,
    required Customer customer,
    required List<StatementEntry> entries,
    DateTime? from,
    DateTime? to,
    String Function(double)? money,
  }) async {
    final regular = pw.Font.ttf(
        await rootBundle.load('assets/fonts/Figtree-Regular.ttf'));
    final bold =
        pw.Font.ttf(await rootBundle.load('assets/fonts/Figtree-Bold.ttf'));
    final now = DateTime.now();
    final bytes = await build(
      shop: shop,
      customer: customer,
      entries: entries,
      from: from,
      to: to,
      generatedAt: now,
      money: money,
      regular: regular,
      bold: bold,
    );
    final safeName = customer.displayName
        .replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    await Printing.sharePdf(
      bytes: bytes,
      filename:
          'statement_${safeName.isEmpty ? customer.id ?? 'customer' : safeName}_${_fileDate(now)}.pdf',
    );
  }

  static bool _has(String? s) => s != null && s.trim().isNotEmpty;

  static String? _firstNonBlank(List<String?> values) {
    for (final v in values) {
      if (_has(v)) return v!.trim();
    }
    return null;
  }

  static pw.Widget _summaryBox(String label, String value,
      {bool strong = false}) {
    return pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.all(8),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: PdfColors.grey400, width: 0.5),
          borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(label,
                style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
            pw.SizedBox(height: 3),
            pw.Text(
              value,
              style: pw.TextStyle(
                fontSize: strong ? 11 : 10,
                fontWeight: strong ? pw.FontWeight.bold : pw.FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }

  static const _alignments = <int, pw.Alignment>{
    0: pw.Alignment.centerLeft,
    1: pw.Alignment.centerLeft,
    2: pw.Alignment.centerRight,
    3: pw.Alignment.centerRight,
    4: pw.Alignment.centerRight,
  };

  static pw.Widget _table(
    List<StatementLine> lines,
    StatementLabels labels,
    StatementTotals totals,
    String Function(double) money,
  ) {
    final headerStyle = pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold);
    const cellStyle = pw.TextStyle(fontSize: 9);
    final boldStyle = pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold);

    pw.Widget cell(String text, int column, pw.TextStyle style) => pw.Container(
          constraints: const pw.BoxConstraints(minHeight: 20),
          padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
          alignment: _alignments[column],
          child: pw.Text(text, style: style),
        );

    final headers = [
      labels.date,
      labels.particulars,
      labels.debit,
      labels.credit,
      labels.balance,
    ];
    final footer = [
      '',
      labels.closingBalance,
      money(totals.totalDebit),
      money(totals.totalCredit),
      statementBalance(totals.closing, money, labels),
    ];

    return pw.Table(
      border: const pw.TableBorder(
        horizontalInside: pw.BorderSide(color: PdfColors.grey300, width: 0.5),
        top: pw.BorderSide(color: PdfColors.grey500, width: 0.5),
        bottom: pw.BorderSide(color: PdfColors.grey500, width: 0.5),
      ),
      columnWidths: const {
        0: pw.IntrinsicColumnWidth(),
        1: pw.FlexColumnWidth(3),
        2: pw.IntrinsicColumnWidth(),
        3: pw.IntrinsicColumnWidth(),
        4: pw.IntrinsicColumnWidth(),
      },
      children: [
        pw.TableRow(
          repeat: true,
          decoration: const pw.BoxDecoration(color: PdfColors.grey200),
          children: [
            for (var i = 0; i < headers.length; i++)
              cell(headers[i], i, headerStyle),
          ],
        ),
        for (final l in lines)
          pw.TableRow(
            children: [
              for (var i = 0; i < 5; i++) cell(l.cells[i], i, cellStyle),
            ],
          ),
        pw.TableRow(
          decoration: const pw.BoxDecoration(color: PdfColors.grey100),
          children: [
            for (var i = 0; i < footer.length; i++) cell(footer[i], i, boldStyle),
          ],
        ),
      ],
    );
  }
}
