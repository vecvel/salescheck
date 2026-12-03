import 'package:flutter_test/flutter_test.dart';
import 'package:vecvel_daily_sales/data/datasources/local/app_database.dart';
import 'package:vecvel_daily_sales/data/repositories/product_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/sales_repository_impl.dart';
import 'package:vecvel_daily_sales/presentation/common/barcode_lookup.dart';

import '../data/test_helpers.dart';

void main() {
  group('cleanBarcode', () {
    test('trims and rejects blank values', () {
      expect(cleanBarcode(null), isNull);
      expect(cleanBarcode(''), isNull);
      expect(cleanBarcode('   '), isNull);
      expect(cleanBarcode(' 8901234567890\n'), '8901234567890');
    });
  });

  group('productWithBarcode', () {
    final soap = product('Soap').copyWith(id: 1, barcode: '8901030865278');
    final oil = product('Oil').copyWith(id: 2, barcode: ' 4006381333931 ');
    final oldTea = product('Tea')
        .copyWith(id: 3, barcode: '5000112637922', isArchived: true);
    final noCode = product('Loose rice').copyWith(id: 4);
    final list = [soap, oil, oldTea, noCode];

    test('finds an exact match, trimming both sides', () {
      expect(productWithBarcode(list, '8901030865278'), soap);
      expect(productWithBarcode(list, '4006381333931 '), oil);
    });

    test('ignores archived products, partial codes and blanks', () {
      expect(productWithBarcode(list, '5000112637922'), isNull);
      expect(productWithBarcode(list, '890103'), isNull);
      expect(productWithBarcode(list, ''), isNull);
      expect(productWithBarcode(const [], '8901030865278'), isNull);
    });
  });

  group('lookupScannedBarcode', () {
    late AppDatabase db;
    late ProductRepositoryImpl repo;

    setUp(() {
      db = memoryDb();
      repo = ProductRepositoryImpl(db);
    });
    tearDown(() => db.close());

    test('cancelled or blank scans resolve to null without a lookup', () async {
      var calls = 0;
      Future<Never> find(String _) async {
        calls++;
        throw StateError('should not be called');
      }

      expect(await lookupScannedBarcode(null, find), isNull);
      expect(await lookupScannedBarcode('  ', find), isNull);
      expect(calls, 0);
    });

    test('a known code opens that product; an unknown one is a miss', () async {
      final id = await repo.addProduct(
        product('Biscuits').copyWith(barcode: '8901063010277'),
      );

      final hit = await lookupScannedBarcode(' 8901063010277 ', repo.findByBarcode);
      expect(hit, isA<BarcodeMatch>());
      expect((hit as BarcodeMatch).product.id, id);

      final miss = await lookupScannedBarcode('0000000000017 ', repo.findByBarcode);
      expect(miss, isA<BarcodeMiss>());
      expect((miss as BarcodeMiss).code, '0000000000017');
    });

    test('an archived product no longer matches its old barcode', () async {
      final id = await repo.addProduct(
        product('Ink', qty: 5).copyWith(barcode: '9780201379624'),
      );
      final ink = (await repo.getProduct(id))!;
      // Used in a sale, so deleting archives it instead.
      await SalesRepositoryImpl(db).addSale(saleOf([line(ink, id, 1)]));
      expect(await repo.deleteProduct(id), isFalse);

      final result =
          await lookupScannedBarcode('9780201379624', repo.findByBarcode);
      expect(result, isA<BarcodeMiss>());
    });

    test('in-memory lookup agrees with the repository', () async {
      await repo.addProduct(product('Pen').copyWith(barcode: '4902505163343'));
      final products = await repo.getProducts();
      final viaList = await lookupScannedBarcode(
        '4902505163343',
        (code) async => productWithBarcode(products, code),
      );
      final viaRepo =
          await lookupScannedBarcode('4902505163343', repo.findByBarcode);
      expect((viaList as BarcodeMatch).product.id,
          (viaRepo as BarcodeMatch).product.id);
    });
  });

  group('BarcodeReadFilter', () {
    test('accepts a code after two identical reads in a row', () {
      final filter = BarcodeReadFilter();
      expect(filter.add(['8901030865278']), isNull);
      expect(filter.add(['8901030865278']), '8901030865278');
    });

    test('a different read restarts the count', () {
      final filter = BarcodeReadFilter();
      expect(filter.add(['8901030865278']), isNull);
      expect(filter.add(['8901030865279']), isNull);
      expect(filter.add(['8901030865278']), isNull);
      expect(filter.add(['8901030865278']), '8901030865278');
    });

    test('uses the first non-blank value in a frame and skips empty frames',
        () {
      final filter = BarcodeReadFilter();
      expect(filter.add([null, ' ', 'ABC-1 ']), isNull);
      expect(filter.add(const []), isNull);
      expect(filter.add([null]), isNull);
      expect(filter.add(['ABC-1']), 'ABC-1');
    });

    test('a single confirmation accepts the first read; reset clears', () {
      final once = BarcodeReadFilter(confirmations: 1);
      expect(once.add(['X1']), 'X1');

      final filter = BarcodeReadFilter();
      filter.add(['X1']);
      filter.reset();
      expect(filter.add(['X1']), isNull);
      expect(filter.add(['X1']), 'X1');
    });
  });
}
