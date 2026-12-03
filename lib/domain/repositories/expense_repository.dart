import '../entities/expense.dart';

abstract class ExpenseRepository {
  /// Returns the new id.
  Future<int> addExpense(Expense expense);
  Future<void> updateExpense(Expense expense);
  Future<void> deleteExpense(int id);

  /// Newest first. Days inclusive: [from] = start of that day, [to] = end.
  Future<List<Expense>> getExpenses({DateTime? from, DateTime? to});

  Future<double> totalExpenses({DateTime? from, DateTime? to});
}
