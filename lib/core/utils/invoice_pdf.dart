/// GST invoice for a sale: the tax maths ([computeInvoice]), the amount in
/// words ([amountInWords]), the PDF ([buildInvoicePdf]) and sharing it
/// ([shareInvoice]).
///
/// Prices in the app are tax-INCLUSIVE: a line's amount (after its own
/// discount and the sale discount) already contains GST, so
/// taxable = amount / (1 + rate / 100) and tax = amount − taxable.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/widgets.dart' show BuildContext;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../domain/entities/customer.dart';
import '../../domain/entities/sale_entity.dart';
import '../../domain/entities/shop_profile.dart';
import '../../domain/repositories/customer_repository.dart';
import '../../domain/repositories/sales_repository.dart';
import '../../domain/repositories/shop_profile_repository.dart';
import '../../l10n/gen_l10n/app_localizations.dart';
import '../di/injection.dart';
import '../theme/app_toast.dart';
import 'currency_utils.dart';
import 'gst.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  Tax maths
// ─────────────────────────────────────────────────────────────────────────────

/// Rounds to paise.
double _paise(double v) => (v * 100).roundToDouble() / 100;

/// One invoice line. [amount] is what the customer pays for the line, tax
/// included, after the line discount and its share of the sale discount.
class InvoiceLine {
  final int index;
  final String name;
  final String? hsnCode;
  final double quantity;
  final double unitPrice;
  final double taxRate;
  final double amount;
  final double taxable;

  const InvoiceLine({
    required this.index,
    required this.name,
    required this.hsnCode,
    required this.quantity,
    required this.unitPrice,
    required this.taxRate,
    required this.amount,
    required this.taxable,
  });

  /// Rate × qty, before any discount.
  double get gross => unitPrice * quantity;

  /// Line and sale discount combined, so Rate × Qty × (1 − disc) = [amount].
  double get discountPercent => gross > 0 ? (1 - amount / gross) * 100 : 0;

  double get tax => _paise(amount - taxable);
}

/// Taxes of all lines sharing one GST rate.
class InvoiceTaxRow {
  final double rate;
  final double taxable;
  final double cgst;
  final double sgst;
  final double igst;

  const InvoiceTaxRow({
    required this.rate,
    required this.taxable,
    required this.cgst,
    required this.sgst,
    required this.igst,
  });

  double get tax => _paise(cgst + sgst + igst);
}

class InvoiceTotals {
  final List<InvoiceLine> lines;

  /// Rates above 0%, lowest first.
  final List<InvoiceTaxRow> taxRows;

  /// True → IGST; false → CGST + SGST.
  final bool interState;

  /// Σ rate × qty, before any discount.
  final double subtotal;

  /// [subtotal] − [total]: line and sale discounts together.
  final double discount;

  /// Σ line amounts, tax included (the sale's final total).
  final double total;
  final double taxable;
  final double cgst;
  final double sgst;
  final double igst;

  /// The amount billed: exactly [total] (no round-off, so the invoice, the
  /// sale and the customer's dues always show the same figure).
  final double grandTotal;
  final double paid;
  final double balanceDue;

  const InvoiceTotals({
    required this.lines,
    required this.taxRows,
    required this.interState,
    required this.subtotal,
    required this.discount,
    required this.total,
    required this.taxable,
    required this.cgst,
    required this.sgst,
    required this.igst,
    required this.grandTotal,
    required this.paid,
    required this.balanceDue,
  });

  double get totalTax => _paise(cgst + sgst + igst);
}

/// A comparable key for a state given as a name ("Assam") or GST code ("18").
String? _stateKey(String? state) {
  final s = state?.trim();
  if (s == null || s.isEmpty) return null;
  final byName = stateByName(s);
  if (byName != null) return byName.code;
  if (RegExp(r'^\d{1,2}$').hasMatch(s)) return stateByCode(s)?.code ?? s;
  return s.toLowerCase();
}

/// Inter-state (IGST) only when both states are known and differ; an
/// unknown state on either side is treated as intra-state (CGST + SGST).
bool isInterState(String? shopState, String? customerState) {
  final a = _stateKey(shopState);
  final b = _stateKey(customerState);
  return a != null && b != null && a != b;
}

/// The shop's state: its profile state, else the one in its GSTIN.
String? shopStateOf(ShopProfile shop) {
  final s = shop.state?.trim();
  if (s != null && s.isNotEmpty) return s;
  return stateByCode(stateCodeFromGstin(shop.gstin ?? ''))?.name;
}

/// The customer's state (place of supply): billing state, else the one in
/// their GSTIN.
String? customerStateOf(Customer? customer) {
  if (customer == null) return null;
  final s = customer.billingState?.trim();
  if (s != null && s.isNotEmpty) return s;
  return stateByCode(stateCodeFromGstin(customer.gstin ?? ''))?.name;
}

/// Splits [sale] into invoice lines and taxes. Line amounts follow the
/// sale's stored final total exactly (rounding goes to the last line).
///
/// Paid / balance: a sale with nothing due is fully paid; otherwise
/// balance = grand total − payments so far.
InvoiceTotals computeInvoice(
  SaleEntity sale, {
  String? shopState,
  String? customerState,
}) {
  final items = sale.effectiveItems;
  final inter = isInterState(shopState, customerState);

  var lineSum = 0.0;
  var subtotal = 0.0;
  for (final i in items) {
    lineSum += i.lineTotal;
    subtotal += i.unitPrice * i.quantity;
  }
  final total = _paise(sale.discountedPrice);
  // Share of the sale discount; also absorbs older sales whose final total
  // was typed rather than derived from the lines.
  final factor = lineSum > 0 ? total / lineSum : 0.0;

  final lines = <InvoiceLine>[];
  var assigned = 0.0;
  for (var n = 0; n < items.length; n++) {
    final i = items[n];
    final isLast = n == items.length - 1;
    final amount = isLast && lineSum > 0
        ? _paise(total - assigned)
        : _paise(i.lineTotal * factor);
    assigned += amount;
    final rate = i.taxRate < 0 ? 0.0 : i.taxRate;
    final hsn = i.hsnCode?.trim();
    lines.add(InvoiceLine(
      index: n + 1,
      name: i.name,
      hsnCode: hsn == null || hsn.isEmpty ? null : hsn,
      quantity: i.quantity,
      unitPrice: i.unitPrice,
      taxRate: rate,
      amount: amount,
      taxable: _paise(amount / (1 + rate / 100)),
    ));
  }

  final byRate = <double, (double taxable, double tax)>{};
  for (final l in lines) {
    if (l.taxRate <= 0) continue;
    final prev = byRate[l.taxRate] ?? (0.0, 0.0);
    byRate[l.taxRate] = (prev.$1 + l.taxable, prev.$2 + l.tax);
  }
  final rates = byRate.keys.toList()..sort();
  final taxRows = <InvoiceTaxRow>[];
  for (final rate in rates) {
    final (taxable, tax) = byRate[rate]!;
    final t = _paise(tax);
    final half = _paise(t / 2);
    taxRows.add(InvoiceTaxRow(
      rate: rate,
      taxable: _paise(taxable),
      cgst: inter ? 0 : half,
      sgst: inter ? 0 : _paise(t - half),
      igst: inter ? t : 0,
    ));
  }

  final sumTotal = _paise(lines.fold(0.0, (s, l) => s + l.amount));
  final grand = sumTotal;
  final due = sale.hasDue;
  return InvoiceTotals(
    lines: lines,
    taxRows: taxRows,
    interState: inter,
    subtotal: _paise(subtotal),
    discount: _paise(subtotal - sumTotal),
    total: sumTotal,
    taxable: _paise(lines.fold(0.0, (s, l) => s + l.taxable)),
    cgst: _paise(taxRows.fold(0.0, (s, r) => s + r.cgst)),
    sgst: _paise(taxRows.fold(0.0, (s, r) => s + r.sgst)),
    igst: _paise(taxRows.fold(0.0, (s, r) => s + r.igst)),
    grandTotal: grand,
    paid: due ? _paise(sale.amountPaid) : grand,
    balanceDue: due ? math.max(0.0, _paise(grand - sale.amountPaid)) : 0,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
//  Amount in words (Indian numbering)
// ─────────────────────────────────────────────────────────────────────────────

const List<String> _ones = [
  'Zero', 'One', 'Two', 'Three', 'Four', 'Five', 'Six', 'Seven', 'Eight',
  'Nine', 'Ten', 'Eleven', 'Twelve', 'Thirteen', 'Fourteen', 'Fifteen',
  'Sixteen', 'Seventeen', 'Eighteen', 'Nineteen',
];
const List<String> _tens = [
  '', '', 'Twenty', 'Thirty', 'Forty', 'Fifty', 'Sixty', 'Seventy', 'Eighty',
  'Ninety',
];

String _below100(int n) {
  if (n < 20) return _ones[n];
  final t = _tens[n ~/ 10];
  return n % 10 == 0 ? t : '$t ${_ones[n % 10]}';
}

String _below1000(int n) {
  final parts = <String>[];
  if (n >= 100) parts.add('${_ones[n ~/ 100]} Hundred');
  if (n % 100 != 0) parts.add(_below100(n % 100));
  return parts.join(' ');
}

/// A whole number in words with lakh and crore: 125050 → "One Lakh Twenty
/// Five Thousand Fifty".
String numberInIndianWords(int n) {
  if (n == 0) return 'Zero';
  if (n < 0) return 'Minus ${numberInIndianWords(-n)}';
  final parts = <String>[];
  final crore = n ~/ 10000000;
  final lakh = (n ~/ 100000) % 100;
  final thousand = (n ~/ 1000) % 100;
  final rest = n % 1000;
  if (crore > 0) parts.add('${numberInIndianWords(crore)} Crore');
  if (lakh > 0) parts.add('${_below100(lakh)} Lakh');
  if (thousand > 0) parts.add('${_below100(thousand)} Thousand');
  if (rest > 0) parts.add(_below1000(rest));
  return parts.join(' ');
}

/// "Rupees One Lakh Twenty Five Thousand Fifty Only", with
/// "and Fifty Paise" when there are paise.
String amountInWords(double amount) {
  final cents = (amount.abs() * 100).round();
  final rupees = cents ~/ 100;
  final paise = cents % 100;
  final buffer = StringBuffer('Rupees ${numberInIndianWords(rupees)}');
  if (paise > 0) buffer.write(' and ${_below100(paise)} Paise');
  buffer.write(' Only');
  return buffer.toString();
}

// ─────────────────────────────────────────────────────────────────────────────
//  UPI
// ─────────────────────────────────────────────────────────────────────────────

String _upiEncode(String v) => Uri.encodeComponent(v).replaceAll('%40', '@');

/// `upi://pay?...` link that pre-fills [amount] for [upiId].
String invoiceUpiLink({
  required String upiId,
  required String payeeName,
  required double amount,
  String? note,
}) {
  final params = <String>[
    'pa=${_upiEncode(upiId.trim())}',
    if (payeeName.trim().isNotEmpty) 'pn=${_upiEncode(payeeName.trim())}',
    'am=${amount.toStringAsFixed(2)}',
    'cu=INR',
    if (note != null && note.trim().isNotEmpty) 'tn=${_upiEncode(note.trim())}',
  ];
  return 'upi://pay?${params.join('&')}';
}

// ─────────────────────────────────────────────────────────────────────────────
//  PDF
// ─────────────────────────────────────────────────────────────────────────────

pw.ThemeData? _cachedTheme;

/// Figtree (it has the ₹ glyph); `null` when the font can't be loaded.
Future<pw.ThemeData?> _loadTheme() async {
  if (_cachedTheme != null) return _cachedTheme;
  try {
    final regular =
        pw.Font.ttf(await rootBundle.load('assets/fonts/Figtree-Regular.ttf'));
    final bold =
        pw.Font.ttf(await rootBundle.load('assets/fonts/Figtree-Bold.ttf'));
    return _cachedTheme = pw.ThemeData.withFont(base: regular, bold: bold);
  } catch (_) {
    return null;
  }
}

String? _clean(String? v) {
  final t = v?.trim();
  return t == null || t.isEmpty ? null : t;
}

String _stateWithCode(String state) {
  final s = stateByName(state) ?? stateByCode(state);
  return s == null ? state : '${s.name} (${s.code})';
}

/// The invoice for [sale] as PDF bytes. [customer] is the linked customer
/// (null for a walk-in sale: the sale's name/phone snapshot is used).
Future<Uint8List> buildInvoicePdf(
  SaleEntity sale,
  ShopProfile shop,
  Customer? customer, {
  String currencySymbol = '₹',
}) async {
  final theme = await _loadTheme();
  // The built-in PDF font has no ₹ glyph.
  final symbol =
      theme == null && currencySymbol == '₹' ? 'Rs. ' : currencySymbol;
  final moneyFormat = NumberFormat('#,##,##0.00', 'en_US');
  String money(double v) =>
      '${v < -0.004 ? '-' : ''}$symbol${moneyFormat.format(v.abs())}';
  String number(double v) => NumberFormat('#,##0.##', 'en_US').format(v);

  final shopState = shopStateOf(shop);
  final customerState = customerStateOf(customer);
  final totals = computeInvoice(
    sale,
    shopState: shopState,
    customerState: customerState,
  );
  final hasGstin = _clean(shop.gstin) != null;
  final showTax = hasGstin || totals.totalTax > 0;

  const ink = PdfColors.grey900;
  const muted = PdfColors.grey700;
  const line = PdfColors.grey400;
  const fill = PdfColors.grey200;
  const small = pw.TextStyle(fontSize: 9, color: muted);
  const body = pw.TextStyle(fontSize: 9.5, color: ink);
  final bold = pw.TextStyle(fontSize: 9.5, color: ink, fontWeight: pw.FontWeight.bold);

  // ── Header: shop + invoice meta ──
  final shopName = _clean(shop.businessName) ?? _clean(shop.shopOwnerName) ?? '';
  final shopLines = <String>[
    if (_clean(shop.businessName) != null && _clean(shop.shopOwnerName) != null)
      shop.shopOwnerName!.trim(),
    ...?_clean(shop.address)?.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty),
    if (shopState != null) _stateWithCode(shopState),
    if (_clean(shop.phone) != null) 'Phone: ${shop.phone!.trim()}',
    if (_clean(shop.email) != null) 'Email: ${shop.email!.trim()}',
    if (hasGstin) 'GSTIN: ${shop.gstin!.trim().toUpperCase()}',
  ];

  final header = pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Expanded(
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            if (shopName.isNotEmpty)
              pw.Text(shopName,
                  style: pw.TextStyle(
                      fontSize: 16, fontWeight: pw.FontWeight.bold, color: ink)),
            pw.SizedBox(height: 4),
            for (final l in shopLines)
              pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 1.5),
                child: pw.Text(l, style: small),
              ),
          ],
        ),
      ),
      pw.SizedBox(width: 16),
      pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.end,
        children: [
          pw.Text(hasGstin ? 'TAX INVOICE' : 'INVOICE',
              style: pw.TextStyle(
                  fontSize: 18,
                  fontWeight: pw.FontWeight.bold,
                  color: ink,
                  letterSpacing: 0.5)),
          pw.SizedBox(height: 6),
          if (_clean(sale.invoiceNumber) != null)
            pw.Text('Invoice No: ${sale.invoiceNumber!.trim()}', style: bold),
          pw.SizedBox(height: 2),
          pw.Text('Date: ${DateFormat('dd MMM yyyy', 'en_US').format(sale.timestamp)}',
              style: body),
        ],
      ),
    ],
  );

  // ── Bill to ──
  final snapshotName = _clean(sale.customerName);
  final snapshotPhone = _clean(sale.customerPhone);
  final billName = customer != null ? customer.displayName : snapshotName;
  final contact = customer != null &&
          customer.isBusiness &&
          _clean(customer.businessName) != null &&
          customer.name.trim() != customer.displayName.trim()
      ? customer.name.trim()
      : null;
  final phone = customer != null
      ? _clean(customer.phone) == null
          ? null
          : '${customer.countryCode} ${customer.phone}'.trim()
      : snapshotPhone == null
          ? null
          : '${_clean(sale.countryCode) ?? ''} $snapshotPhone'.trim();
  final address = customer == null
      ? const <String>[]
      : [
          _clean(customer.billingAddress1),
          _clean(customer.billingAddress2),
          [_clean(customer.billingCity), _clean(customer.billingPincode)]
              .whereType<String>()
              .join(' - '),
        ].whereType<String>().where((l) => l.isNotEmpty).toList();
  final supply = customerState ?? shopState;

  final billTo = pw.Container(
    width: double.infinity,
    padding: const pw.EdgeInsets.all(10),
    decoration: pw.BoxDecoration(
      border: pw.Border.all(color: line, width: 0.6),
      borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
    ),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text('Bill to', style: small),
        pw.SizedBox(height: 3),
        pw.Text(billName ?? 'Walk-in customer',
            style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: ink)),
        if (contact != null) pw.Text(contact, style: body),
        if (phone != null) pw.Text('Phone: $phone', style: body),
        if (_clean(customer?.gstin) != null)
          pw.Text('GSTIN: ${customer!.gstin!.trim().toUpperCase()}', style: body),
        for (final l in address) pw.Text(l, style: body),
        if (showTax && supply != null)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 2),
            child: pw.Text('Place of supply: ${_stateWithCode(supply)}', style: body),
          ),
      ],
    ),
  );

  // ── Items table ──
  pw.Widget cell(String text,
          {pw.TextStyle? style, pw.Alignment align = pw.Alignment.centerRight}) =>
      pw.Container(
        alignment: align,
        padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: pw.Text(text, style: style ?? body),
      );
  String pct(double v) {
    if (v.abs() < 0.005) return '0';
    return NumberFormat('0.##', 'en_US').format(v);
  }

  final headers = showTax
      ? ['#', 'Item', 'HSN/SAC', 'Qty', 'Rate', 'Disc %', 'Taxable value', 'GST %', 'Amount']
      : ['#', 'Item', 'Qty', 'Rate', 'Disc %', 'Amount'];
  final itemsTable = pw.Table(
    border: pw.TableBorder(
      top: const pw.BorderSide(color: line, width: 0.6),
      bottom: const pw.BorderSide(color: line, width: 0.6),
      horizontalInside: const pw.BorderSide(color: line, width: 0.4),
    ),
    columnWidths: showTax
        ? const {
            0: pw.FixedColumnWidth(18),
            1: pw.FlexColumnWidth(3),
            2: pw.IntrinsicColumnWidth(),
            3: pw.IntrinsicColumnWidth(),
            4: pw.IntrinsicColumnWidth(),
            5: pw.IntrinsicColumnWidth(),
            6: pw.IntrinsicColumnWidth(),
            7: pw.IntrinsicColumnWidth(),
            8: pw.IntrinsicColumnWidth(),
          }
        : const {
            0: pw.FixedColumnWidth(18),
            1: pw.FlexColumnWidth(3),
            2: pw.IntrinsicColumnWidth(),
            3: pw.IntrinsicColumnWidth(),
            4: pw.IntrinsicColumnWidth(),
            5: pw.IntrinsicColumnWidth(),
          },
    children: [
      pw.TableRow(
        decoration: const pw.BoxDecoration(color: fill),
        children: [
          for (var i = 0; i < headers.length; i++)
            cell(headers[i],
                style: bold,
                align: i <= 1 ? pw.Alignment.centerLeft : pw.Alignment.centerRight),
        ],
      ),
      for (final l in totals.lines)
        pw.TableRow(children: [
          cell('${l.index}', align: pw.Alignment.centerLeft),
          cell(l.name, align: pw.Alignment.centerLeft),
          if (showTax) cell(l.hsnCode ?? '-'),
          cell(number(l.quantity)),
          cell(money(l.unitPrice)),
          cell(pct(l.discountPercent)),
          if (showTax) cell(money(l.taxable)),
          if (showTax) cell(pct(l.taxRate)),
          cell(money(l.amount)),
        ]),
    ],
  );

  // ── Tax summary ──
  pw.Widget? taxSummary;
  if (showTax && totals.taxRows.isNotEmpty) {
    final taxHeaders = totals.interState
        ? ['GST %', 'Taxable value', 'IGST', 'Total tax']
        : ['GST %', 'Taxable value', 'CGST', 'SGST', 'Total tax'];
    taxSummary = pw.Table(
      border: pw.TableBorder.all(color: line, width: 0.4),
      children: [
        pw.TableRow(
          decoration: const pw.BoxDecoration(color: fill),
          children: [for (final h in taxHeaders) cell(h, style: bold)],
        ),
        for (final r in totals.taxRows)
          pw.TableRow(children: [
            cell('${pct(r.rate)}%'),
            cell(money(r.taxable)),
            if (totals.interState) cell(money(r.igst)) else ...[
              cell(money(r.cgst)),
              cell(money(r.sgst)),
            ],
            cell(money(r.tax)),
          ]),
      ],
    );
  }

  // ── Totals ──
  pw.Widget totalRow(String label, String value, {bool strong = false}) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 2),
        child: pw.Row(children: [
          pw.Expanded(
              child: pw.Text(label, style: strong ? bold.copyWith(fontSize: 11) : body)),
          pw.SizedBox(width: 12),
          pw.Text(value, style: strong ? bold.copyWith(fontSize: 11) : body),
        ]),
      );
  final totalsBlock = pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: [
      totalRow('Subtotal', money(totals.subtotal)),
      if (totals.discount.abs() >= 0.005)
        totalRow('Discount', '-${money(totals.discount)}'),
      if (showTax) ...[
        totalRow('Taxable value', money(totals.taxable)),
        if (totals.interState)
          totalRow('IGST', money(totals.igst))
        else ...[
          totalRow('CGST', money(totals.cgst)),
          totalRow('SGST', money(totals.sgst)),
        ],
      ],
      pw.Divider(color: line, thickness: 0.6, height: 8),
      totalRow('Grand total', money(totals.grandTotal), strong: true),
      pw.SizedBox(height: 2),
      totalRow('Paid', money(totals.paid)),
      totalRow('Balance due', money(totals.balanceDue), strong: totals.balanceDue > 0),
    ],
  );

  // ── UPI QR ──
  final upiId = _clean(shop.upiId);
  pw.Widget? upiBlock;
  if (upiId != null && totals.balanceDue > 0) {
    final link = invoiceUpiLink(
      upiId: upiId,
      payeeName: shopName,
      amount: totals.balanceDue,
      note: sale.invoiceNumber,
    );
    upiBlock = pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        pw.BarcodeWidget(
          barcode: pw.Barcode.qrCode(),
          data: link,
          width: 84,
          height: 84,
          color: ink,
          drawText: false,
        ),
        pw.SizedBox(width: 10),
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text('Scan to pay ${money(totals.balanceDue)}', style: bold),
            pw.SizedBox(height: 2),
            pw.Text('UPI ID: $upiId', style: small),
          ],
        ),
      ],
    );
  }

  final doc = pw.Document(
    theme: theme,
    title: sale.invoiceNumber ?? 'Invoice',
    author: shopName.isEmpty ? null : shopName,
  );
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(32, 32, 32, 28),
      footer: (ctx) => pw.Center(
        child: pw.Column(children: [
          if (ctx.pageNumber == ctx.pagesCount)
            pw.Text('Thank you',
                style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: ink)),
          if (ctx.pagesCount > 1)
            pw.Text('Page ${ctx.pageNumber} of ${ctx.pagesCount}', style: small),
        ]),
      ),
      build: (ctx) => [
        header,
        pw.SizedBox(height: 14),
        billTo,
        pw.SizedBox(height: 14),
        itemsTable,
        pw.SizedBox(height: 12),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              flex: 6,
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  ?taxSummary,
                  if (symbol.contains('₹') || symbol.startsWith('Rs')) ...[
                    pw.SizedBox(height: 10),
                    pw.Text('Amount in words', style: small),
                    pw.SizedBox(height: 2),
                    pw.Text(amountInWords(totals.grandTotal), style: bold),
                  ],
                  if (upiBlock != null) ...[
                    pw.SizedBox(height: 12),
                    upiBlock,
                  ],
                ],
              ),
            ),
            pw.SizedBox(width: 20),
            pw.Expanded(flex: 4, child: totalsBlock),
          ],
        ),
      ],
    ),
  );
  return doc.save();
}

// ─────────────────────────────────────────────────────────────────────────────
//  Share
// ─────────────────────────────────────────────────────────────────────────────

String _fileName(SaleEntity sale) {
  final n = _clean(sale.invoiceNumber) ?? 'invoice-${sale.id ?? ''}';
  return '${n.replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_')}.pdf';
}

/// Builds the invoice for the saved [sale] (re-read so payments are current)
/// and opens the share sheet. Shows an error toast when it fails.
Future<void> shareInvoice(BuildContext context, SaleEntity sale) async {
  final failed = AppLocalizations.of(context)?.invoiceFailed ??
      "Couldn't create the invoice.";
  try {
    final id = sale.id;
    final fresh = id == null ? sale : await sl<SalesRepository>().getSale(id) ?? sale;
    final shop = await sl<ShopProfileRepository>().get();
    final customerId = fresh.customerId;
    final customer = customerId == null
        ? null
        : (await sl<CustomerRepository>().getCustomer(customerId))?.customer;
    final bytes = await buildInvoicePdf(
      fresh,
      shop,
      customer,
      currencySymbol: CurrencyUtils.currencySymbol,
    );
    await Printing.sharePdf(bytes: bytes, filename: _fileName(fresh));
  } catch (_) {
    if (context.mounted) AppToast.showError(context, title: failed);
  }
}
