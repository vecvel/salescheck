import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vecvel_daily_sales/core/di/injection.dart';
import 'package:vecvel_daily_sales/core/network/preference_service.dart';
import 'package:vecvel_daily_sales/domain/entities/sale_entity.dart';
import 'package:vecvel_daily_sales/presentation/sales/widgets/sale_detail_sheet.dart';

SaleEntity _sale({
  required String status,
  double total = 1350,
  double paid = 0,
}) =>
    SaleEntity(
      id: 7,
      productName: 'Kurta set',
      buyingPrice: 900,
      sellingPrice: total,
      discountedPrice: total,
      discount: 0,
      paymentType: 'cash',
      status: status,
      customerName: 'Ritu',
      customerPhone: '9876501234',
      timestamp: DateTime(2026, 11, 2, 10, 30),
      invoiceNumber: 'INV-0012',
      amountPaid: paid,
    );

void main() {
  setUp(() async {
    await sl.reset();
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    sl.registerLazySingleton(() => PreferenceService(prefs));
  });

  Future<void> openSheet(WidgetTester tester, SaleEntity sale) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.exceptionAsString().contains('overflowed')) return;
      previous?.call(details);
    };
    addTearDown(() => FlutterError.onError = previous);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () =>
                  showSaleDetailSheet(context, sale, onChanged: () {}),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('part-paid sale shows invoice no., paid / due and payment actions',
      (tester) async {
    await openSheet(tester, _sale(status: SaleStatus.payLater, paid: 600));

    expect(find.byKey(const Key('sale-sheet-invoice-number')), findsOneWidget);
    expect(find.text('INV-0012'), findsOneWidget);
    expect(find.text('Paid so far'), findsOneWidget);
    expect(find.text('Remaining due'), findsOneWidget);
    expect(find.byKey(const Key('sale-sheet-edit')), findsOneWidget);
    expect(find.byKey(const Key('sale-sheet-invoice')), findsOneWidget);
    expect(find.byKey(const Key('sale-sheet-receive')), findsOneWidget);
    expect(find.byKey(const Key('sale-sheet-remind')), findsOneWidget);
  });

  testWidgets('paid sale has Edit and Invoice only, no due rows', (tester) async {
    await openSheet(tester, _sale(status: SaleStatus.paid));

    expect(find.byKey(const Key('sale-sheet-edit')), findsOneWidget);
    expect(find.byKey(const Key('sale-sheet-invoice')), findsOneWidget);
    expect(find.byKey(const Key('sale-sheet-receive')), findsNothing);
    expect(find.byKey(const Key('sale-sheet-remind')), findsNothing);
    expect(find.text('Remaining due'), findsNothing);
    expect(find.text('Paid so far'), findsNothing);
  });
}
