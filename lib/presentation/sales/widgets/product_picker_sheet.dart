import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/di/injection.dart';
import '../../../core/layout/adaptive.dart';
import '../../../core/network/preference_service.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_toast.dart';
import '../../../core/theme/colors.dart';
import '../../../core/utils/currency_utils.dart';
import '../../../domain/entities/product_entity.dart';
import '../../../domain/entities/sale_entity.dart';
import '../../../domain/entities/stock_settings.dart';
import '../../../domain/repositories/product_repository.dart';
import '../../../l10n/gen_l10n/app_localizations.dart';
import '../../common/barcode_lookup.dart';
import '../../common/barcode_scanner.dart';
import '../../common/empty_state_graphic.dart';
import 'sale_item_sheet.dart' show formatQty;
import '../../common/bottom_dock.dart';

/// Opens the full-height product picker. Tapping a product adds one unit
/// (tapping again adds another); the docked button returns the picked lines,
/// pre-filled from each product. Returns null when dismissed.
///
/// [inSale] is the quantity per product id already on the sale's lines and
/// [previouslyTaken] what the sale being edited took before; both feed the
/// block-rule limit so the picker never offers more than can be sold.
Future<List<SaleItemEntity>?> showProductPickerSheet(
  BuildContext context, {
  Map<int, double> inSale = const {},
  Map<int, double> previouslyTaken = const {},
}) {
  return showModalBottomSheet<List<SaleItemEntity>>(
    useRootNavigator: true,
    context: context,
    isScrollControlled: true,
    backgroundColor: context.palette.card,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _ProductPickerSheet(
      inSale: inSale,
      previouslyTaken: previouslyTaken,
    ),
  );
}

enum _PickerFilter { all, stock, nonStock, service }

class _ProductPickerSheet extends StatefulWidget {
  final Map<int, double> inSale;
  final Map<int, double> previouslyTaken;

  const _ProductPickerSheet({
    required this.inSale,
    required this.previouslyTaken,
  });

  @override
  State<_ProductPickerSheet> createState() => _ProductPickerSheetState();
}

class _ProductPickerSheetState extends State<_ProductPickerSheet> {
  final TextEditingController _search = TextEditingController();
  late final StockSettings _settings;
  StreamSubscription<List<ProductEntity>>? _sub;
  List<ProductEntity>? _products;
  _PickerFilter _filter = _PickerFilter.all;

  /// Picked quantity per product id, in the order they were first tapped.
  final Map<int, double> _picked = {};

  @override
  void initState() {
    super.initState();
    _settings = sl<PreferenceService>().getStockSettings();
    _sub = sl<ProductRepository>().watchProducts().listen(
      (list) {
        if (!mounted) return;
        setState(() {
          _products = list;
          _picked.removeWhere((id, _) => !list.any((p) => p.id == id));
        });
      },
      onError: (_) {
        if (mounted) setState(() => _products = const []);
      },
    );
  }

  @override
  void dispose() {
    _sub?.cancel();
    _search.dispose();
    super.dispose();
  }

  bool _matches(ProductEntity p, _PickerFilter f) => switch (f) {
        _PickerFilter.all => true,
        _PickerFilter.stock => p.type == ProductType.stock,
        _PickerFilter.nonStock => p.type == ProductType.nonStock,
        _PickerFilter.service => p.type == ProductType.service,
      };

  /// Units of [p] this sale can still take under the block rule
  /// (infinity when the product does not block).
  double _room(ProductEntity p) {
    final sellable = p.sellableQty(_settings);
    if (sellable.isInfinite) return double.infinity;
    final id = p.id;
    if (id == null) return sellable;
    return sellable + (widget.previouslyTaken[id] ?? 0) - (widget.inSale[id] ?? 0);
  }

  bool _disabled(ProductEntity p) => _room(p) <= stockEpsilon;

  void _add(ProductEntity p) {
    final id = p.id;
    if (id == null || _disabled(p)) return;
    final current = _picked[id] ?? 0;
    final left = _room(p) - current;
    if (left <= stockEpsilon) return;
    final step = left < 1 ? left : 1.0;
    setState(() => _picked[id] = current + step);
  }

  void _removeOne(ProductEntity p) {
    final id = p.id;
    if (id == null) return;
    final current = _picked[id] ?? 0;
    setState(() {
      if (current <= 1 + stockEpsilon) {
        _picked.remove(id);
      } else {
        _picked[id] = current - 1;
      }
    });
  }

  /// Scans a barcode and picks the matching product (one more unit), the
  /// same as tapping its row.
  Future<void> _scan() async {
    final raw = await scanBarcode(context);
    if (!mounted) return;
    final products = _products ?? const <ProductEntity>[];
    final result = await lookupScannedBarcode(
      raw,
      (code) async => productWithBarcode(products, code),
    );
    if (!mounted || result == null) return;
    final l10n = AppLocalizations.of(context);
    switch (result) {
      case BarcodeMatch(:final product):
        final id = product.id;
        final before = id == null ? 0.0 : (_picked[id] ?? 0);
        _add(product);
        final after = id == null ? 0.0 : (_picked[id] ?? 0);
        if (after > before) {
          AppToast.showSuccess(
            context,
            title: l10n?.barcodeAdded(product.name) ?? '${product.name} added',
            duration: const Duration(seconds: 2),
          );
        } else {
          AppToast.showError(
            context,
            title: l10n?.outOfStock ?? 'Out of stock',
            description: product.name,
          );
        }
      case BarcodeMiss(:final code):
        AppToast.showInfo(
          context,
          title: l10n?.barcodeNotFound ?? 'No product with this barcode',
          description: code,
        );
    }
  }

  void _confirm() {
    final byId = {for (final p in _products ?? const <ProductEntity>[]) p.id: p};
    final result = <SaleItemEntity>[];
    _picked.forEach((id, qty) {
      final p = byId[id];
      if (p != null && qty > 0) {
        result.add(SaleItemEntity.fromProduct(p, quantity: qty));
      }
    });
    Navigator.pop(context, result);
  }

  /// Tablets: search field and docked button keep a phone-like width.
  static Widget _capped(bool tablet, Alignment alignment, Widget child) {
    if (!tablet) return child;
    return Align(
      alignment: alignment,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: child,
      ),
    );
  }

  /// Tablets: products as cards, [columns] per row; cards in a row share the
  /// tallest one's height.
  Widget _buildGrid(List<ProductEntity> visible, int columns) {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      itemCount: (visible.length / columns).ceil(),
      itemBuilder: (context, row) {
        final start = row * columns;
        return Padding(
          padding: EdgeInsets.only(top: row == 0 ? 0 : 10),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = start; i < start + columns; i++) ...[
                  if (i > start) const SizedBox(width: 10),
                  Expanded(
                    child: i < visible.length
                        ? _ProductRow(
                            product: visible[i],
                            settings: _settings,
                            disabled: _disabled(visible[i]),
                            picked: _picked[visible[i].id] ?? 0,
                            onTap: () => _add(visible[i]),
                            onRemoveOne: () => _removeOne(visible[i]),
                            card: true,
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = AppLocalizations.of(context);
    final media = MediaQuery.of(context);
    final products = _products;
    final query = _search.text.trim().toLowerCase();

    final searched = products == null
        ? const <ProductEntity>[]
        : (query.isEmpty
            ? products
            : products.where((p) => p.name.toLowerCase().contains(query)).toList());
    final visible = searched.where((p) => _matches(p, _filter)).toList();
    int countFor(_PickerFilter f) => searched.where((p) => _matches(p, f)).length;

    final pickedCount = _picked.length;
    final isEmptyCatalogue = products != null && products.isEmpty;
    final tablet = Adaptive.isTablet(context);

    // Toggles: tapping the active chip again shows every product.
    final filters = [
      (_PickerFilter.stock, l10n?.typeStock ?? 'Track stock'),
      (_PickerFilter.nonStock, l10n?.typeNonStock ?? 'No stock'),
      (_PickerFilter.service, l10n?.services ?? 'Services'),
    ];

    Widget body;
    if (products == null) {
      body = Center(
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2.4, color: palette.accentInk),
        ),
      );
    } else if (isEmptyCatalogue) {
      body = Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const EmptyStateGraphic(),
              const SizedBox(height: 14),
              Text(
                l10n?.noProductsYet ?? 'No products yet',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: palette.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                l10n?.addProductsInTab ?? 'Add products in the Products tab',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: palette.textTertiary),
              ),
            ],
          ),
        ),
      );
    } else if (visible.isEmpty) {
      body = const Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(24),
          child: EmptyStateGraphic(),
        ),
      );
    } else if (tablet) {
      body = LayoutBuilder(
        builder: (context, constraints) => _buildGrid(
          visible,
          Adaptive.columnsFor(constraints.maxWidth - 32, minTileWidth: 260),
        ),
      );
    } else {
      body = ListView.separated(
        padding: const EdgeInsets.only(bottom: 12),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        itemCount: visible.length,
        separatorBuilder: (_, _) => Container(height: 1, color: palette.separator),
        itemBuilder: (context, index) {
          final p = visible[index];
          return _ProductRow(
            product: p,
            settings: _settings,
            disabled: _disabled(p),
            picked: _picked[p.id] ?? 0,
            onTap: () => _add(p),
            onRemoveOne: () => _removeOne(p),
          );
        },
      );
    }

    return DockScope(child: Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: SizedBox(
        height: media.size.height * 0.92 - media.viewInsets.bottom,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 5,
                margin: const EdgeInsets.only(top: 10, bottom: 10),
                decoration: BoxDecoration(
                  color: palette.fieldOnPage,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n?.addFromProducts ?? 'Add from products',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.4,
                        color: palette.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: palette.fieldOnCard,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: AppIcon(AppIcons.close, size: 20, color: palette.textPrimary),
                    ),
                  ),
                ],
              ),
            ),
            if (!isEmptyCatalogue && products != null) ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: _SearchField(
                    controller: _search,
                    hint: l10n?.searchProducts ?? 'Search products...',
                    onChanged: (_) => setState(() {}),
                    onClear: () => setState(() => _search.clear()),
                    onScan: _scan,
                    scanLabel: l10n?.scanBarcode ?? 'Scan barcode',
                  ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 36,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: filters.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, i) {
                    final (f, label) = filters[i];
                    return _FilterChip(
                      label: label,
                      count: countFor(f),
                      selected: _filter == f,
                      onTap: () => setState(() =>
                          _filter = _filter == f ? _PickerFilter.all : f),
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
              Container(height: 1, color: palette.separator),
            ],
            Expanded(child: DockScrollArea(child: body)),
            if (!isEmptyCatalogue && products != null)
              BottomDock(
                sheet: true,
                child: _capped(
                  tablet,
                  Alignment.center,
                  _DockedButton(
                    label: pickedCount == 0
                        ? (l10n?.selectProducts ?? 'Select products')
                        : (l10n?.addItems(pickedCount) ?? 'Add $pickedCount items'),
                    enabled: pickedCount > 0,
                    onTap: _confirm,
                  ),
                ),
              ),
          ],
        ),
      ),
    ));
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  Private widgets
// ─────────────────────────────────────────────────────────────────────────────

class _ProductRow extends StatelessWidget {
  final ProductEntity product;
  final StockSettings settings;
  final bool disabled;
  final double picked;
  final VoidCallback onTap;
  final VoidCallback onRemoveOne;

  /// Drawn as a bordered card (tablet grid) instead of a list row.
  final bool card;

  const _ProductRow({
    required this.product,
    required this.settings,
    required this.disabled,
    required this.picked,
    required this.onTap,
    required this.onRemoveOne,
    this.card = false,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = AppLocalizations.of(context);
    final p = product;
    final status = p.status(settings);

    final AppIconData icon = switch (p.type) {
      ProductType.stock => AppIcons.box,
      ProductType.nonStock => AppIcons.tag,
      ProductType.service => AppIcons.service,
    };

    // Under the block rule, show what can be sold (stock less the reserve),
    // so the count matches where the stepper stops.
    final sellable = p.sellableQty(settings);
    final shownQty = formatQty(
        sellable.isFinite ? (sellable < 0 ? 0 : sellable) : p.stockQty);

    String stockText;
    Color stockColor = palette.textTertiary;
    if (disabled) {
      stockText = l10n?.outOfStock ?? 'Out of stock';
      stockColor = palette.danger;
    } else {
      switch (status) {
        case StockStatus.untracked:
          stockText = p.type == ProductType.service
              ? (l10n?.typeService ?? 'Service')
              : (l10n?.notTracked ?? 'Not tracked');
        case StockStatus.ok:
          stockText = (l10n?.stockLeft(shownQty, p.unit ?? '') ??
                  '$shownQty ${p.unit ?? ''} in stock')
              .replaceAll(RegExp(r'\s+'), ' ')
              .trim();
        case StockStatus.low:
          stockText = l10n?.onlyLeft(shownQty) ?? 'Only $shownQty left';
          stockColor = palette.warning;
        case StockStatus.out:
          stockText = l10n?.outOfStock ?? 'Out of stock';
          stockColor = palette.danger;
        case StockStatus.negative:
          stockText = l10n?.belowZero ?? 'Below zero';
          stockColor = palette.danger;
      }
    }

    final tileColor = switch (status) {
      _ when disabled => palette.statusFill(palette.danger, palette.card),
      StockStatus.low => palette.statusFill(palette.warning, palette.card),
      StockStatus.out || StockStatus.negative =>
        palette.statusFill(palette.danger, palette.card),
      _ => palette.fieldOnCard,
    };
    final tileIconColor = switch (status) {
      _ when disabled => palette.danger,
      StockStatus.low => palette.warning,
      StockStatus.out || StockStatus.negative => palette.danger,
      _ => palette.textSecondary,
    };

    final isPicked = picked > 0;
    final content = Opacity(
      opacity: disabled ? 0.5 : 1,
      child: Container(
        constraints: const BoxConstraints(minHeight: 64),
        padding: card
            ? const EdgeInsets.fromLTRB(14, 10, 12, 10)
            : const EdgeInsets.fromLTRB(16, 10, 16, 10),
        decoration: card
            ? BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isPicked ? palette.accentInk : palette.separator,
                ),
              )
            : null,
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: tileColor,
                borderRadius: BorderRadius.circular(10),
              ),
              child: AppIcon(icon, size: 19, color: tileIconColor),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    p.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: isPicked ? palette.accentInk : palette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: CurrencyUtils.formatFull(p.sellingPrice),
                          style: TextStyle(
                            color: palette.textSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        TextSpan(
                          text: '  ·  ',
                          style: TextStyle(color: palette.textTertiary),
                        ),
                        TextSpan(
                          text: stockText,
                          style: TextStyle(
                            color: stockColor,
                            fontWeight: stockColor == palette.textTertiary
                                ? FontWeight.w400
                                : FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            if (isPicked) ...[
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onRemoveOne,
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: palette.fieldOnCard,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: AppIcon(AppIcons.minus, size: 18, color: palette.textPrimary),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                constraints: const BoxConstraints(minWidth: 36),
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: palette.accentDeep,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  formatQty(picked),
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: palette.onAccent,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ] else if (!disabled)
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: palette.tint(palette.card),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: AppIcon(AppIcons.plus, size: 18, color: palette.accentInk),
              ),
          ],
        ),
      ),
    );

    if (disabled) return content;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: content,
    );
  }
}

class _SearchField extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;
  final VoidCallback onScan;
  final String scanLabel;

  const _SearchField({
    required this.controller,
    required this.hint,
    required this.onChanged,
    required this.onClear,
    required this.onScan,
    required this.scanLabel,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      height: 44,
      decoration: BoxDecoration(
        color: palette.fieldOnCard,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const SizedBox(width: 12),
          AppIcon(AppIcons.search, size: 19, color: palette.textTertiary),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              cursorColor: palette.accentInk,
              textAlignVertical: TextAlignVertical.center,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w500,
                color: palette.textPrimary,
              ),
              decoration: InputDecoration(
                hintText: hint,
                hintMaxLines: 1,
                hintStyle: TextStyle(fontSize: 15, color: palette.textTertiary),
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                errorBorder: InputBorder.none,
                focusedErrorBorder: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
              ),
            ),
          ),
          if (controller.text.isNotEmpty)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onClear,
              child: SizedBox(
                width: 44,
                height: 44,
                child: AppIcon(AppIcons.clearCircle, size: 19, color: palette.textTertiary),
              ),
            ),
          Semantics(
            button: true,
            label: scanLabel,
            excludeSemantics: true,
            child: GestureDetector(
              key: const Key('picker-barcode-scan'),
              behavior: HitTestBehavior.opaque,
              onTap: onScan,
              child: SizedBox(
                width: 44,
                height: 44,
                child: AppIcon(AppIcons.scan, size: 20, color: palette.textSecondary),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChip({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final fg = selected ? palette.accentInk : palette.textSecondary;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 36,
        padding: const EdgeInsets.only(left: 12, right: 6),
        decoration: BoxDecoration(
          color: selected ? palette.tint(palette.card) : palette.fieldOnCard,
          borderRadius: BorderRadius.circular(11),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              maxLines: 1,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
            const SizedBox(width: 6),
            Container(
              constraints: const BoxConstraints(minWidth: 22),
              height: 22,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected
                    ? palette.accentInk.withValues(alpha: 0.14)
                    : palette.textPrimary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(7),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: fg,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DockedButton extends StatelessWidget {
  final String label;
  final bool enabled;
  final VoidCallback onTap;

  const _DockedButton({
    required this.label,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final fg = enabled ? palette.onAccent : palette.textTertiary;
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: Container(
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: enabled ? palette.accentDeep : palette.fieldOnCard,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AppIcon(AppIcons.plus, size: 19, color: fg),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
