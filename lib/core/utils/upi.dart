/// UPI deep links (NPCI "upi://pay" intent) for payment reminders.
library;

/// `name@handle`: 2+ characters of letters, digits, `.`, `_` or `-`, then a
/// handle starting with a letter (e.g. `shop.ram@okaxis`, `98765@ybl`).
final RegExp _upiIdPattern =
    RegExp(r'^[A-Za-z0-9._\-]{2,256}@[A-Za-z][A-Za-z0-9.\-]{1,64}$');

/// Whether [value] (trimmed) looks like a UPI ID / VPA.
bool isValidUpiId(String? value) =>
    value != null && _upiIdPattern.hasMatch(value.trim());

/// Percent-encodes a query value. Spaces become `%20` (not `+`, which some
/// UPI apps show literally) and `@` stays readable, as UPI apps expect in
/// `pa`.
String _encode(String value) =>
    Uri.encodeComponent(value).replaceAll('%40', '@');

/// A `upi://pay` link that opens any UPI app with the payee filled in:
/// `upi://pay?pa=<upiId>&pn=<payeeName>&am=<amount>&cu=INR&tn=<note>`.
///
/// [amount] is written with 2 decimals and left out when null or not
/// positive (the payer then types it). [payeeName] and [note] are left out
/// when blank. Values are trimmed and percent-encoded.
Uri upiPayUri({
  required String upiId,
  required String payeeName,
  double? amount,
  String? note,
}) {
  final params = <String>['pa=${_encode(upiId.trim())}'];
  final name = payeeName.trim();
  if (name.isNotEmpty) params.add('pn=${_encode(name)}');
  if (amount != null && amount > 0) {
    params.add('am=${amount.toStringAsFixed(2)}');
  }
  params.add('cu=INR');
  final tn = note?.trim() ?? '';
  if (tn.isNotEmpty) params.add('tn=${_encode(tn)}');
  return Uri.parse('upi://pay?${params.join('&')}');
}

/// [message] followed by a blank line and [upiLine] (e.g. "Pay via UPI:
/// upi://pay?..."), or [message] alone when [upiLine] is null or blank.
String appendUpiLine(String message, String? upiLine) {
  final line = upiLine?.trim() ?? '';
  return line.isEmpty ? message : '$message\n\n$line';
}
