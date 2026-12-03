import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:equatable/equatable.dart';
import '../../../../domain/entities/sale_entity.dart';
import '../../../../domain/repositories/expense_repository.dart';
import '../../../../domain/repositories/sales_repository.dart';

// Events
abstract class AnalyticsEvent extends Equatable {
  @override
  List<Object?> get props => [];
}

class FetchAnalytics extends AnalyticsEvent {
  final DateTime? start;
  final DateTime? end;
  final bool allDates;

  FetchAnalytics(this.start, this.end, {this.allDates = false});

  FetchAnalytics.range(DateTime s, DateTime e)
      : start = s,
        end = e,
        allDates = false;

  FetchAnalytics.all()
      : start = null,
        end = null,
        allDates = true;

  @override
  List<Object?> get props => [start, end, allDates];
}

// State
abstract class AnalyticsState extends Equatable {
  @override
  List<Object?> get props => [];
}

class AnalyticsInitial extends AnalyticsState {}
class AnalyticsLoading extends AnalyticsState {}
class AnalyticsLoaded extends AnalyticsState {
  final List<SaleEntity> sales;
  final DateTime? start;
  final DateTime? end;
  final bool allDates;

  /// A fetch for another period is in flight: [sales] still belong to the
  /// previous period (kept on screen to avoid a flash), so don't export them.
  final bool pending;

  /// Σ expenses recorded in the same period (0 without an expense source).
  final double expenses;

  AnalyticsLoaded(this.sales, this.start, this.end,
      {this.allDates = false, this.pending = false, this.expenses = 0});

  AnalyticsLoaded asPending() => AnalyticsLoaded(sales, start, end,
      allDates: allDates, pending: true, expenses: expenses);

  double get totalSales => sales.fold(0.0, (sum, item) => sum + item.discountedPrice);
  double get totalProfit => sales.fold(0.0, (sum, item) => sum + item.profit);
  int get count => sales.length;

  /// Gross profit minus the period's expenses.
  double get netProfit => totalProfit - expenses;

  @override
  List<Object?> get props => [sales, start, end, allDates, pending, expenses];
}
class AnalyticsError extends AnalyticsState {
  final String message;
  AnalyticsError(this.message);
  @override
  List<Object?> get props => [message];
}

// Bloc
class AnalyticsBloc extends Bloc<AnalyticsEvent, AnalyticsState> {
  final SalesRepository repository;

  /// Optional: when set, each fetch also totals the period's expenses.
  final ExpenseRepository? expenseRepository;

  /// Id of the latest fetch. Fetches run concurrently, so a slow one (e.g.
  /// all dates) may finish after a later one; only the latest may emit.
  int _fetchId = 0;

  AnalyticsBloc({required this.repository, this.expenseRepository})
      : super(AnalyticsInitial()) {
    on<FetchAnalytics>((event, emit) async {
      final id = ++_fetchId;
      final current = state;
      if (current is AnalyticsLoaded) {
        if (!current.pending) emit(current.asPending());
      } else {
        emit(AnalyticsLoading());
      }
      try {
        final AnalyticsLoaded loaded;
        final expenses = expenseRepository;
        if (event.allDates) {
          final sales = await repository.getAllSales();
          final spent = await expenses?.totalExpenses() ?? 0.0;
          loaded = AnalyticsLoaded(sales, null, null,
              allDates: true, expenses: spent);
        } else if (event.start != null && event.end != null) {
          final sales = await repository.getSalesByRange(event.start!, event.end!);
          final spent = await expenses?.totalExpenses(
                  from: event.start, to: event.end) ??
              0.0;
          loaded = AnalyticsLoaded(sales, event.start, event.end,
              expenses: spent);
        } else {
          final now = DateTime.now();
          final sales = await repository.getSalesByDate(now);
          final spent =
              await expenses?.totalExpenses(from: now, to: now) ?? 0.0;
          loaded = AnalyticsLoaded(sales, now, now, expenses: spent);
        }
        if (id == _fetchId) emit(loaded);
      } catch (e) {
        if (id == _fetchId) emit(AnalyticsError(e.toString()));
      }
    });
  }
}
