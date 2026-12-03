import '../../core/layout/adaptive.dart';
import '../common/add_button.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/di/injection.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_toast.dart';
import '../../core/theme/colors.dart';
import '../../core/utils/currency_utils.dart';
import '../../domain/entities/expense.dart';
import '../../domain/repositories/expense_repository.dart';
import '../../l10n/gen_l10n/app_localizations.dart';
import '../common/empty_state_graphic.dart';
import 'expense_form_sheet.dart';
import 'stock_expense_helpers.dart';
import 'widgets/business_scaffold.dart';

/// Opens the Expenses page (from the Business page).
Future<void> openExpenses(BuildContext context) => Navigator.push(
  context,
  MaterialPageRoute(builder: (_) => const ExpensesPage()),
);

/// A month of shop expenses (‹ Month Year › with the month's total), grouped
/// by day. "+" adds one; tapping one edits or deletes it.
class ExpensesPage extends StatefulWidget {
  const ExpensesPage({super.key});

  @override
  State<ExpensesPage> createState() => _ExpensesPageState();
}

class _ExpensesPageState extends State<ExpensesPage> {
  final ExpenseRepository _repo = sl<ExpenseRepository>();
  DateTime _month = monthStart(DateTime.now());
  List<Expense>? _expenses;

  /// Only the latest load may update the list (months can change quickly).
  int _loadId = 0;

  bool get _isCurrentMonth => _month == monthStart(DateTime.now());

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final id = ++_loadId;
    try {
      final list = await _repo.getExpenses(from: _month, to: monthEnd(_month));
      if (mounted && id == _loadId) setState(() => _expenses = list);
    } catch (e) {
      if (!mounted || id != _loadId) return;
      setState(() => _expenses = const []);
      final l10n = AppLocalizations.of(context);
      AppToast.showError(context, title: l10n?.error('$e') ?? 'Error: $e');
    }
  }

  void _shiftMonth(int delta) {
    final next = addMonths(_month, delta);
    if (next.isAfter(monthStart(DateTime.now()))) return;
    setState(() => _month = next);
    _load();
  }

  Future<void> _openForm({Expense? expense}) async {
    final now = DateTime.now();
    final result = await ExpenseFormSheet.show(
      context,
      expense: expense,
      // A new expense defaults to today, or to the last day of an earlier
      // month being viewed.
      initialDate: _isCurrentMonth ? now : atTimeOf(monthEnd(_month), now),
    );
    if (!mounted || result == null) return;
    final l10n = AppLocalizations.of(context);
    if (result.deleted) {
      AppToast.showInfo(context, title: l10n?.deleted ?? 'Deleted');
    } else {
      AppToast.showSuccess(
        context,
        title: expense == null
            ? l10n?.saved ?? 'Saved'
            : l10n?.updated ?? 'Updated',
      );
    }
    final month = monthStart(result.at);
    if (month != _month) setState(() => _month = month);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return BusinessScaffold(
      title: l10n?.expenses ?? 'Expenses',
      body: Stack(
        children: [
          Positioned.fill(
            // On tablets the header and list share a centred readable column.
            child: ReadableGutter(
              builder: (context, gutter) => Column(
                children: [
                  _MonthHeader(
                    gutter: gutter,
                    month: _month,
                    total: expensesTotal(_expenses ?? const []),
                    canGoNext: !_isCurrentMonth,
                    onPrevious: () => _shiftMonth(-1),
                    onNext: () => _shiftMonth(1),
                  ),
                  Expanded(child: _buildList(context, bottomInset, gutter)),
                ],
              ),
            ),
          ),
          AddButtonSlot(
            child: AddButton(
              key: const Key('expenses-add'),
              label: l10n?.newExpense ?? 'New expense',
              onTap: () => _openForm(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildList(BuildContext context, double bottomInset, double gutter) {
    final expenses = _expenses;
    if (expenses == null) return const SizedBox.shrink();
    if (expenses.isEmpty) {
      return SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(32, 36, 32, 100 + bottomInset),
        child: const Center(child: EmptyStateGraphic(size: 120)),
      );
    }
    final palette = context.palette;
    final locale = Localizations.localeOf(context).toString();
    final groups = groupExpensesByDay(expenses);
    return ListView(
      padding: EdgeInsets.fromLTRB(gutter, 4, gutter, 100 + bottomInset),
      children: [
        for (final group in groups) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 12, 4, 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    DateFormat('EEE, d MMM', locale).format(group.day),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: palette.textTertiary),
                  ),
                ),
                Text(
                  CurrencyUtils.formatFull(group.total),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: palette.textSecondary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: palette.card,
              borderRadius: BorderRadius.circular(16),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < group.expenses.length; i++) ...[
                  if (i > 0) Container(height: 1, color: palette.separator),
                  _ExpenseRow(
                    key: ValueKey('expense-row-${group.expenses[i].id}'),
                    expense: group.expenses[i],
                    onTap: () => _openForm(expense: group.expenses[i]),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _MonthHeader extends StatelessWidget {
  final double gutter;
  final DateTime month;
  final double total;
  final bool canGoNext;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  const _MonthHeader({
    required this.gutter,
    required this.month,
    required this.total,
    required this.canGoNext,
    required this.onPrevious,
    required this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).toString();
    return Container(
      margin: EdgeInsets.fromLTRB(gutter, 0, gutter, 4),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          _ArrowButton(
            key: const Key('expenses-prev-month'),
            icon: AppIcons.back,
            label: l10n?.previousMonth ?? 'Previous month',
            onTap: onPrevious,
          ),
          Expanded(
            child: Column(
              children: [
                Text(
                  DateFormat('MMMM yyyy', locale).format(month),
                  key: const Key('expenses-month-label'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: palette.textSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    CurrencyUtils.formatFull(total),
                    key: const Key('expenses-month-total'),
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.4,
                      color: palette.textPrimary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          ),
          _ArrowButton(
            key: const Key('expenses-next-month'),
            icon: AppIcons.chevronRight,
            label: l10n?.nextMonth ?? 'Next month',
            onTap: canGoNext ? onNext : null,
          ),
        ],
      ),
    );
  }
}

class _ArrowButton extends StatelessWidget {
  final AppIconData icon;
  final String label;
  final VoidCallback? onTap;

  const _ArrowButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final enabled = onTap != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: palette.fieldOnCard,
            borderRadius: BorderRadius.circular(12),
          ),
          child: AppIcon(
            icon,
            size: 22,
            color: enabled
                ? palette.textPrimary
                : palette.textTertiary.withValues(alpha: 0.5),
          ),
        ),
      ),
    );
  }
}

class _ExpenseRow extends StatelessWidget {
  final Expense expense;
  final VoidCallback onTap;

  const _ExpenseRow({super.key, required this.expense, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = AppLocalizations.of(context);
    final note = expense.note?.trim() ?? '';
    final payment = expense.paymentType == 'online'
        ? l10n?.online ?? 'Online'
        : l10n?.cash ?? 'Cash';
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: palette.fieldOnCard,
                borderRadius: BorderRadius.circular(10),
              ),
              child: AppIcon(
                expenseCategoryIcon(expense.category),
                size: 19,
                color: palette.textSecondary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    expenseCategoryLabel(l10n, expense.category),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: palette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    note.isNotEmpty ? '$payment · $note' : payment,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: palette.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 130),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  CurrencyUtils.formatFull(expense.amount),
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
