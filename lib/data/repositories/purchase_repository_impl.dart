import 'package:drift/drift.dart';

import '../../domain/entities/purchase.dart';
import '../../domain/repositories/purchase_repository.dart';
import '../datasources/local/app_database.dart';
import 'ledger.dart';
import 'product_repository_impl.dart';

class PurchaseRepositoryImpl implements PurchaseRepository {
  final AppDatabase db;

  PurchaseRepositoryImpl(this.db);

  /// Product ids (among [ids]) that currently track stock.
  Future<Set<int>> _tracked(Iterable<int> ids) async {
    final list = ids.toSet().toList();
    if (list.isEmpty) return {};
    final rows = await (db.select(db.products)..where((t) => t.id.isIn(list))).get();
    return {
      for (final r in rows)
        if (productFromRow(r).tracksStock) r.id,
    };
  }

  @override
  Future<int> addPurchase(Purchase purchase, {bool updateCostPrice = true}) {
    return db.transaction(() async {
      final items = purchase.items;
      final id = await db.into(db.purchases).insert(PurchasesCompanion.insert(
            supplierName: Value(blankToNull(purchase.supplierName)),
            supplierPhone: Value(blankToNull(purchase.supplierPhone)),
            billNumber: Value(blankToNull(purchase.billNumber)),
            notes: Value(blankToNull(purchase.notes)),
            paymentType: Value(purchase.paymentType),
            total: items.isEmpty ? purchase.total : purchase.itemsTotal,
            timestamp: purchase.timestamp.millisecondsSinceEpoch,
          ));
      final linked = items.map((i) => i.productId).whereType<int>();
      final existing = linked.isEmpty
          ? <int>{}
          : (await (db.select(db.products)..where((t) => t.id.isIn(linked.toSet().toList())))
                  .get())
              .map((r) => r.id)
              .toSet();
      final tracked = await _tracked(existing);
      for (var i = 0; i < items.length; i++) {
        final item = items[i];
        final pid = item.productId != null && existing.contains(item.productId)
            ? item.productId
            : null;
        await db.into(db.purchaseItems).insert(PurchaseItemsCompanion.insert(
              purchaseId: id,
              productId: Value(pid),
              name: item.name.trim(),
              quantity: item.quantity,
              unitCost: item.unitCost,
              lineTotal: item.lineTotal,
              position: Value(i),
            ));
        if (pid == null) continue;
        if (tracked.contains(pid)) await db.addToStock(pid, item.quantity);
        if (updateCostPrice && item.unitCost > 0) {
          await (db.update(db.products)..where((t) => t.id.equals(pid))).write(
            ProductsCompanion(
              costPrice: Value(item.unitCost),
              updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
            ),
          );
        }
      }
      return id;
    });
  }

  Future<List<Purchase>> _load(List<PurchaseRow> rows) async {
    if (rows.isEmpty) return const [];
    final ids = rows.map((r) => r.id).toList();
    final items = await (db.select(db.purchaseItems)
          ..where((t) => t.purchaseId.isIn(ids))
          ..orderBy([(t) => OrderingTerm.asc(t.purchaseId), (t) => OrderingTerm.asc(t.position)]))
        .get();
    final byPurchase = <int, List<PurchaseItem>>{};
    for (final i in items) {
      (byPurchase[i.purchaseId] ??= []).add(PurchaseItem(
        id: i.id,
        productId: i.productId,
        name: i.name,
        quantity: i.quantity,
        unitCost: i.unitCost,
      ));
    }
    return [
      for (final r in rows)
        Purchase(
          id: r.id,
          supplierName: r.supplierName,
          supplierPhone: r.supplierPhone,
          billNumber: r.billNumber,
          notes: r.notes,
          paymentType: r.paymentType,
          total: r.total,
          timestamp: DateTime.fromMillisecondsSinceEpoch(r.timestamp),
          items: byPurchase[r.id] ?? const [],
        ),
    ];
  }

  @override
  Future<List<Purchase>> getPurchases({DateTime? from, DateTime? to}) async {
    final q = db.select(db.purchases)
      ..orderBy([(t) => OrderingTerm.desc(t.timestamp), (t) => OrderingTerm.desc(t.id)]);
    if (from != null) q.where((t) => t.timestamp.isBiggerOrEqualValue(dayStartMs(from)));
    if (to != null) q.where((t) => t.timestamp.isSmallerOrEqualValue(dayEndMs(to)));
    return _load(await q.get());
  }

  @override
  Future<Purchase?> getPurchase(int id) async {
    final row = await (db.select(db.purchases)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    if (row == null) return null;
    return (await _load([row])).first;
  }

  @override
  Future<void> deletePurchase(int id) {
    return db.transaction(() async {
      final items = await (db.select(db.purchaseItems)
            ..where((t) => t.purchaseId.equals(id)))
          .get();
      final tracked = await _tracked(items.map((i) => i.productId).whereType<int>());
      for (final i in items) {
        if (i.productId != null && tracked.contains(i.productId)) {
          await db.addToStock(i.productId!, -i.quantity);
        }
      }
      await (db.delete(db.purchaseItems)..where((t) => t.purchaseId.equals(id))).go();
      await (db.delete(db.purchases)..where((t) => t.id.equals(id))).go();
    });
  }
}
