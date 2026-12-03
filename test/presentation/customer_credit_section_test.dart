import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toastification/toastification.dart';
import 'package:vecvel_daily_sales/core/di/injection.dart';
import 'package:vecvel_daily_sales/core/network/preference_service.dart';
import 'package:vecvel_daily_sales/domain/entities/customer.dart';
import 'package:vecvel_daily_sales/domain/entities/payment.dart';
import 'package:vecvel_daily_sales/domain/entities/sale_entity.dart';
import 'package:vecvel_daily_sales/domain/repositories/customer_repository.dart';
import 'package:vecvel_daily_sales/domain/repositories/payment_repository.dart';
import 'package:vecvel_daily_sales/domain/repositories/sales_repository.dart';
import 'package:vecvel_daily_sales/l10n/gen_l10n/app_localizations.dart';
import 'package:vecvel_daily_sales/presentation/customers/widgets/customer_credit_section.dart';
import 'package:vecvel_daily_sales/presentation/sales/bloc/sales_bloc.dart';
import 'package:vecvel_daily_sales/presentation/sales/pages/sales_list_page.dart';

class _FakePayments implements PaymentRepository {
  List<Payment> payments;
  final List<(int, double, String, String?)> recorded = [];
  final List<int> deleted = [];

  _FakePayments(this.payments);

  @override
  Future<List<Payment>> getPayments(int customerId) async => payments;

  @override
  Future<List<int>> recordPayment({
    required int customerId,
    required double amount,
    required String method,
    String? note,
    DateTime? at,
  }) async {
    recorded.add((customerId, amount, method, note));
    return [99];
  }

  @override
  Future<void> deletePayment(int id) async {
    deleted.add(id);
    payments = payments.where((p) => p.id != id).toList();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeCustomers implements CustomerRepository {
  final List<SaleEntity> sales;
  _FakeCustomers(this.sales);

  @override
  Future<List<SaleEntity>> getSalesForCustomer(int id) async => sales;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSales implements SalesRepository {
  final List<SaleEntity> sales;
  _FakeSales(this.sales);

  @override
  Future<List<SaleEntity>> getSalesByDate(DateTime date) async => sales;

  @override
  Future<List<SaleEntity>> getAllSales() async => sales;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

SaleEntity _sale(int id, double total, double paid, DateTime at, String? inv) =>
    SaleEntity(
      id: id,
      productName: 'Item $id',
      buyingPrice: 0,
      sellingPrice: total,
      discountedPrice: total,
      discount: 0,
      paymentType: 'cash',
      status: SaleStatus.payLater,
      customerName: 'Asha',
      customerPhone: '9876543210',
      timestamp: at,
      customerId: 7,
      invoiceNumber: inv,
      amountPaid: paid,
    );

void main() {
  final created = DateTime(2026, 3, 1, 9);
  final customer = Customer(
    id: 7,
    name: 'Asha',
    phone: '9876543210',
    openingBalance: 300,
    createdAt: created,
    updatedAt: created,
  );
  // Opening 300 − 200 paid = 100; INV-0001 1000 − 250 = 750; INV-0002 500.
  const totalDue = 1350.0;
  final summary = CustomerSummary(
    customer: customer,
    totalBilled: 1500,
    totalDue: totalDue,
    salesCount: 2,
    dueSalesCount: 2,
  );
  final sales = [
    _sale(2, 500, 0, DateTime(2026, 3, 6, 10), 'INV-0002'),
    _sale(1, 1000, 250, DateTime(2026, 3, 4, 10), 'INV-0001'),
  ];

  late _FakePayments payments;

  setUp(() async {
    await sl.reset();
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    payments = _FakePayments([
      Payment(
        id: 5,
        customerId: 7,
        saleId: 1,
        amount: 250,
        method: PaymentMethod.online,
        note: 'Paid by son',
        timestamp: DateTime(2026, 3, 5, 12),
        saleInvoiceNumber: 'INV-0001',
      ),
      Payment(
        id: 4,
        customerId: 7,
        amount: 200,
        method: PaymentMethod.cash,
        timestamp: DateTime(2026, 3, 2, 12),
      ),
    ]);
    sl.registerLazySingleton(() => PreferenceService(prefs));
    sl.registerLazySingleton<PaymentRepository>(() => payments);
    sl.registerLazySingleton<CustomerRepository>(() => _FakeCustomers(sales));
  });

  Widget app(Widget home) => ScreenUtilInit(
        designSize: const Size(375, 812),
        builder: (_, _) => ToastificationWrapper(
          child: MaterialApp(
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: home,
          ),
        ),
      );

  Future<void> pumpSection(WidgetTester tester, VoidCallback onChanged) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app(Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: CustomerCreditSection(summary: summary, onChanged: onChanged),
          ),
        ],
      ),
    )));
    await tester.pumpAndSettle();
  }

  /// Lets toasts close so no timers are left pending.
  Future<void> settleToasts(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  }

  testWidgets('shows the due, the unpaid opening balance and the payments',
      (tester) async {
    await pumpSection(tester, () {});
    expect(find.text('₹1,350'), findsOneWidget);
    expect(find.text('Includes opening balance ₹100'), findsOneWidget);
    expect(find.text('2 payments'), findsOneWidget);
    expect(find.text('₹250'), findsOneWidget);
    expect(find.textContaining('Online · INV-0001'), findsOneWidget);
    expect(find.text('Paid by son'), findsOneWidget);
    expect(find.textContaining('Cash · Opening balance'), findsOneWidget);
    expect(find.byKey(const Key('credit-receive-payment')), findsOneWidget);
    expect(find.byKey(const Key('credit-remind')), findsOneWidget);
    expect(find.byKey(const Key('credit-statement')), findsOneWidget);
  });

  testWidgets('deleting a payment asks first, then reloads', (tester) async {
    var changed = 0;
    await pumpSection(tester, () => changed++);

    await tester.tap(find.byKey(const Key('credit-payment-delete-5')));
    await tester.pumpAndSettle();
    expect(find.text('Delete payment'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(payments.deleted, isEmpty);

    await tester.tap(find.byKey(const Key('credit-payment-delete-5')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('credit-confirm')));
    await tester.pumpAndSettle();
    expect(payments.deleted, [5]);
    expect(changed, 1);
    expect(find.text('1 payment'), findsOneWidget);
    await settleToasts(tester);
  });

  testWidgets('receive payment: prefilled with the due, capped, then saved',
      (tester) async {
    var changed = 0;
    await pumpSection(tester, () => changed++);

    await tester.tap(find.byKey(const Key('credit-receive-payment')));
    await tester.pumpAndSettle();
    final amountField = find.byKey(const Key('receive-payment-amount'));
    expect(tester.widget<TextField>(amountField).controller!.text, '1350');
    // The full due clears everything.
    expect(find.text('Clears Opening balance, INV-0001, INV-0002'),
        findsOneWidget);

    await tester.enterText(amountField, '2000');
    await tester.pumpAndSettle();
    expect(find.text('Cannot be more than the due amount ₹1,350.'),
        findsOneWidget);
    await tester.tap(find.byKey(const Key('receive-payment-save')));
    await tester.pumpAndSettle();
    expect(payments.recorded, isEmpty);

    await tester.enterText(amountField, '400');
    await tester.pumpAndSettle();
    expect(find.text('Clears Opening balance · ₹300 towards INV-0001'),
        findsOneWidget);
    await tester.tap(find.byKey(const Key('receive-payment-method-online')));
    await tester.enterText(
        find.byKey(const Key('receive-payment-note')), 'UPI ref 123');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('receive-payment-save')));
    await tester.pumpAndSettle();

    expect(payments.recorded, [(7, 400.0, PaymentMethod.online, 'UPI ref 123')]);
    expect(changed, 1);
    expect(find.byKey(const Key('receive-payment-save')), findsNothing);
    await settleToasts(tester);
  });

  testWidgets('Home row shows the remaining due of a part-paid sale',
      (tester) async {
    final now = DateTime.now();
    final fakeSales = _FakeSales([
      _sale(1, 1000, 250, now, 'INV-0001').copyWith(productName: 'Saree'),
      _sale(2, 400, 0, now, 'INV-0002').copyWith(productName: 'Phone cover'),
    ]);
    sl.registerLazySingleton<SalesRepository>(() => fakeSales);
    sl.registerLazySingleton(() => SalesBloc(repository: sl()));

    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.exceptionAsString().contains('overflowed')) return;
      previous?.call(details);
    };
    addTearDown(() => FlutterError.onError = previous);

    await tester.pumpWidget(app(const SalesListPage()));
    await tester.pumpAndSettle();

    expect(find.textContaining('₹750 due · Cash'), findsOneWidget);
    // An untouched pay-later sale keeps its usual label.
    expect(find.textContaining('Pay Later · Cash'), findsOneWidget);
  });
}
