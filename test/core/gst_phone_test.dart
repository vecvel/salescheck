import 'package:flutter_test/flutter_test.dart';
import 'package:vecvel_daily_sales/core/utils/gst.dart';
import 'package:vecvel_daily_sales/core/utils/phone_utils.dart';

void main() {
  group('GSTIN', () {
    test('accepts real GSTINs', () {
      expect(isValidGstin('27AAPFU0939F1ZV'), isTrue);
      expect(isValidGstin('29AAGCB7383J1Z4'), isTrue);
      expect(isValidGstin(' 27AAPFU0939F1ZV '), isTrue);
    });

    test('rejects a wrong check character, state, shape or case', () {
      expect(isValidGstin('27AAPFU0939F1ZW'), isFalse); // checksum
      expect(isValidGstin('39AAPFU0939F1ZV'), isFalse); // state 39
      expect(isValidGstin('00AAPFU0939F1ZV'), isFalse); // state 00
      expect(isValidGstin('27AAPFU0939F1YV'), isFalse); // no Z
      expect(isValidGstin('27AAPFU0939F0ZV'), isFalse); // entity 0
      expect(isValidGstin('27aapfu0939f1zv'), isFalse);
      expect(isValidGstin('27AAPFU0939F1Z'), isFalse);
      expect(isValidGstin(''), isFalse);
    });

    test('state 97 is allowed', () {
      final first14 = '97AAPFU0939F1Z';
      expect(isValidGstin('$first14${gstinCheckChar(first14)}'), isTrue);
    });

    test('state code and PAN come out of a valid GSTIN only', () {
      expect(stateCodeFromGstin('27AAPFU0939F1ZV'), '27');
      expect(panFromGstin('27AAPFU0939F1ZV'), 'AAPFU0939F');
      expect(stateCodeFromGstin('27AAPFU0939F1ZW'), isNull);
      expect(panFromGstin('nope'), isNull);
      expect(stateByCode(stateCodeFromGstin('27AAPFU0939F1ZV'))?.name, 'Maharashtra');
    });

    test('PAN pattern', () {
      expect(isValidPan('AAPFU0939F'), isTrue);
      expect(isValidPan('AAPFU0939'), isFalse);
      expect(isValidPan('aapfu0939f'), isFalse);
      expect(isValidPan('1APFU0939F'), isFalse);
    });

    test('state list lookups', () {
      expect(indianStates.map((s) => s.code).toSet().length, indianStates.length);
      expect(stateByCode('18')?.name, 'Assam');
      expect(stateByCode('7')?.name, 'Delhi');
      expect(stateByCode('97')?.name, 'Other Territory');
      expect(stateByCode('99'), isNull);
      expect(stateByName(' west bengal ')?.code, '19');
      expect(stateByName('Andhra Pradesh')?.code, '37');
      expect(stateByName('Atlantis'), isNull);
      expect(indianStates.where((s) => !s.legacy).length, indianStates.length - 2);
    });
  });

  group('phones', () {
    test('normalizePhone keeps the 10-digit Indian number', () {
      expect(normalizePhone('98765 43210'), '9876543210');
      expect(normalizePhone('+91 98765-43210'), '9876543210');
      expect(normalizePhone('919876543210'), '9876543210');
      expect(normalizePhone('09876543210'), '9876543210');
      expect(normalizePhone('0091 9876543210'), '9876543210');
      expect(normalizePhone('98765'), '98765');
      expect(normalizePhone('  '), '');
    });

    test('normalizePhone for other country codes', () {
      expect(normalizePhone('+44 07911 123456', countryCode: '+44'), '7911123456');
      expect(normalizePhone('0044 7911 123456', countryCode: '+44'), '7911123456');
      expect(normalizePhone('4155550123', countryCode: '+1'), '4155550123');
    });

    test('normalizeCountryCode', () {
      expect(normalizeCountryCode(null), '+91');
      expect(normalizeCountryCode(''), '+91');
      expect(normalizeCountryCode('91'), '+91');
      expect(normalizeCountryCode(' +44 '), '+44');
    });
  });
}
