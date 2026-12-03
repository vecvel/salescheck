import 'package:salescheck_ai/salescheck_ai.dart';

/// Picks which shop tools the model is offered on each step, so a request
/// does not carry every tool's schema.
///
/// - The [core] tools are always offered.
/// - An area's tools ([areas]) are offered when one of the last few user
///   messages mentions it (English, Hindi, Bengali, Assamese and
///   romanised forms such as Hinglish), when one of its tools was called
///   earlier in the chat, or after the model asked for it with
///   [moreToolsName].
/// - A registered tool the router does not know is always offered, so a
///   new tool never disappears by accident.
/// - Names here that are not registered are skipped.
///
/// Calls to any registered tool still run, offered or not (see
/// [AiEngine.selectTools]).
///
/// ```dart
/// final router = ToolRouter();
/// AiEngine(
///   model: model,
///   tools: router.withMoreTools(tools),
///   selectTools: router.select,
/// );
/// ```
class ToolRouter {
  /// How many of the latest user messages are checked for keywords, so a
  /// short follow-up ("500", "yes, cash") keeps the area of the question.
  final int recentUserMessages;

  const ToolRouter({this.recentUserMessages = 3});

  static const moreToolsName = 'more_tools';

  /// Offered on every step.
  static const core = [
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
    moreToolsName,
  ];

  static const products = 'products';
  static const reports = 'reports';
  static const business = 'business';
  static const records = 'records';

  /// The tools of each area, offered only when the chat needs them.
  static const areas = {
    products: [
      'add_product',
      'update_product',
      'adjust_stock',
      'archive_product',
      'bulk_update_prices',
    ],
    reports: ['sales_report', 'export_data'],
    business: ['get_business_profile', 'update_business_profile'],
    records: [
      'update_customer',
      'list_purchases',
      'add_purchase',
      'list_expenses',
      'add_expense',
    ],
  };

  /// [tools] with [moreToolsName] added (unless it is already there).
  List<AiTool> withMoreTools(List<AiTool> tools) => [
    ...tools,
    if (!tools.any((t) => t.name == moreToolsName))
      MoreToolsTool({for (final t in tools) t.name}),
  ];

  /// For [AiEngine.selectTools]: [tools] that this step should offer, in
  /// their own order.
  List<AiTool> select(List<AiMessage> history, List<AiTool> tools) {
    final wanted = {
      ...core,
      for (final area in areasFor(history)) ...areas[area]!,
    };
    final known = {...core, for (final names in areas.values) ...names};
    return [
      for (final t in tools)
        if (wanted.contains(t.name) || !known.contains(t.name)) t,
    ];
  }

  /// The areas this step offers.
  Set<String> areasFor(List<AiMessage> history) {
    final found = <String>{};
    // Used earlier in the chat, or asked for with more_tools.
    for (final m in history) {
      for (final call in m.toolCalls) {
        if (call.name == moreToolsName) {
          final area = _areaArg(call.arguments['area']);
          if (area != null) found.add(area);
        } else {
          final area = areaOf(call.name);
          if (area != null) found.add(area);
        }
      }
    }
    // Mentioned in what the user said lately.
    final said = history
        .where((m) => m.role == AiRole.user)
        .toList()
        .reversed
        .take(recentUserMessages);
    for (final m in said) {
      found.addAll(matchAreas(m.text));
    }
    return found;
  }

  /// The area a tool belongs to; null for core and unknown tools.
  static String? areaOf(String toolName) {
    for (final MapEntry(:key, :value) in areas.entries) {
      if (value.contains(toolName)) return key;
    }
    return null;
  }

  /// The areas [text] talks about.
  static Set<String> matchAreas(String text) {
    final t = _normalize(text);
    if (t.isEmpty) return const {};
    return {
      for (final MapEntry(:key, :value) in _keywords.entries)
        if (value.matches(t)) key,
    };
  }

  static String? _areaArg(Object? v) {
    if (v is! String) return null;
    final a = v.trim().toLowerCase();
    return areas.containsKey(a) ? a : null;
  }
}

/// A read tool the model calls when the user needs an area that is not
/// offered right now. After it, that area is offered for the rest of the
/// chat ([ToolRouter.areasFor] sees the call).
class MoreToolsTool extends AiTool {
  /// Names of the registered tools, so only real ones are announced.
  final Set<String> registered;
  const MoreToolsTool(this.registered);

  @override
  AiToolKind get kind => AiToolKind.read;

  @override
  AiToolSpec get spec => AiToolSpec(
    name: ToolRouter.moreToolsName,
    description:
        'Gets more tools when the user wants something none of your '
        'tools can do. Areas: products (add or edit products, stock, '
        'archive, price changes), reports (sales reports, PDF or sheet '
        'exports), business (shop name, address, GST and other shop '
        'details), records (edit a customer, purchases, expenses). The '
        'tools are offered from your next step.',
    parameters: {
      'type': 'object',
      'properties': {
        'area': {
          'type': 'string',
          'enum': ToolRouter.areas.keys.toList(),
          'description': 'Which area of tools is needed.',
        },
      },
      'required': ['area'],
    },
  );

  @override
  Future<Object?> run(Map<String, Object?> args) async {
    final raw = args['area'];
    final names = ToolRouter.areas.keys.join(', ');
    if (raw == null || (raw is String && raw.trim().isEmpty)) {
      throw AiToolError('area is required (one of $names).');
    }
    final area = ToolRouter._areaArg(raw);
    if (area == null) throw AiToolError('area must be one of $names.');
    final tools = [
      for (final n in ToolRouter.areas[area]!)
        if (registered.contains(n)) n,
    ];
    if (tools.isEmpty) {
      return {
        'area': area,
        'tools': const <String>[],
        'note':
            'This app has no $area tools yet. Tell the user it cannot '
            'be done here.',
      };
    }
    return {
      'area': area,
      'tools': tools,
      'note': 'These tools are offered from now on in this chat.',
    };
  }
}

// ---------------------------------------------------------------- keywords

/// Keywords of one area. [words] are Latin-script words matched as whole
/// words (a plural or past ending allowed). [stems] are romanised Hindi
/// verb or noun stems that also take Hindi endings (kharid: kharida,
/// kharide, kharido, kharidna). [parts] are Indic-script stems matched at
/// the start of a word, as Bengali and Assamese endings attach to them; a
/// stem ending in `$` must be the whole word.
class _Keywords {
  final RegExp? _words;
  final RegExp? _stems;
  final RegExp? _parts;

  _Keywords({
    List<String> words = const [],
    List<String> stems = const [],
    List<String> parts = const [],
  }) : _words = _latin(words, 's|es|d|ed|ing'),
       _stems = _latin(stems, 'a|aa|e|ee|i|o|na|ne|ni|s|es|d|ed|ing'),
       _parts = parts.isEmpty
           ? null
           : RegExp(
               '(?<![\\p{L}\\p{M}\\p{N}])'
               '(?:${parts.map(_partPattern).join('|')})',
               unicode: true,
             );

  static RegExp? _latin(List<String> words, String endings) => words.isEmpty
      ? null
      : RegExp(
          '(?<![a-z0-9])(?:${words.map(_wordPattern).join('|')})'
          '(?:$endings)?(?![a-z0-9])',
        );

  static String _wordPattern(String w) =>
      RegExp.escape(w.toLowerCase()).replaceAll(' ', r'[\s\-_]*');

  static String _partPattern(String p) {
    final whole = p.endsWith(r'$');
    final stem = _normalize(whole ? p.substring(0, p.length - 1) : p);
    return '${RegExp.escape(stem)}${whole ? r'(?![\p{L}\p{M}\p{N}])' : ''}';
  }

  bool matches(String normalized) =>
      (_words?.hasMatch(normalized) ?? false) ||
      (_stems?.hasMatch(normalized) ?? false) ||
      (_parts?.hasMatch(normalized) ?? false);
}

final Map<String, _Keywords> _keywords = {
  ToolRouter.products: _Keywords(
    words: [
      // English
      'product', 'catalog', 'catalogue', 'stock', 'inventory', 'restock',
      'price', 'mrp', 'rate', 'selling price', 'cost price', 'barcode',
      'archive', 'unarchive', 'new item', 'add item', 'edit item',
      'item price', 'item', 'sku', 'delete', 'remove',
      // Hinglish and romanised Bengali / Assamese
      'maal', 'mal', 'saman', 'samaan', 'samagri', 'daam', 'dam', 'kimat',
      'keemat', 'kimmat', 'bhav', 'bhaav', 'rate badha', 'jinish', 'jinis',
      'jinisor', 'stok', 'istok', 'mulya', 'dor', 'hatao', 'hata do',
      'hatana', 'hatado',
    ],
    parts: [
      // Hindi
      'प्रोडक्ट', 'उत्पाद', 'स्टॉक', 'स्टोक', r'माल$', 'सामान', 'दाम', 'कीमत',
      'क़ीमत', 'भाव', 'रेट', 'एमआरपी', 'बारकोड', 'आइटम',
      // Bengali
      'পণ্য', 'প্রোডাক্ট', 'স্টক', 'মাল', 'জিনিস', 'দাম', 'মূল্য', 'রেট',
      'বারকোড', 'আইটেম',
      // Assamese
      'সামগ্ৰী', 'প্ৰডাক্ট', 'প্ৰোডাক্ট', 'ষ্টক', 'বস্তু', 'মূল্য', 'ৰেট',
      'দাম', 'মাল',
    ],
  ),
  ToolRouter.reports: _Keywords(
    words: [
      // English
      'report', 'export', 'pdf', 'excel', 'csv', 'spreadsheet', 'sheet',
      'download', 'statement', 'ledger', 'monthly', 'yearly', 'weekly',
      'profit and loss', 'p&l', 'gst report', 'share file',
      // Hinglish and romanised Bengali / Assamese
      'hisab', 'hisaab', 'hishab', 'hisap', 'hisaap', 'khata', 'khaata',
      'riport', 'ripot',
    ],
    parts: [
      // Hindi
      'रिपोर्ट', 'रिपोट', 'हिसाब', 'खाता', 'पीडीएफ', 'एक्सपोर्ट', 'एक्सेल',
      'शीट', 'डाउनलोड',
      // Bengali
      'রিপোর্ট', 'রিপোট', 'হিসাব', 'হিসেব', 'খাতা', 'পিডিএফ', 'এক্সপোর্ট',
      'এক্সেল', 'শীট', 'ডাউনলোড',
      // Assamese
      'ৰিপৰ্ট', 'ৰিপোৰ্ট', 'হিচাপ', 'হিচাব', 'পিডিএফ', 'এক্সপৰ্ট',
    ],
  ),
  ToolRouter.business: _Keywords(
    words: [
      // English
      'business profile', 'shop profile', 'shop name', 'store name',
      'business name', 'shop details', 'business details', 'shop address',
      'my address', 'address', 'gst', 'gstin', 'gst number', 'logo',
      'upi id', 'invoice prefix', 'owner name', 'my shop', 'my business',
      'my store',
      // Hinglish and romanised Bengali / Assamese
      'dukan', 'dukaan', 'dokan', 'dokaan', 'vyapar', 'byapar', 'byabsa',
      'byabosa', 'byawoxai', 'dukanor', 'dukaner', 'dokaner', 'dokanor',
      'shop ka', 'shop ki', 'shop ke', 'store ka', 'store ki', 'store ke',
      'business ka', 'business ki', 'business ke', 'owner ka', 'owner ki',
      'apni shop', 'apna shop', 'meri shop', 'mera shop', 'hamari shop',
      'apna store', 'mera store', 'apna business', 'mera business',
    ],
    parts: [
      // Hindi
      'दुकान', 'दूकान', 'व्यापार', 'व्यवसाय', 'बिज़नेस', 'बिजनेस', 'जीएसटी',
      r'लोगो$',
      // Bengali
      'দোকান', 'ব্যবসা', 'ঠিকানা', 'জিএসটি', 'লোগো',
      // Assamese
      'ব্যৱসায়', 'ব্যৱসা', 'ঠিকনা', 'জিএছটি',
    ],
  ),
  ToolRouter.records: _Keywords(
    words: [
      // English
      'purchase', 'bought', 'buy', 'supplier', 'vendor', 'wholesale',
      'expense', 'spent', 'spend', 'rent', 'salary', 'electricity',
      'transport', 'update customer', 'edit customer', 'change customer',
      'rename customer', 'customer phone', 'change phone', 'change number',
      'change name', 'correct name', 'mobile number', 'phone number',
      'phone change', 'number change', 'mobile change', 'name change',
      'phone update', 'number update', 'mobile update', 'update phone',
      'update number', 'update mobile',
      // Hinglish and romanised Bengali / Assamese
      'kharidari', 'kiraya', 'kiraaya', 'bhada', 'bhara', 'tankhwah',
      'tankha', 'khoroch', 'khoros', 'khorosh', 'kena', 'kinechi', 'kinisu',
      'kinisilo', 'naam badlo', 'naam change', 'number badlo', 'bijli',
      'bijlee',
    ],
    stems: ['kharch', 'kharid', 'khareed'],
    parts: [
      // Hindi
      'खर्च', 'ख़र्च', 'खरीद', 'ख़रीद', 'किराया', 'तनख्वाह', 'तनख़्वाह',
      'वेतन', 'सप्लायर', 'बिजली', 'नाम बदल', 'नंबर बदल', 'ग्राहक बदल',
      // Bengali
      'খরচ', 'কেনা', 'কিনেছি', 'কিনলাম', 'ক্রয়', 'ভাড়া', 'বেতন', 'সাপ্লায়ার',
      'বিদ্যুৎ', 'নাম বদল', 'নম্বর বদল',
      // Assamese
      'খৰচ', 'কিনা', 'কিনিছো', 'কিনিলোঁ', 'ক্ৰয়', 'ভাড়া', 'দৰমহা',
      'যোগানধাৰী', 'নাম সলনি', 'নম্বৰ সলনি',
    ],
  ),
};

// Nukta letters written either precomposed or as base + nukta, so both
// spellings match.
const _nuktaLetters = {
  0x0958: 0x0915, 0x0959: 0x0916, 0x095A: 0x0917, 0x095B: 0x091C, //
  0x095C: 0x0921, 0x095D: 0x0922, 0x095E: 0x092B, 0x095F: 0x092F, //
  0x09DC: 0x09A1, 0x09DD: 0x09A2, 0x09DF: 0x09AF,
};
const _dropped = {0x093C, 0x09BC, 0x200C, 0x200D};

/// Lower case, nukta and zero-width joiners removed, spaces collapsed.
String _normalize(String text) {
  final out = StringBuffer();
  for (final r in text.toLowerCase().runes) {
    if (_dropped.contains(r)) continue;
    out.writeCharCode(_nuktaLetters[r] ?? r);
  }
  return out.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
}
