import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/preference_service.dart';
import '../../../domain/entities/product_entity.dart';
import '../../../domain/entities/stock_settings.dart';
import '../../../domain/repositories/product_repository.dart';

export '../../../domain/entities/product_entity.dart';
export '../../../domain/entities/stock_settings.dart';

/// Filter chips of the Products tab.
///
/// "Low on stock" means *needs restocking*: [low] includes products that are
/// low, out of stock or below zero (the same set the Home low-stock card and
/// `ProductRepository.watchLowStockCount` count), so the card's number always
/// matches the list it opens. [out] (out of stock or below zero) is a subset.
/// [all] is "no filter"; the rest are the chips on the Products tab, in order.
enum ProductFilter { all, low, out, stock, nonStock, services }

/// True for the statuses [ProductFilter.low] (and the Home card) count.
bool isLowOnStock(StockStatus s) =>
    s == StockStatus.low || s == StockStatus.out || s == StockStatus.negative;

// ---------------------------------------------------------------- events

abstract class ProductsEvent extends Equatable {
  const ProductsEvent();
  @override
  List<Object?> get props => [];
}

/// Starts listening to the product catalogue and loads stock settings.
class ProductsLoad extends ProductsEvent {
  const ProductsLoad();
}

class ProductsSearch extends ProductsEvent {
  final String query;
  const ProductsSearch(this.query);
  @override
  List<Object?> get props => [query];
}

class ProductsSetFilter extends ProductsEvent {
  final ProductFilter filter;
  const ProductsSetFilter(this.filter);
  @override
  List<Object?> get props => [filter];
}

class ProductsAdd extends ProductsEvent {
  final ProductEntity product;
  const ProductsAdd(this.product);
  @override
  List<Object?> get props => [product];
}

class ProductsUpdate extends ProductsEvent {
  final ProductEntity product;
  const ProductsUpdate(this.product);
  @override
  List<Object?> get props => [product];
}

class ProductsDelete extends ProductsEvent {
  final int id;
  const ProductsDelete(this.id);
  @override
  List<Object?> get props => [id];
}

/// Adds [delta] (may be negative) to a product's stock.
class ProductsAdjustStock extends ProductsEvent {
  final int id;
  final double delta;
  const ProductsAdjustStock(this.id, this.delta);
  @override
  List<Object?> get props => [id, delta];
}

class ProductsUpdateSettings extends ProductsEvent {
  final StockSettings settings;
  const ProductsUpdateSettings(this.settings);
  @override
  List<Object?> get props => [settings];
}

class ProductsMarkHintSeen extends ProductsEvent {
  const ProductsMarkHintSeen();
}

class _ProductsChanged extends ProductsEvent {
  final List<ProductEntity> products;
  const _ProductsChanged(this.products);
  @override
  List<Object?> get props => [products];
}

class _ProductsFailed extends ProductsEvent {
  final Object error;
  const _ProductsFailed(this.error);
  @override
  List<Object?> get props => [error];
}

// ---------------------------------------------------------------- state

enum ProductsStatus { initial, loading, ready, failure }

/// One-shot outcome of an action, shown once (toast or inline error).
enum ProductsMessageKind {
  /// Add/update refused: another product already has this name.
  duplicateName,

  /// Add/update refused: another product already has this barcode.
  duplicateBarcode,
  added,
  updated,

  /// Hard-deleted (never used in a sale).
  deleted,

  /// Used in past sales, so archived instead of deleted.
  archived,
  error,
}

class ProductsMessage extends Equatable {
  final ProductsMessageKind kind;

  /// Product name involved, or the error text for [ProductsMessageKind.error].
  final String? detail;

  /// Increases on every message so identical messages still differ.
  final int id;

  const ProductsMessage(this.kind, {this.detail, required this.id});

  @override
  List<Object?> get props => [kind, detail, id];
}

class ProductsState extends Equatable {
  final ProductsStatus status;

  /// All non-archived products, ordered by name.
  final List<ProductEntity> products;
  final String query;
  final ProductFilter filter;
  final StockSettings settings;
  final bool hintSeen;

  /// Set only on the state emitted right after an action; cleared on the
  /// next emission. Listen with `listenWhen: (a, b) => b.message != null &&
  /// a.message != b.message`.
  final ProductsMessage? message;

  // Derived counts (computed once per state).
  final int allCount;
  final int lowCount;
  final int outCount;
  final int stockCount;
  final int nonStockCount;
  final int servicesCount;

  /// Σ costPrice × max(stockQty, 0) over stock-tracked products.
  final double totalStockValue;

  factory ProductsState({
    ProductsStatus status = ProductsStatus.initial,
    List<ProductEntity> products = const [],
    String query = '',
    ProductFilter filter = ProductFilter.all,
    StockSettings settings = const StockSettings(),
    bool hintSeen = false,
    ProductsMessage? message,
  }) {
    var low = 0, out = 0, stock = 0, nonStock = 0, services = 0;
    var value = 0.0;
    for (final p in products) {
      switch (p.status(settings)) {
        case StockStatus.low:
          low++;
        case StockStatus.out:
        case StockStatus.negative:
          low++;
          out++;
        case StockStatus.ok:
        case StockStatus.untracked:
          break;
      }
      switch (p.type) {
        case ProductType.stock:
          stock++;
        case ProductType.nonStock:
          nonStock++;
        case ProductType.service:
          services++;
      }
      if (p.tracksStock && p.stockQty > 0) value += p.costPrice * p.stockQty;
    }
    return ProductsState._(
      status: status,
      products: products,
      query: query,
      filter: filter,
      settings: settings,
      hintSeen: hintSeen,
      message: message,
      allCount: products.length,
      lowCount: low,
      outCount: out,
      stockCount: stock,
      nonStockCount: nonStock,
      servicesCount: services,
      totalStockValue: value,
    );
  }

  const ProductsState._({
    required this.status,
    required this.products,
    required this.query,
    required this.filter,
    required this.settings,
    required this.hintSeen,
    required this.message,
    required this.allCount,
    required this.lowCount,
    required this.outCount,
    required this.stockCount,
    required this.nonStockCount,
    required this.servicesCount,
    required this.totalStockValue,
  });

  /// Count shown on a filter chip.
  int countFor(ProductFilter f) => switch (f) {
        ProductFilter.all => allCount,
        ProductFilter.low => lowCount,
        ProductFilter.out => outCount,
        ProductFilter.stock => stockCount,
        ProductFilter.nonStock => nonStockCount,
        ProductFilter.services => servicesCount,
      };

  StockStatus statusOf(ProductEntity p) => p.status(settings);

  bool matchesFilter(ProductEntity p, ProductFilter f) {
    switch (f) {
      case ProductFilter.all:
        return true;
      case ProductFilter.low:
        return isLowOnStock(p.status(settings));
      case ProductFilter.out:
        final s = p.status(settings);
        return s == StockStatus.out || s == StockStatus.negative;
      case ProductFilter.stock:
        return p.type == ProductType.stock;
      case ProductFilter.nonStock:
        return p.type == ProductType.nonStock;
      case ProductFilter.services:
        return p.type == ProductType.service;
    }
  }

  /// Products matching [filter] and [query] (case-insensitive name match).
  List<ProductEntity> get visible {
    final q = query.trim().toLowerCase();
    return products
        .where((p) => matchesFilter(p, filter))
        .where((p) => q.isEmpty || p.name.toLowerCase().contains(q))
        .toList();
  }

  /// For inline form validation: true when another non-archived product
  /// already uses [name] (case-insensitive, trimmed).
  bool nameExists(String name, {int? exceptId}) {
    final key = name.trim().toLowerCase();
    if (key.isEmpty) return false;
    return products.any((p) => p.id != exceptId && p.name.trim().toLowerCase() == key);
  }

  /// For inline form validation: true when another non-archived product
  /// already uses [barcode] (trimmed, exact).
  bool barcodeExists(String barcode, {int? exceptId}) {
    final code = barcode.trim();
    if (code.isEmpty) return false;
    return products.any((p) => p.id != exceptId && p.barcode?.trim() == code);
  }

  ProductsState copyWith({
    ProductsStatus? status,
    List<ProductEntity>? products,
    String? query,
    ProductFilter? filter,
    StockSettings? settings,
    bool? hintSeen,
    ProductsMessage? message,
  }) {
    return ProductsState(
      status: status ?? this.status,
      products: products ?? this.products,
      query: query ?? this.query,
      filter: filter ?? this.filter,
      settings: settings ?? this.settings,
      hintSeen: hintSeen ?? this.hintSeen,
      // One-shot: dropped unless given again.
      message: message,
    );
  }

  @override
  List<Object?> get props => [status, products, query, filter, settings, hintSeen, message];
}

// ---------------------------------------------------------------- bloc

class ProductsBloc extends Bloc<ProductsEvent, ProductsState> {
  final ProductRepository repository;
  final PreferenceService preferences;

  StreamSubscription<List<ProductEntity>>? _sub;
  int _messageSeq = 0;

  ProductsBloc({required this.repository, required this.preferences})
      : super(ProductsState(
          settings: preferences.getStockSettings(),
          hintSeen: preferences.productsHintSeen,
        )) {
    on<ProductsLoad>(_onLoad);
    on<_ProductsChanged>((e, emit) =>
        emit(state.copyWith(status: ProductsStatus.ready, products: e.products)));
    on<_ProductsFailed>((e, emit) => emit(state.copyWith(
          status: ProductsStatus.failure,
          message: _msg(ProductsMessageKind.error, e.error.toString()),
        )));
    on<ProductsSearch>((e, emit) => emit(state.copyWith(query: e.query)));
    on<ProductsSetFilter>((e, emit) => emit(state.copyWith(filter: e.filter)));
    on<ProductsAdd>(_onAdd);
    on<ProductsUpdate>(_onUpdate);
    on<ProductsDelete>(_onDelete);
    on<ProductsAdjustStock>(_onAdjust);
    on<ProductsUpdateSettings>(_onSettings);
    on<ProductsMarkHintSeen>(_onHintSeen);
  }

  ProductsMessage _msg(ProductsMessageKind kind, [String? detail]) =>
      ProductsMessage(kind, detail: detail, id: ++_messageSeq);

  Future<void> _onLoad(ProductsLoad event, Emitter<ProductsState> emit) async {
    emit(state.copyWith(
      status: state.status == ProductsStatus.ready ? null : ProductsStatus.loading,
      settings: preferences.getStockSettings(),
      hintSeen: preferences.productsHintSeen,
    ));
    await _sub?.cancel();
    _sub = repository.watchProducts().listen(
          (list) => add(_ProductsChanged(list)),
          onError: (Object e) => add(_ProductsFailed(e)),
        );
  }

  Future<void> _onAdd(ProductsAdd event, Emitter<ProductsState> emit) async {
    try {
      final now = DateTime.now();
      await repository.addProduct(event.product.copyWith(createdAt: now, updatedAt: now));
      emit(state.copyWith(message: _msg(ProductsMessageKind.added, event.product.name.trim())));
    } on DuplicateProductNameException catch (e) {
      emit(state.copyWith(message: _msg(ProductsMessageKind.duplicateName, e.name)));
    } on DuplicateBarcodeException catch (e) {
      emit(state.copyWith(message: _msg(ProductsMessageKind.duplicateBarcode, e.barcode)));
    } catch (e) {
      emit(state.copyWith(message: _msg(ProductsMessageKind.error, e.toString())));
    }
  }

  Future<void> _onUpdate(ProductsUpdate event, Emitter<ProductsState> emit) async {
    try {
      await repository.updateProduct(event.product);
      emit(state.copyWith(message: _msg(ProductsMessageKind.updated, event.product.name.trim())));
    } on DuplicateProductNameException catch (e) {
      emit(state.copyWith(message: _msg(ProductsMessageKind.duplicateName, e.name)));
    } on DuplicateBarcodeException catch (e) {
      emit(state.copyWith(message: _msg(ProductsMessageKind.duplicateBarcode, e.barcode)));
    } catch (e) {
      emit(state.copyWith(message: _msg(ProductsMessageKind.error, e.toString())));
    }
  }

  Future<void> _onDelete(ProductsDelete event, Emitter<ProductsState> emit) async {
    try {
      final name = state.products.where((p) => p.id == event.id).firstOrNull?.name;
      final hard = await repository.deleteProduct(event.id);
      emit(state.copyWith(
        message: _msg(hard ? ProductsMessageKind.deleted : ProductsMessageKind.archived, name),
      ));
    } catch (e) {
      emit(state.copyWith(message: _msg(ProductsMessageKind.error, e.toString())));
    }
  }

  Future<void> _onAdjust(ProductsAdjustStock event, Emitter<ProductsState> emit) async {
    try {
      await repository.adjustStock(event.id, event.delta);
    } catch (e) {
      emit(state.copyWith(message: _msg(ProductsMessageKind.error, e.toString())));
    }
  }

  Future<void> _onSettings(ProductsUpdateSettings event, Emitter<ProductsState> emit) async {
    await preferences.setStockSettings(event.settings);
    emit(state.copyWith(settings: preferences.getStockSettings()));
  }

  Future<void> _onHintSeen(ProductsMarkHintSeen event, Emitter<ProductsState> emit) async {
    await preferences.setProductsHintSeen();
    emit(state.copyWith(hintSeen: true));
  }

  @override
  Future<void> close() async {
    await _sub?.cancel();
    return super.close();
  }
}
