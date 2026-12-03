import '../../core/layout/adaptive.dart';
import '../common/add_button.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/di/injection.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_toast.dart';
import '../../core/theme/colors.dart';
import '../../core/utils/currency_utils.dart';
import '../../domain/entities/purchase.dart';
import '../../domain/repositories/purchase_repository.dart';
import '../../l10n/gen_l10n/app_localizations.dart';
import '../common/empty_state_graphic.dart';
import 'purchase_detail_sheet.dart';
import 'purchase_form_sheet.dart';
import 'widgets/business_scaffold.dart';

/// Opens the Purchases page (from the Business page).
Future<void> openPurchases(BuildContext context) => Navigator.push(
  context,
  MaterialPageRoute(builder: (_) => const PurchasesPage()),
);

/// Stock bought from suppliers, newest first. "+" records a purchase (stock
/// goes up); tapping one opens its details, where it can be deleted (stock
/// goes back down).
class PurchasesPage extends StatefulWidget {
  const PurchasesPage({super.key});

  @override
  State<PurchasesPage> createState() => _PurchasesPageState();
}

class _PurchasesPageState extends State<PurchasesPage> {
  final PurchaseRepository _repo = sl<PurchaseRepository>();
  List<Purchase>? _purchases;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await _repo.getPurchases();
      if (mounted) setState(() => _purchases = list);
    } catch (e) {
      if (!mounted) return;
      setState(() => _purchases ??= const []);
      _showError(e);
    }
  }

  void _showError(Object e) {
    final l10n = AppLocalizations.of(context);
    AppToast.showError(
      context,
      title: l10n?.error(e.toString()) ?? 'Error: $e',
    );
  }

  Future<void> _add() async {
    final saved = await PurchaseFormSheet.show(context);
    if (!mounted || saved != true) return;
    final l10n = AppLocalizations.of(context);
    AppToast.showSuccess(
      context,
      title: l10n?.purchaseSaved ?? 'Purchase saved',
    );
    await _load();
  }

  Future<void> _open(Purchase purchase) async {
    final deleted = await PurchaseDetailSheet.show(context, purchase);
    if (!mounted || deleted != true) return;
    final l10n = AppLocalizations.of(context);
    AppToast.showInfo(context, title: l10n?.deleted ?? 'Deleted');
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return BusinessScaffold(
      title: l10n?.purchases ?? 'Purchases',
      body: Stack(
        children: [
          Positioned.fill(child: _buildBody(context, bottomInset)),
          AddButtonSlot(
            child: AddButton(
              key: const Key('purchases-add'),
              label: l10n?.newPurchase ?? 'New purchase',
              onTap: _add,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context, double bottomInset) {
    final purchases = _purchases;
    if (purchases == null) return const SizedBox.shrink();
    if (purchases.isEmpty) {
      return SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(32, 48, 32, 100 + bottomInset),
        child: const Center(child: EmptyStateGraphic(size: 120)),
      );
    }
    final palette = context.palette;
    return ReadableGutter(
      builder: (context, gutter) => ListView.builder(
        padding: EdgeInsets.fromLTRB(gutter, 4, gutter, 100 + bottomInset),
        itemCount: purchases.length,
        itemBuilder: (context, index) {
          final p = purchases[index];
          final isFirst = index == 0;
          final isLast = index == purchases.length - 1;
          return Container(
            decoration: BoxDecoration(
              color: palette.card,
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(isFirst ? 16 : 0),
                bottom: Radius.circular(isLast ? 16 : 0),
              ),
            ),
            child: Column(
              children: [
                if (!isFirst) Container(height: 1, color: palette.separator),
                _PurchaseRow(
                  key: ValueKey('purchase-row-${p.id}'),
                  purchase: p,
                  onTap: () => _open(p),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _PurchaseRow extends StatelessWidget {
  final Purchase purchase;
  final VoidCallback onTap;

  const _PurchaseRow({super.key, required this.purchase, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).toString();
    final supplier = purchase.supplierName?.trim() ?? '';
    final bill = purchase.billNumber?.trim() ?? '';
    final count = purchase.items.length;
    final details = [
      DateFormat('d MMM yyyy', locale).format(purchase.timestamp),
      if (bill.isNotEmpty) l10n?.purchaseBillNo(bill) ?? 'Bill $bill',
      if (count > 0) l10n?.itemsCount(count) ?? '$count items',
    ].join(' · ');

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
                AppIcons.cart,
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
                    supplier.isNotEmpty
                        ? supplier
                        : l10n?.purchaseNoSupplier ?? 'No supplier',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: supplier.isNotEmpty
                          ? palette.textPrimary
                          : palette.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    details,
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
                  CurrencyUtils.formatFull(purchase.total),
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
