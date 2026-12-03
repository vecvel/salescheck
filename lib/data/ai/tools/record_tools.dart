import 'package:salescheck_ai/salescheck_ai.dart';

import '../../../core/utils/phone_utils.dart';
import '../../../domain/entities/customer.dart';
import '../../../domain/entities/expense.dart';
import '../../../domain/entities/product_entity.dart';
import '../../../domain/entities/purchase.dart';
import '../../../domain/repositories/customer_repository.dart';
import '../../../domain/repositories/expense_repository.dart';
import '../../../presentation/business/stock_expense_helpers.dart'
    show atTimeOf;
import '../../../presentation/customers/customer_draft.dart';
import 'common.dart';
import 'shop_tool_labels.dart';

/// Customer edits, purchases (stock-in) and expenses, checked the way the
/// customer form, the New purchase sheet and the New expense sheet check
/// them. Purchases and expenses need [ShopToolContext.purchases] and
/// [ShopToolContext.expenses].
List<AiTool> recordTools(ShopToolContext ctx) => [
  UpdateCustomerTool(ctx),
  ListPurchasesTool(ctx),
  AddPurchaseTool(ctx),
  ListExpensesTool(ctx),
  AddExpenseTool(ctx),
];

/// The payment types the purchase and expense sheets offer.
const List<String> recordPaymentTypes = ['cash', 'online'];

// Field limits of the purchase and expense sheets.
const int _supplierMax = 80;
const int _supplierPhoneMax = 16;
const int _billMax = 40;
const int _purchaseNotesMax = 300;
const int _expenseNoteMax = 200;

final RegExp _supplierPhonePattern = RegExp(r'^[0-9+ ]+$');

extension on Map<String, Object?> {
  /// true/false, also as text; [fallback] when missing.
  bool optBool(String key, {required bool fallback}) {
    final v = this[key];
    if (v == null) return fallback;
    if (v is bool) return v;
    if (v is String) {
      final t = v.trim().toLowerCase();
      if (t.isEmpty) return fallback;
      if (t == 'true' || t == 'yes') return true;
      if (t == 'false' || t == 'no') return false;
    }
    throw AiToolError('$key must be true or false.');
  }

  /// Optional text no longer than [max] characters.
  String? optText(String key, int max) {
    final v = optString(key);
    if (v != null && v.length > max) {
      throw AiToolError('$key can be at most $max characters.');
    }
    return v;
  }
}

RecordToolLabels _labels(ShopToolContext ctx) => ctx.labels.records;

/// cash or online; asks when the user did not say.
String _paymentType(Map<String, Object?> args, String what) {
  if (args.optString('payment_type') == null) {
    throw AiToolError(
      'Ask the user whether $what was paid by cash or online '
      '(payment_type).',
    );
  }
  return args.optEnum('payment_type', recordPaymentTypes);
}

/// The record's time: the given day at the current clock time (like the
/// sheets' date pickers), or now. Not before 2000, not after today.
DateTime _recordTime(ShopToolContext ctx, Map<String, Object?> args) {
  final now = ctx.now();
  final text = args.optString('date');
  if (text == null) return now;
  final day = parseIsoDate('date', text);
  if (day.isAfter(DateTime(now.year, now.month, now.day))) {
    throw AiToolError(
      'date cannot be after today (${isoDate(now)}). Ask the user for the '
      'right date.',
    );
  }
  if (day.year < 2000) throw const AiToolError('date cannot be before 2000.');
  return atTimeOf(day, now);
}

/// (from, to) day range from the args; either may be missing.
(DateTime?, DateTime?) _range(Map<String, Object?> args) {
  final f = args.optString('from');
  final t = args.optString('to');
  final from = f == null ? null : parseIsoDate('from', f);
  final to = t == null ? null : parseIsoDate('to', t);
  if (from != null && to != null && to.isBefore(from)) {
    throw const AiToolError('to cannot be before from.');
  }
  return (from, to);
}

String _dateText(ShopToolContext ctx, DateTime at) {
  final l = _labels(ctx);
  final now = ctx.now();
  final text = l.formatDate(at);
  final isToday =
      at.year == now.year && at.month == now.month && at.day == now.day;
  return isToday ? l.today(text) : text;
}

bool _sameMoney(double a, double b) => (a - b).abs() < 0.005;

// ============================================================ customers

/// Changes a customer's name, phone or business name, like the customer
/// form in edit mode.
class UpdateCustomerTool extends AiTool {
  final ShopToolContext ctx;
  const UpdateCustomerTool(this.ctx);

  @override
  AiToolKind get kind => AiToolKind.write;

  @override
  AiToolSpec get spec => const AiToolSpec(
    name: 'update_customer',
    description:
        'Changes an existing customer\'s name, phone number, country code '
        'or business name. Needs customer_id from find_customer and at '
        'least one new value; pass only what the user wants changed and '
        'ask the user for the new value if they did not give it. A '
        'business name makes them a business customer. Each phone number '
        'belongs to one customer. Other details (address, GSTIN, opening '
        'balance) are edited in the app. The user confirms before it is '
        'saved.',
    parameters: {
      'type': 'object',
      'properties': {
        'customer_id': {
          'type': 'integer',
          'description': 'From find_customer.',
        },
        'name': {'type': 'string', 'description': 'New person\'s name.'},
        'phone': {
          'type': 'string',
          'description': 'New mobile number; 10 digits for India.',
        },
        'country_code': {
          'type': 'string',
          'description': 'New country code like +91.',
        },
        'business_name': {
          'type': 'string',
          'description': 'New business name.',
        },
      },
      'required': ['customer_id'],
    },
  );

  Future<_CustomerEdit> _plan(Map<String, Object?> args) async {
    final id = args.optInt('customer_id');
    if (id == null) {
      throw const AiToolError(
        'customer_id is required. Use find_customer to get it, and ask the '
        'user which customer if several match.',
      );
    }
    final summary = await ctx.customer(id);
    final old = summary.customer;
    final name = args.optString('name');
    final phone = args.optString('phone');
    final countryCode = args.optString('country_code');
    final business = args.optString('business_name');
    if (name == null &&
        phone == null &&
        countryCode == null &&
        business == null) {
      throw AiToolError(
        'Ask the user what to change for ${summary.displayName}: name, '
        'phone or business name, and the new value.',
      );
    }

    // The form, filled with the saved customer and the new values.
    final draft = CustomerDraft(
      type: business != null ? CustomerType.business : old.type,
      name: name ?? old.name,
      countryCode: countryCode ?? old.countryCode,
      phone: phone ?? old.phone,
      businessName: business ?? old.businessName ?? '',
      gstin: old.gstin ?? '',
      pan: old.pan ?? '',
      email: old.email ?? '',
      billingAddress1: old.billingAddress1 ?? '',
      billingAddress2: old.billingAddress2 ?? '',
      billingCity: old.billingCity ?? '',
      billingState: old.billingState,
      billingPincode: old.billingPincode ?? '',
      shippingSameAsBilling: old.shippingSameAsBilling,
      shippingAddress1: old.shippingAddress1 ?? '',
      shippingAddress2: old.shippingAddress2 ?? '',
      shippingCity: old.shippingCity ?? '',
      shippingState: old.shippingState,
      shippingPincode: old.shippingPincode ?? '',
      notes: old.notes ?? '',
      openingBalance: old.openingBalance > 0 ? '${old.openingBalance}' : '',
    );
    final errors = draft.validate();
    if (errors[CustomerField.name] != null) {
      throw const AiToolError('name cannot be empty.');
    }
    switch (errors[CustomerField.phone]) {
      case CustomerFieldError.required:
        throw const AiToolError('phone cannot be empty.');
      case CustomerFieldError.invalid:
        throw AiToolError(
          normalizeCountryCode(draft.countryCode) == '+91'
              ? 'phone must be a 10-digit mobile number. Ask the user for '
                    'the right number.'
              : 'phone must have 4 to 15 digits. Ask the user for the '
                    'right number.',
        );
      case null:
        break;
    }
    if (errors.isNotEmpty) {
      throw AiToolError(
        '${summary.displayName} has other saved details the customer form '
        'would reject (${errors.keys.map((f) => f.name).join(', ')}). Ask '
        'the user to edit this customer in the app.',
      );
    }

    final updated = draft.toCustomer(base: old, now: ctx.now());
    final oldBusiness = old.isBusiness ? old.businessName : null;
    final changed = <String>[
      if (updated.name != old.name) 'name',
      if (updated.phone != old.phone || updated.countryCode != old.countryCode)
        'phone',
      if (updated.type != old.type) 'type',
      if (updated.businessName != oldBusiness) 'business_name',
    ];
    if (changed.isEmpty) {
      throw AiToolError(
        'Nothing to change: ${summary.displayName} already has these '
        'details.',
      );
    }
    if (changed.contains('phone')) {
      final existing = await ctx.customers.findByPhone(
        updated.countryCode,
        updated.phone,
      );
      if (existing != null && existing.id != id) throw _duplicate(existing);
    }
    return _CustomerEdit(summary, updated, changed);
  }

  AiToolError _duplicate(Customer existing) => AiToolError(
    '${existing.displayName} (customer_id ${existing.id}) already has the '
    'phone ${existing.fullPhone}${existing.isArchived ? ' (archived)' : ''}. '
    'Two customers cannot share a phone number; ask the user what to do.',
  );

  @override
  Future<AiPreview> preview(Map<String, Object?> args) async {
    final plan = await _plan(args);
    final l = _labels(ctx);
    final old = plan.before.customer;
    final now = plan.after;
    String type(Customer c) => c.isBusiness ? l.business : l.individual;
    return AiPreview(
      title: l.updateCustomer,
      rows: [
        (l.customer, plan.before.displayName),
        if (plan.changed.contains('name'))
          (l.name, l.change(old.name, now.name)),
        if (plan.changed.contains('phone'))
          (l.phone, l.change(old.fullPhone, now.fullPhone)),
        if (plan.changed.contains('type'))
          (l.customerType, l.change(type(old), type(now))),
        if (plan.changed.contains('business_name'))
          (
            l.businessName,
            l.change(
              (old.isBusiness ? old.businessName : null) ?? l.notSet,
              now.businessName ?? l.notSet,
            ),
          ),
      ],
    );
  }

  @override
  Future<Object?> run(Map<String, Object?> args) async {
    final plan = await _plan(args);
    try {
      await ctx.customers.updateCustomer(plan.after);
    } on DuplicatePhoneException catch (e) {
      throw _duplicate(e.existing);
    }
    final saved = await ctx.customer(plan.before.id);
    return {...customerJson(saved), 'changed': plan.changed};
  }
}

class _CustomerEdit {
  final CustomerSummary before;
  final Customer after;
  final List<String> changed;
  const _CustomerEdit(this.before, this.after, this.changed);
}

// ============================================================ purchases

Map<String, Object?> _purchaseJson(Purchase p) => {
  'id': p.id,
  'date': isoDate(p.timestamp),
  'total': money(p.total),
  'payment_type': p.paymentType,
  'supplier': ?p.supplierName,
  'supplier_phone': ?p.supplierPhone,
  'bill_number': ?p.billNumber,
  'notes': ?p.notes,
  'items': [
    for (final i in p.items)
      {
        'name': i.name,
        'product_id': ?i.productId,
        'quantity': qty(i.quantity),
        'unit_cost': money(i.unitCost),
      },
  ],
};

/// Purchases (stock bought), newest first.
class ListPurchasesTool extends AiTool {
  final ShopToolContext ctx;
  const ListPurchasesTool(this.ctx);

  @override
  AiToolKind get kind => AiToolKind.read;

  @override
  AiToolSpec get spec => const AiToolSpec(
    name: 'list_purchases',
    description:
        'Purchases (stock bought from suppliers), newest first, with '
        'date, supplier, bill number, payment type, items and total. '
        'Gives the count and total of all matching purchases. Filter by '
        'dates and by supplier, bill number or item name.',
    parameters: {
      'type': 'object',
      'properties': {
        'from': {
          'type': 'string',
          'description': 'First day, YYYY-MM-DD (optional).',
        },
        'to': {
          'type': 'string',
          'description': 'Last day, YYYY-MM-DD (optional).',
        },
        'query': {
          'type': 'string',
          'description': 'Supplier, bill number or item name (any part).',
        },
        'limit': {
          'type': 'integer',
          'description': 'How many to list (default 10, at most 25).',
        },
      },
    },
  );

  @override
  Future<Object?> run(Map<String, Object?> args) async {
    final repo = ctx.need(ctx.purchases, 'Purchases');
    final (from, to) = _range(args);
    final limit = args.limit('limit', fallback: 10);
    final q = args.optString('query')?.toLowerCase();
    bool has(String? v) => v != null && v.toLowerCase().contains(q!);
    final found = [
      for (final p in await repo.getPurchases(from: from, to: to))
        if (q == null ||
            has(p.supplierName) ||
            has(p.billNumber) ||
            p.items.any((i) => has(i.name)))
          p,
    ];
    return {
      if (from != null) 'from': isoDate(from),
      if (to != null) 'to': isoDate(to),
      'count': found.length,
      'total': money(found.fold(0.0, (s, p) => s + p.total)),
      'purchases': [for (final p in found.take(limit)) _purchaseJson(p)],
    };
  }
}

/// Records stock bought from a supplier, like the New purchase sheet.
class AddPurchaseTool extends AiTool {
  final ShopToolContext ctx;
  const AddPurchaseTool(this.ctx);

  @override
  AiToolKind get kind => AiToolKind.write;

  @override
  AiToolSpec get spec => const AiToolSpec(
    name: 'add_purchase',
    description:
        'Records a purchase (stock bought from a supplier). Each item '
        'needs product_id from search_products (a catalogue product: its '
        'stock goes up by the quantity), or a name for something not in '
        'the catalogue (no stock change); plus quantity and unit_cost '
        '(cost of one unit). payment_type (cash or online) is required. '
        'Never guess a quantity, cost or payment type: if the user did not '
        'say, ask them. Supplier, bill number and notes are optional. date '
        'defaults to today. update_cost_price (default true) sets each '
        'product\'s cost price to this bill\'s unit cost. The user sees '
        'the items, total, payment and stock changes and confirms before '
        'it is saved.',
    parameters: {
      'type': 'object',
      'properties': {
        'items': {
          'type': 'array',
          'description': 'The lines of the bill.',
          'items': {
            'type': 'object',
            'properties': {
              'product_id': {
                'type': 'integer',
                'description': 'From search_products.',
              },
              'name': {
                'type': 'string',
                'description': 'Item name; required without product_id.',
              },
              'quantity': {
                'type': 'number',
                'description': 'How many were bought. Required.',
              },
              'unit_cost': {
                'type': 'number',
                'description': 'Cost of one unit. Required.',
              },
            },
          },
        },
        'payment_type': {
          'type': 'string',
          'enum': recordPaymentTypes,
          'description': 'How the bill was paid. Required.',
        },
        'supplier_name': {'type': 'string'},
        'supplier_phone': {'type': 'string'},
        'bill_number': {'type': 'string'},
        'notes': {'type': 'string'},
        'date': {
          'type': 'string',
          'description': 'YYYY-MM-DD; default today. Not in the future.',
        },
        'update_cost_price': {
          'type': 'boolean',
          'description':
              'Set products\' cost price to this unit cost (default true).',
        },
      },
      'required': ['items', 'payment_type'],
    },
  );

  Future<_PurchasePlan> _plan(Map<String, Object?> args) async {
    final raw = args.objectList('items');
    if (raw.isEmpty) {
      throw const AiToolError(
        'Ask the user what they bought: items needs at least one line '
        'with quantity and unit_cost.',
      );
    }
    final catalogue = await ctx.products.getProducts();
    final lines = <_PurchaseLine>[];
    for (var i = 0; i < raw.length; i++) {
      final a = raw[i];
      final where = 'items[$i]';
      var productId = a.optInt('product_id');
      final name = a.optString('name');
      if (productId == null && name != null) {
        // A name that is exactly one catalogue product is that product,
        // as if it was picked in the search sheet.
        final same = catalogue
            .where((p) => p.name.trim().toLowerCase() == name.toLowerCase())
            .toList();
        if (same.length == 1) productId = same.single.id;
      }
      ProductEntity? product;
      if (productId != null) {
        product = await ctx.products.getProduct(productId);
        if (product == null || product.isArchived) {
          throw AiToolError(
            'No product with id $productId. Use search_products to get the '
            'right product_id.',
          );
        }
      } else if (name == null) {
        throw AiToolError('$where needs product_id or a name.');
      }
      final itemName = product?.name ?? name!;
      if (itemName.length > 120) {
        throw AiToolError('$where.name is too long.');
      }

      final quantity = a.optNum('quantity');
      if (quantity == null) {
        throw AiToolError(
          'Ask the user how many $itemName they bought (quantity).',
        );
      }
      if (quantity <= stockEpsilon) {
        throw AiToolError('$where.quantity must be more than zero.');
      }
      final unitCost = a.optNum('unit_cost');
      if (unitCost == null) {
        throw AiToolError(
          'Ask the user for the cost of one $itemName (unit_cost)'
          '${product != null && product.costPrice > 0 ? '; its saved cost price is ${money(product.costPrice)}' : ''}.',
        );
      }
      if (unitCost < 0) {
        throw AiToolError('$where.unit_cost cannot be negative.');
      }

      // Picking a product already on the bill adds to that line.
      final same = product == null
          ? -1
          : lines.indexWhere(
              (l) =>
                  l.product?.id == product!.id &&
                  _sameMoney(l.item.unitCost, unitCost),
            );
      if (same >= 0) {
        final l = lines[same];
        lines[same] = _PurchaseLine(
          l.item.copyWith(quantity: l.item.quantity + quantity),
          l.product,
        );
      } else {
        lines.add(
          _PurchaseLine(
            PurchaseItem(
              productId: product?.id,
              name: itemName.trim(),
              quantity: quantity,
              unitCost: unitCost,
            ),
            product,
          ),
        );
      }
    }

    final paymentType = _paymentType(args, 'this purchase');
    final supplier = args.optText('supplier_name', _supplierMax);
    final phone = args.optText('supplier_phone', _supplierPhoneMax);
    if (phone != null && !_supplierPhonePattern.hasMatch(phone)) {
      throw const AiToolError(
        'supplier_phone can only have digits, + and spaces.',
      );
    }
    final bill = args.optText('bill_number', _billMax);
    final notes = args.optText('notes', _purchaseNotesMax);
    final at = _recordTime(ctx, args);
    final updateCost = args.optBool('update_cost_price', fallback: true);

    // What happens to each catalogue product, in bill order.
    final effects = <int, _ProductEffect>{};
    for (final l in lines) {
      final p = l.product;
      if (p == null) continue;
      final e = effects.putIfAbsent(p.id!, () => _ProductEffect(p));
      if (p.tracksStock) e.added += l.item.quantity;
      // The repository writes each line in turn, so the last one wins.
      if (updateCost && l.item.unitCost > 0) e.newCost = l.item.unitCost;
    }

    return _PurchasePlan(
      purchase: Purchase(
        supplierName: supplier,
        supplierPhone: phone,
        billNumber: bill,
        notes: notes,
        paymentType: paymentType,
        timestamp: at,
        items: [for (final l in lines) l.item],
      ),
      updateCost: updateCost,
      effects: effects.values.toList(),
      unlinked: [
        for (final l in lines)
          if (l.product == null) l.item.name,
      ],
    );
  }

  @override
  Future<AiPreview> preview(Map<String, Object?> args) async {
    ctx.need(ctx.purchases, 'Purchases');
    final plan = await _plan(args);
    final l = _labels(ctx);
    final fmt = ctx.formatMoney;
    final p = plan.purchase;
    String stock(ProductEntity product, double v) {
      final unit = product.unit?.trim();
      return unit == null || unit.isEmpty
          ? formatQty(v)
          : '${formatQty(v)} $unit';
    }

    return AiPreview(
      title: l.addPurchase,
      rows: [
        for (final i in p.items)
          (
            l.itemLine(formatQty(i.quantity), i.name),
            l.eachCost(fmt(i.unitCost), fmt(i.lineTotal)),
          ),
        (l.total, fmt(p.itemsTotal)),
        (l.payment, l.paymentName(p.paymentType)),
        (l.date, _dateText(ctx, p.timestamp)),
        if (p.supplierName != null) (l.supplier, p.supplierName!),
        if (p.supplierPhone != null) (l.supplierPhone, p.supplierPhone!),
        if (p.billNumber != null) (l.billNumber, p.billNumber!),
        if (p.notes != null) (l.notes, p.notes!),
        for (final e in plan.effects)
          if (e.added > 0)
            (
              l.stockOf(e.product.name),
              l.change(
                stock(e.product, e.product.stockQty),
                stock(e.product, e.product.stockQty + e.added),
              ),
            ),
        if (plan.effects.isNotEmpty)
          (l.updateCostPrice, plan.updateCost ? l.yes : l.no),
        for (final e in plan.effects)
          if (e.newCost != null && !_sameMoney(e.newCost!, e.product.costPrice))
            (
              l.costPriceOf(e.product.name),
              l.change(fmt(e.product.costPrice), fmt(e.newCost!)),
            ),
      ],
      warning: plan.unlinked.isEmpty
          ? null
          : l.notInCatalogue(plan.unlinked.join(', ')),
    );
  }

  @override
  Future<Object?> run(Map<String, Object?> args) async {
    final repo = ctx.need(ctx.purchases, 'Purchases');
    final plan = await _plan(args);
    final id = await repo.addPurchase(
      plan.purchase,
      updateCostPrice: plan.updateCost,
    );
    final saved = await repo.getPurchase(id);
    return {
      'purchase_id': id,
      'date': isoDate(plan.purchase.timestamp),
      'total': money(saved?.total ?? plan.purchase.itemsTotal),
      'payment_type': plan.purchase.paymentType,
      'items': plan.purchase.items.length,
      'stock': [
        for (final e in plan.effects)
          if (e.added > 0)
            {
              'product_id': e.product.id,
              'name': e.product.name,
              'stock_after': qty(
                (await ctx.products.getProduct(e.product.id!))?.stockQty ??
                    e.product.stockQty + e.added,
              ),
            },
      ],
      'cost_price_updated': [
        for (final e in plan.effects)
          if (e.newCost != null && !_sameMoney(e.newCost!, e.product.costPrice))
            {'product_id': e.product.id, 'cost_price': money(e.newCost!)},
      ],
      if (plan.unlinked.isNotEmpty) 'not_in_catalogue': plan.unlinked,
    };
  }
}

class _PurchaseLine {
  final PurchaseItem item;
  final ProductEntity? product;
  const _PurchaseLine(this.item, this.product);
}

class _ProductEffect {
  final ProductEntity product;
  double added = 0;
  double? newCost;
  _ProductEffect(this.product);
}

class _PurchasePlan {
  final Purchase purchase;
  final bool updateCost;
  final List<_ProductEffect> effects;
  final List<String> unlinked;

  const _PurchasePlan({
    required this.purchase,
    required this.updateCost,
    required this.effects,
    required this.unlinked,
  });
}

// ============================================================ expenses

Map<String, Object?> _expenseJson(Expense e) => {
  'id': e.id,
  'date': isoDate(e.timestamp),
  'category': e.category,
  'amount': money(e.amount),
  'payment_type': e.paymentType,
  'note': ?e.note,
};

/// Expenses, newest first.
class ListExpensesTool extends AiTool {
  final ShopToolContext ctx;
  const ListExpensesTool(this.ctx);

  @override
  AiToolKind get kind => AiToolKind.read;

  @override
  AiToolSpec get spec => const AiToolSpec(
    name: 'list_expenses',
    description:
        'Shop expenses (rent, salary, transport, electricity, supplies, '
        'other), newest first, with the count, total and total per '
        'category of all matching expenses. Filter by dates and category.',
    parameters: {
      'type': 'object',
      'properties': {
        'from': {
          'type': 'string',
          'description': 'First day, YYYY-MM-DD (optional).',
        },
        'to': {
          'type': 'string',
          'description': 'Last day, YYYY-MM-DD (optional).',
        },
        'category': {'type': 'string', 'enum': expenseCategories},
        'limit': {
          'type': 'integer',
          'description': 'How many to list (default 10, at most 25).',
        },
      },
    },
  );

  @override
  Future<Object?> run(Map<String, Object?> args) async {
    final repo = ctx.need(ctx.expenses, 'Expenses');
    final (from, to) = _range(args);
    final limit = args.limit('limit', fallback: 10);
    final category = args.optString('category') == null
        ? null
        : args.optEnum('category', expenseCategories);
    final found = [
      for (final e in await repo.getExpenses(from: from, to: to))
        if (category == null || e.category == category) e,
    ];
    final byCategory = <String, double>{};
    for (final e in found) {
      byCategory[e.category] = (byCategory[e.category] ?? 0) + e.amount;
    }
    return {
      if (from != null) 'from': isoDate(from),
      if (to != null) 'to': isoDate(to),
      'count': found.length,
      'total': money(found.fold(0.0, (s, e) => s + e.amount)),
      'by_category': {
        for (final MapEntry(:key, :value) in byCategory.entries)
          key: money(value),
      },
      'expenses': [for (final e in found.take(limit)) _expenseJson(e)],
    };
  }
}

/// Records a shop expense, like the New expense sheet.
class AddExpenseTool extends AiTool {
  final ShopToolContext ctx;
  const AddExpenseTool(this.ctx);

  @override
  AiToolKind get kind => AiToolKind.write;

  @override
  AiToolSpec get spec => const AiToolSpec(
    name: 'add_expense',
    description:
        'Records a shop expense. Required: category (rent, salary, '
        'transport, electricity, supplies or other), amount and '
        'payment_type (cash or online). Never guess these: if the user did '
        'not say the amount or how it was paid, or it is unclear which '
        'category fits, ask them. Use other only for expenses that fit '
        'none of the others. note is optional; date defaults to today. '
        'The user confirms before it is saved.',
    parameters: {
      'type': 'object',
      'properties': {
        'category': {'type': 'string', 'enum': expenseCategories},
        'amount': {'type': 'number', 'description': 'More than zero.'},
        'payment_type': {
          'type': 'string',
          'enum': recordPaymentTypes,
          'description': 'How it was paid.',
        },
        'note': {'type': 'string'},
        'date': {
          'type': 'string',
          'description': 'YYYY-MM-DD; default today. Not in the future.',
        },
      },
      'required': ['category', 'amount', 'payment_type'],
    },
  );

  Expense _plan(Map<String, Object?> args) {
    if (args.optString('category') == null) {
      throw AiToolError(
        'Ask the user which category this expense is: '
        '${expenseCategories.join(', ')}.',
      );
    }
    final category = args.optString('category')!.toLowerCase();
    if (!expenseCategories.contains(category)) {
      throw AiToolError(
        'category must be one of ${expenseCategories.join(', ')}. If it is '
        'unclear which fits, ask the user.',
      );
    }
    final amount = args.optNum('amount');
    if (amount == null) {
      throw const AiToolError(
        'Ask the user how much the expense was (amount).',
      );
    }
    if (amount <= 0) throw const AiToolError('amount must be more than zero.');
    final paymentType = _paymentType(args, 'this expense');
    final note = args.optText('note', _expenseNoteMax);
    return Expense(
      category: category,
      amount: amount,
      note: note,
      paymentType: paymentType,
      timestamp: _recordTime(ctx, args),
    );
  }

  @override
  Future<AiPreview> preview(Map<String, Object?> args) async {
    ctx.need(ctx.expenses, 'Expenses');
    final e = _plan(args);
    final l = _labels(ctx);
    return AiPreview(
      title: l.addExpense,
      rows: [
        (l.category, l.categoryName(e.category)),
        (l.amount, ctx.formatMoney(e.amount)),
        (l.payment, l.paymentName(e.paymentType)),
        (l.date, _dateText(ctx, e.timestamp)),
        if (e.note != null) (l.notes, e.note!),
      ],
    );
  }

  @override
  Future<Object?> run(Map<String, Object?> args) async {
    final ExpenseRepository repo = ctx.need(ctx.expenses, 'Expenses');
    final e = _plan(args);
    final id = await repo.addExpense(e);
    return {..._expenseJson(e.copyWith(id: id)), 'expense_id': id}
      ..remove('id');
  }
}
