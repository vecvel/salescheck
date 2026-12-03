import 'package:salescheck_ai/salescheck_ai.dart';

import '../../../core/utils/phone_utils.dart';
import '../../../domain/entities/customer.dart';
import '../../../domain/entities/payment.dart';
import '../../../domain/repositories/customer_repository.dart';
import '../../../presentation/customers/credit/credit_allocation.dart'
    show creditEpsilon;
import '../../../presentation/customers/customer_draft.dart';
import 'common.dart';

/// Customers who owe the most.
class CustomersWithDuesTool extends AiTool {
  final ShopToolContext ctx;
  const CustomersWithDuesTool(this.ctx);

  @override
  AiToolKind get kind => AiToolKind.read;

  @override
  AiToolSpec get spec => const AiToolSpec(
    name: 'customers_with_dues',
    description:
        'Customers who still owe money (pay-later sales not fully paid, '
        'plus any unpaid opening balance), largest due first, with the '
        'total owed to the shop. Use it for "who owes me", "pending '
        'payments", "udhaar".',
    parameters: {
      'type': 'object',
      'properties': {
        'limit': {
          'type': 'integer',
          'description': 'How many customers (default 10, at most 25).',
        },
      },
    },
  );

  @override
  Future<Object?> run(Map<String, Object?> args) async {
    final limit = args.limit('limit', fallback: 10);
    final owing =
        (await ctx.customers.getCustomers()).where((c) => c.hasDue).toList()
          ..sort((a, b) => b.totalDue.compareTo(a.totalDue));
    return {
      'customers_with_dues': owing.length,
      'total_due': money(owing.fold(0.0, (s, c) => s + c.totalDue)),
      'customers': [
        for (final c in owing.take(limit))
          {...customerJson(c), 'due_sales': c.dueSalesCount},
      ],
    };
  }
}

/// Customer search by name, business name or phone.
class FindCustomerTool extends AiTool {
  final ShopToolContext ctx;
  const FindCustomerTool(this.ctx);

  static const int _max = 5;

  @override
  AiToolKind get kind => AiToolKind.read;

  @override
  AiToolSpec get spec => const AiToolSpec(
    name: 'find_customer',
    description:
        'Finds customers by name, business name or phone number (any '
        'part). Returns up to 5 with id, name, phone, amount due and '
        'last sale date. Use it to get customer_id before '
        'record_payment, customer_details or add_sale. If several '
        'match, ask the user which one.',
    parameters: {
      'type': 'object',
      'properties': {
        'query': {
          'type': 'string',
          'description': 'Name, business name or phone number.',
        },
      },
      'required': ['query'],
    },
  );

  @override
  Future<Object?> run(Map<String, Object?> args) async {
    final query = args.reqString('query');
    final q = query.toLowerCase();
    final found = filterCustomers(await ctx.customers.getCustomers(), query);
    // Exact name, then names starting with the query, then the rest.
    int rank(CustomerSummary s) {
      final names = [
        s.customer.name,
        s.displayName,
      ].map((n) => n.toLowerCase());
      if (names.any((n) => n == q)) return 0;
      if (names.any((n) => n.startsWith(q))) return 1;
      return 2;
    }

    final ranked = [...found]..sort((a, b) => rank(a) - rank(b));
    return {
      'count': found.length,
      'customers': [for (final c in ranked.take(_max)) customerJson(c)],
    };
  }
}

/// One customer's totals, latest sales and payments.
class CustomerDetailsTool extends AiTool {
  final ShopToolContext ctx;
  const CustomerDetailsTool(this.ctx);

  @override
  AiToolKind get kind => AiToolKind.read;

  @override
  AiToolSpec get spec => const AiToolSpec(
    name: 'customer_details',
    description:
        'One customer\'s account: total billed, total paid, amount due, '
        'opening balance, number of sales, their last 5 sales (invoice '
        'number, date, total, due) and last 5 payments. Needs '
        'customer_id from find_customer.',
    parameters: {
      'type': 'object',
      'properties': {
        'customer_id': {'type': 'integer'},
      },
      'required': ['customer_id'],
    },
  );

  @override
  Future<Object?> run(Map<String, Object?> args) async {
    final s = await ctx.customer(args.reqInt('customer_id'));
    final sales = await ctx.customers.getSalesForCustomer(s.id);
    final payments = await ctx.payments.getPayments(s.id);
    final c = s.customer;
    return {
      ...customerJson(s),
      if (c.businessName != null && c.isBusiness)
        'business_name': c.businessName,
      'total_billed': money(s.totalBilled),
      'total_paid': money(s.totalPaid),
      if (c.openingBalance > creditEpsilon)
        'opening_balance': money(c.openingBalance),
      'sales_count': s.salesCount,
      'due_sales': s.dueSalesCount,
      'last_sales': [
        for (final sale in sales.take(5))
          {
            'id': sale.id,
            'invoice_number': sale.invoiceNumber,
            'date': isoDate(sale.timestamp),
            'items': sale.productName,
            'total': money(sale.discountedPrice),
            'due': money(sale.amountDue),
          },
      ],
      'last_payments': [
        for (final p in payments.take(5))
          {
            'date': isoDate(p.timestamp),
            'amount': money(p.amount),
            'method': p.method,
            if (p.saleInvoiceNumber != null)
              'invoice_number': p.saleInvoiceNumber,
            if (p.note != null) 'note': p.note,
          },
      ],
    };
  }
}

/// Adds a customer with a name and phone, like the customer form.
class AddCustomerTool extends AiTool {
  final ShopToolContext ctx;
  const AddCustomerTool(this.ctx);

  @override
  AiToolKind get kind => AiToolKind.write;

  @override
  AiToolSpec get spec => const AiToolSpec(
    name: 'add_customer',
    description:
        'Adds a new customer. Needs their name and phone number; a '
        'business name makes them a business customer. Each phone '
        'number belongs to one customer, so check with find_customer '
        'first. The user confirms before it is saved.',
    parameters: {
      'type': 'object',
      'properties': {
        'name': {'type': 'string', 'description': 'Person\'s name.'},
        'phone': {
          'type': 'string',
          'description': 'Mobile number; 10 digits for India.',
        },
        'country_code': {
          'type': 'string',
          'description': 'Like +91 (the default).',
        },
        'business_name': {'type': 'string'},
      },
      'required': ['name', 'phone'],
    },
  );

  CustomerDraft _draft(Map<String, Object?> args) {
    final business = args.optString('business_name');
    final draft = CustomerDraft(
      type: business == null ? CustomerType.individual : CustomerType.business,
      name: args.optString('name') ?? '',
      phone: args.optString('phone') ?? '',
      countryCode: args.optString('country_code') ?? defaultCountryCode,
      businessName: business ?? '',
    );
    final errors = draft.validate();
    if (errors[CustomerField.name] != null) {
      throw const AiToolError('name is required.');
    }
    switch (errors[CustomerField.phone]) {
      case CustomerFieldError.required:
        throw const AiToolError('phone is required.');
      case CustomerFieldError.invalid:
        throw AiToolError(
          normalizeCountryCode(draft.countryCode) == '+91'
              ? 'phone must be a 10-digit mobile number.'
              : 'phone must have 4 to 15 digits.',
        );
      case null:
        break;
    }
    return draft;
  }

  AiToolError _duplicate(Customer existing) => AiToolError(
    '${existing.displayName} (customer_id ${existing.id}) already has the '
    'phone ${existing.fullPhone}${existing.isArchived ? ' (archived)' : ''}. '
    'Use that customer instead of adding a new one.',
  );

  @override
  Future<AiPreview> preview(Map<String, Object?> args) async {
    final c = _draft(args).toCustomer(now: ctx.now());
    final existing = await ctx.customers.findByPhone(c.countryCode, c.phone);
    if (existing != null) throw _duplicate(existing);
    final l = ctx.labels;
    return AiPreview(
      title: l.addCustomer,
      rows: [
        (l.customer, c.name),
        if (c.isBusiness && c.businessName != null)
          (l.businessName, c.businessName!),
        (l.phone, c.fullPhone),
      ],
    );
  }

  @override
  Future<Object?> run(Map<String, Object?> args) async {
    final draft = _draft(args).toCustomer(now: ctx.now());
    try {
      final id = await ctx.customers.addCustomer(draft);
      final saved = await ctx.customer(id);
      return customerJson(saved);
    } on DuplicatePhoneException catch (e) {
      throw _duplicate(e.existing);
    }
  }
}

/// Money received from a customer against what they owe, like the
/// Receive payment sheet.
class RecordPaymentTool extends AiTool {
  final ShopToolContext ctx;
  const RecordPaymentTool(this.ctx);

  @override
  AiToolKind get kind => AiToolKind.write;

  @override
  AiToolSpec get spec => const AiToolSpec(
    name: 'record_payment',
    description:
        'Records money received from a customer who owes the shop. It '
        'settles their oldest dues first (opening balance, then the '
        'oldest pay-later sales). The amount cannot be more than what '
        'they owe. Required: customer_id (from find_customer), amount and '
        'method (cash or online). Never guess the amount or the method: '
        'if the user did not say, ask them. The user confirms before it '
        'is saved.',
    parameters: {
      'type': 'object',
      'properties': {
        'customer_id': {'type': 'integer'},
        'amount': {'type': 'number', 'description': 'Amount received.'},
        'method': {
          'type': 'string',
          'enum': [PaymentMethod.cash, PaymentMethod.online],
          'description':
              'cash, or online (UPI, card, bank). Ask the user if '
              'they did not say.',
        },
        'note': {'type': 'string'},
      },
      'required': ['customer_id', 'amount', 'method'],
    },
  );

  /// The customer, the amount to save and the method; checked the way the
  /// Receive payment sheet checks its amount field.
  Future<(CustomerSummary, double, String)> _check(
    Map<String, Object?> args,
  ) async {
    final summary = await ctx.customer(args.reqInt('customer_id'));
    final amount =
        args.optNum('amount') ??
        (throw AiToolError(
          'Ask the user how much ${summary.displayName} paid. Then pass '
          'amount.',
        ));
    // A wrong method is an error; a missing one is asked for below, once
    // the amount is known to be right.
    final methodArg = args.optString('method') == null
        ? null
        : args.optEnum('method', const [
            PaymentMethod.cash,
            PaymentMethod.online,
          ]);
    final due = summary.totalDue;
    if (due <= creditEpsilon) {
      throw AiToolError('${summary.displayName} has nothing due.');
    }
    if (amount <= creditEpsilon) {
      throw const AiToolError('amount must be greater than zero.');
    }
    if (amount > due + creditEpsilon) {
      throw AiToolError(
        '${summary.displayName} owes only ${money(due)}; the '
        'amount cannot be more than that.',
      );
    }
    // Ask, don't assume: cash and online land in different totals.
    final method =
        methodArg ??
        (throw AiToolError(
          'Ask the user whether ${summary.displayName} paid by cash or '
          'online. Then pass method=cash or method=online.',
        ));
    // Within the tolerance: capped at the due, as the sheet does.
    return (summary, amount.clamp(0.0, due).toDouble(), method);
  }

  @override
  Future<AiPreview> preview(Map<String, Object?> args) async {
    final (summary, amount, method) = await _check(args);
    final note = args.optString('note');
    final l = ctx.labels;
    final fmt = ctx.formatMoney;
    final after = summary.totalDue - amount;
    return AiPreview(
      title: l.recordPayment,
      rows: [
        (l.customer, summary.displayName),
        (l.amount, fmt(amount)),
        (l.method, l.methodName(method)),
        if (note != null) (l.note, note),
        (l.dueNow, fmt(summary.totalDue)),
        (l.dueAfter, fmt(after > creditEpsilon ? after : 0)),
      ],
    );
  }

  @override
  Future<Object?> run(Map<String, Object?> args) async {
    final (summary, amount, method) = await _check(args);
    final ids = await ctx.payments.recordPayment(
      customerId: summary.id,
      amount: amount,
      method: method,
      note: args.optString('note') ?? '',
      at: ctx.now(),
    );
    final after = await ctx.customer(summary.id);
    return {
      'customer_id': summary.id,
      'customer': summary.displayName,
      'amount': money(amount),
      'method': method,
      'payment_ids': ids,
      'due_before': money(summary.totalDue),
      'due_after': money(after.totalDue),
    };
  }
}
