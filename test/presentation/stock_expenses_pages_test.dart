import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vecvel_daily_sales/core/di/injection.dart';
import 'package:vecvel_daily_sales/core/network/preference_service.dart';
import 'package:vecvel_daily_sales/domain/entities/expense.dart';
import 'package:vecvel_daily_sales/domain/entities/product_entity.dart';
import 'package:vecvel_daily_sales/domain/entities/purchase.dart';
import 'package:vecvel_daily_sales/domain/repositories/expense_repository.dart';
import 'package:vecvel_daily_sales/domain/repositories/product_repository.dart';
import 'package:vecvel_daily_sales/domain/repositories/purchase_repository.dart';
import 'package:vecvel_daily_sales/l10n/gen_l10n/app_localizations.dart';
import 'package:vecvel_daily_sales/presentation/business/expenses_page.dart';
import 'package:vecvel_daily_sales/presentation/business/purchases_page.dart';

import '../data/test_helpers.dart';

class _FakeExpenses implements ExpenseRepository {
  final List<Expense> items = [];
  int _nextId = 1;

  @override
  Future<int> addExpense(Expense expense) async {
    final id = _nextId++;
    items.add(expense.copyWith(id: id));
    return id;
  }

  @override
  Future<void> updateExpense(Expense expense) async {
    final i = items.indexWhere((e) => e.id == expense.id);
    items[i] = expense;
  }

  @override
  Future<void> deleteExpense(int id) async =>
      items.removeWhere((e) => e.id == id);

  bool _inRange(DateTime t, DateTime? from, DateTime? to) {
    if (from != null && t.isBefore(DateTime(from.year, from.month, from.day))) {
      return false;
    }
    if (to != null && !t.isBefore(DateTime(to.year, to.month, to.day + 1))) {
      return false;
    }
    return true;
  }

  @override
  Future<List<Expense>> getExpenses({DateTime? from, DateTime? to}) async =>
      items.where((e) => _inRange(e.timestamp, from, to)).toList()
        ..sort((a, b) => b.timestamp.compareTo(a.timestamp));

  @override
  Future<double> totalExpenses({DateTime? from, DateTime? to}) async =>
      (await getExpenses(
        from: from,
        to: to,
      )).fold<double>(0, (s, e) => s + e.amount);
}

class _FakePurchases implements PurchaseRepository {
  final List<Purchase> items = [];
  final List<bool> updateCostFlags = [];
  int _nextId = 1;

  @override
  Future<int> addPurchase(
    Purchase purchase, {
    bool updateCostPrice = true,
  }) async {
    final id = _nextId++;
    updateCostFlags.add(updateCostPrice);
    items.add(purchase.copyWith(id: id, total: purchase.itemsTotal));
    return id;
  }

  @override
  Future<void> deletePurchase(int id) async =>
      items.removeWhere((p) => p.id == id);

  @override
  Future<Purchase?> getPurchase(int id) async =>
      items.where((p) => p.id == id).firstOrNull;

  @override
  Future<List<Purchase>> getPurchases({DateTime? from, DateTime? to}) async =>
      items.reversed.toList();
}

class _FakeProducts implements ProductRepository {
  final List<ProductEntity> products;

  _FakeProducts(this.products);

  @override
  Future<List<ProductEntity>> getProducts({
    bool includeArchived = false,
  }) async => products;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _FakeExpenses expenses;
  late _FakePurchases purchases;

  setUp(() async {
    await sl.reset();
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    expenses = _FakeExpenses();
    purchases = _FakePurchases();
    sl.registerLazySingleton(() => PreferenceService(prefs));
    sl.registerLazySingleton<ExpenseRepository>(() => expenses);
    sl.registerLazySingleton<PurchaseRepository>(() => purchases);
    sl.registerLazySingleton<ProductRepository>(
      () => _FakeProducts([
        product('Basmati Rice', cost: 40).copyWith(id: 7),
        product('Toor Dal', cost: 90).copyWith(id: 8),
      ]),
    );
  });

  Future<void> pump(WidgetTester tester, Widget page) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    // The test font is wider than the app font; overflow is checked on device.
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.exceptionAsString().contains('overflowed')) return;
      previous?.call(details);
    };
    addTearDown(() => FlutterError.onError = previous);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: page,
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> settleToasts(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  }

  testWidgets('expenses: add, see the month total, edit and delete', (
    tester,
  ) async {
    await pump(tester, const ExpensesPage());
    expect(find.text('₹0'), findsOneWidget);

    await tester.tap(find.byKey(const Key('expenses-add')));
    await tester.pumpAndSettle();
    // Saving without an amount shows the error and keeps the sheet open.
    await tester.tap(find.byKey(const Key('expense-save')));
    await tester.pumpAndSettle();
    expect(find.text('Enter an amount above zero.'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('expense-amount')), '250');
    await tester.tap(find.byKey(const Key('expense-category-transport')));
    await tester.tap(find.byKey(const Key('expense-payment-online')));
    await tester.enterText(find.byKey(const Key('expense-note')), 'Auto');
    await tester.tap(find.byKey(const Key('expense-save')));
    await tester.pumpAndSettle();
    await settleToasts(tester);

    expect(expenses.items.single.category, 'transport');
    expect(expenses.items.single.paymentType, 'online');
    expect(expenses.items.single.note, 'Auto');
    expect(find.text('Transport'), findsOneWidget);
    expect(find.text('Online · Auto'), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('expenses-month-total'))).data,
      '₹250',
    );

    // Edit the amount.
    await tester.tap(find.text('Transport'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('expense-amount')), '300');
    await tester.tap(find.byKey(const Key('expense-save')));
    await tester.pumpAndSettle();
    await settleToasts(tester);
    expect(expenses.items.single.amount, 300);

    // The previous month is empty.
    await tester.tap(find.byKey(const Key('expenses-prev-month')));
    await tester.pumpAndSettle();
    expect(find.text('Transport'), findsNothing);
    await tester.tap(find.byKey(const Key('expenses-next-month')));
    await tester.pumpAndSettle();
    expect(find.text('Transport'), findsOneWidget);

    // Delete.
    await tester.tap(find.text('Transport'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('expense-delete')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('record-delete-confirm')));
    await tester.pumpAndSettle();
    await settleToasts(tester);
    expect(expenses.items, isEmpty);
    expect(find.text('Transport'), findsNothing);
  });

  testWidgets('purchases: add with a product line, then delete', (
    tester,
  ) async {
    await pump(tester, const PurchasesPage());

    await tester.tap(find.byKey(const Key('purchases-add')));
    await tester.pumpAndSettle();
    // No items yet: save is refused.
    await tester.tap(find.byKey(const Key('purchase-save')));
    await tester.pumpAndSettle();
    expect(find.text('Add at least one item with a quantity.'), findsOneWidget);

    await tester.tap(find.byKey(const Key('purchase-add-item')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('purchase-pick-search')),
      'rice',
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('purchase-pick-8')), findsNothing);
    await tester.tap(find.byKey(const Key('purchase-pick-7')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('purchase-line-qty-0')), '3');
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const Key('purchase-total'))).data,
      '₹120',
    );

    // A typed item that is not in the catalogue.
    await tester.tap(find.byKey(const Key('purchase-add-item')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('purchase-pick-search')),
      'Bags',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('purchase-pick-custom')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('purchase-line-qty-1')), '5');
    await tester.enterText(find.byKey(const Key('purchase-line-cost-1')), '2');
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('purchase-supplier')),
      'Ram Traders',
    );
    await tester.enterText(find.byKey(const Key('purchase-bill')), 'B-9');
    await tester.ensureVisible(find.byKey(const Key('purchase-update-cost')));
    await tester.tap(find.byKey(const Key('purchase-update-cost')));
    await tester.tap(find.byKey(const Key('purchase-save')));
    await tester.pumpAndSettle();
    await settleToasts(tester);

    final saved = purchases.items.single;
    expect(saved.supplierName, 'Ram Traders');
    expect(saved.billNumber, 'B-9');
    expect(saved.items.map((i) => i.productId), [7, null]);
    expect(saved.items.first.quantity, 3);
    expect(saved.items.first.unitCost, 40);
    expect(saved.total, 130);
    expect(purchases.updateCostFlags.single, isFalse);
    expect(find.text('Ram Traders'), findsOneWidget);
    expect(find.text('₹130'), findsOneWidget);

    await tester.tap(find.text('Ram Traders'));
    await tester.pumpAndSettle();
    expect(find.text('Bags'), findsOneWidget);
    await tester.tap(find.byKey(const Key('purchase-delete')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('record-delete-confirm')));
    await tester.pumpAndSettle();
    await settleToasts(tester);
    expect(purchases.items, isEmpty);
    expect(find.text('Ram Traders'), findsNothing);
  });
}
