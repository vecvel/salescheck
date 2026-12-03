import 'package:equatable/equatable.dart';

import 'stock_settings.dart';

/// Tolerance for comparing stock quantities (they are doubles: 0.5 kg etc.).
const double stockEpsilon = 1e-9;

enum ProductType {
  /// Counted units, deducted on each sale.
  stock,

  /// Sold without counting units.
  nonStock,

  /// Work or time, nothing to count.
  service;

  String get dbValue => switch (this) {
        ProductType.stock => 'stock',
        ProductType.nonStock => 'nonstock',
        ProductType.service => 'service',
      };

  static ProductType fromDb(String? value) => switch (value) {
        'nonstock' => ProductType.nonStock,
        'service' => ProductType.service,
        _ => ProductType.stock,
      };
}

enum OutOfStockRule {
  /// Follow the app-wide default from [StockSettings].
  useDefault,

  /// Stop sales beyond what is in stock (minus reserve).
  block,

  /// Warn, record the sale, stock can go below zero.
  allow;

  /// `null` for [useDefault].
  String? get dbValue => switch (this) {
        OutOfStockRule.useDefault => null,
        OutOfStockRule.block => 'block',
        OutOfStockRule.allow => 'allow',
      };

  static OutOfStockRule fromDb(String? value) => switch (value) {
        'block' => OutOfStockRule.block,
        'allow' => OutOfStockRule.allow,
        _ => OutOfStockRule.useDefault,
      };
}

enum StockStatus {
  /// Not a stock-tracked product.
  untracked,
  ok,

  /// 0 < qty <= threshold.
  low,

  /// qty == 0.
  out,

  /// qty < 0 ("Below zero").
  negative,
}

const Object _unset = Object();

class ProductEntity extends Equatable {
  final int? id;
  final String name;
  final ProductType type;
  final double costPrice;
  final double sellingPrice;
  final String? unit;
  final double stockQty;

  /// `null` = use [StockSettings.defaultLowThreshold].
  final double? lowStockThreshold;
  final OutOfStockRule outOfStockRule;

  /// `null` = use [StockSettings.defaultReserve].
  final double? reserve;
  final bool isArchived;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// GST rate in percent (0, 5, 12, 18, 28 …). Copied onto sale lines.
  final double taxRate;

  /// HSN (goods) / SAC (services) code. Copied onto sale lines.
  final String? hsnCode;

  /// Barcode / EAN; unique among non-archived products.
  final String? barcode;

  const ProductEntity({
    this.id,
    required this.name,
    this.type = ProductType.stock,
    this.costPrice = 0,
    this.sellingPrice = 0,
    this.unit,
    this.stockQty = 0,
    this.lowStockThreshold,
    this.outOfStockRule = OutOfStockRule.useDefault,
    this.reserve,
    this.isArchived = false,
    required this.createdAt,
    required this.updatedAt,
    this.taxRate = 0,
    this.hsnCode,
    this.barcode,
  });

  bool get tracksStock => type == ProductType.stock;

  double get margin => sellingPrice - costPrice;

  double effectiveLowThreshold(StockSettings s) =>
      lowStockThreshold ?? s.defaultLowThreshold;

  /// [OutOfStockRule.allow] or [OutOfStockRule.block], never `useDefault`.
  OutOfStockRule effectiveRule(StockSettings s) =>
      outOfStockRule == OutOfStockRule.useDefault ? s.resolvedDefaultRule : outOfStockRule;

  double effectiveReserve(StockSettings s) => reserve ?? s.defaultReserve;

  /// How many units can still be sold: stockQty − reserve under the block
  /// rule, unlimited otherwise (and for products that do not track stock).
  double sellableQty(StockSettings s) {
    if (!tracksStock || effectiveRule(s) != OutOfStockRule.block) {
      return double.infinity;
    }
    return stockQty - effectiveReserve(s);
  }

  StockStatus status(StockSettings s) {
    if (!tracksStock) return StockStatus.untracked;
    if (stockQty < -stockEpsilon) return StockStatus.negative;
    if (stockQty.abs() <= stockEpsilon) return StockStatus.out;
    if (stockQty <= effectiveLowThreshold(s) + stockEpsilon) return StockStatus.low;
    return StockStatus.ok;
  }

  /// Nullable fields ([unit], [lowStockThreshold], [reserve], [id],
  /// [hsnCode], [barcode]) are cleared by passing `null` explicitly.
  ProductEntity copyWith({
    Object? id = _unset,
    String? name,
    ProductType? type,
    double? costPrice,
    double? sellingPrice,
    Object? unit = _unset,
    double? stockQty,
    Object? lowStockThreshold = _unset,
    OutOfStockRule? outOfStockRule,
    Object? reserve = _unset,
    bool? isArchived,
    DateTime? createdAt,
    DateTime? updatedAt,
    double? taxRate,
    Object? hsnCode = _unset,
    Object? barcode = _unset,
  }) {
    return ProductEntity(
      id: identical(id, _unset) ? this.id : id as int?,
      name: name ?? this.name,
      type: type ?? this.type,
      costPrice: costPrice ?? this.costPrice,
      sellingPrice: sellingPrice ?? this.sellingPrice,
      unit: identical(unit, _unset) ? this.unit : unit as String?,
      stockQty: stockQty ?? this.stockQty,
      lowStockThreshold: identical(lowStockThreshold, _unset)
          ? this.lowStockThreshold
          : (lowStockThreshold as num?)?.toDouble(),
      outOfStockRule: outOfStockRule ?? this.outOfStockRule,
      reserve: identical(reserve, _unset) ? this.reserve : (reserve as num?)?.toDouble(),
      isArchived: isArchived ?? this.isArchived,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      taxRate: taxRate ?? this.taxRate,
      hsnCode: identical(hsnCode, _unset) ? this.hsnCode : hsnCode as String?,
      barcode: identical(barcode, _unset) ? this.barcode : barcode as String?,
    );
  }

  @override
  List<Object?> get props => [
        id,
        name,
        type,
        costPrice,
        sellingPrice,
        unit,
        stockQty,
        lowStockThreshold,
        outOfStockRule,
        reserve,
        isArchived,
        createdAt,
        updatedAt,
        taxRate,
        hsnCode,
        barcode,
      ];
}
