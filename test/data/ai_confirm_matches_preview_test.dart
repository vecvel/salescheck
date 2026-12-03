import 'package:flutter_test/flutter_test.dart';
import 'package:salescheck_ai/salescheck_ai.dart';
import 'package:vecvel_daily_sales/data/ai/shop_tools.dart';
import 'package:vecvel_daily_sales/data/datasources/local/app_database.dart';
import 'package:vecvel_daily_sales/data/repositories/customer_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/payment_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/product_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/purchase_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/sales_repository_impl.dart';
import 'package:vecvel_daily_sales/domain/entities/stock_settings.dart';

import 'test_helpers.dart';

/// Wednesday 18 March 2026, midday.
final DateTime clock = DateTime(2026, 3, 18, 12);

String rupees(double v) => '₹${v.toStringAsFixed(2)}';

/// Answers with scripted replies and records every request.
class ScriptedModel implements AiChatModel {
  final List<AiReply> replies;
  final List<AiChatRequest> requests = [];
  ScriptedModel(this.replies);

  @override
  Future<AiReply> complete(AiChatRequest request) async {
    requests.add(request);
    return replies.removeAt(0);
  }

  @override
  Future<List<String>> listModels() async => const [];
}

AiReply calls(List<AiToolCall> c) =>
    AiReply(text: '', toolCalls: c, finish: AiFinish.toolCalls);

void main() {
  late AppDatabase db;
  late ProductRepositoryImpl products;
  late PurchaseRepositoryImpl purchases;
  late List<AiTool> tools;
  const settings = StockSettings();

  setUp(() {
    db = memoryDb();
    products = ProductRepositoryImpl(db);
    purchases = PurchaseRepositoryImpl(db);
    tools = buildShopTools(
      sales: SalesRepositoryImpl(db, stockSettings: () => settings),
      customers: CustomerRepositoryImpl(db),
      products: products,
      payments: PaymentRepositoryImpl(db),
      stockSettings: () => settings,
      formatMoney: rupees,
      now: () => clock,
      purchases: purchases,
    );
  });
  tearDown(() => db.close());

  Map<String?, Object?> results(ScriptedModel model) => {
    for (final m in model.requests.last.messages)
      if (m.role == AiRole.tool) m.toolCallId: m.result,
  };

  const addParleG = AiToolCall(
    id: 'p',
    name: 'add_product',
    arguments: {
      'name': 'Parle-G',
      'type': 'stock',
      'selling_price': 10,
      'cost_price': 8,
      'stock_qty': 0,
    },
  );
  const buyParleG = AiToolCall(
    id: 'b',
    name: 'add_purchase',
    arguments: {
      'items': [
        {'name': 'Parle-G', 'quantity': 100, 'unit_cost': 7},
      ],
      'payment_type': 'cash',
    },
  );

  test('a purchase previewed before its product existed is not saved '
      'with stock and cost changes the card never showed', () async {
    final model = ScriptedModel([
      calls([addParleG, buyParleG]),
      const AiReply(text: 'Product added; the purchase needs a new look.'),
    ]);
    final engine = AiEngine(model: model, tools: tools);

    final turn = await engine.send('Add Parle-G and buy 100 at 7');
    expect(turn.proposals.map((p) => p.call.name), [
      'add_product',
      'add_purchase',
    ]);
    final card = turn.proposals.last.preview;
    expect(card.warning, contains('Parle-G'));
    expect(card.rows.map((r) => r.$1), isNot(contains('Parle-G stock')));

    await engine.approveAll();

    // The product was added as confirmed...
    final saved = (await products.getProducts()).single;
    expect(saved.name, 'Parle-G');
    // ...but the purchase did not run, so stock and cost are as added.
    expect(saved.stockQty, 0);
    expect(saved.costPrice, 8);
    expect(await purchases.getPurchases(), isEmpty);
    final r = results(model);
    expect((r['p'] as Map)['status'], 'done');
    expect(r['b'], AiEngine.changedResult);
  });

  test('a single confirmed write still saves', () async {
    final model = ScriptedModel([
      calls([buyParleG]),
      const AiReply(text: 'Purchase saved.'),
    ]);
    final engine = AiEngine(model: model, tools: tools);

    await engine.send('Buy 100 Parle-G at 7');
    await engine.approveAll();

    final saved = await purchases.getPurchases();
    expect(saved, hasLength(1));
    expect(saved.single.items.single.name, 'Parle-G');
    expect(saved.single.items.single.quantity, 100);
    expect((results(model)['b'] as Map)['status'], 'done');
  });
}
