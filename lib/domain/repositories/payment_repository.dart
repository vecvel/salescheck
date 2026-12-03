import '../entities/payment.dart';

/// Payments received from customers.
///
/// A pay-later sale whose payments reach its total flips to status `paid`;
/// deleting a payment that leaves it short flips it back to `pay later`.
/// Amounts are rupees; 0.005 tolerance.
abstract class PaymentRepository {
  /// Records [amount] from the customer, settling the oldest dues first:
  /// the unpaid opening balance, then pay-later sales by timestamp. Writes
  /// one payment row per settled part (saleId null for the opening balance)
  /// and returns their ids. Throws [ArgumentError] when [amount] ≤ 0 or
  /// exceeds the total due by more than 0.005 (anything within is capped).
  Future<List<int>> recordPayment({
    required int customerId,
    required double amount,
    required String method,
    String? note,
    DateTime? at,
  });

  /// Records a payment against one sale. Throws [ArgumentError] when the
  /// sale is missing or [amount] ≤ 0 / exceeds its amountDue (+0.005).
  Future<int> recordSalePayment(int saleId, double amount, String method,
      {String? note, DateTime? at});

  /// The customer's payments, newest first, with the linked sale's invoice
  /// number.
  Future<List<Payment>> getPayments(int customerId);

  /// Payments recorded against one sale, newest first.
  Future<List<Payment>> getSalePayments(int saleId);

  Future<void> deletePayment(int id);
}
