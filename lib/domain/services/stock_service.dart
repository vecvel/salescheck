import 'package:equatable/equatable.dart';

import '../entities/product_entity.dart';
import '../entities/sale_item_entity.dart';
import '../entities/stock_settings.dart';
import '../repositories/product_repository.dart';
import '../repositories/sales_repository.dart';

/// Stock check result for one stock-tracked product of a sale (lines of the
/// same product are summed).
class StockIssue extends Equatable {
  final ProductEntity product;

  /// Units this sale asks for.
  final double requested;

  /// Units this same sale already took before (when editing), 0 otherwise.
  final double previous;

  /// Units available to this sale: current stock + [previous].
  final double available;

  /// [available] minus reserve under the block rule; infinity under allow.
  final double sellable;

  /// Effective rule: [OutOfStockRule.allow] or [OutOfStockRule.block].
  final OutOfStockRule rule;

  /// Block rule and [requested] > [sellable]: the sale must not be saved.
  final bool blocked;

  /// Stock would drop below zero (allow rule).
  final bool goesNegative;

  /// Stock would end at or below the low-stock threshold (and not negative).
  final bool goesLow;

  const StockIssue({
    required this.product,
    required this.requested,
    required this.previous,
    required this.available,
    required this.sellable,
    required this.rule,
    required this.blocked,
    required this.goesNegative,
    required this.goesLow,
  });

  /// Stock left after this sale.
  double get remaining => available - requested;

  bool get needsAttention => blocked || goesNegative || goesLow;

  @override
  List<Object?> get props =>
      [product, requested, previous, available, sellable, rule, blocked, goesNegative, goesLow];
}

/// Thrown by the sales repository when a sale breaks a block rule.
class InsufficientStockException implements Exception {
  /// The blocked lines.
  final List<StockIssue> issues;
  const InsufficientStockException(this.issues);

  @override
  String toString() =>
      'InsufficientStockException: ${issues.map((i) => i.product.name).join(', ')}';
}

class StockService {
  final ProductRepository products;
  final SalesRepository sales;

  StockService({required this.products, required this.sales});

  /// Checks [items] against current stock. When editing, pass the sale's id
  /// as [excludeSaleId] so its own earlier quantities count as available.
  /// Returns one [StockIssue] per stock-tracked product, in line order.
  Future<List<StockIssue>> checkSale(
    List<SaleItemEntity> items,
    StockSettings settings, {
    int? excludeSaleId,
  }) async {
    final requested = demandOf(items);
    if (requested.isEmpty) return const [];
    final previous = excludeSaleId == null
        ? const <int, double>{}
        : demandOf(await sales.getSaleItems(excludeSaleId));
    final found = await products.getProductsByIds(requested.keys);
    return evaluate(
      requested: requested,
      previous: previous,
      products: found,
      settings: settings,
    );
  }

  /// Units per product id taken by the product-linked lines of a sale.
  /// Whether a product's units actually move is decided by its current type:
  /// [evaluate] and the repository skip products that don't track stock.
  static Map<int, double> demandOf(Iterable<SaleItemEntity> items) {
    final result = <int, double>{};
    for (final item in items) {
      if (!item.linksProduct) continue;
      result[item.productId!] = (result[item.productId!] ?? 0) + item.quantity;
    }
    return result;
  }

  /// Pure check used by [checkSale] and inside the repository transaction.
  /// Flags are only raised when this sale takes more than it already took,
  /// so editing an old sale without changing quantities never warns.
  static List<StockIssue> evaluate({
    required Map<int, double> requested,
    required Map<int, double> previous,
    required Map<int, ProductEntity> products,
    required StockSettings settings,
  }) {
    final issues = <StockIssue>[];
    requested.forEach((productId, qty) {
      final product = products[productId];
      if (product == null || !product.tracksStock) return;
      final prev = previous[productId] ?? 0;
      final available = product.stockQty + prev;
      final rule = product.effectiveRule(settings);
      final sellable = rule == OutOfStockRule.block
          ? available - product.effectiveReserve(settings)
          : double.infinity;
      final takesMore = qty > prev + stockEpsilon;
      final after = available - qty;
      final blocked = takesMore && rule == OutOfStockRule.block && qty > sellable + stockEpsilon;
      final goesNegative = takesMore && after < -stockEpsilon;
      final goesLow = takesMore &&
          !goesNegative &&
          after <= product.effectiveLowThreshold(settings) + stockEpsilon;
      issues.add(StockIssue(
        product: product,
        requested: qty,
        previous: prev,
        available: available,
        sellable: sellable,
        rule: rule,
        blocked: blocked,
        goesNegative: goesNegative,
        goesLow: goesLow,
      ));
    });
    return issues;
  }
}
