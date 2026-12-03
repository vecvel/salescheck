import 'package:salescheck_ai/salescheck_ai.dart';

import '../../../domain/entities/product_entity.dart';
import '../../../domain/entities/stock_settings.dart';
import '../../../presentation/products/bloc/products_bloc.dart'
    show isLowOnStock;
import 'common.dart';

Map<String, Object?> _productJson(ProductEntity p, StockSettings settings) => {
  'id': p.id,
  'name': p.name,
  'selling_price': money(p.sellingPrice),
  if (p.unit != null && p.unit!.trim().isNotEmpty) 'unit': p.unit,
  'tracks_stock': p.tracksStock,
  if (p.tracksStock) 'stock': qty(p.stockQty),
  if (p.tracksStock) 'stock_status': p.status(settings).name,
  'type': switch (p.type) {
    ProductType.stock => 'stock',
    ProductType.nonStock => 'non_stock',
    ProductType.service => 'service',
  },
};

/// Catalogue search by name or barcode.
class SearchProductsTool extends AiTool {
  final ShopToolContext ctx;
  const SearchProductsTool(this.ctx);

  static const int _max = 8;

  @override
  AiToolKind get kind => AiToolKind.read;

  @override
  AiToolSpec get spec => const AiToolSpec(
    name: 'search_products',
    description:
        'Finds products in the shop\'s catalogue by name (any part, any '
        'case) or exact barcode. Returns up to 8: id, name, selling '
        'price, unit, whether stock is tracked and the stock left. Use '
        'it before add_sale to get product_id and the price, and to '
        'answer "how many X do I have" or "what is the price of X".',
    parameters: {
      'type': 'object',
      'properties': {
        'query': {
          'type': 'string',
          'description': 'Product name or part of it, or a barcode.',
        },
      },
      'required': ['query'],
    },
  );

  @override
  Future<Object?> run(Map<String, Object?> args) async {
    final q = (args.optString('query') ?? '').toLowerCase();
    final settings = ctx.stockSettings();
    final all = await ctx.products.getProducts();
    final found = q.isEmpty
        ? all
        : all
              .where(
                (p) =>
                    p.name.toLowerCase().contains(q) ||
                    (p.barcode != null && p.barcode!.trim().toLowerCase() == q),
              )
              .toList();
    // Names that start with the query first, then the rest by name.
    found.sort((a, b) {
      final sa = a.name.toLowerCase().startsWith(q) ? 0 : 1;
      final sb = b.name.toLowerCase().startsWith(q) ? 0 : 1;
      return sa != sb
          ? sa - sb
          : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return {
      'count': found.length,
      'products': [for (final p in found.take(_max)) _productJson(p, settings)],
    };
  }
}

/// Products that need restocking under the app's low-stock rules.
class LowStockProductsTool extends AiTool {
  final ShopToolContext ctx;
  const LowStockProductsTool(this.ctx);

  @override
  AiToolKind get kind => AiToolKind.read;

  @override
  AiToolSpec get spec => const AiToolSpec(
    name: 'low_stock_products',
    description:
        'Products that need restocking: low on stock, out of stock or '
        'below zero, by the shop\'s own low-stock thresholds (the same '
        'list as the Low stock filter in the app). Lowest stock first, '
        'with each product\'s threshold.',
    parameters: {
      'type': 'object',
      'properties': {
        'limit': {
          'type': 'integer',
          'description': 'How many products (default 15, at most 25).',
        },
      },
    },
  );

  @override
  Future<Object?> run(Map<String, Object?> args) async {
    final limit = args.limit('limit', fallback: 15);
    final settings = ctx.stockSettings();
    final low =
        (await ctx.products.getProducts())
            .where((p) => isLowOnStock(p.status(settings)))
            .toList()
          ..sort((a, b) => a.stockQty.compareTo(b.stockQty));
    return {
      'count': low.length,
      'products': [
        for (final p in low.take(limit))
          {
            ..._productJson(p, settings),
            'low_stock_threshold': qty(p.effectiveLowThreshold(settings)),
          },
      ],
    };
  }
}
