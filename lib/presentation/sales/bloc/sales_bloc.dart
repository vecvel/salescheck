import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:equatable/equatable.dart';
import '../../../../domain/entities/sale_entity.dart';
import '../../../../domain/repositories/sales_repository.dart';

// Events
abstract class SalesEvent extends Equatable {
  @override
  List<Object?> get props => [];
}

class FetchSales extends SalesEvent {
  final DateTime? date;
  final DateTime? startDate;
  final DateTime? endDate;
  final bool allDates;

  FetchSales([this.date])
      : startDate = null,
        endDate = null,
        allDates = false;

  FetchSales.range(DateTime start, DateTime end)
      : date = null,
        startDate = start,
        endDate = end,
        allDates = false;

  FetchSales.all()
      : date = null,
        startDate = null,
        endDate = null,
        allDates = true;

  @override
  List<Object?> get props => [date, startDate, endDate, allDates];
}

class AddSaleEvent extends SalesEvent {
  final SaleEntity sale;
  AddSaleEvent(this.sale);
  @override
  List<Object?> get props => [sale];
}

class UpdateSaleEvent extends SalesEvent {
  final SaleEntity sale;
  UpdateSaleEvent(this.sale);
  @override
  List<Object?> get props => [sale];
}

class DeleteSaleEvent extends SalesEvent {
  final int id;
  DeleteSaleEvent(this.id);
  @override
  List<Object?> get props => [id];
}

// State
abstract class SalesState extends Equatable {
  @override
  List<Object?> get props => [];
}

class SalesInitial extends SalesState {}
class SalesLoading extends SalesState {}
class SalesLoaded extends SalesState {
  final List<SaleEntity> sales;
  final DateTime? date;
  final DateTime? startDate;
  final DateTime? endDate;
  final bool allDates;

  SalesLoaded(
    this.sales, {
    this.date,
    this.startDate,
    this.endDate,
    this.allDates = false,
  });

  @override
  List<Object?> get props => [sales, date, startDate, endDate, allDates];
}
class SalesError extends SalesState {
  final String message;
  SalesError(this.message);
  @override
  List<Object?> get props => [message];
}

// Bloc
class SalesBloc extends Bloc<SalesEvent, SalesState> {
  final SalesRepository repository;

  /// Id of the latest [FetchSales]. Fetches run concurrently, so a slow one
  /// (e.g. all dates) may finish after a later one; only the latest may emit.
  int _fetchId = 0;

  SalesBloc({required this.repository}) : super(SalesInitial()) {
    on<FetchSales>((event, emit) async {
      final id = ++_fetchId;
      emit(SalesLoading());
      try {
        final SalesLoaded loaded;
        if (event.allDates) {
          final sales = await repository.getAllSales();
          loaded = SalesLoaded(sales, allDates: true);
        } else if (event.startDate != null && event.endDate != null) {
          final sales =
              await repository.getSalesByRange(event.startDate!, event.endDate!);
          loaded = SalesLoaded(
            sales,
            startDate: event.startDate,
            endDate: event.endDate,
          );
        } else {
          final target = event.date ?? DateTime.now();
          final sales = await repository.getSalesByDate(target);
          loaded = SalesLoaded(sales, date: target);
        }
        if (id == _fetchId) emit(loaded);
      } catch (e) {
        if (id == _fetchId) emit(SalesError(e.toString()));
      }
    });

    on<AddSaleEvent>((event, emit) async {
      try {
        await repository.addSale(event.sale);
        // After adding, we trigger a fetch for the date of the new sale
        add(FetchSales(event.sale.timestamp));
      } catch (e) {
        emit(SalesError(e.toString()));
      }
    });

    on<UpdateSaleEvent>((event, emit) async {
      try {
        await repository.updateSale(event.sale);
        // After updating, we trigger a fetch for the date of the updated sale
        add(FetchSales(event.sale.timestamp));
      } catch (e) {
        emit(SalesError(e.toString()));
      }
    });

    on<DeleteSaleEvent>((event, emit) async {
      if (state is SalesLoaded) {
        final current = state as SalesLoaded;
        try {
          await repository.deleteSale(event.id);
          // After deleting, we refresh the current list
          if (current.allDates) {
            add(FetchSales.all());
          } else if (current.startDate != null && current.endDate != null) {
            add(FetchSales.range(current.startDate!, current.endDate!));
          } else {
            add(FetchSales(current.date ?? DateTime.now()));
          }
        } catch (e) {
          emit(SalesError(e.toString()));
        }
      }
    });
  }
}
