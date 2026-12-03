import 'package:flutter_test/flutter_test.dart';
import 'package:salescheck_ai/salescheck_ai.dart';
import 'package:vecvel_daily_sales/data/ai/shop_tools.dart';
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

import 'test_helpers.dart';

/// Wednesday 18 March 2026, midday.
final DateTime clock = DateTime(2026, 3, 18, 12);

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

/// A chat model that answers from a script; each step sees the request.
class ScriptedModel implements AiChatModel {
  final List<AiReply Function(AiChatRequest request)> steps;
  final List<AiChatRequest> requests = [];
  ScriptedModel(this.steps);

  @override
  Future<AiReply> complete(AiChatRequest request) async {
    requests.add(request);
    return steps[requests.length - 1](request);
  }

  @override
  Future<List<String>> listModels() async => const [];
}

void main() {
  late AppDatabase db;
  late StockSettings settings;
  late ProductRepositoryImpl products;
  late SalesRepositoryImpl sales;
  late CustomerRepositoryImpl customers;
  late PaymentRepositoryImpl payments;
  late List<AiTool> tools;

  List<AiTool> build({ShopToolLabels labels = const ShopToolLabels()}) =>
      buildShopTools(
        sales: sales,
        customers: customers,
        products: products,
        payments: payments,
        stockSettings: () => settings,
        formatMoney: rupees,
        labels: labels,
        now: () => clock,
      );

  setUp(() {
    db = memoryDb();
    settings = const StockSettings();
    products = ProductRepositoryImpl(db);
    sales = SalesRepositoryImpl(db, stockSettings: () => settings);
    customers = CustomerRepositoryImpl(db);
    payments = PaymentRepositoryImpl(db);
    tools = build();
  });
  tearDown(() => db.close());

  AiTool tool(String name) => tools.firstWhere((t) => t.name == name);

  Future<Map<String, Object?>> run(
    String name,
    Map<String, Object?> args,
  ) async => (await tool(name).run(args)) as Map<String, Object?>;

  Matcher toolError(String part) => throwsA(
    isA<AiToolError>().having((e) => e.message, 'message', contains(part)),
  );

  Future<int> person(
    String name,
    String phone, {
    double opening = 0,
    String? business,
  }) => customers.addCustomer(
    Customer(
      name: name,
      phone: phone,
      type: business == null ? CustomerType.individual : CustomerType.business,
      businessName: business,
      openingBalance: opening,
      createdAt: t0,
      updatedAt: t0,
    ),
  );

  Future<ProductEntity> stocked(
    String name, {
    double cost = 10,
    double price = 15,
    double qty = 10,
    double? low,
    ProductType type = ProductType.stock,
    OutOfStockRule rule = OutOfStockRule.useDefault,
    String? barcode,
  }) async {
    final id = await products.addProduct(
      product(
        name,
        cost: cost,
        price: price,
        qty: qty,
        low: low,
        type: type,
        rule: rule,
      ).copyWith(barcode: barcode),
    );
    return (await products.getProduct(id))!;
  }

  /// A sale saved straight through the repository (as fixtures).
  Future<int> saleAt(
    DateTime at,
    List<SaleItemEntity> items, {
    String status = SaleStatus.paid,
    int? customerId,
    double discount = 0,
    InitialPayment? paidNow,
  }) {
    final s = saleOf(items, discount: discount, at: at, status: status);
    return sales.addSale(
      s.copyWith(customerId: customerId),
      initialPayment: paidNow,
    );
  }

  test('builds the core tools with portable schemas', () {
    // Other areas may add tools; these eleven are always there.
    expect(
      tools.map((t) => t.name),
      containsAllInOrder([
        'sales_summary',
        'customers_with_dues',
        'find_customer',
        'customer_details',
        'search_products',
        'low_stock_products',
        'recent_sales',
        'app_help',
        'add_customer',
        'record_payment',
        'add_sale',
      ]),
    );
    final writes = tools
        .where((t) => t.kind == AiToolKind.write)
        .map((t) => t.name);
    expect(writes, containsAll(['add_customer', 'record_payment', 'add_sale']));
    for (final t in tools) {
      expect(t.spec.description.length, greaterThan(40), reason: t.name);
      expect(t.spec.parameters['type'], 'object');
      _checkSchema(t.spec.parameters, t.name);
    }
  });

  // ------------------------------------------------------------ reads

  group('sales_summary', () {
    late ProductEntity kurta;
    late ProductEntity scarf;

    setUp(() async {
      kurta = await stocked('Kurta set', cost: 400, price: 650, qty: 20);
      scarf = await stocked('Scarf', cost: 50, price: 120, qty: 20);
      final asha = await person('Asha', '9876543210');
      // Today: a paid sale with a 10 % discount and a pay-later sale with
      // 200 paid now.
      await saleAt(DateTime(2026, 3, 18, 9), [
        SaleItemEntity.fromProduct(kurta, quantity: 2),
        SaleItemEntity.fromProduct(scarf, quantity: 1),
      ], discount: 10);
      await saleAt(
        DateTime(2026, 3, 18, 11),
        [SaleItemEntity.fromProduct(scarf, quantity: 5)],
        status: SaleStatus.payLater,
        customerId: asha,
        paidNow: const InitialPayment(amount: 200),
      );
      // Yesterday, Monday and last month.
      await saleAt(DateTime(2026, 3, 17, 10), [
        SaleItemEntity.manual(name: 'Stitching', cost: 0, price: 300),
      ]);
      await saleAt(DateTime(2026, 3, 16, 10), [
        SaleItemEntity.fromProduct(kurta, quantity: 1),
      ]);
      await saleAt(DateTime(2026, 2, 20, 10), [
        SaleItemEntity.fromProduct(kurta, quantity: 3),
      ]);
      await saleAt(
        DateTime(2026, 3, 15, 10), // Sunday: last week
        [SaleItemEntity.fromProduct(scarf, quantity: 1)],
      );
    });

    test('today: revenue, profit, paid, pending and top products', () async {
      final r = await run('sales_summary', {'period': 'today'});
      // (1300 + 120) × 0.9 = 1278; 5 × 120 = 600.
      expect(r['start_date'], '2026-03-18');
      expect(r['end_date'], '2026-03-18');
      expect(r['sales_count'], 2);
      expect(r['revenue'], 1878);
      expect(r['profit'], 1878 - (850 + 250));
      expect(r['amount_pending'], 400);
      expect(r['amount_paid'], 1478);
      final top = r['top_products'] as List;
      expect(top.first, {
        'name': 'Kurta set',
        'product_id': kurta.id,
        'quantity': 2,
        'revenue': 1170,
      });
      expect(top[1], {
        'name': 'Scarf',
        'product_id': scarf.id,
        'quantity': 6,
        'revenue': 708, // 108 + 600
      });
    });

    test('other periods', () async {
      Future<Map<String, Object?>> p(Map<String, Object?> a) =>
          run('sales_summary', a);
      expect((await p({'period': 'yesterday'}))['revenue'], 300);
      final week = await p({'period': 'this_week'});
      expect(week['start_date'], '2026-03-16');
      expect(week['sales_count'], 4);
      expect((await p({'period': 'this_month'}))['sales_count'], 5);
      final last = await p({'period': 'last_month'});
      expect(last['start_date'], '2026-02-01');
      expect(last['end_date'], '2026-02-28');
      expect(last['revenue'], 1950);
      final custom = await p({
        'period': 'custom',
        'start_date': '2026-03-15',
        'end_date': '2026-03-17',
      });
      expect(custom['sales_count'], 3);
      expect(custom['revenue'], 120 + 650 + 300);
      expect(
        (await p({
          'period': 'custom',
          'start_date': '2026-03-17',
        }))['sales_count'],
        1,
      );
    });

    test('bad periods and dates are tool errors', () async {
      await expectLater(
        run('sales_summary', {'period': 'decade'}),
        toolError('period'),
      );
      await expectLater(
        run('sales_summary', {'period': 'custom'}),
        toolError('start_date'),
      );
      await expectLater(
        run('sales_summary', {'period': 'custom', 'start_date': '2026-02-30'}),
        toolError('start_date'),
      );
      await expectLater(
        run('sales_summary', {
          'period': 'custom',
          'start_date': '2026-03-10',
          'end_date': '2026-03-01',
        }),
        toolError('before'),
      );
    });
  });

  group('customers', () {
    late int asha, ravi, meena;

    setUp(() async {
      asha = await person('Asha', '9876543210');
      ravi = await person('Ravi', '9123456789', business: 'Ravi Traders');
      meena = await person('Meena', '9988776655', opening: 150);
      await person('Paid Up', '9000000000');
      await saleAt(
        DateTime(2026, 3, 10),
        [SaleItemEntity.manual(name: 'A', cost: 0, price: 500)],
        status: SaleStatus.payLater,
        customerId: asha,
      );
      await saleAt(
        DateTime(2026, 3, 12),
        [SaleItemEntity.manual(name: 'B', cost: 0, price: 800)],
        status: SaleStatus.payLater,
        customerId: ravi,
        paidNow: const InitialPayment(amount: 100),
      );
      await saleAt(DateTime(2026, 3, 11), [
        SaleItemEntity.manual(name: 'C', cost: 0, price: 50),
      ], customerId: meena);
    });

    test('customers_with_dues: largest first, limited', () async {
      final r = await run('customers_with_dues', {});
      expect(r['customers_with_dues'], 3);
      expect(r['total_due'], 500 + 700 + 150);
      final list = (r['customers'] as List).cast<Map>();
      expect(list.map((c) => c['name']), ['Ravi Traders', 'Asha', 'Meena']);
      expect(list.first['due'], 700);
      expect(list.first['contact_name'], 'Ravi');
      expect(list.first['due_sales'], 1);
      final one = await run('customers_with_dues', {'limit': 1});
      expect((one['customers'] as List).length, 1);
    });

    test('find_customer by name, business name and phone', () async {
      var r = await run('find_customer', {'query': 'asha'});
      expect((r['customers'] as List).single, {
        'id': asha,
        'name': 'Asha',
        'phone': '+91 9876543210',
        'due': 500,
        'last_sale_date': '2026-03-10',
      });
      r = await run('find_customer', {'query': 'traders'});
      expect(((r['customers'] as List).single as Map)['id'], ravi);
      r = await run('find_customer', {'query': '98765 43210'});
      expect(((r['customers'] as List).single as Map)['id'], asha);
      r = await run('find_customer', {'query': 'nobody'});
      expect(r['customers'], isEmpty);
      for (var i = 0; i < 6; i++) {
        await person('Kumar $i', '970000000$i');
      }
      r = await run('find_customer', {'query': 'kumar'});
      expect(r['count'], 6);
      expect((r['customers'] as List).length, 5);
    });

    test('customer_details: totals, last sales and payments', () async {
      await payments.recordPayment(
        customerId: ravi,
        amount: 300,
        method: PaymentMethod.online,
        at: DateTime(2026, 3, 13),
      );
      final r = await run('customer_details', {'customer_id': ravi});
      expect(r['name'], 'Ravi Traders');
      expect(r['business_name'], 'Ravi Traders');
      expect(r['total_billed'], 800);
      expect(r['total_paid'], 400);
      expect(r['due'], 400);
      expect(r['sales_count'], 1);
      final sale = (r['last_sales'] as List).single as Map;
      expect(sale['invoice_number'], 'INV-0002');
      expect(sale['date'], '2026-03-12');
      expect(sale['total'], 800);
      expect(sale['due'], 400);
      final pays = (r['last_payments'] as List).cast<Map>();
      expect(pays.map((p) => p['amount']), [300, 100]);
      expect(pays.first['method'], 'online');
      expect(pays.first['invoice_number'], 'INV-0002');

      final m = await run('customer_details', {'customer_id': meena});
      expect(m['opening_balance'], 150);
      expect(m['due'], 150);

      await expectLater(
        run('customer_details', {'customer_id': 999}),
        toolError('find_customer'),
      );
    });

    test('recent_sales: newest first, limit, per customer', () async {
      var r = await run('recent_sales', {'limit': 2});
      expect(r['count'], 3);
      final list = (r['sales'] as List).cast<Map>();
      expect(list.map((s) => s['items']), ['B', 'C']);
      expect(list.first['status'], 'pay_later');
      expect(list.first['due'], 700);
      expect(list.first['customer_id'], ravi);
      r = await run('recent_sales', {'customer_id': asha});
      expect(((r['sales'] as List).single as Map)['total'], 500);
      await expectLater(
        run('recent_sales', {'customer_id': 999}),
        toolError('No customer'),
      );
    });
  });

  group('products', () {
    test('search_products by name or barcode, capped at 8', () async {
      final kurta = await stocked(
        'Kurta set',
        price: 650,
        qty: 2,
        barcode: '8901',
      );
      await stocked('Gift wrap', type: ProductType.nonStock, price: 20, qty: 0);
      var r = await run('search_products', {'query': 'kurta'});
      expect((r['products'] as List).single, {
        'id': kurta.id,
        'name': 'Kurta set',
        'selling_price': 650,
        'unit': 'pcs',
        'tracks_stock': true,
        'stock': 2,
        'stock_status': 'low',
        'type': 'stock',
      });
      r = await run('search_products', {'query': '8901'});
      expect(((r['products'] as List).single as Map)['id'], kurta.id);
      r = await run('search_products', {'query': 'wrap'});
      final wrap = (r['products'] as List).single as Map;
      expect(wrap['tracks_stock'], false);
      expect(wrap.containsKey('stock'), isFalse);
      for (var i = 0; i < 10; i++) {
        await stocked('Shirt $i');
      }
      r = await run('search_products', {'query': 'shirt'});
      expect(r['count'], 10);
      expect((r['products'] as List).length, 8);
    });

    test('low_stock_products follows the app\'s rules and settings', () async {
      settings = const StockSettings(defaultLowThreshold: 3);
      await stocked('Plenty', qty: 10);
      await stocked('Low', qty: 3);
      await stocked('Own threshold', qty: 8, low: 8);
      await stocked('Out', qty: 0);
      final neg = await stocked('Negative', qty: 1);
      await products.adjustStock(neg.id!, -3);
      await stocked('Untracked', type: ProductType.service, qty: 0);
      final r = await run('low_stock_products', {});
      final list = (r['products'] as List).cast<Map>();
      expect(list.map((p) => p['name']), [
        'Negative',
        'Out',
        'Low',
        'Own threshold',
      ]);
      expect(list.map((p) => p['stock_status']), [
        'negative',
        'out',
        'low',
        'low',
      ]);
      expect(list.last['low_stock_threshold'], 8);
      expect(list[2]['low_stock_threshold'], 3);

      settings = const StockSettings(defaultLowThreshold: 1);
      final r2 = await run('low_stock_products', {});
      expect((r2['products'] as List).map((p) => (p as Map)['name']), [
        'Negative',
        'Out',
        'Own threshold',
      ]);
    });
  });

  // ------------------------------------------------------------ writes

  group('add_customer', () {
    test('previews, saves only on run', () async {
      final args = {'name': ' Ritu ', 'phone': '+91 98765-43210'};
      final p = await tool('add_customer').preview(args);
      expect(p.title, 'Add customer');
      expect(p.rows, [('Customer', 'Ritu'), ('Phone', '+91 9876543210')]);
      expect(await customers.getCustomers(), isEmpty);

      final r = await run('add_customer', args);
      final saved = (await customers.getCustomers()).single;
      expect(r['id'], saved.id);
      expect(saved.customer.name, 'Ritu');
      expect(saved.customer.phone, '9876543210');
      expect(saved.customer.type, CustomerType.individual);
    });

    test('business name makes a business customer', () async {
      final args = {
        'name': 'Ravi',
        'phone': '9123456789',
        'business_name': 'Ravi Traders',
      };
      final p = await tool('add_customer').preview(args);
      expect(p.rows, contains(('Business name', 'Ravi Traders')));
      await run('add_customer', args);
      final c = (await customers.getCustomers()).single.customer;
      expect(c.type, CustomerType.business);
      expect(c.displayName, 'Ravi Traders');
    });

    test('duplicate phone names the existing customer', () async {
      final asha = await person('Asha', '9876543210');
      final args = {'name': 'Someone', 'phone': '09876543210'};
      await expectLater(
        tool('add_customer').preview(args),
        toolError('Asha (customer_id $asha)'),
      );
      await expectLater(run('add_customer', args), toolError('Asha'));
      expect((await customers.getCustomers()).length, 1);
    });

    test('phone taken between preview and confirm', () async {
      final args = {'name': 'Ritu', 'phone': '9876543210'};
      await tool('add_customer').preview(args);
      await person('Asha', '9876543210');
      await expectLater(run('add_customer', args), toolError('Asha'));
    });

    test('missing or bad fields', () async {
      final t = tool('add_customer');
      await expectLater(t.preview({'phone': '9876543210'}), toolError('name'));
      await expectLater(
        t.preview({'name': 'Ritu'}),
        toolError('phone is required'),
      );
      await expectLater(
        t.preview({'name': 'Ritu', 'phone': '12345'}),
        toolError('10-digit'),
      );
    });
  });

  group('record_payment', () {
    late int asha;

    setUp(() async {
      asha = await person('Asha', '9876543210', opening: 100);
      await saleAt(
        DateTime(2026, 3, 10),
        [SaleItemEntity.manual(name: 'A', cost: 0, price: 500)],
        status: SaleStatus.payLater,
        customerId: asha,
      );
    });

    test(
      'preview rows; nothing saved until run; settles oldest first',
      () async {
        final args = {
          'customer_id': asha,
          'amount': 250,
          'method': 'online',
          'note': 'UPI',
        };
        final p = await tool('record_payment').preview(args);
        expect(p.title, 'Record payment');
        expect(p.rows, [
          ('Customer', 'Asha'),
          ('Amount', '₹250.00'),
          ('Method', 'Online'),
          ('Note', 'UPI'),
          ('Due now', '₹600.00'),
          ('Due after', '₹350.00'),
        ]);
        expect(await payments.getPayments(asha), isEmpty);

        final r = await run('record_payment', args);
        expect(r['due_before'], 600);
        expect(r['due_after'], 350);
        expect((r['payment_ids'] as List).length, 2); // opening + sale
        final saved = await payments.getPayments(asha);
        expect(saved.map((p) => p.amount), unorderedEquals([100, 150]));
        expect(
          saved.every((p) => p.method == 'online' && p.note == 'UPI'),
          isTrue,
        );
        expect(saved.first.timestamp, clock);
        expect((await customers.getCustomer(asha))!.totalDue, 350);
      },
    );

    test('cash by name; amount as text', () async {
      await run('record_payment', {
        'customer_id': asha,
        'amount': '600',
        'method': 'cash',
      });
      expect((await customers.getCustomer(asha))!.totalDue, 0);
      expect(
        (await payments.getPayments(asha)).every((p) => p.method == 'cash'),
        isTrue,
      );
    });

    test('a missing method or amount is asked for, never assumed', () async {
      final t = tool('record_payment');
      await expectLater(
        t.preview({'customer_id': asha, 'amount': 600}),
        toolError('Ask the user whether Asha paid by cash or online.'),
      );
      await expectLater(
        run('record_payment', {'customer_id': asha, 'amount': 600}),
        toolError('Ask the user whether Asha paid by cash or online.'),
      );
      await expectLater(
        t.preview({'customer_id': asha, 'method': 'cash'}),
        toolError('Ask the user how much Asha paid.'),
      );
      await expectLater(
        t.preview({'customer_id': asha, 'amount': '  ', 'method': 'cash'}),
        toolError('Ask the user how much Asha paid.'),
      );
      // Blank counts as missing; a wrong amount is an error, not an ask.
      await expectLater(
        t.preview({'customer_id': asha, 'amount': 600, 'method': ' '}),
        toolError('Ask the user whether Asha paid by cash or online.'),
      );
      await expectLater(
        t.preview({'customer_id': asha, 'amount': 700}),
        toolError('owes only 600'),
      );
      expect(await payments.getPayments(asha), isEmpty);
      expect((await customers.getCustomer(asha))!.totalDue, 600);
    });

    test('the description and schema say method is required', () {
      final spec = tool('record_payment').spec;
      expect(spec.parameters['required'], ['customer_id', 'amount', 'method']);
      expect(spec.description, contains('ask them'));
      expect(spec.description, isNot(contains('default')));
    });

    test(
      'rejects overpayment, zero, nothing due and unknown customers',
      () async {
        final t = tool('record_payment');
        await expectLater(
          t.preview({'customer_id': asha, 'amount': 600.5}),
          toolError('owes only 600'),
        );
        await expectLater(
          run('record_payment', {'customer_id': asha, 'amount': 601}),
          toolError('owes only'),
        );
        await expectLater(
          t.preview({'customer_id': asha, 'amount': 0}),
          toolError('greater than zero'),
        );
        await expectLater(
          t.preview({'customer_id': asha, 'amount': -5}),
          toolError('greater than zero'),
        );
        await expectLater(
          t.preview({'customer_id': 999, 'amount': 5}),
          toolError('No customer'),
        );
        final clear = await person('Clear', '9000000000');
        await expectLater(
          t.preview({'customer_id': clear, 'amount': 5}),
          toolError('nothing due'),
        );
        await expectLater(
          t.preview({'customer_id': asha, 'amount': 5, 'method': 'cheque'}),
          toolError('method'),
        );
        expect(await payments.getPayments(asha), isEmpty);
      },
    );

    test('within the tolerance the amount is capped at the due', () async {
      await run('record_payment', {
        'customer_id': asha,
        'amount': 600.004,
        'method': 'cash',
      });
      final total = (await payments.getPayments(
        asha,
      )).fold(0.0, (s, p) => s + p.amount);
      expect(total, 600);
    });
  });

  group('add_sale', () {
    late ProductEntity kurta;
    late ProductEntity scarf;
    late int asha;

    setUp(() async {
      kurta = await stocked(
        'Kurta set',
        cost: 400,
        price: 650,
        qty: 10,
        low: 2,
      );
      scarf = await stocked('Scarf', cost: 50, price: 120.5, qty: 10);
      asha = await person('Asha', '9876543210');
    });

    /// What AddEditSalePage._saveSaleChecked builds for these lines.
    SaleEntity manualSale(
      List<SaleItemEntity> items, {
      double discount = 0,
      String status = SaleStatus.paid,
      String paymentType = 'cash',
      Customer? customer,
    }) {
      final summary = SaleEntity.summaryFrom(items, discount);
      final base = summary.subtotal;
      final f = base - (base * discount) / 100;
      // formatAmountInput → the final price field.
      final finalPrice = double.parse(
        f == f.roundToDouble() ? f.toStringAsFixed(0) : f.toStringAsFixed(2),
      );
      return SaleEntity(
        productName: summary.label,
        buyingPrice: summary.totalCost,
        sellingPrice: summary.subtotal,
        discountedPrice: finalPrice,
        discount: discount,
        paymentType: paymentType,
        status: status,
        customerName: customer?.displayName,
        customerPhone: customer?.phone,
        countryCode: customer?.countryCode ?? '+91',
        timestamp: clock,
        items: items,
        customerId: customer?.id,
      );
    }

    void expectSameSale(SaleEntity ai, SaleEntity manual) {
      List<Object?> strip(SaleItemEntity i) => i.copyWith(id: null).props;
      expect(ai.productName, manual.productName);
      expect(ai.buyingPrice, manual.buyingPrice);
      expect(ai.sellingPrice, manual.sellingPrice);
      expect(ai.discountedPrice, manual.discountedPrice);
      expect(ai.discount, manual.discount);
      expect(ai.paymentType, manual.paymentType);
      expect(ai.status, manual.status);
      expect(ai.customerId, manual.customerId);
      expect(ai.customerName, manual.customerName);
      expect(ai.customerPhone, manual.customerPhone);
      expect(ai.countryCode, manual.countryCode);
      expect(ai.amountPaid, manual.amountPaid);
      expect(ai.amountDue, manual.amountDue);
      expect(ai.timestamp, manual.timestamp);
      expect(ai.items.map(strip).toList(), manual.items.map(strip).toList());
    }

    test('paid walk-in sale matches the manual way', () async {
      final args = {
        'items': [
          {'product_id': kurta.id, 'quantity': 2},
          {'product_id': scarf.id, 'name': 'scarf', 'quantity': 3},
          {'name': 'Stitching', 'unit_price': 99.9, 'unit_cost': 20},
        ],
        'discount_percent': 7.5,
        'payment': 'paid',
        'method': 'online',
      };
      final r = await run('add_sale', args);
      final ai = (await sales.getSale(r['sale_id'] as int))!;

      final manualId = await sales.addSale(
        manualSale(
          [
            SaleItemEntity.fromProduct(kurta, quantity: 2),
            SaleItemEntity.fromProduct(scarf, quantity: 3),
            SaleItemEntity.manual(name: 'Stitching', cost: 20, price: 99.9),
          ],
          discount: 7.5,
          paymentType: 'online',
        ),
      );
      final manual = (await sales.getSale(manualId))!;

      expectSameSale(ai, manual);
      expect(r['invoice_number'], ai.invoiceNumber);
      expect(r['total'], money2(manual.discountedPrice));
      expect(r['due'], 0);
      expect(r['status'], 'paid');
      expect(ai.customerId, isNull);
      // Both took the same stock.
      expect((await products.getProduct(kurta.id!))!.stockQty, 10 - 2 - 2);
      expect((await products.getProduct(scarf.id!))!.stockQty, 10 - 3 - 3);
    });

    test('pay-later sale with paid now matches the manual way', () async {
      final c = (await customers.getCustomer(asha))!.customer;
      final r = await run('add_sale', {
        'items': [
          {'product_id': kurta.id, 'quantity': 1, 'unit_price': 600},
        ],
        'customer_id': asha,
        'payment': 'pay_later',
        'paid_now': 250,
        'method': 'online',
        'discount_amount': 50,
      });
      final ai = (await sales.getSale(r['sale_id'] as int))!;
      expect(ai.discountedPrice, 550);
      expect(ai.discount, 8.3); // the % field shows one decimal

      final manualId = await sales.addSale(
        manualSale(
          [SaleItemEntity.fromProduct(kurta).copyWith(unitPrice: 600)],
          status: SaleStatus.payLater,
          customer: c,
        ).copyWith(discountedPrice: 550, discount: 8.3),
        initialPayment: const InitialPayment(amount: 250, method: 'online'),
      );
      final manual = (await sales.getSale(manualId))!;
      expectSameSale(ai, manual);
      expect(r['due'], 300);
      expect(r['paid_now'], 250);
      expect(r['customer_id'], asha);
      final paid = await payments.getSalePayments(ai.id!);
      expect(paid.single.amount, 250);
      expect(paid.single.method, 'online');
      expect((await customers.getCustomer(asha))!.totalDue, 600);
    });

    test('preview rows; nothing written until run', () async {
      final p = await tool('add_sale').preview({
        'items': [
          {'product_id': kurta.id, 'quantity': 2},
          {'name': 'Stitching', 'unit_price': 100},
        ],
        'customer_id': asha,
        'payment': 'pay_later',
        'paid_now': 400,
        'method': 'cash',
        'discount_percent': 10,
        'note': 'Diwali order',
      });
      expect(p.title, 'Add sale');
      expect(p.rows, [
        ('Customer', 'Asha · +91 9876543210'),
        ('2 × Kurta set', '₹1300.00'),
        ('1 × Stitching', '₹100.00'),
        ('Discount', '10% · −₹140.00'),
        ('Total', '₹1260.00'),
        ('Payment', 'Pay later'),
        ('Paid now', '₹400.00 · Cash'),
        ('Due', '₹860.00'),
        ('Note', 'Diwali order'),
      ]);
      expect(p.warning, isNull);
      expect(await sales.getAllSales(), isEmpty);
      expect((await products.getProduct(kurta.id!))!.stockQty, 10);
      expect(await payments.getPayments(asha), isEmpty);
    });

    test('walk-in paid preview', () async {
      final p = await tool('add_sale').preview({
        'items': [
          {'product_id': scarf.id},
        ],
        'payment': 'paid',
        'method': 'cash',
      });
      expect(p.rows, [
        ('Customer', 'Walk-in customer'),
        ('1 × Scarf', '₹120.50'),
        ('Total', '₹120.50'),
        ('Payment', 'Paid · Cash'),
      ]);
    });

    test('a name that is one catalogue product takes its stock', () async {
      final r = await run('add_sale', {
        'items': [
          {'name': 'kurta SET', 'quantity': 1},
        ],
        'payment': 'paid',
        'method': 'cash',
      });
      final sale = (await sales.getSale(r['sale_id'] as int))!;
      expect(sale.items.single.productId, kurta.id);
      expect(sale.discountedPrice, 650);
      expect((await products.getProduct(kurta.id!))!.stockQty, 9);
    });

    test('stock warnings: low and below zero', () async {
      final low = await tool('add_sale').preview({
        'items': [
          {'product_id': kurta.id, 'quantity': 8},
        ],
        'payment': 'paid',
        'method': 'cash',
      });
      expect(low.warning, 'Kurta set: only 2 left');
      final neg = await tool('add_sale').preview({
        'items': [
          {'product_id': kurta.id, 'quantity': 11},
          {'product_id': scarf.id, 'quantity': 6},
        ],
        'payment': 'paid',
        'method': 'cash',
      });
      expect(neg.warning, 'Kurta set will go below zero\nScarf: only 4 left');
      final r = await run('add_sale', {
        'items': [
          {'product_id': kurta.id, 'quantity': 11},
        ],
        'payment': 'paid',
        'method': 'cash',
      });
      expect(r['stock_warning'], 'Kurta set will go below zero');
      expect((await products.getProduct(kurta.id!))!.stockQty, -1);
    });

    test('block rule stops the sale before and at confirm', () async {
      settings = const StockSettings(defaultRule: OutOfStockRule.block);
      final args = {
        'items': [
          {'product_id': kurta.id, 'quantity': 11},
        ],
        'payment': 'paid',
        'method': 'cash',
      };
      await expectLater(
        tool('add_sale').preview(args),
        toolError('only 10 can be sold'),
      );
      await expectLater(run('add_sale', args), toolError('Not enough stock'));
      expect(await sales.getAllSales(), isEmpty);
      expect((await products.getProduct(kurta.id!))!.stockQty, 10);
    });

    test('new customer by name and phone is added only on run', () async {
      final args = {
        'items': [
          {'product_id': scarf.id},
        ],
        'customer_name': 'Ritu',
        'customer_phone': '98111 22233',
        'payment': 'pay_later',
      };
      final p = await tool('add_sale').preview(args);
      expect(p.rows.first, ('New customer', 'Ritu · +91 9811122233'));
      expect((await customers.getCustomers()).length, 1);

      final r = await run('add_sale', args);
      final ritu = (await customers.getCustomers()).firstWhere(
        (c) => c.customer.name == 'Ritu',
      );
      expect(r['customer_id'], ritu.id);
      expect(ritu.totalDue, 120.5);
      final sale = (await sales.getSale(r['sale_id'] as int))!;
      expect(sale.customerName, 'Ritu');
      expect(sale.customerPhone, '9811122233');
    });

    test('phone of an existing customer links that customer', () async {
      final p = await tool('add_sale').preview({
        'items': [
          {'product_id': scarf.id},
        ],
        'customer_phone': '+91 98765 43210',
        'payment': 'pay_later',
      });
      expect(p.rows.first, ('Customer', 'Asha · +91 9876543210'));
      final r = await run('add_sale', {
        'items': [
          {'product_id': scarf.id},
        ],
        'customer_name': 'Asha K',
        'customer_phone': '9876543210',
        'payment': 'paid',
        'method': 'online',
      });
      expect(r['customer_id'], asha);
      expect((await customers.getCustomers()).length, 1);
    });

    test('bad requests are tool errors and save nothing', () async {
      final t = tool('add_sale');
      await expectLater(t.preview({'items': []}), toolError('at least one'));
      await expectLater(
        t.preview({
          'items': [
            {'product_id': 999},
          ],
        }),
        toolError('No product with id 999'),
      );
      await expectLater(
        t.preview({
          'items': [
            {'name': 'Thing'},
          ],
        }),
        toolError('unit_price'),
      );
      await expectLater(
        t.preview({
          'items': [
            {'product_id': kurta.id, 'quantity': 0},
          ],
        }),
        toolError('quantity'),
      );
      await expectLater(
        t.preview({
          'items': [
            {'product_id': kurta.id},
          ],
          'payment': 'pay_later',
        }),
        toolError('needs a customer'),
      );
      await expectLater(
        t.preview({
          'items': [
            {'product_id': kurta.id},
          ],
          'payment': 'pay_later',
          'customer_id': asha,
          'paid_now': 650,
        }),
        toolError('less than the total'),
      );
      await expectLater(
        t.preview({
          'items': [
            {'product_id': kurta.id},
          ],
          'paid_now': 100,
          'payment': 'paid',
          'method': 'cash',
        }),
        toolError('only for payment=pay_later'),
      );
      await expectLater(
        t.preview({
          'items': [
            {'product_id': kurta.id},
          ],
          'customer_id': 999,
        }),
        toolError('No customer'),
      );
      await expectLater(
        t.preview({
          'items': [
            {'product_id': kurta.id},
          ],
          'customer_name': 'Ritu',
        }),
        toolError('customer_phone'),
      );
      await expectLater(
        t.preview({
          'items': [
            {'product_id': kurta.id},
          ],
          'customer_phone': '9811122233',
        }),
        toolError('customer_name'),
      );
      await expectLater(
        t.preview({
          'items': [
            {'product_id': kurta.id},
          ],
          'discount_percent': 120,
        }),
        toolError('discount_percent'),
      );
      await expectLater(
        t.preview({
          'items': [
            {'product_id': kurta.id},
          ],
          'discount_amount': 700,
        }),
        toolError('discount_amount'),
      );
      await expectLater(
        run('add_sale', {
          'items': [
            {'product_id': 999},
          ],
          'payment': 'paid',
          'method': 'cash',
        }),
        toolError('No product'),
      );
      await expectLater(
        t.preview({
          'items': [
            {'product_id': kurta.id},
          ],
          'payment': 'credit',
        }),
        toolError('payment must be one of paid, pay_later'),
      );
      await expectLater(
        t.preview({
          'items': [
            {'product_id': kurta.id},
          ],
          'payment': 'paid',
          'method': 'cheque',
        }),
        toolError('method must be one of cash, online'),
      );
      expect(await sales.getAllSales(), isEmpty);
    });

    group('ask, don\'t assume', () {
      Map<String, Object?> sale(Map<String, Object?> extra) => {
        'items': [
          {'product_id': kurta.id, 'quantity': 1},
        ],
        ...extra,
      };

      Future<void> expectNothingSaved() async {
        expect(await sales.getAllSales(), isEmpty);
        expect((await products.getProduct(kurta.id!))!.stockQty, 10);
        expect(await payments.getPayments(asha), isEmpty);
        expect((await customers.getCustomers()).length, 1);
      }

      const askPayment =
          'Ask the user whether this sale was paid now or will be paid later.';
      const askMethod = 'Ask the user whether it was paid by cash or online.';

      test('payment is asked for, at preview and at run', () async {
        final t = tool('add_sale');
        await expectLater(t.preview(sale({})), toolError(askPayment));
        await expectLater(
          t.preview(sale({'method': 'cash'})),
          toolError(askPayment),
        );
        await expectLater(
          t.preview(sale({'payment': '  ', 'method': 'cash'})),
          toolError(askPayment),
        );
        await expectLater(
          t.preview(sale({'customer_id': asha, 'paid_now': 100})),
          toolError(askPayment),
        );
        await expectLater(
          run('add_sale', sale({'method': 'online'})),
          toolError(askPayment),
        );
        await expectNothingSaved();
      });

      test('a paid sale needs the method', () async {
        await expectLater(
          tool('add_sale').preview(sale({'payment': 'paid'})),
          toolError(askMethod),
        );
        await expectLater(
          run('add_sale', sale({'payment': 'paid', 'customer_id': asha})),
          toolError(askMethod),
        );
        await expectNothingSaved();
      });

      test('pay later with money paid now needs the method', () async {
        await expectLater(
          tool('add_sale').preview(
            sale({
              'payment': 'pay_later',
              'customer_id': asha,
              'paid_now': 250,
            }),
          ),
          toolError(
            'Ask the user whether the 250 paid now was paid by cash or online.',
          ),
        );
        await expectLater(
          run(
            'add_sale',
            sale({
              'payment': 'pay_later',
              'customer_id': asha,
              'paid_now': '250.5',
            }),
          ),
          toolError('the 250.5 paid now'),
        );
        await expectNothingSaved();
      });

      test('pay later with nothing paid now needs no method', () async {
        final args = sale({'payment': 'pay_later', 'customer_id': asha});
        final p = await tool('add_sale').preview(args);
        expect(p.rows, [
          ('Customer', 'Asha · +91 9876543210'),
          ('1 × Kurta set', '₹650.00'),
          ('Total', '₹650.00'),
          ('Payment', 'Pay later'),
          ('Due', '₹650.00'),
        ]);
        await expectNothingSaved();

        final r = await run(
          'add_sale',
          sale({'payment': 'pay_later', 'customer_id': asha, 'paid_now': 0}),
        );
        expect(r['due'], 650);
        expect(await payments.getSalePayments(r['sale_id'] as int), isEmpty);
        expect((await customers.getCustomer(asha))!.totalDue, 650);
      });

      test('pay later without a customer asks who it is', () async {
        await expectLater(
          tool('add_sale').preview(sale({'payment': 'pay_later'})),
          toolError('Ask the user who the customer is'),
        );
        await expectNothingSaved();
      });

      test('the method the user gave is the one saved', () async {
        final r = await run(
          'add_sale',
          sale({
            'payment': 'pay_later',
            'customer_id': asha,
            'paid_now': 100,
            'method': 'online',
          }),
        );
        final paid = await payments.getSalePayments(r['sale_id'] as int);
        expect(paid.single.method, 'online');
        final cash = await run(
          'add_sale',
          sale({'payment': 'paid', 'method': 'cash'}),
        );
        final saved = (await sales.getSale(cash['sale_id'] as int))!;
        expect(saved.paymentType, 'cash');
        expect(saved.status, SaleStatus.paid);
      });

      test('wrong values are errors before any question', () async {
        final t = tool('add_sale');
        await expectLater(
          t.preview(sale({'method': 'upi'})),
          toolError('method must be one of'),
        );
        await expectLater(
          t.preview(sale({'payment': 'later'})),
          toolError('payment must be one of'),
        );
        await expectLater(
          t.preview(sale({'customer_id': 999})),
          toolError('No customer'),
        );
        settings = const StockSettings(defaultRule: OutOfStockRule.block);
        await expectLater(
          t.preview({
            'items': [
              {'product_id': kurta.id, 'quantity': 11},
            ],
          }),
          toolError('Not enough stock'),
        );
      });

      test('the description and schema say payment is required', () {
        final spec = tool('add_sale').spec;
        expect(spec.parameters['required'], ['items', 'payment']);
        expect(spec.description, contains('Never guess payment or method'));
        expect(spec.description, isNot(contains('default)')));
        final props = spec.parameters['properties'] as Map;
        expect(
          (props['method'] as Map)['description'],
          isNot(contains('default')),
        );
      });
    });

    test('previews use only the given labels and money format', () async {
      const labels = ShopToolLabels(
        addSale: 'बिक्री जोड़ें',
        customer: 'ग्राहक',
        total: 'कुल',
        payment: 'भुगतान',
        paid: 'भुगतान हुआ',
        online: 'ऑनलाइन',
        walkIn: 'सामान्य ग्राहक',
        stockLeft: _hindiLeft,
        recordPayment: 'भुगतान दर्ज करें',
        amount: 'राशि',
        method: 'तरीका',
        dueNow: 'अभी बकाया',
        dueAfter: 'बाद में बकाया',
      );
      tools = build(labels: labels);
      final p = await tool('add_sale').preview({
        'items': [
          {'product_id': kurta.id, 'quantity': 8},
        ],
        'payment': 'paid',
        'method': 'online',
      });
      expect(p.title, 'बिक्री जोड़ें');
      expect(p.rows, [
        ('ग्राहक', 'सामान्य ग्राहक'),
        ('8 × Kurta set', '₹5200.00'),
        ('कुल', '₹5200.00'),
        ('भुगतान', 'भुगतान हुआ · ऑनलाइन'),
      ]);
      expect(p.warning, 'Kurta set: सिर्फ 2 बचे');

      await saleAt(
        DateTime(2026, 3, 1),
        [SaleItemEntity.manual(name: 'A', cost: 0, price: 90)],
        status: SaleStatus.payLater,
        customerId: asha,
      );
      final pay = await tool(
        'record_payment',
      ).preview({'customer_id': asha, 'amount': 40, 'method': 'online'});
      expect(pay.title, 'भुगतान दर्ज करें');
      expect(pay.rows.map((r) => r.$1), [
        'ग्राहक',
        'राशि',
        'तरीका',
        'अभी बकाया',
        'बाद में बकाया',
      ]);
      expect(pay.rows[2].$2, 'ऑनलाइन');
    });
  });

  // ------------------------------------------------------------ engine

  test(
    'engine: find_customer, then record_payment saved only after approval',
    () async {
      final asha = await person('Asha', '9876543210');
      await saleAt(
        DateTime(2026, 3, 10),
        [SaleItemEntity.manual(name: 'A', cost: 0, price: 500)],
        status: SaleStatus.payLater,
        customerId: asha,
      );

      final model = ScriptedModel([
        (_) => const AiReply(
          finish: AiFinish.toolCalls,
          toolCalls: [
            AiToolCall(
              id: 'c1',
              name: 'find_customer',
              arguments: {'query': 'Asha'},
            ),
          ],
        ),
        (req) {
          final result = req.messages.last.result as Map;
          final id = ((result['customers'] as List).single as Map)['id'];
          return AiReply(
            text: 'Recording ₹200 from Asha.',
            finish: AiFinish.toolCalls,
            toolCalls: [
              AiToolCall(
                id: 'c2',
                name: 'record_payment',
                arguments: {'customer_id': id, 'amount': 200, 'method': 'cash'},
              ),
            ],
          );
        },
        (_) => const AiReply(text: 'Done. Asha now owes ₹300.'),
      ]);
      final engine = AiEngine(model: model, tools: tools);

      final turn = await engine.send('Asha paid 200 cash');
      expect(turn.needsConfirmation, isTrue);
      final proposal = turn.proposals.single;
      expect(proposal.call.name, 'record_payment');
      expect(proposal.preview.rows, contains(('Due after', '₹300.00')));
      expect(await payments.getPayments(asha), isEmpty);
      expect(model.requests.length, 2);

      final done = await engine.approveAll();
      expect(done.text, 'Done. Asha now owes ₹300.');
      final saved = await payments.getPayments(asha);
      expect(saved.single.amount, 200);
      expect((await customers.getCustomer(asha))!.totalDue, 300);
      final result = model.requests.last.messages.last.result as Map;
      expect(result['status'], 'done');
      expect((result['result'] as Map)['due_after'], 300);
    },
  );

  test('engine: a declined write saves nothing', () async {
    final asha = await person('Asha', '9876543210');
    await saleAt(
      DateTime(2026, 3, 10),
      [SaleItemEntity.manual(name: 'A', cost: 0, price: 500)],
      status: SaleStatus.payLater,
      customerId: asha,
    );
    final model = ScriptedModel([
      (_) => AiReply(
        finish: AiFinish.toolCalls,
        toolCalls: [
          AiToolCall(
            id: 'c1',
            name: 'record_payment',
            arguments: {'customer_id': asha, 'amount': 100, 'method': 'online'},
          ),
        ],
      ),
      (_) => const AiReply(text: 'Cancelled.'),
    ]);
    final engine = AiEngine(model: model, tools: tools);
    await engine.send('Asha paid 100');
    await engine.declineAll();
    expect(await payments.getPayments(asha), isEmpty);
  });
}

String _hindiLeft(String product, String left) => '$product: सिर्फ $left बचे';

double money2(double v) => double.parse(v.toStringAsFixed(2));
