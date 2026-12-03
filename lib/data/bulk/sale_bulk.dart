import '../../core/utils/phone_utils.dart';
import '../../domain/entities/payment.dart';
import '../../domain/entities/sale_entity.dart';
import '../../domain/repositories/sales_repository.dart';
import '../ai/export/export_table.dart';
import 'bulk_common.dart';

/// Sales as a sheet, one row per item: rows with the same invoice number
/// make one sale, and a row without one is a sale of its own. The template,
/// the export and the import share the columns.
///
/// Imported sales are past sales: their items are not linked to products,
/// so stock is not changed. A sale whose invoice number is already in the
/// app is left alone, so importing the same sheet twice adds nothing.
/// Sale-wide cells (date, customer, status, payment, notes) are read from a
/// sale's first row.
class SaleBulk {
  final SalesRepository sales;
  final DateTime Function() now;

  SaleBulk(this.sales, {DateTime Function()? now}) : now = now ?? DateTime.now;

  static const date = BulkColumn('Date', ExportColumnKind.text, ['Sale date', 'Bill date', 'Time']);
  static const invoice = BulkColumn('Invoice', ExportColumnKind.code, ['Invoice no', 'Invoice number', 'Bill no', 'Bill number']);
  static const customer = BulkColumn('Customer', ExportColumnKind.text, ['Customer name', 'Name']);
  static const phone = BulkColumn('Phone', ExportColumnKind.code, ['Mobile', 'Customer phone']);
  static const item = BulkColumn('Item', ExportColumnKind.text, ['Product', 'Product name', 'Item name', 'Description']);
  static const qty = BulkColumn('Quantity', ExportColumnKind.number, ['Qty']);
  static const price = BulkColumn('Unit price', ExportColumnKind.money, ['Price', 'Rate', 'Selling price']);
  static const cost = BulkColumn('Unit cost', ExportColumnKind.money, ['Cost', 'Cost price', 'Buying price']);
  static const itemDiscount = BulkColumn('Item discount %', ExportColumnKind.number, ['Discount %', 'Item discount']);
  static const gst = BulkColumn('GST %', ExportColumnKind.number, ['GST', 'Tax %']);
  static const status = BulkColumn('Status', ExportColumnKind.text, ['Payment status']);
  static const method = BulkColumn('Payment method', ExportColumnKind.text, ['Method', 'Paid by', 'Mode']);
  static const paid = BulkColumn('Paid now', ExportColumnKind.money, ['Paid', 'Amount paid']);
  static const saleDiscount = BulkColumn('Sale discount %', ExportColumnKind.number, ['Bill discount %']);
  static const notes = BulkColumn('Notes', ExportColumnKind.text, ['Note', 'Remarks']);

  static const columns = [date, invoice, customer, phone, item, qty, price, cost, itemDiscount, gst, status, method, paid, saleDiscount, notes];

  static const _paid = 'paid';
  static const _payLater = 'pay later';

  ExportTable template() => ExportTable(
    columns: [for (final c in columns) c.export],
    rows: const [
      ['2026-11-01 10:30', 'OLD-0001', 'Ritu Sharma', '9876543210', 'Basmati rice 1 kg', 2, 120, 90, 0, 5, _paid, 'cash', null, 0, null],
      ['2026-11-01 10:30', 'OLD-0001', 'Ritu Sharma', '9876543210', 'Sugar 1 kg', 1, 48, 40, 0, 5, _paid, 'cash', null, 0, null],
      ['2026-11-02 17:00', 'OLD-0002', 'Das Traders', '9123456780', 'Phone repair', 1, 300, 0, 0, 18, _payLater, 'online', 100, 0, 'Pays Friday'],
    ],
  );

  Future<ExportTable> export() async {
    final list = (await sales.getAllSales()).toList()
      ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
    final rows = <List<Object?>>[];
    for (final s in list) {
      final first = s.effectiveItems.isEmpty ? null : s.effectiveItems.first;
      for (final i in s.effectiveItems) {
        final head = identical(i, first);
        rows.add([
          bulkDate(s.timestamp),
          s.invoiceNumber,
          s.customerName,
          s.customerPhone,
          i.name,
          i.quantity,
          i.unitPrice,
          i.unitCost,
          i.discountPercent,
          i.taxRate,
          s.isPayLater ? _payLater : _paid,
          s.paymentType,
          head && s.isPayLater ? s.amountPaid : null,
          head ? s.discount : null,
          head ? s.notes : null,
        ]);
      }
    }
    return ExportTable(columns: [for (final c in columns) c.export], rows: rows);
  }

  static bool _isPayLater(String v) {
    final k = v.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
    return k.contains('later') || k.contains('due') || k.contains('credit') || k.contains('unpaid') || k == 'udhar';
  }

  static String _method(String v) {
    final k = v.toLowerCase();
    return k.contains('online') || k.contains('upi') || k.contains('card') || k.contains('bank')
        ? PaymentMethod.online
        : PaymentMethod.cash;
  }

  Future<BulkPlan> plan(String csv) async {
    final sheet = BulkSheet.read(csv, columns, required: item);
    if (sheet == null) {
      return BulkPlan(toAdd: 0, toUpdate: 0, issues: const [BulkRowIssue(1, BulkIssue.noHeader)]);
    }
    final known = {
      for (final s in await sales.getAllSales())
        if (s.invoiceNumber?.trim().isNotEmpty ?? false) s.invoiceNumber!.trim().toLowerCase(),
    };

    // Rows grouped into sales, in sheet order.
    final groups = <String, List<int>>{};
    for (var i = 0; i < sheet.length; i++) {
      final inv = sheet.text(i, invoice)?.toLowerCase();
      groups.putIfAbsent(inv ?? '#row$i', () => []).add(i);
    }

    final issues = <BulkRowIssue>[];
    final steps = <Future<void> Function()>[];
    final lines = <int>[];
    var adds = 0, unchanged = 0;

    for (final entry in groups.entries) {
      final rows = entry.value;
      final head = rows.first;
      final line = sheet.lineOf(head);
      if (!entry.key.startsWith('#row') && known.contains(entry.key)) {
        unchanged++;
        continue;
      }
      BulkRowIssue? problem;
      final items = <SaleItemEntity>[];
      for (final r in rows) {
        final name = sheet.text(r, item);
        if (name == null) {
          problem = BulkRowIssue(sheet.lineOf(r), BulkIssue.missingItem);
          break;
        }
        final n = <BulkColumn, double?>{};
        for (final c in [qty, price, cost, itemDiscount, gst]) {
          try {
            n[c] = parseBulkNumber(sheet.cell(r, c));
          } on FormatException {
            problem = BulkRowIssue(sheet.lineOf(r), BulkIssue.badNumber, c.header);
            break;
          }
        }
        if (problem != null) break;
        if (n[price] == null) {
          problem = BulkRowIssue(sheet.lineOf(r), BulkIssue.badNumber, price.header);
          break;
        }
        items.add(SaleItemEntity(
          name: name,
          quantity: (n[qty] ?? 1) <= 0 ? 1 : (n[qty] ?? 1),
          unitPrice: n[price]!,
          unitCost: n[cost] ?? 0,
          discountPercent: (n[itemDiscount] ?? 0).clamp(0, 100).toDouble(),
          taxRate: n[gst] ?? 0,
        ));
      }
      if (problem != null) {
        issues.add(problem);
        continue;
      }

      DateTime? at;
      double? paidNow, discount;
      try {
        at = parseBulkDate(sheet.cell(head, date));
      } on FormatException {
        issues.add(BulkRowIssue(line, BulkIssue.badDate, date.header));
        continue;
      }
      try {
        paidNow = parseBulkNumber(sheet.cell(head, paid));
        discount = parseBulkNumber(sheet.cell(head, saleDiscount));
      } on FormatException {
        issues.add(BulkRowIssue(line, BulkIssue.badNumber, paid.header));
        continue;
      }
      final payLater = _isPayLater(sheet.cell(head, status));
      final number = normalizePhone(sheet.cell(head, phone));
      if (payLater && number.isEmpty) {
        issues.add(BulkRowIssue(line, BulkIssue.payLaterNeedsPhone));
        continue;
      }
      final pct = (discount ?? 0).clamp(0, 100).toDouble();
      final summary = SaleEntity.summaryFrom(items, pct);
      final paymentType = _method(sheet.cell(head, method));
      final sale = SaleEntity(
        productName: summary.label,
        buyingPrice: summary.totalCost,
        sellingPrice: summary.subtotal,
        discountedPrice: summary.finalTotal,
        discount: pct,
        paymentType: paymentType,
        status: payLater ? SaleStatus.payLater : SaleStatus.paid,
        customerName: sheet.text(head, customer),
        customerPhone: number.isEmpty ? null : number,
        countryCode: defaultCountryCode,
        notes: sheet.text(head, notes),
        timestamp: at ?? now(),
        items: items,
        invoiceNumber: sheet.text(head, invoice),
      );
      final initial = payLater && (paidNow ?? 0) > 0
          ? InitialPayment(amount: paidNow!.clamp(0, summary.finalTotal).toDouble(), method: paymentType)
          : null;
      adds++;
      steps.add(() => sales.addSale(sale, initialPayment: initial));
      lines.add(line);
    }
    return BulkPlan(toAdd: adds, toUpdate: 0, unchanged: unchanged, issues: issues, steps: steps, stepLines: lines);
  }
}
