import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:vecvel_daily_sales/data/ai/export/csv_export.dart';
import 'package:vecvel_daily_sales/data/bulk/bulk_common.dart';
import 'package:vecvel_daily_sales/data/bulk/csv_reader.dart';
import 'package:vecvel_daily_sales/data/bulk/customer_bulk.dart';
import 'package:vecvel_daily_sales/data/bulk/product_bulk.dart';
import 'package:vecvel_daily_sales/data/bulk/sale_bulk.dart';
import 'package:vecvel_daily_sales/data/datasources/local/app_database.dart';
import 'package:vecvel_daily_sales/data/repositories/customer_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/product_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/sales_repository_impl.dart';
import 'package:vecvel_daily_sales/domain/entities/product_entity.dart';

import 'test_helpers.dart';

String csvOf(Iterable<int> bytes) => utf8.decode(bytes.toList());

void main() {
  late AppDatabase db;
  late ProductRepositoryImpl products;
  late CustomerRepositoryImpl customers;
  late SalesRepositoryImpl sales;

  setUp(() {
    db = memoryDb();
    products = ProductRepositoryImpl(db);
    customers = CustomerRepositoryImpl(db);
    sales = SalesRepositoryImpl(db);
  });
  tearDown(() => db.close());

  group('reading CSV', () {
    test('quotes, doubled quotes, line breaks, BOM, CRLF and blank lines', () {
      final rows = readCsv('﻿Name,Note\r\n"Rice, 1 kg","Say ""hi""\nthere"\r\n\r\nSugar,\n');
      expect(rows, [
        ['Name', 'Note'],
        ['Rice, 1 kg', 'Say "hi"\nthere'],
        ['Sugar', ''],
      ]);
    });

    test('undoes what the export writes to keep text as text', () {
      // As buildCsv writes them, and as typed by hand.
      expect(readCsv('"=""0401""",\'=SUM(A1)\n').single, ['0401', '=SUM(A1)']);
      expect(readCsv('="0401"\n').single, ['0401']);
    });

    test('reads semicolon sheets from Excel in other locales', () {
      expect(readCsv('Name;Price\nRice;120\n').last, ['Rice', '120']);
    });

    test('numbers and dates as people type them', () {
      expect(parseBulkNumber('₹1,250.50'), 1250.5);
      expect(parseBulkNumber(''), isNull);
      expect(() => parseBulkNumber('abc'), throwsFormatException);
      expect(parseBulkDate('2026-11-13 14:05'), DateTime(2026, 11, 13, 14, 5));
      expect(parseBulkDate('13/11/2026'), DateTime(2026, 11, 13));
      expect(() => parseBulkDate('31/02/2026'), throwsFormatException);
    });
  });

  group('products', () {
    test('the template imports as it is', () async {
      final bulk = ProductBulk(products, now: () => t0);
      final plan = await bulk.plan(csvOf(buildCsv(bulk.template())));
      expect(plan.issues, isEmpty);
      expect(plan.toAdd, 2);
      await plan.apply();
      final rice = (await products.getProducts()).firstWhere((p) => p.name.startsWith('Basmati'));
      expect(rice.barcode, '8901234567890');
      expect(rice.hsnCode, '1006');
      expect(rice.stockQty, 25);
      final repair = (await products.getProducts()).firstWhere((p) => p.name == 'Phone repair');
      expect(repair.type, ProductType.service);
    });

    test('updates by barcode or name, keeps what a row leaves empty, and '
        'reports bad rows', () async {
      await products.addProduct(product('Sugar', cost: 40, price: 48, qty: 10).copyWith(barcode: '111'));
      final bulk = ProductBulk(products, now: () => t0);
      final plan = await bulk.plan(
        'Name,Selling price,Stock,Barcode\n'
        'sugar,50,,\n'
        'Tea,abc,,\n'
        ',10,,\n'
        'Salt,20,5,\n',
      );
      expect(plan.toUpdate, 1);
      expect(plan.toAdd, 1);
      expect(plan.issues.map((i) => (i.line, i.issue)), [
        (3, BulkIssue.badNumber),
        (4, BulkIssue.missingName),
      ]);
      await plan.apply();
      final sugar = (await products.getProducts()).firstWhere((p) => p.barcode == '111');
      expect(sugar.sellingPrice, 50);
      expect(sugar.costPrice, 40);
      expect(sugar.stockQty, 10);
    });

    test('an export reads back with nothing new', () async {
      await products.addProduct(product('Sugar', qty: 3));
      final bulk = ProductBulk(products, now: () => t0);
      final plan = await bulk.plan(csvOf(buildCsv(await bulk.export())));
      expect((plan.toAdd, plan.toUpdate), (0, 1));
      expect(plan.issues, isEmpty);
    });

    test('a sheet without the Name column is refused', () async {
      final plan = await ProductBulk(products).plan('Price,Stock\n10,2\n');
      expect(plan.issues.single.issue, BulkIssue.noHeader);
      expect(plan.hasWork, isFalse);
    });
  });

  group('customers', () {
    test('adds new phones, updates known ones, and needs a phone', () async {
      final bulk = CustomerBulk(customers, now: () => t0);
      await (await bulk.plan(csvOf(buildCsv(bulk.template())))).apply();
      expect((await customers.getCustomers()).length, 2);

      final plan = await bulk.plan(
        'Name,Phone,City\n'
        'Ritu S,+91 98765-43210,Barpeta\n'
        'No Phone,,\n',
      );
      expect((plan.toAdd, plan.toUpdate), (0, 1));
      expect(plan.issues.single.issue, BulkIssue.missingPhone);
      await plan.apply();
      final ritu = await customers.findByPhone('+91', '9876543210');
      expect(ritu!.name, 'Ritu S');
      expect(ritu.billingCity, 'Barpeta');
      expect(ritu.openingBalance, 600);
    });
  });

  group('sales', () {
    test('rows with one invoice make one sale; pay later keeps the due; '
        'stock is not touched; importing again adds nothing', () async {
      final pid = await products.addProduct(product('Basmati rice 1 kg', qty: 10));
      final bulk = SaleBulk(sales, now: () => t0);
      final text = csvOf(buildCsv(bulk.template()));
      final plan = await bulk.plan(text);
      expect(plan.issues, isEmpty);
      expect(plan.toAdd, 2);
      final result = await plan.apply();
      expect(result.failed, isEmpty);

      final all = await sales.getAllSales();
      final first = all.firstWhere((s) => s.invoiceNumber == 'OLD-0001');
      expect(first.effectiveItems.length, 2);
      expect(first.discountedPrice, 2 * 120 + 48);
      expect(first.timestamp, DateTime(2026, 11, 1, 10, 30));
      final later = all.firstWhere((s) => s.invoiceNumber == 'OLD-0002');
      expect(later.isPayLater, isTrue);
      expect(later.amountPaid, 100);
      expect(later.customerId, isNotNull);
      expect((await products.getProductsByIds([pid]))[pid]!.stockQty, 10);

      final again = await bulk.plan(text);
      expect((again.toAdd, again.unchanged), (0, 2));
    });

    test('an export reads back as already in the app', () async {
      final bulk = SaleBulk(sales, now: () => t0);
      await (await bulk.plan(csvOf(buildCsv(bulk.template())))).apply();
      final plan = await bulk.plan(csvOf(buildCsv(await bulk.export())));
      expect((plan.toAdd, plan.unchanged), (0, 2));
      expect(plan.issues, isEmpty);
    });

    test('pay later without a phone, a bad date or no price is skipped', () async {
      final plan = await SaleBulk(sales, now: () => t0).plan(
        'Date,Item,Unit price,Status,Phone\n'
        '2026-11-01,Tea,10,pay later,\n'
        'yesterday,Tea,10,paid,\n'
        '2026-11-01,Tea,,paid,\n'
        ',Tea,10,,\n',
      );
      expect(plan.issues.map((i) => i.issue), [
        BulkIssue.payLaterNeedsPhone,
        BulkIssue.badDate,
        BulkIssue.badNumber,
      ]);
      expect(plan.toAdd, 1);
    });
  });
}
