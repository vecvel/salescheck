import '../entities/customer.dart';
import '../entities/payment.dart';
import '../entities/sale_entity.dart';

/// Another customer already has this (country code, phone). [existing] is
/// that customer (possibly archived).
class DuplicatePhoneException implements Exception {
  final Customer existing;
  const DuplicatePhoneException(this.existing);

  @override
  String toString() =>
      'DuplicatePhoneException: ${existing.countryCode} ${existing.phone}';
}

/// Customers and their ledgers. Phones are stored normalised
/// (`normalizePhone` / `normalizeCountryCode`, phone_utils.dart); lookups
/// normalise their input the same way.
abstract class CustomerRepository {
  /// Customers with totals, oldest customer first (id order). Archived ones
  /// only with [includeArchived].
  Future<List<CustomerSummary>> getCustomers({bool includeArchived = false});

  /// [getCustomers] (non-archived), re-emitted whenever customers, sales or
  /// payments change.
  Stream<List<CustomerSummary>> watchCustomers();

  /// Any customer (archived too) with totals; `null` when missing.
  Future<CustomerSummary?> getCustomer(int id);

  Future<Customer?> findByPhone(String countryCode, String phone);

  /// Returns the new id. Name and phone are trimmed / normalised; throws
  /// [ArgumentError] for an empty name or phone and [DuplicatePhoneException]
  /// when the phone is taken. createdAt/updatedAt are set to now.
  Future<int> addCustomer(Customer customer);

  /// Saves every field (phone may change; same rules as [addCustomer]).
  /// Past sales keep their snapshot name/phone. updatedAt is set to now.
  Future<void> updateCustomer(Customer customer);

  /// Hard-deletes a customer without sales or payments; otherwise archives
  /// them. Returns `true` when hard-deleted.
  Future<bool> deleteOrArchiveCustomer(int id);

  /// The customer's sales, newest first, with items and amountPaid.
  Future<List<SaleEntity>> getSalesForCustomer(int id);

  /// Ledger lines oldest first: opening balance (at createdAt), each sale
  /// (debit = total; credit = the part settled without payment rows, i.e.
  /// total − amountPaid for a sale whose status is paid) and each payment
  /// (credit). Days are inclusive: [from] = start of that day, [to] = end of
  /// that day. With [from], everything earlier is carried into one opening
  /// line dated [from]. Running [StatementEntry.balance] ends at totalDue
  /// when no range is given.
  Future<List<StatementEntry>> getStatement(int customerId,
      {DateTime? from, DateTime? to});
}
