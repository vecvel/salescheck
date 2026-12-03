import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:vecvel_daily_sales/data/datasources/local/app_database.dart';
import 'package:vecvel_daily_sales/data/repositories/customer_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/expense_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/payment_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/product_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/purchase_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/sales_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/shop_profile_repository_impl.dart';
import 'package:vecvel_daily_sales/domain/entities/customer.dart';
import 'package:vecvel_daily_sales/domain/entities/expense.dart';
import 'package:vecvel_daily_sales/domain/entities/product_entity.dart';
import 'package:vecvel_daily_sales/domain/entities/purchase.dart';
import 'package:vecvel_daily_sales/domain/entities/sale_entity.dart';
import 'package:vecvel_daily_sales/domain/repositories/sales_repository.dart';

import 'test_helpers.dart';

void main() {
  late AppDatabase source;
  late AppDatabase target;

  setUp(() {
    source = memoryDb();
    target = memoryDb();
  });
  tearDown(() async {
    await source.close();
    await target.close();
  });

  test('format 3 export → JSON → import round-trips every table', () async {
    final products = ProductRepositoryImpl(source);
    final sales = SalesRepositoryImpl(source);
    // Gaps in ids, to prove they are preserved.
    final gone = await products.addProduct(product('Gone'));
    await products.deleteProduct(gone);
    final a = await products.addProduct(product('Shirt', qty: 10, low: 2, unit: 'pcs'));
    final b = await products.addProduct(product('Repair',
        type: ProductType.service, rule: OutOfStockRule.block, reserve: 1));
    final pa = (await products.getProduct(a))!;
    final pb = (await products.getProduct(b))!;
    await sales.addSale(saleOf([line(pa, a, 3, discount: 10), line(pb, b, 1)], discount: 5,
            status: 'pay later')
        .copyWith(customerName: 'Asha', customerPhone: '9876543210'));
    await sales.addSale(saleOf([SaleItemEntity.manual(name: 'Tea', cost: 5, price: 10)]));
    // Archived product linked to a sale survives too.
    final c = await products.addProduct(product('Old', qty: 1));
    final pc = (await products.getProduct(c))!;
    await sales.addSale(saleOf([line(pc, c, 1)]));
    await products.deleteProduct(c);

    // Customers, payments, purchases, expenses and the shop profile.
    final customers = CustomerRepositoryImpl(source);
    final ravi = await customers.addCustomer(Customer(
      name: 'Ravi',
      phone: '9000000001',
      type: CustomerType.business,
      businessName: 'Ravi & Co',
      gstin: '27AAPFU0939F1ZV',
      billingCity: 'Pune',
      shippingSameAsBilling: false,
      shippingCity: 'Mumbai',
      openingBalance: 250,
      createdAt: t0,
      updatedAt: t0,
    ));
    final asha = (await customers.getCustomers()).firstWhere((c) => c.phone == '9876543210');
    await PaymentRepositoryImpl(source)
        .recordPayment(customerId: asha.id, amount: 10, method: 'online', note: 'upi');
    await PaymentRepositoryImpl(source)
        .recordPayment(customerId: ravi, amount: 50, method: 'cash');
    await PurchaseRepositoryImpl(source).addPurchase(Purchase(
      supplierName: 'Ram',
      billNumber: 'B-7',
      timestamp: t0,
      items: [PurchaseItem(productId: a, name: 'Shirt', quantity: 4, unitCost: 9)],
    ));
    await ExpenseRepositoryImpl(source)
        .addExpense(Expense(category: 'rent', amount: 3000, note: 'March', timestamp: t0));
    await ShopProfileRepositoryImpl(source).save((await ShopProfileRepositoryImpl(source).get())
        .copyWith(businessName: 'Asha Stores', upiId: 'asha@upi', gstin: '27AAPFU0939F1ZV'));

    final exported = await sales.exportBackup();
    expect(exported['format'], 3);
    final json = jsonDecode(jsonEncode(exported));

    // Target has unrelated data that must be replaced.
    final tProducts = ProductRepositoryImpl(target);
    final tSales = SalesRepositoryImpl(target);
    await tProducts.addProduct(product('Junk'));
    await tSales.addSale(saleOf([SaleItemEntity.manual(name: 'Junk', cost: 1, price: 1)]));

    await tSales.importBackup(json);

    final srcProducts = await products.getProducts(includeArchived: true);
    final dstProducts = await tProducts.getProducts(includeArchived: true);
    expect(dstProducts, srcProducts);
    expect(dstProducts.firstWhere((p) => p.name == 'Shirt').stockQty, 11);
    expect(dstProducts.firstWhere((p) => p.name == 'Old').isArchived, isTrue);

    final srcSales = await sales.getAllSales();
    final dstSales = await tSales.getAllSales();
    expect(dstSales.length, srcSales.length);
    for (var i = 0; i < srcSales.length; i++) {
      // Item row ids differ; everything else is equal.
      List<SaleItemEntity> strip(List<SaleItemEntity> l) =>
          l.map((e) => e.copyWith(id: null)).toList();
      expect(dstSales[i].copyWith(items: strip(dstSales[i].items)),
          srcSales[i].copyWith(items: strip(srcSales[i].items)));
    }
    final multi = dstSales.firstWhere((s) => s.items.length == 2);
    expect(multi.items.first.productId, a);
    expect(multi.items.last.productId, b);
    expect(multi.status, 'pay later');

    expect(multi.invoiceNumber, 'INV-0001');
    expect(multi.amountPaid, 10);
    expect(multi.customerId, asha.id);

    expect(await CustomerRepositoryImpl(target).getCustomers(includeArchived: true),
        await customers.getCustomers(includeArchived: true));
    expect(await PaymentRepositoryImpl(target).getPayments(ravi),
        await PaymentRepositoryImpl(source).getPayments(ravi));
    expect(await PaymentRepositoryImpl(target).getPayments(asha.id),
        await PaymentRepositoryImpl(source).getPayments(asha.id));
    expect(await PurchaseRepositoryImpl(target).getPurchases(),
        await PurchaseRepositoryImpl(source).getPurchases());
    expect(await ExpenseRepositoryImpl(target).getExpenses(),
        await ExpenseRepositoryImpl(source).getExpenses());
    final profile = await ShopProfileRepositoryImpl(target).get();
    expect(profile, await ShopProfileRepositoryImpl(source).get());
    expect(profile.businessName, 'Asha Stores');
    expect(profile.nextInvoiceNumber, 4);

    // Import never moves stock, and later sales keep working on restored ids.
    final restoredShirt = (await tProducts.getProduct(a))!;
    final next = await tSales.addSale(saleOf([line(restoredShirt, a, 1)]));
    expect((await tProducts.getProduct(a))!.stockQty, 10);
    expect((await tSales.getSale(next))!.invoiceNumber, 'INV-0004');
  });

  test('format 2 import derives customers and invoice numbers', () async {
    final v2 = jsonDecode(jsonEncode({
      'format': 2,
      'products': [],
      'sales': [
        {
          'id': 4,
          'productName': 'Saree',
          'buyingPrice': 900,
          'sellingPrice': 1250,
          'discountedPrice': 1125,
          'discount': 10,
          'paymentType': 'cash',
          'status': 'pay later',
          'customerName': 'Asha',
          'customerPhone': '+91 98765 43210',
          'countryCode': '+91',
          'timestamp': t0.millisecondsSinceEpoch + 10,
          'isClosed': 0,
          'items': [],
        },
        {
          'id': 9,
          'productName': 'Tea',
          'buyingPrice': 5,
          'sellingPrice': 10,
          'discountedPrice': 10,
          'discount': 0,
          'paymentType': 'cash',
          'status': 'paid',
          'customerPhone': '9876543210',
          'timestamp': t0.millisecondsSinceEpoch,
          'isClosed': 0,
        },
      ],
    }));
    final sales = SalesRepositoryImpl(target);
    // Existing numbering is replaced along with the data.
    await sales.addSale(saleOf([SaleItemEntity.manual(name: 'Junk', cost: 1, price: 1)]));
    await sales.addSale(saleOf([SaleItemEntity.manual(name: 'Junk', cost: 1, price: 1)]));
    await sales.importBackup(v2);

    final customers = await CustomerRepositoryImpl(target).getCustomers();
    expect(customers, hasLength(1));
    expect(customers.single.customer.name, 'Asha');
    expect(customers.single.totalDue, 1125);
    final all = await sales.getAllSales();
    expect(all.map((s) => (s.id, s.invoiceNumber, s.customerId)).toSet(), {
      (9, 'INV-0001', customers.single.id),
      (4, 'INV-0002', customers.single.id),
    });
    expect((await target.getSettings())!.nextInvoiceNumber, 3);
  });

  test('format 1 bare list imports with one manual item per sale', () async {
    final legacy = jsonDecode(jsonEncode([
      {
        'productName': 'Cotton saree',
        'buyingPrice': 900,
        'sellingPrice': 1250,
        'discountedPrice': 1125.0,
        'discount': 10,
        'paymentType': 'cash',
        'status': 'pay later',
        'customerName': 'Asha',
        'customerPhone': '98765',
        'countryCode': '+91',
        'notes': null,
        'timestamp': t0.millisecondsSinceEpoch,
        'isClosed': 0,
        'activities': null,
        'images': '["a.jpg"]',
      },
      {
        'productName': 'Rice 5 kg',
        'buyingPrice': 280.0,
        'sellingPrice': 320.0,
        'discountedPrice': 320.0,
        'discount': 0.0,
        'paymentType': 'online',
        'status': 'paid',
        'timestamp': t0.millisecondsSinceEpoch + 1,
        'isClosed': 1,
      },
    ]));

    final sales = SalesRepositoryImpl(target);
    await ProductRepositoryImpl(target).addProduct(product('Will be replaced'));
    await sales.importBackup(legacy);

    expect(await ProductRepositoryImpl(target).getProducts(includeArchived: true), isEmpty);
    final all = await sales.getAllSales();
    expect(all, hasLength(2));
    final saree = all.firstWhere((s) => s.productName == 'Cotton saree');
    expect(saree.discountedPrice, 1125);
    expect(saree.customerPhone, '98765');
    expect(saree.images, ['a.jpg']);
    expect(saree.items.single.isManual, isTrue);
    expect(saree.items.single.unitCost, 900);
    expect(saree.items.single.unitPrice, 1250);
    final rice = all.firstWhere((s) => s.productName == 'Rice 5 kg');
    expect(rice.isClosed, isTrue);
    expect(rice.items.single.lineTotal, 320);
  });

  test('unrecognised data is rejected without touching the database', () async {
    final sales = SalesRepositoryImpl(target);
    await sales.addSale(saleOf([SaleItemEntity.manual(name: 'Keep', cost: 1, price: 2)]));
    await expectLater(sales.importBackup('nope'), throwsFormatException);
    expect(await sales.getAllSales(), hasLength(1));
  });

  test('a map that is not a known backup is rejected without touching the database',
      () async {
    final sales = SalesRepositoryImpl(target);
    await sales.addSale(saleOf([SaleItemEntity.manual(name: 'Keep', cost: 1, price: 2)]));
    for (final bad in <Object>[
      {'foo': 1},
      {'format': 2},
      {'format': 2, 'sales': null},
      {'format': 2, 'sales': 'x'},
      {'format': '2', 'sales': []},
      {'format': 2, 'sales': [], 'products': 'x'},
      {'format': 3, 'sales': [], 'customers': 'x'},
      {'format': 3, 'sales': [], 'shopProfile': 'x'},
    ]) {
      await expectLater(sales.importBackup(bad), throwsFormatException, reason: '$bad');
    }
    await expectLater(sales.importBackup({'format': 4, 'sales': []}),
        throwsA(isA<UnsupportedBackupFormatException>()));
    expect(await sales.getAllSales(), hasLength(1));
  });
}
