import 'package:flutter_test/flutter_test.dart';
import 'package:vecvel_daily_sales/data/datasources/local/app_database.dart';
import 'package:vecvel_daily_sales/data/repositories/expense_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/product_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/purchase_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/sales_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/shop_profile_repository_impl.dart';
import 'package:vecvel_daily_sales/domain/entities/expense.dart';
import 'package:vecvel_daily_sales/domain/entities/product_entity.dart';
import 'package:vecvel_daily_sales/domain/entities/purchase.dart';
import 'package:vecvel_daily_sales/domain/entities/sale_entity.dart';
import 'package:vecvel_daily_sales/domain/entities/shop_profile.dart';
import 'package:vecvel_daily_sales/domain/repositories/product_repository.dart';

import 'test_helpers.dart';

void main() {
  late AppDatabase db;
  late ProductRepositoryImpl products;

  setUp(() {
    db = memoryDb();
    products = ProductRepositoryImpl(db);
  });
  tearDown(() => db.close());

  test('purchases add stock, update cost and reverse on delete', () async {
    final repo = PurchaseRepositoryImpl(db);
    final rice = await products.addProduct(product('Rice', qty: 2, cost: 40));
    final svc = await products.addProduct(
        product('Repair', type: ProductType.service, cost: 0));
    final id = await repo.addPurchase(Purchase(
      supplierName: ' Ram Traders ',
      billNumber: 'B-1',
      timestamp: t0,
      items: [
        PurchaseItem(productId: rice, name: 'Rice', quantity: 10, unitCost: 45),
        PurchaseItem(productId: svc, name: 'Repair', quantity: 1, unitCost: 100),
        const PurchaseItem(name: 'Bags', quantity: 5, unitCost: 2),
      ],
    ));

    var r = (await products.getProduct(rice))!;
    expect(r.stockQty, 12);
    expect(r.costPrice, 45);
    expect((await products.getProduct(svc))!.stockQty, 0); // service: no stock
    expect((await products.getProduct(svc))!.costPrice, 100);

    final p = (await repo.getPurchase(id))!;
    expect(p.total, 560);
    expect(p.supplierName, 'Ram Traders');
    expect(p.items.map((i) => i.name), ['Rice', 'Repair', 'Bags']);
    expect(p.items.last.productId, isNull);

    // Without cost update.
    await repo.addPurchase(
      Purchase(timestamp: t0.add(const Duration(days: 2)), items: [
        PurchaseItem(productId: rice, name: 'Rice', quantity: 1, unitCost: 99),
      ]),
      updateCostPrice: false,
    );
    r = (await products.getProduct(rice))!;
    expect(r.stockQty, 13);
    expect(r.costPrice, 45);

    expect(await repo.getPurchases(), hasLength(2));
    expect((await repo.getPurchases(from: t0.add(const Duration(days: 1)))).single.total, 99);
    expect((await repo.getPurchases(to: t0)).single.id, id);

    // A product used in a purchase is archived, not deleted.
    expect(await products.deleteProduct(svc), isFalse);

    await repo.deletePurchase(id);
    expect((await products.getProduct(rice))!.stockQty, 3);
    expect(await repo.getPurchase(id), isNull);
    expect(await db.select(db.purchaseItems).get(), hasLength(1));
  });

  test('expenses CRUD, ranges and totals', () async {
    final repo = ExpenseRepositoryImpl(db);
    final a = await repo.addExpense(Expense(category: 'rent', amount: 5000, timestamp: t0));
    await repo.addExpense(Expense(
        category: 'transport', amount: 120.5, note: 'auto', timestamp: t0.add(const Duration(days: 1))));
    expect(await repo.totalExpenses(), 5120.5);
    expect(await repo.totalExpenses(from: t0, to: t0), 5000);
    final list = await repo.getExpenses();
    expect(list.first.category, 'transport'); // newest first
    await repo.updateExpense(list.last.copyWith(amount: 4000));
    expect(await repo.totalExpenses(), 4120.5);
    await repo.deleteExpense(a);
    expect((await repo.getExpenses()).single.note, 'auto');
    expect(expenseCategories, contains('other'));
  });

  test('shop profile get / save / watch', () async {
    final repo = ShopProfileRepositoryImpl(db);
    expect(await repo.get(), const ShopProfile());
    final watched = expectLater(
        repo.watch().map((p) => p.businessName), emitsThrough('Asha Stores'));
    await repo.save(const ShopProfile(
      businessName: 'Asha Stores',
      gstin: '27aapfu0939f1zv',
      upiId: 'asha@upi',
      invoicePrefix: 'AS/',
      nextInvoiceNumber: 7,
    ));
    await watched;
    final p = await repo.get();
    expect(p.gstin, '27AAPFU0939F1ZV');
    expect(p.invoicePrefix, 'AS/');
    final saleId = await SalesRepositoryImpl(db).addSale(saleOf([
      SaleItemEntity.manual(name: 'Tea', cost: 1, price: 2),
    ]));
    expect((await SalesRepositoryImpl(db).getSale(saleId))!.invoiceNumber, 'AS/0007');
    expect((await repo.get()).nextInvoiceNumber, 8);
  });

  test('barcodes: unique among active products, findByBarcode, copied tax data', () async {
    final a = await products.addProduct(
        product('Soap').copyWith(barcode: ' 8901 ', taxRate: 18, hsnCode: '3401'));
    expect((await products.getProduct(a))!.barcode, '8901');
    expect((await products.findByBarcode('8901'))?.id, a);
    expect(await products.findByBarcode('nope'), isNull);
    await expectLater(products.addProduct(product('Other').copyWith(barcode: '8901')),
        throwsA(isA<DuplicateBarcodeException>()));
    final b = await products.addProduct(product('Other'));
    await expectLater(
        products.updateProduct((await products.getProduct(b))!.copyWith(barcode: '8901')),
        throwsA(isA<DuplicateBarcodeException>()));

    final soap = (await products.getProduct(a))!;
    final item = SaleItemEntity.fromProduct(soap);
    expect(item.taxRate, 18);
    expect(item.hsnCode, '3401');
    final sales = SalesRepositoryImpl(db);
    final saleId = await sales.addSale(saleOf([item]));
    final stored = (await sales.getSale(saleId))!.items.single;
    expect(stored.taxRate, 18);
    expect(stored.hsnCode, '3401');

    // Archived products free their barcode.
    await products.deleteProduct(a); // used in a sale → archived
    expect(await products.findByBarcode('8901'), isNull);
    await products.addProduct(product('New soap').copyWith(barcode: '8901'));
  });
}
