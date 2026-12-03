import 'package:flutter_test/flutter_test.dart';
import 'package:salescheck_ai/salescheck_ai.dart';
import 'package:vecvel_daily_sales/data/ai/tools/common.dart';
import 'package:vecvel_daily_sales/data/ai/tools/report_tools.dart';
import 'package:vecvel_daily_sales/data/ai/tools/shop_tool_labels.dart';
import 'package:vecvel_daily_sales/data/datasources/local/app_database.dart';
import 'package:vecvel_daily_sales/data/repositories/customer_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/payment_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/product_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/sales_repository_impl.dart';
import 'package:vecvel_daily_sales/domain/entities/customer.dart';
import 'package:vecvel_daily_sales/domain/entities/payment.dart';
import 'package:vecvel_daily_sales/domain/entities/product_entity.dart';
import 'package:vecvel_daily_sales/domain/entities/sale_entity.dart';
import 'package:vecvel_daily_sales/domain/entities/stock_settings.dart';
import 'package:vecvel_daily_sales/presentation/sales/bloc/analytics_bloc.dart';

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

void main() {
  late AppDatabase db;
  late ProductRepositoryImpl products;
  late SalesRepositoryImpl sales;
  late CustomerRepositoryImpl customers;
  late AiTool report;

  setUp(() {
    db = memoryDb();
    const settings = StockSettings();
    products = ProductRepositoryImpl(db);
    sales = SalesRepositoryImpl(db, stockSettings: () => settings);
    customers = CustomerRepositoryImpl(db);
    final ctx = ShopToolContext(
      sales: sales,
      customers: customers,
      products: products,
      payments: PaymentRepositoryImpl(db),
      stockSettings: () => settings,
      formatMoney: rupees,
      labels: const ShopToolLabels(),
      now: () => clock,
    );
    report = reportTools(ctx).single;
  });
  tearDown(() => db.close());

  Future<Map<String, Object?>> run(Map<String, Object?> args) async =>
      (await report.run(args)) as Map<String, Object?>;

  Matcher toolError(String part) => throwsA(
    isA<AiToolError>().having((e) => e.message, 'message', contains(part)),
  );

  Future<ProductEntity> stocked(String name, double cost, double price) async {
    final id = await products.addProduct(
      product(name, cost: cost, price: price, qty: 20),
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

  test('sales_report is a read tool with a portable schema', () {
    expect(report.name, 'sales_report');
    expect(report.kind, AiToolKind.read);
    expect(report.spec.parameters['type'], 'object');
    expect(report.spec.parameters['required'], ['start_date', 'end_date']);
    expect(report.spec.description, contains('ask'));
    _checkSchema(report.spec.parameters, 'sales_report');
  });

  group('with October sales', () {
    late ProductEntity kurta;
    late ProductEntity scarf;
    late int asha;

    setUp(() async {
      kurta = await stocked('Kurta set', 400, 650);
      scarf = await stocked('Scarf', 50, 120);
      asha = await customers.addCustomer(
        Customer(
          name: 'Asha',
          phone: '9876543210',
          createdAt: t0,
          updatedAt: t0,
        ),
      );
      // A: Monday 5 Oct, walk-in, 10 % off, paid cash.
      // Subtotal 1420 → 1278, cost 850, profit 428.
      await saleAt(DateTime(2026, 10, 5, 10), [
        SaleItemEntity.fromProduct(kurta, quantity: 2),
        SaleItemEntity.fromProduct(scarf, quantity: 1),
      ], discount: 10);
      // B: Wednesday 7 Oct, Asha, pay later online, 100 paid now.
      // 240, cost 100, profit 140, due 140.
      await saleAt(
        DateTime(2026, 10, 7, 15),
        [SaleItemEntity.fromProduct(scarf, quantity: 2)],
        status: SaleStatus.payLater,
        method: 'online',
        customerId: asha,
        paidNow: const InitialPayment(amount: 100, method: 'online'),
      );
      // C: Tuesday 20 Oct, Asha, paid online. 650, cost 400, profit 250.
      await saleAt(
        DateTime(2026, 10, 20, 11),
        [SaleItemEntity.fromProduct(kurta, quantity: 1)],
        method: 'online',
        customerId: asha,
      );
      // Outside the range.
      await saleAt(DateTime(2026, 9, 30, 23), [
        SaleItemEntity.fromProduct(scarf, quantity: 1),
      ]);
      await saleAt(DateTime(2026, 11, 2, 9), [
        SaleItemEntity.fromProduct(kurta, quantity: 1),
      ]);
    });

    const october = {'start_date': '2026-10-01', 'end_date': '2026-10-31'};

    test('totals for the range', () async {
      final r = await run(october);
      expect(r['start_date'], '2026-10-01');
      expect(r['end_date'], '2026-10-31');
      expect(r['totals'], {
        'sales_count': 3,
        'revenue': 2168.0,
        'profit': 818.0,
        'collected': 2028.0,
        'still_due': 140.0,
      });
      expect(r.containsKey('groups'), isFalse);
      expect(r.containsKey('filters'), isFalse);
    });

    test('matches the Analytics page totals', () async {
      final list = await sales.getSalesByRange(
        DateTime(2026, 10, 1),
        DateTime(2026, 10, 31),
      );
      final page = AnalyticsLoaded(
        list,
        DateTime(2026, 10),
        DateTime(2026, 10, 31),
      );
      final totals = (await run(october))['totals'] as Map;
      expect(totals['revenue'], money(page.totalSales));
      expect(totals['profit'], money(page.totalProfit));
      expect(totals['sales_count'], page.count);
    });

    test('a single day includes the whole day', () async {
      final r = await run({
        'start_date': '2026-10-07',
        'end_date': '2026-10-07',
      });
      expect((r['totals'] as Map)['sales_count'], 1);
      final edge = await run({
        'start_date': '2026-09-30',
        'end_date': '2026-09-30',
      });
      expect((edge['totals'] as Map)['sales_count'], 1);
    });

    test('group_by day, oldest first', () async {
      final r = await run({...october, 'group_by': 'day'});
      expect(r['group_by'], 'day');
      expect(r['groups'], [
        {
          'date': '2026-10-05',
          'sales_count': 1,
          'revenue': 1278.0,
          'profit': 428.0,
          'collected': 1278.0,
          'still_due': 0.0,
        },
        {
          'date': '2026-10-07',
          'sales_count': 1,
          'revenue': 240.0,
          'profit': 140.0,
          'collected': 100.0,
          'still_due': 140.0,
        },
        {
          'date': '2026-10-20',
          'sales_count': 1,
          'revenue': 650.0,
          'profit': 250.0,
          'collected': 650.0,
          'still_due': 0.0,
        },
      ]);
      expect(r.containsKey('more_groups'), isFalse);
    });

    test('group_by week runs Monday to Sunday', () async {
      final r = await run({...october, 'group_by': 'week'});
      expect(r['groups'], [
        {
          'week_start': '2026-10-05',
          'week_end': '2026-10-11',
          'sales_count': 2,
          'revenue': 1518.0,
          'profit': 568.0,
          'collected': 1378.0,
          'still_due': 140.0,
        },
        {
          'week_start': '2026-10-19',
          'week_end': '2026-10-25',
          'sales_count': 1,
          'revenue': 650.0,
          'profit': 250.0,
          'collected': 650.0,
          'still_due': 0.0,
        },
      ]);
    });

    test('group_by month', () async {
      final r = await run({
        'start_date': '2026-09-01',
        'end_date': '2026-11-30',
        'group_by': 'month',
      });
      final groups = r['groups'] as List;
      expect(groups.map((g) => (g as Map)['month']), [
        '2026-09',
        '2026-10',
        '2026-11',
      ]);
      expect((groups[1] as Map)['revenue'], 2168.0);
      expect((groups[0] as Map)['revenue'], 120.0);
      expect((r['totals'] as Map)['sales_count'], 5);
    });

    test('group_by product splits the sale discount over the lines', () async {
      final r = await run({...october, 'group_by': 'product'});
      expect(r['groups'], [
        {
          'product': 'Kurta set',
          'product_id': kurta.id,
          'sales_count': 2,
          'quantity': 3,
          'revenue': 1820.0,
          'profit': 620.0,
        },
        {
          'product': 'Scarf',
          'product_id': scarf.id,
          'sales_count': 2,
          'quantity': 3,
          'revenue': 348.0,
          'profit': 198.0,
        },
      ]);
    });

    test('group_by customer, walk-in sales together, by revenue', () async {
      final r = await run({...october, 'group_by': 'customer'});
      expect(r['groups'], [
        {
          'customer': null,
          'walk_in': true,
          'sales_count': 1,
          'revenue': 1278.0,
          'profit': 428.0,
          'collected': 1278.0,
          'still_due': 0.0,
        },
        {
          'customer': 'Asha',
          'customer_id': asha,
          'sales_count': 2,
          'revenue': 890.0,
          'profit': 390.0,
          'collected': 750.0,
          'still_due': 140.0,
        },
      ]);
    });

    test('group_by payment_method', () async {
      final r = await run({...october, 'group_by': 'payment_method'});
      expect(r['groups'], [
        {
          'payment_method': 'cash',
          'sales_count': 1,
          'revenue': 1278.0,
          'profit': 428.0,
          'collected': 1278.0,
          'still_due': 0.0,
        },
        {
          'payment_method': 'online',
          'sales_count': 2,
          'revenue': 890.0,
          'profit': 390.0,
          'collected': 750.0,
          'still_due': 140.0,
        },
      ]);
    });

    test('group_by none is the same as no grouping', () async {
      final r = await run({...october, 'group_by': 'none'});
      expect(r.containsKey('groups'), isFalse);
    });

    test('payment filter', () async {
      final paid = await run({...october, 'payment': 'paid'});
      expect(paid['filters'], {'payment': 'paid'});
      expect(paid['totals'], {
        'sales_count': 2,
        'revenue': 1928.0,
        'profit': 678.0,
        'collected': 1928.0,
        'still_due': 0.0,
      });
      final later = await run({...october, 'payment': 'pay_later'});
      expect(later['totals'], {
        'sales_count': 1,
        'revenue': 240.0,
        'profit': 140.0,
        'collected': 100.0,
        'still_due': 140.0,
      });
    });

    test('customer filter', () async {
      final r = await run({...october, 'customer_id': asha});
      expect(r['filters'], {'customer': 'Asha', 'customer_id': asha});
      expect(r['totals'], {
        'sales_count': 2,
        'revenue': 890.0,
        'profit': 390.0,
        'collected': 750.0,
        'still_due': 140.0,
      });
    });

    test('product filter counts only that product\'s lines', () async {
      final r = await run({...october, 'product_id': scarf.id});
      expect(r['filters'], {'product': 'Scarf', 'product_id': scarf.id});
      expect(r['totals'], {
        'sales_count': 2,
        'quantity': 3,
        'revenue': 348.0,
        'profit': 198.0,
      });
      expect(r['note'], contains('this product'));
      final byDay = await run({
        ...october,
        'product_id': scarf.id,
        'group_by': 'day',
      });
      expect(byDay['groups'], [
        {
          'date': '2026-10-05',
          'sales_count': 1,
          'quantity': 1,
          'revenue': 108.0,
          'profit': 58.0,
        },
        {
          'date': '2026-10-07',
          'sales_count': 1,
          'quantity': 2,
          'revenue': 240.0,
          'profit': 140.0,
        },
      ]);
      final byProduct = await run({
        ...october,
        'product_id': scarf.id,
        'group_by': 'product',
      });
      expect((byProduct['groups'] as List).single, {
        'product': 'Scarf',
        'product_id': scarf.id,
        'sales_count': 2,
        'quantity': 3,
        'revenue': 348.0,
        'profit': 198.0,
      });
    });

    test('filters combine', () async {
      final r = await run({
        ...october,
        'customer_id': asha,
        'payment': 'paid',
        'product_id': kurta.id,
      });
      expect(r['totals'], {
        'sales_count': 1,
        'quantity': 1,
        'revenue': 650.0,
        'profit': 250.0,
      });
    });

    test('a range without sales has zero totals', () async {
      final r = await run({
        'start_date': '2026-08-01',
        'end_date': '2026-08-31',
        'group_by': 'day',
      });
      expect(r['totals'], {
        'sales_count': 0,
        'revenue': 0.0,
        'profit': 0.0,
        'collected': 0.0,
        'still_due': 0.0,
      });
      expect(r['groups'], isEmpty);
    });

    test('does not change any data', () async {
      final before = await sales.getAllSales();
      final stock = (await products.getProducts())
          .map((p) => p.stockQty)
          .toList();
      await run({...october, 'group_by': 'product'});
      expect(await sales.getAllSales(), before);
      expect(
        (await products.getProducts()).map((p) => p.stockQty).toList(),
        stock,
      );
    });

    test('unknown customer or product', () async {
      expect(
        () => run({...october, 'customer_id': 999}),
        toolError('find_customer'),
      );
      expect(
        () => run({...october, 'product_id': 999}),
        toolError('search_products'),
      );
    });
  });

  group('asks for missing dates', () {
    test('no dates at all', () {
      expect(() => run({}), toolError('Ask the user which dates'));
    });

    test('only a start date', () {
      expect(
        () => run({'start_date': '2026-10-01'}),
        toolError('Ask the user which dates'),
      );
    });

    test('only an end date', () {
      expect(
        () => run({'end_date': '2026-10-31'}),
        toolError('Ask the user which dates'),
      );
    });

    test('blank dates count as missing', () {
      expect(
        () => run({'start_date': ' ', 'end_date': ''}),
        toolError('Ask the user'),
      );
    });
  });

  group('validation', () {
    test('bad dates', () {
      expect(
        () => run({'start_date': '01/10/2026', 'end_date': '2026-10-31'}),
        toolError('start_date must be a date'),
      );
      expect(
        () => run({'start_date': '2026-10-01', 'end_date': '2026-02-30'}),
        toolError('end_date must be a date'),
      );
    });

    test('end before start', () {
      expect(
        () => run({'start_date': '2026-10-31', 'end_date': '2026-10-01'}),
        toolError('end_date is before start_date'),
      );
    });

    test('bad group_by and payment', () {
      const range = {'start_date': '2026-10-01', 'end_date': '2026-10-31'};
      expect(
        () => run({...range, 'group_by': 'year'}),
        toolError('group_by must be one of'),
      );
      expect(
        () => run({...range, 'payment': 'credit'}),
        toolError('payment must be one of'),
      );
      expect(
        () => run({...range, 'customer_id': 'abc'}),
        toolError('customer_id must be a number'),
      );
    });
  });

  test('caps the groups and says how many more', () async {
    final tea = await stocked('Tea', 5, 10);
    // 40 days in a row, one sale each.
    for (var i = 0; i < 40; i++) {
      await saleAt(DateTime(2026, 1, 1 + i, 10), [
        SaleItemEntity.fromProduct(tea, quantity: 1),
      ]);
    }
    final r = await run({
      'start_date': '2026-01-01',
      'end_date': '2026-03-31',
      'group_by': 'day',
    });
    final groups = r['groups'] as List;
    expect(groups, hasLength(SalesReportTool.maxGroups));
    expect((groups.first as Map)['date'], '2026-01-01');
    expect(r['more_groups'], 40 - SalesReportTool.maxGroups);
    expect((r['totals'] as Map)['sales_count'], 40);
    expect((r['totals'] as Map)['revenue'], 400.0);
  });

  test('weekStart is the Monday', () {
    expect(isoDate(weekStart(DateTime(2026, 11, 5))), '2026-11-02');
    expect(isoDate(weekStart(DateTime(2026, 11, 2))), '2026-11-02');
    expect(isoDate(weekStart(DateTime(2026, 11, 8, 23))), '2026-11-02');
    expect(isoDate(weekStart(DateTime(2026, 3, 1))), '2026-02-23');
  });
}
