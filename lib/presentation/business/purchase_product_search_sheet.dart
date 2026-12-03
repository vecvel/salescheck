import 'package:flutter/material.dart';

import '../../core/theme/app_icons.dart';
import '../../core/theme/colors.dart';
import '../../core/utils/currency_utils.dart';
import '../../domain/entities/product_entity.dart';
import '../../l10n/gen_l10n/app_localizations.dart';
import 'widgets/stock_expense_parts.dart';

/// What the purchase item search returned: a catalogue [product], or a new
/// item typed by name (not linked to a product).
class PurchasePick {
  final ProductEntity? product;
  final String name;

  const PurchasePick.product(ProductEntity this.product) : name = '';
  const PurchasePick.custom(this.name) : product = null;
}

/// Products whose name or barcode contains [query] (case-insensitive),
/// in [products] order.
List<ProductEntity> filterPurchaseProducts(
  List<ProductEntity> products,
  String query,
) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return products;
  return [
    for (final p in products)
      if (p.name.toLowerCase().contains(q) ||
          (p.barcode?.toLowerCase().contains(q) ?? false))
        p,
  ];
}

/// Lightweight product search for the purchase form. Tap a product to add
/// it; with no exact match, the typed name can be added as a new item.
class PurchaseProductSearchSheet extends StatefulWidget {
  final List<ProductEntity> products;

  const PurchaseProductSearchSheet({super.key, required this.products});

  static Future<PurchasePick?> show(
    BuildContext context,
    List<ProductEntity> products,
  ) => RecordSheetFrame.show<PurchasePick>(
    context,
    (_) => PurchaseProductSearchSheet(products: products),
  );

  @override
  State<PurchaseProductSearchSheet> createState() =>
      _PurchaseProductSearchSheetState();
}

class _PurchaseProductSearchSheetState
    extends State<PurchaseProductSearchSheet> {
  static const int _maxShown = 60;
  final TextEditingController _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = AppLocalizations.of(context);
    final query = _search.text.trim();
    final matches = filterPurchaseProducts(widget.products, query);
    final exact = matches.any(
      (p) => p.name.trim().toLowerCase() == query.toLowerCase(),
    );

    final rows = <Widget>[
      if (query.isNotEmpty && !exact)
        _PickRow(
          key: const Key('purchase-pick-custom'),
          icon: AppIcons.plus,
          title: l10n?.purchaseAddNamed(query) ?? 'Add "$query" as a new item',
          accent: true,
          onTap: () => Navigator.pop(context, PurchasePick.custom(query)),
        ),
      for (final p in matches.take(_maxShown))
        _PickRow(
          key: Key('purchase-pick-${p.id}'),
          icon: p.tracksStock ? AppIcons.box : AppIcons.tag,
          title: p.name,
          subtitle: [
            '${l10n?.unitCost ?? 'Unit cost'} ${CurrencyUtils.formatFull(p.costPrice)}',
            if (p.tracksStock)
              '${l10n?.inStock ?? 'In stock'} ${formatRecordQty(p.stockQty)}'
                  '${p.unit != null ? ' ${p.unit}' : ''}',
          ].join(' · '),
          onTap: () => Navigator.pop(context, PurchasePick.product(p)),
        ),
    ];

    return RecordSheetFrame(
      title: l10n?.purchaseAddItem ?? 'Add item',
      children: [
        RecordTextField(
          controller: _search,
          fieldKey: const Key('purchase-pick-search'),
          hint: l10n?.searchProducts ?? 'Search products...',
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        if (rows.isNotEmpty)
          RecordGroup(children: rows)
        else
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: AppIcon(
                AppIcons.search,
                size: 28,
                color: palette.textTertiary,
              ),
            ),
          ),
      ],
    );
  }
}

class _PickRow extends StatelessWidget {
  final AppIconData icon;
  final String title;
  final String? subtitle;
  final bool accent;
  final VoidCallback onTap;

  const _PickRow({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.accent = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final fg = accent ? palette.accentInk : palette.textPrimary;
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              AppIcon(
                icon,
                size: 20,
                color: accent ? palette.accentInk : palette.textSecondary,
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
                        color: fg,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: palette.textTertiary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
