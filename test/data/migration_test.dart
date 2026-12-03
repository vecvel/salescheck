import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vecvel_daily_sales/data/datasources/local/app_database.dart';
import 'package:vecvel_daily_sales/data/repositories/customer_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/sales_repository_impl.dart';
import 'package:vecvel_daily_sales/domain/entities/sale_entity.dart';

/// Schema exactly as drift created it at schemaVersion 1.
const _v1Schema = [
  'CREATE TABLE IF NOT EXISTS "sales" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
      '"product_name" TEXT NOT NULL, "buying_price" REAL NOT NULL, '
      '"selling_price" REAL NOT NULL, "discounted_price" REAL NOT NULL, '
      '"discount" REAL NOT NULL, "payment_type" TEXT NOT NULL, "status" TEXT NOT NULL, '
      '"customer_name" TEXT NULL, "customer_phone" TEXT NULL, "country_code" TEXT NULL, '
      '"notes" TEXT NULL, "timestamp" INTEGER NOT NULL, '
      '"is_closed" INTEGER NOT NULL DEFAULT 0, "activities" TEXT NULL, "images" TEXT NULL);',
  'CREATE TABLE IF NOT EXISTS "settings" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
      '"shop_owner_name" TEXT NULL, "business_name" TEXT NULL);',
];

/// Tables added at schemaVersion 2, exactly as drift created them.
const _v2Additions = [
  'CREATE TABLE IF NOT EXISTS "products" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
      '"name" TEXT NOT NULL, "type" TEXT NOT NULL, '
      '"cost_price" REAL NOT NULL DEFAULT 0.0, "selling_price" REAL NOT NULL DEFAULT 0.0, '
      '"unit" TEXT NULL, "stock_qty" REAL NOT NULL DEFAULT 0.0, '
      '"low_stock_threshold" REAL NULL, "out_of_stock_rule" TEXT NULL, "reserve" REAL NULL, '
      '"is_archived" INTEGER NOT NULL DEFAULT 0, "created_at" INTEGER NOT NULL, '
      '"updated_at" INTEGER NOT NULL);',
  'CREATE TABLE IF NOT EXISTS "sale_items" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
      '"sale_id" INTEGER NOT NULL REFERENCES sales (id) ON DELETE CASCADE, '
      '"product_id" INTEGER NULL REFERENCES products (id) ON DELETE SET NULL, '
      '"name" TEXT NOT NULL, "item_type" TEXT NOT NULL, '
      '"quantity" REAL NOT NULL DEFAULT 1.0, "unit_cost" REAL NOT NULL, '
      '"unit_price" REAL NOT NULL, "discount_percent" REAL NOT NULL DEFAULT 0.0, '
      '"line_cost" REAL NOT NULL, "line_total" REAL NOT NULL, '
      '"position" INTEGER NOT NULL DEFAULT 0);',
  'CREATE INDEX IF NOT EXISTS sale_items_sale_id_idx ON sale_items (sale_id);',
];

/// Schema exactly as drift created it at schemaVersion 3 (fresh install).
const _v3Schema = [
  'CREATE TABLE "customers" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
      '"name" TEXT NOT NULL, "phone" TEXT NOT NULL, '
      '"country_code" TEXT NOT NULL DEFAULT \'+91\', '
      '"type" TEXT NOT NULL DEFAULT \'individual\', "business_name" TEXT NULL, '
      '"gstin" TEXT NULL, "pan" TEXT NULL, "email" TEXT NULL, '
      '"billing_address1" TEXT NULL, "billing_address2" TEXT NULL, '
      '"billing_city" TEXT NULL, "billing_state" TEXT NULL, "billing_pincode" TEXT NULL, '
      '"shipping_same_as_billing" INTEGER NOT NULL DEFAULT 1, '
      '"shipping_address1" TEXT NULL, "shipping_address2" TEXT NULL, '
      '"shipping_city" TEXT NULL, "shipping_state" TEXT NULL, "shipping_pincode" TEXT NULL, '
      '"notes" TEXT NULL, "opening_balance" REAL NOT NULL DEFAULT 0.0, '
      '"is_archived" INTEGER NOT NULL DEFAULT 0, "created_at" INTEGER NOT NULL, '
      '"updated_at" INTEGER NOT NULL)',
  'CREATE TABLE "sales" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
      '"product_name" TEXT NOT NULL, "buying_price" REAL NOT NULL, '
      '"selling_price" REAL NOT NULL, "discounted_price" REAL NOT NULL, '
      '"discount" REAL NOT NULL, "payment_type" TEXT NOT NULL, "status" TEXT NOT NULL, '
      '"customer_name" TEXT NULL, "customer_phone" TEXT NULL, "country_code" TEXT NULL, '
      '"notes" TEXT NULL, "timestamp" INTEGER NOT NULL, '
      '"is_closed" INTEGER NOT NULL DEFAULT 0, "activities" TEXT NULL, "images" TEXT NULL, '
      '"customer_id" INTEGER NULL REFERENCES customers (id) ON DELETE SET NULL, '
      '"invoice_number" TEXT NULL)',
  'CREATE TABLE "settings" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
      '"shop_owner_name" TEXT NULL, "business_name" TEXT NULL, "shop_phone" TEXT NULL, '
      '"shop_email" TEXT NULL, "shop_address" TEXT NULL, "shop_state" TEXT NULL, '
      '"shop_gstin" TEXT NULL, "upi_id" TEXT NULL, '
      '"invoice_prefix" TEXT NOT NULL DEFAULT \'INV-\', '
      '"next_invoice_number" INTEGER NOT NULL DEFAULT 1)',
  'CREATE TABLE "products" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
      '"name" TEXT NOT NULL, "type" TEXT NOT NULL, '
      '"cost_price" REAL NOT NULL DEFAULT 0.0, "selling_price" REAL NOT NULL DEFAULT 0.0, '
      '"unit" TEXT NULL, "stock_qty" REAL NOT NULL DEFAULT 0.0, '
      '"low_stock_threshold" REAL NULL, "out_of_stock_rule" TEXT NULL, "reserve" REAL NULL, '
      '"is_archived" INTEGER NOT NULL DEFAULT 0, "created_at" INTEGER NOT NULL, '
      '"updated_at" INTEGER NOT NULL, "tax_rate" REAL NOT NULL DEFAULT 0.0, '
      '"hsn_code" TEXT NULL, "barcode" TEXT NULL)',
  'CREATE TABLE "sale_items" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
      '"sale_id" INTEGER NOT NULL REFERENCES sales (id) ON DELETE CASCADE, '
      '"product_id" INTEGER NULL REFERENCES products (id) ON DELETE SET NULL, '
      '"name" TEXT NOT NULL, "item_type" TEXT NOT NULL, '
      '"quantity" REAL NOT NULL DEFAULT 1.0, "unit_cost" REAL NOT NULL, '
      '"unit_price" REAL NOT NULL, "discount_percent" REAL NOT NULL DEFAULT 0.0, '
      '"line_cost" REAL NOT NULL, "line_total" REAL NOT NULL, '
      '"position" INTEGER NOT NULL DEFAULT 0, "tax_rate" REAL NOT NULL DEFAULT 0.0, '
      '"hsn_code" TEXT NULL)',
  'CREATE TABLE "payments" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
      '"customer_id" INTEGER NULL REFERENCES customers (id) ON DELETE SET NULL, '
      '"sale_id" INTEGER NULL REFERENCES sales (id) ON DELETE CASCADE, '
      '"amount" REAL NOT NULL, "method" TEXT NOT NULL, "note" TEXT NULL, '
      '"timestamp" INTEGER NOT NULL)',
  'CREATE TABLE "purchases" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
      '"supplier_name" TEXT NULL, "supplier_phone" TEXT NULL, "bill_number" TEXT NULL, '
      '"notes" TEXT NULL, "payment_type" TEXT NOT NULL DEFAULT \'cash\', '
      '"total" REAL NOT NULL, "timestamp" INTEGER NOT NULL)',
  'CREATE TABLE "purchase_items" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
      '"purchase_id" INTEGER NOT NULL REFERENCES purchases (id) ON DELETE CASCADE, '
      '"product_id" INTEGER NULL REFERENCES products (id) ON DELETE SET NULL, '
      '"name" TEXT NOT NULL, "quantity" REAL NOT NULL, "unit_cost" REAL NOT NULL, '
      '"line_total" REAL NOT NULL, "position" INTEGER NOT NULL DEFAULT 0)',
  'CREATE TABLE "expenses" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
      '"category" TEXT NOT NULL, "amount" REAL NOT NULL, "note" TEXT NULL, '
      '"payment_type" TEXT NOT NULL DEFAULT \'cash\', "timestamp" INTEGER NOT NULL)',
  'CREATE INDEX sales_customer_id_idx ON sales (customer_id)',
  'CREATE INDEX sales_invoice_number_idx ON sales (invoice_number)',
  'CREATE INDEX products_barcode_idx ON products (barcode)',
  'CREATE INDEX sale_items_sale_id_idx ON sale_items (sale_id)',
  'CREATE UNIQUE INDEX customers_phone_idx ON customers (country_code, phone)',
  'CREATE INDEX payments_sale_id_idx ON payments (sale_id)',
  'CREATE INDEX payments_customer_id_idx ON payments (customer_id)',
  'CREATE INDEX purchase_items_purchase_id_idx ON purchase_items (purchase_id)',
];

/// The v3 table and index names (everything a v3 install had).
const _v3Tables = [
  'customers', 'sales', 'settings', 'products', 'sale_items',
  'payments', 'purchases', 'purchase_items', 'expenses',
];

Future<List<Map<String, Object?>>> _dump(AppDatabase db, String table) async =>
    (await db.customSelect('SELECT * FROM $table ORDER BY id').get())
        .map((r) => r.data)
        .toList();

Future<Map<String, String>> _schema(AppDatabase db) async => {
      for (final r in await db
          .customSelect("SELECT name, sql FROM sqlite_master "
              "WHERE sql IS NOT NULL AND name != 'sqlite_sequence'")
          .get())
        r.read<String>('name'): r.read<String>('sql'),
    };

void main() {
  test('migrating a v1 database keeps every sale and adds one manual item each', () async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final ts = DateTime(2026, 1, 5, 12).millisecondsSinceEpoch;
    final executor = NativeDatabase.memory(setup: (raw) {
      // Only set up once: a v1 file as the old app left it.
      if (raw.userVersion != 0) return;
      for (final sql in _v1Schema) {
        raw.execute(sql);
      }
      raw.execute(
        'INSERT INTO sales (product_name, buying_price, selling_price, discounted_price, '
        'discount, payment_type, status, customer_name, customer_phone, timestamp, '
        'is_closed, notes, images) VALUES '
        "('Cotton saree', 900, 1250, 1125, 10, 'cash', 'pay later', 'Asha', '98765', $ts, 0, 'n1', '[\"a.jpg\"]'),"
        "('Rice 5 kg', 280, 320, 320, 0, 'online', 'paid', NULL, NULL, ${ts + 1000}, 1, NULL, NULL)",
      );
      raw.execute("INSERT INTO settings (shop_owner_name) VALUES ('Owner')");
      raw.userVersion = 1;
    });

    final db = AppDatabase.forTesting(executor);
    addTearDown(db.close);

    final repo = SalesRepositoryImpl(db);
    final sales = await repo.getAllSales();
    expect(sales, hasLength(2));

    final saree = sales.firstWhere((s) => s.productName == 'Cotton saree');
    expect(saree.buyingPrice, 900);
    expect(saree.sellingPrice, 1250);
    expect(saree.discountedPrice, 1125);
    expect(saree.discount, 10);
    expect(saree.status, 'pay later');
    expect(saree.customerName, 'Asha');
    expect(saree.notes, 'n1');
    expect(saree.images, ['a.jpg']);
    final item = saree.items.single;
    expect(item.itemType, SaleItemType.manual);
    expect(item.name, 'Cotton saree');
    expect(item.quantity, 1);
    expect(item.unitCost, 900);
    expect(item.unitPrice, 1250);
    expect(item.discountPercent, 0);
    expect(item.lineCost, 900);
    expect(item.lineTotal, 1250);
    expect(item.productId, isNull);

    final rice = sales.firstWhere((s) => s.productName == 'Rice 5 kg');
    expect(rice.isClosed, isTrue);
    expect(rice.items.single.lineTotal, 320);

    // Stored line columns match too.
    final rows = await db.select(db.saleItems).get();
    expect(rows, hasLength(2));
    expect(rows.every((r) => r.position == 0 && r.itemType == 'manual'), isTrue);
    expect(rows.map((r) => r.lineCost).toSet(), {900.0, 280.0});

    expect((await db.getSettings())?.shopOwnerName, 'Owner');
    expect(await db.select(db.products).get(), isEmpty);

    // Foreign keys are on: deleting a sale cascades to its items.
    final fk = await db.customSelect('PRAGMA foreign_keys').getSingle();
    expect(fk.data.values.first, 1);
    await db.deleteSale(saree.id!);
    expect(await db.select(db.saleItems).get(), hasLength(1));
  });

  test('migrating a v2 database derives customers and invoice numbers', () async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final ts = DateTime(2026, 1, 5, 12).millisecondsSinceEpoch;
    final executor = NativeDatabase.memory(setup: (raw) {
      if (raw.userVersion != 0) return;
      for (final sql in [..._v1Schema, ..._v2Additions]) {
        raw.execute(sql);
      }
      raw.execute(
        "INSERT INTO products (name, type, cost_price, selling_price, stock_qty, created_at, updated_at) "
        "VALUES ('Soap', 'stock', 20, 30, 7, $ts, $ts)",
      );
      raw.execute(
        'INSERT INTO sales (id, product_name, buying_price, selling_price, discounted_price, '
        'discount, payment_type, status, customer_name, customer_phone, country_code, '
        'timestamp, is_closed) VALUES '
        "(1, 'Saree', 900, 1250, 1125, 10, 'cash', 'pay later', 'Asha', '98765 43210', '+91', $ts, 0),"
        "(2, 'Soap', 20, 30, 30, 0, 'cash', 'paid', 'Asha N', '+919876543210', NULL, ${ts + 1000}, 0),"
        "(3, 'Tea', 5, 10, 10, 0, 'cash', 'paid', NULL, NULL, NULL, ${ts + 2000}, 0),"
        "(4, 'Rice', 300, 500, 500, 0, 'online', 'pay later', '', '09123456789', '91', ${ts - 5000}, 0),"
        "(5, 'Pen', 5, 10, 10, 0, 'cash', 'paid', 'Walk-in', '', '+91', ${ts + 3000}, 0),"
        "(6, 'Book', 50, 80, 80, 0, 'cash', 'paid', '  ', '9876543210', '+91', ${ts + 4000}, 0)",
      );
      raw.execute(
        'INSERT INTO sale_items (sale_id, product_id, name, item_type, quantity, unit_cost, '
        'unit_price, discount_percent, line_cost, line_total, position) '
        "SELECT id, NULL, product_name, 'manual', 1, buying_price, selling_price, 0, "
        'buying_price, selling_price, 0 FROM sales',
      );
      raw.execute("INSERT INTO settings (shop_owner_name, business_name) VALUES ('Owner', 'Shop')");
      raw.userVersion = 2;
    });

    final db = AppDatabase.forTesting(executor);
    addTearDown(db.close);

    final sales = await SalesRepositoryImpl(db).getAllSales();
    expect(sales, hasLength(6));
    SaleEntity byId(int id) => sales.firstWhere((s) => s.id == id);

    // Invoice numbers in timestamp order.
    expect(byId(4).invoiceNumber, 'INV-0001');
    expect(byId(1).invoiceNumber, 'INV-0002');
    expect(byId(2).invoiceNumber, 'INV-0003');
    expect(byId(3).invoiceNumber, 'INV-0004');
    expect(byId(5).invoiceNumber, 'INV-0005');
    expect(byId(6).invoiceNumber, 'INV-0006');
    final settings = (await db.getSettings())!;
    expect(settings.nextInvoiceNumber, 7);
    expect(settings.invoicePrefix, 'INV-');
    expect(settings.shopOwnerName, 'Owner');

    // One customer per normalised phone; most recent non-empty name.
    final customers = await CustomerRepositoryImpl(db).getCustomers();
    expect(customers, hasLength(2));
    final ravi = customers.first; // first sale was theirs
    final asha = customers.last;
    expect(ravi.customer.phone, '9123456789');
    expect(ravi.customer.name, '9123456789'); // no name: the phone
    expect(ravi.customer.createdAt.millisecondsSinceEpoch, ts - 5000);
    expect(asha.customer.phone, '9876543210');
    expect(asha.customer.countryCode, '+91');
    expect(asha.customer.name, 'Asha N');
    expect(asha.customer.createdAt.millisecondsSinceEpoch, ts);
    expect(byId(1).customerId, asha.id);
    expect(byId(2).customerId, asha.id);
    expect(byId(6).customerId, asha.id);
    expect(byId(4).customerId, ravi.id);
    expect(byId(3).customerId, isNull);
    expect(byId(5).customerId, isNull);
    // Snapshots untouched.
    expect(byId(1).customerPhone, '98765 43210');
    expect(byId(2).customerName, 'Asha N');

    // Pay-later sales stay fully due, without payments.
    expect(await db.select(db.payments).get(), isEmpty);
    expect(byId(1).status, 'pay later');
    expect(byId(1).amountDue, 1125);
    expect(asha.totalDue, 1125);
    expect(asha.salesCount, 3);
    expect(asha.dueSalesCount, 1);
    expect(ravi.totalDue, 500);

    // New columns get their defaults; items and products survive.
    final soap = (await db.select(db.products).get()).single;
    expect(soap.stockQty, 7);
    expect(soap.taxRate, 0);
    expect(soap.barcode, isNull);
    expect(byId(1).items.single.lineTotal, 1250);
    expect(byId(1).items.single.taxRate, 0);

    // The next sale continues the numbering.
    final id = await SalesRepositoryImpl(db).addSale(byId(3).copyWith(id: null, invoiceNumber: null));
    expect((await SalesRepositoryImpl(db).getSale(id))!.invoiceNumber, 'INV-0007');
  });

  test('migrating a v3 database keeps every row and adds an empty chats table', () async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final ts = DateTime(2026, 4, 2, 9).millisecondsSinceEpoch;
    final executor = NativeDatabase.memory(setup: (raw) {
      if (raw.userVersion != 0) return;
      for (final sql in _v3Schema) {
        raw.execute(sql);
      }
      raw.execute(
        "INSERT INTO customers (id, name, phone, country_code, type, business_name, gstin, "
        "opening_balance, created_at, updated_at) VALUES "
        "(1, 'আশা', '9876543210', '+91', 'business', 'Asha Stores', '19ABCDE1234F1Z5', 150.5, $ts, $ts),"
        "(2, 'रवि', '9123456789', '+91', 'individual', NULL, NULL, 0, $ts, ${ts + 1})",
      );
      raw.execute(
        "INSERT INTO products (id, name, type, cost_price, selling_price, unit, stock_qty, "
        "created_at, updated_at, tax_rate, hsn_code, barcode) VALUES "
        "(1, 'Soap', 'stock', 20, 30, 'pcs', 7, $ts, $ts, 18, '3401', '890123')",
      );
      raw.execute(
        'INSERT INTO sales (id, product_name, buying_price, selling_price, discounted_price, '
        'discount, payment_type, status, customer_name, customer_phone, country_code, '
        'timestamp, is_closed, customer_id, invoice_number) VALUES '
        "(1, 'Soap', 40, 60, 60, 0, 'cash', 'pay later', 'আশা', '9876543210', '+91', $ts, 0, 1, 'INV-0001'),"
        "(2, 'Tea ₹10', 5, 10, 10, 0, 'online', 'paid', NULL, NULL, NULL, ${ts + 1000}, 1, NULL, 'INV-0002')",
      );
      raw.execute(
        'INSERT INTO sale_items (sale_id, product_id, name, item_type, quantity, unit_cost, '
        'unit_price, discount_percent, line_cost, line_total, position, tax_rate, hsn_code) VALUES '
        "(1, 1, 'Soap', 'stock', 2, 20, 30, 0, 40, 60, 0, 18, '3401'),"
        "(2, NULL, 'Tea ₹10', 'manual', 1, 5, 10, 0, 5, 10, 0, 0, NULL)",
      );
      raw.execute(
        "INSERT INTO payments (customer_id, sale_id, amount, method, note, timestamp) VALUES "
        "(1, 1, 20, 'cash', 'part', ${ts + 2000})",
      );
      raw.execute(
        "INSERT INTO purchases (id, supplier_name, total, timestamp) VALUES (1, 'Wholesaler', 200, $ts)",
      );
      raw.execute(
        "INSERT INTO purchase_items (purchase_id, product_id, name, quantity, unit_cost, line_total) "
        "VALUES (1, 1, 'Soap', 10, 20, 200)",
      );
      raw.execute(
        "INSERT INTO expenses (category, amount, note, timestamp) VALUES ('rent', 5000, 'April', $ts)",
      );
      raw.execute(
        "INSERT INTO settings (id, shop_owner_name, business_name, upi_id, invoice_prefix, "
        "next_invoice_number) VALUES (1, 'Owner', 'Shop', 'shop@upi', 'INV-', 3)",
      );
      raw.userVersion = 3;
    });

    final db = AppDatabase.forTesting(executor);
    addTearDown(db.close);

    // Opening runs the migration.
    expect(await db.customSelect('PRAGMA user_version').getSingle().then((r) => r.data.values.first), 4);

    final counts = {
      for (final t in _v3Tables)
        t: (await db.customSelect('SELECT COUNT(*) AS c FROM $t').getSingle()).read<int>('c'),
    };
    expect(counts, {
      'customers': 2,
      'sales': 2,
      'settings': 1,
      'products': 1,
      'sale_items': 2,
      'payments': 1,
      'purchases': 1,
      'purchase_items': 1,
      'expenses': 1,
    });

    // Rows are byte-for-byte what was there.
    final customers = await _dump(db, 'customers');
    expect(customers.first['name'], 'আশা');
    expect(customers.first['opening_balance'], 150.5);
    expect(customers.last['name'], 'रवि');
    final sales = await _dump(db, 'sales');
    expect(sales.map((s) => s['invoice_number']), ['INV-0001', 'INV-0002']);
    expect(sales.last['product_name'], 'Tea ₹10');
    expect(sales.first['customer_id'], 1);
    final settings = (await _dump(db, 'settings')).single;
    expect(settings['next_invoice_number'], 3);
    expect(settings['upi_id'], 'shop@upi');
    expect((await _dump(db, 'products')).single['barcode'], '890123');
    expect((await _dump(db, 'payments')).single['note'], 'part');
    expect((await _dump(db, 'expenses')).single['amount'], 5000.0);

    // v3 tables and indexes are unchanged (SQLite keeps the SQL verbatim).
    final schema = await _schema(db);
    expect(schema.values, containsAll(_v3Schema));
    expect(schema, hasLength(_v3Schema.length + 2));

    // The new table exists, is empty, and matches a fresh install.
    expect(await db.select(db.assistantChats).get(), isEmpty);
    final fresh = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(fresh.close);
    final freshSchema = await _schema(fresh);
    expect(schema['assistant_chats'], freshSchema['assistant_chats']);
    expect(schema['assistant_chats_updated_at_idx'], freshSchema['assistant_chats_updated_at_idx']);
    expect(schema.keys.toSet(), freshSchema.keys.toSet());

    // Existing features keep working on the migrated file.
    final all = await SalesRepositoryImpl(db).getAllSales();
    expect(all.firstWhere((s) => s.id == 1).amountDue, 40);
    final id = await SalesRepositoryImpl(db).addSale(all.last.copyWith(id: null, invoiceNumber: null));
    expect((await SalesRepositoryImpl(db).getSale(id))!.invoiceNumber, 'INV-0003');
  });

  test('the v4 step runs again safely when the chats table already exists', () async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    // An older build reopened a v4 database: it is marked v3 again but
    // keeps the chats table, its index and the saved chats.
    final executor = NativeDatabase.memory(setup: (raw) {
      if (raw.userVersion != 0) return;
      for (final sql in _v3Schema) {
        raw.execute(sql);
      }
      raw.execute(
        'CREATE TABLE IF NOT EXISTS "assistant_chats" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
        '"title" TEXT NOT NULL, "preview" TEXT NOT NULL, "created_at" INTEGER NOT NULL, '
        '"updated_at" INTEGER NOT NULL, "entries_json" TEXT NOT NULL, "history_json" TEXT NOT NULL)',
      );
      raw.execute('CREATE INDEX assistant_chats_updated_at_idx ON assistant_chats (updated_at)');
      raw.execute(
        "INSERT INTO assistant_chats (title, preview, created_at, updated_at, entries_json, history_json) "
        "VALUES ('Kept', 'still here', 1, 2, '[]', '[]')",
      );
      raw.userVersion = 3;
    });

    final db = AppDatabase.forTesting(executor);
    addTearDown(db.close);
    expect(await db.customSelect('PRAGMA user_version').getSingle().then((r) => r.data.values.first), 4);
    final chats = await db.select(db.assistantChats).get();
    expect(chats.single.title, 'Kept');
  });

  test('a fresh database is created at v4 with all tables', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    expect(db.schemaVersion, 4);
    expect(await db.select(db.products).get(), isEmpty);
    expect(await db.select(db.saleItems).get(), isEmpty);
    expect(await db.select(db.customers).get(), isEmpty);
    expect(await db.select(db.payments).get(), isEmpty);
    expect(await db.select(db.purchases).get(), isEmpty);
    expect(await db.select(db.purchaseItems).get(), isEmpty);
    expect(await db.select(db.expenses).get(), isEmpty);
    expect(await db.select(db.assistantChats).get(), isEmpty);
  });
}
