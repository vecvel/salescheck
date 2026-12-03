import 'dart:math' as math;
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_icons.dart';
import '../../../core/theme/colors.dart';
import '../../../core/utils/currency_utils.dart';
import '../../../core/utils/invoice_pdf.dart';
import '../../../domain/entities/sale_entity.dart';
import '../../../l10n/gen_l10n/app_localizations.dart';
import '../../customers/credit/credit_format.dart';
import '../../customers/credit/receive_payment_sheet.dart';
import '../pages/add_edit_sale_page.dart';
import 'share_paylater_sheet.dart';

/// Summary label of a sale: the stored label for one line, or a localised
/// "{first} +{n} more" for multi-line sales.
String saleLabel(BuildContext context, SaleEntity sale) {
  if (sale.items.length < 2) return sale.productName;
  return SaleEntity.labelFor(
    sale.items,
    moreLabel: AppLocalizations.of(context)?.moreItems,
  );
}

/// Quantity for display: whole numbers without decimals, otherwise up to 2.
String _formatQty(double qty) => NumberFormat('#,##0.##', 'en_US').format(qty);

/// Percent for display: "10%", "12.5%".
String _formatPercent(double value) =>
    '${NumberFormat('0.##', 'en_US').format(value)}%';

/// The read-only view of a sale (Home and the customer page open it on tap),
/// with Edit, reminder, invoice and payment actions. [onChanged] runs after
/// anything that may have changed the sale.
void showSaleDetailSheet(
  BuildContext context,
  SaleEntity sale, {
  required VoidCallback onChanged,
}) {
  showModalBottomSheet(
    useRootNavigator: true,
    context: context,
    isScrollControlled: true,
    backgroundColor: context.palette.card,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      // Full-width sheet; on tablets the content sits in a readable column.
      final side = math.max(16.0, (MediaQuery.sizeOf(ctx).width - 720) / 2);
      return DraggableScrollableSheet(
        initialChildSize: 0.66,
        minChildSize: 0.4,
        maxChildSize: 0.92,
        expand: false,
        builder: (_, scrollController) => ListView(
          controller: scrollController,
          padding: EdgeInsets.fromLTRB(side, 10, side, 32),
          children: [
            Center(
              child: Container(
                width: 36,
                height: 5,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: context.palette.fieldOnPage,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            ..._saleDetailChildren(
              context,
              sale,
              onChanged: onChanged,
              close: () => Navigator.pop(ctx),
            ),
          ],
        ),
      );
    },
  );
}

/// The same details as [showSaleDetailSheet], shown in a pane beside the
/// sales list on tablets. The pane stays open while an action runs.
class SaleDetailPanel extends StatelessWidget {
  final SaleEntity sale;
  final VoidCallback onChanged;

  const SaleDetailPanel({
    super.key,
    required this.sale,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 40),
      children: _saleDetailChildren(
        context,
        sale,
        onChanged: onChanged,
        close: () {},
      ),
    );
  }
}

/// Body of the sale view. [close] dismisses the view before an action that
/// opens another screen or sheet.
List<Widget> _saleDetailChildren(
  BuildContext context,
  SaleEntity sale, {
  required VoidCallback onChanged,
  required VoidCallback close,
}) {
  final l10n = AppLocalizations.of(context);
  final isProfit = sale.profit >= 0;
  final isPayLater = sale.status == 'pay later';
  final lines = sale.effectiveItems;
  // Product lines or several lines get an Items list and a subtotal; a
  // single hand-typed line keeps the simple cost / selling breakdown.
  final showItems = !sale.isSimple;

  return [
      Text(
        saleLabel(context, sale),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.4,
          color: context.palette.textPrimary,
        ),
      ),
      if (sale.invoiceNumber != null) ...[
        const SizedBox(height: 2),
        Text(
          sale.invoiceNumber!,
          key: const Key('sale-sheet-invoice-number'),
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: context.palette.textTertiary,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
      const SizedBox(height: 8),
      Row(
        children: [
          _StatusChip(
            // "₹750 due" once a pay-later sale is partly paid.
            label: saleStatusLabel(l10n, sale),
            icon: isPayLater
                ? AppIcons.later
                : AppIcons.paid,
            color: isPayLater ? context.palette.warning : context.palette.success,
          ),
          const SizedBox(width: 6),
          _StatusChip(
            label: sale.paymentType == 'cash'
                ? l10n?.cash ?? 'Cash'
                : l10n?.online ?? 'Online',
            color: context.palette.textSecondary,
            neutral: true,
          ),
        ],
      ),
      const SizedBox(height: 16),
      Row(
        children: [
          Expanded(
            child: _SheetButton(
              key: const Key('sale-sheet-edit'),
              icon: AppIcons.edit,
              label: l10n?.editSale ?? 'Edit Sale',
              color: context.palette.textPrimary,
              onTap: () {
                close();
                // Full screen, over the tablet side rail too.
                Navigator.of(context, rootNavigator: true).push(
                  MaterialPageRoute(
                    builder: (context) => AddEditSalePage(sale: sale),
                  ),
                ).then((_) {
                  if (!context.mounted) return;
                  onChanged();
                });
              },
            ),
          ),
          if (sale.id != null) ...[
            const SizedBox(width: 10),
            Expanded(
              child: _SheetButton(
                key: const Key('sale-sheet-invoice'),
                icon: AppIcons.doc,
                label: l10n?.shareInvoice ?? 'Share invoice',
                color: context.palette.textPrimary,
                onTap: () => shareInvoice(context, sale),
              ),
            ),
          ],
        ],
      ),
      if (sale.hasDue) ...[
        const SizedBox(height: 10),
        Row(
          children: [
            if (sale.id != null) ...[
              Expanded(
                child: _SheetButton(
                  key: const Key('sale-sheet-receive'),
                  icon: AppIcons.wallet,
                  label: l10n?.receivePayment ?? 'Receive payment',
                  color: context.palette.accentInk,
                  onTap: () async {
                    close();
                    final recorded = await showReceiveSalePaymentSheet(
                      context,
                      sale: sale,
                    );
                    if (recorded && context.mounted) onChanged();
                  },
                ),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: _SheetButton(
                key: const Key('sale-sheet-remind'),
                icon: AppIcons.bell,
                label: l10n?.sendReminder ?? 'Send Reminder',
                color: context.palette.warning,
                onTap: () {
                  close();
                  SharePaylaterSheet.show(
                    context,
                    customerName:
                        sale.customerName ?? l10n?.customer ?? 'Customer',
                    customerPhone: sale.customerPhone ?? '',
                    amount: sale.amountDue,
                    productName: saleLabel(context, sale),
                  );
                },
              ),
            ),
          ],
        ),
      ],
      const SizedBox(height: 20),
      if (sale.images != null && sale.images!.isNotEmpty) ...[
        SizedBox(
          height: 100,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: sale.images!.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (_, i) => ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.file(
                File(sale.images![i]),
                width: 100,
                height: 100,
                fit: BoxFit.cover,
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
      ],
      if (showItems)
        _DetailSection(
          title: l10n?.items ?? 'Items',
          children: [
            for (final line in lines) _ItemDetailRow(item: line),
          ],
        ),
      _DetailSection(
        title: l10n?.pricing ?? 'Pricing',
        children: [
          if (showItems) ...[
            _DetailRow(
              label: l10n?.subtotal ?? 'Subtotal',
              value: CurrencyUtils.formatFull(sale.sellingPrice),
            ),
            if (sale.discount > 0)
              _DetailRow(
                label: l10n?.saleDiscount ?? 'Sale discount (%)',
                value: _formatPercent(sale.discount),
              ),
          ] else ...[
            _DetailRow(
              label: l10n?.costPrice ?? 'Cost Price',
              value: CurrencyUtils.formatFull(sale.buyingPrice),
            ),
            _DetailRow(
              label: l10n?.sellingPrice ?? 'Selling Price',
              value: CurrencyUtils.formatFull(sale.sellingPrice),
            ),
            if (sale.discount > 0)
              _DetailRow(
                label: l10n?.discount ?? 'Discount',
                value: '${sale.discount.toStringAsFixed(1)}%',
              ),
          ],
          _DetailRow(
            label: l10n?.finalPrice ?? 'Final Price',
            value: CurrencyUtils.formatFull(sale.discountedPrice),
            valueStyle: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 15,
              color: context.palette.textPrimary,
            ),
          ),
          _DetailRow(
            label: isProfit
                ? l10n?.profit ?? 'Profit'
                : l10n?.loss ?? 'Loss',
            value: CurrencyUtils.signed(sale.profit),
            valueStyle: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 15,
              color: isProfit ? context.palette.success : context.palette.danger,
            ),
          ),
          // Credit sales: what has come in and what is still owed.
          if (isPayLater || sale.amountPaid > 0) ...[
            if (sale.amountPaid > 0)
              _DetailRow(
                label: l10n?.paidSoFar ?? 'Paid so far',
                value: CurrencyUtils.formatFull(sale.amountPaid),
              ),
            if (sale.hasDue)
              _DetailRow(
                label: l10n?.remainingDue ?? 'Remaining due',
                value: CurrencyUtils.formatFull(sale.amountDue),
                valueStyle: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                  color: context.palette.warning,
                ),
              ),
          ],
        ],
      ),
      if (sale.customerName != null || sale.customerPhone != null)
        _DetailSection(
          title: l10n?.customer ?? 'Customer',
          children: [
            if (sale.customerName != null)
              _DetailRow(
                label: l10n?.customerName ?? 'Name',
                value: sale.customerName!,
              ),
            if (sale.customerPhone != null)
              _DetailRow(
                label: l10n?.phoneNumber ?? 'Phone',
                value: '${sale.countryCode ?? ''} ${sale.customerPhone!}'
                    .trim(),
              ),
          ],
        ),
      if (sale.notes != null && sale.notes!.isNotEmpty)
        _DetailSection(
          title: l10n?.notes ?? 'Notes',
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 12,
              ),
              child: Text(
                sale.notes!,
                style: TextStyle(
                  color: context.palette.textSecondary,
                  fontSize: 14,
                  height: 1.5,
                ),
              ),
            ),
          ],
        ),
      const SizedBox(height: 4),
      Text(
        l10n?.recordedOn(_formatDateTime(sale.timestamp)) ??
            'Recorded on ${_formatDateTime(sale.timestamp)}',
        style: TextStyle(
          fontSize: 12,
          color: context.palette.textTertiary,
        ),
        textAlign: TextAlign.center,
      ),
  ];
}

String _formatDateTime(DateTime dt) {
  final months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final hour = dt.hour > 12 ? dt.hour - 12 : (dt.hour == 0 ? 12 : dt.hour);
  final minute = dt.minute.toString().padLeft(2, '0');
  final period = dt.hour >= 12 ? 'PM' : 'AM';
  return '${months[dt.month - 1]} ${dt.day}, ${dt.year} · $hour:$minute $period';
}

class _StatusChip extends StatelessWidget {
  final String label;
  final Color color;
  final AppIconData? icon;
  final bool neutral;

  const _StatusChip({
    required this.label,
    required this.color,
    this.icon,
    this.neutral = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: neutral
            ? context.palette.fieldOnCard
            : Color.alphaBlend(color.withValues(alpha: 0.12), context.palette.card),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            AppIcon(icon!, size: 14, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _SheetButton extends StatelessWidget {
  final AppIconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _SheetButton({
    super.key,
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: context.palette.fieldOnCard,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AppIcon(icon, size: 18, color: color),
            const SizedBox(width: 6),
            // Shrinks a little rather than cutting off a long label (two
            // buttons share the narrow detail panel on tablets).
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: color,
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

class _DetailSection extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const _DetailSection({required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (int i = 0; i < children.length; i++) {
      if (i > 0) {
        rows.add(Container(
          height: 1,
          color: context.palette.separator,
        ));
      }
      rows.add(children[i]);
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 6),
            child: Text(
              title,
              style: TextStyle(
                fontSize: 13,
                color: context.palette.textTertiary,
              ),
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: context.palette.fieldOnCard,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(children: rows),
          ),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;
  final TextStyle? valueStyle;

  const _DetailRow({
    required this.label,
    required this.value,
    this.valueStyle,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Row(
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 14, color: context.palette.textSecondary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: valueStyle ??
                  TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: context.palette.textPrimary,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One line in the sale detail sheet's Items list: name, "qty × price"
/// (plus the line discount when there is one) and the line total.
class _ItemDetailRow extends StatelessWidget {
  final SaleItemEntity item;

  const _ItemDetailRow({required this.item});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    var detail =
        '${_formatQty(item.quantity)} × ${CurrencyUtils.formatFull(item.unitPrice)}';
    if (item.discountPercent > 0) {
      detail += ' · −${_formatPercent(item.discountPercent)}';
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: p.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  detail,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: p.textTertiary,
                    fontFeatures: const [FontFeature.tabularFigures()],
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
                CurrencyUtils.formatFull(item.lineTotal),
                maxLines: 1,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: p.textPrimary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
