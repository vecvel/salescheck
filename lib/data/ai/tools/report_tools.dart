import 'package:salescheck_ai/salescheck_ai.dart';

import '../../../domain/entities/sale_entity.dart';
import 'common.dart';

/// The report tools: sales_report.
List<AiTool> reportTools(ShopToolContext ctx) => [SalesReportTool(ctx)];

/// The first and last day (inclusive) from required `start_date` and
/// `end_date`. Missing dates become an "Ask the user" error naming
/// [what] (e.g. "the sales report").
(DateTime, DateTime) requiredRange(Map<String, Object?> args, String what) {
  final startText = args.optString('start_date');
  final endText = args.optString('end_date');
  if (startText == null || endText == null) {
    throw AiToolError(
      'Ask the user which dates $what should cover (a start date and an '
      'end date, or a period like "this month").',
    );
  }
  final start = parseIsoDate('start_date', startText);
  final end = parseIsoDate('end_date', endText);
  if (end.isBefore(start)) {
    throw const AiToolError('end_date is before start_date.');
  }
  return (start, end);
}

/// Monday of the week [d] falls in (weeks run Monday to Sunday, like
/// sales_summary's this_week).
DateTime weekStart(DateTime d) =>
    DateTime(d.year, d.month, d.day - (d.weekday - 1));

/// Totals and grouped rows of the sales in a date range, computed the way
/// the Analytics page does: revenue = Σ final totals after discounts,
/// profit = Σ (final total − cost), collected = revenue − still due.
class SalesReportTool extends AiTool {
  final ShopToolContext ctx;
  const SalesReportTool(this.ctx);

  static const groups = [
    'none',
    'day',
    'week',
    'month',
    'product',
    'customer',
    'payment_method',
  ];

  /// Most grouped rows in a result (a month of days fits).
  static const int maxGroups = 31;

  @override
  AiToolKind get kind => AiToolKind.read;

  @override
  AiToolSpec get spec => const AiToolSpec(
    name: 'sales_report',
    description:
        'Sales report for a date range: number of sales, revenue (final '
        'totals after discounts), profit, amount collected and amount '
        'still due, optionally grouped by day, week (Monday to Sunday), '
        'month, product, customer or payment method. start_date and '
        'end_date are required: work out "this month" or "last week" from '
        "today's date yourself, but if the user named no period, ask "
        'them; never guess. Optional filters: payment status, '
        'customer_id (from find_customer), product_id (from '
        'search_products; then revenue and profit are that product\'s '
        'lines only).',
    parameters: {
      'type': 'object',
      'properties': {
        'start_date': {
          'type': 'string',
          'description': 'First day, YYYY-MM-DD (included).',
        },
        'end_date': {
          'type': 'string',
          'description': 'Last day, YYYY-MM-DD (included).',
        },
        'group_by': {
          'type': 'string',
          'enum': groups,
          'description': 'How to split the totals. Default none.',
        },
        'payment': {
          'type': 'string',
          'enum': ['paid', 'pay_later'],
          'description': 'Only paid sales, or only pay-later sales.',
        },
        'customer_id': {
          'type': 'integer',
          'description': 'Only this customer\'s sales.',
        },
        'product_id': {
          'type': 'integer',
          'description': 'Only sales of this product.',
        },
      },
      'required': ['start_date', 'end_date'],
    },
  );

  @override
  Future<Object?> run(Map<String, Object?> args) async {
    final (start, end) = requiredRange(args, 'the sales report');
    final groupBy = args.optEnum('group_by', groups, fallback: 'none');
    final payment = args.optString('payment') == null
        ? null
        : args.optEnum('payment', const ['paid', 'pay_later']);
    final customerId = args.optInt('customer_id');
    final productId = args.optInt('product_id');

    final filters = <String, Object?>{};
    if (payment != null) filters['payment'] = payment;
    if (customerId != null) {
      final c = await ctx.customer(customerId);
      filters['customer'] = c.displayName;
      filters['customer_id'] = customerId;
    }
    if (productId != null) {
      final p = await ctx.products.getProduct(productId);
      if (p == null) {
        throw AiToolError(
          'No product with id $productId. Use search_products to get the '
          'right id.',
        );
      }
      filters['product'] = p.name;
      filters['product_id'] = productId;
    }

    final all = await ctx.sales.getSalesByRange(start, end);
    final sales = [
      for (final s in all)
        if ((payment == null || s.isPayLater == (payment == 'pay_later')) &&
            (customerId == null || s.customerId == customerId) &&
            (productId == null ||
                s.effectiveItems.any((i) => i.productId == productId)))
          s,
    ];

    final totals = _Totals();
    for (final s in sales) {
      totals.addSale(s, productId: productId);
    }

    final result = <String, Object?>{
      'start_date': isoDate(start),
      'end_date': isoDate(end),
      if (filters.isNotEmpty) 'filters': filters,
      'totals': totals.toJson(productOnly: productId != null),
    };
    if (productId != null) {
      result['note'] =
          'Revenue and profit are this product\'s lines only (their share '
          'of each sale discount); collected and due are not split by '
          'product.';
    }
    if (groupBy != 'none') {
      final rows = _group(sales, groupBy, productId: productId);
      result['group_by'] = groupBy;
      result['groups'] = rows.take(maxGroups).toList();
      if (rows.length > maxGroups) {
        result['more_groups'] = rows.length - maxGroups;
      }
    }
    return result;
  }

  List<Map<String, Object?>> _group(
    List<SaleEntity> sales,
    String groupBy, {
    int? productId,
  }) {
    final byKey = <String, _Totals>{};
    final keys = <String, Map<String, Object?>>{};

    void add(String key, Map<String, Object?> Function() id, SaleEntity s) {
      keys.putIfAbsent(key, id);
      byKey.putIfAbsent(key, _Totals.new).addSale(s, productId: productId);
    }

    if (groupBy == 'product') {
      final lines = <String, _Totals>{};
      for (final s in sales) {
        final factor = 1 - s.discount / 100;
        final counted = <String>{};
        for (final item in s.effectiveItems) {
          if (productId != null && item.productId != productId) continue;
          final key = item.productId != null
              ? 'p${item.productId}'
              : 'n${item.name.trim().toLowerCase()}';
          // Sales arrive newest first: the latest name wins.
          keys.putIfAbsent(
            key,
            () => {
              'product': item.name.trim(),
              if (item.productId != null) 'product_id': item.productId,
            },
          );
          final t = lines.putIfAbsent(key, _Totals.new);
          if (counted.add(key)) t.count++;
          t.quantity += item.quantity;
          t.revenue += item.lineTotal * factor;
          t.profit += item.lineTotal * factor - item.lineCost;
        }
      }
      final order = lines.keys.toList()
        ..sort((a, b) => lines[b]!.revenue.compareTo(lines[a]!.revenue));
      return [
        for (final k in order)
          {...keys[k]!, ...lines[k]!.toJson(productOnly: true)},
      ];
    }

    for (final s in sales) {
      switch (groupBy) {
        case 'day':
          final d = isoDate(s.timestamp);
          add(d, () => {'date': d}, s);
        case 'week':
          final w = weekStart(s.timestamp);
          final k = isoDate(w);
          add(
            k,
            () => {
              'week_start': k,
              'week_end': isoDate(DateTime(w.year, w.month, w.day + 6)),
            },
            s,
          );
        case 'month':
          final m = isoDate(s.timestamp).substring(0, 7);
          add(m, () => {'month': m}, s);
        case 'customer':
          final name = s.customerName?.trim() ?? '';
          if (s.customerId != null) {
            add(
              'c${s.customerId}',
              () => {'customer': name, 'customer_id': s.customerId},
              s,
            );
          } else if (name.isNotEmpty) {
            add('n${name.toLowerCase()}', () => {'customer': name}, s);
          } else {
            add('walk_in', () => {'customer': null, 'walk_in': true}, s);
          }
        case 'payment_method':
          add(s.paymentType, () => {'payment_method': s.paymentType}, s);
      }
    }
    final order = keys.keys.toList();
    if (groupBy == 'day' || groupBy == 'week' || groupBy == 'month') {
      order.sort(); // ISO keys sort by date, oldest first.
    } else {
      order.sort((a, b) => byKey[b]!.revenue.compareTo(byKey[a]!.revenue));
    }
    return [
      for (final k in order)
        {...keys[k]!, ...byKey[k]!.toJson(productOnly: productId != null)},
    ];
  }
}

class _Totals {
  int count = 0;
  double revenue = 0;
  double profit = 0;
  double due = 0;
  double quantity = 0;

  void addSale(SaleEntity s, {int? productId}) {
    count++;
    if (productId == null) {
      revenue += s.discountedPrice;
      profit += s.profit;
      due += s.amountDue;
      return;
    }
    final factor = 1 - s.discount / 100;
    for (final item in s.effectiveItems) {
      if (item.productId != productId) continue;
      quantity += item.quantity;
      revenue += item.lineTotal * factor;
      profit += item.lineTotal * factor - item.lineCost;
    }
  }

  Map<String, Object?> toJson({required bool productOnly}) => productOnly
      ? {
          'sales_count': count,
          'quantity': qty(quantity),
          'revenue': money(revenue),
          'profit': money(profit),
        }
      : {
          'sales_count': count,
          'revenue': money(revenue),
          'profit': money(profit),
          'collected': money(revenue - due),
          'still_due': money(due),
        };
}
