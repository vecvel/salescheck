import 'package:flutter_test/flutter_test.dart';
import 'package:salescheck_ai/salescheck_ai.dart';
import 'package:vecvel_daily_sales/data/ai/tool_router.dart';

/// A stand-in tool with a name; enough for routing.
class NamedTool extends AiTool {
  final String id;
  final AiToolKind toolKind;
  final List<Map<String, Object?>> runs = [];
  NamedTool(this.id, {this.toolKind = AiToolKind.read});

  @override
  AiToolSpec get spec => AiToolSpec(name: id, description: 'Tool $id.');

  @override
  AiToolKind get kind => toolKind;

  @override
  Future<Object?> run(Map<String, Object?> args) async {
    runs.add(args);
    return {'ok': id};
  }

  @override
  Future<AiPreview> preview(Map<String, Object?> args) async =>
      AiPreview(title: id);
}

/// Answers from a script and records each request.
class ScriptedModel implements AiChatModel {
  final List<AiReply Function(AiChatRequest)> steps;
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

const _schemaKeys = {
  'type',
  'properties',
  'required',
  'description',
  'enum',
  'items',
};

void _checkSchema(Object? node) {
  if (node is! Map) return;
  for (final key in node.keys) {
    expect(_schemaKeys, contains(key));
  }
  final props = node['properties'];
  if (props is Map) props.values.forEach(_checkSchema);
  _checkSchema(node['items']);
}

void main() {
  const router = ToolRouter();

  /// Every tool the router knows, plus one it does not.
  final allNames = [
    ...ToolRouter.core.where((n) => n != ToolRouter.moreToolsName),
    for (final names in ToolRouter.areas.values) ...names,
    'future_tool',
  ];
  List<AiTool> registered([List<String>? names]) =>
      router.withMoreTools([for (final n in names ?? allNames) NamedTool(n)]);

  Set<String> offered(List<AiMessage> history, [List<AiTool>? tools]) => {
    for (final t in router.select(history, tools ?? registered())) t.name,
  };

  Set<String> areasOf(String text) => ToolRouter.matchAreas(text);

  final coreNames = {...ToolRouter.core, 'future_tool'};
  Set<String> withAreas(List<String> areas) => {
    ...coreNames,
    for (final a in areas) ...ToolRouter.areas[a]!,
  };

  group('core', () {
    test('a plain question offers only the core tools and unknown ones', () {
      expect(offered([const AiMessage.user('Who owes me money?')]), coreNames);
      expect(offered([const AiMessage.user('aaj kitni sale hui?')]), coreNames);
      expect(offered(const []), coreNames);
    });

    test('the core list is what the brief says', () {
      expect(ToolRouter.core, [
        'find_customer',
        'customer_details',
        'customers_with_dues',
        'add_customer',
        'record_payment',
        'add_sale',
        'search_products',
        'low_stock_products',
        'sales_summary',
        'recent_sales',
        'app_help',
        'more_tools',
      ]);
      expect(ToolRouter.areas, {
        'products': [
          'add_product',
          'update_product',
          'adjust_stock',
          'archive_product',
          'bulk_update_prices',
        ],
        'reports': ['sales_report', 'export_data'],
        'business': ['get_business_profile', 'update_business_profile'],
        'records': [
          'update_customer',
          'list_purchases',
          'add_purchase',
          'list_expenses',
          'add_expense',
        ],
      });
    });

    test('tools that are not registered are skipped', () {
      final few = registered(['find_customer', 'add_sale', 'add_product']);
      expect(offered([const AiMessage.user('add a new product')], few), {
        'find_customer',
        'add_sale',
        'add_product',
        'more_tools',
      });
      expect(offered([const AiMessage.user('hi')], few), {
        'find_customer',
        'add_sale',
        'more_tools',
      });
    });

    test('keeps the registration order', () {
      final tools = registered();
      final picked = router.select([
        const AiMessage.user('export a pdf report of expenses'),
      ], tools);
      final order = [for (final t in tools) t.name];
      final names = [for (final t in picked) t.name];
      expect(names, [
        for (final n in order)
          if (names.contains(n)) n,
      ]);
    });

    test('withMoreTools adds more_tools once', () {
      final once = router.withMoreTools([NamedTool('find_customer')]);
      expect(once.map((t) => t.name), ['find_customer', 'more_tools']);
      final twice = router.withMoreTools(once);
      expect(twice.map((t) => t.name), ['find_customer', 'more_tools']);
    });
  });

  group('keywords', () {
    test('English', () {
      expect(areasOf('Add a new product called Silk dupatta'), {'products'});
      expect(areasOf('Update the stock of kurtas'), {'products'});
      expect(areasOf('Raise all prices by 10%'), {'products'});
      expect(areasOf('Archive the old scarf'), {'products'});
      expect(areasOf('Send me a PDF report for October'), {'reports'});
      expect(areasOf('export sales to excel'), {'reports'});
      expect(areasOf('Change my shop name'), {'business'});
      expect(areasOf('what is my GSTIN on the bill?'), {'business'});
      expect(areasOf('I bought 20 kurtas from the supplier'), {'records'});
      expect(areasOf('Add an expense of 500 for rent'), {'records'});
      expect(areasOf('Purchases this month?'), {'records'});
      expect(areasOf('Edit customer Ritu\'s phone'), {'records'});
    });

    test('whole words only', () {
      expect(areasOf('What is the current due?'), isEmpty); // not "rent"
      expect(areasOf('Reproduce that'), isEmpty); // not "product"
      expect(areasOf('Products and expenses'), {'products', 'records'});
      expect(areasOf('EXPORTED?'), {'reports'});
    });

    test('Hindi', () {
      expect(areasOf('नया प्रोडक्ट जोड़ो'), {'products'});
      expect(areasOf('कुर्ते का स्टॉक 20 कर दो'), {'products'});
      expect(areasOf('सबका दाम 10% बढ़ाओ'), {'products'});
      expect(areasOf('अक्टूबर की रिपोर्ट भेजो'), {'reports'});
      expect(areasOf('पूरा हिसाब पीडीएफ में दो'), {'reports'});
      // "नाम बदल" may be a customer too: both areas are offered.
      expect(areasOf('मेरी दुकान का नाम बदलो'), {'business', 'records'});
      expect(areasOf('दुकान का जीएसटी नंबर'), {'business'});
      expect(areasOf('आज 500 का खर्च हुआ'), {'records'});
      expect(areasOf('सप्लायर से माल खरीदा'), {'records', 'products'});
      expect(areasOf('किराया 8000 दिया'), {'records'});
    });

    test('Hindi spelled with or without nukta', () {
      // ख़र्च written as one letter, and as ख + nukta.
      expect(areasOf('आज का ख़र्च'), {'records'});
      expect(areasOf('आज का ख़र्च'), {'records'});
      expect(areasOf('आज का खर्च'), {'records'});
    });

    test('common Hindi words are not keywords', () {
      expect(areasOf('मुझे पता नहीं'), isEmpty);
      expect(areasOf('क्या आपको मालूम है रितु ने कितना दिया?'), isEmpty);
      expect(areasOf('लोगों ने कितना उधार लिया?'), isEmpty);
    });

    test('Bengali', () {
      expect(areasOf('নতুন পণ্য যোগ করো'), {'products'});
      expect(areasOf('শাড়ির দামটা বাড়াও'), {'products'});
      expect(areasOf('স্টকে কত আছে?'), {'products'});
      expect(areasOf('এই মাসের রিপোর্ট দাও'), {'reports'});
      expect(areasOf('দোকানের ঠিকানা বদলাও'), {'business'});
      expect(areasOf('আজকের খরচ কত?'), {'records'});
      expect(areasOf('দোকান ভাড়া দিয়েছি'), {'business', 'records'});
    });

    test('Assamese', () {
      expect(areasOf('নতুন সামগ্ৰী যোগ কৰক'), {'products'});
      expect(areasOf('ষ্টক কিমান আছে?'), {'products'});
      expect(areasOf('এই মাহৰ হিচাপ দিয়ক'), {'reports'});
      expect(areasOf('ৰিপোৰ্টখন পঠিয়াওক'), {'reports'});
      expect(areasOf('মোৰ ব্যৱসায়ৰ নাম সলনি কৰক'), {'business', 'records'});
      expect(areasOf('দোকানৰ ঠিকনা'), {'business'});
      expect(areasOf('আজিৰ খৰচ লিখক'), {'records'});
      expect(areasOf('দৰমহা দিলোঁ'), {'records'});
    });

    test('Hinglish and romanised forms', () {
      expect(areasOf('naya maal add karo'), {'products'});
      expect(areasOf('kurta ka daam badhao'), {'products'});
      expect(areasOf('saare samaan ki keemat 10% badhao'), {'products'});
      expect(areasOf('pichle mahine ka hisaab bhejo'), {'reports'});
      expect(areasOf('report pdf mein do'), {'reports'});
      expect(areasOf('dukaan ka naam badlo'), {'business', 'records'});
      expect(areasOf('aaj 300 ka kharcha hua'), {'records'});
      expect(areasOf('supplier se kharida'), {'records'});
      expect(areasOf('ajker khoroch koto?'), {'records'});
      expect(areasOf('dokan er hishab dao'), {'business', 'reports'});
    });

    test('Hinglish shop phrases reach the business tools', () {
      // "naam badlo" may be a customer too, so records stays offered and
      // the model picks between the shop and a customer.
      expect(areasOf('dukaan ka naam badlo'), {'business', 'records'});
      expect(areasOf('shop ka naam badlo'), {'business', 'records'});
      expect(areasOf('store ka naam change karo'), {'business', 'records'});
      expect(areasOf('apni shop ka address'), {'business'});
      expect(areasOf('meri shop ki details dikhao'), {'business'});
      expect(areasOf('mera shop ka upi'), {'business'});
      expect(areasOf('owner ka naam kya hai?'), {'business'});
      expect(areasOf('business ka logo'), {'business'});
      expect(areasOf('dokaner thikana bodlao'), {'business'});
      expect(areasOf('dukaner naam'), {'business'});
      // A customer's name alone stays with records.
      expect(areasOf('Ritu ka naam badlo'), {'records'});
    });

    test('common wordings reach their area', () {
      expect(areasOf('Silk dupatta ka rate 1200 karo'), {'products'});
      expect(areasOf('naya item add karo'), {'products'});
      expect(areasOf('Parle-G delete karo'), {'products'});
      expect(areasOf('remove the old scarf'), {'products'});
      expect(areasOf('Parle-G ko list se hatao'), {'products'});
      expect(areasOf('export this month sales as pdf'), {'reports'});
      expect(areasOf('aaj ka kharcha 500 rent'), {'records'});
      expect(areasOf('bijli bill 900'), {'records'});
      expect(areasOf('supplier se maal kharide'), {'records', 'products'});
      expect(areasOf('20 kurte khareede'), {'records'});
      expect(areasOf('kal kharido'), {'records'});
      expect(areasOf('Ritu ka mobile number update karo'), {'records'});
      expect(areasOf('Ritu ka phone change karo'), {'records'});
      expect(areasOf('number update kar do'), {'records'});
    });

    test('stems take Hindi endings but stay whole words', () {
      expect(areasOf('kharidna hai'), {'records'});
      expect(areasOf('kharidxyz'), isEmpty);
      expect(areasOf('bijliwala'), isEmpty);
    });

    test('blank text matches nothing', () {
      expect(areasOf(''), isEmpty);
      expect(areasOf('   '), isEmpty);
      expect(areasOf('500'), isEmpty);
    });
  });

  group('history', () {
    test('the latest user message picks the area', () {
      expect(
        offered([const AiMessage.user('add a product')]),
        withAreas(['products']),
      );
    });

    test('a short follow-up keeps the area of the question', () {
      final history = [
        const AiMessage.user('add a new product Silk dupatta'),
        const AiMessage.assistant(text: 'What is the selling price?'),
        const AiMessage.user('500'),
      ];
      expect(offered(history), withAreas(['products']));
    });

    test('only the last few user messages are read for keywords', () {
      final history = [
        const AiMessage.user('show the expenses'),
        const AiMessage.assistant(text: 'Here.'),
        const AiMessage.user('ok'),
        const AiMessage.user('who owes me?'),
        const AiMessage.user('thanks'),
      ];
      expect(offered(history), coreNames);
      expect(offered(history.take(4).toList()), withAreas(['records']));
    });

    test('an area whose tool was used stays offered', () {
      final history = [
        const AiMessage.user('show me the shop profile'),
        const AiMessage.assistant(
          toolCalls: [AiToolCall(id: 'c1', name: 'get_business_profile')],
        ),
        const AiMessage.toolResult(
          toolCallId: 'c1',
          toolName: 'get_business_profile',
          result: {'name': 'Ritu'},
        ),
        const AiMessage.user('a'),
        const AiMessage.user('b'),
        const AiMessage.user('c'),
      ];
      expect(offered(history), withAreas(['business']));
    });

    test('core and unknown tool calls add no area', () {
      final history = [
        const AiMessage.assistant(
          toolCalls: [
            AiToolCall(id: 'c1', name: 'add_sale'),
            AiToolCall(id: 'c2', name: 'nonsense'),
          ],
        ),
      ];
      expect(router.areasFor(history), isEmpty);
    });

    test('more_tools opens its area for the rest of the chat', () {
      final history = [
        const AiMessage.user('can you do that thing'),
        const AiMessage.assistant(
          toolCalls: [
            AiToolCall(
              id: 'm1',
              name: 'more_tools',
              arguments: {'area': 'Reports'},
            ),
          ],
        ),
        const AiMessage.toolResult(
          toolCallId: 'm1',
          toolName: 'more_tools',
          result: {'area': 'reports'},
        ),
        const AiMessage.user('x'),
        const AiMessage.user('y'),
        const AiMessage.user('z'),
      ];
      expect(offered(history), withAreas(['reports']));
    });

    test('more_tools with a bad area opens nothing', () {
      final history = [
        const AiMessage.assistant(
          toolCalls: [
            AiToolCall(id: 'm1', name: 'more_tools', arguments: {'area': 1}),
            AiToolCall(
              id: 'm2',
              name: 'more_tools',
              arguments: {'area': 'weather'},
            ),
            AiToolCall(id: 'm3', name: 'more_tools'),
          ],
        ),
      ];
      expect(router.areasFor(history), isEmpty);
    });
  });

  group('more_tools', () {
    AiTool more([List<String>? names]) =>
        registered(names).firstWhere((t) => t.name == 'more_tools');

    test('a read tool with a portable schema', () {
      final t = more();
      expect(t.kind, AiToolKind.read);
      expect(t.spec.parameters['required'], ['area']);
      _checkSchema(t.spec.parameters);
      final area = (t.spec.parameters['properties'] as Map)['area'] as Map;
      expect(area['enum'], ['products', 'reports', 'business', 'records']);
    });

    test('names the registered tools of the area', () async {
      final r = await more().run({'area': 'products'}) as Map;
      expect(r['area'], 'products');
      expect(r['tools'], ToolRouter.areas['products']);
      final some =
          await more([
                'list_expenses',
                'add_expense',
              ]).run({'area': ' RECORDS '})
              as Map;
      expect(some['tools'], ['list_expenses', 'add_expense']);
    });

    test('an area with no tools in this app says so', () async {
      final r = await more(['find_customer']).run({'area': 'business'}) as Map;
      expect(r['tools'], isEmpty);
      expect(r['note'], contains('cannot be done'));
    });

    test('a missing or unknown area is a tool error', () async {
      await expectLater(
        more().run({}),
        throwsA(
          isA<AiToolError>().having(
            (e) => e.message,
            'message',
            contains('area is required'),
          ),
        ),
      );
      await expectLater(
        more().run({'area': 'weather'}),
        throwsA(
          isA<AiToolError>().having(
            (e) => e.message,
            'message',
            contains(
              'area must be one of products, reports, business, records',
            ),
          ),
        ),
      );
    });
  });

  group('with the engine', () {
    test('more_tools offers the area from the next step on', () async {
      final tools = registered();
      final model = ScriptedModel([
        (_) => const AiReply(
          finish: AiFinish.toolCalls,
          toolCalls: [
            AiToolCall(
              id: 'm1',
              name: 'more_tools',
              arguments: {'area': 'business'},
            ),
          ],
        ),
        (_) => const AiReply(text: 'Your shop is Ritu Fashions.'),
        (_) => const AiReply(text: 'Okay.'),
      ]);
      final engine = AiEngine(
        model: model,
        tools: tools,
        selectTools: router.select,
      );
      await engine.send('what do you know about us?');
      Set<String> sent(int i) => {
        for (final s in model.requests[i].tools) s.name,
      };
      expect(sent(0), coreNames);
      expect(sent(1), withAreas(['business']));
      // The next message still has it.
      await engine.send('ok');
      expect(sent(2), withAreas(['business']));
      final result = model.requests[1].messages.last.result as Map;
      expect(result['tools'], [
        'get_business_profile',
        'update_business_profile',
      ]);
    });

    test('a tool that was not offered still runs', () async {
      final tools = registered();
      final expenses =
          tools.firstWhere((t) => t.name == 'list_expenses') as NamedTool;
      final model = ScriptedModel([
        (_) => const AiReply(
          finish: AiFinish.toolCalls,
          toolCalls: [AiToolCall(id: 'c1', name: 'list_expenses')],
        ),
        (_) => const AiReply(text: 'Done.'),
      ]);
      final engine = AiEngine(
        model: model,
        tools: tools,
        selectTools: router.select,
      );
      await engine.send('hi');
      expect(
        model.requests[0].tools.map((t) => t.name),
        isNot(contains('list_expenses')),
      );
      expect(expenses.runs, hasLength(1));
      // Used once, the area stays.
      expect(
        model.requests[1].tools.map((t) => t.name),
        contains('add_expense'),
      );
    });

    test('a long chat sends far fewer schemas than all of them', () async {
      final tools = registered();
      final model = ScriptedModel([(_) => const AiReply(text: 'Hi')]);
      final engine = AiEngine(
        model: model,
        tools: tools,
        selectTools: router.select,
      );
      await engine.send('Ritu ka udhaar kitna hai?');
      expect(model.requests.single.tools.length, lessThan(tools.length - 10));
    });
  });
}
