import 'package:flutter/material.dart';

import '../../../core/di/injection.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_toast.dart';
import '../../../core/theme/colors.dart';
import '../../../core/utils/currency_utils.dart';
import '../../../domain/entities/customer.dart';
import '../../../domain/entities/payment.dart';
import '../../../domain/repositories/payment_repository.dart';
import '../../../l10n/gen_l10n/app_localizations.dart';
import '../../sales/bloc/sales_bloc.dart';
import '../../sales/widgets/share_paylater_sheet.dart';
import '../credit/credit_allocation.dart';
import '../credit/credit_format.dart';
import '../credit/credit_sheet_parts.dart';
import '../credit/receive_payment_sheet.dart';
import '../credit/statement_action.dart';

/// Credit block of the customer detail page, between the totals card and
/// the sales list: amount due (with any unpaid opening balance), Receive
/// payment / Remind / Statement, and the payments received (each can be
/// deleted). Calls [onChanged] after recording or deleting a payment so the
/// page reloads.
class CustomerCreditSection extends StatefulWidget {
  final CustomerSummary summary;
  final VoidCallback onChanged;

  const CustomerCreditSection({
    super.key,
    required this.summary,
    required this.onChanged,
  });

  @override
  State<CustomerCreditSection> createState() => _CustomerCreditSectionState();
}

class _CustomerCreditSectionState extends State<CustomerCreditSection> {
  static const int _collapsedCount = 5;

  List<Payment> _payments = const [];
  bool _showAll = false;
  int _loadGen = 0;

  @override
  void initState() {
    super.initState();
    _loadPayments();
  }

  @override
  void didUpdateWidget(covariant CustomerCreditSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.summary != widget.summary) _loadPayments();
  }

  Future<void> _loadPayments() async {
    final gen = ++_loadGen;
    try {
      final list = await sl<PaymentRepository>().getPayments(widget.summary.id);
      if (!mounted || gen != _loadGen) return;
      setState(() => _payments = list);
    } catch (_) {
      // Keep what is shown; the page reload retries.
    }
  }

  void _changed() {
    widget.onChanged();
    _loadPayments();
    _refreshHomeSales();
  }

  /// Re-runs Home's current fetch so sales settled by a payment show their
  /// new status there.
  static void _refreshHomeSales() {
    if (!sl.isRegistered<SalesBloc>()) return;
    final bloc = sl<SalesBloc>();
    final s = bloc.state;
    if (s is! SalesLoaded) return;
    if (s.allDates) {
      bloc.add(FetchSales.all());
    } else if (s.startDate != null && s.endDate != null) {
      bloc.add(FetchSales.range(s.startDate!, s.endDate!));
    } else {
      bloc.add(FetchSales(s.date ?? DateTime.now()));
    }
  }

  Future<void> _receive() async {
    final recorded =
        await showReceivePaymentSheet(context, summary: widget.summary);
    if (recorded && mounted) _changed();
  }

  void _remind() {
    final c = widget.summary.customer;
    SharePaylaterSheet.show(
      context,
      customerName: widget.summary.displayName,
      customerPhone: '${c.countryCode}${c.phone}',
      amount: widget.summary.totalDue,
    );
  }

  Future<void> _delete(Payment p) async {
    final l10n = AppLocalizations.of(context);
    final amount = CurrencyUtils.formatFull(p.amount);
    final ok = await showCreditConfirmDialog(
      context,
      title: l10n?.deletePayment ?? 'Delete payment',
      message: l10n?.deletePaymentConfirm(amount) ??
          'Delete this payment of $amount? That amount will be due again.',
      cancelLabel: l10n?.cancel ?? 'Cancel',
      confirmLabel: l10n?.delete ?? 'Delete',
    );
    if (!ok || !mounted || p.id == null) return;
    try {
      await sl<PaymentRepository>().deletePayment(p.id!);
    } catch (e) {
      if (!mounted) return;
      AppToast.showError(context, title: l10n?.error(e.toString()) ?? 'Error: $e');
      return;
    }
    if (!mounted) return;
    AppToast.showInfo(
      context,
      title: l10n?.paymentDeleted ?? 'Payment deleted',
      description: amount,
    );
    _changed();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = AppLocalizations.of(context);
    final summary = widget.summary;
    final due = summary.totalDue;
    final hasDue = due > creditEpsilon;
    final openingDue =
        openingDueOf(summary.customer.openingBalance, _payments);

    final visible = _showAll || _payments.length <= _collapsedCount
        ? _payments
        : _payments.take(_collapsedCount).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // ── Due card ─────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Container(
            decoration: BoxDecoration(
              color: palette.card,
              borderRadius: BorderRadius.circular(16),
            ),
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: palette.statusFill(
                          hasDue ? palette.warning : palette.success,
                          palette.card,
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: AppIcon(
                        hasDue ? AppIcons.wallet : AppIcons.paid,
                        size: 21,
                        color: hasDue ? palette.warning : palette.success,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            l10n?.amountDueTitle ?? 'Amount due',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: palette.textTertiary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              hasDue
                                  ? CurrencyUtils.formatFull(due)
                                  : l10n?.paidOff ?? 'Paid Off',
                              key: const Key('credit-total-due'),
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.3,
                                color:
                                    hasDue ? palette.warning : palette.success,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                          if (openingDue > creditEpsilon) ...[
                            const SizedBox(height: 2),
                            Text(
                              l10n?.includesOpeningBalance(
                                    CurrencyUtils.formatFull(openingDue),
                                  ) ??
                                  'Includes opening balance ${CurrencyUtils.formatFull(openingDue)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: palette.textTertiary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (hasDue) ...[
                  CreditPrimaryButton(
                    key: const Key('credit-receive-payment'),
                    icon: AppIcons.plus,
                    label: l10n?.receivePayment ?? 'Receive payment',
                    onTap: _receive,
                  ),
                  const SizedBox(height: 8),
                ],
                Row(
                  children: [
                    if (hasDue) ...[
                      Expanded(
                        child: _SecondaryAction(
                          actionKey: const Key('credit-remind'),
                          icon: AppIcons.bell,
                          label: l10n?.remind ?? 'Remind',
                          onTap: _remind,
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: _SecondaryAction(
                        actionKey: const Key('credit-statement'),
                        icon: AppIcons.doc,
                        label: l10n?.statement ?? 'Statement',
                        onTap: () => openCustomerStatement(context, summary),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),

        // ── Payments ─────────────────────────────────
        if (_payments.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    l10n?.paymentsTitle ?? 'Payments',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: palette.textTertiary),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  l10n?.paymentsCount(_payments.length) ??
                      '${_payments.length} payments',
                  maxLines: 1,
                  style: TextStyle(fontSize: 13, color: palette.textTertiary),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              decoration: BoxDecoration(
                color: palette.card,
                borderRadius: BorderRadius.circular(16),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < visible.length; i++) ...[
                    if (i > 0) Container(height: 1, color: palette.separator),
                    _PaymentRow(
                      payment: visible[i],
                      onDelete: () => _delete(visible[i]),
                    ),
                  ],
                  if (_payments.length > _collapsedCount) ...[
                    Container(height: 1, color: palette.separator),
                    GestureDetector(
                      key: const Key('credit-payments-toggle'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() => _showAll = !_showAll),
                      child: Container(
                        height: 44,
                        alignment: Alignment.center,
                        child: Text(
                          _showAll
                              ? l10n?.showLess ?? 'Show less'
                              : '${l10n?.showAll ?? 'Show all'} (${_payments.length})',
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: palette.accentInk,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _SecondaryAction extends StatelessWidget {
  final AppIconData icon;
  final String label;
  final VoidCallback onTap;
  final Key? actionKey;

  const _SecondaryAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.actionKey,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      button: true,
      child: GestureDetector(
        key: actionKey,
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: palette.fieldOnCard,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AppIcon(icon, size: 18, color: palette.textPrimary),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: palette.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PaymentRow extends StatelessWidget {
  final Payment payment;
  final VoidCallback onDelete;

  const _PaymentRow({required this.payment, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = AppLocalizations.of(context);
    final ref = payment.saleId == null
        ? l10n?.openingBalance ?? 'Opening balance'
        : payment.saleInvoiceNumber;
    final subtitle = [
      creditDate(context, 'd MMM yyyy', payment.timestamp),
      paymentMethodLabel(l10n, payment.method),
      if (ref != null && ref.trim().isNotEmpty) ref.trim(),
    ].join(' · ');
    final note = payment.note?.trim();

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 11, 8, 11),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: palette.statusFill(palette.success, palette.card),
              borderRadius: BorderRadius.circular(10),
            ),
            child: AppIcon(AppIcons.paid, size: 20, color: palette.success),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  CurrencyUtils.formatFull(payment.amount),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: palette.textPrimary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: palette.textTertiary),
                ),
                if (note != null && note.isNotEmpty) ...[
                  const SizedBox(height: 1),
                  Text(
                    note,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: palette.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Semantics(
            button: true,
            label: l10n?.deletePayment ?? 'Delete payment',
            excludeSemantics: true,
            child: GestureDetector(
              key: Key('credit-payment-delete-${payment.id}'),
              behavior: HitTestBehavior.opaque,
              onTap: onDelete,
              child: SizedBox(
                width: 40,
                height: 40,
                child: AppIcon(
                  AppIcons.trash,
                  size: 19,
                  color: palette.textTertiary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
