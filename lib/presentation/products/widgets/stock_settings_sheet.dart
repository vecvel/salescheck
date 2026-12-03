import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/layout/adaptive.dart';
import '../../../l10n/gen_l10n/app_localizations.dart';
import '../bloc/products_bloc.dart';
import 'product_sheet_parts.dart';

/// App-wide stock defaults. Every change is saved through [ProductsBloc] as
/// it is made; Done closes the sheet.
class StockSettingsSheet extends StatefulWidget {
  const StockSettingsSheet({super.key});

  /// Opens the sheet with the [ProductsBloc] found above [context].
  static Future<void> show(BuildContext context) {
    final bloc = context.read<ProductsBloc>();
    return ProductSheetFrame.show<void>(
      context,
      (_) => BlocProvider.value(
        value: bloc,
        child: const StockSettingsSheet(),
      ),
    );
  }

  @override
  State<StockSettingsSheet> createState() => _StockSettingsSheetState();
}

class _StockSettingsSheetState extends State<StockSettingsSheet> {
  late StockSettings _settings;
  late final TextEditingController _lowController;
  late final TextEditingController _reserveController;

  @override
  void initState() {
    super.initState();
    _settings = context.read<ProductsBloc>().state.settings;
    _lowController =
        TextEditingController(text: fieldQty(_settings.defaultLowThreshold));
    _reserveController =
        TextEditingController(text: fieldQty(_settings.defaultReserve));
  }

  @override
  void dispose() {
    _lowController.dispose();
    _reserveController.dispose();
    super.dispose();
  }

  void _commit(StockSettings next) {
    if (next == _settings) return;
    setState(() => _settings = next);
    context.read<ProductsBloc>().add(ProductsUpdateSettings(next));
  }

  void _done() {
    // Fields left empty fall back to 0 so what is shown is what is saved.
    final low = parseNumber(_lowController.text) ?? 0;
    final reserve = parseNumber(_reserveController.text) ?? 0;
    _commit(_settings.copyWith(
      defaultLowThreshold: low,
      defaultReserve: reserve,
    ));
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final rule = _settings.resolvedDefaultRule;
    final low = ProductTextField(
      fieldKey: const Key('stock-settings-low'),
      label: l10n?.defaultLowStock ?? 'Default low-stock alert',
      controller: _lowController,
      hint: '0',
      keyboardType: decimalKeyboard,
      inputFormatters: decimalFormatters,
      onChanged: (v) {
        final value = parseNumber(v);
        if (value != null) {
          _commit(_settings.copyWith(defaultLowThreshold: value));
        }
      },
    );
    final reserve = ProductTextField(
      fieldKey: const Key('stock-settings-reserve'),
      label: l10n?.defaultReserve ?? 'Default reserve',
      controller: _reserveController,
      hint: '0',
      helper: l10n?.reserveHint ?? "Units that can't be sold when blocking",
      keyboardType: decimalKeyboard,
      inputFormatters: decimalFormatters,
      onChanged: (v) {
        final value = parseNumber(v);
        if (value != null) {
          _commit(_settings.copyWith(defaultReserve: value));
        }
      },
    );

    return ProductSheetFrame(
      title: l10n?.stockSettings ?? 'Stock settings',
      primaryLabel: l10n?.done ?? 'Done',
      onPrimary: _done,
      children: [
        ProductSectionLabel(l10n?.whenStockRunsOut ?? 'When stock runs out'),
        ProductOptionGroup(children: [
          ProductOptionRow(
            rowKey: const Key('stock-settings-rule-allow'),
            title: l10n?.ruleAllow ?? 'Warn and allow',
            subtitle: l10n?.ruleAllowHint ??
                'Record the sale; stock can go below zero',
            selected: rule == OutOfStockRule.allow,
            onTap: () =>
                _commit(_settings.copyWith(defaultRule: OutOfStockRule.allow)),
          ),
          ProductOptionRow(
            rowKey: const Key('stock-settings-rule-block'),
            title: l10n?.ruleBlock ?? 'Block sale',
            subtitle:
                l10n?.ruleBlockHint ?? "Stop sales beyond what's in stock",
            selected: rule == OutOfStockRule.block,
            onTap: () =>
                _commit(_settings.copyWith(defaultRule: OutOfStockRule.block)),
          ),
        ]),
        const SizedBox(height: 16),
        // Tablets: the two defaults side by side.
        if (Adaptive.isTablet(context))
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: low),
              const SizedBox(width: 10),
              Expanded(
                child: rule == OutOfStockRule.block
                    ? reserve
                    : const SizedBox.shrink(),
              ),
            ],
          )
        else ...[
          low,
          if (rule == OutOfStockRule.block) ...[
            const SizedBox(height: 12),
            reserve,
          ],
        ],
        const SizedBox(height: 16),
        ProductOptionGroup(children: [
          ProductToggleRow(
            toggleKey: const Key('stock-settings-home-card'),
            title: l10n?.showLowStockOnHome ?? 'Show low-stock card on Home',
            value: _settings.showLowStockOnHome,
            onChanged: (v) =>
                _commit(_settings.copyWith(showLowStockOnHome: v)),
          ),
          ProductToggleRow(
            toggleKey: const Key('stock-settings-track-default'),
            title: l10n?.trackStockByDefault ?? 'New products track stock',
            value: _settings.trackStockByDefault,
            onChanged: (v) =>
                _commit(_settings.copyWith(trackStockByDefault: v)),
          ),
        ]),
      ],
    );
  }
}
