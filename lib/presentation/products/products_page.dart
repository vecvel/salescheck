import '../common/page_header.dart';
import '../common/add_button.dart';
import '../common/split_pane.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/di/injection.dart';
import '../../core/layout/adaptive.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_toast.dart';
import '../../core/theme/colors.dart';
import '../../core/utils/currency_utils.dart';
import '../../domain/repositories/product_repository.dart';
import '../../l10n/gen_l10n/app_localizations.dart';
import '../common/barcode_lookup.dart';
import '../common/barcode_scanner.dart';
import '../common/bulk_data_sheet.dart';
import '../common/empty_state_graphic.dart';
import 'bloc/products_bloc.dart';
import 'widgets/product_form_sheet.dart';
import 'widgets/product_sheet_parts.dart';
import 'widgets/stock_settings_sheet.dart';

/// The Products tab: the catalogue with stock levels. All stock settings
/// live here.
class ProductsPage extends StatelessWidget {
  final ProductFilter initialFilter;

  const ProductsPage({super.key, this.initialFilter = ProductFilter.all});

  @override
  Widget build(BuildContext context) {
    return BlocProvider<ProductsBloc>(
      create: (_) {
        final bloc = sl<ProductsBloc>()..add(const ProductsLoad());
        if (initialFilter != ProductFilter.all) {
          bloc.add(ProductsSetFilter(initialFilter));
        }
        return bloc;
      },
      child: _ProductsView(initialFilter: initialFilter),
    );
  }
}

class _ProductsView extends StatefulWidget {
  final ProductFilter initialFilter;

  const _ProductsView({required this.initialFilter});

  @override
  State<_ProductsView> createState() => _ProductsViewState();
}

class _ProductsViewState extends State<_ProductsView> with SplitSelection {
  final TextEditingController _searchController = TextEditingController();
  bool _searchOpen = false;

  @override
  void didUpdateWidget(covariant _ProductsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialFilter != widget.initialFilter) {
      context.read<ProductsBloc>().add(ProductsSetFilter(widget.initialFilter));
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _toggleSearch() {
    setState(() {
      _searchOpen = !_searchOpen;
      if (!_searchOpen) _clearSearch();
    });
  }

  void _clearSearch() {
    _searchController.clear();
    context.read<ProductsBloc>().add(const ProductsSearch(''));
  }

  void _closeSearch() {
    FocusScope.of(context).unfocus();
    setState(() {
      _searchOpen = false;
      _clearSearch();
    });
  }

  /// Scans a barcode: opens the matching product like tapping its row, or
  /// offers to create one with the code filled in.
  Future<void> _scanProduct() async {
    final raw = await scanBarcode(context);
    if (!mounted) return;
    final BarcodeLookup? result;
    try {
      result = await lookupScannedBarcode(
        raw,
        sl<ProductRepository>().findByBarcode,
      );
    } catch (_) {
      return;
    }
    if (!mounted || result == null) return;
    switch (result) {
      case BarcodeMatch(:final product):
        ProductFormSheet.show(context, product: product);
      case BarcodeMiss(:final code):
        final l10n = AppLocalizations.of(context);
        AppToast.showInfo(
          context,
          title: l10n?.barcodeNotFound ?? 'No product with this barcode',
          description: code,
          duration: const Duration(seconds: 5),
          actionLabel: l10n?.addProduct ?? 'Add product',
          onAction: () {
            if (mounted) ProductFormSheet.show(context, initialBarcode: code);
          },
        );
    }
  }

  void _openStockSettings() {
    final bloc = context.read<ProductsBloc>();
    if (!bloc.state.hintSeen) bloc.add(const ProductsMarkHintSeen());
    StockSettingsSheet.show(context);
  }

  void _onMessage(BuildContext context, ProductsMessage message) {
    final l10n = AppLocalizations.of(context);
    final detail = message.detail;
    switch (message.kind) {
      case ProductsMessageKind.added:
        AppToast.showSuccess(
          context,
          title: l10n?.saved ?? 'Saved',
          description: detail,
        );
      case ProductsMessageKind.updated:
        AppToast.showSuccess(
          context,
          title: l10n?.updated ?? 'Updated',
          description: detail,
        );
      case ProductsMessageKind.deleted:
      case ProductsMessageKind.archived:
        AppToast.showInfo(
          context,
          title: l10n?.deleted ?? 'Deleted',
          description: detail,
        );
      case ProductsMessageKind.duplicateName:
        AppToast.showError(
          context,
          title: l10n?.productNameExists ??
              'A product with this name already exists.',
          description: detail,
        );
      case ProductsMessageKind.duplicateBarcode:
        AppToast.showError(
          context,
          title: l10n?.barcodeExists ??
              'Another product already uses this barcode.',
          description: detail,
        );
      case ProductsMessageKind.error:
        AppToast.showError(
          context,
          title: l10n?.error(detail ?? '') ?? 'Error: ${detail ?? ''}',
        );
    }
  }

  /// The product shown beside the list on wide screens.
  int? _selectedId;

  @override
  void clearSelection() => _selectedId = null;

  /// The product tapped, while it is still in [visible].
  ProductEntity? _shown(List<ProductEntity> visible) {
    for (final p in visible) {
      if (p.id == _selectedId) return p;
    }
    return null;
  }

  /// Opens [product]: beside the list on wide screens, else in a sheet.
  void _open(BuildContext context, ProductEntity product) {
    if (SplitPane.isSplit(context)) {
      setState(() => _selectedId = product.id);
    } else {
      ProductFormSheet.show(context, product: product);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return BlocListener<ProductsBloc, ProductsState>(
      listenWhen: (a, b) => b.message != null && a.message != b.message,
      listener: (context, state) => _onMessage(context, state.message!),
      child: Scaffold(
        backgroundColor: palette.page,
        body: SafeArea(
          bottom: false,
          child: SplitPane(
            detail: BlocBuilder<ProductsBloc, ProductsState>(
              builder: (context, state) {
                final product = _shown(state.visible);
                if (product == null) {
                  return PanePlaceholder(
                    icon: AppIcons.box,
                    text:
                        AppLocalizations.of(context)?.paneSelectProduct ??
                        'Select a product to edit it.',
                  );
                }
                // A fresh form after each save, so stock changes are not
                // counted twice.
                return ProductFormSheet(
                  key: ValueKey('product-${product.id}-${product.updatedAt}'),
                  product: product,
                  embedded: true,
                );
              },
            ),
            list: Stack(
          children: [
            Column(
                children: [
                  _buildHeader(context),
                  if (_searchOpen) _buildSearchBar(context),
                  Expanded(
                    child: BlocBuilder<ProductsBloc, ProductsState>(
                      builder: (context, state) => Stack(
                        children: [
                          Positioned.fill(child: _buildBody(context, state)),
                          if (!state.hintSeen && !_searchOpen)
                            Positioned(
                              top: 0,
                              right: 16,
                              child: _SettingsHint(
                                text: AppLocalizations.of(context)
                                        ?.stockSettingsHint ??
                                    'Set stock rules here',
                                onTap: () => context
                                    .read<ProductsBloc>()
                                    .add(const ProductsMarkHintSeen()),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            AddButtonSlot(
              aboveTabBar: true,
              child: AddButton(
                key: const Key('products-add'),
                label: AppLocalizations.of(context)?.addProduct ?? 'Add product',
                onTap: () => ProductFormSheet.show(context),
              ),
            ),
          ],
        ),
          ),
        ),
      ),
    );
  }

  // ── Header & search ───────────────────────────────────────────────────────

  Widget _buildHeader(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final title = l10n?.products ?? 'Products';

    final tiles = <Widget>[
      HeaderTile(
        key: const Key('products-search-toggle'),
        icon: AppIcons.search,
        label: l10n?.searchProducts ?? 'Search products...',
        selected: _searchOpen,
        onTap: _toggleSearch,
      ),
      if (barcodeScanningSupported)
        HeaderTile(
          key: const Key('products-barcode-scan'),
          icon: AppIcons.scan,
          label: l10n?.scanBarcode ?? 'Scan barcode',
          onTap: _scanProduct,
        ),
      bulkDataTile(context, BulkKind.products),
      HeaderTile(
        key: const Key('products-stock-settings'),
        icon: AppIcons.sliders,
        label: l10n?.stockSettings ?? 'Stock settings',
        onTap: _openStockSettings,
      ),
    ];

    return TabHeader(title: title, actions: tiles);
  }

  Widget _buildSearchBar(BuildContext context) {
    final palette = context.palette;
    final l10n = AppLocalizations.of(context);
    final field = Container(
      height: 44,
      decoration: BoxDecoration(
        color: palette.fieldOnPage,
        borderRadius: BorderRadius.circular(12),
      ),
      child: TextField(
        key: const Key('products-search-field'),
        controller: _searchController,
        autofocus: _searchController.text.isEmpty,
        textAlignVertical: TextAlignVertical.center,
        cursorColor: palette.accentInk,
        onChanged: (v) => context.read<ProductsBloc>().add(ProductsSearch(v)),
        style: TextStyle(
          fontWeight: FontWeight.w500,
          color: palette.textPrimary,
          fontSize: 15,
        ),
        decoration: InputDecoration(
          hintText: l10n?.searchProducts ?? 'Search products...',
          hintStyle: TextStyle(
            color: palette.textTertiary,
            fontWeight: FontWeight.w400,
            fontSize: 15,
          ),
          prefixIcon: AppIcon(
            AppIcons.search,
            size: 20,
            color: palette.textTertiary,
          ),
          filled: false,
          border: InputBorder.none,
          focusedBorder: InputBorder.none,
          enabledBorder: InputBorder.none,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(
            vertical: 12,
            horizontal: 12,
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Row(
        children: [
          Expanded(child: field),
          const SizedBox(width: 8),
          Semantics(
            button: true,
            label: l10n?.cancel ?? 'Cancel',
            child: GestureDetector(
              onTap: _closeSearch,
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: palette.fieldOnPage,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: AppIcon(
                  AppIcons.close,
                  size: 21,
                  color: palette.textPrimary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Body ──────────────────────────────────────────────────────────────────

  Widget _buildBody(BuildContext context, ProductsState state) {
    // Room for the add button, and the tab bar on phones.
    final bottomPadding = Adaptive.isTablet(context) ? 100.0 : 180.0;

    if (state.products.isEmpty) {
      if (state.status == ProductsStatus.initial ||
          state.status == ProductsStatus.loading) {
        return const SizedBox.shrink();
      }
      return SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(32, 48, 32, bottomPadding),
        child: const Center(child: EmptyStateGraphic(size: 120)),
      );
    }

    final visible = state.visible;
    if (!Adaptive.isTablet(context)) {
      return _buildList(context, state, visible, bottomPadding, 1);
    }
    return LayoutBuilder(
      builder: (context, constraints) => _buildList(
        context,
        state,
        visible,
        bottomPadding,
        Adaptive.columnsFor(constraints.maxWidth - 32, minTileWidth: 300),
      ),
    );
  }

  Widget _buildList(
    BuildContext context,
    ProductsState state,
    List<ProductEntity> visible,
    double bottomPadding,
    int columns,
  ) {
    return CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverToBoxAdapter(child: _buildSummaryCard(context, state)),
        SliverToBoxAdapter(child: _buildFilterChips(context, state)),
        if (visible.isEmpty)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(32, 36, 32, bottomPadding),
            sliver: const SliverToBoxAdapter(
              child: Center(child: EmptyStateGraphic(size: 120)),
            ),
          )
        else if (columns > 1)
          _buildGrid(context, state, visible, bottomPadding, columns)
        else
          SliverPadding(
            padding: EdgeInsets.fromLTRB(16, 4, 16, bottomPadding),
            sliver: SliverList.builder(
              itemCount: visible.length,
              itemBuilder: (context, index) {
                final product = visible[index];
                final isFirst = index == 0;
                final isLast = index == visible.length - 1;
                return Container(
                  decoration: BoxDecoration(
                    color: context.palette.card,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(isFirst ? 16 : 0),
                      bottom: Radius.circular(isLast ? 16 : 0),
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      if (!isFirst)
                        Container(height: 1, color: context.palette.separator),
                      _ProductRow(
                        key: ValueKey('product-row-${product.id}'),
                        product: product,
                        status: state.statusOf(product),
                        selected: SplitPane.isSplit(context) &&
                            product.id == _shown(visible)?.id,
                        onTap: () => _open(context, product),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  /// Tablets: each product is its own card, [columns] per row, and cards in
  /// a row share the tallest one's height.
  Widget _buildGrid(
    BuildContext context,
    ProductsState state,
    List<ProductEntity> visible,
    double bottomPadding,
    int columns,
  ) {
    return SliverPadding(
      padding: EdgeInsets.fromLTRB(16, 4, 16, bottomPadding),
      sliver: SliverList.builder(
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
                          ? Container(
                              decoration: BoxDecoration(
                                color: context.palette.card,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: _ProductRow(
                                key: ValueKey('product-row-${visible[i].id}'),
                                product: visible[i],
                                status: state.statusOf(visible[i]),
                                onTap: () => _open(context, visible[i]),
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSummaryCard(BuildContext context, ProductsState state) {
    final palette = context.palette;
    final l10n = AppLocalizations.of(context);
    final stats = [
      _MiniStat(
        label: l10n?.products ?? 'Products',
        value: '${state.allCount}',
        color: palette.textPrimary,
      ),
      _MiniStat(
        label: l10n?.lowStock ?? 'Low stock',
        value: '${state.lowCount}',
        color: state.lowCount > 0 ? palette.warning : palette.textPrimary,
      ),
      _MiniStat(
        label: l10n?.outOfStock ?? 'Out of stock',
        value: '${state.outCount}',
        color: state.outCount > 0 ? palette.danger : palette.textPrimary,
      ),
      _MiniStat(
        label: l10n?.stockValue ?? 'Stock value',
        value: CurrencyUtils.formatShort(state.totalStockValue),
        fullValue: CurrencyUtils.formatFull(state.totalStockValue),
        color: palette.textPrimary,
      ),
    ];

    // Full-width tablet lists: one small card per figure so numbers don't
    // drift apart. Beside a detail pane the list is phone-width.
    if (Adaptive.isTablet(context) && !SplitPane.isSplit(context)) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
        child: Row(
          children: [
            for (final stat in stats) ...[
              if (stat != stats.first) const SizedBox(width: 10),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                  decoration: BoxDecoration(
                    color: palette.card,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: stat,
                ),
              ),
            ],
          ],
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 0),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          for (final stat in stats) ...[
            if (stat != stats.first) const SizedBox(width: 8),
            Expanded(child: stat),
          ],
        ],
      ),
    );
  }

  /// Low stock / Out of stock / Track stock / No stock / Services toggle on
  /// and off; with none active the list shows every product
  /// ([ProductFilter.all]).
  Widget _buildFilterChips(BuildContext context, ProductsState state) {
    final l10n = AppLocalizations.of(context);
    final filters =
        ProductFilter.values.where((f) => f != ProductFilter.all).toList();
    String label(ProductFilter f) => switch (f) {
          ProductFilter.all => '',
          ProductFilter.low => l10n?.lowStock ?? 'Low stock',
          ProductFilter.out => l10n?.outOfStock ?? 'Out of stock',
          ProductFilter.stock => l10n?.typeStock ?? 'Track stock',
          ProductFilter.nonStock => l10n?.typeNonStock ?? 'No stock',
          ProductFilter.services => l10n?.services ?? 'Services',
        };

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Row(
        children: [
          for (final f in filters) ...[
            _FilterChip(
              key: Key('products-filter-${f.name}'),
              label: label(f),
              count: state.countFor(f),
              selected: state.filter == f,
              onTap: () => context.read<ProductsBloc>().add(ProductsSetFilter(
                  state.filter == f ? ProductFilter.all : f)),
            ),
            if (f != filters.last) const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Helper widgets (copied from the Home idioms, private to this page)
// ---------------------------------------------------------------------------

/// One-time callout under the stock settings tile; tap to dismiss.
class _SettingsHint extends StatelessWidget {
  final String text;
  final VoidCallback onTap;

  const _SettingsHint({required this.text, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return GestureDetector(
      key: const Key('products-settings-hint'),
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          // Points at the centre of the 44-wide settings tile above.
          Padding(
            padding: const EdgeInsets.only(right: 15),
            child: CustomPaint(
              size: const Size(14, 7),
              painter: _ArrowPainter(palette.accentDeep),
            ),
          ),
          Container(
            constraints: const BoxConstraints(maxWidth: 240),
            padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
            decoration: BoxDecoration(
              color: palette.accentDeep,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    text,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: palette.onAccent,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                AppIcon(AppIcons.close, size: 16, color: palette.onAccent),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ArrowPainter extends CustomPainter {
  final Color color;

  const _ArrowPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, size.height)
      ..lineTo(size.width / 2, 0)
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _ArrowPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _MiniStat extends StatelessWidget {
  final String label;
  final String value;
  final String? fullValue;
  final Color color;

  const _MiniStat({
    required this.label,
    required this.value,
    required this.color,
    this.fullValue,
  });

  @override
  Widget build(BuildContext context) {
    final valueText = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(
        value,
        maxLines: 1,
        style: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w700,
          color: color,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 12, color: context.palette.textTertiary),
        ),
        const SizedBox(height: 2),
        fullValue != null && fullValue != value
            ? Tooltip(message: fullValue!, child: valueText)
            : valueText,
      ],
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChip({
    super.key,
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final fg = selected ? palette.accentInk : palette.textSecondary;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 36,
          padding: const EdgeInsets.only(left: 12, right: 6),
          decoration: BoxDecoration(
            color: selected ? palette.tint(palette.page) : palette.fieldOnPage,
            borderRadius: BorderRadius.circular(11),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 160),
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: fg,
                  ),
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
      ),
    );
  }
}

class _ProductRow extends StatelessWidget {
  final ProductEntity product;
  final StockStatus status;
  final VoidCallback onTap;

  /// Open beside the list on wide screens.
  final bool selected;

  const _ProductRow({
    super.key,
    required this.product,
    required this.status,
    required this.onTap,
    this.selected = false,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = AppLocalizations.of(context);

    final AppIconData icon = switch (product.type) {
      ProductType.stock => AppIcons.box,
      ProductType.nonStock => AppIcons.tag,
      ProductType.service => AppIcons.service,
    };
    final Color tone = switch (status) {
      StockStatus.untracked => palette.accentInk,
      StockStatus.ok => palette.success,
      StockStatus.low => palette.warning,
      StockStatus.out || StockStatus.negative => palette.danger,
    };
    final String baseSubtitle = switch (product.type) {
      ProductType.stock => _stockText(l10n),
      ProductType.nonStock => l10n?.notTracked ?? 'Not tracked',
      ProductType.service => l10n?.typeService ?? 'Service',
    };
    final rate = fieldQty(product.taxRate);
    final String subtitle = product.taxRate > 0
        ? '$baseSubtitle · ${l10n?.gstRatePercent(rate) ?? 'GST $rate%'}'
        : baseSubtitle;
    final String? chip = switch (status) {
      StockStatus.low => l10n?.lowStock ?? 'Low stock',
      StockStatus.out => l10n?.outOfStock ?? 'Out of stock',
      StockStatus.negative => l10n?.belowZero ?? 'Below zero',
      StockStatus.ok || StockStatus.untracked => null,
    };

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        color: selected ? palette.tint(palette.card) : null,
        padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: palette.statusFill(tone, palette.card),
                borderRadius: BorderRadius.circular(10),
              ),
              child: AppIcon(icon, size: 20, color: tone),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: palette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: palette.textTertiary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 120),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      CurrencyUtils.formatFull(product.sellingPrice),
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: palette.textPrimary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  if (chip != null) ...[
                    const SizedBox(height: 4),
                    _StatusChip(label: chip, color: tone),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _stockText(AppLocalizations? l10n) {
    final qty = formatQty(product.stockQty);
    final unit = product.unit?.trim() ?? '';
    final text = l10n?.stockLeft(qty, unit) ?? '$qty $unit in stock';
    return text.replaceAll(RegExp(r'\s+'), ' ').trim();
  }
}

class _StatusChip extends StatelessWidget {
  final String label;
  final Color color;

  const _StatusChip({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: context.palette.statusFill(color, context.palette.card),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}
