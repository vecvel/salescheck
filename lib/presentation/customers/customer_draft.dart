import '../../core/utils/gst.dart';
import '../../core/utils/phone_utils.dart';
import '../../domain/entities/customer.dart';
import '../../domain/repositories/customer_repository.dart';

// Plain logic behind the customer form, the customer picker and the
// customers list: validation, building a [Customer] from the form's text,
// list search and quick add. No widgets, so it is unit-tested directly.

/// Form fields that can carry an error.
enum CustomerField {
  name,
  phone,
  businessName,
  gstin,
  pan,
  email,
  billingPincode,
  shippingPincode,
  openingBalance,
}

/// Why a field is rejected: left empty (required) or badly formed.
enum CustomerFieldError { required, invalid }

final RegExp _emailPattern = RegExp(
  r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$',
  caseSensitive: false,
);
final RegExp _pinPattern = RegExp(r'^[1-9][0-9]{5}$');

/// A simple, permissive email check (`name@domain.tld`).
bool isValidEmail(String email) => _emailPattern.hasMatch(email.trim());

/// Indian PIN code: six digits, not starting with 0.
bool isValidPinCode(String pin) => _pinPattern.hasMatch(pin.trim());

/// True when [phone] (any formatting) is a plausible number for
/// [countryCode]: exactly 10 digits for India (+91) after normalising,
/// 4–15 digits elsewhere.
bool isValidCustomerPhone(
  String phone, {
  String countryCode = defaultCountryCode,
}) {
  final cc = normalizeCountryCode(countryCode);
  final digits = normalizePhone(phone, countryCode: cc);
  if (cc == '+91') return digits.length == 10;
  return digits.length >= 4 && digits.length <= 15;
}

/// Rupees typed in a field: empty → 0, unparsable or negative → null.
double? parseRupees(String text) {
  final t = text.trim().replaceAll(',', '');
  if (t.isEmpty) return 0;
  final v = double.tryParse(t);
  if (v == null || v.isNaN || v.isInfinite || v < 0) return null;
  return v;
}

/// What a valid GSTIN fills in on the form.
class GstinAutofill {
  final String pan;
  final IndianState? state;

  const GstinAutofill({required this.pan, this.state});
}

/// PAN and state taken from [gstin] (upper-cased first), or null when the
/// GSTIN is not valid.
GstinAutofill? gstinAutofill(String gstin) {
  final g = gstin.trim().toUpperCase();
  final pan = panFromGstin(g);
  if (pan == null) return null;
  return GstinAutofill(pan: pan, state: stateByCode(stateCodeFromGstin(g)));
}

/// The customer form's text, as typed. [toCustomer] trims everything,
/// stores blanks as null and upper-cases GSTIN / PAN.
class CustomerDraft {
  final CustomerType type;
  final String name;
  final String countryCode;
  final String phone;
  final String businessName;
  final String gstin;
  final String pan;
  final String email;
  final String billingAddress1;
  final String billingAddress2;
  final String billingCity;
  final String? billingState;
  final String billingPincode;
  final bool shippingSameAsBilling;
  final String shippingAddress1;
  final String shippingAddress2;
  final String shippingCity;
  final String? shippingState;
  final String shippingPincode;
  final String notes;
  final String openingBalance;

  const CustomerDraft({
    this.type = CustomerType.individual,
    this.name = '',
    this.countryCode = defaultCountryCode,
    this.phone = '',
    this.businessName = '',
    this.gstin = '',
    this.pan = '',
    this.email = '',
    this.billingAddress1 = '',
    this.billingAddress2 = '',
    this.billingCity = '',
    this.billingState,
    this.billingPincode = '',
    this.shippingSameAsBilling = true,
    this.shippingAddress1 = '',
    this.shippingAddress2 = '',
    this.shippingCity = '',
    this.shippingState,
    this.shippingPincode = '',
    this.notes = '',
    this.openingBalance = '',
  });

  bool get isBusiness => type == CustomerType.business;

  /// Every problem with the draft; empty when it can be saved. Business
  /// name and GSTIN are checked only for a business; shipping PIN only when
  /// shipping differs from billing.
  Map<CustomerField, CustomerFieldError> validate() {
    final errors = <CustomerField, CustomerFieldError>{};
    if (name.trim().isEmpty) {
      errors[CustomerField.name] = CustomerFieldError.required;
    }
    if (phone.trim().isEmpty) {
      errors[CustomerField.phone] = CustomerFieldError.required;
    } else if (!isValidCustomerPhone(phone, countryCode: countryCode)) {
      errors[CustomerField.phone] = CustomerFieldError.invalid;
    }
    if (isBusiness) {
      final g = gstin.trim().toUpperCase();
      if (g.isNotEmpty && !isValidGstin(g)) {
        errors[CustomerField.gstin] = CustomerFieldError.invalid;
      }
    }
    final p = pan.trim().toUpperCase();
    if (p.isNotEmpty && !isValidPan(p)) {
      errors[CustomerField.pan] = CustomerFieldError.invalid;
    }
    if (email.trim().isNotEmpty && !isValidEmail(email)) {
      errors[CustomerField.email] = CustomerFieldError.invalid;
    }
    if (billingPincode.trim().isNotEmpty && !isValidPinCode(billingPincode)) {
      errors[CustomerField.billingPincode] = CustomerFieldError.invalid;
    }
    if (!shippingSameAsBilling &&
        shippingPincode.trim().isNotEmpty &&
        !isValidPinCode(shippingPincode)) {
      errors[CustomerField.shippingPincode] = CustomerFieldError.invalid;
    }
    if (parseRupees(openingBalance) == null) {
      errors[CustomerField.openingBalance] = CustomerFieldError.invalid;
    }
    return errors;
  }

  /// The customer to save. [base] (editing) keeps id, archive flag and
  /// createdAt; the repository sets the timestamps on save anyway. An
  /// individual keeps no business name or GSTIN, and shipping fields are
  /// cleared while shipping is the same as billing.
  Customer toCustomer({Customer? base, DateTime? now}) {
    String? t(String v) {
      final s = v.trim();
      return s.isEmpty ? null : s;
    }

    String? up(String v) => t(v)?.toUpperCase();
    final at = now ?? DateTime.now();
    final cc = normalizeCountryCode(countryCode);
    final same = shippingSameAsBilling;
    return Customer(
      id: base?.id,
      name: name.trim(),
      phone: normalizePhone(phone, countryCode: cc),
      countryCode: cc,
      type: type,
      businessName: isBusiness ? t(businessName) : null,
      gstin: isBusiness ? up(gstin) : null,
      pan: up(pan),
      email: t(email),
      billingAddress1: t(billingAddress1),
      billingAddress2: t(billingAddress2),
      billingCity: t(billingCity),
      billingState: t(billingState ?? ''),
      billingPincode: t(billingPincode),
      shippingSameAsBilling: same,
      shippingAddress1: same ? null : t(shippingAddress1),
      shippingAddress2: same ? null : t(shippingAddress2),
      shippingCity: same ? null : t(shippingCity),
      shippingState: same ? null : t(shippingState ?? ''),
      shippingPincode: same ? null : t(shippingPincode),
      notes: t(notes),
      openingBalance: parseRupees(openingBalance) ?? 0,
      isArchived: base?.isArchived ?? false,
      createdAt: base?.createdAt ?? at,
      updatedAt: at,
    );
  }
}

/// Customers matching [query] by name, business name, phone (digits, any
/// formatting) or GSTIN. A blank query returns [customers] unchanged.
List<CustomerSummary> filterCustomers(
  List<CustomerSummary> customers,
  String query,
) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return customers;
  final digits = q.replaceAll(RegExp(r'\D'), '');
  // Digits with spaces, +, - or brackets: a phone number.
  final phoneQuery = digits.isNotEmpty && RegExp(r'^[\d\s+\-()]+$').hasMatch(q);
  return customers.where((s) {
    final c = s.customer;
    if (c.name.toLowerCase().contains(q)) return true;
    if (c.businessName?.toLowerCase().contains(q) ?? false) return true;
    if (c.gstin?.toLowerCase().contains(q) ?? false) return true;
    if (phoneQuery) {
      final full = '${c.countryCode.replaceAll('+', '')}${c.phone}';
      return c.phone.contains(digits) || full.contains(digits);
    }
    return false;
  }).toList();
}

/// Outcome of [quickAddCustomer]: the customer to use and whether they
/// already existed (same phone).
class QuickAddResult {
  final Customer customer;
  final bool existed;

  const QuickAddResult(this.customer, {required this.existed});
}

/// Adds a customer with just a name and phone (the sale form's quick add).
/// When the phone is already taken the existing customer is returned
/// instead, restored if they were archived. Throws [ArgumentError] for an
/// empty name or phone, like [CustomerRepository.addCustomer].
Future<QuickAddResult> quickAddCustomer(
  CustomerRepository repository, {
  required String name,
  required String phone,
  String countryCode = defaultCountryCode,
  DateTime? now,
}) async {
  final at = now ?? DateTime.now();
  final draft = Customer(
    name: name,
    phone: phone,
    countryCode: normalizeCountryCode(countryCode),
    createdAt: at,
    updatedAt: at,
  );
  try {
    final id = await repository.addCustomer(draft);
    final saved = await repository.getCustomer(id);
    return QuickAddResult(
      saved?.customer ?? draft.copyWith(id: id),
      existed: false,
    );
  } on DuplicatePhoneException catch (e) {
    var existing = e.existing;
    if (existing.isArchived) {
      existing = existing.copyWith(isArchived: false);
      await repository.updateCustomer(existing);
      existing =
          (await repository.getCustomer(existing.id!))?.customer ?? existing;
    }
    return QuickAddResult(existing, existed: true);
  }
}

/// Second line of a customer row: "Ravi Kumar · 9876543210" for a business
/// with a business name, else the phone.
String customerSubtitle(Customer c) {
  final person = c.name.trim();
  if (c.isBusiness && person.isNotEmpty && person != c.displayName) {
    return '$person · ${c.phone}';
  }
  return c.phone;
}
