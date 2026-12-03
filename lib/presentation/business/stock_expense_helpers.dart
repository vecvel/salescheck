import '../../domain/entities/expense.dart';
import '../../domain/entities/purchase.dart';

// Pure helpers behind the Purchases and Expenses pages (no Flutter), kept
// here so they can be unit tested.

/// Parses a quantity or amount typed into a field: "" or "." → null.
double? parseAmount(String text) {
  final t = text.trim().replaceAll(',', '');
  if (t.isEmpty || t == '.') return null;
  return double.tryParse(t);
}

/// One line of the purchase entry form, as typed.
class PurchaseLineDraft {
  final int? productId;
  final String name;
  final String quantityText;
  final String unitCostText;

  const PurchaseLineDraft({
    this.productId,
    required this.name,
    required this.quantityText,
    required this.unitCostText,
  });

  double get quantity => parseAmount(quantityText) ?? 0;
  double get unitCost => parseAmount(unitCostText) ?? 0;
  double get lineTotal => quantity * unitCost;

  /// A line is saved only with a name and a quantity above zero.
  bool get isValid => name.trim().isNotEmpty && quantity > 0;

  PurchaseItem toItem() => PurchaseItem(
    productId: productId,
    name: name.trim(),
    quantity: quantity,
    unitCost: unitCost,
  );
}

/// Totals shown at the bottom of the purchase form.
class PurchaseEntryTotals {
  final int lineCount;
  final double quantity;
  final double total;

  const PurchaseEntryTotals({
    required this.lineCount,
    required this.quantity,
    required this.total,
  });

  /// Sums the valid lines only, so a half-typed line does not count.
  factory PurchaseEntryTotals.of(Iterable<PurchaseLineDraft> lines) {
    var count = 0;
    var qty = 0.0;
    var total = 0.0;
    for (final l in lines) {
      if (!l.isValid) continue;
      count++;
      qty += l.quantity;
      total += l.lineTotal;
    }
    return PurchaseEntryTotals(lineCount: count, quantity: qty, total: total);
  }
}

/// Items to store for [lines]; invalid lines are dropped.
List<PurchaseItem> purchaseItemsFrom(Iterable<PurchaseLineDraft> lines) => [
  for (final l in lines)
    if (l.isValid) l.toItem(),
];

/// [date]'s day with [time]'s clock time, so records picked for another day
/// still sort sensibly within that day.
DateTime atTimeOf(DateTime date, DateTime time) => DateTime(
  date.year,
  date.month,
  date.day,
  time.hour,
  time.minute,
  time.second,
);

/// First day of [d]'s month.
DateTime monthStart(DateTime d) => DateTime(d.year, d.month);

/// Last day of [d]'s month (date only; repository ranges are day-inclusive).
DateTime monthEnd(DateTime d) => DateTime(d.year, d.month + 1, 0);

/// First day of the month [delta] months from [d].
DateTime addMonths(DateTime d, int delta) => DateTime(d.year, d.month + delta);

/// Expenses of one day, for the grouped list.
class ExpenseDayGroup {
  final DateTime day;
  final List<Expense> expenses;

  const ExpenseDayGroup(this.day, this.expenses);

  double get total => expenses.fold(0.0, (s, e) => s + e.amount);
}

/// Groups [expenses] by calendar day, newest day first; within a day the
/// newest expense comes first.
List<ExpenseDayGroup> groupExpensesByDay(Iterable<Expense> expenses) {
  final byDay = <DateTime, List<Expense>>{};
  for (final e in expenses) {
    final day = DateTime(e.timestamp.year, e.timestamp.month, e.timestamp.day);
    byDay.putIfAbsent(day, () => []).add(e);
  }
  final days = byDay.keys.toList()..sort((a, b) => b.compareTo(a));
  return [
    for (final day in days)
      ExpenseDayGroup(
        day,
        byDay[day]!..sort((a, b) => b.timestamp.compareTo(a.timestamp)),
      ),
  ];
}

double expensesTotal(Iterable<Expense> expenses) =>
    expenses.fold(0.0, (s, e) => s + e.amount);
