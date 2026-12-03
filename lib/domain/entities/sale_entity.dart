import 'package:equatable/equatable.dart';

import 'sale_item_entity.dart';

export 'sale_item_entity.dart';

/// Summary values of a sale computed from its lines (see
/// [SaleEntity.summaryFrom]). They map onto the sale row's columns:
/// label → productName, totalCost → buyingPrice, subtotal → sellingPrice,
/// finalTotal → discountedPrice.
class SaleSummary extends Equatable {
  final String label;

  /// Σ lineCost.
  final double totalCost;

  /// Σ lineTotal (after line discounts, before the sale discount).
  final double subtotal;

  /// subtotal × (1 − saleDiscount/100).
  final double finalTotal;

  const SaleSummary({
    required this.label,
    required this.totalCost,
    required this.subtotal,
    required this.finalTotal,
  });

  double get profit => finalTotal - totalCost;

  @override
  List<Object?> get props => [label, totalCost, subtotal, finalTotal];
}

const Object _unset = Object();

/// Sale status values (`SaleEntity.status`).
abstract final class SaleStatus {
  static const paid = 'paid';
  static const payLater = 'pay later';
}

class SaleEntity extends Equatable {
  final int? id;

  /// Summary label: first line name, or "{first} +{n} more".
  final String productName;

  /// Total cost (Σ lineCost).
  final double buyingPrice;

  /// Subtotal (Σ lineTotal, after line discounts, before sale discount).
  final double sellingPrice;

  /// Final total after the sale discount.
  final double discountedPrice;

  /// Sale-level discount % (0–100).
  final double discount;
  final String paymentType; // cash, online
  final String status; // paid, pay later
  final String? customerName;
  final String? customerPhone;
  final String? countryCode;
  final String? notes;
  final DateTime timestamp;
  final bool isClosed;
  final String? activities;
  final List<String>? images;

  /// Line items. Empty on sales built by old code paths; use [effectiveItems].
  final List<SaleItemEntity> items;

  /// The customer this sale belongs to (`customers.id`). [customerName],
  /// [customerPhone] and [countryCode] are the sale-time snapshot.
  final int? customerId;

  /// e.g. `INV-0042`; assigned by `SalesRepository.addSale`.
  final String? invoiceNumber;

  /// Σ payments recorded against this sale (loaded with the sale; read-only:
  /// the repositories ignore it on writes).
  final double amountPaid;

  const SaleEntity({
    this.id,
    required this.productName,
    required this.buyingPrice,
    required this.sellingPrice,
    required this.discountedPrice,
    required this.discount,
    required this.paymentType,
    required this.status,
    this.customerName,
    this.customerPhone,
    this.countryCode,
    this.notes,
    required this.timestamp,
    this.isClosed = false,
    this.activities,
    this.images,
    this.items = const [],
    this.customerId,
    this.invoiceNumber,
    this.amountPaid = 0,
  });

  bool get isPayLater => status == SaleStatus.payLater;

  /// What the customer still owes on this sale: final total − [amountPaid]
  /// for a pay-later sale (never below 0), and 0 for a paid sale (recorded
  /// as paid, or flipped to paid when its payments reached the total).
  double get amountDue => dueFor(status, discountedPrice, amountPaid);

  /// The [amountDue] rule for raw values (used by repositories).
  static double dueFor(String status, double total, double paid) {
    if (status != SaleStatus.payLater) return 0;
    final due = total - paid;
    return due > 0.005 ? due : 0;
  }

  bool get hasDue => amountDue > 0;

  double get profit => discountedPrice - buyingPrice;

  /// [items], or one manual line built from the summary fields when empty.
  List<SaleItemEntity> get effectiveItems => items.isNotEmpty
      ? items
      : [
          SaleItemEntity.manual(
            name: productName,
            cost: buyingPrice,
            price: sellingPrice,
          ),
        ];

  /// True for today's simple sale: a single hand-typed line.
  bool get isSimple {
    final lines = effectiveItems;
    return lines.length == 1 && lines.first.isManual;
  }

  /// Label for a list of lines: the first name, or "{first} +{n} more".
  /// Pass [moreLabel] (e.g. `l10n.moreItems`) to localise the multi-line form.
  static String labelFor(
    List<SaleItemEntity> items, {
    String Function(String first, int more)? moreLabel,
  }) {
    if (items.isEmpty) return '';
    final first = items.first.name;
    if (items.length == 1) return first;
    final more = items.length - 1;
    return moreLabel != null ? moreLabel(first, more) : '$first +$more more';
  }

  /// Computes the sale summary from its lines, the same way for UI and repo.
  static SaleSummary summaryFrom(
    List<SaleItemEntity> items,
    double saleDiscountPercent, {
    String Function(String first, int more)? moreLabel,
  }) {
    var cost = 0.0;
    var subtotal = 0.0;
    for (final i in items) {
      cost += i.lineCost;
      subtotal += i.lineTotal;
    }
    return SaleSummary(
      label: labelFor(items, moreLabel: moreLabel),
      totalCost: cost,
      subtotal: subtotal,
      finalTotal: subtotal * (1 - saleDiscountPercent / 100),
    );
  }

  /// Nullable fields are cleared by passing `null` explicitly.
  SaleEntity copyWith({
    Object? id = _unset,
    String? productName,
    double? buyingPrice,
    double? sellingPrice,
    double? discountedPrice,
    double? discount,
    String? paymentType,
    String? status,
    Object? customerName = _unset,
    Object? customerPhone = _unset,
    Object? countryCode = _unset,
    Object? notes = _unset,
    DateTime? timestamp,
    bool? isClosed,
    Object? activities = _unset,
    Object? images = _unset,
    List<SaleItemEntity>? items,
    Object? customerId = _unset,
    Object? invoiceNumber = _unset,
    double? amountPaid,
  }) {
    return SaleEntity(
      id: identical(id, _unset) ? this.id : id as int?,
      productName: productName ?? this.productName,
      buyingPrice: buyingPrice ?? this.buyingPrice,
      sellingPrice: sellingPrice ?? this.sellingPrice,
      discountedPrice: discountedPrice ?? this.discountedPrice,
      discount: discount ?? this.discount,
      paymentType: paymentType ?? this.paymentType,
      status: status ?? this.status,
      customerName:
          identical(customerName, _unset) ? this.customerName : customerName as String?,
      customerPhone:
          identical(customerPhone, _unset) ? this.customerPhone : customerPhone as String?,
      countryCode:
          identical(countryCode, _unset) ? this.countryCode : countryCode as String?,
      notes: identical(notes, _unset) ? this.notes : notes as String?,
      timestamp: timestamp ?? this.timestamp,
      isClosed: isClosed ?? this.isClosed,
      activities: identical(activities, _unset) ? this.activities : activities as String?,
      images: identical(images, _unset) ? this.images : images as List<String>?,
      items: items ?? this.items,
      customerId: identical(customerId, _unset) ? this.customerId : customerId as int?,
      invoiceNumber: identical(invoiceNumber, _unset)
          ? this.invoiceNumber
          : invoiceNumber as String?,
      amountPaid: amountPaid ?? this.amountPaid,
    );
  }

  @override
  List<Object?> get props => [
        id,
        productName,
        buyingPrice,
        sellingPrice,
        discountedPrice,
        discount,
        paymentType,
        status,
        customerName,
        customerPhone,
        countryCode,
        notes,
        timestamp,
        isClosed,
        activities,
        images,
        items,
        customerId,
        invoiceNumber,
        amountPaid,
      ];
}
