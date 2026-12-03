import 'dart:typed_data';

import 'package:pdf/pdf.dart' show PdfTooBigPageException;
import 'package:salescheck_ai/salescheck_ai.dart';

import '../../../domain/entities/product_entity.dart';
import '../../../domain/entities/sale_entity.dart';
import '../export/csv_export.dart';
import '../export/export_table.dart';
import '../export/pdf_export.dart';
import 'common.dart';
import 'labels/report_labels.dart';

export '../export/pdf_export.dart'
    show PdfFallbackLoader, PdfThemeLoader, loadFigtreeTheme, loadIndicFallback;

/// The export tools: export_data.
///
/// [pdfTheme] loads the PDF fonts; the default is the bundled Figtree (₹
/// sign, Latin text). [pdfFallback] adds fonts for names typed in another
/// script; the default tries Noto Sans Devanagari and Bengali and prints
/// with Figtree alone when they can't be had (offline).
///
/// PDFs keep their labels in English, like the statement PDF, because
/// Figtree has no Indic glyphs and the pdf package doesn't shape Indic
/// text; CSV sheets use the translated [ShopToolContext.labels].
List<AiTool> exportTools(
  ShopToolContext ctx, {
  PdfThemeLoader? pdfTheme,
  PdfFallbackLoader? pdfFallback,
}) => [
  ExportDataTool(
    ctx,
    pdfTheme: pdfTheme ?? loadFigtreeTheme,
    pdfFallback: pdfFallback ?? loadIndicFallback,
  ),
];

/// Makes a PDF or a CSV sheet of products, sales, customer dues,
/// purchases or expenses and hands it to the chat to open or share. It
/// changes no shop data, so it runs without a confirmation card.
class ExportDataTool extends AiTool {
  final ShopToolContext ctx;
  final PdfThemeLoader pdfTheme;
  final PdfFallbackLoader pdfFallback;

  /// Pages a PDF may take before the export gives up.
  final int pdfMaxPages;

  const ExportDataTool(
    this.ctx, {
    this.pdfTheme = loadFigtreeTheme,
    this.pdfFallback = loadIndicFallback,
    this.pdfMaxPages = reportPdfMaxPages,
  });

  static const tooManyRows =
      'Too many rows for a PDF: ask the user for a shorter period, or a '
      'sheet (CSV).';

  static const kinds = [
    'products',
    'sales',
    'customer_dues',
    'purchases',
    'expenses',
  ];

  static const formats = ['pdf', 'csv'];

  /// Exports that cover a date range.
  static const dated = {'sales', 'purchases', 'expenses'};

  @override
  AiToolKind get kind => AiToolKind.read;

  @override
  AiToolSpec get spec => const AiToolSpec(
    name: 'export_data',
    description:
        'Makes a file the user can open or share: a PDF, or a sheet (CSV '
        'file that opens in Excel and Google Sheets). what: products '
        '(price list and stock), sales, customer_dues (who owes how '
        'much), purchases or expenses. format is required: if the user '
        'did not say PDF or sheet/Excel, ask them, never guess. sales, '
        'purchases and expenses also need start_date and end_date: work '
        'out "this month" from today\'s date, but if the user named no '
        'period, ask them. The chat shows the file to the user; just say '
        'it is ready.',
    parameters: {
      'type': 'object',
      'properties': {
        'what': {'type': 'string', 'enum': kinds},
        'format': {
          'type': 'string',
          'enum': formats,
          'description': 'pdf, or csv for a sheet (Excel, Google Sheets).',
        },
        'start_date': {
          'type': 'string',
          'description':
              'First day, YYYY-MM-DD. Needed for sales, purchases, '
              'expenses.',
        },
        'end_date': {
          'type': 'string',
          'description':
              'Last day, YYYY-MM-DD (included). Needed for sales, '
              'purchases, expenses.',
        },
      },
      'required': ['what', 'format'],
    },
  );

  /// The translated labels for sheets; English for PDFs (see
  /// [exportTools]).
  ReportToolLabels _labelsFor(String format) =>
      format == 'pdf' ? const ReportToolLabels() : ctx.labels.report;

  /// "sheet", "excel" and the like mean csv.
  static String? _format(Map<String, Object?> args) {
    final v = args.optString('format')?.toLowerCase();
    if (v == null) return null;
    const sheet = {
      'csv',
      'sheet',
      'sheets',
      'excel',
      'xls',
      'xlsx',
      'spreadsheet',
      'google sheets',
    };
    if (sheet.contains(v)) return 'csv';
    if (v == 'pdf') return 'pdf';
    throw const AiToolError('format must be pdf or csv (a sheet).');
  }

  @override
  Future<Object?> run(Map<String, Object?> args) async {
    final sink = ctx.need(ctx.exports, 'Exporting');

    final whatText = args.optString('what');
    final what = whatText == null ? null : args.optEnum('what', kinds);
    // Say so before asking the user anything when this app has no such data.
    if (what == 'purchases') ctx.need(ctx.purchases, 'Purchases');
    if (what == 'expenses') ctx.need(ctx.expenses, 'Expenses');
    final format = _format(args);
    final needsDates = what == null || dated.contains(what);
    final hasDates =
        args.optString('start_date') != null &&
        args.optString('end_date') != null;

    final ask = <String>[
      if (what == null)
        'what to export (products, sales, customer dues, purchases or '
            'expenses)',
      if (what != null && needsDates && !hasDates)
        'which dates the ${what.replaceAll('_', ' ')} file should cover '
            '(a start date and an end date, or a period like "this month")',
      if (format == null)
        'whether they want a PDF or a sheet (CSV, opens in Excel and '
            'Google Sheets)',
    ];
    if (ask.isNotEmpty) {
      throw AiToolError('Ask the user ${ask.join(', and ')}.');
    }

    DateTime? start, end;
    if (dated.contains(what)) {
      start = parseIsoDate('start_date', args.reqString('start_date'));
      end = parseIsoDate('end_date', args.reqString('end_date'));
      if (end.isBefore(start)) {
        throw const AiToolError('end_date is before start_date.');
      }
    }

    final today = ctx.now();
    final l = _labelsFor(format!);
    final data = switch (what!) {
      'products' => await _products(l),
      'sales' => await _sales(l, start!, end!),
      'customer_dues' => await _dues(l),
      'purchases' => await _purchases(l, start!, end!),
      _ => await _expenses(l, start!, end!),
    };

    final range = start == null
        ? null
        : {'start_date': isoDate(start), 'end_date': isoDate(end!)};
    if (data.table.rows.isEmpty) {
      return {
        'what': what,
        ...?range,
        'rows': 0,
        'file': null,
        'message': 'Nothing to export, so no file was made.',
      };
    }

    if (format == 'pdf' && data.table.rows.length > maxPdfRows) {
      throw const AiToolError(tooManyRows);
    }

    final baseName = start == null
        ? l.fileNameOn(data.title, isoDate(today))
        : l.fileNameRange(data.title, isoDate(start), isoDate(end!));
    final Uint8List bytes;
    final String mime;
    if (format == 'csv') {
      bytes = buildCsv(data.table);
      mime = 'text/csv';
    } else {
      final report = ExportReport(
        title: data.title,
        shopName: await _shopName(),
        period: start == null
            ? (l.asOf, l.formatDate(today))
            : (l.period, l.dateRange(l.formatDate(start), l.formatDate(end!))),
        generated: (l.generatedOn, l.formatDate(today)),
        totalsTitle: l.totals,
        totals: data.totals,
        table: data.table,
        noRows: l.noRows,
        pageOf: l.pageOf,
      );
      try {
        bytes = await buildReportPdf(
          report,
          money: ctx.formatMoney,
          number: formatQtyNum,
          theme: await pdfTheme(),
          fallback: pdfFallback,
          maxPages: pdfMaxPages,
        );
      } on PdfTooBigPageException {
        throw const AiToolError(tooManyRows);
      }
      mime = 'application/pdf';
    }
    final file = await sink.save(
      name: '${safeFileName(baseName)}.$format',
      mimeType: mime,
      bytes: bytes,
    );
    return {
      'file': file.name,
      'rows': data.table.rows.length,
      'format': format,
      'what': what,
      ...?range,
    };
  }

  Future<String?> _shopName() async {
    final repo = ctx.shopProfile;
    if (repo == null) return null;
    try {
      final p = await repo.get();
      for (final n in [p.businessName, p.shopOwnerName]) {
        final t = n?.trim();
        if (t != null && t.isNotEmpty) return t;
      }
    } catch (_) {}
    return null;
  }

  // ------------------------------------------------------------- tables

  Future<_Export> _products(ReportToolLabels l) async {
    final products = await ctx.products.getProducts();
    var stockValue = 0.0;
    final rows = <List<Object?>>[];
    for (final p in products) {
      if (p.tracksStock && p.stockQty > 0) {
        stockValue += p.stockQty * p.costPrice;
      }
      rows.add([
        p.name,
        switch (p.type) {
          ProductType.stock => l.stockType,
          ProductType.nonStock => l.nonStockType,
          ProductType.service => l.serviceType,
        },
        p.unit?.trim() ?? '',
        p.costPrice,
        p.sellingPrice,
        p.tracksStock ? p.stockQty : null,
        p.taxRate,
        p.hsnCode ?? '',
        p.barcode ?? '',
      ]);
    }
    return _Export(
      title: l.productsTitle,
      totals: [
        (l.productsCount, '${products.length}'),
        (l.stockValue, ctx.formatMoney(stockValue)),
      ],
      table: ExportTable(
        columns: [
          ExportColumn(l.product),
          ExportColumn(l.type),
          ExportColumn(l.unit),
          ExportColumn(l.costPrice, ExportColumnKind.money),
          ExportColumn(l.sellingPrice, ExportColumnKind.money),
          ExportColumn(l.stock, ExportColumnKind.number),
          ExportColumn(l.gstRate, ExportColumnKind.number),
          ExportColumn(l.hsnCode, ExportColumnKind.code),
          ExportColumn(l.barcode, ExportColumnKind.code),
        ],
        rows: rows,
      ),
    );
  }

  String _items(ReportToolLabels l, List<SaleItemEntity> items) => items
      .map((i) => l.itemLine(i.name.trim(), formatQty(i.quantity)))
      .join('; ');

  Future<_Export> _sales(
    ReportToolLabels l,
    DateTime start,
    DateTime end,
  ) async {
    // Oldest first, like a statement.
    final sales = (await ctx.sales.getSalesByRange(
      start,
      end,
    )).reversed.toList();
    var revenue = 0.0, profit = 0.0, due = 0.0;
    final rows = <List<Object?>>[];
    for (final s in sales) {
      revenue += s.discountedPrice;
      profit += s.profit;
      due += s.amountDue;
      final name = s.customerName?.trim();
      rows.add([
        isoDateTime(s.timestamp),
        s.invoiceNumber ?? '',
        name == null || name.isEmpty ? l.walkIn : name,
        _items(l, s.effectiveItems),
        s.isPayLater ? l.payLater : l.paidStatus,
        l.methodName(s.paymentType),
        money(s.discountedPrice),
        money(s.profit),
        money(s.discountedPrice - s.amountDue),
        money(s.amountDue),
      ]);
    }
    return _Export(
      title: l.salesTitle,
      totals: [
        (l.salesCount, '${sales.length}'),
        (l.revenue, ctx.formatMoney(revenue)),
        (l.profit, ctx.formatMoney(profit)),
        (l.collected, ctx.formatMoney(revenue - due)),
        (l.stillDue, ctx.formatMoney(due)),
      ],
      table: ExportTable(
        columns: [
          ExportColumn(l.date),
          ExportColumn(l.invoice),
          ExportColumn(l.customer),
          ExportColumn(l.items),
          ExportColumn(l.status),
          ExportColumn(l.method),
          ExportColumn(l.total, ExportColumnKind.money),
          ExportColumn(l.profit, ExportColumnKind.money),
          ExportColumn(l.paid, ExportColumnKind.money),
          ExportColumn(l.due, ExportColumnKind.money),
        ],
        rows: rows,
      ),
    );
  }

  Future<_Export> _dues(ReportToolLabels l) async {
    final owing =
        (await ctx.customers.getCustomers()).where((c) => c.hasDue).toList()
          ..sort((a, b) => b.totalDue.compareTo(a.totalDue));
    final total = owing.fold(0.0, (s, c) => s + c.totalDue);
    return _Export(
      title: l.customerDuesTitle,
      totals: [
        (l.customersCount, '${owing.length}'),
        (l.totalDue, ctx.formatMoney(total)),
      ],
      table: ExportTable(
        columns: [
          ExportColumn(l.customer),
          ExportColumn(l.phone),
          ExportColumn(l.due, ExportColumnKind.money),
          ExportColumn(l.dueSales, ExportColumnKind.number),
          ExportColumn(l.lastSale),
        ],
        rows: [
          for (final c in owing)
            [
              c.displayName,
              c.customer.fullPhone,
              money(c.totalDue),
              c.dueSalesCount,
              c.lastSaleAt == null ? '' : isoDate(c.lastSaleAt!),
            ],
        ],
      ),
    );
  }

  Future<_Export> _purchases(
    ReportToolLabels l,
    DateTime start,
    DateTime end,
  ) async {
    final repo = ctx.need(ctx.purchases, 'Purchases');
    final purchases = (await repo.getPurchases(
      from: start,
      to: end,
    )).reversed.toList();
    final total = purchases.fold(0.0, (s, p) => s + p.total);
    return _Export(
      title: l.purchasesTitle,
      totals: [
        (l.purchasesCount, '${purchases.length}'),
        (l.total, ctx.formatMoney(total)),
      ],
      table: ExportTable(
        columns: [
          ExportColumn(l.date),
          ExportColumn(l.supplier),
          ExportColumn(l.billNumber, ExportColumnKind.code),
          ExportColumn(l.items),
          ExportColumn(l.method),
          ExportColumn(l.total, ExportColumnKind.money),
        ],
        rows: [
          for (final p in purchases)
            [
              isoDate(p.timestamp),
              p.supplierName?.trim() ?? '',
              p.billNumber?.trim() ?? '',
              p.items
                  .map((i) => l.itemLine(i.name.trim(), formatQty(i.quantity)))
                  .join('; '),
              l.methodName(p.paymentType),
              money(p.total),
            ],
        ],
      ),
    );
  }

  Future<_Export> _expenses(
    ReportToolLabels l,
    DateTime start,
    DateTime end,
  ) async {
    final repo = ctx.need(ctx.expenses, 'Expenses');
    final expenses = (await repo.getExpenses(
      from: start,
      to: end,
    )).reversed.toList();
    final total = expenses.fold(0.0, (s, e) => s + e.amount);
    return _Export(
      title: l.expensesTitle,
      totals: [
        (l.expensesCount, '${expenses.length}'),
        (l.totalSpent, ctx.formatMoney(total)),
      ],
      table: ExportTable(
        columns: [
          ExportColumn(l.date),
          ExportColumn(l.category),
          ExportColumn(l.note),
          ExportColumn(l.method),
          ExportColumn(l.amount, ExportColumnKind.money),
        ],
        rows: [
          for (final e in expenses)
            [
              isoDate(e.timestamp),
              l.categoryName(e.category),
              e.note?.trim() ?? '',
              l.methodName(e.paymentType),
              money(e.amount),
            ],
        ],
      ),
    );
  }
}

/// [formatQty] for a cell value.
String formatQtyNum(num v) => formatQty(v.toDouble());

class _Export {
  final String title;
  final List<(String, String)> totals;
  final ExportTable table;

  const _Export({
    required this.title,
    required this.totals,
    required this.table,
  });
}
