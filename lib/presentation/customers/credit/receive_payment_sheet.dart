import 'package:flutter/material.dart';

import '../../../core/di/injection.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_toast.dart';
import '../../../core/utils/currency_utils.dart';
import '../../../domain/entities/customer.dart';
import '../../../domain/entities/payment.dart';
import '../../../domain/entities/sale_entity.dart';
import '../../../domain/repositories/customer_repository.dart';
import '../../../domain/repositories/payment_repository.dart';
import '../../../l10n/gen_l10n/app_localizations.dart';
import '../../common/app_date_picker.dart';
import 'credit_allocation.dart';
import 'credit_format.dart';
import 'credit_sheet_parts.dart';

/// Opens the "Receive payment" sheet for [summary]'s customer. Resolves to
/// true when a payment was recorded (a toast says what it cleared).
Future<bool> showReceivePaymentSheet(
  BuildContext context, {
  required CustomerSummary summary,
}) async {
  final result = await CreditSheetFrame.show<bool>(
    context,
    (_) => ReceivePaymentSheet(summary: summary),
  );
  return result ?? false;
}

/// Opens the "Receive payment" sheet for one pay-later [sale]: the payment
/// goes to that sale only (up to its amount due).
Future<bool> showReceiveSalePaymentSheet(
  BuildContext context, {
  required SaleEntity sale,
}) async {
  final result = await CreditSheetFrame.show<bool>(
    context,
    (_) => ReceivePaymentSheet(sale: sale),
  );
  return result ?? false;
}

/// Amount (prefilled with the full due, never above it), Cash / Online,
/// date and note. For a customer ([summary]) it saves through
/// [PaymentRepository.recordPayment], which settles the opening balance
/// first and then the oldest pay-later sales; for one [sale] it saves
/// through [PaymentRepository.recordSalePayment].
class ReceivePaymentSheet extends StatefulWidget {
  final CustomerSummary? summary;
  final SaleEntity? sale;

  const ReceivePaymentSheet({super.key, this.summary, this.sale})
      : assert((summary == null) != (sale == null),
            'Pass a customer summary or a sale');

  @override
  State<ReceivePaymentSheet> createState() => _ReceivePaymentSheetState();
}

class _ReceivePaymentSheetState extends State<ReceivePaymentSheet> {
  late final TextEditingController _amountController;
  final TextEditingController _noteController = TextEditingController();
  String _method = PaymentMethod.cash;
  DateTime _date = DateTime.now();
  List<DueItem> _dues = const [];
  bool _submitted = false;
  bool _saving = false;

  double get _due => widget.sale?.amountDue ?? widget.summary!.totalDue;
  double? get _amount {
    final t = _amountController.text.trim();
    if (t.isEmpty || t == '.') return null;
    return double.tryParse(t);
  }

  @override
  void initState() {
    super.initState();
    _amountController = TextEditingController(text: creditFieldAmount(_due));
    _loadDues();
  }

  Future<void> _loadDues() async {
    final summary = widget.summary;
    if (summary == null) return; // One sale: nothing to spread over.
    final id = summary.id;
    try {
      final List<SaleEntity> sales =
          await sl<CustomerRepository>().getSalesForCustomer(id);
      if (!mounted) return;
      setState(() => _dues = duesOf(totalDue: _due, sales: sales));
    } catch (_) {
      // The preview line is optional; saving still works.
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  String? _amountError(AppLocalizations? l10n) {
    final v = _amount;
    if (v == null || v <= creditEpsilon) {
      return _submitted || _amountController.text.trim().isNotEmpty
          ? l10n?.enterValidAmount ?? 'Enter an amount greater than zero.'
          : null;
    }
    if (v > _due + creditEpsilon) {
      final due = CurrencyUtils.formatFull(_due);
      return l10n?.amountMoreThanDue(due) ??
          'Cannot be more than the due amount $due.';
    }
    return null;
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showAppDatePicker(
      context: context,
      initialDate: _date.isAfter(now) ? now : _date,
      firstDate: DateTime(2000),
      lastDate: now,
    );
    if (picked == null || !mounted) return;
    final isToday = picked.year == now.year &&
        picked.month == now.month &&
        picked.day == now.day;
    setState(() {
      _date = isToday
          ? now
          : DateTime(picked.year, picked.month, picked.day, now.hour, now.minute);
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    final l10n = AppLocalizations.of(context);
    setState(() => _submitted = true);
    if (_amountError(l10n) != null) return;
    final amount = _amount!.clamp(0.0, _due).toDouble();
    final summaryText = _dues.isEmpty
        ? null
        : allocationSummary(context, allocatePayment(amount, _dues));
    _saving = true;
    try {
      final sale = widget.sale;
      if (sale != null) {
        await sl<PaymentRepository>().recordSalePayment(
          sale.id!,
          amount,
          _method,
          note: _noteController.text.trim(),
          at: _date,
        );
      } else {
        await sl<PaymentRepository>().recordPayment(
          customerId: widget.summary!.id,
          amount: amount,
          method: _method,
          note: _noteController.text.trim(),
          at: _date,
        );
      }
    } catch (e) {
      _saving = false;
      if (!mounted) return;
      AppToast.showError(
        context,
        title: l10n?.error(e.toString()) ?? 'Error: $e',
      );
      return;
    }
    if (!mounted) return;
    AppToast.showSuccess(
      context,
      title: '${l10n?.paymentRecorded ?? 'Payment received'} · '
          '${CurrencyUtils.formatFull(amount)}',
      description: summaryText == null || summaryText.isEmpty
          ? null
          : summaryText,
    );
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final error = _amountError(l10n);
    final amount = _amount;
    final preview = error == null && amount != null && _dues.isNotEmpty
        ? allocationSummary(context, allocatePayment(amount, _dues))
        : null;
    final dueText = CurrencyUtils.formatFull(_due);

    return CreditSheetFrame(
      title: l10n?.receivePayment ?? 'Receive payment',
      subtitle: l10n?.outstandingAmountLabel(dueText) ?? '$dueText outstanding',
      primaryLabel: l10n?.save ?? 'Save',
      primaryKey: const Key('receive-payment-save'),
      onPrimary: _save,
      children: [
        CreditTextField(
          fieldKey: const Key('receive-payment-amount'),
          label: l10n?.paymentAmount ?? 'Amount',
          controller: _amountController,
          hint: '0.00',
          prefixText: CurrencyUtils.currencySymbol,
          keyboardType: creditDecimalKeyboard,
          inputFormatters: creditDecimalFormatters,
          strong: true,
          error: error,
          helper: preview == null || preview.isEmpty ? null : preview,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 16),
        CreditFieldLabel(l10n?.method ?? 'Method'),
        CreditChoiceChips<String>(
          keyPrefix: 'receive-payment-method',
          options: [
            (
              PaymentMethod.cash,
              l10n?.cash ?? 'Cash',
              CurrencyUtils.currencyIcon,
            ),
            (PaymentMethod.online, l10n?.online ?? 'Online', AppIcons.globe),
          ],
          selected: _method,
          onSelected: (m) => setState(() => _method = m),
        ),
        const SizedBox(height: 16),
        CreditFieldLabel(l10n?.paymentDate ?? 'Date'),
        CreditValueRow(
          rowKey: const Key('receive-payment-date'),
          icon: AppIcons.calendar,
          value: creditDate(context, 'EEE, d MMM yyyy', _date),
          onTap: _pickDate,
        ),
        const SizedBox(height: 16),
        CreditTextField(
          fieldKey: const Key('receive-payment-note'),
          label: '${l10n?.paymentNote ?? 'Note'} · ${l10n?.optional ?? 'Optional'}',
          controller: _noteController,
          hint: l10n?.paymentNoteHint ?? 'e.g. cheque number, who paid',
          textCapitalization: TextCapitalization.sentences,
          maxLength: 120,
        ),
      ],
    );
  }
}
