import 'package:flutter_test/flutter_test.dart';
import 'package:vecvel_daily_sales/domain/entities/payment.dart';
import 'package:vecvel_daily_sales/domain/entities/sale_entity.dart';
import 'package:vecvel_daily_sales/presentation/customers/credit/credit_allocation.dart';

SaleEntity _sale(
  int id,
  double total, {
  String status = SaleStatus.payLater,
  double paid = 0,
  required DateTime at,
  String? invoice,
}) =>
    SaleEntity(
      id: id,
      productName: 'Item $id',
      buyingPrice: 0,
      sellingPrice: total,
      discountedPrice: total,
      discount: 0,
      paymentType: 'cash',
      status: status,
      timestamp: at,
      invoiceNumber: invoice,
      amountPaid: paid,
    );

void main() {
  DateTime d(int day) => DateTime(2026, 3, day, 10);

  group('duesOf', () {
    test('opening balance first, then pay-later sales oldest first', () {
      final sales = [
        _sale(3, 300, at: d(5), invoice: 'INV-0003'),
        _sale(1, 200, at: d(3), paid: 50, invoice: 'INV-0001'),
        _sale(2, 999, status: SaleStatus.paid, at: d(4)),
        _sale(4, 100, at: d(3), invoice: 'INV-0004'),
      ];
      // 100 opening + 150 + 300 + 100
      final dues = duesOf(totalDue: 650, sales: sales);
      expect(dues.map((e) => e.saleId), [null, 1, 4, 3]);
      expect(dues.first.isOpening, isTrue);
      expect(dues.first.due, closeTo(100, 1e-9));
      expect(dues[1].due, closeTo(150, 1e-9));
      expect(dues[1].invoiceNumber, 'INV-0001');
    });

    test('no opening item when the sales account for the whole due', () {
      final dues = duesOf(
        totalDue: 300,
        sales: [_sale(1, 300, at: d(3))],
      );
      expect(dues, hasLength(1));
      expect(dues.single.isOpening, isFalse);
    });

    test('a fully paid pay-later sale owes nothing', () {
      final dues = duesOf(
        totalDue: 0,
        sales: [_sale(1, 300, paid: 300, at: d(3))],
      );
      expect(dues, isEmpty);
    });
  });

  group('allocatePayment', () {
    final dues = [
      const DueItem(due: 100),
      DueItem(saleId: 1, invoiceNumber: 'INV-0001', date: d(3), due: 150),
      DueItem(saleId: 3, invoiceNumber: 'INV-0003', date: d(5), due: 300),
    ];

    test('clears the oldest dues and leaves a part on the next', () {
      final parts = allocatePayment(300, dues);
      expect(parts, hasLength(3));
      expect(parts[0].amount, 100);
      expect(parts[0].clears, isTrue);
      expect(parts[1].amount, 150);
      expect(parts[1].clears, isTrue);
      expect(parts[2].amount, closeTo(50, 1e-9));
      expect(parts[2].clears, isFalse);
    });

    test('a small payment only touches the first due', () {
      final parts = allocatePayment(40, dues);
      expect(parts, hasLength(1));
      expect(parts.single.item.isOpening, isTrue);
      expect(parts.single.clears, isFalse);
    });

    test('the full due clears everything; extra is ignored', () {
      final parts = allocatePayment(1000, dues);
      expect(parts, hasLength(3));
      expect(parts.every((p) => p.clears), isTrue);
      expect(parts.fold<double>(0, (s, p) => s + p.amount), 550);
    });

    test('nothing for zero', () {
      expect(allocatePayment(0, dues), isEmpty);
    });
  });

  test('openingDueOf subtracts payments without a sale', () {
    final payments = [
      Payment(amount: 30, method: 'cash', timestamp: d(2)),
      Payment(saleId: 4, amount: 500, method: 'cash', timestamp: d(2)),
      Payment(amount: 20, method: 'online', timestamp: d(3)),
    ];
    expect(openingDueOf(100, payments), closeTo(50, 1e-9));
    expect(openingDueOf(40, payments), 0);
    expect(openingDueOf(0, const []), 0);
  });

  test('isPartlyPaid', () {
    expect(isPartlyPaid(_sale(1, 1000, paid: 250, at: d(1))), isTrue);
    expect(isPartlyPaid(_sale(1, 1000, at: d(1))), isFalse);
    expect(isPartlyPaid(_sale(1, 1000, paid: 1000, at: d(1))), isFalse);
    expect(
      isPartlyPaid(
          _sale(1, 1000, paid: 250, status: SaleStatus.paid, at: d(1))),
      isFalse,
    );
  });

  group('parsePaidNow', () {
    test('blank is nothing paid', () {
      expect(parsePaidNow('', 500), (0.0, null));
      expect(parsePaidNow('  ', 500), (0.0, null));
    });

    test('a part of the total is fine', () {
      expect(parsePaidNow('200', 500), (200.0, null));
      expect(parsePaidNow('0', 500), (0.0, null));
      expect(parsePaidNow('499.99', 500), (499.99, null));
    });

    test('the whole total or more must be recorded as Paid', () {
      expect(parsePaidNow('500', 500).$2, PaidNowError.notLessThanTotal);
      expect(parsePaidNow('800', 500).$2, PaidNowError.notLessThanTotal);
    });

    test('junk is invalid', () {
      expect(parsePaidNow('.', 500).$2, PaidNowError.invalid);
      expect(parsePaidNow('1.2.3', 500).$2, PaidNowError.invalid);
    });
  });
}
