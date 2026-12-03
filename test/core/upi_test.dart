import 'package:flutter_test/flutter_test.dart';
import 'package:vecvel_daily_sales/core/utils/upi.dart';

void main() {
  group('upiPayUri', () {
    test('builds pa, pn, am (2 decimals) and cu=INR in order', () {
      final uri = upiPayUri(
        upiId: 'ramstore@okaxis',
        payeeName: 'Ram',
        amount: 750,
      );
      expect(uri.toString(), 'upi://pay?pa=ramstore@okaxis&pn=Ram&am=750.00&cu=INR');
      expect(uri.scheme, 'upi');
      expect(uri.host, 'pay');
      expect(uri.queryParameters['pa'], 'ramstore@okaxis');
      expect(uri.queryParameters['am'], '750.00');
      expect(uri.queryParameters['cu'], 'INR');
    });

    test('rounds the amount to 2 decimals', () {
      final uri = upiPayUri(upiId: 'a@b', payeeName: 'X', amount: 99.999);
      expect(uri.queryParameters['am'], '100.00');
      final uri2 = upiPayUri(upiId: 'a@b', payeeName: 'X', amount: 12.5);
      expect(uri2.queryParameters['am'], '12.50');
    });

    test('percent-encodes names and notes; spaces as %20, never +', () {
      final uri = upiPayUri(
        upiId: '  shop.ram@ybl ',
        payeeName: 'Ram & Sons Kirana',
        amount: 10,
        note: 'Dues till 5/3 #2',
      );
      final s = uri.toString();
      expect(s, contains('pa=shop.ram@ybl&'));
      expect(s, contains('pn=Ram%20%26%20Sons%20Kirana'));
      expect(s, contains('tn=Dues%20till%205%2F3%20%232'));
      expect(s, isNot(contains('+')));
      expect(uri.queryParameters['pn'], 'Ram & Sons Kirana');
      expect(uri.queryParameters['tn'], 'Dues till 5/3 #2');
    });

    test('encodes non-Latin payee names', () {
      final uri = upiPayUri(upiId: 'a@b', payeeName: 'राम स्टोर');
      expect(uri.queryParameters['pn'], 'राम स्टोर');
      expect(uri.toString(), isNot(contains(' ')));
    });

    test('leaves out a missing or non-positive amount, blank name and note', () {
      expect(
        upiPayUri(upiId: 'a@b', payeeName: '  ').toString(),
        'upi://pay?pa=a@b&cu=INR',
      );
      expect(
        upiPayUri(upiId: 'a@b', payeeName: 'X', amount: 0, note: ' ')
            .toString(),
        'upi://pay?pa=a@b&pn=X&cu=INR',
      );
      expect(
        upiPayUri(upiId: 'a@b', payeeName: 'X', amount: -5).queryParameters,
        isNot(contains('am')),
      );
    });
  });

  test('isValidUpiId', () {
    expect(isValidUpiId('ramstore@okaxis'), isTrue);
    expect(isValidUpiId(' 9876543210@ybl '), isTrue);
    expect(isValidUpiId('shop.ram-1_x@paytm'), isTrue);
    expect(isValidUpiId('ram'), isFalse);
    expect(isValidUpiId('@okaxis'), isFalse);
    expect(isValidUpiId('ram@'), isFalse);
    expect(isValidUpiId('ram@1bank'), isFalse);
    expect(isValidUpiId('ram store@okaxis'), isFalse);
    expect(isValidUpiId(null), isFalse);
  });

  test('appendUpiLine adds the line after a blank line, only when given', () {
    expect(appendUpiLine('Hi', 'Pay via UPI: upi://pay?pa=a@b'),
        'Hi\n\nPay via UPI: upi://pay?pa=a@b');
    expect(appendUpiLine('Hi', null), 'Hi');
    expect(appendUpiLine('Hi', '  '), 'Hi');
  });
}
