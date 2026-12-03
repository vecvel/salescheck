import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vecvel_daily_sales/core/network/preference_service.dart';
import 'package:vecvel_daily_sales/data/datasources/local/app_database.dart';
import 'package:vecvel_daily_sales/data/repositories/product_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/sales_repository_impl.dart';
import 'package:vecvel_daily_sales/domain/repositories/product_repository.dart';
import 'package:vecvel_daily_sales/presentation/products/bloc/products_bloc.dart';

import 'test_helpers.dart';

void main() {
  late AppDatabase db;
  late ProductRepositoryImpl repo;

  setUp(() {
    db = memoryDb();
    repo = ProductRepositoryImpl(db);
  });
  tearDown(() => db.close());

  test('names are unique case-insensitively among non-archived products', () async {
    final id = await repo.addProduct(product('Silk Dupatta'));
    await expectLater(repo.addProduct(product('  silk dupatta ')),
        throwsA(isA<DuplicateProductNameException>()));
    final other = await repo.addProduct(product('Bangles'));
    final bangles = (await repo.getProduct(other))!;
    await expectLater(repo.updateProduct(bangles.copyWith(name: 'SILK DUPATTA')),
        throwsA(isA<DuplicateProductNameException>()));
    // Renaming onto itself (case change) is fine.
    await repo.updateProduct(bangles.copyWith(name: 'BANGLES'));
    expect((await repo.getProduct(other))!.name, 'BANGLES');

    // Archived names can be reused.
    final sales = SalesRepositoryImpl(db);
    final dupatta = (await repo.getProduct(id))!;
    await sales.addSale(saleOf([line(dupatta, id, 1)]));
    expect(await repo.deleteProduct(id), isFalse);
    await repo.addProduct(product('Silk dupatta'));
    expect((await repo.getProducts()).map((p) => p.name), ['BANGLES', 'Silk dupatta']);
    expect(await repo.getProducts(includeArchived: true), hasLength(3));
  });

  test('unused products are hard-deleted', () async {
    final id = await repo.addProduct(product('Temp'));
    expect(await repo.deleteProduct(id), isTrue);
    expect(await repo.getProduct(id), isNull);
  });

  test('update keeps createdAt and fields; nullable fields can be cleared', () async {
    final id = await repo.addProduct(product('Oil', low: 3, reserve: 1, unit: 'l'));
    final p = (await repo.getProduct(id))!;
    expect(p.unit, 'l');
    await repo.updateProduct(p.copyWith(lowStockThreshold: null, reserve: null, unit: null));
    final q = (await repo.getProduct(id))!;
    expect(q.lowStockThreshold, isNull);
    expect(q.reserve, isNull);
    expect(q.unit, isNull);
    expect(q.createdAt, p.createdAt);
  });

  test('adjustStock and low-stock count stream', () async {
    const s = StockSettings();
    final a = await repo.addProduct(product('A', qty: 10));
    await repo.addProduct(product('B', qty: 3));
    await repo.addProduct(product('C', qty: 0));
    await repo.addProduct(product('Svc', type: ProductType.service));

    expect(await repo.watchLowStockCount(s).first, 2);
    expect(await repo.watchLowStockCount(s, includeOut: false).first, 1);
    await repo.adjustStock(a, -6);
    expect((await repo.getProduct(a))!.stockQty, 4);
    expect(await repo.watchLowStockCount(s).first, 3);
  });

  test('ProductsBloc derives counts, filters, search and surfaces duplicate names', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = PreferenceService(await SharedPreferences.getInstance());
    expect(prefs.getStockSettings(), const StockSettings());
    expect(prefs.productsHintSeen, isFalse);

    await repo.addProduct(product('Shirt', qty: 10, cost: 100));
    await repo.addProduct(product('Socks', qty: 2, cost: 20));
    await repo.addProduct(product('Belt', qty: -1, cost: 50));
    await repo.addProduct(product('Bag', type: ProductType.nonStock));
    await repo.addProduct(product('Tailoring', type: ProductType.service));

    final bloc = ProductsBloc(repository: repo, preferences: prefs);
    addTearDown(bloc.close);
    bloc.add(const ProductsLoad());
    final ready = await bloc.stream.firstWhere((s) => s.status == ProductsStatus.ready);
    expect(ready.allCount, 5);
    // Low on stock = low + out + below zero; out is a subset.
    expect(ready.lowCount, 2);
    expect(ready.outCount, 1);
    expect(ready.stockCount, 3);
    expect(ready.nonStockCount, 1);
    expect(ready.servicesCount, 1);
    expect(ready.totalStockValue, 100 * 10 + 20 * 2);

    bloc.add(const ProductsSetFilter(ProductFilter.nonStock));
    expect((await bloc.stream.first).visible.map((p) => p.name), ['Bag']);
    bloc.add(const ProductsSetFilter(ProductFilter.stock));
    final stock = await bloc.stream.first;
    expect(stock.visible, hasLength(3));
    expect(stock.visible.every((p) => p.type == ProductType.stock), isTrue);
    bloc.add(const ProductsSetFilter(ProductFilter.out));
    expect((await bloc.stream.first).visible.map((p) => p.name), ['Belt']);
    bloc.add(const ProductsSetFilter(ProductFilter.low));
    final low = await bloc.stream.first;
    expect(low.visible.map((p) => p.name), unorderedEquals(['Socks', 'Belt']));
    expect(low.visible, hasLength(low.countFor(ProductFilter.low)));
    bloc.add(const ProductsSetFilter(ProductFilter.all));
    bloc.add(const ProductsSearch('s'));
    final searched = await bloc.stream.firstWhere((s) => s.query == 's');
    expect(searched.visible.map((p) => p.name), ['Shirt', 'Socks']);
    expect(searched.nameExists('shirt'), isTrue);
    expect(searched.nameExists('shirt', exceptId: searched.products
        .firstWhere((p) => p.name == 'Shirt').id), isFalse);

    bloc.add(ProductsAdd(product('SHIRT')));
    final dup = await bloc.stream.firstWhere((s) => s.message != null);
    expect(dup.message!.kind, ProductsMessageKind.duplicateName);

    bloc.add(const ProductsUpdateSettings(
        StockSettings(defaultRule: OutOfStockRule.block, defaultLowThreshold: 1)));
    final updated = await bloc.stream.firstWhere(
        (s) => s.settings.defaultRule == OutOfStockRule.block);
    expect(updated.lowCount, 1); // Belt is still below zero.
    expect(prefs.getStockSettings().defaultLowThreshold, 1);
    expect(prefs.stockSettingsListenable.value.defaultRule, OutOfStockRule.block);

    bloc.add(const ProductsMarkHintSeen());
    await bloc.stream.firstWhere((s) => s.hintSeen);
    expect(prefs.productsHintSeen, isTrue);
  });
}
