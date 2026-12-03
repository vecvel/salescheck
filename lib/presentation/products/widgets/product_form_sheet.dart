import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/layout/adaptive.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/colors.dart';
import '../../../core/utils/currency_utils.dart';
import '../../../l10n/gen_l10n/app_localizations.dart';
import '../../common/barcode_scanner.dart';
import '../bloc/products_bloc.dart';
import 'product_sheet_parts.dart';

/// HSN (goods) or SAC (services) code check: blank, or 4–8 digits.
bool isValidHsnCode(String code) =>
    code.trim().isEmpty || RegExp(r'^\d{4,8}$').hasMatch(code.trim());

/// Add (no [product]) or edit a product. Saves through [ProductsBloc] and
/// closes; the Products page shows the outcome.
class ProductFormSheet extends StatefulWidget {
  final ProductEntity? product;

  /// Pre-fills the barcode of a new product (e.g. after an unknown scan).
  final String? initialBarcode;

  /// Shown beside the Products list on wide screens: saving keeps it open
  /// (the list updates), and it has no sheet handle.
  final bool embedded;

  const ProductFormSheet({
    super.key,
    this.product,
    this.initialBarcode,
    this.embedded = false,
  });

  /// Opens the sheet with the [ProductsBloc] found above [context].
  static Future<void> show(
    BuildContext context, {
    ProductEntity? product,
    String? initialBarcode,
  }) {
    final bloc = context.read<ProductsBloc>();
    return ProductSheetFrame.show<void>(
      context,
      (_) => BlocProvider.value(
        value: bloc,
        child: ProductFormSheet(product: product, initialBarcode: initialBarcode),
      ),
    );
  }

  @override
  State<ProductFormSheet> createState() => _ProductFormSheetState();
}

class _ProductFormSheetState extends State<ProductFormSheet> {
  static const List<String> _quickUnits = ['pcs', 'kg', 'm', 'l', 'box'];
  static const List<double> _gstRates = [0, 5, 12, 18, 28];

  late final TextEditingController _nameController;
  late final TextEditingController _costController;
  late final TextEditingController _sellController;
  late final TextEditingController _qtyController;
  late final TextEditingController _unitController;
  late final TextEditingController _lowController;
  late final TextEditingController _reserveController;
  late final TextEditingController _barcodeController;
  late final TextEditingController _hsnController;

  late ProductType _type;
  late double _taxRate;
  late OutOfStockRule _rule;
  late final double _originalQty;
  bool _rulesOpen = false;
  bool _submitted = false;
  String? _costError;
  String? _sellError;
  String? _hsnError;

  bool get _isEditing => widget.product?.id != null;

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    final settings = context.read<ProductsBloc>().state.settings;
    _type = p?.type ??
        (settings.trackStockByDefault ? ProductType.stock : ProductType.nonStock);
    _rule = p?.outOfStockRule ?? OutOfStockRule.useDefault;
    _originalQty = p?.stockQty ?? 0;
    _nameController = TextEditingController(text: p?.name ?? '');
    _costController = TextEditingController(
      text: p != null && p.costPrice != 0 ? fieldQty(p.costPrice) : '',
    );
    _sellController = TextEditingController(
      text: p != null && p.sellingPrice != 0 ? fieldQty(p.sellingPrice) : '',
    );
    _qtyController = TextEditingController(
      text: p != null ? fieldQty(p.stockQty) : '',
    );
    _unitController = TextEditingController(text: p?.unit ?? '');
    _lowController = TextEditingController(text: fieldQty(p?.lowStockThreshold));
    _reserveController = TextEditingController(text: fieldQty(p?.reserve));
    _barcodeController =
        TextEditingController(text: p?.barcode ?? widget.initialBarcode ?? '');
    _taxRate = p?.taxRate ?? 0;
    _hsnController = TextEditingController(text: p?.hsnCode ?? '');
  }

  @override
  void dispose() {
    _nameController.dispose();
    _costController.dispose();
    _sellController.dispose();
    _qtyController.dispose();
    _unitController.dispose();
    _lowController.dispose();
    _reserveController.dispose();
    _barcodeController.dispose();
    _hsnController.dispose();
    super.dispose();
  }

  // ── Derived values ────────────────────────────────────────────────────────

  double get _cost => parseNumber(_costController.text) ?? 0;
  double get _sell => parseNumber(_sellController.text) ?? 0;
  double get _qty => parseNumber(_qtyController.text) ?? 0;

  /// Units added (or removed) in this sheet, applied to the latest stock on
  /// save so a sale recorded meanwhile is not overwritten.
  double get _qtyDelta => _qty - _originalQty;

  String? _unitOrNull() {
    final u = _unitController.text.trim();
    return u.isEmpty ? null : u;
  }

  String? _nameError(AppLocalizations? l10n, ProductsState state) {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      return _submitted ? l10n?.enterProductName ?? 'Enter a product name.' : null;
    }
    if (state.nameExists(name, exceptId: widget.product?.id)) {
      return l10n?.productNameExists ??
          'A product with this name already exists.';
    }
    return null;
  }

  String? _barcodeOrNull() {
    final b = _barcodeController.text.trim();
    return b.isEmpty ? null : b;
  }

  String? _barcodeError(AppLocalizations? l10n, ProductsState state) {
    final code = _barcodeController.text.trim();
    if (state.barcodeExists(code, exceptId: widget.product?.id)) {
      return l10n?.barcodeExists ?? 'Another product already uses this barcode.';
    }
    return null;
  }

  String? _hsnOrNull() {
    final h = _hsnController.text.trim();
    return h.isEmpty ? null : h;
  }

  Future<void> _scan() async {
    final code = await scanBarcode(context);
    if (!mounted || code == null || code.trim().isEmpty) return;
    setState(() {
      _barcodeController.text = code.trim();
      _barcodeController.selection =
          TextSelection.collapsed(offset: _barcodeController.text.length);
    });
  }

  String _ruleLabel(AppLocalizations? l10n, OutOfStockRule rule) =>
      rule == OutOfStockRule.block
          ? l10n?.ruleBlock ?? 'Block sale'
          : l10n?.ruleAllow ?? 'Warn and allow';

  // ── Actions ───────────────────────────────────────────────────────────────

  void _stepQty(double by) {
    final next = _qty + by;
    setState(() => _qtyController.text = fieldQty(next));
  }

  void _save() {
    final l10n = AppLocalizations.of(context);
    final bloc = context.read<ProductsBloc>();
    setState(() {
      _submitted = true;
      _costError = _costController.text.trim().isNotEmpty &&
              parseNumber(_costController.text) == null
          ? l10n?.enterValidCostPrice ?? 'Enter a valid cost price.'
          : null;
      _sellError = _sellController.text.trim().isNotEmpty &&
              parseNumber(_sellController.text) == null
          ? l10n?.enterValidSellingPrice ?? 'Enter a valid selling price.'
          : null;
      _hsnError = isValidHsnCode(_hsnController.text)
          ? null
          : l10n?.invalidHsnCode ?? 'Use 4 to 8 digits.';
    });
    if (_nameError(l10n, bloc.state) != null ||
        _barcodeError(l10n, bloc.state) != null ||
        _costError != null ||
        _sellError != null ||
        _hsnError != null) {
      return;
    }

    final now = DateTime.now();
    final name = _nameController.text.trim();
    final tracks = _type == ProductType.stock;
    final low = parseNumber(_lowController.text);
    final reserve = parseNumber(_reserveController.text);
    final existing = widget.product;

    if (existing != null && _isEditing) {
      final latest = bloc.state.products
              .where((p) => p.id == existing.id)
              .firstOrNull ??
          existing;
      bloc.add(ProductsUpdate(latest.copyWith(
        name: name,
        type: _type,
        costPrice: _cost,
        sellingPrice: _sell,
        unit: tracks ? _unitOrNull() : latest.unit,
        stockQty: tracks ? latest.stockQty + _qtyDelta : latest.stockQty,
        lowStockThreshold: tracks ? low : latest.lowStockThreshold,
        outOfStockRule: tracks ? _rule : latest.outOfStockRule,
        reserve: tracks ? reserve : latest.reserve,
        barcode: _barcodeOrNull(),
        taxRate: _taxRate,
        hsnCode: _hsnOrNull(),
        updatedAt: now,
      )));
    } else {
      bloc.add(ProductsAdd(ProductEntity(
        name: name,
        type: _type,
        costPrice: _cost,
        sellingPrice: _sell,
        unit: tracks ? _unitOrNull() : null,
        stockQty: tracks ? _qty : 0,
        lowStockThreshold: tracks ? low : null,
        outOfStockRule: tracks ? _rule : OutOfStockRule.useDefault,
        reserve: tracks ? reserve : null,
        barcode: _barcodeOrNull(),
        taxRate: _taxRate,
        hsnCode: _hsnOrNull(),
        createdAt: now,
        updatedAt: now,
      )));
    }
    if (!widget.embedded) Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final l10n = AppLocalizations.of(context);
    final product = widget.product;
    if (product == null || product.id == null) return;
    final bloc = context.read<ProductsBloc>();
    final confirmed = await showProductConfirmDialog(
      context,
      title: l10n?.deleteProduct ?? 'Delete product',
      message: l10n?.deleteProductConfirm(product.name) ??
          'Delete ${product.name}? Past sales keep their records.',
      cancelLabel: l10n?.cancel ?? 'Cancel',
      confirmLabel: l10n?.delete ?? 'Delete',
    );
    if (!confirmed || !mounted) return;
    bloc.add(ProductsDelete(product.id!));
    if (!widget.embedded) Navigator.of(context).pop();
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = context.watch<ProductsBloc>().state;
    final tracks = _type == ProductType.stock;
    final tablet = Adaptive.isTablet(context);

    return ProductSheetFrame(
      embedded: widget.embedded,
      title: _isEditing
          ? l10n?.editProduct ?? 'Edit product'
          : l10n?.addProduct ?? 'Add product',
      primaryLabel: l10n?.save ?? 'Save',
      onPrimary: _save,
      children: [
        ProductTextField(
          fieldKey: const Key('product-name-field'),
          label: l10n?.productName ?? 'Product Name',
          controller: _nameController,
          hint: l10n?.productName ?? 'Product Name',
          textCapitalization: TextCapitalization.sentences,
          maxLength: 80,
          error: _nameError(l10n, state),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 16),
        ProductSectionLabel(l10n?.productType ?? 'Type'),
        _buildTypeGroup(l10n),
        const SizedBox(height: 16),
        _buildPrices(l10n),
        const SizedBox(height: 16),
        if (tablet)
          _buildTax(l10n, beside: _buildBarcode(l10n, state))
        else ...[
          _buildTax(l10n),
          const SizedBox(height: 16),
          _buildBarcode(l10n, state),
        ],
        if (tracks) ...[
          const SizedBox(height: 16),
          _buildStock(l10n),
          const SizedBox(height: 16),
          _buildRules(l10n, state.settings),
        ],
        if (_isEditing) ...[
          const SizedBox(height: 20),
          _buildDeleteButton(l10n),
        ],
      ],
    );
  }

  Widget _buildTypeGroup(AppLocalizations? l10n) {
    ProductOptionRow row(
      ProductType type,
      AppIconData icon,
      String title,
      String hint,
    ) =>
        ProductOptionRow(
          rowKey: Key('product-type-${type.dbValue}'),
          icon: icon,
          title: title,
          subtitle: hint,
          selected: _type == type,
          onTap: () => setState(() => _type = type),
        );

    return ProductOptionGroup(children: [
      row(
        ProductType.stock,
        AppIcons.box,
        l10n?.typeStock ?? 'Track stock',
        l10n?.typeStockHint ?? 'Count units and deduct them on each sale',
      ),
      row(
        ProductType.nonStock,
        AppIcons.tag,
        l10n?.typeNonStock ?? 'No stock',
        l10n?.typeNonStockHint ?? 'Sell without counting units',
      ),
      row(
        ProductType.service,
        AppIcons.service,
        l10n?.typeService ?? 'Service',
        l10n?.typeServiceHint ?? 'Work or time, nothing to count',
      ),
    ]);
  }

  Widget _buildPrices(AppLocalizations? l10n) {
    final palette = context.palette;
    final showMargin = _cost > 0 || _sell > 0;
    final margin = _sell - _cost;
    // Profit over cost, the same percentage the sale form shows.
    final percent = _cost > 0 ? margin / _cost * 100 : null;
    final marginColor = margin < 0 ? palette.danger : palette.success;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: ProductTextField(
                fieldKey: const Key('product-cost-field'),
                label: l10n?.costPrice ?? 'Cost Price',
                controller: _costController,
                hint: '0.00',
                prefixText: CurrencyUtils.currencySymbol,
                keyboardType: decimalKeyboard,
                inputFormatters: decimalFormatters,
                error: _costError,
                onChanged: (_) => setState(() => _costError = null),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ProductTextField(
                fieldKey: const Key('product-sell-field'),
                label: l10n?.sellingPrice ?? 'Selling Price',
                controller: _sellController,
                hint: '0.00',
                prefixText: CurrencyUtils.currencySymbol,
                keyboardType: decimalKeyboard,
                inputFormatters: decimalFormatters,
                error: _sellError,
                onChanged: (_) => setState(() => _sellError = null),
              ),
            ),
          ],
        ),
        if (showMargin)
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 10, 2, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    l10n?.margin ?? 'Margin',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14, color: palette.textSecondary),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      percent == null
                          ? CurrencyUtils.signed(margin)
                          : '${CurrencyUtils.signed(margin)} · ${percent.toStringAsFixed(percent.abs() >= 100 ? 0 : 1)}%',
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: marginColor,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  /// [beside] (tablets) sits next to the HSN field.
  Widget _buildTax(AppLocalizations? l10n, {Widget? beside}) {
    final isService = _type == ProductType.service;
    final tablet = Adaptive.isTablet(context);
    final hsn = ProductTextField(
      fieldKey: const Key('product-hsn-field'),
      label: isService
          ? l10n?.sacCode ?? 'SAC code'
          : l10n?.hsnCode ?? 'HSN code',
      controller: _hsnController,
      hint: l10n?.optional ?? 'Optional',
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      maxLength: 8,
      error: _hsnError,
      onChanged: (_) {
        if (_hsnError != null) setState(() => _hsnError = null);
      },
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ProductSectionLabel(l10n?.gstRate ?? 'GST rate'),
        Row(
          children: [
            for (final rate in _gstRates) ...[
              if (tablet)
                SizedBox(width: 64, child: _gstChip(rate))
              else
                Expanded(child: _gstChip(rate)),
              if (rate != _gstRates.last) const SizedBox(width: 6),
            ],
          ],
        ),
        const SizedBox(height: 12),
        if (beside == null)
          hsn
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: hsn),
              const SizedBox(width: 10),
              Expanded(child: beside),
            ],
          ),
      ],
    );
  }

  Widget _gstChip(double rate) => _UnitChip(
        key: Key('product-gst-${rate.toInt()}'),
        label: '${rate.toInt()}%',
        selected: (_taxRate - rate).abs() < 0.001,
        onTap: () => setState(() => _taxRate = rate),
      );

  Widget _buildBarcode(AppLocalizations? l10n, ProductsState state) {
    final palette = context.palette;
    return ProductTextField(
      fieldKey: const Key('product-barcode-field'),
      label: l10n?.barcode ?? 'Barcode',
      controller: _barcodeController,
      hint: l10n?.optional ?? 'Optional',
      maxLength: 64,
      error: _barcodeError(l10n, state),
      onChanged: (_) => setState(() {}),
      trailing: !barcodeScanningSupported
          ? null
          : Semantics(
        button: true,
        label: l10n?.scanBarcode ?? 'Scan barcode',
        child: GestureDetector(
          key: const Key('product-barcode-scan'),
          behavior: HitTestBehavior.opaque,
          onTap: _scan,
          child: SizedBox(
            width: 46,
            height: 46,
            child: AppIcon(AppIcons.scan, size: 20, color: palette.textSecondary),
          ),
        ),
      ),
    );
  }

  Widget _buildStock(AppLocalizations? l10n) {
    final palette = context.palette;
    final unitText = _unitController.text.trim();
    // A product already below zero shows its real count, so allow the sign.
    final qtyFormatters = _originalQty < 0
        ? [FilteringTextInputFormatter.allow(RegExp(r'^-?\d*\.?\d*'))]
        : decimalFormatters;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: ProductTextField(
                fieldKey: const Key('product-qty-field'),
                label: l10n?.inStock ?? 'In stock',
                controller: _qtyController,
                hint: '0',
                keyboardType: _originalQty < 0
                    ? const TextInputType.numberWithOptions(
                        decimal: true,
                        signed: true,
                      )
                    : decimalKeyboard,
                inputFormatters: qtyFormatters,
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ProductTextField(
                fieldKey: const Key('product-unit-field'),
                label: l10n?.unit ?? 'Unit',
                controller: _unitController,
                hint: 'pcs',
                maxLength: 12,
                onChanged: (_) => setState(() {}),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (final u in _quickUnits) ...[
              _UnitChip(
                label: u,
                selected: unitText.toLowerCase() == u,
                onTap: () => setState(() {
                  _unitController.text = u;
                  _unitController.selection =
                      TextSelection.collapsed(offset: u.length);
                }),
              ),
              if (u != _quickUnits.last) const SizedBox(width: 6),
            ],
          ],
        ),
        if (_isEditing) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
            decoration: BoxDecoration(
              color: palette.fieldOnCard,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        l10n?.addStock ?? 'Add stock',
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
                        _stockLine(l10n, _qty, unitText),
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
                const SizedBox(width: 8),
                ProductStepButton(
                  buttonKey: const Key('product-add-stock-minus'),
                  icon: AppIcons.minus,
                  semanticLabel: '−1',
                  onTap: _qtyDelta >= 1 - stockEpsilon
                      ? () => _stepQty(-1)
                      : null,
                ),
                SizedBox(
                  width: 56,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      _qtyDelta > stockEpsilon
                          ? '+${formatQty(_qtyDelta)}'
                          : _qtyDelta < -stockEpsilon
                              ? '−${formatQty(-_qtyDelta)}'
                              : '0',
                      maxLines: 1,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: _qtyDelta > stockEpsilon
                            ? palette.success
                            : palette.textTertiary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
                ProductStepButton(
                  buttonKey: const Key('product-add-stock-plus'),
                  icon: AppIcons.plus,
                  semanticLabel: l10n?.addStock ?? 'Add stock',
                  onTap: () => _stepQty(1),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  String _stockLine(AppLocalizations? l10n, double qty, String unit) {
    final text = l10n?.stockLeft(formatQty(qty), unit) ??
        '${formatQty(qty)} $unit in stock';
    return text.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  Widget _buildRules(AppLocalizations? l10n, StockSettings settings) {
    final palette = context.palette;
    final effective =
        _rule == OutOfStockRule.useDefault ? settings.resolvedDefaultRule : _rule;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          button: true,
          expanded: _rulesOpen,
          child: GestureDetector(
            key: const Key('product-stock-rules-toggle'),
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _rulesOpen = !_rulesOpen),
            child: Container(
              constraints: const BoxConstraints(minHeight: 52),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: palette.fieldOnCard,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Text(
                    l10n?.stockRules ?? 'Stock rules',
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: palette.textPrimary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _ruleLabel(l10n, effective),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                      style: TextStyle(fontSize: 14, color: palette.textTertiary),
                    ),
                  ),
                  const SizedBox(width: 4),
                  AppIcon(
                    _rulesOpen ? AppIcons.chevronDown : AppIcons.chevronRight,
                    size: 18,
                    color: palette.textTertiary,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_rulesOpen) ...[
          const SizedBox(height: 14),
          ProductTextField(
            fieldKey: const Key('product-low-field'),
            label: l10n?.lowStockAlertAt ?? 'Low-stock alert at',
            controller: _lowController,
            hint: fieldQty(settings.defaultLowThreshold),
            keyboardType: decimalKeyboard,
            inputFormatters: decimalFormatters,
          ),
          const SizedBox(height: 14),
          ProductSectionLabel(l10n?.whenStockRunsOut ?? 'When stock runs out'),
          ProductOptionGroup(children: [
            ProductOptionRow(
              rowKey: const Key('product-rule-default'),
              title: l10n?.useDefault ?? 'Use default',
              subtitle: _ruleLabel(l10n, settings.resolvedDefaultRule),
              selected: _rule == OutOfStockRule.useDefault,
              onTap: () => setState(() => _rule = OutOfStockRule.useDefault),
            ),
            ProductOptionRow(
              rowKey: const Key('product-rule-allow'),
              title: l10n?.ruleAllow ?? 'Warn and allow',
              subtitle: l10n?.ruleAllowHint ??
                  'Record the sale; stock can go below zero',
              selected: _rule == OutOfStockRule.allow,
              onTap: () => setState(() => _rule = OutOfStockRule.allow),
            ),
            ProductOptionRow(
              rowKey: const Key('product-rule-block'),
              title: l10n?.ruleBlock ?? 'Block sale',
              subtitle:
                  l10n?.ruleBlockHint ?? "Stop sales beyond what's in stock",
              selected: _rule == OutOfStockRule.block,
              onTap: () => setState(() => _rule = OutOfStockRule.block),
            ),
          ]),
          if (effective == OutOfStockRule.block) ...[
            const SizedBox(height: 14),
            ProductTextField(
              fieldKey: const Key('product-reserve-field'),
              label: l10n?.keepInReserve ?? 'Keep in reserve',
              controller: _reserveController,
              hint: fieldQty(settings.defaultReserve),
              helper: l10n?.reserveHint ??
                  "Units that can't be sold when blocking",
              keyboardType: decimalKeyboard,
              inputFormatters: decimalFormatters,
            ),
          ],
        ],
      ],
    );
  }

  Widget _buildDeleteButton(AppLocalizations? l10n) {
    final palette = context.palette;
    final tablet = Adaptive.isTablet(context);
    final button = Semantics(
      button: true,
      child: GestureDetector(
        key: const Key('product-delete'),
        behavior: HitTestBehavior.opaque,
        onTap: _delete,
        child: SizedBox(
          height: 44,
          child: Row(
            mainAxisSize: tablet ? MainAxisSize.min : MainAxisSize.max,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AppIcon(AppIcons.trash, size: 18, color: palette.danger),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  l10n?.deleteProduct ?? 'Delete product',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: palette.danger,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    // Tablets: only the label is tappable, not the whole content width.
    return tablet ? Center(child: button) : button;
  }
}

class _UnitChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _UnitChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 32,
          constraints: const BoxConstraints(minWidth: 44),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? palette.tint(palette.card) : palette.fieldOnCard,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            label,
            maxLines: 1,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: selected ? palette.accentInk : palette.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}
