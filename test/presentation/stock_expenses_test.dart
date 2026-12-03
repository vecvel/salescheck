import 'package:flutter_test/flutter_test.dart';
import 'package:vecvel_daily_sales/data/repositories/expense_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/product_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/purchase_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/sales_repository_impl.dart';
import 'package:vecvel_daily_sales/domain/entities/expense.dart';
import 'package:vecvel_daily_sales/domain/entities/product_entity.dart';
import 'package:vecvel_daily_sales/domain/entities/purchase.dart';
import 'package:vecvel_daily_sales/domain/entities/stock_settings.dart';
import 'package:vecvel_daily_sales/presentation/business/purchase_product_search_sheet.dart';
import 'package:vecvel_daily_sales/presentation/business/stock_expense_helpers.dart';
import 'package:vecvel_daily_sales/presentation/sales/bloc/analytics_bloc.dart';

import '../data/test_helpers.dart';

Expense exp(double amount, DateTime at, {String category = 'rent'}) =>
    Expense(category: category, amount: amount, timestamp: at);

void main() {
  group('purchase entry totals', () {
    test('sums valid lines only and builds items', () {
      const lines = [
        PurchaseLineDraft(
          productId: 1,
          name: 'Rice',
          quantityText: '10',
          unitCostText: '45',
        ),
        PurchaseLineDraft(name: 'Bags', quantityText: '2.5', unitCostText: '4'),
        // Half-typed: no quantity yet.
        PurchaseLineDraft(
          productId: 2,
          name: 'Dal',
          quantityText: '',
          unitCostText: '90',
        ),
        // Quantity "." and a zero quantity are not lines yet either.
        PurchaseLineDraft(name: 'Oil', quantityText: '.', unitCostText: '100'),
        PurchaseLineDraft(name: 'Salt', quantityText: '0', unitCostText: '20'),
        // A free item (no cost) still counts.
        PurchaseLineDraft(name: 'Sample', quantityText: '1', unitCostText: ''),
      ];
      final totals = PurchaseEntryTotals.of(lines);
      expect(totals.lineCount, 3);
      expect(totals.quantity, 13.5);
      expect(totals.total, 460);

      final items = purchaseItemsFrom(lines);
      expect(items.map((i) => i.name), ['Rice', 'Bags', 'Sample']);
      expect(items.first.productId, 1);
      expect(items[1].productId, isNull);
      expect(items[1].lineTotal, 10);
      expect(items.fold<double>(0, (s, i) => s + i.lineTotal), totals.total);
    });

    test('parseAmount ignores grouping and rejects junk', () {
      expect(parseAmount(' 1,250.5 '), 1250.5);
      expect(parseAmount(''), isNull);
      expect(parseAmount('.'), isNull);
      expect(parseAmount('abc'), isNull);
    });

    test(
      'a saved purchase total matches the form total and adds stock',
      () async {
        final db = memoryDb();
        addTearDown(db.close);
        final products = ProductRepositoryImpl(db);
        final rice = await products.addProduct(
          product('Rice', qty: 2, cost: 40),
        );
        final lines = [
          PurchaseLineDraft(
            productId: rice,
            name: 'Rice',
            quantityText: '10',
            unitCostText: '45',
          ),
          const PurchaseLineDraft(
            name: 'Bags',
            quantityText: '5',
            unitCostText: '2',
          ),
        ];
        final repo = PurchaseRepositoryImpl(db);
        final id = await repo.addPurchase(
          Purchase(timestamp: t0, items: purchaseItemsFrom(lines)),
          updateCostPrice: false,
        );
        expect(
          (await repo.getPurchase(id))!.total,
          PurchaseEntryTotals.of(lines).total,
        );
        final r = (await products.getProduct(rice))!;
        expect(r.stockQty, 12);
        expect(r.costPrice, 40);
      },
    );

    test('product search matches name or barcode, case-insensitively', () {
      final list = [
        product('Basmati Rice').copyWith(id: 1, barcode: '890123'),
        product('Toor Dal').copyWith(id: 2),
      ];
      expect(filterPurchaseProducts(list, '').length, 2);
      expect(filterPurchaseProducts(list, 'rice').single.id, 1);
      expect(filterPurchaseProducts(list, ' DAL ').single.id, 2);
      expect(filterPurchaseProducts(list, '9012').single.id, 1);
      expect(filterPurchaseProducts(list, 'oil'), isEmpty);
    });
  });

  group('expense months', () {
    test('month helpers handle year boundaries', () {
      expect(monthStart(DateTime(2026, 11, 4, 15)), DateTime(2026, 11));
      expect(monthEnd(DateTime(2026, 2, 10)), DateTime(2026, 2, 28));
      expect(monthEnd(DateTime(2028, 2, 10)), DateTime(2028, 2, 29));
      expect(monthEnd(DateTime(2026, 12, 31)), DateTime(2026, 12, 31));
      expect(addMonths(DateTime(2026, 12), 1), DateTime(2027, 1));
      expect(addMonths(DateTime(2026, 1), -1), DateTime(2025, 12));
      expect(
        atTimeOf(DateTime(2026, 3, 1), DateTime(2026, 5, 9, 14, 30)),
        DateTime(2026, 3, 1, 14, 30),
      );
    });

    test('groups by day, newest day and newest expense first', () {
      final groups = groupExpensesByDay([
        exp(100, DateTime(2026, 3, 2, 9)),
        exp(50, DateTime(2026, 3, 5, 8)),
        exp(25, DateTime(2026, 3, 2, 18), category: 'transport'),
        exp(10, DateTime(2026, 3, 5, 20)),
      ]);
      expect(groups.map((g) => g.day), [
        DateTime(2026, 3, 5),
        DateTime(2026, 3, 2),
      ]);
      expect(groups.first.expenses.map((e) => e.amount), [10, 50]);
      expect(groups.first.total, 60);
      expect(groups.last.expenses.map((e) => e.category), [
        'transport',
        'rent',
      ]);
      expect(groups.last.total, 125);
      expect(groupExpensesByDay(const []), isEmpty);
    });

    test('a month query covers its first and last day only', () async {
      final db = memoryDb();
      addTearDown(db.close);
      final repo = ExpenseRepositoryImpl(db);
      await repo.addExpense(exp(1, DateTime(2026, 2, 28, 23, 59)));
      await repo.addExpense(exp(2, DateTime(2026, 3, 1, 0, 0)));
      await repo.addExpense(exp(4, DateTime(2026, 3, 31, 23, 59)));
      await repo.addExpense(exp(8, DateTime(2026, 4, 1, 0, 1)));
      final month = monthStart(DateTime(2026, 3, 15));
      final list = await repo.getExpenses(from: month, to: monthEnd(month));
      expect(expensesTotal(list), 6);
      expect(groupExpensesByDay(list).length, 2);
    });
  });

  group('net profit', () {
    test('AnalyticsLoaded subtracts the period expenses', () {
      final sale = saleOf([line(product('Rice', cost: 10, price: 15), 1, 4)]);
      final state = AnalyticsLoaded([sale], t0, t0, expenses: 5);
      expect(state.totalProfit, 20);
      expect(state.netProfit, 15);
      expect(state.asPending().expenses, 5);
      expect(AnalyticsLoaded([sale], t0, t0).netProfit, 20);
    });

    test('AnalyticsBloc totals expenses for the fetched period', () async {
      final db = memoryDb();
      addTearDown(db.close);
      final products = ProductRepositoryImpl(db);
      final sales = SalesRepositoryImpl(
        db,
        stockSettings: () => const StockSettings(),
      );
      final expenses = ExpenseRepositoryImpl(db);
      final rice = product(
        'Rice',
        type: ProductType.nonStock,
        cost: 10,
        price: 15,
      );
      final riceId = await products.addProduct(rice);
      await sales.addSale(saleOf([line(rice, riceId, 4)], at: t0)); // +20
      await expenses.addExpense(exp(7, t0));
      await expenses.addExpense(exp(100, t0.add(const Duration(days: 3))));

      final bloc = AnalyticsBloc(
        repository: sales,
        expenseRepository: expenses,
      );
      addTearDown(bloc.close);

      bloc.add(FetchAnalytics(t0, t0));
      var s =
          await bloc.stream.firstWhere(
                (s) => s is AnalyticsLoaded && !s.pending,
              )
              as AnalyticsLoaded;
      expect(s.expenses, 7);
      expect(s.netProfit, 13);

      bloc.add(FetchAnalytics.all());
      s =
          await bloc.stream.firstWhere(
                (s) => s is AnalyticsLoaded && !s.pending && s.allDates,
              )
              as AnalyticsLoaded;
      expect(s.expenses, 107);
      expect(s.netProfit, -87);
    });

    test('without an expense source expenses are zero', () async {
      final db = memoryDb();
      addTearDown(db.close);
      final bloc = AnalyticsBloc(
        repository: SalesRepositoryImpl(
          db,
          stockSettings: () => const StockSettings(),
        ),
      );
      addTearDown(bloc.close);
      bloc.add(FetchAnalytics.all());
      final s =
          await bloc.stream.firstWhere((s) => s is AnalyticsLoaded)
              as AnalyticsLoaded;
      expect(s.expenses, 0);
    });
  });
}
