import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/layout/adaptive.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/colors.dart';
import '../../../core/utils/gst.dart';
import '../../../l10n/gen_l10n/app_localizations.dart';
import '../../products/widgets/product_sheet_parts.dart';

// Inputs for the customer form and the customer picker, in the same style
// as the product sheets (borderless fields on the card's field shade).

/// Bottom sheet content on tablets: centred and capped at [maxWidth] while
/// the sheet itself stays full width. Phones get [child] unchanged.
class CustomerSheetWidth extends StatelessWidget {
  final Widget child;
  final double maxWidth;

  const CustomerSheetWidth({
    super.key,
    required this.child,
    this.maxWidth = Adaptive.readableWidth,
  });

  /// For short sheets (pickers, a payment).
  static const double compact = 560;

  @override
  Widget build(BuildContext context) {
    if (!Adaptive.isTablet(context)) return child;
    // heightFactor keeps the sheet as tall as its content.
    return Align(
      alignment: Alignment.topCenter,
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}

/// Label above, field on fieldOnCard, error or helper line below. Grows to
/// [maxLines] for longer text such as notes.
class CustomerTextField extends StatelessWidget {
  final String? label;
  final TextEditingController controller;
  final String hint;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onChanged;
  final String? prefixText;
  final String? error;
  final String? helper;
  final int? maxLength;
  final int maxLines;
  final bool autofocus;
  final TextCapitalization textCapitalization;
  final TextAlign textAlign;
  final Key? fieldKey;
  final Widget? trailing;

  /// Error shading without an error line (the caller shows the message).
  final bool errorFill;

  const CustomerTextField({
    super.key,
    this.label,
    required this.controller,
    required this.hint,
    this.keyboardType,
    this.inputFormatters,
    this.onChanged,
    this.prefixText,
    this.error,
    this.helper,
    this.maxLength,
    this.maxLines = 1,
    this.autofocus = false,
    this.textCapitalization = TextCapitalization.none,
    this.textAlign = TextAlign.start,
    this.fieldKey,
    this.trailing,
    this.errorFill = false,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final below = error ?? helper;
    final multiline = maxLines > 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null) ProductSectionLabel(label!),
        Container(
          constraints: const BoxConstraints(minHeight: 46),
          alignment: multiline ? Alignment.topLeft : Alignment.center,
          decoration: BoxDecoration(
            color: error != null || errorFill
                ? palette.statusFill(palette.danger, palette.fieldOnCard)
                : palette.fieldOnCard,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  key: fieldKey,
                  controller: controller,
                  keyboardType: multiline
                      ? TextInputType.multiline
                      : keyboardType,
                  inputFormatters: [
                    ...?inputFormatters,
                    if (maxLength != null)
                      LengthLimitingTextInputFormatter(maxLength),
                  ],
                  maxLines: maxLines,
                  minLines: multiline ? 2 : null,
                  autofocus: autofocus,
                  onChanged: onChanged,
                  textCapitalization: textCapitalization,
                  textAlign: textAlign,
                  textAlignVertical: TextAlignVertical.center,
                  cursorColor: palette.accentInk,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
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
                    prefixStyle: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: palette.textTertiary,
                    ),
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    errorBorder: InputBorder.none,
                    focusedErrorBorder: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 13,
                    ),
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
        ),
        if (below != null)
          Padding(
            padding: const EdgeInsets.only(left: 2, top: 6),
            child: Text(
              below,
              style: TextStyle(
                fontSize: 12,
                color: error != null ? palette.danger : palette.textTertiary,
              ),
            ),
          ),
      ],
    );
  }
}

/// Country code (narrow) and phone number side by side under one label.
class CustomerPhoneField extends StatelessWidget {
  final String label;
  final TextEditingController countryCodeController;
  final TextEditingController phoneController;
  final String hint;
  final String? error;
  final ValueChanged<String>? onChanged;
  final bool autofocus;
  final Key? fieldKey;

  /// Shown at the end of the error line (e.g. "Open existing").
  final Widget? errorAction;

  const CustomerPhoneField({
    super.key,
    required this.label,
    required this.countryCodeController,
    required this.phoneController,
    required this.hint,
    this.error,
    this.onChanged,
    this.autofocus = false,
    this.fieldKey,
    this.errorAction,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ProductSectionLabel(label),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 72,
              child: CustomerTextField(
                fieldKey: fieldKey == null
                    ? null
                    : Key('${_keyName(fieldKey!)}-cc'),
                controller: countryCodeController,
                hint: '+91',
                keyboardType: TextInputType.phone,
                textAlign: TextAlign.center,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9+]')),
                ],
                maxLength: 5,
                onChanged: onChanged,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: CustomerTextField(
                fieldKey: fieldKey,
                controller: phoneController,
                hint: hint,
                keyboardType: TextInputType.phone,
                autofocus: autofocus,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9 ]')),
                ],
                maxLength: 16,
                onChanged: onChanged,
                errorFill: error != null,
              ),
            ),
          ],
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(left: 2, top: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Text(
                    error!,
                    style: TextStyle(fontSize: 12, color: palette.danger),
                  ),
                ),
                if (errorAction != null) ...[
                  const SizedBox(width: 8),
                  errorAction!,
                ],
              ],
            ),
          ),
      ],
    );
  }

  static String _keyName(Key key) =>
      key is ValueKey<String> ? key.value : key.toString();
}

/// Two-option switch (Individual | Business). The selected half takes the
/// accent tint; no animation or press effect.
class CustomerSegmented extends StatelessWidget {
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelected;
  final String keyPrefix;

  const CustomerSegmented({
    super.key,
    required this.labels,
    required this.selected,
    required this.onSelected,
    this.keyPrefix = 'segment',
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      height: 44,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: palette.fieldOnCard,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: Semantics(
                button: true,
                selected: i == selected,
                child: GestureDetector(
                  key: Key('$keyPrefix-$i'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onSelected(i),
                  child: Container(
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: i == selected ? palette.card : null,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Text(
                      labels[i],
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: i == selected
                            ? palette.accentInk
                            : palette.textTertiary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A field-shaped row that opens a picker: label above, value (or hint)
/// and a chevron.
class CustomerSelectField extends StatelessWidget {
  final String? label;
  final String? value;
  final String hint;
  final VoidCallback onTap;
  final Key? fieldKey;

  const CustomerSelectField({
    super.key,
    this.label,
    required this.value,
    required this.hint,
    required this.onTap,
    this.fieldKey,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final empty = value == null || value!.trim().isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null) ProductSectionLabel(label!),
        Semantics(
          button: true,
          label: label ?? hint,
          child: GestureDetector(
            key: fieldKey,
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: Container(
              height: 46,
              padding: const EdgeInsets.only(left: 14, right: 10),
              decoration: BoxDecoration(
                color: palette.fieldOnCard,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      empty ? hint : value!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: empty ? FontWeight.w400 : FontWeight.w500,
                        color: empty
                            ? palette.textTertiary
                            : palette.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  AppIcon(
                    AppIcons.chevronDown,
                    size: 18,
                    color: palette.textTertiary,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Picks a state or union territory (current GST codes only). Resolves to
/// the chosen [IndianState], or null when dismissed.
Future<IndianState?> showStatePicker(BuildContext context, {String? selected}) {
  return ProductSheetFrame.show<IndianState>(
    context,
    (_) => _StatePickerSheet(selected: selected),
  );
}

class _StatePickerSheet extends StatefulWidget {
  final String? selected;

  const _StatePickerSheet({this.selected});

  @override
  State<_StatePickerSheet> createState() => _StatePickerSheetState();
}

class _StatePickerSheetState extends State<_StatePickerSheet> {
  final TextEditingController _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final palette = context.palette;
    final q = _search.text.trim().toLowerCase();
    final selected = widget.selected?.trim().toLowerCase();
    final states = indianStates
        .where((s) => !s.legacy)
        .where(
          (s) => q.isEmpty || s.name.toLowerCase().contains(q) || s.code == q,
        )
        .toList();

    return CustomerSheetWidth(
      maxWidth: CustomerSheetWidth.compact,
      child: ProductSheetFrame(
        title: l10n?.selectState ?? 'Select state',
        children: [
          CustomerTextField(
            fieldKey: const Key('state-search'),
            controller: _search,
            hint: l10n?.searchStates ?? 'Search states...',
            onChanged: (_) => setState(() {}),
            trailing: Padding(
              padding: const EdgeInsets.only(right: 12),
              child: AppIcon(
                AppIcons.search,
                size: 19,
                color: palette.textTertiary,
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (states.isNotEmpty)
            ProductOptionGroup(
              children: [
                for (final s in states)
                  ProductOptionRow(
                    rowKey: Key('state-${s.code}'),
                    title: s.name,
                    selected: s.name.toLowerCase() == selected,
                    onTap: () => Navigator.of(context).pop(s),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
