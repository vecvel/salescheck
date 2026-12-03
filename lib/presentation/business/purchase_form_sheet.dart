import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../core/di/injection.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_toast.dart';
import '../../core/theme/colors.dart';
import '../../core/utils/currency_utils.dart';
import '../../domain/entities/product_entity.dart';
import '../../domain/entities/purchase.dart';
import '../../domain/repositories/product_repository.dart';
import '../../domain/repositories/purchase_repository.dart';
import '../../l10n/gen_l10n/app_localizations.dart';
import '../common/app_date_picker.dart';
import 'purchase_product_search_sheet.dart';
import 'stock_expense_helpers.dart';
import 'widgets/stock_expense_parts.dart';

/// Records a purchase (stock-in). Pops `true` once it is saved.
class PurchaseFormSheet extends StatefulWidget {
  const PurchaseFormSheet({super.key});

  static Future<bool?> show(BuildContext context) =>
      RecordSheetFrame.show<bool>(context, (_) => const PurchaseFormSheet());

  @override
  State<PurchaseFormSheet> createState() => _PurchaseFormSheetState();
}

/// One editable item line.
class _Line {
  final int? productId;
  final String name;
  final String? unit;
  final TextEditingController qty;
  final TextEditingController cost;

  _Line({
    this.productId,
    required this.name,
    this.unit,
    required double unitCost,
  }) : qty = TextEditingController(text: '1'),
       cost = TextEditingController(text: fieldNumber(unitCost));

  PurchaseLineDraft get draft => PurchaseLineDraft(
    productId: productId,
    name: name,
    quantityText: qty.text,
    unitCostText: cost.text,
  );

  void dispose() {
    qty.dispose();
    cost.dispose();
  }
}

class _PurchaseFormSheetState extends State<PurchaseFormSheet> {
  final PurchaseRepository _purchases = sl<PurchaseRepository>();
  final TextEditingController _supplier = TextEditingController();
  final TextEditingController _phone = TextEditingController();
  final TextEditingController _bill = TextEditingController();
  final TextEditingController _notes = TextEditingController();
  final List<_Line> _lines = [];

  List<ProductEntity> _products = const [];
  DateTime _date = DateTime.now();
  String _paymentType = 'cash';
  bool _updateCost = true;
  bool _submitted = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadProducts();
  }

  Future<void> _loadProducts() async {
    try {
      final list = await sl<ProductRepository>().getProducts();
      if (mounted) setState(() => _products = list);
    } catch (_) {
      // The search sheet still allows items typed by name.
    }
  }

  @override
  void dispose() {
    _supplier.dispose();
    _phone.dispose();
    _bill.dispose();
    _notes.dispose();
    for (final l in _lines) {
      l.dispose();
    }
    super.dispose();
  }

  List<PurchaseLineDraft> get _drafts => [for (final l in _lines) l.draft];

  String? _trimOrNull(TextEditingController c) {
    final t = c.text.trim();
    return t.isEmpty ? null : t;
  }

  Future<void> _addItem() async {
    FocusScope.of(context).unfocus();
    final pick = await PurchaseProductSearchSheet.show(context, _products);
    if (!mounted || pick == null) return;
    final product = pick.product;
    // Picking a product that is already on the bill adds one more to it.
    final existing = product == null
        ? null
        : _lines.where((l) => l.productId == product.id).firstOrNull;
    if (existing != null) {
      setState(() {
        existing.qty.text = fieldNumber(existing.draft.quantity + 1);
      });
      return;
    }
    setState(() {
      _lines.add(
        product != null
            ? _Line(
                productId: product.id,
                name: product.name,
                unit: product.unit,
                unitCost: product.costPrice,
              )
            : _Line(name: pick.name.trim(), unitCost: 0),
      );
    });
  }

  void _removeLine(int index) {
    setState(() => _lines.removeAt(index).dispose());
  }

  Future<void> _pickDate() async {
    FocusScope.of(context).unfocus();
    final now = DateTime.now();
    final picked = await showAppDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: now,
    );
    if (picked != null && mounted) {
      setState(() => _date = atTimeOf(picked, now));
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _submitted = true);
    final items = purchaseItemsFrom(_drafts);
    if (items.isEmpty) return;

    setState(() => _saving = true);
    try {
      await _purchases.addPurchase(
        Purchase(
          supplierName: _trimOrNull(_supplier),
          supplierPhone: _trimOrNull(_phone),
          billNumber: _trimOrNull(_bill),
          notes: _trimOrNull(_notes),
          paymentType: _paymentType,
          timestamp: _date,
          items: items,
        ),
        updateCostPrice: _updateCost,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      final l10n = AppLocalizations.of(context);
      AppToast.showError(context, title: l10n?.error('$e') ?? 'Error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).toString();
    final totals = PurchaseEntryTotals.of(_drafts);
    final itemsError = _submitted && totals.lineCount == 0
        ? l10n?.purchaseItemsRequired ??
              'Add at least one item with a quantity.'
        : null;

    return RecordSheetFrame(
      title: l10n?.newPurchase ?? 'New purchase',
      primaryKey: const Key('purchase-save'),
      primaryLabel: l10n?.save ?? 'Save',
      onPrimary: _save,
      children: [
        // ── Items ───────────────────────────────────────
        RecordSectionLabel(
          l10n?.items ?? 'Items',
          trailing: totals.lineCount > 0
              ? l10n?.itemsCount(totals.lineCount) ??
                    '${totals.lineCount} items'
              : null,
        ),
        for (var i = 0; i < _lines.length; i++) ...[
          _LineEditor(
            key: ObjectKey(_lines[i]),
            line: _lines[i],
            index: i,
            onChanged: () => setState(() {}),
            onRemove: () => _removeLine(i),
          ),
          const SizedBox(height: 8),
        ],
        _AddItemButton(
          label: l10n?.purchaseAddItem ?? 'Add item',
          onTap: _addItem,
        ),
        if (itemsError != null)
          Padding(
            padding: const EdgeInsets.only(left: 2, top: 6),
            child: Text(
              itemsError,
              style: TextStyle(fontSize: 12, color: palette.danger),
            ),
          ),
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
                CurrencyUtils.formatFull(totals.total),
                key: const Key('purchase-total'),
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
        const SizedBox(height: 12),
        RecordGroup(
          children: [
            RecordToggleRow(
              toggleKey: const Key('purchase-update-cost'),
              title: l10n?.purchaseUpdateCost ?? 'Update product cost price',
              subtitle:
                  l10n?.purchaseUpdateCostHint ??
                  "Products get this bill's unit cost as their cost price",
              value: _updateCost,
              onChanged: (v) => setState(() => _updateCost = v),
            ),
          ],
        ),

        // ── Bill ────────────────────────────────────────
        const SizedBox(height: 20),
        RecordGroup(
          children: [
            RecordValueRow(
              rowKey: const Key('purchase-date'),
              icon: AppIcons.calendar,
              label: l10n?.recordDate ?? 'Date',
              value: DateFormat('d MMM yyyy', locale).format(_date),
              onTap: _pickDate,
            ),
          ],
        ),
        const SizedBox(height: 14),
        RecordSectionLabel(l10n?.paymentMethod ?? 'Payment Method'),
        RecordChoiceChips<String>(
          keyPrefix: 'purchase-payment',
          expand: true,
          selected: _paymentType,
          onSelected: (v) => setState(() => _paymentType = v),
          choices: [
            RecordChoice('cash', l10n?.cash ?? 'Cash'),
            RecordChoice('online', l10n?.online ?? 'Online'),
          ],
        ),
        const SizedBox(height: 14),
        ...recordFieldPair(
          context,
          RecordTextField(
            label: l10n?.purchaseSupplierName ?? 'Supplier name',
            controller: _supplier,
            fieldKey: const Key('purchase-supplier'),
            hint: l10n?.optional ?? 'Optional',
            textCapitalization: TextCapitalization.words,
            maxLength: 80,
          ),
          RecordTextField(
            label: l10n?.purchaseSupplierPhone ?? 'Supplier phone',
            controller: _phone,
            hint: l10n?.optional ?? 'Optional',
            keyboardType: TextInputType.phone,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ]')),
            ],
            maxLength: 16,
          ),
        ),
        const SizedBox(height: 14),
        RecordTextField(
          label: l10n?.purchaseBillNumber ?? 'Bill number',
          controller: _bill,
          fieldKey: const Key('purchase-bill'),
          hint: l10n?.optional ?? 'Optional',
          maxLength: 40,
        ),
        const SizedBox(height: 14),
        RecordTextField(
          label: l10n?.notes ?? 'Notes',
          controller: _notes,
          hint: l10n?.optional ?? 'Optional',
          textCapitalization: TextCapitalization.sentences,
          maxLines: 3,
          maxLength: 300,
        ),
      ],
    );
  }
}

class _LineEditor extends StatelessWidget {
  final _Line line;
  final int index;
  final VoidCallback onChanged;
  final VoidCallback onRemove;

  const _LineEditor({
    super.key,
    required this.line,
    required this.index,
    required this.onChanged,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = AppLocalizations.of(context);
    final draft = line.draft;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 12),
      decoration: BoxDecoration(
        color: palette.fieldOnCard,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AppIcon(
                line.productId != null ? AppIcons.box : AppIcons.tag,
                size: 18,
                color: palette.textSecondary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  line.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: palette.textPrimary,
                  ),
                ),
              ),
              Semantics(
                button: true,
                label: l10n?.remove ?? 'Remove',
                excludeSemantics: true,
                child: GestureDetector(
                  key: Key('purchase-line-remove-$index'),
                  behavior: HitTestBehavior.opaque,
                  onTap: onRemove,
                  child: SizedBox(
                    width: 36,
                    height: 32,
                    child: AppIcon(
                      AppIcons.close,
                      size: 18,
                      color: palette.textTertiary,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: RecordTextField(
                    label: line.unit != null
                        ? '${l10n?.quantity ?? 'Quantity'} (${line.unit})'
                        : l10n?.quantity ?? 'Quantity',
                    controller: line.qty,
                    fieldKey: Key('purchase-line-qty-$index'),
                    hint: '0',
                    fill: palette.card,
                    keyboardType: recordDecimalKeyboard,
                    inputFormatters: recordDecimalFormatters,
                    maxLength: 10,
                    onChanged: (_) => onChanged(),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: RecordTextField(
                    label: l10n?.unitCost ?? 'Unit cost',
                    controller: line.cost,
                    fieldKey: Key('purchase-line-cost-$index'),
                    hint: '0',
                    prefixText: CurrencyUtils.currencySymbol,
                    fill: palette.card,
                    keyboardType: recordDecimalKeyboard,
                    inputFormatters: recordDecimalFormatters,
                    maxLength: 12,
                    onChanged: (_) => onChanged(),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${formatRecordQty(draft.quantity)} × '
                    '${CurrencyUtils.formatFull(draft.unitCost)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: palette.textTertiary,
                    ),
                  ),
                ),
                Text(
                  CurrencyUtils.formatFull(draft.lineTotal),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AddItemButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _AddItemButton({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      button: true,
      child: GestureDetector(
        key: const Key('purchase-add-item'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 46,
          decoration: BoxDecoration(
            color: palette.tint(palette.card),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AppIcon(AppIcons.plus, size: 18, color: palette.accentInk),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: palette.accentInk,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
