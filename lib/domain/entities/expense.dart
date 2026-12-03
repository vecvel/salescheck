import 'package:equatable/equatable.dart';

/// Stored values of [Expense.category]. Show them through l10n.
const List<String> expenseCategories = [
  'rent',
  'salary',
  'transport',
  'electricity',
  'supplies',
  'other',
];

/// A shop expense (table `expenses`).
class Expense extends Equatable {
  final int? id;

  /// One of [expenseCategories].
  final String category;
  final double amount;
  final String? note;

  /// `cash` | `online`.
  final String paymentType;
  final DateTime timestamp;

  const Expense({
    this.id,
    required this.category,
    required this.amount,
    this.note,
    this.paymentType = 'cash',
    required this.timestamp,
  });

  Expense copyWith({
    int? id,
    String? category,
    double? amount,
    String? note,
    String? paymentType,
    DateTime? timestamp,
  }) =>
      Expense(
        id: id ?? this.id,
        category: category ?? this.category,
        amount: amount ?? this.amount,
        note: note ?? this.note,
        paymentType: paymentType ?? this.paymentType,
        timestamp: timestamp ?? this.timestamp,
      );

  @override
  List<Object?> get props => [id, category, amount, note, paymentType, timestamp];
}
