/// Phone helpers shared by customers, sales and backups.
library;

/// Default country code for this app (India).
const String defaultCountryCode = '+91';

/// The national number in [input] as digits only.
///
/// Non-digits are dropped. For India (+91, the default) the number is cut
/// down towards 10 digits: leading zeros (trunk / `00` prefix) and a leading
/// `91` are stripped while the result is longer than 10 digits, so
/// `+91 98765-43210`, `09876543210` and `919876543210` all become
/// `9876543210`. For other codes a leading `00<cc>` / `<cc>` (when the input
/// started with `+`) and one trunk zero are stripped.
String normalizePhone(String input, {String countryCode = defaultCountryCode}) {
  var d = input.replaceAll(RegExp(r'\D'), '');
  final cc = countryCode.replaceAll(RegExp(r'\D'), '');
  if (cc.isEmpty || cc == '91') {
    while (d.length > 10 && d.startsWith('0')) {
      d = d.substring(1);
    }
    if (d.length > 10 && d.startsWith('91')) d = d.substring(2);
    while (d.length > 10 && d.startsWith('0')) {
      d = d.substring(1);
    }
    return d;
  }
  if (d.startsWith('00$cc')) {
    d = d.substring(2 + cc.length);
  } else if (input.trim().startsWith('+') && d.startsWith(cc)) {
    d = d.substring(cc.length);
  }
  if (d.length > 1 && d.startsWith('0')) d = d.substring(1);
  return d;
}

/// `+` followed by the digits of [code]; [defaultCountryCode] when [code] is
/// null or has no digits. `91`, `+91` and ` +91 ` all become `+91`.
String normalizeCountryCode(String? code) {
  final d = (code ?? '').replaceAll(RegExp(r'\D'), '');
  return d.isEmpty ? defaultCountryCode : '+$d';
}
