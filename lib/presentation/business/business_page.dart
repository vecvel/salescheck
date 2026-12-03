import '../../core/layout/adaptive.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_icons.dart';
import '../../core/theme/colors.dart';
import '../../l10n/gen_l10n/app_localizations.dart';
import 'expenses_page.dart';
import 'purchases_page.dart';
import 'shop_profile_page.dart';
import 'widgets/business_scaffold.dart';

/// Opens the Business page from Settings: full screen, over the tablet
/// side rail too, like Premium. Its pages open on top of it.
Future<void> openBusiness(BuildContext context) =>
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(builder: (_) => const BusinessPage()),
    );

/// Hub for the shop's business records: shop profile (Feature C),
/// purchases and expenses (Feature D).
class BusinessPage extends StatelessWidget {
  const BusinessPage({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = AppLocalizations.of(context);
    final tiles = [
      _BusinessTile(
        icon: AppIcons.store,
        title: l10n?.shopProfile ?? 'Shop profile',
        subtitle: l10n?.shopProfileSubtitle ??
            'Address, GSTIN, UPI and invoice numbers',
        onTap: () => openShopProfile(context),
      ),
      _BusinessTile(
        icon: AppIcons.cart,
        title: l10n?.purchases ?? 'Purchases',
        subtitle: l10n?.purchasesSubtitle ?? 'Stock bought from suppliers',
        onTap: () => openPurchases(context),
      ),
      _BusinessTile(
        icon: AppIcons.wallet,
        title: l10n?.expenses ?? 'Expenses',
        subtitle: l10n?.expensesSubtitle ?? 'Rent, salary and other costs',
        onTap: () => openExpenses(context),
      ),
    ];
    return BusinessScaffold(
      title: l10n?.business ?? 'Business',
      body: ReadableGutter(
        builder: (context, gutter) => ListView(
          padding: EdgeInsets.fromLTRB(
              gutter, 4, gutter, 24 + MediaQuery.of(context).padding.bottom),
          children: [
            Container(
              decoration: BoxDecoration(
                color: palette.card,
                borderRadius: BorderRadius.circular(16),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (var i = 0; i < tiles.length; i++) ...[
                    if (i > 0) Container(height: 1, color: palette.separator),
                    tiles[i],
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BusinessTile extends StatelessWidget {
  final AppIconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _BusinessTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: palette.fieldOnCard,
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: AppIcon(icon, size: 18, color: palette.textSecondary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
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
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, color: palette.textTertiary),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 2),
              AppIcon(AppIcons.chevronRight, size: 20, color: palette.textTertiary),
            ],
          ),
        ),
      ),
    );
  }
}
