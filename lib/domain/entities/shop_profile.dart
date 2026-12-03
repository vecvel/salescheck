import 'package:equatable/equatable.dart';

const Object _unset = Object();

/// The shop's own details (the single `settings` row), used on invoices,
/// reminders and UPI links.
class ShopProfile extends Equatable {
  final String? businessName;
  final String? shopOwnerName;
  final String? phone;
  final String? email;
  final String? address;

  /// State name as in `indianStates` (gst.dart).
  final String? state;
  final String? gstin;
  final String? upiId;

  /// Prefix of new invoice numbers, e.g. `INV-` → `INV-0001`.
  final String invoicePrefix;

  /// Number the next sale's invoice gets.
  final int nextInvoiceNumber;

  const ShopProfile({
    this.businessName,
    this.shopOwnerName,
    this.phone,
    this.email,
    this.address,
    this.state,
    this.gstin,
    this.upiId,
    this.invoicePrefix = 'INV-',
    this.nextInvoiceNumber = 1,
  });

  /// Nullable fields are cleared by passing `null` explicitly.
  ShopProfile copyWith({
    Object? businessName = _unset,
    Object? shopOwnerName = _unset,
    Object? phone = _unset,
    Object? email = _unset,
    Object? address = _unset,
    Object? state = _unset,
    Object? gstin = _unset,
    Object? upiId = _unset,
    String? invoicePrefix,
    int? nextInvoiceNumber,
  }) {
    String? s(Object? v, String? current) =>
        identical(v, _unset) ? current : v as String?;
    return ShopProfile(
      businessName: s(businessName, this.businessName),
      shopOwnerName: s(shopOwnerName, this.shopOwnerName),
      phone: s(phone, this.phone),
      email: s(email, this.email),
      address: s(address, this.address),
      state: s(state, this.state),
      gstin: s(gstin, this.gstin),
      upiId: s(upiId, this.upiId),
      invoicePrefix: invoicePrefix ?? this.invoicePrefix,
      nextInvoiceNumber: nextInvoiceNumber ?? this.nextInvoiceNumber,
    );
  }

  @override
  List<Object?> get props => [
        businessName,
        shopOwnerName,
        phone,
        email,
        address,
        state,
        gstin,
        upiId,
        invoicePrefix,
        nextInvoiceNumber,
      ];
}
