import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:vecvel_daily_sales/data/datasources/local/app_database.dart';
import 'package:vecvel_daily_sales/data/repositories/customer_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/payment_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/sales_repository_impl.dart';
import 'package:vecvel_daily_sales/domain/entities/customer.dart';
import 'package:vecvel_daily_sales/domain/entities/payment.dart';
import 'package:vecvel_daily_sales/domain/entities/sale_entity.dart';

import 'test_helpers.dart';

void main() {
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

  DateTime day(int d) => DateTime(2026, 3, d, 10);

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

  Future<int> customer({double opening = 0}) => customers.addCustomer(Customer(
        name: 'Asha',
        phone: '9876543210',
        openingBalance: opening,
        createdAt: day(1),
        updatedAt: day(1),
      ));

  Future<void> backdate(int id, DateTime at) => (db.update(db.customers)
        ..where((t) => t.id.equals(id)))
      .write(CustomersCompanion(createdAt: Value(at.millisecondsSinceEpoch)));

  test('a payment settles the opening balance, then the oldest sales', () async {
    final c = await customer(opening: 100);
    await backdate(c, day(1));
    final newer = await sale(c, 300, 'pay later', day(5));
    final older = await sale(c, 200, 'pay later', day(3));
    await sale(c, 999, 'paid', day(4));

    expect((await customers.getCustomer(c))!.totalDue, 600);

    final ids = await payments.recordPayment(
        customerId: c, amount: 350, method: 'cash', note: 'part', at: day(6));
    expect(ids, hasLength(3));

    final rows = await payments.getPayments(c);
    expect(rows.map((p) => (p.saleId, p.amount)).toSet(), {
      (null, 100.0),
      (older, 200.0),
      (newer, 50.0),
    });
    expect(rows.firstWhere((p) => p.saleId == older).saleInvoiceNumber, isNotNull);
    expect(rows.every((p) => p.note == 'part' && p.method == 'cash'), isTrue);

    final o = (await sales.getSale(older))!;
    final n = (await sales.getSale(newer))!;
    expect(o.status, 'paid'); // flipped
    expect(o.amountDue, 0);
    expect(n.status, 'pay later');
    expect(n.amountPaid, 50);
    expect(n.amountDue, 250);

    final summary = (await customers.getCustomer(c))!;
    expect(summary.totalDue, 250);
    expect(summary.dueSalesCount, 1);
    expect(summary.totalBilled, 1499);
    expect(summary.totalPaid, 100 + 1499 - 250);
  });

  test('over-payment and non-positive amounts are refused; tiny excess is capped', () async {
    final c = await customer();
    final s = await sale(c, 100, 'pay later', day(2));
    await expectLater(
        payments.recordPayment(customerId: c, amount: 100.01, method: 'cash'),
        throwsArgumentError);
    await expectLater(
        payments.recordPayment(customerId: c, amount: 0, method: 'cash'),
        throwsArgumentError);
    await expectLater(payments.recordSalePayment(s, 101, 'cash'), throwsArgumentError);
    expect(await payments.getPayments(c), isEmpty);

    await payments.recordPayment(customerId: c, amount: 100.004, method: 'online');
    final p = (await payments.getPayments(c)).single;
    expect(p.amount, 100);
    expect((await sales.getSale(s))!.status, 'paid');
    // Nothing due any more.
    await expectLater(
        payments.recordPayment(customerId: c, amount: 1, method: 'cash'),
        throwsArgumentError);
  });

  test('sale payments flip the status; deleting one flips it back', () async {
    final c = await customer();
    final s = await sale(c, 100, 'pay later', day(2));
    final p1 = await payments.recordSalePayment(s, 60, 'cash', at: day(3));
    expect((await sales.getSale(s))!.amountDue, 40);
    final p2 = await payments.recordSalePayment(s, 40, 'online', note: 'upi', at: day(4));
    var got = (await sales.getSale(s))!;
    expect(got.status, 'paid');
    expect(got.amountPaid, 100);

    final forSale = await payments.getSalePayments(s);
    expect(forSale.map((p) => p.id), [p2, p1]); // newest first

    await payments.deletePayment(p2);
    got = (await sales.getSale(s))!;
    expect(got.status, 'pay later');
    expect(got.amountDue, 40);
    expect((await customers.getCustomer(c))!.totalDue, 40);

    // Deleting the sale removes its payments.
    await sales.deleteSale(s);
    expect(await payments.getPayments(c), isEmpty);
  });

  test('editing a sale settled by payments to a higher total reopens it', () async {
    final c = await customer();
    final s = await sale(c, 100, 'pay later', day(2));
    await payments.recordSalePayment(s, 100, 'cash', at: day(3));
    var got = (await sales.getSale(s))!;
    expect(got.status, 'paid');

    // The edit form loads the settled sale as "paid" and an item is added.
    await sales.updateSale(got.copyWith(sellingPrice: 150, discountedPrice: 150));
    got = (await sales.getSale(s))!;
    expect(got.status, 'pay later');
    expect(got.amountDue, 50);
    expect((await customers.getCustomer(c))!.totalDue, 50);
    expect((await customers.getStatement(c)).last.balance, 50);

    // A sale recorded as paid (no payments) stays paid when edited.
    final cash = await sale(c, 80, 'paid', day(4));
    final cashSale = (await sales.getSale(cash))!;
    await sales.updateSale(cashSale.copyWith(sellingPrice: 90, discountedPrice: 90));
    expect((await sales.getSale(cash))!.status, 'paid');
  });

  test('sales list totals use amountDue (Home Pending)', () async {
    final c = await customer();
    final s = await sale(c, 100, 'pay later', day(2));
    await payments.recordSalePayment(s, 30, 'cash');
    final all = await sales.getAllSales();
    expect(all.single.amountPaid, 30);
    expect(all.fold<double>(0, (t, s) => t + s.amountDue), 70);
    final ranged = await sales.getSalesByRange(day(1), day(3));
    expect(ranged.single.amountDue, 70);
  });

  test('statement runs debit/credit balances and carries the opening', () async {
    final c = await customer(opening: 50);
    await backdate(c, day(1));
    final s1 = await sale(c, 200, 'pay later', day(3));
    await sale(c, 80, 'paid', day(4));
    await payments.recordPayment(customerId: c, amount: 120, method: 'cash', at: day(5));
    await sale(c, 30, 'pay later', day(7));

    final all = await customers.getStatement(c);
    expect(all.map((e) => e.kind), [
      StatementEntryKind.opening,
      StatementEntryKind.sale,
      StatementEntryKind.sale,
      StatementEntryKind.payment, // opening part (50)
      StatementEntryKind.payment, // s1 part (70)
      StatementEntryKind.sale,
    ]);
    expect(all.map((e) => e.balance), [50, 250, 250, 200, 130, 160]);
    expect(all[2].debit, 80);
    expect(all[2].credit, 80); // paid at sale time
    expect(all[1].reference, (await sales.getSale(s1))!.invoiceNumber);
    expect(all.last.balance, (await customers.getCustomer(c))!.totalDue);

    final ranged = await customers.getStatement(c, from: day(5), to: day(5));
    expect(ranged.first.kind, StatementEntryKind.opening);
    expect(ranged.first.balance, 250); // carried in
    expect(ranged.first.debit, 250);
    expect(ranged.map((e) => e.balance), [250, 200, 130]);

    final empty = await customers.getStatement(c, from: day(20));
    expect(empty.single.balance, 160);
  });
}
