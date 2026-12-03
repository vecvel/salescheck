import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:vecvel_daily_sales/domain/entities/sale_entity.dart';
import 'package:vecvel_daily_sales/domain/repositories/sales_repository.dart';
import 'package:vecvel_daily_sales/presentation/sales/bloc/analytics_bloc.dart';
import 'package:vecvel_daily_sales/presentation/sales/bloc/sales_bloc.dart';

/// All-dates reads finish only when [releaseAll] completes; day reads at once.
class _SlowAllRepo implements SalesRepository {
  final Completer<void> releaseAll = Completer<void>();

  SaleEntity _sale(String name) => SaleEntity(
        productName: name,
        buyingPrice: 1,
        sellingPrice: 2,
        discountedPrice: 2,
        discount: 0,
        paymentType: 'cash',
        status: 'paid',
        timestamp: DateTime(2026, 3, 14),
      );

  @override
  Future<List<SaleEntity>> getAllSales() async {
    await releaseAll.future;
    return [_sale('old'), _sale('today')];
  }

  @override
  Future<List<SaleEntity>> getSalesByDate(DateTime date) async => [_sale('today')];

  @override
  Future<List<SaleEntity>> getSalesByRange(DateTime start, DateTime end) async =>
      [_sale('today')];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('SalesBloc: a slow all-dates fetch never overwrites a later day fetch', () async {
    final repo = _SlowAllRepo();
    final bloc = SalesBloc(repository: repo);
    addTearDown(bloc.close);
    final day = DateTime(2026, 3, 14);

    bloc.add(FetchSales.all());
    await Future<void>.delayed(Duration.zero);
    bloc.add(FetchSales(day));
    final loaded = await bloc.stream.firstWhere((s) => s is SalesLoaded) as SalesLoaded;
    expect(loaded.allDates, isFalse);

    repo.releaseAll.complete();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final last = bloc.state as SalesLoaded;
    expect(last.allDates, isFalse);
    expect(last.date, day);
    expect(last.sales, hasLength(1));
  });

  test('AnalyticsBloc: stale results are dropped and export waits while pending', () async {
    final repo = _SlowAllRepo();
    final bloc = AnalyticsBloc(repository: repo);
    addTearDown(bloc.close);
    final day = DateTime(2026, 3, 14);

    bloc.add(FetchAnalytics(day, day));
    final first = await bloc.stream.firstWhere((s) => s is AnalyticsLoaded) as AnalyticsLoaded;
    expect(first.pending, isFalse);

    bloc.add(FetchAnalytics.all());
    final pending = await bloc.stream.first as AnalyticsLoaded;
    expect(pending.pending, isTrue);
    expect(pending.allDates, isFalse);

    bloc.add(FetchAnalytics(day, day));
    final latest = await bloc.stream
        .firstWhere((s) => s is AnalyticsLoaded && !s.pending) as AnalyticsLoaded;
    expect(latest.allDates, isFalse);

    repo.releaseAll.complete();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final last = bloc.state as AnalyticsLoaded;
    expect(last.allDates, isFalse);
    expect(last.pending, isFalse);
    expect(last.sales, hasLength(1));
  });
}
