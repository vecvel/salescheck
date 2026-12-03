import 'package:flutter_test/flutter_test.dart';
import 'package:salescheck_ai/salescheck_ai.dart';
import 'package:vecvel_daily_sales/data/ai/tools/common.dart';
import 'package:vecvel_daily_sales/data/ai/tools/record_tools.dart';
import 'package:vecvel_daily_sales/data/ai/tools/shop_tool_labels.dart';
import 'package:vecvel_daily_sales/data/datasources/local/app_database.dart';
import 'package:vecvel_daily_sales/data/repositories/customer_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/expense_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/payment_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/product_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/purchase_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/sales_repository_impl.dart';
import 'package:vecvel_daily_sales/domain/entities/customer.dart';
import 'package:vecvel_daily_sales/domain/entities/expense.dart';
import 'package:vecvel_daily_sales/domain/entities/product_entity.dart';
import 'package:vecvel_daily_sales/domain/entities/purchase.dart';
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

void main() {
  late AppDatabase db;
  late ProductRepositoryImpl products;
  late CustomerRepositoryImpl customers;
  late PurchaseRepositoryImpl purchases;
  late ExpenseRepositoryImpl expenses;
  late List<AiTool> tools;
  const settings = StockSettings();

  ShopToolContext context({
    bool withRecords = true,
    ShopToolLabels labels = const ShopToolLabels(),
  }) => ShopToolContext(
    sales: SalesRepositoryImpl(db, stockSettings: () => settings),
    customers: customers,
    products: products,
    payments: PaymentRepositoryImpl(db),
    stockSettings: () => settings,
    formatMoney: rupees,
    labels: labels,
    now: () => clock,
    purchases: withRecords ? purchases : null,
    expenses: withRecords ? expenses : null,
  );

  setUp(() {
    db = memoryDb();
    products = ProductRepositoryImpl(db);
    customers = CustomerRepositoryImpl(db);
    purchases = PurchaseRepositoryImpl(db);
    expenses = ExpenseRepositoryImpl(db);
    tools = recordTools(context());
  });
  tearDown(() => db.close());

  AiTool tool(String name) => tools.firstWhere((t) => t.name == name);

  Future<Map<String, Object?>> run(
    String name,
    Map<String, Object?> args,
  ) async => (await tool(name).run(args)) as Map<String, Object?>;

  Future<AiPreview> preview(String name, Map<String, Object?> args) =>
      tool(name).preview(args);

  Matcher toolError(String part) => throwsA(
    isA<AiToolError>().having((e) => e.message, 'message', contains(part)),
  );

  Map<String, String> rowsOf(AiPreview p) => {
    for (final (label, value) in p.rows) label: value,
  };

  Future<int> person(
    String name,
    String phone, {
    String? business,
    String? email,
  }) => customers.addCustomer(
    Customer(
      name: name,
      phone: phone,
      type: business == null ? CustomerType.individual : CustomerType.business,
      businessName: business,
      email: email,
      createdAt: t0,
      updatedAt: t0,
    ),
  );

  Future<ProductEntity> stocked(
    String name, {
    double cost = 10,
    double qty = 2,
    ProductType type = ProductType.stock,
  }) async {
    final id = await products.addProduct(
      product(name, cost: cost, qty: qty, type: type),
    );
    return (await products.getProduct(id))!;
  }

  test('recordTools: names, kinds and schemas', () {
    expect(tools.map((t) => t.name), [
      'update_customer',
      'list_purchases',
      'add_purchase',
      'list_expenses',
      'add_expense',
    ]);
    expect(
      {for (final t in tools) t.name: t.kind},
      {
        'update_customer': AiToolKind.write,
        'list_purchases': AiToolKind.read,
        'add_purchase': AiToolKind.write,
        'list_expenses': AiToolKind.read,
        'add_expense': AiToolKind.write,
      },
    );
    for (final t in tools) {
      expect(t.spec.description, isNotEmpty);
      expect(t.spec.parameters['type'], 'object');
      _checkSchema(t.spec.parameters, t.name);
    }
  });

  // ========================================================== update_customer

  group('update_customer', () {
    test('changes name and phone; preview shows old → new', () async {
      final id = await person('Ritu', '9876543210');
      final args = {
        'customer_id': id,
        'name': 'Ritu Sharma',
        'phone': '91234 56780',
      };
      final p = await preview('update_customer', args);
      expect(p.title, 'Edit customer');
      expect(p.rows, [
        ('Customer', 'Ritu'),
        ('Name', 'Ritu → Ritu Sharma'),
        ('Phone', '+91 9876543210 → +91 9123456780'),
      ]);
      // Preview saves nothing.
      expect((await customers.getCustomer(id))!.customer.name, 'Ritu');

      final r = await run('update_customer', args);
      expect(r['id'], id);
      expect(r['name'], 'Ritu Sharma');
      expect(r['phone'], '+91 9123456780');
      expect(r['changed'], ['name', 'phone']);
      final saved = (await customers.getCustomer(id))!.customer;
      expect(saved.name, 'Ritu Sharma');
      expect(saved.phone, '9123456780');
    });

    test('a business name makes them a business customer', () async {
      final id = await person('Ravi', '9876543210');
      final p = await preview('update_customer', {
        'customer_id': id,
        'business_name': 'Ravi Traders',
      });
      expect(p.rows, [
        ('Customer', 'Ravi'),
        ('Type', 'Individual → Business'),
        ('Business name', 'None → Ravi Traders'),
      ]);
      await run('update_customer', {
        'customer_id': id,
        'business_name': 'Ravi Traders',
      });
      final c = (await customers.getCustomer(id))!.customer;
      expect(c.isBusiness, isTrue);
      expect(c.businessName, 'Ravi Traders');
      expect(c.displayName, 'Ravi Traders');
    });

    test('renaming a business keeps the type', () async {
      final id = await person('Ravi', '9876543210', business: 'Old Co');
      final p = await preview('update_customer', {
        'customer_id': id,
        'business_name': 'New Co',
      });
      expect(rowsOf(p)['Business name'], 'Old Co → New Co');
      expect(rowsOf(p).containsKey('Type'), isFalse);
    });

    test('keeps the other saved details', () async {
      final id = await customers.addCustomer(
        Customer(
          name: 'Asha',
          phone: '9876543210',
          email: 'asha@example.com',
          billingCity: 'Pune',
          openingBalance: 250,
          createdAt: t0,
          updatedAt: t0,
        ),
      );
      await run('update_customer', {'customer_id': id, 'name': 'Asha K'});
      final s = (await customers.getCustomer(id))!;
      expect(s.customer.email, 'asha@example.com');
      expect(s.customer.billingCity, 'Pune');
      expect(s.customer.openingBalance, 250);
      expect(s.totalDue, 250);
    });

    test('asks what to change when no new value is given', () async {
      final id = await person('Ritu', '9876543210');
      await expectLater(
        preview('update_customer', {'customer_id': id}),
        toolError('Ask the user what to change for Ritu'),
      );
    });

    test('needs a known customer_id', () async {
      await expectLater(
        preview('update_customer', {'name': 'X'}),
        toolError('customer_id is required'),
      );
      await expectLater(
        preview('update_customer', {'customer_id': 99, 'name': 'X'}),
        toolError('No customer with id 99'),
      );
    });

    test('refuses when nothing changes', () async {
      final id = await person('Ritu', '9876543210');
      await expectLater(
        preview('update_customer', {
          'customer_id': id,
          'name': 'Ritu',
          'phone': '+91 98765 43210',
        }),
        toolError('Nothing to change'),
      );
    });

    test('checks the phone like the form', () async {
      final id = await person('Ritu', '9876543210');
      await expectLater(
        preview('update_customer', {'customer_id': id, 'phone': '12345'}),
        toolError('10-digit mobile number'),
      );
      await expectLater(
        preview('update_customer', {
          'customer_id': id,
          'country_code': '+44',
          'phone': '12',
        }),
        toolError('4 to 15 digits'),
      );
    });

    test('refuses a phone another customer has', () async {
      final ritu = await person('Ritu', '9876543210');
      final asha = await person('Asha', '9123456780');
      await expectLater(
        preview('update_customer', {
          'customer_id': ritu,
          'phone': '9123456780',
        }),
        toolError('Asha (customer_id $asha) already has the phone'),
      );
      await expectLater(
        run('update_customer', {'customer_id': ritu, 'phone': '9123456780'}),
        toolError('already has the phone'),
      );
      expect((await customers.getCustomer(ritu))!.customer.phone, '9876543210');
    });

    test('a country code change alone is a phone change', () async {
      final id = await person('Ritu', '9876543210');
      final p = await preview('update_customer', {
        'customer_id': id,
        'country_code': '+971',
      });
      expect(rowsOf(p)['Phone'], '+91 9876543210 → +971 9876543210');
    });

    test(
      'sends the user to the app when other saved details are invalid',
      () async {
        final id = await person('Ritu', '9876543210', email: 'not-an-email');
        await expectLater(
          preview('update_customer', {'customer_id': id, 'name': 'Ritu S'}),
          toolError('edit this customer in the app'),
        );
      },
    );
  });

  // ========================================================== purchases

  group('add_purchase', () {
    test('records items, stock and cost; preview lists everything', () async {
      final rice = await stocked('Rice', cost: 40, qty: 2);
      final args = {
        'items': [
          {'product_id': rice.id, 'quantity': 10, 'unit_cost': 45},
          {'name': 'Carry bags', 'quantity': 5, 'unit_cost': 2},
        ],
        'payment_type': 'online',
        'supplier_name': 'Ram Traders',
        'supplier_phone': '+91 98765 43210',
        'bill_number': 'B-17',
        'notes': 'Monthly stock',
      };
      final p = await preview('add_purchase', args);
      expect(p.title, 'Add purchase');
      expect(p.rows, [
        ('10 × Rice', '₹45.00 each · ₹450.00'),
        ('5 × Carry bags', '₹2.00 each · ₹10.00'),
        ('Total', '₹460.00'),
        ('Payment', 'Online'),
        ('Date', '18 Mar 2026 (today)'),
        ('Supplier', 'Ram Traders'),
        ('Supplier phone', '+91 98765 43210'),
        ('Bill number', 'B-17'),
        ('Notes', 'Monthly stock'),
        ('Rice stock', '2 pcs → 12 pcs'),
        ('Update cost price', 'Yes'),
        ('Rice cost price', '₹40.00 → ₹45.00'),
      ]);
      expect(p.warning, contains('Carry bags'));
      // Preview saves nothing.
      expect(await purchases.getPurchases(), isEmpty);
      expect((await products.getProduct(rice.id!))!.stockQty, 2);

      final r = await run('add_purchase', args);
      expect(r['total'], 460);
      expect(r['payment_type'], 'online');
      expect(r['date'], '2026-03-18');
      expect(r['stock'], [
        {'product_id': rice.id, 'name': 'Rice', 'stock_after': 12},
      ]);
      expect(r['cost_price_updated'], [
        {'product_id': rice.id, 'cost_price': 45},
      ]);
      expect(r['not_in_catalogue'], ['Carry bags']);

      final saved = (await purchases.getPurchase(r['purchase_id'] as int))!;
      expect(saved.total, 460);
      expect(saved.timestamp, clock);
      expect(saved.supplierName, 'Ram Traders');
      expect(saved.billNumber, 'B-17');
      expect(saved.paymentType, 'online');
      expect(saved.items.map((i) => i.productId), [rice.id, null]);
      final after = (await products.getProduct(rice.id!))!;
      expect(after.stockQty, 12);
      expect(after.costPrice, 45);
    });

    test('update_cost_price false keeps the cost price', () async {
      final rice = await stocked('Rice', cost: 40);
      final args = {
        'items': [
          {'product_id': rice.id, 'quantity': 1, 'unit_cost': 50},
        ],
        'payment_type': 'cash',
        'update_cost_price': false,
      };
      final rows = rowsOf(await preview('add_purchase', args));
      expect(rows['Update cost price'], 'No');
      expect(rows.containsKey('Rice cost price'), isFalse);
      final r = await run('add_purchase', args);
      expect(r['cost_price_updated'], isEmpty);
      final after = (await products.getProduct(rice.id!))!;
      expect(after.costPrice, 40);
      expect(after.stockQty, 3);
    });

    test('same cost: no cost change row', () async {
      final rice = await stocked('Rice', cost: 40);
      final rows = rowsOf(
        await preview('add_purchase', {
          'items': [
            {'product_id': rice.id, 'quantity': 1, 'unit_cost': 40},
          ],
          'payment_type': 'cash',
        }),
      );
      expect(rows['Update cost price'], 'Yes');
      expect(rows.containsKey('Rice cost price'), isFalse);
    });

    test('a service gets its cost updated but no stock', () async {
      final repair = await stocked(
        'Repair',
        cost: 0,
        qty: 0,
        type: ProductType.service,
      );
      final p = await preview('add_purchase', {
        'items': [
          {'product_id': repair.id, 'quantity': 1, 'unit_cost': 100},
        ],
        'payment_type': 'cash',
      });
      final rows = rowsOf(p);
      expect(rows.containsKey('Repair stock'), isFalse);
      expect(rows['Repair cost price'], '₹0.00 → ₹100.00');
      expect(p.warning, isNull);
      await run('add_purchase', {
        'items': [
          {'product_id': repair.id, 'quantity': 1, 'unit_cost': 100},
        ],
        'payment_type': 'cash',
      });
      final after = (await products.getProduct(repair.id!))!;
      expect(after.stockQty, 0);
      expect(after.costPrice, 100);
    });

    test('a name that is exactly one product links that product', () async {
      final rice = await stocked('Rice', qty: 2);
      final r = await run('add_purchase', {
        'items': [
          {'name': 'rice', 'quantity': 3, 'unit_cost': 10},
        ],
        'payment_type': 'cash',
      });
      final saved = (await purchases.getPurchase(r['purchase_id'] as int))!;
      expect(saved.items.single.productId, rice.id);
      expect(saved.items.single.name, 'Rice');
      expect((await products.getProduct(rice.id!))!.stockQty, 5);
    });

    test('the same product at the same cost is one line', () async {
      final rice = await stocked('Rice', qty: 0);
      final r = await run('add_purchase', {
        'items': [
          {'product_id': rice.id, 'quantity': 2, 'unit_cost': 10},
          {'product_id': rice.id, 'quantity': 3, 'unit_cost': 10},
        ],
        'payment_type': 'cash',
      });
      final saved = (await purchases.getPurchase(r['purchase_id'] as int))!;
      expect(saved.items.single.quantity, 5);
      expect((await products.getProduct(rice.id!))!.stockQty, 5);
    });

    test('a past date keeps the clock time and is shown', () async {
      final args = {
        'items': [
          {'name': 'Boxes', 'quantity': 1, 'unit_cost': 5},
        ],
        'payment_type': 'cash',
        'date': '2026-03-10',
      };
      expect(
        rowsOf(await preview('add_purchase', args))['Date'],
        '10 Mar 2026',
      );
      final r = await run('add_purchase', args);
      final saved = (await purchases.getPurchase(r['purchase_id'] as int))!;
      expect(saved.timestamp, DateTime(2026, 3, 10, 12));
    });

    test('asks for a missing quantity, unit cost, payment or items', () async {
      final rice = await stocked('Rice', cost: 40);
      await expectLater(
        preview('add_purchase', {
          'items': [
            {'product_id': rice.id, 'unit_cost': 45},
          ],
          'payment_type': 'cash',
        }),
        toolError('Ask the user how many Rice they bought'),
      );
      await expectLater(
        preview('add_purchase', {
          'items': [
            {'product_id': rice.id, 'quantity': 2},
          ],
          'payment_type': 'cash',
        }),
        toolError('Ask the user for the cost of one Rice'),
      );
      await expectLater(
        preview('add_purchase', {
          'items': [
            {'product_id': rice.id, 'quantity': 2},
          ],
          'payment_type': 'cash',
        }),
        toolError('saved cost price is 40'),
      );
      await expectLater(
        preview('add_purchase', {
          'items': [
            {'name': 'Boxes', 'quantity': 2},
          ],
          'payment_type': 'cash',
        }),
        toolError('Ask the user for the cost of one Boxes (unit_cost).'),
      );
      await expectLater(
        preview('add_purchase', {
          'items': [
            {'product_id': rice.id, 'quantity': 2, 'unit_cost': 45},
          ],
        }),
        toolError(
          'Ask the user whether this purchase was paid by cash or online',
        ),
      );
      await expectLater(
        preview('add_purchase', {'items': [], 'payment_type': 'cash'}),
        toolError('Ask the user what they bought'),
      );
      await expectLater(
        run('add_purchase', {
          'items': [
            {'product_id': rice.id, 'quantity': 2},
          ],
          'payment_type': 'cash',
        }),
        toolError('Ask the user'),
      );
      expect(await purchases.getPurchases(), isEmpty);
    });

    test('rejects bad values like the purchase sheet', () async {
      final rice = await stocked('Rice');
      Map<String, Object?> one(
        Map<String, Object?> item, [
        Map<String, Object?> extra = const {},
      ]) => {
        'items': [item],
        'payment_type': 'cash',
        ...extra,
      };
      await expectLater(
        preview(
          'add_purchase',
          one({'product_id': 999, 'quantity': 1, 'unit_cost': 1}),
        ),
        toolError('No product with id 999'),
      );
      await expectLater(
        preview('add_purchase', one({'quantity': 1, 'unit_cost': 1})),
        toolError('needs product_id or a name'),
      );
      await expectLater(
        preview(
          'add_purchase',
          one({'product_id': rice.id, 'quantity': 0, 'unit_cost': 1}),
        ),
        toolError('quantity must be more than zero'),
      );
      await expectLater(
        preview(
          'add_purchase',
          one({'product_id': rice.id, 'quantity': 1, 'unit_cost': -1}),
        ),
        toolError('unit_cost cannot be negative'),
      );
      final ok = {'product_id': rice.id, 'quantity': 1, 'unit_cost': 1};
      await expectLater(
        preview('add_purchase', one(ok, {'payment_type': 'credit'})),
        toolError('payment_type must be one of cash, online'),
      );
      await expectLater(
        preview('add_purchase', one(ok, {'date': '2026-03-19'})),
        toolError('date cannot be after today'),
      );
      await expectLater(
        preview('add_purchase', one(ok, {'date': '18/03/2026'})),
        toolError('date must be a date like'),
      );
      await expectLater(
        preview('add_purchase', one(ok, {'supplier_phone': 'call me'})),
        toolError('supplier_phone can only have digits'),
      );
      await expectLater(
        preview('add_purchase', one(ok, {'bill_number': 'B' * 41})),
        toolError('bill_number can be at most 40 characters'),
      );
      await expectLater(
        preview('add_purchase', one(ok, {'update_cost_price': 'maybe'})),
        toolError('update_cost_price must be true or false'),
      );
    });

    test('says when purchases are not available', () async {
      final t = recordTools(context(withRecords: false));
      final add = t.firstWhere((x) => x.name == 'add_purchase');
      final list = t.firstWhere((x) => x.name == 'list_purchases');
      await expectLater(list.run({}), toolError('Purchases is not available'));
      await expectLater(
        add.preview({
          'items': [
            {'name': 'Boxes', 'quantity': 1, 'unit_cost': 5},
          ],
          'payment_type': 'cash',
        }),
        toolError('Purchases is not available'),
      );
    });
  });

  group('list_purchases', () {
    test('lists newest first with totals, dates and search', () async {
      final rice = await stocked('Rice');
      await purchases.addPurchase(
        Purchase(
          supplierName: 'Ram Traders',
          billNumber: 'B-1',
          timestamp: DateTime(2026, 3, 1, 10),
          items: [
            PurchaseItem(
              productId: rice.id,
              name: 'Rice',
              quantity: 10,
              unitCost: 45,
            ),
          ],
        ),
      );
      await purchases.addPurchase(
        Purchase(
          paymentType: 'online',
          timestamp: DateTime(2026, 3, 15, 10),
          items: const [
            PurchaseItem(name: 'Carry bags', quantity: 4, unitCost: 2.5),
          ],
        ),
      );

      final all = await run('list_purchases', {});
      expect(all['count'], 2);
      expect(all['total'], 460);
      final list = all['purchases'] as List;
      expect((list.first as Map)['date'], '2026-03-15');
      expect((list.first as Map)['payment_type'], 'online');
      expect((list.last as Map)['supplier'], 'Ram Traders');
      expect((list.last as Map)['items'], [
        {
          'name': 'Rice',
          'product_id': rice.id,
          'quantity': 10,
          'unit_cost': 45,
        },
      ]);

      final march = await run('list_purchases', {
        'from': '2026-03-10',
        'to': '2026-03-18',
      });
      expect(march['count'], 1);
      expect(march['total'], 10);
      expect(march['from'], '2026-03-10');

      expect((await run('list_purchases', {'query': 'ram'}))['count'], 1);
      expect((await run('list_purchases', {'query': 'bags'}))['count'], 1);
      expect((await run('list_purchases', {'query': 'b-1'}))['count'], 1);
      final limited = await run('list_purchases', {'limit': 1});
      expect(limited['count'], 2);
      expect(limited['purchases'] as List, hasLength(1));

      await expectLater(
        run('list_purchases', {'from': '2026-03-10', 'to': '2026-03-01'}),
        toolError('to cannot be before from'),
      );
    });
  });

  // ========================================================== expenses

  group('add_expense', () {
    test('records an expense; preview shows every field', () async {
      final args = {
        'category': 'rent',
        'amount': 12000,
        'payment_type': 'online',
        'note': 'March rent',
      };
      final p = await preview('add_expense', args);
      expect(p.title, 'Add expense');
      expect(p.rows, [
        ('Category', 'Rent'),
        ('Amount', '₹12000.00'),
        ('Payment', 'Online'),
        ('Date', '18 Mar 2026 (today)'),
        ('Notes', 'March rent'),
      ]);
      expect(await expenses.getExpenses(), isEmpty);

      final r = await run('add_expense', args);
      expect(r['expense_id'], isA<int>());
      expect(r['category'], 'rent');
      expect(r['amount'], 12000);
      expect(r['date'], '2026-03-18');
      final saved = (await expenses.getExpenses()).single;
      expect(saved.category, 'rent');
      expect(saved.amount, 12000);
      expect(saved.paymentType, 'online');
      expect(saved.note, 'March rent');
      expect(saved.timestamp, clock);
    });

    test('a past date is kept', () async {
      await run('add_expense', {
        'category': 'Transport',
        'amount': '250.50',
        'payment_type': 'cash',
        'date': '2026-03-02',
      });
      final saved = (await expenses.getExpenses()).single;
      expect(saved.category, 'transport');
      expect(saved.amount, 250.5);
      expect(saved.timestamp, DateTime(2026, 3, 2, 12));
    });

    test('asks for a missing category, amount or payment', () async {
      await expectLater(
        preview('add_expense', {'amount': 100, 'payment_type': 'cash'}),
        toolError('Ask the user which category'),
      );
      await expectLater(
        preview('add_expense', {'category': 'rent', 'payment_type': 'cash'}),
        toolError('Ask the user how much the expense was'),
      );
      await expectLater(
        preview('add_expense', {'category': 'rent', 'amount': 100}),
        toolError(
          'Ask the user whether this expense was paid by cash or online',
        ),
      );
      await expectLater(
        run('add_expense', {'category': 'rent', 'amount': 100}),
        toolError('Ask the user'),
      );
      expect(await expenses.getExpenses(), isEmpty);
    });

    test('rejects bad values like the expense sheet', () async {
      Map<String, Object?> a(Map<String, Object?> over) => {
        'category': 'rent',
        'amount': 100,
        'payment_type': 'cash',
        ...over,
      };
      await expectLater(
        preview('add_expense', a({'category': 'food'})),
        toolError('category must be one of'),
      );
      await expectLater(
        preview('add_expense', a({'amount': 0})),
        toolError('amount must be more than zero'),
      );
      await expectLater(
        preview('add_expense', a({'amount': 'lots'})),
        toolError('amount must be a number'),
      );
      await expectLater(
        preview('add_expense', a({'payment_type': 'card'})),
        toolError('payment_type must be one of'),
      );
      await expectLater(
        preview('add_expense', a({'date': '2026-04-01'})),
        toolError('date cannot be after today'),
      );
      await expectLater(
        preview('add_expense', a({'note': 'x' * 201})),
        toolError('note can be at most 200 characters'),
      );
    });

    test('uses the labels it is given', () async {
      final t = recordTools(
        context(
          labels: const ShopToolLabels(
            records: RecordToolLabels(
              addExpense: 'Kharcha jodein',
              category: 'Shreni',
              expenseSalary: 'Vetan',
              cash: 'Nakad',
            ),
          ),
        ),
      );
      final p = await t.firstWhere((x) => x.name == 'add_expense').preview({
        'category': 'salary',
        'amount': 5000,
        'payment_type': 'cash',
      });
      expect(p.title, 'Kharcha jodein');
      expect(p.rows.first, ('Shreni', 'Vetan'));
      expect(rowsOf(p)['Payment'], 'Nakad');
    });

    test('says when expenses are not available', () async {
      final t = recordTools(context(withRecords: false));
      await expectLater(
        t.firstWhere((x) => x.name == 'add_expense').preview({
          'category': 'rent',
          'amount': 1,
          'payment_type': 'cash',
        }),
        toolError('Expenses is not available'),
      );
      await expectLater(
        t.firstWhere((x) => x.name == 'list_expenses').run({}),
        toolError('Expenses is not available'),
      );
    });
  });

  group('list_expenses', () {
    test('totals per category, filters by date and category', () async {
      Future<void> add(String cat, double amount, DateTime at) => expenses
          .addExpense(Expense(category: cat, amount: amount, timestamp: at));
      await add('rent', 10000, DateTime(2026, 3, 1, 9));
      await add('transport', 200, DateTime(2026, 3, 5, 9));
      await add('transport', 150.25, DateTime(2026, 3, 16, 9));

      final all = await run('list_expenses', {});
      expect(all['count'], 3);
      expect(all['total'], 10350.25);
      expect(all['by_category'], {'transport': 350.25, 'rent': 10000});
      final list = all['expenses'] as List;
      expect((list.first as Map)['date'], '2026-03-16');
      expect((list.first as Map)['payment_type'], 'cash');

      final transport = await run('list_expenses', {'category': 'transport'});
      expect(transport['count'], 2);
      expect(transport['total'], 350.25);

      final range = await run('list_expenses', {
        'from': '2026-03-02',
        'to': '2026-03-10',
      });
      expect(range['count'], 1);
      expect(range['total'], 200);

      expect(
        (await run('list_expenses', {'limit': 1}))['expenses'] as List,
        hasLength(1),
      );
      await expectLater(
        run('list_expenses', {'category': 'food'}),
        toolError('category must be one of'),
      );
    });
  });
}
