import 'package:equatable/equatable.dart';

import 'product_entity.dart';

enum SaleItemType {
  /// Typed in by hand, not linked to a product.
  manual,
  stock,
  nonStock,
  service;

  String get dbValue => switch (this) {
        SaleItemType.manual => 'manual',
        SaleItemType.stock => 'stock',
        SaleItemType.nonStock => 'nonstock',
        SaleItemType.service => 'service',
      };

  static SaleItemType fromDb(String? value) => switch (value) {
        'stock' => SaleItemType.stock,
        'nonstock' => SaleItemType.nonStock,
        'service' => SaleItemType.service,
        _ => SaleItemType.manual,
      };

  static SaleItemType fromProductType(ProductType type) => switch (type) {
        ProductType.stock => SaleItemType.stock,
        ProductType.nonStock => SaleItemType.nonStock,
        ProductType.service => SaleItemType.service,
      };
}

const Object _unset = Object();

/// One line of a sale. Name and prices are snapshots taken at sale time, so
/// editing a product later never changes old sales.
class SaleItemEntity extends Equatable {
  final int? id;
  final int? productId;
  final String name;
  final SaleItemType itemType;
  final double quantity;
  final double unitCost;
  final double unitPrice;

  /// Per-line discount, 0–100.
  final double discountPercent;

  /// GST % snapshot from the product (0 for manual lines).
  final double taxRate;

  /// HSN/SAC code snapshot from the product (`null` for manual lines).
  final String? hsnCode;

  const SaleItemEntity({
    this.id,
    this.productId,
    required this.name,
    this.itemType = SaleItemType.manual,
    this.quantity = 1,
    required this.unitCost,
    required this.unitPrice,
    this.discountPercent = 0,
    this.taxRate = 0,
    this.hsnCode,
  });

  /// A hand-typed line (today's "simple" sale): qty 1, no product.
  factory SaleItemEntity.manual({
    required String name,
    required double cost,
    required double price,
  }) =>
      SaleItemEntity(name: name, unitCost: cost, unitPrice: price);

  /// A line pre-filled from a catalogue product (qty 1 by default), with the
  /// product's GST rate and HSN code.
  factory SaleItemEntity.fromProduct(ProductEntity product, {double quantity = 1}) =>
      SaleItemEntity(
        productId: product.id,
        name: product.name,
        itemType: SaleItemType.fromProductType(product.type),
        quantity: quantity,
        unitCost: product.costPrice,
        unitPrice: product.sellingPrice,
        taxRate: product.taxRate,
        hsnCode: product.hsnCode,
      );

  double get lineCost => unitCost * quantity;
  double get lineTotal => unitPrice * quantity * (1 - discountPercent / 100);
  double get lineProfit => lineTotal - lineCost;
  bool get isManual => itemType == SaleItemType.manual;

  /// True when this line is linked to a catalogue product. Whether it moves
  /// stock depends on that product's *current* type (see
  /// `ProductEntity.tracksStock`), not on the [itemType] saved with the line,
  /// so changing a product's type later keeps edits and deletes consistent.
  bool get linksProduct => productId != null;

  SaleItemEntity copyWith({
    Object? id = _unset,
    Object? productId = _unset,
    String? name,
    SaleItemType? itemType,
    double? quantity,
    double? unitCost,
    double? unitPrice,
    double? discountPercent,
    double? taxRate,
    Object? hsnCode = _unset,
  }) {
    return SaleItemEntity(
      id: identical(id, _unset) ? this.id : id as int?,
      productId: identical(productId, _unset) ? this.productId : productId as int?,
      name: name ?? this.name,
      itemType: itemType ?? this.itemType,
      quantity: quantity ?? this.quantity,
      unitCost: unitCost ?? this.unitCost,
      unitPrice: unitPrice ?? this.unitPrice,
      discountPercent: discountPercent ?? this.discountPercent,
      taxRate: taxRate ?? this.taxRate,
      hsnCode: identical(hsnCode, _unset) ? this.hsnCode : hsnCode as String?,
    );
  }

  @override
  List<Object?> get props =>
      [id, productId, name, itemType, quantity, unitCost, unitPrice, discountPercent, taxRate, hsnCode];
}
