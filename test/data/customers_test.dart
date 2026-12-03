import 'package:flutter_test/flutter_test.dart';
import 'package:vecvel_daily_sales/data/datasources/local/app_database.dart';
import 'package:vecvel_daily_sales/data/repositories/customer_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/sales_repository_impl.dart';
import 'package:vecvel_daily_sales/domain/entities/customer.dart';
import 'package:vecvel_daily_sales/domain/entities/payment.dart';
import 'package:vecvel_daily_sales/domain/entities/sale_entity.dart';
import 'package:vecvel_daily_sales/domain/repositories/customer_repository.dart';

import 'test_helpers.dart';

void main() {
  late AppDatabase db;
  late SalesRepositoryImpl sales;
  late CustomerRepositoryImpl customers;

  setUp(() {
    db = memoryDb();
    sales = SalesRepositoryImpl(db);
    customers = CustomerRepositoryImpl(db);
  });
  tearDown(() => db.close());

  SaleEntity saleFor(String phone, String status, double total,
          {String? name = 'Anita', String? cc, DateTime? at}) =>
      SaleEntity(
        productName: 'Shirt',
        buyingPrice: total / 2,
        sellingPrice: total,
        discountedPrice: total,
        discount: 0,
        paymentType: 'cash',
        status: status,
        customerName: name,
        customerPhone: phone,
        countryCode: cc,
        timestamp: at ?? t0,
      );

  Customer person(String name, String phone) =>
      Customer(name: name, phone: phone, createdAt: t0, updatedAt: t0);

  test('customer totals count only pay-later sales as due', () async {
    await sales.addSale(saleFor('1111111111', 'pay later', 500));
    await sales.addSale(saleFor('1111111111', 'paid', 300));
    await sales.addSale(saleFor('1111111111', 'pay later', 200));
    await sales.addSale(saleFor('2222222222', 'paid', 100));

    final list = await customers.getCustomers();
    final anita = list.firstWhere((c) => c.phone == '1111111111');
    final paidUp = list.firstWhere((c) => c.phone == '2222222222');

    expect(anita.salesCount, 3);
    expect(anita.dueSalesCount, 2);
    expect(anita.totalDue, 700);
    expect(anita.totalBilled, 1000);
    expect(anita.totalPaid, 300);
    expect(anita.totalProfit, 500);
    expect(anita.hasDue, isTrue);
    expect(paidUp.dueSalesCount, 0);
    expect(paidUp.totalDue, 0);
    expect(paidUp.hasDue, isFalse);
  });

  test('addSale finds or creates the customer by normalised phone', () async {
    final a = await sales.addSale(saleFor('+91 98765 43210', 'paid', 10));
    final b = await sales.addSale(saleFor('09876543210', 'paid', 10, name: 'Anita K'));
    final c = await sales.addSale(saleFor('98765 43210', 'paid', 10, cc: '+44'));
    final none = await sales.addSale(saleFor('', 'paid', 10, name: 'Walk-in'));

    final sa = (await sales.getSale(a))!;
    final sb = (await sales.getSale(b))!;
    final sc = (await sales.getSale(c))!;
    expect(sa.customerId, isNotNull);
    expect(sb.customerId, sa.customerId);
    expect(sc.customerId, isNot(sa.customerId));
    expect(sa.customerPhone, '9876543210');
    expect(sa.countryCode, '+91');
    expect(sb.customerName, 'Anita K'); // snapshot as typed
    expect((await sales.getSale(none))!.customerId, isNull);

    final list = await customers.getCustomers();
    expect(list, hasLength(2));
    // The first sale named the customer; later names don't rename them.
    expect(list.first.customer.name, 'Anita');
    expect(list.first.customer.countryCode, '+91');
    expect(await customers.findByPhone('91', '+91 9876543210'), list.first.customer);
  });

  test('a sale with customerId keeps that link and fills an empty snapshot', () async {
    final id = await customers.addCustomer(person('Ravi', '9000000001'));
    final saleId = await sales.addSale(
        saleFor('', 'pay later', 50, name: null).copyWith(customerId: id));
    final sale = (await sales.getSale(saleId))!;
    expect(sale.customerId, id);
    expect(sale.customerName, 'Ravi');
    expect(sale.customerPhone, '9000000001');

    // Editing with a different phone and no customerId re-links by phone.
    await sales.updateSale(sale.copyWith(customerId: null, customerPhone: '9000000002'));
    final moved = (await sales.getSale(saleId))!;
    expect(moved.customerId, isNot(id));
    expect((await customers.getCustomer(id))!.salesCount, 0);
  });

  test('invoice numbers are sequential and kept on edit', () async {
    final a = await sales.addSale(saleFor('1', 'paid', 1));
    final b = await sales.addSale(saleFor('1', 'paid', 1));
    expect((await sales.getSale(a))!.invoiceNumber, 'INV-0001');
    final sb = (await sales.getSale(b))!;
    expect(sb.invoiceNumber, 'INV-0002');
    await sales.updateSale(sb.copyWith(invoiceNumber: null, notes: 'x'));
    expect((await sales.getSale(b))!.invoiceNumber, 'INV-0002');
    expect((await db.getSettings())!.nextInvoiceNumber, 3);
  });

  test('add / update with duplicate phones, delete or archive', () async {
    final id = await customers.addCustomer(person(' Meena ', '+91 90000 00001'));
    final saved = (await customers.getCustomer(id))!.customer;
    expect(saved.name, 'Meena');
    expect(saved.phone, '9000000001');

    await expectLater(
      customers.addCustomer(person('Other', '09000000001')),
      throwsA(isA<DuplicatePhoneException>()
          .having((e) => e.existing.id, 'existing.id', id)),
    );
    await expectLater(customers.addCustomer(person('', '1')), throwsArgumentError);
    await expectLater(customers.addCustomer(person('X', '  ')), throwsArgumentError);

    final other = await customers.addCustomer(person('Other', '9000000002'));
    await expectLater(
      customers.updateCustomer((await customers.getCustomer(other))!
          .customer
          .copyWith(phone: '9000000001')),
      throwsA(isA<DuplicatePhoneException>()),
    );

    // Business display name and phone change.
    await customers.updateCustomer(saved.copyWith(
      phone: '9000000009',
      type: CustomerType.business,
      businessName: 'Meena Stores',
      gstin: '27aapfu0939f1zv',
    ));
    final updated = (await customers.getCustomer(id))!.customer;
    expect(updated.displayName, 'Meena Stores');
    expect(updated.phone, '9000000009');
    expect(updated.gstin, '27AAPFU0939F1ZV');

    // No sales → hard delete; with sales → archive.
    expect(await customers.deleteOrArchiveCustomer(other), isTrue);
    expect(await customers.getCustomer(other), isNull);
    await sales.addSale(saleFor('', 'paid', 5).copyWith(customerId: id));
    expect(await customers.deleteOrArchiveCustomer(id), isFalse);
    expect((await customers.getCustomer(id))!.customer.isArchived, isTrue);
    expect(await customers.getCustomers(), isEmpty);
    expect(await customers.getCustomers(includeArchived: true), hasLength(1));

    // A new sale to an archived customer's phone brings them back.
    await sales.addSale(saleFor('9000000009', 'paid', 5));
    expect(await customers.getCustomers(), hasLength(1));
  });

  test('getSalesForCustomer and watchCustomers', () async {
    final first = expectLater(
      customers.watchCustomers().map((l) => l.length),
      emitsThrough(1),
    );
    await sales.addSale(saleFor('5', 'paid', 5, at: t0));
    await sales.addSale(saleFor('5', 'pay later', 7, at: t0.add(const Duration(days: 1))));
    await first;
    final c = (await customers.getCustomers()).single;
    final list = await customers.getSalesForCustomer(c.id);
    expect(list.map((s) => s.discountedPrice), [7, 5]); // newest first
    expect(list.first.items, isNotEmpty);
    expect(c.lastSaleAt, t0.add(const Duration(days: 1)));
  });

  test('initialPayment records "paid now" and settles a fully paid sale', () async {
    final partial = await sales.addSale(saleFor('7', 'pay later', 100),
        initialPayment: const InitialPayment(amount: 40, method: 'online'));
    final s = (await sales.getSale(partial))!;
    expect(s.amountPaid, 40);
    expect(s.amountDue, 60);
    expect(s.status, 'pay later');

    final full = await sales.addSale(saleFor('7', 'pay later', 100),
        initialPayment: const InitialPayment(amount: 150));
    final f = (await sales.getSale(full))!;
    expect(f.amountPaid, 100);
    expect(f.status, 'paid');
    expect(f.amountDue, 0);

    // Ignored for sales recorded as paid.
    final paid = await sales.addSale(saleFor('7', 'paid', 100),
        initialPayment: const InitialPayment(amount: 100));
    expect((await sales.getSale(paid))!.amountPaid, 0);
  });
}
