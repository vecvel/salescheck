import 'package:salescheck_ai/salescheck_ai.dart';

import '../../../core/utils/phone_utils.dart';
import '../../../domain/entities/customer.dart';
import '../../../domain/entities/payment.dart';
import '../../../domain/entities/product_entity.dart';
import '../../../domain/entities/sale_entity.dart';
import '../../../domain/services/stock_service.dart';
import '../../../presentation/customers/credit/credit_allocation.dart';
import '../../../presentation/customers/customer_draft.dart';
import 'common.dart';

/// Records a sale the way the New sale screen (`AddEditSalePage`) does:
/// catalogue lines from [SaleItemEntity.fromProduct], the summary from
/// [SaleEntity.summaryFrom], the stock check from [StockService], the
/// customer from the picker (an existing customer, or quick add by phone)
/// and "paid now" as an [InitialPayment].
class AddSaleTool extends AiTool {
  final ShopToolContext ctx;
  const AddSaleTool(this.ctx);

  static const _paid = 'paid';
  static const _payLater = 'pay_later';
  static const _methods = [PaymentMethod.cash, PaymentMethod.online];

  @override
  AiToolKind get kind => AiToolKind.write;

  @override
  AiToolSpec get spec => const AiToolSpec(
    name: 'add_sale',
    description:
        'Records a new sale. Get product_id and prices with '
        'search_products first; catalogue lines use the product\'s '
        'selling price unless unit_price is given, and take stock. A '
        'line without product_id is a hand-typed line (needs name and '
        'unit_price) and does not touch stock. Required: payment, paid '
        '(money received now) or pay_later (the customer pays later; '
        'needs a customer, and paid_now is any part paid today, less '
        'than the total). method (cash or online) is required for a '
        'paid sale and when paid_now is more than zero. Never guess '
        'payment or method: if the user did not say, ask them. For an '
        'existing customer pass customer_id (from find_customer); for a '
        'new one pass customer_name and customer_phone (they are added '
        'as a customer). Leave all customer fields out for a walk-in '
        'sale. Discount is either discount_percent or discount_amount '
        'on the whole sale. The user sees a preview and confirms before '
        'anything is saved.',
    parameters: {
      'type': 'object',
      'properties': {
        'items': {
          'type': 'array',
          'description': 'The lines of the sale.',
          'items': {
            'type': 'object',
            'properties': {
              'product_id': {
                'type': 'integer',
                'description': 'From search_products.',
              },
              'name': {
                'type': 'string',
                'description': 'Line name; required without product_id.',
              },
              'quantity': {'type': 'number', 'description': 'Default 1.'},
              'unit_price': {
                'type': 'number',
                'description':
                    'Price of one unit. Defaults to the '
                    'product\'s selling price; required without '
                    'product_id.',
              },
              'unit_cost': {
                'type': 'number',
                'description':
                    'Cost of one unit, only for a line '
                    'without product_id (default 0).',
              },
            },
          },
        },
        'customer_id': {'type': 'integer'},
        'customer_name': {'type': 'string'},
        'customer_phone': {'type': 'string'},
        'payment': {
          'type': 'string',
          'enum': [_paid, _payLater],
          'description':
              'paid: paid in full now. pay_later: the customer '
              'pays later. Ask the user if they did not say.',
        },
        'method': {
          'type': 'string',
          'enum': _methods,
          'description':
              'How the paid sale, or the paid_now part of a '
              'pay_later sale, was paid. Ask the user if they did not say.',
        },
        'paid_now': {
          'type': 'number',
          'description': 'pay_later only: amount paid today.',
        },
        'discount_percent': {
          'type': 'number',
          'description': 'Discount on the whole sale, 0–100.',
        },
        'discount_amount': {
          'type': 'number',
          'description': 'Discount on the whole sale in money.',
        },
        'note': {'type': 'string'},
      },
      'required': ['items', 'payment'],
    },
  );

  // ------------------------------------------------------------ planning

  Future<_SalePlan> _plan(Map<String, Object?> args) async {
    final items = await _items(args.objectList('items'));
    final (discount, finalPrice) = _discount(args, items);
    final summary = SaleEntity.summaryFrom(
      items,
      discount,
      moreLabel: ctx.labels.moreItems,
    );

    // Wrong values first, so the user is only asked about what is
    // really missing.
    final paymentArg = args.optString('payment') == null
        ? null
        : args.optEnum('payment', const [_paid, _payLater]);
    final methodArg = args.optString('method') == null
        ? null
        : args.optEnum('method', _methods);
    final paidNowArg = args.optNum('paid_now');

    final customer = await _customer(args);

    final issues = await ctx.stock.checkSale(items, ctx.stockSettings());
    final blocked = issues.where((i) => i.blocked).toList();
    if (blocked.isNotEmpty) throw _blockedError(blocked);

    // Ask, don't assume: whether and how money came in is the user's call.
    if (paymentArg == null) {
      throw const AiToolError(
        'Ask the user whether this sale was paid now or will be paid '
        'later. Then pass payment=paid or payment=pay_later.',
      );
    }
    final payLater = paymentArg == _payLater;
    var paidNow = 0.0;
    if (!payLater) {
      if (paidNowArg != null && paidNowArg > creditEpsilon) {
        throw const AiToolError(
          'paid_now is only for payment=pay_later; a paid sale is paid in full.',
        );
      }
    } else if (paidNowArg != null) {
      final (amount, error) = parsePaidNow('$paidNowArg', finalPrice);
      switch (error) {
        case PaidNowError.invalid:
          throw const AiToolError('paid_now must be zero or more.');
        case PaidNowError.notLessThanTotal:
          throw AiToolError(
            'paid_now must be less than the total '
            '${money(finalPrice)}. Use payment=paid instead.',
          );
        case null:
          paidNow = amount;
      }
    }
    if (payLater && customer == null) {
      throw const AiToolError(
        'A pay_later sale needs a customer. Ask the user who the customer '
        'is, then pass customer_id (from find_customer), or customer_name '
        'and customer_phone.',
      );
    }
    final receivesMoney = !payLater || paidNow > creditEpsilon;
    if (receivesMoney && methodArg == null) {
      throw AiToolError(
        payLater
            ? 'Ask the user whether the ${formatQty(paidNow)} paid now was paid '
                  'by cash or online. Then pass method=cash or method=online.'
            : 'Ask the user whether it was paid by cash or online. Then '
                  'pass method=cash or method=online.',
      );
    }
    final method = methodArg ?? PaymentMethod.cash;

    return _SalePlan(
      items: items,
      summary: summary,
      discount: discount,
      finalPrice: finalPrice,
      payLater: payLater,
      // A pay-later sale keeps cash as its type (the screen resets it);
      // the method goes on the paid-now payment.
      paymentType: payLater ? PaymentMethod.cash : method,
      paidNow: paidNow > creditEpsilon ? paidNow : 0,
      paidNowMethod: method,
      customer: customer,
      issues: issues,
      note: args.optString('note'),
    );
  }

  Future<List<SaleItemEntity>> _items(List<Map<String, Object?>> raw) async {
    if (raw.isEmpty) throw const AiToolError('items needs at least one line.');
    final catalogue = await ctx.products.getProducts();
    final lines = <SaleItemEntity>[];
    for (var i = 0; i < raw.length; i++) {
      final a = raw[i];
      final where = 'items[$i]';
      final quantity = a.optNum('quantity') ?? 1;
      if (quantity <= stockEpsilon) {
        throw AiToolError('$where.quantity must be more than zero.');
      }
      final price = a.optNum('unit_price');
      if (price != null && price < 0) {
        throw AiToolError('$where.unit_price cannot be negative.');
      }

      var productId = a.optInt('product_id');
      final name = a.optString('name');
      if (productId == null && name != null) {
        // A name that is exactly one catalogue product is that product,
        // so its stock moves as if it was picked.
        final same = catalogue
            .where((p) => p.name.trim().toLowerCase() == name.toLowerCase())
            .toList();
        if (same.length == 1) productId = same.single.id;
      }

      SaleItemEntity line;
      if (productId != null) {
        final product = await ctx.products.getProduct(productId);
        if (product == null || product.isArchived) {
          throw AiToolError(
            'No product with id $productId. Use '
            'search_products to get the right product_id.',
          );
        }
        line = SaleItemEntity.fromProduct(product, quantity: quantity);
        if (price != null) line = line.copyWith(unitPrice: price);
      } else {
        if (name == null) {
          throw AiToolError(
            '$where needs product_id, or a name and unit_price.',
          );
        }
        if (price == null) {
          throw AiToolError(
            '$where ($name) is not a catalogue product, so it '
            'needs unit_price. Use search_products to find catalogue items.',
          );
        }
        final cost = a.optNum('unit_cost') ?? 0;
        if (cost < 0) throw AiToolError('$where.unit_cost cannot be negative.');
        line = SaleItemEntity(
          name: name,
          quantity: quantity,
          unitCost: cost,
          unitPrice: price,
        );
      }

      // The product picker adds more of a product to its existing line.
      final same = line.productId == null
          ? -1
          : lines.indexWhere(
              (l) =>
                  l.productId == line.productId &&
                  (l.unitPrice - line.unitPrice).abs() < creditEpsilon,
            );
      if (same >= 0) {
        lines[same] = lines[same].copyWith(
          quantity: lines[same].quantity + line.quantity,
        );
      } else {
        lines.add(line);
      }
    }
    return lines;
  }

  /// Sale discount % and final price, as the screen's two linked fields
  /// would hold them.
  (double, double) _discount(
    Map<String, Object?> args,
    List<SaleItemEntity> items,
  ) {
    final base = items.fold(0.0, (s, i) => s + i.lineTotal);
    final percent = args.optNum('discount_percent');
    final amount = args.optNum('discount_amount');
    if (percent != null && amount != null && percent > 0 && amount > 0) {
      throw const AiToolError(
        'Give either discount_percent or discount_amount, not both.',
      );
    }
    if (amount != null && amount > 0) {
      if (amount > base + creditEpsilon) {
        throw AiToolError(
          'discount_amount is more than the subtotal ${money(base)}.',
        );
      }
      // Typing the final price: the % follows it (one decimal), the final
      // price stays as typed.
      final finalPrice = _asTyped(base - amount);
      if (base <= 0) return (0, finalPrice);
      final pct = (base - finalPrice) / base * 100;
      final clamped = pct < 0 ? 0.0 : pct;
      return (
        double.parse(
          clamped == clamped.roundToDouble()
              ? clamped.toStringAsFixed(0)
              : clamped.toStringAsFixed(1),
        ),
        finalPrice,
      );
    }
    final pct = percent ?? 0;
    if (pct < 0 || pct > 100) {
      throw const AiToolError('discount_percent must be between 0 and 100.');
    }
    // Typing the %: the final price follows it (`_syncFinalPrice`).
    return (pct, _asTyped(base - (base * pct) / 100));
  }

  /// The value the final price field holds for [v] (`formatAmountInput`:
  /// whole rupees, else two decimals) — what the screen saves.
  static double _asTyped(double v) =>
      v == v.roundToDouble() ? v : double.parse(v.toStringAsFixed(2));

  Future<_CustomerChoice?> _customer(Map<String, Object?> args) async {
    final id = args.optInt('customer_id');
    if (id != null) {
      final s = await ctx.customer(id);
      if (s.customer.isArchived) {
        throw AiToolError(
          '${s.displayName} is archived. Restore them in the '
          'app first, or use another customer.',
        );
      }
      return _CustomerChoice(s.customer);
    }
    final name = args.optString('customer_name');
    final phone = args.optString('customer_phone');
    if (phone == null) {
      if (name == null) return null;
      throw const AiToolError(
        'To link a customer pass customer_id (use '
        'find_customer), or customer_name with customer_phone. Leave both '
        'out for a walk-in sale.',
      );
    }
    // The picker's quick add: name and a valid phone.
    final errors = CustomerDraft(name: name ?? '', phone: phone).validate();
    if (errors[CustomerField.phone] != null) {
      throw const AiToolError(
        'customer_phone must be a 10-digit mobile number.',
      );
    }
    final cc = normalizeCountryCode(defaultCountryCode);
    final existing = await ctx.customers.findByPhone(
      cc,
      normalizePhone(phone, countryCode: cc),
    );
    if (existing != null) return _CustomerChoice(existing);
    if (errors[CustomerField.name] != null) {
      throw const AiToolError(
        'No customer has this phone yet; customer_name is needed to add them.',
      );
    }
    return _CustomerChoice.add(name: name!, phone: phone, countryCode: cc);
  }

  AiToolError _blockedError(List<StockIssue> blocked) {
    final parts = [
      for (final i in blocked)
        i.sellable <= stockEpsilon
            ? '${i.product.name} is out of stock'
            : '${i.product.name}: only ${formatQty(i.sellable)} can be sold',
    ];
    return AiToolError(
      'Not enough stock, the sale cannot be saved. '
      '${parts.join('; ')}.',
    );
  }

  String? _warning(List<StockIssue> issues) {
    final l = ctx.labels;
    final lines = [
      for (final i in issues)
        if (i.goesNegative)
          l.belowZero(i.product.name)
        else if (i.goesLow)
          l.stockLeft(i.product.name, formatQty(i.remaining)),
    ];
    return lines.isEmpty ? null : lines.join('\n');
  }

  // ------------------------------------------------------------ tool

  @override
  Future<AiPreview> preview(Map<String, Object?> args) async {
    final plan = await _plan(args);
    final l = ctx.labels;
    final fmt = ctx.formatMoney;
    final c = plan.customer;
    final subtotal = plan.summary.subtotal;
    return AiPreview(
      title: l.addSale,
      rows: [
        if (c == null)
          (l.customer, l.walkIn)
        else
          (c.isNew ? l.newCustomer : l.customer, '${c.name} · ${c.fullPhone}'),
        for (final i in plan.items)
          ('${formatQty(i.quantity)} × ${i.name}', fmt(i.lineTotal)),
        if (plan.discount > 0 || subtotal - plan.finalPrice > creditEpsilon)
          (
            l.discount,
            '${formatQty(plan.discount)}% · −${fmt(subtotal - plan.finalPrice)}',
          ),
        (l.total, fmt(plan.finalPrice)),
        (
          l.payment,
          plan.payLater
              ? l.payLater
              : '${l.paid} · ${l.methodName(plan.paymentType)}',
        ),
        if (plan.payLater && plan.paidNow > 0)
          (
            l.paidNow,
            '${fmt(plan.paidNow)} · ${l.methodName(plan.paidNowMethod)}',
          ),
        if (plan.payLater) (l.due, fmt(plan.finalPrice - plan.paidNow)),
        if (plan.note != null) (l.note, plan.note!),
      ],
      warning: _warning(plan.issues),
    );
  }

  @override
  Future<Object?> run(Map<String, Object?> args) async {
    final plan = await _plan(args);
    final choice = plan.customer;
    var customer = choice?.existing;
    // A new phone is quick-added like the picker does; an archived match
    // goes through quick add too, which restores them.
    if (choice != null && (customer == null || customer.isArchived)) {
      customer = (await quickAddCustomer(
        ctx.customers,
        name: choice.name,
        phone: choice.phone,
        countryCode: choice.countryCode,
        now: ctx.now(),
      )).customer;
    }

    final sale = SaleEntity(
      productName: plan.summary.label,
      buyingPrice: plan.summary.totalCost,
      sellingPrice: plan.summary.subtotal,
      discountedPrice: plan.finalPrice,
      discount: plan.discount,
      paymentType: plan.paymentType,
      status: plan.payLater ? SaleStatus.payLater : SaleStatus.paid,
      // The picked customer's snapshot; a walk-in keeps only the default
      // country code, like the screen's empty customer fields.
      customerName: customer?.displayName,
      customerPhone: customer?.phone,
      countryCode: customer?.countryCode ?? defaultCountryCode,
      notes: plan.note,
      timestamp: ctx.now(),
      items: plan.items,
      customerId: customer?.id,
    );

    final int id;
    try {
      id = await ctx.sales.addSale(
        sale,
        initialPayment: plan.paidNow > creditEpsilon
            ? InitialPayment(amount: plan.paidNow, method: plan.paidNowMethod)
            : null,
      );
    } on InsufficientStockException catch (e) {
      throw _blockedError(e.issues);
    }
    final saved = await ctx.sales.getSale(id);
    final warning = _warning(plan.issues);
    return {
      'sale_id': id,
      'invoice_number': saved?.invoiceNumber,
      'total': money(plan.finalPrice),
      'status': (saved?.isPayLater ?? plan.payLater) ? _payLater : _paid,
      if (plan.paidNow > 0) 'paid_now': money(plan.paidNow),
      'due': money(saved?.amountDue ?? 0),
      if (customer != null) 'customer_id': customer.id,
      if (customer != null) 'customer': customer.displayName,
      'stock_warning': ?warning,
    };
  }
}

class _SalePlan {
  final List<SaleItemEntity> items;
  final SaleSummary summary;
  final double discount;
  final double finalPrice;
  final bool payLater;
  final String paymentType;
  final double paidNow;
  final String paidNowMethod;
  final _CustomerChoice? customer;
  final List<StockIssue> issues;
  final String? note;

  const _SalePlan({
    required this.items,
    required this.summary,
    required this.discount,
    required this.finalPrice,
    required this.payLater,
    required this.paymentType,
    required this.paidNow,
    required this.paidNowMethod,
    required this.customer,
    required this.issues,
    required this.note,
  });
}

/// An existing customer, or one to quick-add when the sale is saved.
class _CustomerChoice {
  final Customer? existing;
  final String name;
  final String phone;
  final String countryCode;

  _CustomerChoice(Customer this.existing)
    : name = existing.displayName,
      phone = existing.phone,
      countryCode = existing.countryCode;

  _CustomerChoice.add({
    required this.name,
    required String phone,
    required this.countryCode,
  }) : existing = null,
       phone = normalizePhone(phone, countryCode: countryCode);

  bool get isNew => existing == null;
  String get fullPhone => '$countryCode $phone';
}
