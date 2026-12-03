import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import '../../../core/utils/currency_utils.dart';
import '../../../domain/entities/payment.dart';
import '../../../domain/entities/sale_entity.dart';
import '../../../l10n/gen_l10n/app_localizations.dart';
import 'credit_allocation.dart';

/// Formats [date] with [pattern] in the app locale (English if the locale
/// has no date symbols).
String creditDate(BuildContext context, String pattern, DateTime date) {
  final locale = Localizations.localeOf(context).toString();
  try {
    return DateFormat(pattern, locale).format(date);
  } catch (_) {
    return DateFormat(pattern, 'en').format(date);
  }
}

/// "Cash" / "Online".
String paymentMethodLabel(AppLocalizations? l10n, String method) =>
    method == PaymentMethod.online
        ? l10n?.online ?? 'Online'
        : l10n?.cash ?? 'Cash';

/// What a due item is called: its invoice number, "Opening balance", or
/// "Sale of 5 Mar" for a sale without one.
String dueItemLabel(BuildContext context, DueItem item) {
  final l10n = AppLocalizations.of(context);
  if (item.isOpening) return l10n?.openingBalance ?? 'Opening balance';
  final inv = item.invoiceNumber?.trim();
  if (inv != null && inv.isNotEmpty) return inv;
  final date = item.date == null ? '' : creditDate(context, 'd MMM', item.date!);
  return l10n?.saleOfDate(date) ?? 'Sale of $date';
}

/// One line saying where a payment goes, e.g. "Clears Opening balance,
/// INV-0003 · ₹200 towards INV-0007". Empty when [parts] is empty.
String allocationSummary(BuildContext context, List<AllocationPart> parts) {
  final l10n = AppLocalizations.of(context);
  final cleared = [
    for (final p in parts)
      if (p.clears) dueItemLabel(context, p.item),
  ];
  final partial = parts.where((p) => !p.clears).toList();
  final pieces = <String>[
    if (cleared.isNotEmpty)
      l10n?.allocationClears(cleared.join(', ')) ??
          'Clears ${cleared.join(', ')}',
    for (final p in partial)
      l10n?.allocationPartial(
            CurrencyUtils.formatFull(p.amount),
            dueItemLabel(context, p.item),
          ) ??
          '${CurrencyUtils.formatFull(p.amount)} towards ${dueItemLabel(context, p.item)}',
  ];
  return pieces.join(' · ');
}

/// The status word of a sale row: "Paid", "Pay Later", or "₹750 due" once a
/// pay-later sale has been partly paid.
String saleStatusLabel(AppLocalizations? l10n, SaleEntity sale) {
  if (isPartlyPaid(sale)) {
    final amount = CurrencyUtils.formatFull(sale.amountDue);
    return l10n?.amountDueShort(amount) ?? '$amount due';
  }
  return sale.status == SaleStatus.paid
      ? l10n?.paid ?? 'Paid'
      : l10n?.payLater ?? 'Pay Later';
}
