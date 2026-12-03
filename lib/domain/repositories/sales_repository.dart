import '../entities/payment.dart';
import '../entities/sale_entity.dart';

abstract class SalesRepository {
  /// All reads return sales with their [SaleEntity.items] loaded.
  Future<List<SaleEntity>> getSalesByDate(DateTime date);
  Future<List<SaleEntity>> getSalesByRange(DateTime start, DateTime end);
  Future<List<SaleEntity>> getAllSales();
  Future<SaleEntity?> getSale(int id);
  Future<List<SaleItemEntity>> getSaleItems(int saleId);

  /// Inserts the sale and its items and deducts stock, in one transaction.
  /// A sale with empty `items` is stored as one manual line built from its
  /// summary fields. Throws `InsufficientStockException` (stock_service.dart)
  /// when a line breaks a product's block rule. Returns the new id.
  ///
  /// Customer link (same transaction): `sale.customerId` when set (empty
  /// snapshot name/phone are filled from that customer); otherwise, when a
  /// phone is given, the customer with that (countryCode, normalised phone)
  /// is used or created (name from the sale, else the phone). The snapshot
  /// phone/country code are stored normalised.
  ///
  /// Assigns `invoiceNumber` (shop invoicePrefix + number padded to 4,
  /// advancing nextInvoiceNumber) unless the sale already has one.
  /// [initialPayment] (pay-later sales only, capped at the total) records a
  /// "paid now" payment; reaching the total flips the sale to paid.
  Future<int> addSale(SaleEntity sale, {InitialPayment? initialPayment});

  /// Restores the old lines' stock, applies the new lines and replaces the
  /// items, in one transaction. Same block rule and customer link as
  /// [addSale] (a null customerId with a phone re-links by phone; pass the
  /// old customerId to keep the link). Keeps the stored invoice number when
  /// `sale.invoiceNumber` is null. The sale's payments move with it to the
  /// new customer, and its status follows its payments (fully paid → paid).
  Future<void> updateSale(SaleEntity sale);

  /// Restores stock and deletes the sale (items and payments cascade).
  Future<void> deleteSale(int id);

  /// Backup format 3: `{format: 3, exportedAt, shopProfile: {...},
  /// products, customers, sales: [{..., items}], payments,
  /// purchases: [{..., items}], expenses}`.
  Future<Map<String, dynamic>> exportBackup();

  /// Replaces all data with a backup: format 3, format 2 (products + sales;
  /// customers and invoice numbers are derived like the v3 migration) or the
  /// old format-1 bare list of sales (each becomes one manual line). The
  /// shop profile is restored only from format 3.
  /// Throws [FormatException] (nothing is changed) for data that is not a
  /// backup, and [UnsupportedBackupFormatException] for a newer format.
  Future<void> importBackup(Object? data);
}

/// The backup was written by a newer app version (a format this build can't
/// read). Nothing is changed.
class UnsupportedBackupFormatException extends FormatException {
  const UnsupportedBackupFormatException()
      : super('Backup needs a newer version of the app');
}
