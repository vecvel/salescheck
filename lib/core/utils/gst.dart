/// GSTIN / PAN validation and the GST state-code list.
library;

/// An Indian state or union territory with its GST state code.
class IndianState {
  /// Two-digit GST state code, e.g. `27`.
  final String code;
  final String name;

  /// Codes kept only so old GSTINs resolve (25 Daman and Diu, 28 undivided
  /// Andhra Pradesh). Pickers should hide these.
  final bool legacy;

  const IndianState(this.code, this.name, {this.legacy = false});

  @override
  String toString() => '$code $name';
}

/// Every GST state code, 01–38 plus 97 (Other Territory), in code order.
/// Filter out [IndianState.legacy] entries for a picker.
const List<IndianState> indianStates = [
  IndianState('01', 'Jammu and Kashmir'),
  IndianState('02', 'Himachal Pradesh'),
  IndianState('03', 'Punjab'),
  IndianState('04', 'Chandigarh'),
  IndianState('05', 'Uttarakhand'),
  IndianState('06', 'Haryana'),
  IndianState('07', 'Delhi'),
  IndianState('08', 'Rajasthan'),
  IndianState('09', 'Uttar Pradesh'),
  IndianState('10', 'Bihar'),
  IndianState('11', 'Sikkim'),
  IndianState('12', 'Arunachal Pradesh'),
  IndianState('13', 'Nagaland'),
  IndianState('14', 'Manipur'),
  IndianState('15', 'Mizoram'),
  IndianState('16', 'Tripura'),
  IndianState('17', 'Meghalaya'),
  IndianState('18', 'Assam'),
  IndianState('19', 'West Bengal'),
  IndianState('20', 'Jharkhand'),
  IndianState('21', 'Odisha'),
  IndianState('22', 'Chhattisgarh'),
  IndianState('23', 'Madhya Pradesh'),
  IndianState('24', 'Gujarat'),
  IndianState('25', 'Daman and Diu', legacy: true),
  IndianState('26', 'Dadra and Nagar Haveli and Daman and Diu'),
  IndianState('27', 'Maharashtra'),
  IndianState('28', 'Andhra Pradesh (Old)', legacy: true),
  IndianState('29', 'Karnataka'),
  IndianState('30', 'Goa'),
  IndianState('31', 'Lakshadweep'),
  IndianState('32', 'Kerala'),
  IndianState('33', 'Tamil Nadu'),
  IndianState('34', 'Puducherry'),
  IndianState('35', 'Andaman and Nicobar Islands'),
  IndianState('36', 'Telangana'),
  IndianState('37', 'Andhra Pradesh'),
  IndianState('38', 'Ladakh'),
  IndianState('97', 'Other Territory'),
];

/// The state with GST code [code] (`'7'` and `'07'` both work).
IndianState? stateByCode(String? code) {
  final c = code?.trim();
  if (c == null || c.isEmpty) return null;
  final padded = c.padLeft(2, '0');
  for (final s in indianStates) {
    if (s.code == padded) return s;
  }
  return null;
}

/// The state named [name], ignoring case and surrounding spaces. Prefers a
/// current entry over a legacy one with the same name.
IndianState? stateByName(String? name) {
  final n = name?.trim().toLowerCase();
  if (n == null || n.isEmpty) return null;
  IndianState? legacyMatch;
  for (final s in indianStates) {
    if (s.name.toLowerCase() == n) {
      if (!s.legacy) return s;
      legacyMatch ??= s;
    }
  }
  return legacyMatch;
}

const String _base36 = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ';
final RegExp _panPattern = RegExp(r'^[A-Z]{5}[0-9]{4}[A-Z]$');
final RegExp _gstinPattern =
    RegExp(r'^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][1-9A-Z]Z[0-9A-Z]$');

/// True for a well-formed PAN (`AAAAA9999A`), upper case.
bool isValidPan(String pan) => _panPattern.hasMatch(pan.trim());

/// The check character for the first 14 characters of a GSTIN (official
/// mod-36 algorithm), or `null` when [first14] has a character outside 0-9A-Z.
String? gstinCheckChar(String first14) {
  if (first14.length != 14) return null;
  var sum = 0;
  for (var i = 0; i < 14; i++) {
    final v = _base36.indexOf(first14[i]);
    if (v < 0) return null;
    final product = v * (i.isEven ? 1 : 2);
    sum += product ~/ 36 + product % 36;
  }
  return _base36[(36 - sum % 36) % 36];
}

/// True for a valid GSTIN: 15 upper-case characters, state code 01–38 or 97,
/// a PAN at positions 3–12, an entity number (1-9/A-Z), `Z`, and the correct
/// mod-36 check character. Input is trimmed but not upper-cased.
bool isValidGstin(String gstin) {
  final g = gstin.trim();
  if (!_gstinPattern.hasMatch(g)) return false;
  final state = int.parse(g.substring(0, 2));
  if (!((state >= 1 && state <= 38) || state == 97)) return false;
  return gstinCheckChar(g.substring(0, 14)) == g[14];
}

/// The two-digit state code of a valid GSTIN, else `null`.
String? stateCodeFromGstin(String gstin) =>
    isValidGstin(gstin) ? gstin.trim().substring(0, 2) : null;

/// The PAN inside a valid GSTIN, else `null`.
String? panFromGstin(String gstin) =>
    isValidGstin(gstin) ? gstin.trim().substring(2, 12) : null;
