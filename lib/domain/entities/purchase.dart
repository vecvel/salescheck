import 'package:equatable/equatable.dart';

/// One line of a purchase (stock-in). [productId] links a catalogue product
/// (its stock goes up by [quantity] when it tracks stock).
class PurchaseItem extends Equatable {
  final int? id;
  final int? productId;
  final String name;
  final double quantity;
  final double unitCost;

  const PurchaseItem({
    this.id,
    this.productId,
    required this.name,
    required this.quantity,
    required this.unitCost,
  });

  double get lineTotal => quantity * unitCost;

  PurchaseItem copyWith({
    int? id,
    int? productId,
    String? name,
    double? quantity,
    double? unitCost,
  }) =>
      PurchaseItem(
        id: id ?? this.id,
        productId: productId ?? this.productId,
        name: name ?? this.name,
        quantity: quantity ?? this.quantity,
        unitCost: unitCost ?? this.unitCost,
      );

  @override
  List<Object?> get props => [id, productId, name, quantity, unitCost];
}

/// Stock bought from a supplier (tables `purchases` + `purchase_items`).
class Purchase extends Equatable {
  final int? id;
  final String? supplierName;
  final String? supplierPhone;
  final String? billNumber;
  final String? notes;

  /// `cash` | `online` | `credit` (free text; defaults to cash).
  final String paymentType;

  /// Bill total. `PurchaseRepository.addPurchase` stores Σ item lineTotal
  /// when [items] is not empty, else this value.
  final double total;
  final DateTime timestamp;
  final List<PurchaseItem> items;

  const Purchase({
    this.id,
    this.supplierName,
    this.supplierPhone,
    this.billNumber,
    this.notes,
    this.paymentType = 'cash',
    this.total = 0,
    required this.timestamp,
    this.items = const [],
  });

  double get itemsTotal => items.fold(0.0, (s, i) => s + i.lineTotal);

  Purchase copyWith({
    int? id,
    String? supplierName,
    String? supplierPhone,
    String? billNumber,
    String? notes,
    String? paymentType,
    double? total,
    DateTime? timestamp,
    List<PurchaseItem>? items,
  }) =>
      Purchase(
        id: id ?? this.id,
        supplierName: supplierName ?? this.supplierName,
        supplierPhone: supplierPhone ?? this.supplierPhone,
        billNumber: billNumber ?? this.billNumber,
        notes: notes ?? this.notes,
        paymentType: paymentType ?? this.paymentType,
        total: total ?? this.total,
        timestamp: timestamp ?? this.timestamp,
        items: items ?? this.items,
      );

  @override
  List<Object?> get props => [
        id,
        supplierName,
        supplierPhone,
        billNumber,
        notes,
        paymentType,
        total,
        timestamp,
        items,
      ];
}
