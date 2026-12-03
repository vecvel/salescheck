import 'package:equatable/equatable.dart';

/// Payment methods stored in `payments.method` (same values as a sale's
/// `paymentType`).
abstract final class PaymentMethod {
  static const cash = 'cash';
  static const online = 'online';
}

/// Money received from a customer (table `payments`). [saleId] is set when
/// the payment settles that sale, `null` when it settles the opening balance.
class Payment extends Equatable {
  final int? id;
  final int? customerId;
  final int? saleId;
  final double amount;

  /// [PaymentMethod.cash] or [PaymentMethod.online].
  final String method;
  final String? note;
  final DateTime timestamp;

  /// Invoice number of the linked sale (read-only, filled by
  /// `PaymentRepository.getPayments`).
  final String? saleInvoiceNumber;

  const Payment({
    this.id,
    this.customerId,
    this.saleId,
    required this.amount,
    required this.method,
    this.note,
    required this.timestamp,
    this.saleInvoiceNumber,
  });

  @override
  List<Object?> get props =>
      [id, customerId, saleId, amount, method, note, timestamp, saleInvoiceNumber];
}

/// Payment wanted together with a new pay-later sale ("paid now"), see
/// `SalesRepository.addSale`.
class InitialPayment {
  final double amount;
  final String method;
  final String? note;

  const InitialPayment({required this.amount, this.method = PaymentMethod.cash, this.note});
}

enum StatementEntryKind { opening, sale, payment }

/// One line of a customer statement (ledger). [balance] is the running
/// balance after this line (debit − credit so far; positive = customer owes).
class StatementEntry extends Equatable {
  final DateTime date;
  final StatementEntryKind kind;

  /// Invoice number for a sale (or a payment linked to a sale), the note of a
  /// payment otherwise; `null` for the opening line.
  final String? reference;
  final double debit;
  final double credit;
  final double balance;

  /// Sale or payment id behind this line (`null` for opening).
  final int? sourceId;

  const StatementEntry({
    required this.date,
    required this.kind,
    this.reference,
    this.debit = 0,
    this.credit = 0,
    required this.balance,
    this.sourceId,
  });

  @override
  List<Object?> get props => [date, kind, reference, debit, credit, balance, sourceId];
}
