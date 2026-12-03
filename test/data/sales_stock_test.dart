import 'package:flutter_test/flutter_test.dart';
import 'package:vecvel_daily_sales/data/datasources/local/app_database.dart';
import 'package:vecvel_daily_sales/data/repositories/product_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/sales_repository_impl.dart';
import 'package:vecvel_daily_sales/domain/entities/product_entity.dart';
import 'package:vecvel_daily_sales/domain/entities/sale_entity.dart';
import 'package:vecvel_daily_sales/domain/entities/stock_settings.dart';
import 'package:vecvel_daily_sales/domain/services/stock_service.dart';

import 'test_helpers.dart';

void main() {
  late AppDatabase db;
  late ProductRepositoryImpl products;
  late SalesRepositoryImpl sales;
  late StockSettings settings;

  setUp(() {
    db = memoryDb();
    settings = const StockSettings();
    products = ProductRepositoryImpl(db);
    sales = SalesRepositoryImpl(db, stockSettings: () => settings);
  });
  tearDown(() => db.close());

  Future<double> qtyOf(int id) async => (await products.getProduct(id))!.stockQty;

  group('add', () {
    test('deducts stock for stock lines only; non-stock, service, manual untouched', () async {
      final shirt = await products.addProduct(product('Shirt', qty: 10));
      final bag = await products.addProduct(
          product('Bag', type: ProductType.nonStock, qty: 4));
      final repair = await products.addProduct(
          product('Repair', type: ProductType.service, qty: 0));
      final p = await products.getProducts();
      ProductEntity byId(int id) => p.firstWhere((e) => e.id == id);

      final id = await sales.addSale(saleOf([
        line(byId(shirt), shirt, 3),
        line(byId(bag), bag, 2),
        line(byId(repair), repair, 1),
        SaleItemEntity.manual(name: 'Gift wrap', cost: 5, price: 10),
      ]));

      expect(await qtyOf(shirt), 7);
      expect(await qtyOf(bag), 4);
      expect(await qtyOf(repair), 0);

      final saved = (await sales.getSale(id))!;
      expect(saved.items.map((i) => i.name),
          ['Shirt', 'Bag', 'Repair', 'Gift wrap']);
      expect(saved.items.first.itemType, SaleItemType.stock);
      expect(saved.items[1].itemType, SaleItemType.nonStock);
      expect(saved.items[2].itemType, SaleItemType.service);
      expect(saved.items.last.isManual, isTrue);
      expect(saved.productName, 'Shirt +3 more');
    });

    test('a sale with no items is stored as one manual line from its summary', () async {
      final id = await sales.addSale(SaleEntity(
        productName: 'Rice 5 kg',
        buyingPrice: 280,
        sellingPrice: 320,
        discountedPrice: 300,
        discount: 6.25,
        paymentType: 'cash',
        status: 'paid',
        timestamp: t0,
      ));
      final sale = (await sales.getSale(id))!;
      final item = sale.items.single;
      expect(item.isManual, isTrue);
      expect(item.name, 'Rice 5 kg');
      expect(item.unitCost, 280);
      expect(item.unitPrice, 320);
      expect(sale.discountedPrice, 300);
    });

    test('multi-line same product sums the quantities', () async {
      final id = await products.addProduct(product('Pen', qty: 10));
      final pen = (await products.getProduct(id))!;
      await sales.addSale(saleOf([line(pen, id, 2), line(pen, id, 3, discount: 50)]));
      expect(await qtyOf(id), 5);
    });

    test('allow rule lets stock go negative', () async {
      final id = await products.addProduct(product('Cap', qty: 1));
      final cap = (await products.getProduct(id))!;
      await sales.addSale(saleOf([line(cap, id, 3)]));
      expect(await qtyOf(id), -2);
      expect((await products.getProduct(id))!.status(settings), StockStatus.negative);
    });

    test('block rule throws and leaves nothing behind', () async {
      settings = const StockSettings(defaultRule: OutOfStockRule.block);
      final id = await products.addProduct(product('Cap', qty: 2));
      final cap = (await products.getProduct(id))!;
      await expectLater(
        sales.addSale(saleOf([line(cap, id, 3)])),
        throwsA(isA<InsufficientStockException>()
            .having((e) => e.issues.single.product.id, 'product', id)
            .having((e) => e.issues.single.blocked, 'blocked', isTrue)),
      );
      expect(await qtyOf(id), 2);
      expect(await sales.getAllSales(), isEmpty);
      expect(await db.select(db.saleItems).get(), isEmpty);

      // Exactly what's in stock is fine.
      await sales.addSale(saleOf([line(cap, id, 2)]));
      expect(await qtyOf(id), 0);
    });

    test('per-product block overrides the allow default', () async {
      final id = await products.addProduct(
          product('Cap', qty: 1, rule: OutOfStockRule.block));
      final cap = (await products.getProduct(id))!;
      expect(() => sales.addSale(saleOf([line(cap, id, 2)])),
          throwsA(isA<InsufficientStockException>()));
    });

    test('reserve is respected under block', () async {
      settings = const StockSettings(defaultRule: OutOfStockRule.block, defaultReserve: 2);
      final id = await products.addProduct(product('Oil', qty: 5));
      final own = await products.addProduct(product('Ghee', qty: 5, reserve: 4));
      final oil = (await products.getProduct(id))!;
      final ghee = (await products.getProduct(own))!;
      await expectLater(sales.addSale(saleOf([line(oil, id, 4)])),
          throwsA(isA<InsufficientStockException>()));
      await sales.addSale(saleOf([line(oil, id, 3)]));
      expect(await qtyOf(id), 2);
      await expectLater(sales.addSale(saleOf([line(ghee, own, 2)])),
          throwsA(isA<InsufficientStockException>()));
      await sales.addSale(saleOf([line(ghee, own, 1)]));
      expect(await qtyOf(own), 4);
    });
  });

  group('update', () {
    test('quantity change moves only the difference', () async {
      final id = await products.addProduct(product('Shirt', qty: 10));
      final shirt = (await products.getProduct(id))!;
      final saleId = await sales.addSale(saleOf([line(shirt, id, 3)]));
      expect(await qtyOf(id), 7);

      final saved = (await sales.getSale(saleId))!;
      await sales.updateSale(saleOf([saved.items.single.copyWith(quantity: 5)], id: saleId));
      expect(await qtyOf(id), 5);
      await sales.updateSale(saleOf([saved.items.single.copyWith(quantity: 1)], id: saleId));
      expect(await qtyOf(id), 9);
      expect((await sales.getSale(saleId))!.items.single.quantity, 1);
    });

    test('product swap restores the old product and deducts the new one', () async {
      final a = await products.addProduct(product('A', qty: 10));
      final b = await products.addProduct(product('B', qty: 10));
      final pa = (await products.getProduct(a))!;
      final pb = (await products.getProduct(b))!;
      final saleId = await sales.addSale(saleOf([line(pa, a, 4)]));
      await sales.updateSale(saleOf([line(pb, b, 2)], id: saleId));
      expect(await qtyOf(a), 10);
      expect(await qtyOf(b), 8);
      final sale = (await sales.getSale(saleId))!;
      expect(sale.items.single.productId, b);
      expect(sale.productName, 'B');
    });

    test('removing a line restores its stock; replacing with empty items keeps one manual line',
        () async {
      final a = await products.addProduct(product('A', qty: 10));
      final b = await products.addProduct(product('B', qty: 10));
      final pa = (await products.getProduct(a))!;
      final pb = (await products.getProduct(b))!;
      final saleId = await sales.addSale(saleOf([line(pa, a, 2), line(pb, b, 3)]));
      expect(await qtyOf(a), 8);
      expect(await qtyOf(b), 7);

      await sales.updateSale(saleOf([line(pa, a, 2)], id: saleId));
      expect(await qtyOf(a), 8);
      expect(await qtyOf(b), 10);

      // Old code path: no items → one manual line, all stock restored.
      final current = (await sales.getSale(saleId))!;
      await sales.updateSale(current.copyWith(items: const [], notes: 'edited'));
      expect(await qtyOf(a), 10);
      final after = (await sales.getSale(saleId))!;
      expect(after.items.single.isManual, isTrue);
      expect(after.notes, 'edited');
    });

    test('multi-line same product on update', () async {
      final a = await products.addProduct(product('A', qty: 10));
      final pa = (await products.getProduct(a))!;
      final saleId = await sales.addSale(saleOf([line(pa, a, 1), line(pa, a, 1)]));
      expect(await qtyOf(a), 8);
      await sales.updateSale(saleOf([line(pa, a, 3), line(pa, a, 2)], id: saleId));
      expect(await qtyOf(a), 5);
    });

    test('block counts the sale\'s own earlier quantity as available', () async {
      settings = const StockSettings(defaultRule: OutOfStockRule.block);
      final a = await products.addProduct(product('A', qty: 3));
      final pa = (await products.getProduct(a))!;
      final saleId = await sales.addSale(saleOf([line(pa, a, 3)]));
      expect(await qtyOf(a), 0);
      // Same quantity and notes-only edits pass even at zero stock.
      await sales.updateSale(saleOf([line(pa, a, 3)], id: saleId));
      await sales.updateSale(saleOf([line(pa, a, 2)], id: saleId));
      expect(await qtyOf(a), 1);
      await expectLater(sales.updateSale(saleOf([line(pa, a, 5)], id: saleId)),
          throwsA(isA<InsufficientStockException>()));
      expect(await qtyOf(a), 1);
      expect((await sales.getSale(saleId))!.items.single.quantity, 2);
    });
  });

  group('product type changed after the sale', () {
    test('a product switched to "No stock" is left alone by edits and deletes', () async {
      final id = await products.addProduct(product('Pen', qty: 10));
      final pen = (await products.getProduct(id))!;
      final saleId = await sales.addSale(saleOf([line(pen, id, 3)]));
      expect(await qtyOf(id), 7);

      await products.updateProduct(
          (await products.getProduct(id))!.copyWith(type: ProductType.nonStock));
      final saved = (await sales.getSale(saleId))!;
      await sales.updateSale(saleOf([saved.items.single.copyWith(quantity: 8)], id: saleId));
      expect(await qtyOf(id), 7);
      // The edited line now records the product's current type.
      expect((await sales.getSale(saleId))!.items.single.itemType, SaleItemType.nonStock);

      await sales.deleteSale(saleId);
      expect(await qtyOf(id), 7);
    });

    test('a product switched to "Track stock" is counted from then on', () async {
      settings = const StockSettings(defaultRule: OutOfStockRule.block);
      final id = await products.addProduct(
          product('Rope', type: ProductType.nonStock, qty: 0));
      final rope = (await products.getProduct(id))!;
      final saleId = await sales.addSale(saleOf([line(rope, id, 2)]));
      expect(await qtyOf(id), 0);

      await products.updateProduct((await products.getProduct(id))!
          .copyWith(type: ProductType.stock, stockQty: 10));
      final saved = (await sales.getSale(saleId))!;
      expect(saved.items.single.itemType, SaleItemType.nonStock);

      // Old nonstock line, edited 2 → 7: the 5 extra units are deducted.
      await sales.updateSale(saleOf([saved.items.single.copyWith(quantity: 7)], id: saleId));
      expect(await qtyOf(id), 5);
      expect((await sales.getSale(saleId))!.items.single.itemType, SaleItemType.stock);

      // The block rule applies too.
      await expectLater(
          sales.updateSale(saleOf([saved.items.single.copyWith(quantity: 20)], id: saleId)),
          throwsA(isA<InsufficientStockException>()));
      expect(await qtyOf(id), 5);

      final check = await StockService(products: products, sales: sales).checkSale(
          [saved.items.single.copyWith(quantity: 20)], settings,
          excludeSaleId: saleId);
      expect(check.single.blocked, isTrue);
    });
  });

  group('delete', () {
    test('restores stock and removes the items', () async {
      final a = await products.addProduct(product('A', qty: 10));
      final pa = (await products.getProduct(a))!;
      final saleId = await sales.addSale(saleOf([line(pa, a, 4), line(pa, a, 1)]));
      expect(await qtyOf(a), 5);
      await sales.deleteSale(saleId);
      expect(await qtyOf(a), 10);
      expect(await db.select(db.saleItems).get(), isEmpty);
    });
  });

  test('reads load items for every sale in date order', () async {
    final a = await products.addProduct(product('A', qty: 10));
    final pa = (await products.getProduct(a))!;
    final day = DateTime(2026, 3, 14);
    await sales.addSale(saleOf([line(pa, a, 1)], at: day.add(const Duration(hours: 9))));
    await sales.addSale(saleOf([line(pa, a, 2), SaleItemEntity.manual(name: 'X', cost: 1, price: 2)],
        at: day.add(const Duration(hours: 11))));
    await sales.addSale(saleOf([line(pa, a, 3)], at: day.add(const Duration(days: 1))));

    final today = await sales.getSalesByDate(day);
    expect(today, hasLength(2));
    expect(today.first.items, hasLength(2));
    expect(today.last.items.single.quantity, 1);
    final range = await sales.getSalesByRange(day, day.add(const Duration(days: 1)));
    expect(range.map((s) => s.items.length), [1, 2, 1]);
    final all = await sales.getAllSales();
    expect(all.every((s) => s.items.isNotEmpty), isTrue);
  });

  test('StockService.checkSale reports blocked, negative and low lines', () async {
    final service = StockService(products: products, sales: sales);
    final a = await products.addProduct(product('A', qty: 8));
    final b = await products.addProduct(product('B', qty: 2, rule: OutOfStockRule.block));
    final c = await products.addProduct(product('C', qty: 1));
    final svc = await products.addProduct(product('S', type: ProductType.service));
    final pa = (await products.getProduct(a))!;
    final pb = (await products.getProduct(b))!;
    final pc = (await products.getProduct(c))!;
    final ps = (await products.getProduct(svc))!;

    final issues = await service.checkSale(
      [line(pa, a, 2), line(pa, a, 2), line(pb, b, 3), line(pc, c, 2), line(ps, svc, 1)],
      settings,
    );
    expect(issues.map((i) => i.product.name), ['A', 'B', 'C']);
    final ia = issues[0], ib = issues[1], ic = issues[2];
    expect(ia.requested, 4);
    expect(ia.goesLow, isTrue);
    expect(ia.blocked || ia.goesNegative, isFalse);
    expect(ib.blocked, isTrue);
    expect(ib.sellable, 2);
    expect(ic.goesNegative, isTrue);
    expect(ic.blocked, isFalse);
    expect(ic.remaining, -1);

    // Editing: the sale's own earlier quantity counts as available.
    final saleId = await sales.addSale(saleOf([line(pb, b, 2)]));
    expect(await qtyOf(b), 0);
    final edit = await service.checkSale([line(pb, b, 2)], settings, excludeSaleId: saleId);
    expect(edit.single.available, 2);
    expect(edit.single.blocked, isFalse);
    final more = await service.checkSale([line(pb, b, 3)], settings, excludeSaleId: saleId);
    expect(more.single.blocked, isTrue);
  });

  test('deleting a used product archives it and sale lines keep their snapshot', () async {
    final a = await products.addProduct(product('A', qty: 10, price: 15));
    final pa = (await products.getProduct(a))!;
    final saleId = await sales.addSale(saleOf([line(pa, a, 1)]));
    await products.updateProduct(pa.copyWith(sellingPrice: 99, name: 'A2'));
    expect(await products.deleteProduct(a), isFalse);
    expect((await products.getProduct(a))!.isArchived, isTrue);
    final item = (await sales.getSale(saleId))!.items.single;
    expect(item.name, 'A');
    expect(item.unitPrice, 15);
    expect(item.productId, a);
  });
}
