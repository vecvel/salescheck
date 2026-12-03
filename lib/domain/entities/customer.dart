import 'package:equatable/equatable.dart';

enum CustomerType {
  individual,
  business;

  String get dbValue => name;

  static CustomerType fromDb(String? value) =>
      value == 'business' ? CustomerType.business : CustomerType.individual;
}

const Object _unset = Object();

/// A customer of the shop (table `customers`). [phone] is digits only, the
/// national number (see `normalizePhone`); (countryCode, phone) is unique.
class Customer extends Equatable {
  final int? id;
  final String name;
  final String phone;
  final String countryCode;
  final CustomerType type;
  final String? businessName;
  final String? gstin;
  final String? pan;
  final String? email;
  final String? billingAddress1;
  final String? billingAddress2;
  final String? billingCity;
  final String? billingState;
  final String? billingPincode;
  final bool shippingSameAsBilling;
  final String? shippingAddress1;
  final String? shippingAddress2;
  final String? shippingCity;
  final String? shippingState;
  final String? shippingPincode;
  final String? notes;

  /// Amount the customer already owed before using the app (₹). Counted as
  /// due first when payments are allocated.
  final double openingBalance;
  final bool isArchived;
  final DateTime createdAt;
  final DateTime updatedAt;

  const Customer({
    this.id,
    required this.name,
    required this.phone,
    this.countryCode = '+91',
    this.type = CustomerType.individual,
    this.businessName,
    this.gstin,
    this.pan,
    this.email,
    this.billingAddress1,
    this.billingAddress2,
    this.billingCity,
    this.billingState,
    this.billingPincode,
    this.shippingSameAsBilling = true,
    this.shippingAddress1,
    this.shippingAddress2,
    this.shippingCity,
    this.shippingState,
    this.shippingPincode,
    this.notes,
    this.openingBalance = 0,
    this.isArchived = false,
    required this.createdAt,
    required this.updatedAt,
  });

  bool get isBusiness => type == CustomerType.business;

  /// Business name for a business customer when set, else [name].
  String get displayName {
    final b = businessName?.trim();
    if (isBusiness && b != null && b.isNotEmpty) return b;
    return name;
  }

  /// `+91 9876543210`.
  String get fullPhone => '$countryCode $phone';

  /// Nullable fields are cleared by passing `null` explicitly.
  Customer copyWith({
    Object? id = _unset,
    String? name,
    String? phone,
    String? countryCode,
    CustomerType? type,
    Object? businessName = _unset,
    Object? gstin = _unset,
    Object? pan = _unset,
    Object? email = _unset,
    Object? billingAddress1 = _unset,
    Object? billingAddress2 = _unset,
    Object? billingCity = _unset,
    Object? billingState = _unset,
    Object? billingPincode = _unset,
    bool? shippingSameAsBilling,
    Object? shippingAddress1 = _unset,
    Object? shippingAddress2 = _unset,
    Object? shippingCity = _unset,
    Object? shippingState = _unset,
    Object? shippingPincode = _unset,
    Object? notes = _unset,
    double? openingBalance,
    bool? isArchived,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    String? s(Object? v, String? current) =>
        identical(v, _unset) ? current : v as String?;
    return Customer(
      id: identical(id, _unset) ? this.id : id as int?,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      countryCode: countryCode ?? this.countryCode,
      type: type ?? this.type,
      businessName: s(businessName, this.businessName),
      gstin: s(gstin, this.gstin),
      pan: s(pan, this.pan),
      email: s(email, this.email),
      billingAddress1: s(billingAddress1, this.billingAddress1),
      billingAddress2: s(billingAddress2, this.billingAddress2),
      billingCity: s(billingCity, this.billingCity),
      billingState: s(billingState, this.billingState),
      billingPincode: s(billingPincode, this.billingPincode),
      shippingSameAsBilling: shippingSameAsBilling ?? this.shippingSameAsBilling,
      shippingAddress1: s(shippingAddress1, this.shippingAddress1),
      shippingAddress2: s(shippingAddress2, this.shippingAddress2),
      shippingCity: s(shippingCity, this.shippingCity),
      shippingState: s(shippingState, this.shippingState),
      shippingPincode: s(shippingPincode, this.shippingPincode),
      notes: s(notes, this.notes),
      openingBalance: openingBalance ?? this.openingBalance,
      isArchived: isArchived ?? this.isArchived,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  List<Object?> get props => [
        id,
        name,
        phone,
        countryCode,
        type,
        businessName,
        gstin,
        pan,
        email,
        billingAddress1,
        billingAddress2,
        billingCity,
        billingState,
        billingPincode,
        shippingSameAsBilling,
        shippingAddress1,
        shippingAddress2,
        shippingCity,
        shippingState,
        shippingPincode,
        notes,
        openingBalance,
        isArchived,
        createdAt,
        updatedAt,
      ];
}

/// A customer with their totals, as listed on the Customers tab.
///
/// * [totalBilled]: Σ final totals of the customer's sales (opening balance
///   not included).
/// * [totalDue]: opening balance still unpaid + Σ `SaleEntity.amountDue`.
/// * [totalPaid]: openingBalance + totalBilled − totalDue (everything
///   settled: sales recorded as paid, plus payments).
class CustomerSummary extends Equatable {
  final Customer customer;
  final double totalBilled;
  final double totalPaid;
  final double totalDue;

  /// Σ sale profit (final total − cost).
  final double totalProfit;
  final int salesCount;

  /// Sales with an amount still due (pay-later, not fully paid).
  final int dueSalesCount;
  final DateTime? lastSaleAt;

  const CustomerSummary({
    required this.customer,
    this.totalBilled = 0,
    this.totalPaid = 0,
    this.totalDue = 0,
    this.totalProfit = 0,
    this.salesCount = 0,
    this.dueSalesCount = 0,
    this.lastSaleAt,
  });

  int get id => customer.id!;
  String get displayName => customer.displayName;
  String get phone => customer.phone;
  bool get hasDue => totalDue > 0.005;

  @override
  List<Object?> get props => [
        customer,
        totalBilled,
        totalPaid,
        totalDue,
        totalProfit,
        salesCount,
        dueSalesCount,
        lastSaleAt,
      ];
}
