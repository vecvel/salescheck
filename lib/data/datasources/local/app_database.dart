import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

import '../../../core/utils/phone_utils.dart';
import 'sales_table.dart';

part 'app_database.g.dart';

/// Saved Assistant conversations (v4). Part of a full backup file; the older
/// JSON backup neither includes nor wipes this table. The two JSON columns
/// are opaque to the data layer.
@DataClassName('AssistantChatRow')
@TableIndex(name: 'assistant_chats_updated_at_idx', columns: {#updatedAt})
class AssistantChats extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text()();
  TextColumn get preview => text()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  TextColumn get entriesJson => text()();
  TextColumn get historyJson => text()();
}

@DriftDatabase(tables: [
  Sales,
  Settings,
  Products,
  SaleItems,
  Customers,
  Payments,
  Purchases,
  PurchaseItems,
  Expenses,
  AssistantChats,
])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  /// For tests: run on any executor (e.g. `NativeDatabase.memory()`).
  AppDatabase.forTesting(super.e);

  /// Another database file, e.g. one read from a backup.
  AppDatabase.file(File file) : super(NativeDatabase(file));

  @override
  int get schemaVersion => 4;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) => m.createAll(),
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            await m.createTable(products);
            await m.createTable(saleItems);
            await m.createIndex(saleItemsSaleIdIdx);
            // Every existing sale becomes one manual line (lossless).
            await customStatement('''
              INSERT INTO sale_items (sale_id, product_id, name, item_type,
                quantity, unit_cost, unit_price, discount_percent,
                line_cost, line_total, position)
              SELECT id, NULL, product_name, 'manual', 1, buying_price,
                selling_price, 0, buying_price, selling_price, 0
              FROM sales
            ''');
          }
          if (from < 3) {
            await m.createTable(customers);
            await m.createIndex(customersPhoneIdx);
            await m.addColumn(sales, sales.customerId);
            await m.addColumn(sales, sales.invoiceNumber);
            await m.createIndex(salesCustomerIdIdx);
            await m.createIndex(salesInvoiceNumberIdx);
            await m.createTable(payments);
            await m.createIndex(paymentsSaleIdIdx);
            await m.createIndex(paymentsCustomerIdIdx);
            if (from >= 2) {
              // From v1 these tables were just created with every column.
              await m.addColumn(products, products.taxRate);
              await m.addColumn(products, products.hsnCode);
              await m.addColumn(products, products.barcode);
              await m.addColumn(saleItems, saleItems.taxRate);
              await m.addColumn(saleItems, saleItems.hsnCode);
            }
            await m.createIndex(productsBarcodeIdx);
            await m.createTable(purchases);
            await m.createTable(purchaseItems);
            await m.createIndex(purchaseItemsPurchaseIdIdx);
            await m.createTable(expenses);
            for (final c in [
              settings.shopPhone,
              settings.shopEmail,
              settings.shopAddress,
              settings.shopState,
              settings.shopGstin,
              settings.upiId,
              settings.invoicePrefix,
              settings.nextInvoiceNumber,
            ]) {
              await m.addColumn(settings, c);
            }
            // Existing pay-later sales keep their status and get no
            // payments: they stay fully due.
            await backfillCustomersAndInvoices();
          }
          if (from < 4) {
            // Safe to run again: a database that went back to v3 after an
            // older build opened it still has the chats table and index.
            await m.createTable(assistantChats);
            await customStatement(
              'CREATE INDEX IF NOT EXISTS assistant_chats_updated_at_idx '
              'ON assistant_chats (updated_at)',
            );
          }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );

  /// Links every sale without a customer to one, creating one customer per
  /// distinct (country code, normalised phone) found in the sale snapshots
  /// (name = the most recent non-empty name, else the phone; createdAt = the
  /// first sale's time). Then numbers every sale without an invoice number in
  /// timestamp order (`invoicePrefix` + 4 digits) and moves the shop's
  /// `nextInvoiceNumber` past them. Used by the v2→v3 migration and by
  /// restoring format 1/2 backups. Raw SQL only, so it is safe mid-migration.
  Future<void> backfillCustomersAndInvoices() async {
    final rows = await customSelect(
      'SELECT id, customer_name, customer_phone, country_code, timestamp '
      'FROM sales WHERE customer_id IS NULL AND customer_phone IS NOT NULL '
      'ORDER BY timestamp ASC, id ASC',
    ).get();
    final groups = <String, _CustomerSeed>{};
    for (final r in rows) {
      final cc = normalizeCountryCode(r.read<String?>('country_code'));
      final phone =
          normalizePhone(r.read<String>('customer_phone'), countryCode: cc);
      if (phone.isEmpty) continue;
      final ts = r.read<int>('timestamp');
      final seed = groups.putIfAbsent(
          '$cc|$phone', () => _CustomerSeed(cc, phone, ts));
      seed.saleIds.add(r.read<int>('id'));
      seed.lastAt = ts;
      final name = r.read<String?>('customer_name')?.trim();
      if (name != null && name.isNotEmpty) seed.name = name;
    }
    for (final seed in groups.values) {
      final existing = await customSelect(
        'SELECT id FROM customers WHERE country_code = ? AND phone = ?',
        variables: [Variable.withString(seed.countryCode), Variable.withString(seed.phone)],
      ).getSingleOrNull();
      final int customerId;
      if (existing != null) {
        customerId = existing.read<int>('id');
      } else {
        customerId = await customInsert(
          'INSERT INTO customers (name, phone, country_code, created_at, updated_at) '
          'VALUES (?, ?, ?, ?, ?)',
          variables: [
            Variable.withString(seed.name ?? seed.phone),
            Variable.withString(seed.phone),
            Variable.withString(seed.countryCode),
            Variable.withInt(seed.firstAt),
            Variable.withInt(seed.lastAt),
          ],
          updates: {customers},
        );
      }
      const chunk = 500;
      for (var i = 0; i < seed.saleIds.length; i += chunk) {
        final ids = seed.saleIds.skip(i).take(chunk).toList();
        await customUpdate(
          'UPDATE sales SET customer_id = ? WHERE id IN (${List.filled(ids.length, '?').join(', ')})',
          variables: [
            Variable.withInt(customerId),
            for (final id in ids) Variable.withInt(id),
          ],
          updates: {sales},
        );
      }
    }

    final unnumbered = await customSelect(
      'SELECT id FROM sales WHERE invoice_number IS NULL ORDER BY timestamp ASC, id ASC',
    ).get();
    if (unnumbered.isEmpty) return;
    final setting = await customSelect(
      'SELECT id, invoice_prefix, next_invoice_number FROM settings ORDER BY id LIMIT 1',
    ).getSingleOrNull();
    final prefix = setting?.read<String>('invoice_prefix') ?? 'INV-';
    var next = setting?.read<int>('next_invoice_number') ?? 1;
    for (final r in unnumbered) {
      await customUpdate(
        'UPDATE sales SET invoice_number = ? WHERE id = ?',
        variables: [
          Variable.withString(formatInvoiceNumber(prefix, next)),
          Variable.withInt(r.read<int>('id')),
        ],
        updates: {sales},
      );
      next++;
    }
    if (setting == null) {
      await customInsert(
        'INSERT INTO settings (id, invoice_prefix, next_invoice_number) VALUES (1, ?, ?)',
        variables: [Variable.withString(prefix), Variable.withInt(next)],
        updates: {settings},
      );
    } else {
      await customUpdate(
        'UPDATE settings SET next_invoice_number = ? WHERE id = ?',
        variables: [Variable.withInt(next), Variable.withInt(setting.read<int>('id'))],
        updates: {settings},
      );
    }
  }

  /// Takes the next invoice number from the shop profile (creating the
  /// settings row when missing) and advances the counter. Call inside the
  /// transaction that stores the sale.
  Future<String> takeNextInvoiceNumber() async {
    final row = await (select(settings)..orderBy([(t) => OrderingTerm.asc(t.id)])
          ..limit(1))
        .getSingleOrNull();
    if (row == null) {
      await into(settings).insert(const SettingsCompanion(
        id: Value(1),
        nextInvoiceNumber: Value(2),
      ));
      return formatInvoiceNumber('INV-', 1);
    }
    await (update(settings)..where((t) => t.id.equals(row.id)))
        .write(SettingsCompanion(nextInvoiceNumber: Value(row.nextInvoiceNumber + 1)));
    return formatInvoiceNumber(row.invoicePrefix, row.nextInvoiceNumber);
  }

  // Settings related queries
  Future<Setting?> getSettings() => select(settings).getSingleOrNull();

  Future<int> upsertSettings(SettingsCompanion entry) {
    return into(settings).insertOnConflictUpdate(entry);
  }

  // Basic CRUD for Sales
  Future<List<Sale>> getAllSales() =>
      (select(sales)..orderBy([(t) => OrderingTerm.desc(t.timestamp)])).get();

  Future<Sale> getSaleById(int id) =>
      (select(sales)..where((t) => t.id.equals(id))).getSingle();

  Future<int> insertSale(SalesCompanion sale) => into(sales).insert(sale);

  Future<bool> updateSale(Sale sale) => update(sales).replace(sale);

  Future<int> deleteSale(int id) =>
      (delete(sales)..where((t) => t.id.equals(id))).go();

  Future<void> deleteAllSales() => delete(sales).go();

  Future<List<Sale>> getSalesByDateRange(int start, int end) {
    return (select(sales)
          ..where((t) => t.timestamp.isBetweenValues(start, end))
          ..orderBy([(t) => OrderingTerm.desc(t.timestamp)]))
        .get();
  }

  /// Sum of payments per sale for the given sale ids (sales without
  /// payments are absent). Chunked like [getItemsForSales].
  Future<Map<int, double>> paidBySale(List<int> saleIds) async {
    final result = <int, double>{};
    if (saleIds.isEmpty) return result;
    const chunk = 500;
    for (var i = 0; i < saleIds.length; i += chunk) {
      final ids = saleIds.sublist(
          i, i + chunk > saleIds.length ? saleIds.length : i + chunk);
      final rows = await customSelect(
        'SELECT sale_id, SUM(amount) AS paid FROM payments '
        'WHERE sale_id IN (${List.filled(ids.length, '?').join(', ')}) GROUP BY sale_id',
        variables: [for (final id in ids) Variable.withInt(id)],
        readsFrom: {payments},
      ).get();
      for (final r in rows) {
        result[r.read<int>('sale_id')] = r.read<double>('paid');
      }
    }
    return result;
  }

  /// Sum of payments per sale for every sale that has any.
  Future<Map<int, double>> paidByAllSales() async {
    final rows = await customSelect(
      'SELECT sale_id, SUM(amount) AS paid FROM payments '
      'WHERE sale_id IS NOT NULL GROUP BY sale_id',
      readsFrom: {payments},
    ).get();
    return {for (final r in rows) r.read<int>('sale_id'): r.read<double>('paid')};
  }

  // Sale items

  /// Items of the given sales, ordered by sale then position. Ids are queried
  /// in chunks (SQLite variable limit), never one query per sale.
  Future<List<SaleItemRow>> getItemsForSales(List<int> saleIds) async {
    if (saleIds.isEmpty) return const [];
    const chunk = 500;
    final result = <SaleItemRow>[];
    for (var i = 0; i < saleIds.length; i += chunk) {
      final ids = saleIds.sublist(
          i, i + chunk > saleIds.length ? saleIds.length : i + chunk);
      result.addAll(await (select(saleItems)
            ..where((t) => t.saleId.isIn(ids))
            ..orderBy([
              (t) => OrderingTerm.asc(t.saleId),
              (t) => OrderingTerm.asc(t.position),
            ]))
          .get());
    }
    return result;
  }

  Future<List<SaleItemRow>> getItemsForSale(int saleId) =>
      (select(saleItems)
            ..where((t) => t.saleId.equals(saleId))
            ..orderBy([(t) => OrderingTerm.asc(t.position)]))
          .get();

  Future<List<SaleItemRow>> getAllSaleItems() => (select(saleItems)
        ..orderBy([
          (t) => OrderingTerm.asc(t.saleId),
          (t) => OrderingTerm.asc(t.position),
        ]))
      .get();

  /// Adds [delta] to a product's stock (no-op when the product is gone).
  Future<void> addToStock(int productId, double delta) async {
    if (delta == 0) return;
    await customUpdate(
      'UPDATE products SET stock_qty = stock_qty + ?, updated_at = ? WHERE id = ?',
      variables: [
        Variable.withReal(delta),
        Variable.withInt(DateTime.now().millisecondsSinceEpoch),
        Variable.withInt(productId),
      ],
      updates: {products},
    );
  }
}

/// `INV-` + 7 → `INV-0007` (at least 4 digits).
String formatInvoiceNumber(String prefix, int number) =>
    '$prefix${number.toString().padLeft(4, '0')}';

class _CustomerSeed {
  final String countryCode;
  final String phone;
  final int firstAt;
  int lastAt;
  String? name;
  final List<int> saleIds = [];

  _CustomerSeed(this.countryCode, this.phone, this.firstAt) : lastAt = firstAt;
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(p.join(dbFolder.path, 'db.sqlite'));

    // In version 3 of package:sqlite3, it uses build hooks to bundle sqlite3.
    // NativeDatabase in drift 2.24.0+ will automatically find it.
    return NativeDatabase.createInBackground(file);
  });
}
