import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/di/injection.dart';
import '../../core/theme/app_toast.dart';
import '../../core/theme/colors.dart';
import '../../core/utils/currency_utils.dart';
import '../../domain/entities/purchase.dart';
import '../../domain/repositories/purchase_repository.dart';
import '../../l10n/gen_l10n/app_localizations.dart';
import 'widgets/stock_expense_parts.dart';

/// A purchase's details, with delete (stock added by it is taken back out).
/// Pops `true` once it is deleted.
class PurchaseDetailSheet extends StatefulWidget {
  final Purchase purchase;

  const PurchaseDetailSheet({super.key, required this.purchase});

  static Future<bool?> show(BuildContext context, Purchase purchase) =>
      RecordSheetFrame.show<bool>(
        context,
        (_) => PurchaseDetailSheet(purchase: purchase),
      );

  @override
  State<PurchaseDetailSheet> createState() => _PurchaseDetailSheetState();
}

class _PurchaseDetailSheetState extends State<PurchaseDetailSheet> {
  bool _deleting = false;

  Future<void> _delete() async {
    final l10n = AppLocalizations.of(context);
    final ok = await showRecordConfirmDialog(
      context,
      title: l10n?.deletePurchaseTitle ?? 'Delete purchase?',
      message:
          l10n?.deletePurchaseMessage ??
          'Stock added by this purchase will be taken back out.',
      cancelLabel: l10n?.cancel ?? 'Cancel',
      confirmLabel: l10n?.delete ?? 'Delete',
    );
    if (!ok || !mounted || _deleting) return;
    final id = widget.purchase.id;
    if (id == null) return;
    setState(() => _deleting = true);
    try {
      await sl<PurchaseRepository>().deletePurchase(id);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _deleting = false);
      AppToast.showError(context, title: l10n?.error('$e') ?? 'Error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).toString();
    final p = widget.purchase;
    String? clean(String? s) => s == null || s.trim().isEmpty ? null : s.trim();
    final supplier = clean(p.supplierName);
    final phone = clean(p.supplierPhone);
    final bill = clean(p.billNumber);
    final notes = clean(p.notes);
    final payment = switch (p.paymentType) {
      'online' => l10n?.online ?? 'Online',
      'cash' => l10n?.cash ?? 'Cash',
      final other => other,
    };

    return RecordSheetFrame(
      title: supplier ?? l10n?.purchaseDetails ?? 'Purchase details',
      footer: RecordDangerTextButton(
        key: const Key('purchase-delete'),
        label: l10n?.delete ?? 'Delete',
        onTap: _delete,
      ),
      children: [
        RecordGroup(
          children: [
            _InfoRow(
              label: l10n?.recordDate ?? 'Date',
              value: DateFormat(
                'd MMM yyyy, h:mm a',
                locale,
              ).format(p.timestamp),
            ),
            if (bill != null)
              _InfoRow(
                label: l10n?.purchaseBillNumber ?? 'Bill number',
                value: bill,
              ),
            if (phone != null)
              _InfoRow(
                label: l10n?.purchaseSupplierPhone ?? 'Supplier phone',
                value: phone,
              ),
            _InfoRow(
              label: l10n?.paymentMethod ?? 'Payment Method',
              value: payment,
            ),
          ],
        ),
        if (p.items.isNotEmpty) ...[
          const SizedBox(height: 16),
          RecordSectionLabel(
            l10n?.items ?? 'Items',
            trailing:
                l10n?.itemsCount(p.items.length) ?? '${p.items.length} items',
          ),
          RecordGroup(
            children: [
              for (final item in p.items)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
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
                                fontSize: 15,
                                fontWeight: FontWeight.w500,
                                color: palette.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${formatRecordQty(item.quantity)} × '
                              '${CurrencyUtils.formatFull(item.unitCost)}',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: palette.textTertiary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        CurrencyUtils.formatFull(item.lineTotal),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: palette.textPrimary,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: palette.fieldOnCard,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  l10n?.total ?? 'Total',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: palette.textSecondary,
                  ),
                ),
              ),
              Text(
                CurrencyUtils.formatFull(p.total),
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: palette.textPrimary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
        if (notes != null) ...[
          const SizedBox(height: 16),
          RecordSectionLabel(l10n?.notes ?? 'Notes'),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: palette.fieldOnCard,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              notes,
              style: TextStyle(fontSize: 14, color: palette.textPrimary),
            ),
          ),
        ],
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;

  const _InfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 14, color: palette.textSecondary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: palette.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
