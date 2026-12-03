import 'package:salescheck_ai/salescheck_ai.dart';

import '../../../domain/entities/sale_entity.dart';
import 'common.dart';

/// Revenue, profit, paid / pending and best sellers for a period.
class SalesSummaryTool extends AiTool {
  final ShopToolContext ctx;
  const SalesSummaryTool(this.ctx);

  static const periods = [
    'today',
    'yesterday',
    'this_week',
    'this_month',
    'last_month',
    'custom',
  ];

  @override
  AiToolKind get kind => AiToolKind.read;

  @override
  AiToolSpec get spec => const AiToolSpec(
    name: 'sales_summary',
    description:
        'Totals of the shop\'s sales for a period: revenue (final totals '
        'after discounts), profit (revenue minus cost), number of sales, '
        'amount paid, amount still pending (pay-later dues of those '
        'sales) and the top 5 products by revenue. Use it for "how much '
        'did I sell today", "profit this month", "best sellers". '
        'this_week runs from Monday to today; this_month from the 1st to '
        'today. For any other range use period=custom with start_date '
        'and end_date (both days included).',
    parameters: {
      'type': 'object',
      'properties': {
        'period': {'type': 'string', 'enum': periods},
        'start_date': {
          'type': 'string',
          'description': 'YYYY-MM-DD, only for period=custom.',
        },
        'end_date': {
          'type': 'string',
          'description':
              'YYYY-MM-DD, only for period=custom. '
              'Defaults to start_date.',
        },
      },
      'required': ['period'],
    },
  );

  /// First and last day of [period] (inclusive).
  (DateTime, DateTime) range(Map<String, Object?> args) {
    final period = args.optEnum('period', periods);
    final n = ctx.now();
    final today = DateTime(n.year, n.month, n.day);
    switch (period) {
      case 'today':
        return (today, today);
      case 'yesterday':
        final y = DateTime(n.year, n.month, n.day - 1);
        return (y, y);
      case 'this_week':
        return (DateTime(n.year, n.month, n.day - (n.weekday - 1)), today);
      case 'this_month':
        return (DateTime(n.year, n.month, 1), today);
      case 'last_month':
        return (DateTime(n.year, n.month - 1, 1), DateTime(n.year, n.month, 0));
      default:
        final start = parseIsoDate('start_date', args.reqString('start_date'));
        final endText = args.optString('end_date');
        final end = endText == null ? start : parseIsoDate('end_date', endText);
        if (end.isBefore(start)) {
          throw const AiToolError('end_date is before start_date.');
        }
        return (start, end);
    }
  }

  @override
  Future<Object?> run(Map<String, Object?> args) async {
    final (start, end) = range(args);
    final sales = await ctx.sales.getSalesByRange(start, end);
    var revenue = 0.0, profit = 0.0, pending = 0.0;
    final top = <String, _ProductTotal>{};
    for (final s in sales) {
      revenue += s.discountedPrice;
      profit += s.profit;
      pending += s.amountDue;
      // A line's share of the sale discount, so the products add up to
      // the revenue.
      final factor = 1 - s.discount / 100;
      for (final item in s.effectiveItems) {
        final key = item.productId != null
            ? 'p${item.productId}'
            : 'n${item.name.trim().toLowerCase()}';
        final t = top.putIfAbsent(
          key,
          () => _ProductTotal(item.name, item.productId),
        );
        t.quantity += item.quantity;
        t.revenue += item.lineTotal * factor;
      }
    }
    final best = top.values.toList()
      ..sort((a, b) => b.revenue.compareTo(a.revenue));
    return {
      'start_date': isoDate(start),
      'end_date': isoDate(end),
      'sales_count': sales.length,
      'revenue': money(revenue),
      'profit': money(profit),
      'amount_paid': money(revenue - pending),
      'amount_pending': money(pending),
      'top_products': [
        for (final t in best.take(5))
          {
            'name': t.name,
            if (t.productId != null) 'product_id': t.productId,
            'quantity': qty(t.quantity),
            'revenue': money(t.revenue),
          },
      ],
    };
  }
}

class _ProductTotal {
  final String name;
  final int? productId;
  double quantity = 0;
  double revenue = 0;
  _ProductTotal(this.name, this.productId);
}

/// The latest sales, optionally for one customer.
class RecentSalesTool extends AiTool {
  final ShopToolContext ctx;
  const RecentSalesTool(this.ctx);

  @override
  AiToolKind get kind => AiToolKind.read;

  @override
  AiToolSpec get spec => const AiToolSpec(
    name: 'recent_sales',
    description:
        'The latest sales, newest first: invoice number, date, items, '
        'total, paid or pay later and what is still due. Pass '
        'customer_id (from find_customer) for one customer\'s sales.',
    parameters: {
      'type': 'object',
      'properties': {
        'limit': {
          'type': 'integer',
          'description': 'How many sales (default 10, at most 25).',
        },
        'customer_id': {'type': 'integer'},
      },
    },
  );

  @override
  Future<Object?> run(Map<String, Object?> args) async {
    final limit = args.limit('limit', fallback: 10);
    final customerId = args.optInt('customer_id');
    final List<SaleEntity> sales;
    if (customerId != null) {
      await ctx.customer(customerId);
      sales = await ctx.customers.getSalesForCustomer(customerId);
    } else {
      sales = await ctx.sales.getAllSales();
    }
    return {
      'count': sales.length,
      'sales': [for (final s in sales.take(limit)) saleJson(s)],
    };
  }
}
