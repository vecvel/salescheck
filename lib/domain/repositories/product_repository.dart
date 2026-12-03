import '../entities/product_entity.dart';
import '../entities/stock_settings.dart';

/// Thrown when a product name (case-insensitive, trimmed) is already used by
/// another non-archived product.
class DuplicateProductNameException implements Exception {
  final String name;
  const DuplicateProductNameException(this.name);

  @override
  String toString() => 'DuplicateProductNameException: $name';
}

/// Thrown when a barcode (trimmed) is already used by another non-archived
/// product.
class DuplicateBarcodeException implements Exception {
  final String barcode;
  const DuplicateBarcodeException(this.barcode);

  @override
  String toString() => 'DuplicateBarcodeException: $barcode';
}

abstract class ProductRepository {
  /// Products ordered by name. Archived ones only with [includeArchived].
  Stream<List<ProductEntity>> watchProducts({bool includeArchived = false});

  Future<List<ProductEntity>> getProducts({bool includeArchived = false});

  /// Any product, archived or not; `null` when it does not exist.
  Future<ProductEntity?> getProduct(int id);

  /// Products with the given ids (archived included), keyed by id.
  Future<Map<int, ProductEntity>> getProductsByIds(Iterable<int> ids);

  /// The non-archived product with this barcode (trimmed, exact), else
  /// `null`.
  Future<ProductEntity?> findByBarcode(String code);

  /// Returns the new id. Throws [DuplicateProductNameException] or
  /// [DuplicateBarcodeException].
  Future<int> addProduct(ProductEntity product);

  /// Throws [DuplicateProductNameException] when renamed onto another
  /// product, [DuplicateBarcodeException] for a taken barcode.
  Future<void> updateProduct(ProductEntity product);

  /// Hard-deletes a product never used in a sale or purchase; otherwise
  /// archives it so past sales keep their link. Returns `true` when it was hard-deleted.
  Future<bool> deleteProduct(int id);

  /// Adds [delta] (may be negative) to the product's stock.
  Future<void> adjustStock(int id, double delta);

  /// Number of non-archived stock products that need restocking under
  /// [settings]: status low, plus out and negative when [includeOut].
  Stream<int> watchLowStockCount(StockSettings settings, {bool includeOut = true});
}
