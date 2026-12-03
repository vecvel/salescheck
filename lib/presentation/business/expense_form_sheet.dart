import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/di/injection.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_toast.dart';
import '../../core/utils/currency_utils.dart';
import '../../domain/entities/expense.dart';
import '../../domain/repositories/expense_repository.dart';
import '../../l10n/gen_l10n/app_localizations.dart';
import '../common/app_date_picker.dart';
import 'stock_expense_helpers.dart';
import 'widgets/stock_expense_parts.dart';

/// Localized label of an [expenseCategories] value.
String expenseCategoryLabel(AppLocalizations? l10n, String category) =>
    switch (category) {
      'rent' => l10n?.expenseRent ?? 'Rent',
      'salary' => l10n?.expenseSalary ?? 'Salary',
      'transport' => l10n?.expenseTransport ?? 'Transport',
      'electricity' => l10n?.expenseElectricity ?? 'Electricity',
      'supplies' => l10n?.expenseSupplies ?? 'Supplies',
      _ => l10n?.expenseOther ?? 'Other',
    };

AppIconData expenseCategoryIcon(String category) => switch (category) {
  'rent' => AppIcons.home,
  'salary' => AppIcons.user,
  'transport' => AppIcons.truck,
  'electricity' => AppIcons.bolt,
  'supplies' => AppIcons.box,
  _ => AppIcons.receipt,
};

/// What the expense sheet did, and the date it concerns (so the page can
/// show that month).
class ExpenseFormResult {
  final bool deleted;
  final DateTime at;

  const ExpenseFormResult({required this.deleted, required this.at});
}

/// Add (no [expense]) or edit an expense; edit mode can also delete it.
class ExpenseFormSheet extends StatefulWidget {
  final Expense? expense;

  /// Date for a new expense.
  final DateTime? initialDate;

  const ExpenseFormSheet({super.key, this.expense, this.initialDate});

  static Future<ExpenseFormResult?> show(
    BuildContext context, {
    Expense? expense,
    DateTime? initialDate,
  }) => RecordSheetFrame.show<ExpenseFormResult>(
    context,
    (_) => ExpenseFormSheet(expense: expense, initialDate: initialDate),
  );

  @override
  State<ExpenseFormSheet> createState() => _ExpenseFormSheetState();
}

class _ExpenseFormSheetState extends State<ExpenseFormSheet> {
  final ExpenseRepository _repo = sl<ExpenseRepository>();
  late final TextEditingController _amount;
  late final TextEditingController _note;
  late String _category;
  late String _paymentType;
  late DateTime _date;
  bool _submitted = false;
  bool _busy = false;

  bool get _isEditing => widget.expense?.id != null;

  @override
  void initState() {
    super.initState();
    final e = widget.expense;
    _amount = TextEditingController(
      text: e != null ? fieldNumber(e.amount) : '',
    );
    _note = TextEditingController(text: e?.note ?? '');
    _category = e != null && expenseCategories.contains(e.category)
        ? e.category
        : (e?.category ?? expenseCategories.first);
    _paymentType = e?.paymentType ?? 'cash';
    _date = e?.timestamp ?? widget.initialDate ?? DateTime.now();
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  double? get _amountValue {
    final v = parseAmount(_amount.text);
    return v != null && v > 0 ? v : null;
  }

  Future<void> _pickDate() async {
    FocusScope.of(context).unfocus();
    final now = DateTime.now();
    final picked = await showAppDatePicker(
      context: context,
      initialDate: _date.isAfter(now) ? now : _date,
      firstDate: DateTime(2000),
      lastDate: now,
    );
    if (picked != null && mounted) {
      setState(() => _date = atTimeOf(picked, _date));
    }
  }

  void _fail(Object e) {
    if (!mounted) return;
    setState(() => _busy = false);
    final l10n = AppLocalizations.of(context);
    AppToast.showError(context, title: l10n?.error('$e') ?? 'Error: $e');
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() => _submitted = true);
    final amount = _amountValue;
    if (amount == null) return;
    final note = _note.text.trim();
    final expense = Expense(
      id: widget.expense?.id,
      category: _category,
      amount: amount,
      note: note.isEmpty ? null : note,
      paymentType: _paymentType,
      timestamp: _date,
    );
    setState(() => _busy = true);
    try {
      if (_isEditing) {
        await _repo.updateExpense(expense);
      } else {
        await _repo.addExpense(expense);
      }
      if (mounted) {
        Navigator.pop(context, ExpenseFormResult(deleted: false, at: _date));
      }
    } catch (e) {
      _fail(e);
    }
  }

  Future<void> _delete() async {
    final l10n = AppLocalizations.of(context);
    final ok = await showRecordConfirmDialog(
      context,
      title: l10n?.deleteExpenseTitle ?? 'Delete expense?',
      message:
          l10n?.deleteExpenseMessage ??
          'This expense will be removed from your records.',
      cancelLabel: l10n?.cancel ?? 'Cancel',
      confirmLabel: l10n?.delete ?? 'Delete',
    );
    final id = widget.expense?.id;
    if (!ok || !mounted || _busy || id == null) return;
    setState(() => _busy = true);
    try {
      await _repo.deleteExpense(id);
      if (mounted) {
        Navigator.pop(
          context,
          ExpenseFormResult(deleted: true, at: widget.expense!.timestamp),
        );
      }
    } catch (e) {
      _fail(e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).toString();
    final amountError = _submitted && _amountValue == null
        ? l10n?.expenseEnterAmount ?? 'Enter an amount above zero.'
        : null;
    final categories = [
      ...expenseCategories,
      // Keep an unknown stored category selectable while editing.
      if (!expenseCategories.contains(_category)) _category,
    ];

    return RecordSheetFrame(
      title: _isEditing
          ? l10n?.editExpense ?? 'Edit expense'
          : l10n?.newExpense ?? 'New expense',
      primaryKey: const Key('expense-save'),
      primaryLabel: _isEditing
          ? l10n?.update ?? 'Update'
          : l10n?.save ?? 'Save',
      onPrimary: _save,
      footer: _isEditing
          ? RecordDangerTextButton(
              key: const Key('expense-delete'),
              label: l10n?.delete ?? 'Delete',
              onTap: _delete,
            )
          : null,
      children: [
        RecordTextField(
          label: l10n?.expenseAmount ?? 'Amount',
          controller: _amount,
          fieldKey: const Key('expense-amount'),
          hint: '0',
          prefixText: CurrencyUtils.currencySymbol,
          strong: true,
          autofocus: !_isEditing,
          keyboardType: recordDecimalKeyboard,
          inputFormatters: recordDecimalFormatters,
          maxLength: 12,
          error: amountError,
          onChanged: (_) {
            if (_submitted) setState(() {});
          },
        ),
        const SizedBox(height: 16),
        RecordSectionLabel(l10n?.expenseCategory ?? 'Category'),
        RecordChoiceChips<String>(
          keyPrefix: 'expense-category',
          selected: _category,
          onSelected: (v) => setState(() => _category = v),
          choices: [
            for (final c in categories)
              RecordChoice(
                c,
                expenseCategoryLabel(l10n, c),
                icon: expenseCategoryIcon(c),
              ),
          ],
        ),
        const SizedBox(height: 16),
        RecordSectionLabel(l10n?.paymentMethod ?? 'Payment Method'),
        RecordChoiceChips<String>(
          keyPrefix: 'expense-payment',
          expand: true,
          selected: _paymentType,
          onSelected: (v) => setState(() => _paymentType = v),
          choices: [
            RecordChoice('cash', l10n?.cash ?? 'Cash'),
            RecordChoice('online', l10n?.online ?? 'Online'),
          ],
        ),
        const SizedBox(height: 16),
        RecordGroup(
          children: [
            RecordValueRow(
              rowKey: const Key('expense-date'),
              icon: AppIcons.calendar,
              label: l10n?.recordDate ?? 'Date',
              value: DateFormat('d MMM yyyy', locale).format(_date),
              onTap: _pickDate,
            ),
          ],
        ),
        const SizedBox(height: 16),
        RecordTextField(
          label: l10n?.notes ?? 'Notes',
          controller: _note,
          fieldKey: const Key('expense-note'),
          hint: l10n?.optional ?? 'Optional',
          textCapitalization: TextCapitalization.sentences,
          maxLines: 3,
          maxLength: 200,
        ),
      ],
    );
  }
}
