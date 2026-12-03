/// Words the confirmation cards and files of the Shop profile and business details tools.
/// English defaults; the app passes translated ones (see ShopToolLabels).
class BusinessToolLabels {
  /// Title of the card that changes the shop's details.
  final String updateProfile;

  // Row labels, one per field of the Shop profile page.
  final String ownerName;
  final String businessName;
  final String phone;
  final String email;
  final String address;
  final String state;
  final String gstin;
  final String upiId;
  final String invoicePrefix;
  final String nextInvoiceNumber;

  /// Shown for a field that is empty before or after the change.
  final String notSet;

  /// A row value for a changed field: "INV- → SC/".
  final String Function(String from, String to) change;

  /// Warning when the state is filled in from a new GSTIN, as the Shop
  /// profile page does.
  final String Function(String state) stateFromGstin;

  const BusinessToolLabels({
    this.updateProfile = 'Update shop profile',
    this.ownerName = 'Owner name',
    this.businessName = 'Business name',
    this.phone = 'Phone',
    this.email = 'Email',
    this.address = 'Address',
    this.state = 'State',
    this.gstin = 'GSTIN',
    this.upiId = 'UPI ID',
    this.invoicePrefix = 'Invoice prefix',
    this.nextInvoiceNumber = 'Next invoice number',
    this.notSet = 'Not set',
    this.change = _change,
    this.stateFromGstin = _stateFromGstin,
  });
}

String _change(String from, String to) => '$from → $to';

String _stateFromGstin(String state) => 'State set from the GSTIN: $state';
