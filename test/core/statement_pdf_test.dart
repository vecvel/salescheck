import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:vecvel_daily_sales/core/utils/statement_pdf.dart';
import 'package:vecvel_daily_sales/data/datasources/local/app_database.dart';
import 'package:vecvel_daily_sales/data/repositories/customer_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/payment_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/sales_repository_impl.dart';
import 'package:vecvel_daily_sales/domain/entities/customer.dart';
import 'package:vecvel_daily_sales/domain/entities/payment.dart';
import 'package:vecvel_daily_sales/domain/entities/sale_entity.dart';
import 'package:vecvel_daily_sales/domain/entities/shop_profile.dart';

import '../data/test_helpers.dart';

String _money(double v) => 'Rs${v.toStringAsFixed(2)}';
String _date(DateTime d) => DateFormat('dd/MM/yyyy', 'en_US').format(d);

pw.Font _font(String weight) {
  final bytes = File('assets/fonts/Figtree-$weight.ttf').readAsBytesSync();
  return pw.Font.ttf(ByteData.view(Uint8List.fromList(bytes).buffer));
}

void main() {
  DateTime day(int d) => DateTime(2026, 3, d, 10);

  group('statement rows', () {
    final entries = [
      StatementEntry(
        date: day(1),
        kind: StatementEntryKind.opening,
        debit: 100,
        balance: 100,
      ),
      StatementEntry(
        date: day(3),
        kind: StatementEntryKind.sale,
        reference: 'INV-0001',
        debit: 500,
        balance: 600,
        sourceId: 1,
      ),
      StatementEntry(
        date: day(4),
        kind: StatementEntryKind.sale,
        reference: 'INV-0002',
        debit: 200,
        credit: 200,
        balance: 600,
        sourceId: 2,
      ),
      StatementEntry(
        date: day(5),
        kind: StatementEntryKind.payment,
        reference: 'INV-0001',
        credit: 250,
        balance: 350,
        sourceId: 9,
      ),
      StatementEntry(
        date: day(6),
        kind: StatementEntryKind.payment,
        credit: 400,
        balance: -50,
        sourceId: 10,
      ),
    ];

    test('formats date, particulars, debit, credit and balance', () {
      final lines =
          buildStatementLines(entries, money: _money, date: _date);
      expect(lines, hasLength(5));
      expect(lines[0].cells,
          ['01/03/2026', 'Opening balance', 'Rs100.00', '', 'Rs100.00']);
      expect(lines[1].cells,
          ['03/03/2026', 'Sale · INV-0001', 'Rs500.00', '', 'Rs600.00']);
      expect(lines[2].debit, 'Rs200.00');
      expect(lines[2].credit, 'Rs200.00');
      expect(lines[3].cells, [
        '05/03/2026',
        'Payment received · INV-0001',
        '',
        'Rs250.00',
        'Rs350.00',
      ]);
      // No reference: label alone. A negative balance is an advance.
      expect(lines[4].particulars, 'Payment received');
      expect(lines[4].balance, 'Rs50.00 (Advance)');
    });

    test('custom labels are used', () {
      const labels = StatementLabels(
        sale: 'Bill',
        paymentReceived: 'Paid',
        openingBalance: 'B/F',
      );
      final lines = buildStatementLines(entries,
          money: _money, date: _date, labels: labels);
      expect(lines.map((l) => l.particulars).toList(),
          ['B/F', 'Bill · INV-0001', 'Bill · INV-0002', 'Paid · INV-0001', 'Paid']);
    });

    test('totals: opening excluded from debit/credit, closing = last balance',
        () {
      final t = summarizeStatement(entries);
      expect(t.opening, 100);
      expect(t.totalDebit, 700);
      expect(t.totalCredit, 850);
      expect(t.closing, -50);
      expect(t.opening + t.totalDebit - t.totalCredit, t.closing);
    });

    test('empty statement', () {
      final t = summarizeStatement(const []);
      expect(t.opening, 0);
      expect(t.closing, 0);
      expect(buildStatementLines(const [], money: _money, date: _date), isEmpty);
    });

    test('statementMoney groups Indian or international with 2 decimals', () {
      expect(statementMoney(1234567.5), '₹12,34,567.50');
      expect(statementMoney(1234567.5, indian: false, symbol: r'$'),
          r'$1,234,567.50');
      expect(statementMoney(0), '₹0.00');
    });
  });

  group('with the repositories', () {
    late AppDatabase db;
    late SalesRepositoryImpl sales;
    late CustomerRepositoryImpl customers;
    late PaymentRepositoryImpl payments;

    setUp(() {
      db = memoryDb();
      sales = SalesRepositoryImpl(db);
      customers = CustomerRepositoryImpl(db);
      payments = PaymentRepositoryImpl(db);
    });
    tearDown(() => db.close());

    Future<int> sale(int customerId, double total, String status, DateTime at) =>
        sales.addSale(SaleEntity(
          productName: 'Item',
          buyingPrice: 0,
          sellingPrice: total,
          discountedPrice: total,
          discount: 0,
          paymentType: 'cash',
          status: status,
          timestamp: at,
          customerId: customerId,
        ));

    test('statement lines and totals match the customer due; PDF builds',
        () async {
      final id = await customers.addCustomer(Customer(
        name: 'Asha',
        phone: '9876543210',
        openingBalance: 100,
        billingCity: 'Guwahati',
        createdAt: day(1),
        updatedAt: day(1),
      ));
      // addCustomer stamps "now"; put the opening balance before the sales.
      await (db.update(db.customers)..where((t) => t.id.equals(id))).write(
          CustomersCompanion(createdAt: Value(day(1).millisecondsSinceEpoch)));
      await sale(id, 500, SaleStatus.payLater, day(3));
      await sale(id, 200, SaleStatus.paid, day(4));
      await payments.recordPayment(
          customerId: id, amount: 250, method: 'cash', at: day(5));

      final summary = (await customers.getCustomer(id))!;
      final entries = await customers.getStatement(id);
      final totals = summarizeStatement(entries);
      expect(totals.closing, closeTo(summary.totalDue, 0.005));
      expect(summary.totalDue, closeTo(350, 0.005));

      final lines = buildStatementLines(entries, money: _money, date: _date);
      // Opening, two sales, then the payment split (opening 100 + sale 150).
      expect(lines.first.particulars, 'Opening balance');
      expect(lines.where((l) => l.particulars.startsWith('Sale')), hasLength(2));
      expect(
          lines.where((l) => l.particulars.startsWith('Payment received')),
          hasLength(2));
      expect(lines.last.balance, 'Rs350.00');

      // A period from day 4 carries everything earlier into the opening line.
      final ranged =
          await customers.getStatement(id, from: day(4), to: day(31));
      final rangedTotals = summarizeStatement(ranged);
      expect(ranged.first.kind, StatementEntryKind.opening);
      expect(rangedTotals.opening, closeTo(600, 0.005));
      expect(rangedTotals.closing, closeTo(350, 0.005));

      final bytes = await StatementPdf.build(
        shop: const ShopProfile(
          businessName: 'Ram Kirana',
          address: 'MG Road',
          gstin: '18AABCU9603R1ZM',
          phone: '9000000000',
        ),
        customer: summary.customer,
        entries: ranged,
        from: day(4),
        to: day(31),
        generatedAt: day(31),
        regular: _font('Regular'),
        bold: _font('Bold'),
      );
      expect(bytes.length, greaterThan(1000));
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    });

    test('an empty statement still builds a PDF', () async {
      final bytes = await StatementPdf.build(
        shop: const ShopProfile(),
        customer: Customer(
          id: 1,
          name: 'Nobody',
          phone: '9000000001',
          createdAt: day(1),
          updatedAt: day(1),
        ),
        entries: const [],
        regular: _font('Regular'),
        bold: _font('Bold'),
      );
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    });
  });
}
