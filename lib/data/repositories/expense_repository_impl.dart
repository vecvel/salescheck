import 'package:drift/drift.dart';

import '../../domain/entities/expense.dart';
import '../../domain/repositories/expense_repository.dart';
import '../datasources/local/app_database.dart';
import 'ledger.dart';

class ExpenseRepositoryImpl implements ExpenseRepository {
  final AppDatabase db;

  ExpenseRepositoryImpl(this.db);

  ExpensesCompanion _companion(Expense e) => ExpensesCompanion(
        category: Value(e.category),
        amount: Value(e.amount),
        note: Value(blankToNull(e.note)),
        paymentType: Value(e.paymentType),
        timestamp: Value(e.timestamp.millisecondsSinceEpoch),
      );

  Expense _fromRow(ExpenseRow r) => Expense(
        id: r.id,
        category: r.category,
        amount: r.amount,
        note: r.note,
        paymentType: r.paymentType,
        timestamp: DateTime.fromMillisecondsSinceEpoch(r.timestamp),
      );

  @override
  Future<int> addExpense(Expense expense) =>
      db.into(db.expenses).insert(_companion(expense));

  @override
  Future<void> updateExpense(Expense expense) async {
    final id = expense.id;
    if (id == null) return;
    await (db.update(db.expenses)..where((t) => t.id.equals(id)))
        .write(_companion(expense));
  }

  @override
  Future<void> deleteExpense(int id) =>
      (db.delete(db.expenses)..where((t) => t.id.equals(id))).go();

  void _range(SimpleSelectStatement<$ExpensesTable, ExpenseRow> q,
      DateTime? from, DateTime? to) {
    if (from != null) q.where((t) => t.timestamp.isBiggerOrEqualValue(dayStartMs(from)));
    if (to != null) q.where((t) => t.timestamp.isSmallerOrEqualValue(dayEndMs(to)));
  }

  @override
  Future<List<Expense>> getExpenses({DateTime? from, DateTime? to}) async {
    final q = db.select(db.expenses)
      ..orderBy([(t) => OrderingTerm.desc(t.timestamp), (t) => OrderingTerm.desc(t.id)]);
    _range(q, from, to);
    return (await q.get()).map(_fromRow).toList();
  }

  @override
  Future<double> totalExpenses({DateTime? from, DateTime? to}) async {
    final q = db.select(db.expenses);
    _range(q, from, to);
    return (await q.get()).fold<double>(0, (s, r) => s + r.amount);
  }
}
