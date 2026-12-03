import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:vecvel_daily_sales/core/utils/invoice_pdf.dart';
import 'package:vecvel_daily_sales/domain/entities/customer.dart';
import 'package:vecvel_daily_sales/domain/entities/sale_entity.dart';
import 'package:vecvel_daily_sales/domain/entities/shop_profile.dart';
import 'package:vecvel_daily_sales/presentation/business/shop_profile_page.dart'
    show isValidEmail, isValidUpiId;
import 'package:vecvel_daily_sales/presentation/products/widgets/product_form_sheet.dart'
    show isValidHsnCode;

import '../data/test_helpers.dart';

SaleItemEntity _item(
  String name,
  double price, {
  double qty = 1,
  double rate = 0,
  double discount = 0,
  String? hsn,
}) =>
    SaleItemEntity(
      productId: 1,
      name: name,
      itemType: SaleItemType.stock,
      quantity: qty,
      unitCost: 0,
      unitPrice: price,
      discountPercent: discount,
      taxRate: rate,
      hsnCode: hsn,
    );

void main() {
  group('computeInvoice', () {
    test('prices include GST: 118 at 18% is 100 + 9 CGST + 9 SGST', () {
      final t = computeInvoice(saleOf([_item('Shirt', 118, rate: 18)]));
      expect(t.lines.single.amount, 118);
      expect(t.lines.single.taxable, 100);
      expect(t.lines.single.tax, 18);
      expect(t.interState, isFalse);
      expect(t.taxRows.single.rate, 18);
      expect(t.cgst, 9);
      expect(t.sgst, 9);
      expect(t.igst, 0);
      expect(t.taxable, 100);
      expect(t.totalTax, 18);
      expect(t.grandTotal, 118);
    });

    test('line and sale discounts reduce the taxable value', () {
      // 2 × 1000 at 12%, 10% off the line, 5% off the sale → 1710.
      final sale = saleOf(
        [_item('Fan', 1000, qty: 2, rate: 12, discount: 10)],
        discount: 5,
      );
      final t = computeInvoice(sale);
      final l = t.lines.single;
      expect(l.amount, 1710);
      expect(l.discountPercent, closeTo(14.5, 1e-9));
      expect(l.taxable, 1526.79); // 1710 / 1.12
      expect(l.tax, 183.21);
      expect(t.subtotal, 2000);
      expect(t.discount, 290);
      expect(t.total, 1710);
      expect(t.cgst + t.sgst, closeTo(183.21, 1e-9));
      expect((t.cgst - t.sgst).abs(), lessThanOrEqualTo(0.011));
    });

    test('groups taxes by rate and leaves 0% / manual lines untaxed', () {
      final sale = saleOf([
        _item('Rice', 105, rate: 5, hsn: '1006'),
        _item('Dal', 210, rate: 5),
        _item('Soap', 59, rate: 18),
        SaleItemEntity.manual(name: 'Bag', cost: 0, price: 10),
      ]);
      final t = computeInvoice(sale);
      expect(t.taxRows.map((r) => r.rate), [5, 18]);
      expect(t.taxRows[0].taxable, 300);
      expect(t.taxRows[0].tax, 15);
      expect(t.taxRows[1].taxable, 50);
      expect(t.taxRows[1].tax, 9);
      expect(t.lines[3].taxable, 10);
      expect(t.lines[3].hsnCode, isNull);
      expect(t.taxable, 360);
      expect(t.totalTax, 24);
      expect(t.total, 384);
    });

    test('line amounts always add up to the sale total', () {
      // Three lines of 33.33 with a 7% sale discount do not split evenly.
      final sale = saleOf([
        _item('A', 33.33, rate: 18),
        _item('B', 33.33, rate: 18),
        _item('C', 33.33, rate: 18),
      ], discount: 7);
      final t = computeInvoice(sale);
      final sum = t.lines.fold(0.0, (s, l) => s + l.amount);
      expect(sum, closeTo(double.parse(sale.discountedPrice.toStringAsFixed(2)), 1e-9));
      expect(t.taxable + t.totalTax, closeTo(t.total, 0.011));
    });

    test('intra-state uses CGST + SGST, inter-state IGST', () {
      final sale = saleOf([_item('TV', 11800, rate: 18)]);

      final same = computeInvoice(sale, shopState: 'Assam', customerState: 'assam ');
      expect(same.interState, isFalse);
      expect(same.cgst, 900);
      expect(same.sgst, 900);

      final byCode = computeInvoice(sale, shopState: 'Assam', customerState: '18');
      expect(byCode.interState, isFalse);

      final unknown = computeInvoice(sale, shopState: 'Assam');
      expect(unknown.interState, isFalse);

      final other = computeInvoice(sale, shopState: 'Assam', customerState: 'West Bengal');
      expect(other.interState, isTrue);
      expect(other.igst, 1800);
      expect(other.cgst, 0);
      expect(other.sgst, 0);
      expect(other.taxRows.single.igst, 1800);
    });

    test('isInterState needs both states', () {
      expect(isInterState(null, 'Delhi'), isFalse);
      expect(isInterState('Delhi', ''), isFalse);
      expect(isInterState('Delhi', '07'), isFalse);
      expect(isInterState('Delhi', 'Punjab'), isTrue);
    });

    test('the grand total is the exact sale total (no round-off)', () {
      expect(computeInvoice(saleOf([_item('X', 100.40)])).grandTotal, 100.40);
      expect(computeInvoice(saleOf([_item('X', 100.60)])).grandTotal, 100.60);
    });

    test('paid and balance due follow the sale', () {
      final paid = computeInvoice(saleOf([_item('X', 99.6)]));
      expect(paid.paid, 99.6);
      expect(paid.balanceDue, 0);

      // Same figure as the app's amountDue (99.60 − 30).
      final later = saleOf([_item('X', 99.6)], status: SaleStatus.payLater)
          .copyWith(amountPaid: 30);
      final t = computeInvoice(later);
      expect(t.grandTotal, 99.6);
      expect(t.paid, 30);
      expect(t.balanceDue, closeTo(69.6, 1e-9));
      expect(t.balanceDue, closeTo(later.amountDue, 0.005));

      final settled = saleOf([_item('X', 100)], status: SaleStatus.payLater)
          .copyWith(amountPaid: 100);
      expect(computeInvoice(settled).balanceDue, 0);
    });

    test('a legacy sale without items becomes one manual line', () {
      final sale = SaleEntity(
        productName: 'Old sale',
        buyingPrice: 50,
        sellingPrice: 200,
        discountedPrice: 180,
        discount: 10,
        paymentType: 'cash',
        status: SaleStatus.paid,
        timestamp: t0,
      );
      final t = computeInvoice(sale);
      expect(t.lines.single.name, 'Old sale');
      expect(t.lines.single.amount, 180);
      expect(t.lines.single.discountPercent, closeTo(10, 1e-9));
      expect(t.totalTax, 0);
      expect(t.taxRows, isEmpty);
    });
  });

  group('amountInWords', () {
    test('uses lakh and crore', () {
      expect(amountInWords(125050.00), 'Rupees One Lakh Twenty Five Thousand Fifty Only');
      expect(
        amountInWords(1234567890),
        'Rupees One Hundred Twenty Three Crore Forty Five Lakh Sixty Seven '
        'Thousand Eight Hundred Ninety Only',
      );
      expect(amountInWords(10000000), 'Rupees One Crore Only');
      expect(amountInWords(100000), 'Rupees One Lakh Only');
    });

    test('small numbers, zero and paise', () {
      expect(amountInWords(0), 'Rupees Zero Only');
      expect(amountInWords(7), 'Rupees Seven Only');
      expect(amountInWords(19), 'Rupees Nineteen Only');
      expect(amountInWords(100), 'Rupees One Hundred Only');
      expect(amountInWords(1015), 'Rupees One Thousand Fifteen Only');
      expect(amountInWords(10.5), 'Rupees Ten and Fifty Paise Only');
      expect(amountInWords(0.99), 'Rupees Zero and Ninety Nine Paise Only');
    });
  });

  test('UPI link carries payee, amount and note', () {
    final link = invoiceUpiLink(
      upiId: 'shop@okaxis',
      payeeName: 'Ma Durga Store',
      amount: 70,
      note: 'INV-0007',
    );
    expect(link, 'upi://pay?pa=shop@okaxis&pn=Ma%20Durga%20Store&am=70.00&cu=INR&tn=INV-0007');
  });

  test('field validators', () {
    expect(isValidUpiId('shop.name@okaxis'), isTrue);
    expect(isValidUpiId('9876543210@ybl'), isTrue);
    expect(isValidUpiId('shop'), isFalse);
    expect(isValidUpiId('@ybl'), isFalse);
    expect(isValidUpiId('a@b c'), isFalse);
    expect(isValidEmail('a@b.in'), isTrue);
    expect(isValidEmail('a@b'), isFalse);
    expect(isValidHsnCode(''), isTrue);
    expect(isValidHsnCode('1006'), isTrue);
    expect(isValidHsnCode('99831400'), isTrue);
    expect(isValidHsnCode('100'), isFalse);
    expect(isValidHsnCode('123456789'), isFalse);
    expect(isValidHsnCode('12a4'), isFalse);
  });

  group('buildInvoicePdf', () {
    TestWidgetsFlutterBinding.ensureInitialized();

    test('builds a tax invoice with a UPI QR for a credit sale', () async {
      final sale = saleOf(
        [_item('Fan', 1180, rate: 18, hsn: '8414'), SaleItemEntity.manual(name: 'Fitting', cost: 0, price: 50)],
        status: SaleStatus.payLater,
      ).copyWith(id: 1, invoiceNumber: 'INV-0007', amountPaid: 200, customerId: 3);
      const shop = ShopProfile(
        businessName: 'Ma Durga Store',
        address: 'GS Road\nGuwahati',
        state: 'Assam',
        gstin: '18AABCU9603R1ZM',
        upiId: 'shop@okaxis',
      );
      final customer = Customer(
        id: 3,
        name: 'Rahul',
        phone: '9876543210',
        type: CustomerType.business,
        businessName: 'Rahul Traders',
        billingState: 'West Bengal',
        createdAt: t0,
        updatedAt: t0,
      );
      final bytes = await buildInvoicePdf(sale, shop, customer);
      expect(ascii.decode(bytes.sublist(0, 4)), '%PDF');
    });

    test('builds a plain invoice for a walk-in sale', () async {
      final sale = SaleEntity(
        productName: 'Tea',
        buyingPrice: 5,
        sellingPrice: 20,
        discountedPrice: 20,
        discount: 0,
        paymentType: 'cash',
        status: SaleStatus.paid,
        timestamp: t0,
      );
      final bytes = await buildInvoicePdf(sale, const ShopProfile(), null);
      expect(ascii.decode(bytes.sublist(0, 4)), '%PDF');
    });
  });
}
