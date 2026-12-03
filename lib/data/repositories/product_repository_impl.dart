import 'package:drift/drift.dart';

import '../../domain/entities/product_entity.dart';
import '../../domain/entities/stock_settings.dart';
import '../../domain/repositories/product_repository.dart';
import '../datasources/local/app_database.dart';

ProductEntity productFromRow(ProductRow r) => ProductEntity(
      id: r.id,
      name: r.name,
      type: ProductType.fromDb(r.type),
      costPrice: r.costPrice,
      sellingPrice: r.sellingPrice,
      unit: r.unit,
      stockQty: r.stockQty,
      lowStockThreshold: r.lowStockThreshold,
      outOfStockRule: OutOfStockRule.fromDb(r.outOfStockRule),
      reserve: r.reserve,
      isArchived: r.isArchived == 1,
      createdAt: DateTime.fromMillisecondsSinceEpoch(r.createdAt),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(r.updatedAt),
      taxRate: r.taxRate,
      hsnCode: r.hsnCode,
      barcode: r.barcode,
    );

ProductsCompanion productToCompanion(ProductEntity p, {bool withId = false}) =>
    ProductsCompanion(
      id: withId && p.id != null ? Value(p.id!) : const Value.absent(),
      name: Value(p.name.trim()),
      type: Value(p.type.dbValue),
      costPrice: Value(p.costPrice),
      sellingPrice: Value(p.sellingPrice),
      unit: Value(_blankToNull(p.unit)),
      stockQty: Value(p.stockQty),
      lowStockThreshold: Value(p.lowStockThreshold),
      outOfStockRule: Value(p.outOfStockRule.dbValue),
      reserve: Value(p.reserve),
      isArchived: Value(p.isArchived ? 1 : 0),
      createdAt: Value(p.createdAt.millisecondsSinceEpoch),
      updatedAt: Value(p.updatedAt.millisecondsSinceEpoch),
      taxRate: Value(p.taxRate),
      hsnCode: Value(_blankToNull(p.hsnCode)),
      barcode: Value(_blankToNull(p.barcode)),
    );

String? _blankToNull(String? s) {
  final t = s?.trim();
  return t == null || t.isEmpty ? null : t;
}

class ProductRepositoryImpl implements ProductRepository {
  final AppDatabase db;

  ProductRepositoryImpl(this.db);

  SimpleSelectStatement<$ProductsTable, ProductRow> _query(bool includeArchived) {
    final q = db.select(db.products)
      ..orderBy([(t) => OrderingTerm.asc(t.name.collate(Collate.noCase))]);
    if (!includeArchived) q.where((t) => t.isArchived.equals(0));
    return q;
  }

  @override
  Stream<List<ProductEntity>> watchProducts({bool includeArchived = false}) =>
      _query(includeArchived).watch().map((rows) => rows.map(productFromRow).toList());

  @override
  Future<List<ProductEntity>> getProducts({bool includeArchived = false}) async =>
      (await _query(includeArchived).get()).map(productFromRow).toList();

  @override
  Future<ProductEntity?> getProduct(int id) async {
    final row = await (db.select(db.products)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    return row == null ? null : productFromRow(row);
  }

  @override
  Future<Map<int, ProductEntity>> getProductsByIds(Iterable<int> ids) async {
    final list = ids.toSet().toList();
    if (list.isEmpty) return {};
    final rows =
        await (db.select(db.products)..where((t) => t.id.isIn(list))).get();
    return {for (final r in rows) r.id: productFromRow(r)};
  }

  Future<void> _ensureUniqueName(String name, {int? exceptId}) async {
    final key = name.trim().toLowerCase();
    final rows = await (db.select(db.products)
          ..where((t) => t.isArchived.equals(0)))
        .get();
    final clash = rows.any((r) => r.id != exceptId && r.name.trim().toLowerCase() == key);
    if (clash) throw DuplicateProductNameException(name.trim());
  }

  Future<void> _ensureUniqueBarcode(String? barcode, {int? exceptId}) async {
    final code = _blankToNull(barcode);
    if (code == null) return;
    final q = db.select(db.products)
      ..where((t) => t.isArchived.equals(0) & t.barcode.equals(code));
    if (exceptId != null) q.where((t) => t.id.equals(exceptId).not());
    if ((await q.get()).isNotEmpty) throw DuplicateBarcodeException(code);
  }

  @override
  Future<ProductEntity?> findByBarcode(String code) async {
    final c = code.trim();
    if (c.isEmpty) return null;
    final row = await (db.select(db.products)
          ..where((t) => t.isArchived.equals(0) & t.barcode.equals(c))
          ..limit(1))
        .getSingleOrNull();
    return row == null ? null : productFromRow(row);
  }

  @override
  Future<int> addProduct(ProductEntity product) {
    return db.transaction(() async {
      await _ensureUniqueName(product.name);
      await _ensureUniqueBarcode(product.barcode);
      return db.into(db.products).insert(productToCompanion(product));
    });
  }

  @override
  Future<void> updateProduct(ProductEntity product) async {
    final id = product.id;
    if (id == null) return;
    await db.transaction(() async {
      if (!product.isArchived) {
        await _ensureUniqueName(product.name, exceptId: id);
        await _ensureUniqueBarcode(product.barcode, exceptId: id);
      }
      final now = DateTime.now();
      await (db.update(db.products)..where((t) => t.id.equals(id))).write(
        productToCompanion(product.copyWith(updatedAt: now)).copyWith(
          id: const Value.absent(),
          createdAt: const Value.absent(),
        ),
      );
    });
  }

  @override
  Future<bool> deleteProduct(int id) {
    return db.transaction(() async {
      final used = await (db.selectOnly(db.saleItems)
            ..addColumns([db.saleItems.id])
            ..where(db.saleItems.productId.equals(id))
            ..limit(1))
          .getSingleOrNull();
      final purchased = await (db.selectOnly(db.purchaseItems)
            ..addColumns([db.purchaseItems.id])
            ..where(db.purchaseItems.productId.equals(id))
            ..limit(1))
          .getSingleOrNull();
      if (used == null && purchased == null) {
        await (db.delete(db.products)..where((t) => t.id.equals(id))).go();
        return true;
      }
      await (db.update(db.products)..where((t) => t.id.equals(id))).write(
        ProductsCompanion(
          isArchived: const Value(1),
          updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
        ),
      );
      return false;
    });
  }

  @override
  Future<void> adjustStock(int id, double delta) => db.addToStock(id, delta);

  @override
  Stream<int> watchLowStockCount(StockSettings settings, {bool includeOut = true}) {
    return watchProducts().map((list) => list.where((p) {
          final s = p.status(settings);
          if (s == StockStatus.low) return true;
          return includeOut && (s == StockStatus.out || s == StockStatus.negative);
        }).length);
  }
}
