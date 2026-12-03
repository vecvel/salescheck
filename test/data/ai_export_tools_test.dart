import 'dart:async';
import 'dart:convert';
import 'dart:io' show ZLibDecoder;
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:salescheck_ai/salescheck_ai.dart';
import 'package:vecvel_daily_sales/data/ai/export/csv_export.dart';
import 'package:vecvel_daily_sales/data/ai/export/export_sink.dart';
import 'package:vecvel_daily_sales/data/ai/export/export_table.dart';
import 'package:vecvel_daily_sales/data/ai/export/pdf_export.dart';
import 'package:vecvel_daily_sales/data/ai/tools/common.dart';
import 'package:vecvel_daily_sales/data/ai/tools/export_tools.dart';
import 'package:vecvel_daily_sales/data/ai/tools/shop_tool_labels.dart';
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
import 'package:vecvel_daily_sales/domain/entities/payment.dart';
import 'package:vecvel_daily_sales/domain/entities/product_entity.dart';
import 'package:vecvel_daily_sales/domain/entities/purchase.dart';
import 'package:vecvel_daily_sales/domain/entities/sale_entity.dart';
import 'package:vecvel_daily_sales/domain/entities/shop_profile.dart';
import 'package:vecvel_daily_sales/domain/entities/stock_settings.dart';

import 'test_helpers.dart';

/// Thursday 5 November 2026, midday.
final DateTime clock = DateTime(2026, 11, 5, 12);

String rupees(double v) => '₹${v.toStringAsFixed(2)}';

const _allowedSchemaKeys = {
  'type',
  'properties',
  'required',
  'description',
  'enum',
  'items',
};

void _checkSchema(Object? node, String path) {
  if (node is! Map) return;
  for (final key in node.keys) {
    expect(_allowedSchemaKeys, contains(key), reason: '$path.$key');
  }
  final props = node['properties'];
  if (props is Map) {
    props.forEach((k, v) => _checkSchema(v, '$path.$k'));
  }
  _checkSchema(node['items'], '$path[]');
}

class SavedFile {
  final String name;
  final String mimeType;
  final Uint8List bytes;
  SavedFile(this.name, this.mimeType, this.bytes);

  /// The CSV text after the BOM.
  String get text {
    expect(bytes.take(3).toList(), utf8Bom, reason: 'UTF-8 BOM');
    return utf8.decode(bytes.sublist(3));
  }
}

/// Keeps exported files in memory.
class MemorySink implements ExportSink {
  final List<SavedFile> files = [];

  @override
  Future<ExportedFile> save({
    required String name,
    required String mimeType,
    required Uint8List bytes,
  }) async {
    files.add(SavedFile(name, mimeType, bytes));
    return ExportedFile(name: name, path: '/exports/$name', mimeType: mimeType);
  }
}

bool isPdf(Uint8List bytes) => ascii.decode(bytes.sublist(0, 4)) == '%PDF';

/// The PDF's streams, inflated, as Latin-1 text: with the built-in
/// Helvetica the printed words show up as is.
String pdfText(Uint8List bytes) {
  final raw = latin1.decode(bytes);
  final out = StringBuffer();
  final start = RegExp(r'stream\r?\n');
  var at = 0;
  while (true) {
    final m = start.allMatches(raw, at).firstOrNull;
    if (m == null) break;
    final end = raw.indexOf('endstream', m.end);
    if (end < 0) break;
    final data = bytes.sublist(m.end, end);
    try {
      out.write(latin1.decode(ZLibDecoder().convert(data)));
    } catch (_) {
      out.write(latin1.decode(data));
    }
    at = end;
  }
  return out.toString();
}

Future<pw.Font> figtreeFont() async =>
    pw.Font.ttf(await rootBundle.load('assets/fonts/Figtree-Regular.ttf'));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late ProductRepositoryImpl products;
  late SalesRepositoryImpl sales;
  late CustomerRepositoryImpl customers;
  late PurchaseRepositoryImpl purchases;
  late ExpenseRepositoryImpl expenses;
  late ShopProfileRepositoryImpl shop;
  late MemorySink sink;
  const settings = StockSettings();

  ShopToolContext context({
    bool withExports = true,
    bool withPurchases = true,
    bool withExpenses = true,
    ShopToolLabels labels = const ShopToolLabels(),
  }) => ShopToolContext(
    sales: sales,
    customers: customers,
    products: products,
    payments: PaymentRepositoryImpl(db),
    stockSettings: () => settings,
    formatMoney: rupees,
    labels: labels,
    now: () => clock,
    purchases: withPurchases ? purchases : null,
    expenses: withExpenses ? expenses : null,
    shopProfile: shop,
    exports: withExports ? sink : null,
  );

  /// Helvetica by default so the tests don't depend on asset loading, and
  /// never a font download.
  AiTool tool([
    ShopToolContext? ctx,
    PdfThemeLoader? theme,
    PdfFallbackLoader? fallback,
  ]) => exportTools(
    ctx ?? context(),
    pdfTheme: theme ?? () async => null,
    pdfFallback: fallback ?? noPdfFallback,
  ).single;

  Future<Map<String, Object?>> run(
    Map<String, Object?> args, {
    AiTool? using,
  }) async => (await (using ?? tool()).run(args)) as Map<String, Object?>;

  Matcher toolError(String part) => throwsA(
    isA<AiToolError>().having((e) => e.message, 'message', contains(part)),
  );

  setUp(() {
    db = memoryDb();
    products = ProductRepositoryImpl(db);
    sales = SalesRepositoryImpl(db, stockSettings: () => settings);
    customers = CustomerRepositoryImpl(db);
    purchases = PurchaseRepositoryImpl(db);
    expenses = ExpenseRepositoryImpl(db);
    shop = ShopProfileRepositoryImpl(db);
    sink = MemorySink();
    clearIndicFontCache();
  });
  tearDown(() => db.close());

  Future<void> manyExpenses(int n) async {
    for (var i = 0; i < n; i++) {
      await expenses.addExpense(
        Expense(
          category: 'other',
          amount: 10,
          timestamp: DateTime(2026, 10, 1 + i % 28, 9),
        ),
      );
    }
  }

  Future<ProductEntity> stocked(
    String name,
    double cost,
    double price, {
    ProductType type = ProductType.stock,
    String? unit = 'pcs',
  }) async {
    final id = await products.addProduct(
      product(name, cost: cost, price: price, qty: 20, type: type, unit: unit),
    );
    return (await products.getProduct(id))!;
  }

  Future<int> saleAt(
    DateTime at,
    List<SaleItemEntity> items, {
    String status = SaleStatus.paid,
    String method = 'cash',
    int? customerId,
    double discount = 0,
    InitialPayment? paidNow,
  }) {
    final s = saleOf(items, discount: discount, at: at, status: status);
    return sales.addSale(
      s.copyWith(customerId: customerId, paymentType: method),
      initialPayment: paidNow,
    );
  }

  Future<int> person(String name, String phone, {double opening = 0}) =>
      customers.addCustomer(
        Customer(
          name: name,
          phone: phone,
          openingBalance: opening,
          createdAt: t0,
          updatedAt: t0,
        ),
      );

  test('export_data is a read tool with a portable schema', () {
    final t = tool();
    expect(t.name, 'export_data');
    expect(t.kind, AiToolKind.read);
    expect(t.spec.parameters['type'], 'object');
    expect(t.spec.parameters['required'], ['what', 'format']);
    expect(t.spec.description, contains('sheet'));
    expect(t.spec.description, contains('Excel'));
    expect(t.spec.description, contains('ask'));
    _checkSchema(t.spec.parameters, 'export_data');
  });

  group('with shop data', () {
    late ProductEntity kurta;
    late ProductEntity scarf;
    late int asha;

    setUp(() async {
      await shop.save(const ShopProfile(businessName: 'Asha Boutique'));
      kurta = await stocked('Kurta set', 400, 650);
      scarf = await stocked('Scarf', 50, 120);
      await stocked('Stitching', 0, 200, type: ProductType.service, unit: null);
      asha = await person('Asha', '9876543210');
      await person('Bina', '9123456780', opening: 500);
      // INV-0001: Monday 5 Oct, walk-in, 10 % off, paid cash.
      await saleAt(DateTime(2026, 10, 5, 10), [
        SaleItemEntity.fromProduct(kurta, quantity: 2),
        SaleItemEntity.fromProduct(scarf, quantity: 1),
      ], discount: 10);
      // INV-0002: Asha, pay later online, 100 paid now.
      await saleAt(
        DateTime(2026, 10, 7, 15),
        [SaleItemEntity.fromProduct(scarf, quantity: 2)],
        status: SaleStatus.payLater,
        method: 'online',
        customerId: asha,
        paidNow: const InitialPayment(amount: 100, method: 'online'),
      );
      // INV-0003: Asha, paid online.
      await saleAt(
        DateTime(2026, 10, 20, 11),
        [SaleItemEntity.fromProduct(kurta, quantity: 1)],
        method: 'online',
        customerId: asha,
      );
      // Outside October.
      await saleAt(DateTime(2026, 9, 30, 23), [
        SaleItemEntity.fromProduct(scarf, quantity: 1),
      ]);
      await saleAt(DateTime(2026, 11, 2, 9), [
        SaleItemEntity.fromProduct(kurta, quantity: 1),
      ]);
    });

    const october = {'start_date': '2026-10-01', 'end_date': '2026-10-31'};

    test('sales sheet: exact CSV, oldest first', () async {
      final r = await run({...october, 'what': 'sales', 'format': 'csv'});
      expect(r, {
        'file': 'Sales 2026-10-01 to 2026-10-31.csv',
        'rows': 3,
        'format': 'csv',
        'what': 'sales',
        'start_date': '2026-10-01',
        'end_date': '2026-10-31',
      });
      final f = sink.files.single;
      expect(f.name, 'Sales 2026-10-01 to 2026-10-31.csv');
      expect(f.mimeType, 'text/csv');
      expect(
        f.text,
        'Date,Invoice,Customer,Items,Status,Method,Total,Profit,Paid,Due\r\n'
        '2026-10-05 10:00,INV-0001,Walk-in customer,Kurta set x 2; Scarf x 1,'
        'Paid,Cash,1278.00,428.00,1278.00,0.00\r\n'
        '2026-10-07 15:00,INV-0002,Asha,Scarf x 2,Pay later,Online,'
        '240.00,140.00,100.00,140.00\r\n'
        '2026-10-20 11:00,INV-0003,Asha,Kurta set x 1,Paid,Online,'
        '650.00,250.00,650.00,0.00\r\n',
      );
    });

    test('"sheet" and "excel" mean CSV', () async {
      final r = await run({...october, 'what': 'sales', 'format': 'Excel'});
      expect(r['format'], 'csv');
      final s = await run({...october, 'what': 'sales', 'format': 'sheet'});
      expect(s['format'], 'csv');
      expect(sink.files.map((f) => f.mimeType), ['text/csv', 'text/csv']);
    });

    test('sales PDF', () async {
      final r = await run({...october, 'what': 'sales', 'format': 'pdf'});
      expect(r['file'], 'Sales 2026-10-01 to 2026-10-31.pdf');
      expect(r['rows'], 3);
      expect(r['format'], 'pdf');
      final f = sink.files.single;
      expect(f.mimeType, 'application/pdf');
      expect(isPdf(f.bytes), isTrue);
    });

    test('PDF with the bundled Figtree font (₹ sign)', () async {
      expect(await loadFigtreeTheme(), isNotNull);
      final t = exportTools(context()).single; // default loader
      final r = await run({
        ...october,
        'what': 'sales',
        'format': 'pdf',
      }, using: t);
      expect(r['rows'], 3);
      expect(isPdf(sink.files.single.bytes), isTrue);
    });

    test('products sheet: every product, no dates needed', () async {
      final r = await run({'what': 'products', 'format': 'csv'});
      expect(r, {
        'file': 'Products 2026-11-05.csv',
        'rows': 3,
        'format': 'csv',
        'what': 'products',
      });
      // Stock after the sales: Kurta 20 − 2 − 1 − 1, Scarf 20 − 1 − 2 − 1.
      expect(
        sink.files.single.text,
        'Product,Type,Unit,Cost price,Selling price,Stock,GST %,HSN/SAC,'
        'Barcode\r\n'
        'Kurta set,Stock,pcs,400.00,650.00,16,0,,\r\n'
        'Scarf,Stock,pcs,50.00,120.00,16,0,,\r\n'
        'Stitching,Service,,0.00,200.00,,0,,\r\n',
      );
    });

    test('products PDF ignores dates it does not need', () async {
      final r = await run({
        'what': 'products',
        'format': 'pdf',
        'start_date': '2026-10-01',
        'end_date': '2026-10-31',
      });
      expect(r['file'], 'Products 2026-11-05.pdf');
      expect(isPdf(sink.files.single.bytes), isTrue);
    });

    test('customer dues sheet: largest due first', () async {
      final r = await run({'what': 'customer_dues', 'format': 'csv'});
      expect(r['file'], 'Customer dues 2026-11-05.csv');
      expect(r['rows'], 2);
      expect(
        sink.files.single.text,
        'Customer,Phone,Due,Unpaid sales,Last sale\r\n'
        "Bina,'+91 9123456780,500.00,0,\r\n"
        "Asha,'+91 9876543210,140.00,1,2026-10-20\r\n",
      );
    });

    test('customer dues PDF', () async {
      final r = await run({'what': 'customer_dues', 'format': 'pdf'});
      expect(r['rows'], 2);
      expect(isPdf(sink.files.single.bytes), isTrue);
    });

    test('purchases sheet', () async {
      await purchases.addPurchase(
        Purchase(
          supplierName: 'Mehta Traders',
          billNumber: 'B-12',
          paymentType: 'credit',
          timestamp: DateTime(2026, 10, 10, 12),
          items: [
            PurchaseItem(
              productId: kurta.id,
              name: 'Kurta set',
              quantity: 5,
              unitCost: 380,
            ),
            const PurchaseItem(name: 'Hangers', quantity: 12, unitCost: 2.5),
          ],
        ),
      );
      await purchases.addPurchase(
        Purchase(
          supplierName: 'Old bill',
          total: 99,
          timestamp: DateTime(2026, 9, 1),
        ),
      );
      await purchases.addPurchase(
        Purchase(total: 300, timestamp: DateTime(2026, 10, 2, 9)),
      );
      final r = await run({...october, 'what': 'purchases', 'format': 'csv'});
      expect(r['file'], 'Purchases 2026-10-01 to 2026-10-31.csv');
      expect(r['rows'], 2);
      expect(
        sink.files.single.text,
        'Date,Supplier,Bill no.,Items,Method,Total\r\n'
        '2026-10-02,,,,Cash,300.00\r\n'
        '2026-10-10,Mehta Traders,B-12,Kurta set x 5; Hangers x 12,Credit,'
        '1930.00\r\n',
      );
      final pdf = await run({...october, 'what': 'purchases', 'format': 'pdf'});
      expect(pdf['file'], 'Purchases 2026-10-01 to 2026-10-31.pdf');
      expect(isPdf(sink.files.last.bytes), isTrue);
    });

    test('expenses sheet', () async {
      await expenses.addExpense(
        Expense(
          category: 'rent',
          amount: 5000,
          note: 'October rent',
          paymentType: 'online',
          timestamp: DateTime(2026, 10, 1, 9),
        ),
      );
      await expenses.addExpense(
        Expense(
          category: 'transport',
          amount: 250.5,
          timestamp: DateTime(2026, 10, 31, 20),
        ),
      );
      await expenses.addExpense(
        Expense(
          category: 'salary',
          amount: 9000,
          timestamp: DateTime(2026, 11, 1),
        ),
      );
      final r = await run({...october, 'what': 'expenses', 'format': 'csv'});
      expect(r['file'], 'Expenses 2026-10-01 to 2026-10-31.csv');
      expect(r['rows'], 2);
      expect(
        sink.files.single.text,
        'Date,Category,Note,Method,Amount\r\n'
        '2026-10-01,Rent,October rent,Online,5000.00\r\n'
        '2026-10-31,Transport,,Cash,250.50\r\n',
      );
      final pdf = await run({...october, 'what': 'expenses', 'format': 'pdf'});
      expect(isPdf(sink.files.last.bytes), isTrue);
      expect(pdf['rows'], 2);
    });

    test('nothing in the range: no file', () async {
      final r = await run({
        'what': 'sales',
        'format': 'pdf',
        'start_date': '2026-08-01',
        'end_date': '2026-08-31',
      });
      expect(r['rows'], 0);
      expect(r['file'], isNull);
      expect(r['message'], contains('no file'));
      expect(sink.files, isEmpty);
    });

    test('exporting changes no shop data', () async {
      final before = await sales.getAllSales();
      final stock = (await products.getProducts())
          .map((p) => p.stockQty)
          .toList();
      final dues = (await customers.getCustomers()).map((c) => c.totalDue);
      for (final what in ['products', 'sales', 'customer_dues']) {
        await run({...october, 'what': what, 'format': 'csv'});
        await run({...october, 'what': what, 'format': 'pdf'});
      }
      expect(await sales.getAllSales(), before);
      expect(
        (await products.getProducts()).map((p) => p.stockQty).toList(),
        stock,
      );
      expect((await customers.getCustomers()).map((c) => c.totalDue), dues);
      expect(sink.files, hasLength(6));
    });

    test('labels come from ReportToolLabels', () async {
      const labels = ShopToolLabels(
        report: ReportToolLabels(
          salesTitle: 'Bikri',
          date: 'Tarikh',
          walkIn: 'Grahak',
          cash: 'Nakad',
        ),
      );
      final t = tool(context(labels: labels));
      final r = await run({
        'what': 'sales',
        'format': 'csv',
        'start_date': '2026-10-05',
        'end_date': '2026-10-05',
      }, using: t);
      expect(r['file'], 'Bikri 2026-10-05 to 2026-10-05.csv');
      final lines = sink.files.single.text.split('\r\n');
      expect(lines.first, startsWith('Tarikh,'));
      expect(lines[1], contains(',Grahak,'));
      expect(lines[1], contains(',Nakad,'));
    });

    test('PDFs keep English labels; sheets use the translated ones', () async {
      const labels = ShopToolLabels(
        report: ReportToolLabels(
          salesTitle: 'Bikri',
          date: 'Tarikh',
          walkIn: 'Grahak',
          cash: 'Nakad',
          totals: 'Jod',
        ),
      );
      final t = tool(context(labels: labels));
      final args = {
        'what': 'sales',
        'start_date': '2026-10-05',
        'end_date': '2026-10-05',
      };
      final pdf = await run({...args, 'format': 'pdf'}, using: t);
      expect(pdf['file'], 'Sales 2026-10-05 to 2026-10-05.pdf');
      final text = pdfText(sink.files.single.bytes);
      for (final english in ['(Sales)', '(Date)', 'Walk-in', '(Cash)']) {
        expect(text, contains(english));
      }
      for (final translated in ['Bikri', 'Tarikh', 'Grahak', 'Nakad', 'Jod']) {
        expect(text, isNot(contains(translated)));
      }
      final csv = await run({...args, 'format': 'csv'}, using: t);
      expect(csv['file'], 'Bikri 2026-10-05 to 2026-10-05.csv');
      expect(sink.files.last.text, startsWith('Tarikh,'));
    });

    test('names in Devanagari get a fallback font in the PDF', () async {
      final ram = await person('राम कुमार', '9000000002');
      await saleAt(DateTime(2026, 10, 12, 10), [
        SaleItemEntity.fromProduct(scarf, quantity: 1),
      ], customerId: ram);
      final asked = <String>[];
      final fallbackFont = await figtreeFont();
      final t = tool(context(), loadFigtreeTheme, (text) async {
        asked.add(text);
        return [fallbackFont];
      });
      final r = await run({
        ...october,
        'what': 'sales',
        'format': 'pdf',
      }, using: t);
      expect(r['rows'], 4);
      expect(isPdf(sink.files.single.bytes), isTrue);
      expect(asked.single, contains('राम कुमार'));
      expect(asked.single, contains('Walk-in customer'));
    });

    test('no fallback font (offline): the PDF is still made', () async {
      final rahim = await person('রহিম', '9000000003');
      await saleAt(DateTime(2026, 10, 12, 10), [
        SaleItemEntity.fromProduct(scarf, quantity: 1),
      ], customerId: rahim);
      final t = tool(
        context(),
        loadFigtreeTheme,
        (text) => loadIndicFallback(
          text,
          loaders: {'Bengali': () async => throw Exception('offline')},
        ),
      );
      final r = await run({
        ...october,
        'what': 'sales',
        'format': 'pdf',
      }, using: t);
      expect(r['rows'], 4);
      expect(isPdf(sink.files.single.bytes), isTrue);
    });

    test('products sheet keeps HSN codes and barcodes as text', () async {
      await products.updateProduct(
        kurta.copyWith(hsnCode: '0401', barcode: '8901234567890'),
      );
      await products.updateProduct(scarf.copyWith(hsnCode: 'HS-61'));
      await run({'what': 'products', 'format': 'csv'});
      final lines = sink.files.single.text.split('\r\n');
      expect(lines[1], endsWith(',"=""0401""","=""8901234567890"""'));
      expect(lines[2], endsWith(',HS-61,'));
      // The PDF prints them as they are.
      await run({'what': 'products', 'format': 'pdf'});
      final pdf = pdfText(sink.files.last.bytes);
      expect(pdf, contains('(0401)'));
      expect(pdf, contains('(8901234567890)'));
      expect(pdf, isNot(contains('="')));
    });
  });

  group('big PDFs', () {
    const october = {
      'what': 'expenses',
      'start_date': '2026-10-01',
      'end_date': '2026-10-31',
    };

    test(
      'more than $maxPdfRows rows: ask for a shorter period or a sheet',
      () async {
        await manyExpenses(maxPdfRows + 1);
        await expectLater(
          run({...october, 'format': 'pdf'}),
          toolError('Too many rows for a PDF'),
        );
        await expectLater(
          run({...october, 'format': 'pdf'}),
          toolError('sheet (CSV)'),
        );
        final csv = await run({...october, 'format': 'csv'});
        expect(csv['rows'], maxPdfRows + 1);
        expect(sink.files.map((f) => f.mimeType), ['text/csv']);
      },
    );

    test('too many pages turns into the same tool error', () async {
      await manyExpenses(150);
      final t = ExportDataTool(
        context(),
        pdfTheme: () async => null,
        pdfFallback: noPdfFallback,
        pdfMaxPages: 1,
      );
      await expectLater(
        t.run({...october, 'format': 'pdf'}),
        toolError('Too many rows for a PDF'),
      );
      expect(sink.files, isEmpty);
    });
  });

  test(
    'CSV quotes commas, quotes and line breaks, and guards formulas',
    () async {
      final silk = await stocked('Silk, red "A"', 100, 300);
      final odd = await person('=HYPERLINK("x")', '9000000001');
      await saleAt(DateTime(2026, 10, 9, 18, 5), [
        SaleItemEntity.fromProduct(silk, quantity: 1.5),
      ], customerId: odd);
      final r = await run({
        'what': 'sales',
        'format': 'csv',
        'start_date': '2026-10-09',
        'end_date': '2026-10-09',
      });
      expect(r['rows'], 1);
      expect(
        sink.files.single.text,
        'Date,Invoice,Customer,Items,Status,Method,Total,Profit,Paid,Due\r\n'
        '2026-10-09 18:05,INV-0001,"\'=HYPERLINK(""x"")",'
        '"Silk, red ""A"" x 1.5",Paid,Cash,450.00,300.00,450.00,0.00\r\n',
      );
    },
  );

  test('negative profit is a plain negative number', () async {
    final cheap = await stocked('Clearance', 100, 80);
    await saleAt(DateTime(2026, 10, 9), [SaleItemEntity.fromProduct(cheap)]);
    await run({
      'what': 'sales',
      'format': 'csv',
      'start_date': '2026-10-09',
      'end_date': '2026-10-09',
    });
    expect(sink.files.single.text, contains(',80.00,-20.00,80.00,0.00\r\n'));
  });

  group('asks the user', () {
    test('for the format', () {
      expect(
        () => run({'what': 'products'}),
        toolError('Ask the user whether they want a PDF or a sheet'),
      );
    });

    test('for what to export', () {
      expect(
        () => run({'format': 'pdf'}),
        toolError('Ask the user what to export'),
      );
    });

    for (final what in ['sales', 'purchases', 'expenses']) {
      test('for the dates of $what', () {
        expect(
          () => run({'what': what, 'format': 'csv'}),
          toolError('Ask the user which dates the $what file should cover'),
        );
        expect(
          () =>
              run({'what': what, 'format': 'csv', 'start_date': '2026-10-01'}),
          toolError('Ask the user which dates'),
        );
      });
    }

    test('for dates and format together', () {
      expect(
        () => run({'what': 'sales'}),
        throwsA(
          isA<AiToolError>().having(
            (e) => e.message,
            'message',
            allOf(
              startsWith('Ask the user which dates'),
              contains('PDF or a sheet'),
            ),
          ),
        ),
      );
    });

    test('nothing is saved when asking', () async {
      await expectLater(
        () => run({'what': 'sales'}),
        throwsA(isA<AiToolError>()),
      );
      expect(sink.files, isEmpty);
    });
  });

  group('validation', () {
    test('unknown what or format', () {
      expect(
        () => run({'what': 'invoices', 'format': 'pdf'}),
        toolError('what must be one of'),
      );
      expect(
        () => run({'what': 'products', 'format': 'docx'}),
        toolError('format must be pdf or csv'),
      );
    });

    test('bad dates', () {
      expect(
        () => run({
          'what': 'sales',
          'format': 'pdf',
          'start_date': '2026-10-31',
          'end_date': '2026-10-01',
        }),
        toolError('end_date is before start_date'),
      );
      expect(
        () => run({
          'what': 'sales',
          'format': 'pdf',
          'start_date': 'October',
          'end_date': '2026-10-31',
        }),
        toolError('start_date must be a date'),
      );
    });

    test('needs an export sink', () {
      expect(
        () => run({
          'what': 'products',
          'format': 'pdf',
        }, using: tool(context(withExports: false))),
        toolError('Exporting is not available'),
      );
    });

    test('purchases and expenses need their repositories', () {
      expect(
        () => run({
          'what': 'purchases',
          'format': 'pdf',
        }, using: tool(context(withPurchases: false))),
        toolError('Purchases is not available'),
      );
      expect(
        () => run({
          ...{'start_date': '2026-10-01', 'end_date': '2026-10-31'},
          'what': 'expenses',
          'format': 'csv',
        }, using: tool(context(withExpenses: false))),
        toolError('Expenses is not available'),
      );
    });
  });

  group('building blocks', () {
    test('csvField quotes only when needed', () {
      expect(csvField('plain'), 'plain');
      expect(csvField('a,b'), '"a,b"');
      expect(csvField('say "hi"'), '"say ""hi"""');
      expect(csvField('two\nlines'), '"two\nlines"');
      expect(csvField('cr\rhere'), '"cr\rhere"');
      expect(csvField(''), '');
    });

    test('formulaSafe', () {
      expect(formulaSafe('=1+1'), "'=1+1");
      expect(formulaSafe('+91 98'), "'+91 98");
      expect(formulaSafe('-x'), "'-x");
      expect(formulaSafe('@sum'), "'@sum");
      expect(formulaSafe('Asha'), 'Asha');
      expect(formulaSafe(''), '');
    });

    test('buildCsv writes a BOM, CRLF and plain numbers', () {
      final bytes = buildCsv(
        const ExportTable(
          columns: [
            ExportColumn('Name'),
            ExportColumn('Amount', ExportColumnKind.money),
            ExportColumn('Qty', ExportColumnKind.number),
          ],
          rows: [
            ['₹ shop', 1350.5, 2],
            ['Ritu', -0.001, 0.25],
            [null, null, null],
          ],
        ),
      );
      expect(bytes.sublist(0, 3), utf8Bom);
      expect(
        utf8.decode(bytes.sublist(3)),
        'Name,Amount,Qty\r\n₹ shop,1350.50,2\r\nRitu,0.00,0.25\r\n,,\r\n',
      );
    });

    test('safeFileName', () {
      expect(safeFileName('Sales 1/10 to 31/10'), 'Sales 1-10 to 31-10');
      expect(safeFileName(' a:b*c? '), 'a-b-c-');
    });

    test('helveticaSafe writes Rs. for the rupee sign', () {
      expect(helveticaSafe('₹1,350.00'), 'Rs. 1,350.00');
    });

    test('buildReportPdf, with and without the font, empty or long', () async {
      final report = ExportReport(
        title: 'Sales',
        shopName: 'Asha Boutique',
        period: ('Period', '1 Oct 2026 to 31 Oct 2026'),
        generated: ('Generated on', '5 Nov 2026'),
        totalsTitle: 'Totals',
        totals: const [('Revenue', '₹2,168.00')],
        table: ExportTable(
          columns: const [
            ExportColumn('Item'),
            ExportColumn('Total', ExportColumnKind.money),
          ],
          rows: [
            for (var i = 0; i < 200; i++) ['Line $i', i * 10],
          ],
        ),
        noRows: 'Nothing to show.',
        pageOf: (p, n) => 'Page $p of $n',
      );
      final plain = await buildReportPdf(report, money: rupees);
      expect(isPdf(plain), isTrue);
      final withFont = await buildReportPdf(
        report,
        money: rupees,
        theme: await loadFigtreeTheme(),
      );
      expect(isPdf(withFont), isTrue);
      final empty = await buildReportPdf(
        ExportReport(
          title: 'Sales',
          period: ('Period', 'x'),
          generated: ('Generated on', 'y'),
          totalsTitle: 'Totals',
          totals: const [],
          table: const ExportTable(columns: [ExportColumn('Item')], rows: []),
          noRows: 'Nothing to show.',
          pageOf: (p, n) => '$p/$n',
        ),
        money: rupees,
      );
      expect(isPdf(empty), isTrue);
    });

    test('csvCode keeps number-like identifiers as text', () {
      expect(csvCode('0401'), '="0401"');
      expect(csvCode('8901234567890'), '="8901234567890"');
      expect(csvCode('1-2'), '="1-2"');
      expect(csvCode('B-12'), 'B-12');
      expect(csvCode('=1+1'), "'=1+1");
      expect(csvCode(''), '');
      expect(csvCode('1' * 300), '1' * 300);
      expect(csvValue('0401', ExportColumnKind.code), '="0401"');
      expect(csvValue('0401', ExportColumnKind.text), '0401');
      expect(csvField(csvCode('0401')), '"=""0401"""');
      expect(const ExportColumn('HSN', ExportColumnKind.code).isNumeric, false);
    });

    test('pdfCellText cuts long text', () {
      expect(pdfCellText('short'), 'short');
      final cut = pdfCellText('x' * (maxPdfCellChars + 50));
      expect(cut.length, maxPdfCellChars);
      expect(cut, endsWith('...'));
      // Counts characters, not UTF-16 units.
      expect(pdfCellText('𝑥' * 300).runes.length, maxPdfCellChars);
    });

    test(
      '$maxPdfRows long rows fit in one PDF',
      () async {
        final report = ExportReport(
          title: 'Sales',
          period: ('Period', 'October'),
          generated: ('Generated on', '5 Nov 2026'),
          totalsTitle: 'Totals',
          totals: const [],
          table: ExportTable(
            columns: const [
              ExportColumn('Date'),
              ExportColumn('Customer'),
              ExportColumn('Items'),
              ExportColumn('Status'),
              ExportColumn('Method'),
              ExportColumn('Total', ExportColumnKind.money),
              ExportColumn('Profit', ExportColumnKind.money),
            ],
            rows: [
              for (var i = 0; i < maxPdfRows; i++)
                [
                  '2026-10-01 10:00',
                  'Customer $i',
                  List.filled(80, 'Kurta x 2').join('; '),
                  'Paid',
                  'Cash',
                  12345.5,
                  100,
                ],
            ],
          ),
          noRows: '-',
          pageOf: (p, n) => '$p/$n',
        );
        expect(isPdf(await buildReportPdf(report, money: rupees)), isTrue);
      },
      timeout: const Timeout(Duration(minutes: 3)),
    );

    test('loadIndicFallback loads only the scripts in the text', () async {
      final font = await figtreeFont();
      final calls = <String>[];
      final loaders = <String, Future<pw.Font> Function()>{
        'Devanagari': () async {
          calls.add('Devanagari');
          return font;
        },
        'Bengali': () async {
          calls.add('Bengali');
          return font;
        },
      };
      expect(await loadIndicFallback('Asha', loaders: loaders), isEmpty);
      expect(calls, isEmpty);
      expect(await loadIndicFallback('आशा', loaders: loaders), [font]);
      expect(calls, ['Devanagari']);
      // Assamese is written in the Bengali script.
      expect(await loadIndicFallback('অসম, आशा', loaders: loaders), [
        font,
        font,
      ]);
      // Devanagari was kept from the first time.
      expect(calls, ['Devanagari', 'Bengali']);
    });

    test('loadIndicFallback gives up on errors and slow downloads', () async {
      expect(
        await loadIndicFallback(
          'आशा',
          loaders: {'Devanagari': () async => throw Exception('offline')},
        ),
        isEmpty,
      );
      final never = Completer<pw.Font>();
      expect(
        await loadIndicFallback(
          'অসম',
          loaders: {'Bengali': () => never.future},
          timeout: const Duration(milliseconds: 20),
        ),
        isEmpty,
      );
    });

    test('ReportToolLabels defaults', () {
      const l = ReportToolLabels();
      expect(
        l.fileNameRange('Sales', '2026-10-01', '2026-10-31'),
        'Sales 2026-10-01 to 2026-10-31',
      );
      expect(l.fileNameOn('Products', '2026-11-05'), 'Products 2026-11-05');
      expect(l.dateRange('a', 'b'), 'a to b');
      expect(l.pageOf(1, 3), 'Page 1 of 3');
      expect(l.formatDate(DateTime(2026, 10, 1)), '1 Oct 2026');
      expect(l.itemLine('Kurta', '2'), 'Kurta x 2');
      expect(l.methodName('cash'), 'Cash');
      expect(l.methodName('online'), 'Online');
      expect(l.methodName('credit'), 'Credit');
      expect(l.methodName('upi'), 'upi');
      for (final c in expenseCategories) {
        expect(l.categoryName(c), isNot(c));
      }
      expect(l.categoryName('custom'), 'custom');
    });
  });
}
