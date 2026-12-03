import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:equatable/equatable.dart';
import '../../../../domain/entities/customer.dart';
import '../../../../domain/entities/sale_entity.dart';
import '../../../../domain/repositories/customer_repository.dart';

// Events
abstract class CustomerEvent extends Equatable {
  @override
  List<Object?> get props => [];
}

class FetchCustomers extends CustomerEvent {
  /// Refresh in place, without the loading state (live updates).
  final bool silent;
  FetchCustomers({this.silent = false});
  @override
  List<Object?> get props => [silent];
}

class SearchCustomers extends CustomerEvent {
  final String query;
  SearchCustomers(this.query);
  @override
  List<Object?> get props => [query];
}

/// Loads one customer's summary and sales (by `customers.id`).
class FetchCustomerSales extends CustomerEvent {
  final int customerId;
  FetchCustomerSales(this.customerId);
  @override
  List<Object?> get props => [customerId];
}

// States
abstract class CustomerState extends Equatable {
  @override
  List<Object?> get props => [];
}

class CustomerInitial extends CustomerState {}
class CustomerLoading extends CustomerState {}
class CustomersLoaded extends CustomerState {
  final List<CustomerSummary> customers;
  CustomersLoaded(this.customers);
  @override
  List<Object?> get props => [customers];
}
class CustomerSalesLoaded extends CustomerState {
  final CustomerSummary customer;
  final List<SaleEntity> sales;
  CustomerSalesLoaded(this.customer, this.sales);
  @override
  List<Object?> get props => [customer, sales];
}

class CustomerError extends CustomerState {
  final String message;
  CustomerError(this.message);
  @override
  List<Object?> get props => [message];
}

// Bloc
class CustomerBloc extends Bloc<CustomerEvent, CustomerState> {
  final CustomerRepository repository;
  List<CustomerSummary> _allCustomers = [];

  CustomerBloc({required this.repository}) : super(CustomerInitial()) {
    on<FetchCustomers>((event, emit) async {
      if (!event.silent || state is! CustomersLoaded) emit(CustomerLoading());
      try {
        _allCustomers = await repository.getCustomers();
        emit(CustomersLoaded(_allCustomers));
      } catch (e) {
        emit(CustomerError(e.toString()));
      }
    });

    on<SearchCustomers>((event, emit) {
      if (event.query.isEmpty) {
        emit(CustomersLoaded(_allCustomers));
      } else {
        final q = event.query.toLowerCase();
        final filtered = _allCustomers.where((c) {
          final customer = c.customer;
          return customer.name.toLowerCase().contains(q) ||
              (customer.businessName?.toLowerCase().contains(q) ?? false) ||
              customer.phone.contains(event.query);
        }).toList();
        emit(CustomersLoaded(filtered));
      }
    });

    on<FetchCustomerSales>((event, emit) async {
      // Keep showing the loaded page while refreshing it.
      if (state is! CustomerSalesLoaded) emit(CustomerLoading());
      try {
        final customer = await repository.getCustomer(event.customerId);
        if (customer == null) {
          emit(CustomerError('Customer not found'));
          return;
        }
        final sales = await repository.getSalesForCustomer(event.customerId);
        emit(CustomerSalesLoaded(customer, sales));
      } catch (e) {
        emit(CustomerError(e.toString()));
      }
    });
  }
}
