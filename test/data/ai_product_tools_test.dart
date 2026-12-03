import 'package:flutter_test/flutter_test.dart';
import 'package:salescheck_ai/salescheck_ai.dart';
import 'package:vecvel_daily_sales/data/ai/tools/common.dart';
import 'package:vecvel_daily_sales/data/ai/tools/product_write_tools.dart';
import 'package:vecvel_daily_sales/data/ai/tools/shop_tool_labels.dart';
import 'package:vecvel_daily_sales/data/datasources/local/app_database.dart';
import 'package:vecvel_daily_sales/data/repositories/customer_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/payment_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/product_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/purchase_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/sales_repository_impl.dart';
import 'package:vecvel_daily_sales/domain/entities/product_entity.dart';
import 'package:vecvel_daily_sales/domain/entities/purchase.dart';
import 'package:vecvel_daily_sales/domain/entities/stock_settings.dart';

import 'test_helpers.dart';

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
  late StockSettings settings;
  late ProductRepositoryImpl products;
  late SalesRepositoryImpl sales;
  late PurchaseRepositoryImpl purchases;
  late List<AiTool> tools;

  List<AiTool> build({
    ProductToolLabels labels = const ProductToolLabels(),
    bool withPurchases = true,
  }) => productWriteTools(
    ShopToolContext(
      sales: sales,
      customers: CustomerRepositoryImpl(db),
      products: products,
      payments: PaymentRepositoryImpl(db),
      stockSettings: () => settings,
      formatMoney: rupees,
      labels: ShopToolLabels(product: labels),
      now: () => clock,
      purchases: withPurchases ? purchases : null,
    ),
  );

  setUp(() {
    db = memoryDb();
    settings = const StockSettings();
    products = ProductRepositoryImpl(db);
    sales = SalesRepositoryImpl(db, stockSettings: () => settings);
    purchases = PurchaseRepositoryImpl(db);
    tools = build();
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
    for (final (k, v) in p.rows) k: v,
  };

  Future<ProductEntity> stocked(
    String name, {
    double cost = 10,
    double price = 15,
    double qty = 10,
    ProductType type = ProductType.stock,
    String? barcode,
    String? unit = 'pcs',
    bool archived = false,
  }) async {
    final id = await products.addProduct(
      product(
        name,
        cost: cost,
        price: price,
        qty: qty,
        type: type,
        unit: unit,
      ).copyWith(barcode: barcode),
    );
    if (archived) {
      final p = (await products.getProduct(id))!;
      await products.updateProduct(p.copyWith(isArchived: true));
    }
    return (await products.getProduct(id))!;
  }

  group('specs', () {
    test('five write tools with plain schemas', () {
      expect(tools.map((t) => t.name), [
        'add_product',
        'update_product',
        'adjust_stock',
        'archive_product',
        'bulk_update_prices',
      ]);
      for (final t in tools) {
        expect(t.kind, AiToolKind.write);
        expect(t.spec.description, isNotEmpty);
        _checkSchema(t.spec.parameters, t.name);
      }
    });
  });

  group('add_product', () {
    final full = <String, Object?>{
      'name': 'Silk dupatta',
      'type': 'stock',
      'selling_price': 450,
      'cost_price': 300,
      'stock_qty': 12,
      'unit': 'pcs',
      'tax_rate': 5,
      'hsn_code': '5007',
      'barcode': '8901234567890',
      'low_stock_threshold': 3,
    };

    test('preview shows every field and nothing is saved', () async {
      final p = await preview('add_product', full);
      expect(p.title, 'Add product');
      expect(rowsOf(p), {
        'Name': 'Silk dupatta',
        'Type': 'Track stock',
        'Selling price': '₹450.00',
        'Cost price': '₹300.00',
        'Stock': '12 pcs',
        'Unit': 'pcs',
        'Low-stock alert at': '3 pcs',
        'GST rate': '5%',
        'HSN/SAC code': '5007',
        'Barcode': '8901234567890',
      });
      expect(p.warning, isNull);
      expect(await products.getProducts(), isEmpty);
    });

    test('run saves the product', () async {
      final r = await run('add_product', full);
      expect(r['added'], true);
      final all = await products.getProducts();
      expect(all, hasLength(1));
      final p = all.single;
      expect(p.name, 'Silk dupatta');
      expect(p.type, ProductType.stock);
      expect(p.sellingPrice, 450);
      expect(p.costPrice, 300);
      expect(p.stockQty, 12);
      expect(p.unit, 'pcs');
      expect(p.taxRate, 5);
      expect(p.hsnCode, '5007');
      expect(p.barcode, '8901234567890');
      expect(p.lowStockThreshold, 3);
      expect((r['product'] as Map)['id'], p.id);
      expect((r['product'] as Map)['stock'], 12);
    });

    test('a service needs no stock and saves with zero stock', () async {
      final args = {
        'name': 'Stitching',
        'type': 'service',
        'selling_price': 200,
        'cost_price': 0,
      };
      final p = await preview('add_product', args);
      expect(rowsOf(p)['Type'], 'Service');
      expect(rowsOf(p).containsKey('Stock'), isFalse);
      await run('add_product', args);
      final saved = (await products.getProducts()).single;
      expect(saved.type, ProductType.service);
      expect(saved.stockQty, 0);
      expect(saved.unit, isNull);
    });

    test('no_stock type is accepted', () async {
      await run('add_product', {
        'name': 'Loose thread',
        'type': 'no stock',
        'selling_price': 5,
        'cost_price': 2,
      });
      expect((await products.getProducts()).single.type, ProductType.nonStock);
    });

    test('explicit zero stock and cost are fine', () async {
      await run('add_product', {
        ...full,
        'stock_qty': 0,
        'cost_price': 0,
        'barcode': null,
      });
      final p = (await products.getProducts()).single;
      expect(p.stockQty, 0);
      expect(p.costPrice, 0);
    });

    test('asks for each missing required field', () async {
      Map<String, Object?> without(String key) => {...full}..remove(key);
      expect(
        () => preview('add_product', without('name')),
        toolError('Ask the user for the product name'),
      );
      expect(
        () => preview('add_product', without('type')),
        toolError('Ask the user whether Silk dupatta is a stock item'),
      );
      expect(
        () => preview('add_product', without('selling_price')),
        toolError('Ask the user for the selling price of Silk dupatta'),
      );
      expect(
        () => preview('add_product', without('cost_price')),
        toolError('Ask the user for the cost price of Silk dupatta'),
      );
      expect(
        () => preview('add_product', without('stock_qty')),
        toolError('Ask the user how many Silk dupatta they have in stock'),
      );
      expect(
        () => run('add_product', without('selling_price')),
        toolError('Ask the user'),
      );
      expect(await products.getProducts(), isEmpty);
    });

    test('blank strings count as missing', () async {
      expect(
        () => preview('add_product', {...full, 'name': '  '}),
        toolError('Ask the user for the product name'),
      );
    });

    test('duplicate name (any case) is refused', () async {
      await stocked('Silk Dupatta');
      expect(
        () => preview('add_product', {...full, 'name': ' silk dupatta '}),
        toolError('already exists'),
      );
    });

    test('an archived product with the same name does not block', () async {
      await stocked('Silk dupatta', archived: true);
      await run('add_product', {...full, 'barcode': null});
      expect(await products.getProducts(), hasLength(1));
    });

    test('duplicate barcode is refused', () async {
      await stocked('Cotton kurta', barcode: '8901234567890');
      expect(
        () => preview('add_product', full),
        toolError('already used by Cotton kurta'),
      );
    });

    test('format checks like the form', () async {
      expect(
        () => preview('add_product', {...full, 'tax_rate': 7}),
        toolError('tax_rate must be one of 0, 5, 12, 18, 28'),
      );
      expect(
        () => preview('add_product', {...full, 'hsn_code': '12'}),
        toolError('4 to 8 digits'),
      );
      expect(
        () => preview('add_product', {...full, 'hsn_code': '12AB34'}),
        toolError('4 to 8 digits'),
      );
      expect(
        () => preview('add_product', {...full, 'selling_price': -1}),
        toolError('cannot be negative'),
      );
      expect(
        () => preview('add_product', {...full, 'cost_price': -1}),
        toolError('cannot be negative'),
      );
      expect(
        () => preview('add_product', {...full, 'stock_qty': -2}),
        toolError('stock_qty cannot be negative'),
      );
      expect(
        () => preview('add_product', {...full, 'low_stock_threshold': -2}),
        toolError('cannot be negative'),
      );
      expect(
        () => preview('add_product', {...full, 'type': 'gadget'}),
        toolError('type must be one of'),
      );
      expect(
        () => preview('add_product', {...full, 'selling_price': 'lots'}),
        toolError('must be a number'),
      );
    });

    test('name, barcode and unit keep the form\'s length limits', () async {
      expect(
        () => preview('add_product', {...full, 'name': 'a' * 81}),
        toolError('name can be at most 80 characters'),
      );
      expect(
        () => preview('add_product', {...full, 'barcode': '1' * 65}),
        toolError('barcode can be at most 64 characters'),
      );
      expect(
        () => preview('add_product', {...full, 'unit': 'u' * 13}),
        toolError('unit can be at most 12 characters'),
      );
      final pv = await preview('add_product', {
        ...full,
        'name': 'a' * 80,
        'barcode': '1' * 64,
        'unit': 'u' * 12,
      });
      expect(rowsOf(pv)['Name'], 'a' * 80);
      expect(await products.getProducts(), isEmpty);
    });

    test('stock fields on a service are refused', () async {
      expect(
        () => preview('add_product', {
          'name': 'Stitching',
          'type': 'service',
          'selling_price': 200,
          'cost_price': 0,
          'stock_qty': 5,
        }),
        toolError('has no stock'),
      );
      expect(
        () => preview('add_product', {
          'name': 'Stitching',
          'type': 'service',
          'selling_price': 200,
          'cost_price': 0,
          'unit': 'hr',
        }),
        toolError('has no stock'),
      );
    });

    test('warns when selling below cost', () async {
      final p = await preview('add_product', {...full, 'selling_price': 200});
      expect(p.warning, 'Silk dupatta sells for less than it costs');
    });

    test('labels come from ProductToolLabels', () async {
      tools = build(
        labels: ProductToolLabels(
          addProduct: 'Produkt',
          name: 'N',
          type: 'T',
          typeStock: 'S',
          qtyWithUnit: (q, u) => '$u:$q',
        ),
      );
      final p = await preview('add_product', full);
      expect(p.title, 'Produkt');
      expect(rowsOf(p)['N'], 'Silk dupatta');
      expect(rowsOf(p)['T'], 'S');
      expect(rowsOf(p)['Stock'], 'pcs:12');
    });
  });

  group('update_product', () {
    test('preview shows old -> new for changed fields only', () async {
      final p = await stocked('Kurta', cost: 200, price: 350);
      final pv = await preview('update_product', {
        'product_id': p.id,
        'selling_price': 400,
        'cost_price': 200, // unchanged
        'tax_rate': 12,
      });
      expect(pv.title, 'Edit product');
      expect(rowsOf(pv), {
        'Product': 'Kurta',
        'Selling price': '₹350.00 → ₹400.00',
        'GST rate': '0% → 12%',
      });
      expect((await products.getProduct(p.id!))!.sellingPrice, 350);
    });

    test('run saves the changes and keeps stock', () async {
      final p = await stocked('Kurta', cost: 200, price: 350, qty: 7);
      final r = await run('update_product', {
        'product_id': p.id,
        'name': 'Cotton kurta',
        'selling_price': 400,
        'hsn_code': '6211',
        'barcode': '123456',
        'low_stock_threshold': 2,
        'unit': 'set',
      });
      expect(r['updated'], true);
      expect(r['changed_fields'], 6);
      final saved = (await products.getProduct(p.id!))!;
      expect(saved.name, 'Cotton kurta');
      expect(saved.sellingPrice, 400);
      expect(saved.costPrice, 200);
      expect(saved.hsnCode, '6211');
      expect(saved.barcode, '123456');
      expect(saved.lowStockThreshold, 2);
      expect(saved.unit, 'set');
      expect(saved.stockQty, 7);
    });

    test('clear empties optional fields', () async {
      final p = await stocked('Kurta', barcode: '999');
      final pv = await preview('update_product', {
        'product_id': p.id,
        'clear': ['barcode', 'unit'],
      });
      expect(rowsOf(pv)['Barcode'], '999 → None');
      expect(rowsOf(pv)['Unit'], 'pcs → None');
      await run('update_product', {
        'product_id': p.id,
        'clear': ['barcode', 'unit'],
      });
      final saved = (await products.getProduct(p.id!))!;
      expect(saved.barcode, isNull);
      expect(saved.unit, isNull);
    });

    test('type change is shown', () async {
      final p = await stocked('Alteration');
      final pv = await preview('update_product', {
        'product_id': p.id,
        'type': 'service',
      });
      expect(rowsOf(pv)['Type'], 'Track stock → Service');
      await run('update_product', {'product_id': p.id, 'type': 'service'});
      expect((await products.getProduct(p.id!))!.type, ProductType.service);
    });

    test('refuses when nothing changes', () async {
      final p = await stocked('Kurta', price: 350);
      expect(
        () => preview('update_product', {
          'product_id': p.id,
          'selling_price': 350,
        }),
        toolError('Nothing changes'),
      );
      expect(
        () => preview('update_product', {'product_id': p.id}),
        toolError('Nothing changes'),
      );
    });

    test('needs a valid, active product', () async {
      expect(
        () => preview('update_product', {'selling_price': 5}),
        toolError('product_id is required'),
      );
      expect(
        () => preview('update_product', {'product_id': 99, 'selling_price': 5}),
        toolError('No product with id 99'),
      );
      final gone = await stocked('Old', archived: true);
      expect(
        () => preview('update_product', {
          'product_id': gone.id,
          'selling_price': 5,
        }),
        toolError('archived'),
      );
    });

    test('name and barcode stay unique', () async {
      await stocked('Saree', barcode: '111');
      final p = await stocked('Kurta');
      expect(
        () => preview('update_product', {'product_id': p.id, 'name': 'SAREE'}),
        toolError('already exists'),
      );
      expect(
        () => preview('update_product', {'product_id': p.id, 'barcode': '111'}),
        toolError('already used by Saree'),
      );
    });

    test('renaming only the case is allowed', () async {
      final p = await stocked('kurta');
      await run('update_product', {'product_id': p.id, 'name': 'Kurta'});
      expect((await products.getProduct(p.id!))!.name, 'Kurta');
    });

    test('format checks and stock-only fields', () async {
      final p = await stocked('Kurta');
      final s = await stocked(
        'Stitching',
        type: ProductType.service,
        unit: null,
      );
      expect(
        () => preview('update_product', {'product_id': p.id, 'tax_rate': 3}),
        toolError('tax_rate must be one of'),
      );
      expect(
        () => preview('update_product', {'product_id': p.id, 'hsn_code': 'x'}),
        toolError('4 to 8 digits'),
      );
      expect(
        () => preview('update_product', {'product_id': p.id, 'cost_price': -3}),
        toolError('cannot be negative'),
      );
      expect(
        () => preview('update_product', {'product_id': s.id, 'unit': 'hr'}),
        toolError('does not track stock'),
      );
      expect(
        () => preview('update_product', {
          'product_id': p.id,
          'barcode': '5',
          'clear': ['barcode'],
        }),
        toolError('both set and cleared'),
      );
      expect(
        () => preview('update_product', {
          'product_id': p.id,
          'clear': ['name'],
        }),
        toolError('clear can only hold'),
      );
      expect(
        () => preview('update_product', {'product_id': p.id, 'name': 'k' * 81}),
        toolError('name can be at most 80 characters'),
      );
      expect(
        () => preview('update_product', {
          'product_id': p.id,
          'barcode': '9' * 65,
        }),
        toolError('barcode can be at most 64 characters'),
      );
      expect(
        () => preview('update_product', {'product_id': p.id, 'unit': 'x' * 13}),
        toolError('unit can be at most 12 characters'),
      );
      expect((await products.getProduct(p.id!))!.name, 'Kurta');
    });

    test('warns when a price change sells below cost', () async {
      final p = await stocked('Kurta', cost: 200, price: 350);
      final pv = await preview('update_product', {
        'product_id': p.id,
        'selling_price': 150,
      });
      expect(pv.warning, 'Kurta sells for less than it costs');
    });
  });

  group('adjust_stock', () {
    test('change adds stock', () async {
      final p = await stocked('Kurta', qty: 10);
      final pv = await preview('adjust_stock', {
        'product_id': p.id,
        'change': 5,
        'reason': 'New delivery',
      });
      expect(pv.title, 'Adjust stock');
      expect(rowsOf(pv), {
        'Product': 'Kurta',
        'Change': '+5 pcs',
        'Stock': '10 → 15 pcs',
        'Reason': 'New delivery',
      });
      expect(pv.warning, isNull);
      expect((await products.getProduct(p.id!))!.stockQty, 10);

      final r = await run('adjust_stock', {'product_id': p.id, 'change': 5});
      expect(r['old_stock'], 10);
      expect(r['new_stock'], 15);
      expect(r['change'], 5);
      expect((await products.getProduct(p.id!))!.stockQty, 15);
    });

    test('negative change warns below zero', () async {
      final p = await stocked('Kurta', qty: 2);
      final pv = await preview('adjust_stock', {
        'product_id': p.id,
        'change': -3,
      });
      expect(rowsOf(pv)['Change'], '−3 pcs');
      expect(rowsOf(pv)['Stock'], '2 → -1 pcs');
      expect(pv.warning, 'Kurta will go below zero');
      final r = await run('adjust_stock', {'product_id': p.id, 'change': -3});
      expect(r['below_zero'], true);
      expect((await products.getProduct(p.id!))!.stockQty, -1);
    });

    test('set_to sets the count from the latest stock', () async {
      final p = await stocked('Kurta', qty: 10);
      final pv = await preview('adjust_stock', {
        'product_id': p.id,
        'set_to': 4,
      });
      expect(rowsOf(pv)['Change'], '−6 pcs');
      // Stock moves between preview and confirm: set_to still wins.
      await products.adjustStock(p.id!, 2);
      final r = await run('adjust_stock', {'product_id': p.id, 'set_to': 4});
      expect(r['old_stock'], 12);
      expect((await products.getProduct(p.id!))!.stockQty, 4);
    });

    test('asks how many when neither is given', () async {
      final p = await stocked('Kurta');
      expect(
        () => preview('adjust_stock', {'product_id': p.id}),
        toolError('Ask the user how many Kurta to add or remove'),
      );
    });

    test('refuses bad input', () async {
      final p = await stocked('Kurta', qty: 10);
      final s = await stocked('Stitching', type: ProductType.service);
      expect(
        () => preview('adjust_stock', {
          'product_id': p.id,
          'change': 1,
          'set_to': 3,
        }),
        toolError('not both'),
      );
      expect(
        () => preview('adjust_stock', {'product_id': p.id, 'set_to': -1}),
        toolError('set_to cannot be negative'),
      );
      expect(
        () => preview('adjust_stock', {'product_id': p.id, 'set_to': 10}),
        toolError('Nothing changes'),
      );
      expect(
        () => preview('adjust_stock', {'product_id': p.id, 'change': 0}),
        toolError('Nothing changes'),
      );
      expect(
        () => preview('adjust_stock', {'product_id': s.id, 'change': 1}),
        toolError('does not track stock'),
      );
      expect(
        () => preview('adjust_stock', {'change': 1}),
        toolError('product_id is required'),
      );
      expect(
        () => run('adjust_stock', {'product_id': s.id, 'change': 1}),
        toolError('does not track stock'),
      );
      expect((await products.getProduct(p.id!))!.stockQty, 10);
    });
  });

  group('archive_product', () {
    test('never used: deleted for good', () async {
      final p = await stocked('Kurta', qty: 3);
      final pv = await preview('archive_product', {'product_id': p.id});
      expect(pv.title, 'Delete product');
      expect(rowsOf(pv), {
        'Product': 'Kurta',
        'Stock': '3 pcs',
        'What happens': 'Deleted for good (never used in a sale or purchase)',
      });
      expect(await products.getProduct(p.id!), isNotNull);
      final r = await run('archive_product', {'product_id': p.id});
      expect(r['result'], 'deleted');
      expect(await products.getProduct(p.id!), isNull);
    });

    test('used in a sale: archived', () async {
      final p = await stocked('Kurta', qty: 3);
      await sales.addSale(saleOf([line(p, p.id!, 1)]));
      final pv = await preview('archive_product', {'product_id': p.id});
      expect(pv.title, 'Archive product');
      expect(
        rowsOf(pv)['What happens'],
        'Archived: hidden from the catalogue, past records keep it',
      );
      final r = await run('archive_product', {'product_id': p.id});
      expect(r['result'], 'archived');
      final saved = await products.getProduct(p.id!);
      expect(saved!.isArchived, isTrue);
      expect(await products.getProducts(), isEmpty);
    });

    test('used in a purchase: archived', () async {
      final p = await stocked('Kurta', qty: 3);
      await purchases.addPurchase(
        Purchase(
          timestamp: t0,
          items: [
            PurchaseItem(
              productId: p.id,
              name: 'Kurta',
              quantity: 2,
              unitCost: 10,
            ),
          ],
        ),
      );
      final pv = await preview('archive_product', {'product_id': p.id});
      expect(pv.title, 'Archive product');
      final r = await run('archive_product', {'product_id': p.id});
      expect(r['result'], 'archived');
    });

    test('without purchases it says delete or archive', () async {
      tools = build(withPurchases: false);
      final p = await stocked('Stitching', type: ProductType.service);
      final pv = await preview('archive_product', {'product_id': p.id});
      expect(
        rowsOf(pv)['What happens'],
        'Deleted, or archived if a purchase uses it',
      );
      expect(rowsOf(pv).containsKey('Stock'), isFalse);
    });

    test('refuses unknown or archived products', () async {
      expect(
        () => preview('archive_product', {'product_id': 42}),
        toolError('No product with id 42'),
      );
      final gone = await stocked('Old', archived: true);
      expect(
        () => preview('archive_product', {'product_id': gone.id}),
        toolError('archived'),
      );
      expect(
        () => preview('archive_product', {}),
        toolError('product_id is required'),
      );
    });
  });

  group('bulk_update_prices', () {
    test('percent on name_contains, preview then run', () async {
      final a = await stocked('Silk saree', price: 1000, cost: 700);
      final b = await stocked('Cotton saree', price: 450, cost: 300);
      final c = await stocked('Kurta', price: 350);
      final args = {
        'name_contains': 'SAREE',
        'field': 'selling_price',
        'percent': 10,
      };
      final pv = await preview('bulk_update_prices', args);
      expect(pv.title, 'Change prices');
      expect(pv.rows, [
        ('Price', 'Selling price'),
        ('Change', '+10%'),
        ('Products', '2'),
        ('Cotton saree', '₹450.00 → ₹495.00'),
        ('Silk saree', '₹1000.00 → ₹1100.00'),
      ]);
      expect((await products.getProduct(a.id!))!.sellingPrice, 1000);

      final r = await run('bulk_update_prices', args);
      expect(r['updated'], 2);
      expect((await products.getProduct(a.id!))!.sellingPrice, 1100);
      expect((await products.getProduct(b.id!))!.sellingPrice, 495);
      expect((await products.getProduct(c.id!))!.sellingPrice, 350);
      expect((await products.getProduct(a.id!))!.costPrice, 700);
    });

    test('amount on cost price by ids, with rounding', () async {
      final a = await stocked('A', cost: 101);
      final b = await stocked('B', cost: 47);
      final pv = await preview('bulk_update_prices', {
        'product_ids': [a.id, '${b.id}'],
        'field': 'cost_price',
        'amount': -3,
        'round_to': 5,
      });
      expect(rowsOf(pv)['Change'], '−₹3.00');
      expect(rowsOf(pv)['Round to'], '₹5.00');
      expect(rowsOf(pv)['A'], '₹101.00 → ₹100.00');
      expect(rowsOf(pv)['B'], '₹47.00 → ₹45.00');
      await run('bulk_update_prices', {
        'product_ids': [a.id, b.id],
        'field': 'cost_price',
        'amount': -3,
        'round_to': 5,
      });
      expect((await products.getProduct(a.id!))!.costPrice, 100);
      expect((await products.getProduct(b.id!))!.costPrice, 45);
    });

    test('ids and name_contains together must both match', () async {
      final a = await stocked('Silk saree', price: 100);
      final b = await stocked('Kurta', price: 100);
      final pv = await preview('bulk_update_prices', {
        'product_ids': [a.id, b.id],
        'name_contains': 'saree',
        'field': 'selling_price',
        'amount': 10,
      });
      expect(rowsOf(pv)['Products'], '1');
      expect(rowsOf(pv).containsKey('Kurta'), isFalse);
    });

    test('all_products changes the whole catalogue', () async {
      // More than search_products returns, so ids could not cover them.
      for (var i = 0; i < 12; i++) {
        await stocked('P${i.toString().padLeft(2, '0')}', price: 100);
      }
      final gone = await stocked('Old', price: 100, archived: true);
      final args = {
        'all_products': true,
        'field': 'selling_price',
        'percent': 10,
      };
      final pv = await preview('bulk_update_prices', args);
      expect(rowsOf(pv)['Products'], '12');
      final r = await run('bulk_update_prices', args);
      expect(r['updated'], 12);
      for (final p in await products.getProducts()) {
        expect(p.sellingPrice, 110);
      }
      expect((await products.getProduct(gone.id!))!.sellingPrice, 100);

      // Also as text.
      final pv2 = await preview('bulk_update_prices', {
        ...args,
        'all_products': 'true',
      });
      expect(rowsOf(pv2)['Products'], '12');
    });

    test('all_products stands alone', () async {
      final a = await stocked('Saree', price: 100);
      expect(
        () => preview('bulk_update_prices', {
          'all_products': true,
          'name_contains': 'saree',
          'field': 'selling_price',
          'percent': 5,
        }),
        toolError('all_products=true alone'),
      );
      expect(
        () => preview('bulk_update_prices', {
          'all_products': true,
          'product_ids': [a.id],
          'field': 'selling_price',
          'percent': 5,
        }),
        toolError('all_products=true alone'),
      );
      expect(
        () => preview('bulk_update_prices', {
          'all_products': false,
          'field': 'selling_price',
          'percent': 5,
        }),
        toolError('Ask the user which products'),
      );
      expect(
        () => preview('bulk_update_prices', {
          'all_products': 'maybe',
          'field': 'selling_price',
          'percent': 5,
        }),
        toolError('all_products must be true or false'),
      );
      expect(
        tool('bulk_update_prices').spec.description,
        contains('If the user says all products, pass all_products=true'),
      );
      expect((await products.getProduct(a.id!))!.sellingPrice, 100);
    });

    test('caps the rows and says how many more', () async {
      for (var i = 0; i < 13; i++) {
        await stocked('Item ${i.toString().padLeft(2, '0')}', price: 100);
      }
      final pv = await preview('bulk_update_prices', {
        'name_contains': 'item',
        'field': 'selling_price',
        'percent': 5,
      });
      final productRows = pv.rows.where((r) => r.$1.startsWith('Item'));
      expect(productRows, hasLength(BulkUpdatePricesTool.previewRows));
      expect(pv.rows.last, ('+3 more', ''));
      expect(rowsOf(pv)['Products'], '13');
      final r = await run('bulk_update_prices', {
        'name_contains': 'item',
        'field': 'selling_price',
        'percent': 5,
      });
      expect(r['updated'], 13);
      for (final p in await products.getProducts()) {
        expect(p.sellingPrice, 105);
      }
    });

    test('products whose price would not change are skipped', () async {
      final a = await stocked('A', price: 100);
      final b = await stocked('B', price: 101);
      final pv = await preview('bulk_update_prices', {
        'product_ids': [a.id, b.id],
        'field': 'selling_price',
        'amount': 1,
        'round_to': 10,
      });
      // A: 101 -> 100 (no change); B: 102 -> 100.
      expect(rowsOf(pv)['Products'], '1');
      expect(rowsOf(pv)['B'], '₹101.00 → ₹100.00');
    });

    test('asks for what is missing', () async {
      await stocked('Saree');
      expect(
        () => preview('bulk_update_prices', {
          'field': 'selling_price',
          'percent': 5,
        }),
        toolError('Ask the user which products'),
      );
      expect(
        () => preview('bulk_update_prices', {
          'name_contains': 'saree',
          'percent': 5,
        }),
        toolError('Ask the user whether to change the selling price or'),
      );
      expect(
        () => preview('bulk_update_prices', {
          'name_contains': 'saree',
          'field': 'selling_price',
        }),
        toolError('Ask the user how much'),
      );
    });

    test('refuses bad input', () async {
      final a = await stocked('Saree', price: 10);
      final base = {'name_contains': 'saree', 'field': 'selling_price'};
      expect(
        () =>
            preview('bulk_update_prices', {...base, 'percent': 5, 'amount': 2}),
        toolError('not both'),
      );
      expect(
        () => preview('bulk_update_prices', {...base, 'percent': 0}),
        toolError('changes nothing'),
      );
      expect(
        () => preview('bulk_update_prices', {
          ...base,
          'percent': 5,
          'round_to': 0,
        }),
        toolError('round_to must be more than 0'),
      );
      expect(
        () => preview('bulk_update_prices', {...base, 'amount': -11}),
        toolError('below zero'),
      );
      expect(
        () => preview('bulk_update_prices', {
          ...base,
          'name_contains': 'lehenga',
          'percent': 5,
        }),
        toolError('No products match "lehenga"'),
      );
      expect(
        () => preview('bulk_update_prices', {
          'product_ids': [a.id, 77],
          'field': 'selling_price',
          'percent': 5,
        }),
        toolError('No product with id 77'),
      );
      expect(
        () => preview('bulk_update_prices', {
          ...base,
          'field': 'mrp',
          'percent': 5,
        }),
        toolError('field must be one of'),
      );
      expect(
        () => preview('bulk_update_prices', {...base, 'amount': 0.001}),
        toolError('Nothing changes'),
      );
      expect((await products.getProduct(a.id!))!.sellingPrice, 10);
    });

    test('archived products are not touched', () async {
      final gone = await stocked('Old saree', price: 100, archived: true);
      expect(
        () => preview('bulk_update_prices', {
          'name_contains': 'saree',
          'field': 'selling_price',
          'percent': 5,
        }),
        toolError('No products match'),
      );
      expect((await products.getProduct(gone.id!))!.sellingPrice, 100);
    });

    test('warns when a new selling price is below cost', () async {
      await stocked('Saree', price: 100, cost: 90);
      final pv = await preview('bulk_update_prices', {
        'name_contains': 'saree',
        'field': 'selling_price',
        'percent': -20,
      });
      expect(rowsOf(pv)['Change'], '−20%');
      expect(pv.warning, 'Saree sells for less than it costs');
    });
  });
}
