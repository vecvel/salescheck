import '../entities/shop_profile.dart';

/// The shop profile (the single settings row). The older
/// `SettingsRepository` keeps working for owner/business name.
abstract class ShopProfileRepository {
  /// Defaults when nothing is saved yet.
  Future<ShopProfile> get();

  /// Writes every field, including invoicePrefix and nextInvoiceNumber, so
  /// read with [get] right before saving. Blank strings are stored as null.
  Future<void> save(ShopProfile profile);

  Stream<ShopProfile> watch();
}
