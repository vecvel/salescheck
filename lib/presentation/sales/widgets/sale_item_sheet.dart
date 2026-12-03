import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/layout/adaptive.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/colors.dart';
import '../../../core/utils/currency_utils.dart';
import '../../../domain/entities/product_entity.dart';
import '../../../domain/entities/sale_entity.dart';
import '../../../domain/services/stock_service.dart';
import '../../../l10n/gen_l10n/app_localizations.dart';
import '../../common/bottom_dock.dart';

/// Quantity without trailing zeros: 2, 0.5, 1.25.
String formatQty(double qty) {
  if ((qty - qty.roundToDouble()).abs() < 1e-9) return qty.round().toString();
  final text = qty.toStringAsFixed(2);
  return text.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
}

/// Text for an amount typed into a field: no decimals when whole.
String formatAmountInput(double value) =>
    value == value.roundToDouble() ? value.toStringAsFixed(0) : value.toStringAsFixed(2);

/// Icon for a sale line by its type.
AppIconData saleItemIcon(SaleItemType type) => switch (type) {
      SaleItemType.manual => AppIcons.edit,
      SaleItemType.stock => AppIcons.box,
      SaleItemType.nonStock => AppIcons.tag,
      SaleItemType.service => AppIcons.service,
    };

/// What the item sheet returns: the edited line, or a removal.
class SaleItemSheetResult {
  /// The saved line; `null` when the line was removed.
  final SaleItemEntity? item;

  const SaleItemSheetResult.saved(SaleItemEntity this.item);
  const SaleItemSheetResult.removed() : item = null;

  bool get removed => item == null;
}

/// Opens the line editor. Pass [item] to edit a line (Remove is offered);
/// leave it null to add a new manual line. [stock] is the stock check for the
/// line's product, [otherQty] the quantity of that product on other lines.
/// Returns null when dismissed.
Future<SaleItemSheetResult?> showSaleItemSheet(
  BuildContext context, {
  SaleItemEntity? item,
  StockIssue? stock,
  double otherQty = 0,
}) {
  return showModalBottomSheet<SaleItemSheetResult>(
    useRootNavigator: true,
    context: context,
    isScrollControlled: true,
    backgroundColor: context.palette.card,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _SaleItemSheet(item: item, stock: stock, otherQty: otherQty),
  );
}

class _SaleItemSheet extends StatefulWidget {
  final SaleItemEntity? item;
  final StockIssue? stock;
  final double otherQty;

  const _SaleItemSheet({this.item, this.stock, this.otherQty = 0});

  @override
  State<_SaleItemSheet> createState() => _SaleItemSheetState();
}

class _SaleItemSheetState extends State<_SaleItemSheet> {
  late final TextEditingController _name;
  late final TextEditingController _qty;
  late final TextEditingController _price;
  late final TextEditingController _cost;
  late final TextEditingController _discount;
  String? _error;

  SaleItemEntity? get _item => widget.item;
  bool get _isNew => _item == null;
  bool get _isManual => _item?.isManual ?? true;
  SaleItemType get _type => _item?.itemType ?? SaleItemType.manual;

  double get _qtyValue {
    final v = double.tryParse(_qty.text.trim());
    if (v == null) return _type == SaleItemType.service ? 1 : 0;
    return v;
  }

  double get _priceValue => double.tryParse(_price.text.trim()) ?? 0;
  double get _costValue => double.tryParse(_cost.text.trim()) ?? 0;
  double get _discountValue =>
      (double.tryParse(_discount.text.trim()) ?? 0).clamp(0, 100).toDouble();

  double get _lineTotal => _priceValue * _qtyValue * (1 - _discountValue / 100);
  double get _lineCost => _costValue * _qtyValue;

  @override
  void initState() {
    super.initState();
    final item = _item;
    _name = TextEditingController(text: item?.name ?? '');
    _qty = TextEditingController(text: formatQty(item?.quantity ?? 1));
    _price = TextEditingController(
        text: item == null ? '' : formatAmountInput(item.unitPrice));
    _cost = TextEditingController(
        text: item == null ? '' : formatAmountInput(item.unitCost));
    _discount = TextEditingController(
        text: item == null || item.discountPercent == 0
            ? ''
            : formatQty(item.discountPercent));
  }

  @override
  void dispose() {
    _name.dispose();
    _qty.dispose();
    _price.dispose();
    _cost.dispose();
    _discount.dispose();
    super.dispose();
  }

  void _step(double delta) {
    final current = double.tryParse(_qty.text.trim()) ?? 1;
    var next = current + delta;
    if (next < 1) next = current > 1 ? 1 : current;
    if (next <= 0) next = 1;
    setState(() {
      _qty.text = formatQty(next);
      _error = null;
    });
  }

  void _save() {
    final l10n = AppLocalizations.of(context);
    final name = _isManual ? _name.text.trim() : _item!.name;
    String? error;
    final qty = double.tryParse(_qty.text.trim()) ??
        (_type == SaleItemType.service && _qty.text.trim().isEmpty ? 1 : null);
    if (name.isEmpty) {
      error = l10n?.enterProductName ?? 'Enter a product name.';
    } else if (qty == null || qty <= 0) {
      error = '${l10n?.quantity ?? 'Quantity'}: ${l10n?.required ?? 'Required'}';
    } else if (double.tryParse(_price.text.trim()) == null) {
      error = l10n?.enterValidSellingPrice ?? 'Enter a valid selling price.';
    } else if (double.tryParse(_cost.text.trim()) == null) {
      error = l10n?.enterValidCostPrice ?? 'Enter a valid cost price.';
    }
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    final base = _item ??
        SaleItemEntity.manual(name: name, cost: _costValue, price: _priceValue);
    Navigator.pop(
      context,
      SaleItemSheetResult.saved(base.copyWith(
        name: name,
        quantity: qty,
        unitPrice: _priceValue,
        unitCost: _costValue,
        discountPercent: _discountValue,
      )),
    );
  }

  /// Stock hint under the quantity: what is in stock, or how much is left
  /// when the block rule caps this line.
  Widget? _stockHint(AppPalette palette, AppLocalizations? l10n) {
    final stock = widget.stock;
    if (stock == null || !stock.product.tracksStock) return null;
    final unit = stock.product.unit ?? '';
    final room = stock.sellable - widget.otherQty;
    final total = _qtyValue + widget.otherQty;
    final blocked = stock.rule == OutOfStockRule.block &&
        total > stock.sellable + stockEpsilon &&
        total > stock.previous + stockEpsilon;
    final String text;
    final Color color;
    if (blocked) {
      text = room <= stockEpsilon
          ? (l10n?.outOfStock ?? 'Out of stock')
          : (l10n?.onlyLeft(formatQty(room)) ?? 'Only ${formatQty(room)} left');
      color = palette.danger;
    } else {
      final available = stock.available - widget.otherQty;
      text = available <= stockEpsilon
          ? (l10n?.outOfStock ?? 'Out of stock')
          : (l10n?.stockLeft(formatQty(available), unit) ??
                  '${formatQty(available)} $unit in stock')
              .replaceAll(RegExp(r'\s+'), ' ')
              .trim();
      color = available <= stockEpsilon ? palette.warning : palette.textTertiary;
    }
    return Padding(
      padding: const EdgeInsets.only(left: 2, top: 6),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.w500),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = AppLocalizations.of(context);
    final media = MediaQuery.of(context);
    final priceFormatters = [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*'))];
    const priceKeyboard = TextInputType.numberWithOptions(decimal: true);
    final profit = _lineTotal - _lineCost;
    final isProfit = profit >= 0;
    final showProfit = _lineCost > 0 && _lineTotal > 0;
    final stockHint = _stockHint(palette, l10n);
    // Tablets: centred content; quantity, price and cost share one row.
    final tablet = Adaptive.isTablet(context);
    Widget readable(Widget child) =>
        tablet ? ReadableWidth(child: child) : child;

    final qtyField = _Field(
      label: l10n?.quantity ?? 'Quantity',
      trailing: _type == SaleItemType.service
          ? (l10n?.optional ?? 'Optional')
          : null,
      child: Row(
        children: [
          _StepTile(
            icon: AppIcons.minus,
            onTap: () => _step(-1),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _Input(
              controller: _qty,
              hint: '1',
              textAlign: TextAlign.center,
              strong: true,
              keyboardType: priceKeyboard,
              inputFormatters: priceFormatters,
              onChanged: (_) => setState(() => _error = null),
            ),
          ),
          const SizedBox(width: 8),
          _StepTile(
            icon: AppIcons.plus,
            onTap: () => _step(1),
          ),
        ],
      ),
    );
    final priceField = _Field(
      label: l10n?.unitPrice ?? 'Unit price',
      child: _Input(
        controller: _price,
        hint: '0.00',
        prefixText: CurrencyUtils.currencySymbol,
        keyboardType: priceKeyboard,
        inputFormatters: priceFormatters,
        onChanged: (_) => setState(() => _error = null),
      ),
    );
    final costField = _Field(
      label: l10n?.unitCost ?? 'Unit cost',
      child: _Input(
        controller: _cost,
        hint: '0.00',
        prefixText: CurrencyUtils.currencySymbol,
        keyboardType: priceKeyboard,
        inputFormatters: priceFormatters,
        onChanged: (_) => setState(() => _error = null),
      ),
    );

    final title = _isNew
        ? (l10n?.addItemManually ?? 'Add item manually')
        : _item!.name;
    final subtitle = switch (_type) {
      SaleItemType.manual => null,
      SaleItemType.stock => l10n?.typeStock ?? 'Track stock',
      SaleItemType.nonStock => l10n?.typeNonStock ?? 'No stock',
      SaleItemType.service => l10n?.typeService ?? 'Service',
    };

    return DockScope(child: Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: media.size.height * 0.92),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 5,
                margin: const EdgeInsets.only(top: 10, bottom: 14),
                decoration: BoxDecoration(
                  color: palette.fieldOnPage,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: readable(Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: palette.fieldOnCard,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: AppIcon(saleItemIcon(_type),
                        size: 19, color: palette.textSecondary),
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
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.4,
                            color: palette.textPrimary,
                          ),
                        ),
                        if (subtitle != null)
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 13, color: palette.textTertiary),
                          ),
                      ],
                    ),
                  ),
                ],
              )),
            ),
            const SizedBox(height: 14),
            Flexible(
              child: DockScrollArea(child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                child: readable(Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_isManual) ...[
                      _Field(
                        label: l10n?.productName ?? 'Product Name',
                        child: _Input(
                          controller: _name,
                          hint: l10n?.productName ?? 'Product Name',
                          autofocus: _isNew,
                          onChanged: (_) => setState(() => _error = null),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (tablet)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              mainAxisSize: MainAxisSize.min,
                              children: [qtyField, ?stockHint],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(child: priceField),
                          const SizedBox(width: 10),
                          Expanded(child: costField),
                        ],
                      )
                    else ...[
                      qtyField,
                      ?stockHint,
                      const SizedBox(height: 12),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: priceField),
                          const SizedBox(width: 10),
                          Expanded(child: costField),
                        ],
                      ),
                    ],
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _Field(
                            label: l10n?.itemDiscount ?? 'Item discount (%)',
                            child: _Input(
                              controller: _discount,
                              hint: '0',
                              suffixText: '%',
                              keyboardType: priceKeyboard,
                              inputFormatters: priceFormatters,
                              onChanged: (_) => setState(() => _error = null),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _Field(
                            label: l10n?.total ?? 'Total',
                            child: Container(
                              height: 46,
                              padding: const EdgeInsets.symmetric(horizontal: 14),
                              alignment: Alignment.centerLeft,
                              decoration: BoxDecoration(
                                color: palette.fieldOnCard,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  CurrencyUtils.formatFull(_lineTotal),
                                  maxLines: 1,
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: palette.textPrimary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (showProfit) ...[
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              isProfit
                                  ? (l10n?.estimatedProfit ?? 'Estimated Profit')
                                  : (l10n?.estimatedLoss ?? 'Estimated Loss'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 14, color: palette.textSecondary),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: Text(
                                CurrencyUtils.signed(profit),
                                maxLines: 1,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: isProfit ? palette.success : palette.danger,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _error!,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: palette.danger,
                        ),
                      ),
                    ],
                  ],
                )),
              )),
            ),
            BottomDock(
              sheet: true,
              child: readable(Row(
                children: [
                  if (!_isNew) ...[
                    SizedBox(
                      width: 116,
                      child: _SheetAction(
                        label: l10n?.remove ?? 'Remove',
                        icon: AppIcons.trash,
                        primary: false,
                        color: palette.danger,
                        onTap: () => Navigator.pop(
                            context, const SaleItemSheetResult.removed()),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: _SheetAction(
                      label: l10n?.done ?? 'Done',
                      icon: _isNew ? AppIcons.plus : AppIcons.check,
                      onTap: _save,
                    ),
                  ),
                ],
              )),
            ),
          ],
        ),
      ),
    ));
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  Private widgets (copied idioms from add_edit_sale_page / sales_list_page)
// ─────────────────────────────────────────────────────────────────────────────

class _Field extends StatelessWidget {
  final String label;
  final String? trailing;
  final Widget child;

  const _Field({required this.label, required this.child, this.trailing});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: palette.textSecondary),
                ),
              ),
              if (trailing != null)
                Text(
                  trailing!,
                  maxLines: 1,
                  style: TextStyle(fontSize: 12, color: palette.textTertiary),
                ),
            ],
          ),
        ),
        child,
      ],
    );
  }
}

class _Input extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final void Function(String)? onChanged;
  final bool strong;
  final bool autofocus;
  final String? prefixText;
  final String? suffixText;
  final TextAlign textAlign;

  const _Input({
    required this.controller,
    required this.hint,
    this.keyboardType,
    this.inputFormatters,
    this.onChanged,
    this.strong = false,
    this.autofocus = false,
    this.prefixText,
    this.suffixText,
    this.textAlign = TextAlign.start,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final affixStyle = TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.w500,
      color: palette.textTertiary,
    );
    return Container(
      height: 46,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: palette.fieldOnCard,
        borderRadius: BorderRadius.circular(12),
      ),
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        inputFormatters: inputFormatters,
        autofocus: autofocus,
        onChanged: onChanged,
        textAlign: textAlign,
        textAlignVertical: TextAlignVertical.center,
        cursorColor: palette.accentInk,
        style: TextStyle(
          fontSize: 15,
          fontWeight: strong ? FontWeight.w700 : FontWeight.w500,
          color: palette.textPrimary,
        ),
        decoration: InputDecoration(
          hintText: hint,
          hintMaxLines: 1,
          hintStyle: TextStyle(
            fontSize: 15,
            color: palette.textTertiary,
            fontWeight: FontWeight.w400,
          ),
          prefixText: prefixText != null ? '$prefixText ' : null,
          prefixStyle: affixStyle,
          suffixText: suffixText,
          suffixStyle: affixStyle,
          filled: false,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          disabledBorder: InputBorder.none,
          errorBorder: InputBorder.none,
          focusedErrorBorder: InputBorder.none,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        ),
      ),
    );
  }
}

class _StepTile extends StatelessWidget {
  final AppIconData icon;
  final VoidCallback onTap;

  const _StepTile({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          color: palette.fieldOnCard,
          borderRadius: BorderRadius.circular(12),
        ),
        child: AppIcon(icon, size: 20, color: palette.textPrimary),
      ),
    );
  }
}

class _SheetAction extends StatelessWidget {
  final String label;
  final AppIconData? icon;
  final VoidCallback onTap;
  final bool primary;
  final Color? color;

  const _SheetAction({
    required this.label,
    required this.onTap,
    this.icon,
    this.primary = true,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final fg = primary ? palette.onAccent : (color ?? palette.textPrimary);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: primary ? palette.accentDeep : palette.fieldOnCard,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              AppIcon(icon!, size: 19, color: fg),
              const SizedBox(width: 6),
            ],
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
