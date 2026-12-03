import 'dart:convert';

import 'package:drift/drift.dart';

import '../../core/utils/phone_utils.dart';
import '../../domain/entities/payment.dart';
import '../../domain/entities/product_entity.dart';
import '../../domain/entities/sale_entity.dart';
import '../../domain/entities/stock_settings.dart';
import '../../domain/repositories/sales_repository.dart';
import '../../domain/services/stock_service.dart';
import '../datasources/local/app_database.dart';
import 'ledger.dart';
import 'product_repository_impl.dart';

/// Current backup format written by [SalesRepositoryImpl.exportBackup].
const int backupFormatVersion = 3;

class SalesRepositoryImpl implements SalesRepository {
  final AppDatabase db;
  final StockSettings Function() _stockSettings;

  /// [stockSettings] supplies the app-wide stock defaults used to enforce the
  /// block rule (defaults: warn and allow).
  SalesRepositoryImpl(this.db, {StockSettings Function()? stockSettings})
      : _stockSettings = stockSettings ?? (() => const StockSettings());

  // ---------------------------------------------------------------- reads

  @override
  Future<List<SaleEntity>> getSalesByDate(DateTime date) async {
    final startOfDay = DateTime(date.year, date.month, date.day).millisecondsSinceEpoch;
    final endOfDay =
        DateTime(date.year, date.month, date.day, 23, 59, 59).millisecondsSinceEpoch;
    return _withItems(await db.getSalesByDateRange(startOfDay, endOfDay));
  }

  @override
  Future<List<SaleEntity>> getSalesByRange(DateTime start, DateTime end) async {
    final startMs = DateTime(start.year, start.month, start.day).millisecondsSinceEpoch;
    final endMs = DateTime(end.year, end.month, end.day, 23, 59, 59).millisecondsSinceEpoch;
    return _withItems(await db.getSalesByDateRange(startMs, endMs));
  }

  @override
  Future<List<SaleEntity>> getAllSales() async =>
      // Everything is wanted: one query for all items instead of id chunks.
      loadSaleEntities(db, await db.getAllSales(), all: true);

  @override
  Future<SaleEntity?> getSale(int id) async {
    final row = await (db.select(db.sales)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    if (row == null) return null;
    return _withItems([row]).then((l) => l.first);
  }

  @override
  Future<List<SaleItemEntity>> getSaleItems(int saleId) async =>
      (await db.getItemsForSale(saleId)).map(saleItemFromRow).toList();

  Future<List<SaleEntity>> _withItems(List<Sale> sales) => loadSaleEntities(db, sales);

  // ---------------------------------------------------------------- writes

  @override
  Future<int> addSale(SaleEntity sale, {InitialPayment? initialPayment}) {
    return db.transaction(() async {
      final requested = StockService.demandOf(sale.effectiveItems);
      final products = await _productsFor(requested.keys);
      final items = _withCurrentTypes(sale.effectiveItems, products);
      final demand = _tracked(requested, products);
      _enforceBlockRule(demand, const {}, products);
      var stored = await linkSaleCustomer(db, sale);
      stored = stored.copyWith(
          invoiceNumber: sale.invoiceNumber ?? await db.takeNextInvoiceNumber());
      final id = await db.into(db.sales).insert(_saleCompanion(stored));
      await _insertItems(id, items);
      for (final e in demand.entries) {
        await db.addToStock(e.key, -e.value);
      }
      final pay = initialPayment;
      if (pay != null && stored.isPayLater && pay.amount > moneyEpsilon) {
        final amount = pay.amount < stored.discountedPrice
            ? pay.amount
            : stored.discountedPrice;
        await db.into(db.payments).insert(PaymentsCompanion.insert(
              customerId: Value(stored.customerId),
              saleId: Value(id),
              amount: amount,
              method: pay.method,
              note: Value(blankToNull(pay.note)),
              timestamp: stored.timestamp.millisecondsSinceEpoch,
            ));
        await settleSaleIfPaid(db, id);
      }
      return id;
    });
  }

  @override
  Future<void> updateSale(SaleEntity sale) async {
    final id = sale.id;
    if (id == null) return;
    await db.transaction(() async {
      final exists = await (db.select(db.sales)..where((t) => t.id.equals(id)))
          .getSingleOrNull();
      if (exists == null) return;
      final oldDemand =
          StockService.demandOf((await db.getItemsForSale(id)).map(saleItemFromRow));
      final newDemand = StockService.demandOf(sale.effectiveItems);
      final products = await _productsFor({...oldDemand.keys, ...newDemand.keys});
      final items = _withCurrentTypes(sale.effectiveItems, products);
      // Only products that track stock *now* move, on both sides: a product
      // switched to "No stock" is left alone, one switched to "Track stock"
      // gets the difference this edit makes.
      final previous = _tracked(oldDemand, products);
      final demand = _tracked(newDemand, products);
      _enforceBlockRule(demand, previous, products);
      // Restore the old lines' stock and apply the new ones (net per product).
      for (final pid in {...previous.keys, ...demand.keys}) {
        await db.addToStock(pid, (previous[pid] ?? 0) - (demand[pid] ?? 0));
      }
      await (db.delete(db.saleItems)..where((t) => t.saleId.equals(id))).go();
      await _insertItems(id, items);
      final linked = await linkSaleCustomer(db, sale);
      var companion = _saleCompanion(linked);
      if (linked.invoiceNumber == null) {
        companion = companion.copyWith(invoiceNumber: const Value.absent());
      }
      await (db.update(db.sales)..where((t) => t.id.equals(id))).write(companion);
      await (db.update(db.payments)..where((t) => t.saleId.equals(id)))
          .write(PaymentsCompanion(customerId: Value(linked.customerId)));
      await settleSaleIfPaid(db, id);
      // A sale settled by its payments that now totals more owes the rest
      // again; one recorded as paid without payments stays paid.
      if (await paidForSale(db, id) > moneyEpsilon) {
        await reopenSaleIfShort(db, id);
      }
    });
  }

  @override
  Future<void> deleteSale(int id) async {
    await db.transaction(() async {
      final oldDemand =
          StockService.demandOf((await db.getItemsForSale(id)).map(saleItemFromRow));
      final previous = _tracked(oldDemand, await _productsFor(oldDemand.keys));
      for (final e in previous.entries) {
        await db.addToStock(e.key, e.value);
      }
      await (db.delete(db.saleItems)..where((t) => t.saleId.equals(id))).go();
      await (db.delete(db.payments)..where((t) => t.saleId.equals(id))).go();
      await db.deleteSale(id);
    });
  }

  Future<Map<int, ProductEntity>> _productsFor(Iterable<int> ids) async {
    final list = ids.toSet().toList();
    if (list.isEmpty) return const {};
    final rows =
        await (db.select(db.products)..where((t) => t.id.isIn(list))).get();
    return {for (final r in rows) r.id: productFromRow(r)};
  }

  /// [demand] restricted to products that currently track stock.
  static Map<int, double> _tracked(
    Map<int, double> demand,
    Map<int, ProductEntity> products,
  ) =>
      {
        for (final e in demand.entries)
          if (products[e.key]?.tracksStock ?? false) e.key: e.value,
      };

  /// Product-linked lines take their product's current type, so the stored
  /// type always says how the line was counted.
  static List<SaleItemEntity> _withCurrentTypes(
    List<SaleItemEntity> items,
    Map<int, ProductEntity> products,
  ) =>
      [
        for (final item in items)
          if (item.productId != null && products[item.productId] != null)
            item.copyWith(
                itemType: SaleItemType.fromProductType(products[item.productId]!.type))
          else
            item,
      ];

  void _enforceBlockRule(
    Map<int, double> demand,
    Map<int, double> previous,
    Map<int, ProductEntity> products,
  ) {
    if (demand.isEmpty) return;
    final issues = StockService.evaluate(
      requested: demand,
      previous: previous,
      products: products,
      settings: _stockSettings(),
    );
    final blocked = issues.where((i) => i.blocked).toList();
    if (blocked.isNotEmpty) throw InsufficientStockException(blocked);
  }

  Future<void> _insertItems(int saleId, List<SaleItemEntity> items) async {
    if (items.isEmpty) return;
    await db.batch((b) {
      b.insertAll(db.saleItems, [
        for (var i = 0; i < items.length; i++) _itemCompanion(saleId, items[i], i),
      ]);
    });
  }

  // ---------------------------------------------------------------- backup

  @override
  Future<Map<String, dynamic>> exportBackup() async {
    final settings = await db.getSettings();
    final products = await db.select(db.products).get();
    final customers = await (db.select(db.customers)
          ..orderBy([(t) => OrderingTerm.asc(t.id)]))
        .get();
    final sales = await db.getAllSales();
    final items = await db.getAllSaleItems();
    final payments = await (db.select(db.payments)
          ..orderBy([(t) => OrderingTerm.asc(t.id)]))
        .get();
    final purchases = await (db.select(db.purchases)
          ..orderBy([(t) => OrderingTerm.asc(t.id)]))
        .get();
    final purchaseItems = await (db.select(db.purchaseItems)
          ..orderBy([(t) => OrderingTerm.asc(t.purchaseId), (t) => OrderingTerm.asc(t.position)]))
        .get();
    final expenses = await (db.select(db.expenses)
          ..orderBy([(t) => OrderingTerm.asc(t.id)]))
        .get();
    final bySale = <int, List<SaleItemRow>>{};
    for (final i in items) {
      (bySale[i.saleId] ??= []).add(i);
    }
    final byPurchase = <int, List<PurchaseItemRow>>{};
    for (final i in purchaseItems) {
      (byPurchase[i.purchaseId] ??= []).add(i);
    }
    return {
      'format': backupFormatVersion,
      'exportedAt': DateTime.now().millisecondsSinceEpoch,
      if (settings != null)
        'shopProfile': {
          'shopOwnerName': settings.shopOwnerName,
          'businessName': settings.businessName,
          'shopPhone': settings.shopPhone,
          'shopEmail': settings.shopEmail,
          'shopAddress': settings.shopAddress,
          'shopState': settings.shopState,
          'shopGstin': settings.shopGstin,
          'upiId': settings.upiId,
          'invoicePrefix': settings.invoicePrefix,
          'nextInvoiceNumber': settings.nextInvoiceNumber,
        },
      'products': [
        for (final p in products)
          {
            'id': p.id,
            'name': p.name,
            'type': p.type,
            'costPrice': p.costPrice,
            'sellingPrice': p.sellingPrice,
            'unit': p.unit,
            'stockQty': p.stockQty,
            'lowStockThreshold': p.lowStockThreshold,
            'outOfStockRule': p.outOfStockRule,
            'reserve': p.reserve,
            'isArchived': p.isArchived,
            'createdAt': p.createdAt,
            'updatedAt': p.updatedAt,
            'taxRate': p.taxRate,
            'hsnCode': p.hsnCode,
            'barcode': p.barcode,
          },
      ],
      'customers': [for (final c in customers) c.toJson()],
      'sales': [
        for (final s in sales)
          {
            'id': s.id,
            'productName': s.productName,
            'buyingPrice': s.buyingPrice,
            'sellingPrice': s.sellingPrice,
            'discountedPrice': s.discountedPrice,
            'discount': s.discount,
            'paymentType': s.paymentType,
            'status': s.status,
            'customerName': s.customerName,
            'customerPhone': s.customerPhone,
            'countryCode': s.countryCode,
            'notes': s.notes,
            'timestamp': s.timestamp,
            'isClosed': s.isClosed,
            'activities': s.activities,
            'images': s.images,
            'customerId': s.customerId,
            'invoiceNumber': s.invoiceNumber,
            'items': [
              for (final i in bySale[s.id] ?? const <SaleItemRow>[])
                {
                  'productId': i.productId,
                  'name': i.name,
                  'itemType': i.itemType,
                  'quantity': i.quantity,
                  'unitCost': i.unitCost,
                  'unitPrice': i.unitPrice,
                  'discountPercent': i.discountPercent,
                  'lineCost': i.lineCost,
                  'lineTotal': i.lineTotal,
                  'position': i.position,
                  'taxRate': i.taxRate,
                  'hsnCode': i.hsnCode,
                },
            ],
          },
      ],
      'payments': [for (final p in payments) p.toJson()],
      'purchases': [
        for (final p in purchases)
          {
            ...p.toJson(),
            'items': [
              for (final i in byPurchase[p.id] ?? const <PurchaseItemRow>[])
                {
                  'productId': i.productId,
                  'name': i.name,
                  'quantity': i.quantity,
                  'unitCost': i.unitCost,
                  'lineTotal': i.lineTotal,
                  'position': i.position,
                },
            ],
          },
      ],
      'expenses': [for (final e in expenses) e.toJson()],
    };
  }

  @override
  Future<void> importBackup(Object? data) async {
    final List<dynamic> salesJson;
    final List<dynamic> productsJson;
    var customersJson = const <dynamic>[];
    var paymentsJson = const <dynamic>[];
    var purchasesJson = const <dynamic>[];
    var expensesJson = const <dynamic>[];
    Map<String, dynamic>? shopJson;
    var format = 1;
    if (data is List) {
      // Format 1: bare list of sales, no products, no items.
      salesJson = data;
      productsJson = const [];
    } else if (data is Map) {
      // Refuse anything that isn't a Salescheck backup this version can read
      // *before* the restore wipes the database.
      final f = data['format'];
      if (f is! num || f != f.toInt() || f < 2) {
        throw const FormatException('Not a Salescheck backup');
      }
      if (f > backupFormatVersion) {
        throw const UnsupportedBackupFormatException();
      }
      format = f.toInt();
      final sales = data['sales'];
      if (sales is! List) {
        throw const FormatException('Malformed Salescheck backup');
      }
      List<dynamic> list(String key) {
        final v = data[key];
        if (v == null) return const [];
        if (v is! List) throw const FormatException('Malformed Salescheck backup');
        return v;
      }

      salesJson = sales;
      productsJson = list('products');
      if (format >= 3) {
        customersJson = list('customers');
        paymentsJson = list('payments');
        purchasesJson = list('purchases');
        expensesJson = list('expenses');
        final shop = data['shopProfile'];
        if (shop != null && shop is! Map) {
          throw const FormatException('Malformed Salescheck backup');
        }
        shopJson = shop == null ? null : Map<String, dynamic>.from(shop as Map);
      }
    } else {
      throw const FormatException('Unrecognised backup format');
    }

    await db.transaction(() async {
      await db.delete(db.payments).go();
      await db.delete(db.saleItems).go();
      await db.delete(db.sales).go();
      await db.delete(db.purchaseItems).go();
      await db.delete(db.purchases).go();
      await db.delete(db.expenses).go();
      await db.delete(db.customers).go();
      await db.delete(db.products).go();

      final now = DateTime.now().millisecondsSinceEpoch;
      Value<int> idOf(Map<String, dynamic> m) =>
          m['id'] is num ? Value((m['id'] as num).toInt()) : const Value.absent();
      int? refIn(Object? v, Set<int> ids) {
        final id = v is num ? v.toInt() : null;
        return id != null && ids.contains(id) ? id : null;
      }

      final productIds = <int>{};
      for (final raw in productsJson) {
        final m = Map<String, dynamic>.from(raw as Map);
        final id = await db.into(db.products).insert(ProductsCompanion(
              id: idOf(m),
              name: Value((m['name'] ?? '').toString()),
              type: Value(ProductType.fromDb(m['type'] as String?).dbValue),
              costPrice: Value(_d(m['costPrice'])),
              sellingPrice: Value(_d(m['sellingPrice'])),
              unit: Value(m['unit'] as String?),
              stockQty: Value(_d(m['stockQty'])),
              lowStockThreshold: Value(_dn(m['lowStockThreshold'])),
              outOfStockRule:
                  Value(OutOfStockRule.fromDb(m['outOfStockRule'] as String?).dbValue),
              reserve: Value(_dn(m['reserve'])),
              isArchived: Value(_flag(m['isArchived'])),
              createdAt: Value(_i(m['createdAt'], now)),
              updatedAt: Value(_i(m['updatedAt'], now)),
              taxRate: Value(_d(m['taxRate'])),
              hsnCode: Value(m['hsnCode'] as String?),
              barcode: Value(m['barcode'] as String?),
            ));
        productIds.add(id);
      }

      final customerIds = <int>{};
      for (final raw in customersJson) {
        final m = Map<String, dynamic>.from(raw as Map);
        String? str(String k) => m[k] as String?;
        final id = await db.into(db.customers).insert(CustomersCompanion(
              id: idOf(m),
              name: Value((m['name'] ?? '').toString()),
              phone: Value((m['phone'] ?? '').toString()),
              countryCode: Value(normalizeCountryCode(str('countryCode'))),
              type: Value(str('type') ?? 'individual'),
              businessName: Value(str('businessName')),
              gstin: Value(str('gstin')),
              pan: Value(str('pan')),
              email: Value(str('email')),
              billingAddress1: Value(str('billingAddress1')),
              billingAddress2: Value(str('billingAddress2')),
              billingCity: Value(str('billingCity')),
              billingState: Value(str('billingState')),
              billingPincode: Value(str('billingPincode')),
              shippingSameAsBilling: Value(
                  m['shippingSameAsBilling'] == null ? 1 : _flag(m['shippingSameAsBilling'])),
              shippingAddress1: Value(str('shippingAddress1')),
              shippingAddress2: Value(str('shippingAddress2')),
              shippingCity: Value(str('shippingCity')),
              shippingState: Value(str('shippingState')),
              shippingPincode: Value(str('shippingPincode')),
              notes: Value(str('notes')),
              openingBalance: Value(_d(m['openingBalance'])),
              isArchived: Value(_flag(m['isArchived'])),
              createdAt: Value(_i(m['createdAt'], now)),
              updatedAt: Value(_i(m['updatedAt'], now)),
            ));
        customerIds.add(id);
      }

      final saleIds = <int>{};
      for (final raw in salesJson) {
        final m = Map<String, dynamic>.from(raw as Map);
        final images = m['images'];
        final saleId = await db.into(db.sales).insert(SalesCompanion(
              id: idOf(m),
              productName: Value((m['productName'] ?? '').toString()),
              buyingPrice: Value(_d(m['buyingPrice'])),
              sellingPrice: Value(_d(m['sellingPrice'])),
              discountedPrice: Value(_d(m['discountedPrice'])),
              discount: Value(_d(m['discount'])),
              paymentType: Value((m['paymentType'] ?? 'cash').toString()),
              status: Value((m['status'] ?? 'paid').toString()),
              customerName: Value(m['customerName'] as String?),
              customerPhone: Value(m['customerPhone'] as String?),
              countryCode: Value(m['countryCode'] as String?),
              notes: Value(m['notes'] as String?),
              timestamp: Value(_i(m['timestamp'], now)),
              isClosed: Value(_flag(m['isClosed'])),
              activities: Value(m['activities'] as String?),
              images: Value(images is List ? jsonEncode(images) : images as String?),
              customerId: Value(refIn(m['customerId'], customerIds)),
              invoiceNumber: Value(m['invoiceNumber'] as String?),
            ));
        saleIds.add(saleId);

        final rawItems = m['items'] as List?;
        final companions = <SaleItemsCompanion>[];
        if (rawItems == null || rawItems.isEmpty) {
          companions.add(_itemCompanion(
            saleId,
            SaleItemEntity.manual(
              name: (m['productName'] ?? '').toString(),
              cost: _d(m['buyingPrice']),
              price: _d(m['sellingPrice']),
            ),
            0,
          ));
        } else {
          for (var i = 0; i < rawItems.length; i++) {
            final im = Map<String, dynamic>.from(rawItems[i] as Map);
            final item = SaleItemEntity(
              productId: refIn(im['productId'], productIds),
              name: (im['name'] ?? '').toString(),
              itemType: SaleItemType.fromDb(im['itemType'] as String?),
              quantity: _d(im['quantity'], 1),
              unitCost: _d(im['unitCost']),
              unitPrice: _d(im['unitPrice']),
              discountPercent: _d(im['discountPercent']),
              taxRate: _d(im['taxRate']),
              hsnCode: im['hsnCode'] as String?,
            );
            companions.add(_itemCompanion(saleId, item, _i(im['position'], i)));
          }
        }
        await db.batch((b) => b.insertAll(db.saleItems, companions));
      }

      for (final raw in paymentsJson) {
        final m = Map<String, dynamic>.from(raw as Map);
        final saleRef = m['saleId'];
        final saleId = refIn(saleRef, saleIds);
        // A payment for a sale that is not in the backup can't be placed.
        if (saleRef != null && saleId == null) continue;
        await db.into(db.payments).insert(PaymentsCompanion(
              id: idOf(m),
              customerId: Value(refIn(m['customerId'], customerIds)),
              saleId: Value(saleId),
              amount: Value(_d(m['amount'])),
              method: Value((m['method'] ?? 'cash').toString()),
              note: Value(m['note'] as String?),
              timestamp: Value(_i(m['timestamp'], now)),
            ));
      }

      for (final raw in purchasesJson) {
        final m = Map<String, dynamic>.from(raw as Map);
        final purchaseId = await db.into(db.purchases).insert(PurchasesCompanion(
              id: idOf(m),
              supplierName: Value(m['supplierName'] as String?),
              supplierPhone: Value(m['supplierPhone'] as String?),
              billNumber: Value(m['billNumber'] as String?),
              notes: Value(m['notes'] as String?),
              paymentType: Value((m['paymentType'] ?? 'cash').toString()),
              total: Value(_d(m['total'])),
              timestamp: Value(_i(m['timestamp'], now)),
            ));
        final rawItems = (m['items'] as List?) ?? const [];
        for (var i = 0; i < rawItems.length; i++) {
          final im = Map<String, dynamic>.from(rawItems[i] as Map);
          await db.into(db.purchaseItems).insert(PurchaseItemsCompanion.insert(
                purchaseId: purchaseId,
                productId: Value(refIn(im['productId'], productIds)),
                name: (im['name'] ?? '').toString(),
                quantity: _d(im['quantity']),
                unitCost: _d(im['unitCost']),
                lineTotal: _d(im['lineTotal']),
                position: Value(_i(im['position'], i)),
              ));
        }
      }

      for (final raw in expensesJson) {
        final m = Map<String, dynamic>.from(raw as Map);
        await db.into(db.expenses).insert(ExpensesCompanion(
              id: idOf(m),
              category: Value((m['category'] ?? 'other').toString()),
              amount: Value(_d(m['amount'])),
              note: Value(m['note'] as String?),
              paymentType: Value((m['paymentType'] ?? 'cash').toString()),
              timestamp: Value(_i(m['timestamp'], now)),
            ));
      }

      final shop = shopJson;
      if (shop != null) {
        final current = await db.getSettings();
        await db.into(db.settings).insertOnConflictUpdate(SettingsCompanion(
              id: Value(current?.id ?? 1),
              shopOwnerName: Value(shop['shopOwnerName'] as String?),
              businessName: Value(shop['businessName'] as String?),
              shopPhone: Value(shop['shopPhone'] as String?),
              shopEmail: Value(shop['shopEmail'] as String?),
              shopAddress: Value(shop['shopAddress'] as String?),
              shopState: Value(shop['shopState'] as String?),
              shopGstin: Value(shop['shopGstin'] as String?),
              upiId: Value(shop['upiId'] as String?),
              invoicePrefix: Value((shop['invoicePrefix'] ?? 'INV-').toString()),
              nextInvoiceNumber: Value(_i(shop['nextInvoiceNumber'], 1)),
            ));
      }

      if (format < 3) {
        // Older backups have no customers or invoice numbers: derive them
        // like the v2→v3 migration, numbering from 1 again.
        await db.customUpdate('UPDATE settings SET next_invoice_number = 1',
            updates: {db.settings});
        await db.backfillCustomersAndInvoices();
      }
    });
  }

  // ---------------------------------------------------------------- mapping

  SalesCompanion _saleCompanion(SaleEntity sale) => SalesCompanion(
        productName: Value(sale.productName),
        buyingPrice: Value(sale.buyingPrice),
        sellingPrice: Value(sale.sellingPrice),
        discountedPrice: Value(sale.discountedPrice),
        discount: Value(sale.discount),
        paymentType: Value(sale.paymentType),
        status: Value(sale.status),
        customerName: Value(sale.customerName),
        customerPhone: Value(sale.customerPhone),
        countryCode: Value(sale.countryCode),
        notes: Value(sale.notes),
        timestamp: Value(sale.timestamp.millisecondsSinceEpoch),
        isClosed: Value(sale.isClosed ? 1 : 0),
        activities: Value(sale.activities),
        images: Value(sale.images != null ? jsonEncode(sale.images) : null),
        customerId: Value(sale.customerId),
        invoiceNumber: Value(sale.invoiceNumber),
      );

  SaleItemsCompanion _itemCompanion(int saleId, SaleItemEntity item, int position) =>
      SaleItemsCompanion.insert(
        saleId: saleId,
        productId: Value(item.productId),
        name: item.name,
        itemType: item.itemType.dbValue,
        quantity: Value(item.quantity),
        unitCost: item.unitCost,
        unitPrice: item.unitPrice,
        discountPercent: Value(item.discountPercent),
        lineCost: item.lineCost,
        lineTotal: item.lineTotal,
        position: Value(position),
        taxRate: Value(item.taxRate),
        hsnCode: Value(blankToNull(item.hsnCode)),
      );

  static double _d(Object? v, [double fallback = 0]) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v) ?? fallback;
    return fallback;
  }

  static double? _dn(Object? v) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v);
    return null;
  }

  static int _i(Object? v, int fallback) {
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v) ?? fallback;
    return fallback;
  }

  static int _flag(Object? v) {
    if (v is bool) return v ? 1 : 0;
    if (v is num) return v == 0 ? 0 : 1;
    return 0;
  }
}
