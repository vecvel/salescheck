import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../../core/layout/adaptive.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/colors.dart';
import '../../common/bottom_dock.dart';

// Building blocks shared by the Products tab and its bottom sheets. They only
// serve lib/presentation/products/**; other folders keep their own copies.

/// Quantities are doubles (0.5 kg): "12", "0.5", "1,250", "-3".
String formatQty(double qty) {
  final text = NumberFormat('#,##0.##', 'en_US').format(qty.abs());
  return qty < 0 && text != '0' ? '-$text' : text;
}

/// A quantity as text for an editable field: no grouping, "" for null.
String fieldQty(double? qty) =>
    qty == null ? '' : NumberFormat('0.##', 'en_US').format(qty);

/// Empty or unparsable ("." alone) → null.
double? parseNumber(String text) {
  final t = text.trim();
  if (t.isEmpty || t == '.') return null;
  return double.tryParse(t);
}

/// Digits and one decimal point, so values are never negative.
final List<TextInputFormatter> decimalFormatters = [
  FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
];

const TextInputType decimalKeyboard =
    TextInputType.numberWithOptions(decimal: true);

/// Card-coloured bottom sheet: grabber, title, scrolling body and an
/// optional docked primary button. Keyboard-safe.
class ProductSheetFrame extends StatelessWidget {
  final String title;
  final List<Widget> children;
  final String? primaryLabel;
  final VoidCallback? onPrimary;

  /// Shown in a split view's pane instead of a sheet: fills the pane, no
  /// drag handle.
  final bool embedded;

  const ProductSheetFrame({
    super.key,
    required this.title,
    required this.children,
    this.primaryLabel,
    this.onPrimary,
    this.embedded = false,
  });

  /// Opens [child] in a modal sheet styled for the palette.
  static Future<T?> show<T>(BuildContext context, WidgetBuilder builder) {
    return showModalBottomSheet<T>(
      useRootNavigator: true,
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.palette.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: builder,
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final media = MediaQuery.of(context);
    final keyboard = media.viewInsets.bottom;
    final maxHeight =
        (media.size.height * 0.92 - keyboard).clamp(240.0, double.infinity);
    // Tablets: the sheet spans the screen but its content stays readable.
    final tablet = Adaptive.isTablet(context);
    Widget readable(Widget child) =>
        tablet ? ReadableWidth(child: child) : child;

    return DockScope(child: Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: embedded ? double.infinity : maxHeight,
        ),
        child: Column(
          mainAxisSize: embedded ? MainAxisSize.max : MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: readable(Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!embedded)
                    Center(
                    child: Container(
                      width: 36,
                      height: 5,
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                        color: palette.fieldOnPage,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                      color: palette.textPrimary,
                    ),
                  ),
                ],
              )),
            ),
            Flexible(
              fit: embedded ? FlexFit.tight : FlexFit.loose,
              child: DockScrollArea(child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: readable(Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children,
                )),
              )),
            ),
            if (primaryLabel != null)
              BottomDock(
                sheet: true,
                child: readable(ProductPrimaryButton(
                  label: primaryLabel!,
                  onTap: onPrimary ?? () {},
                )),
              ),
          ],
        ),
      ),
    ));
  }
}

class ProductPrimaryButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const ProductPrimaryButton({
    super.key,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      button: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: palette.accentDeep,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: palette.onAccent,
            ),
          ),
        ),
      ),
    );
  }
}

/// Small textTertiary label above a group.
class ProductSectionLabel extends StatelessWidget {
  final String text;
  final String? trailing;

  const ProductSectionLabel(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.only(left: 2, bottom: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: palette.textSecondary),
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                trailing!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: palette.textTertiary),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Borderless text field on the field shade of a card-coloured container,
/// with a label above and an optional error or helper line below.
class ProductTextField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final String hint;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onChanged;
  final String? prefixText;
  final String? suffixText;
  final String? error;
  final String? helper;
  final bool strong;
  final bool autofocus;
  final int? maxLength;
  final TextCapitalization textCapitalization;
  final Key? fieldKey;

  /// Shown inside the field, after the text (e.g. a scan button).
  final Widget? trailing;

  const ProductTextField({
    super.key,
    required this.label,
    required this.controller,
    required this.hint,
    this.keyboardType,
    this.inputFormatters,
    this.onChanged,
    this.prefixText,
    this.suffixText,
    this.error,
    this.helper,
    this.strong = false,
    this.autofocus = false,
    this.maxLength,
    this.textCapitalization = TextCapitalization.none,
    this.fieldKey,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final affixStyle = TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.w500,
      color: palette.textTertiary,
    );
    final below = error ?? helper;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ProductSectionLabel(label),
        Container(
          height: 46,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: error != null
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
                  keyboardType: keyboardType,
                  inputFormatters: [
                    ...?inputFormatters,
                    if (maxLength != null)
                      LengthLimitingTextInputFormatter(maxLength),
                  ],
                  autofocus: autofocus,
                  onChanged: onChanged,
                  textCapitalization: textCapitalization,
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

/// Rows inside one fieldOnCard group, separated by full-width dividers.
class ProductOptionGroup extends StatelessWidget {
  final List<Widget> children;

  const ProductOptionGroup({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) rows.add(Container(height: 1, color: palette.separator));
      rows.add(children[i]);
    }
    return Container(
      decoration: BoxDecoration(
        color: palette.fieldOnCard,
        borderRadius: BorderRadius.circular(14),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(mainAxisSize: MainAxisSize.min, children: rows),
    );
  }
}

/// A selectable row: optional icon, title, hint (may wrap to two lines),
/// check when selected. Selection changes colour only.
class ProductOptionRow extends StatelessWidget {
  final AppIconData? icon;
  final String title;
  final String? subtitle;
  final bool selected;
  final VoidCallback onTap;
  final Key? rowKey;

  const ProductOptionRow({
    super.key,
    this.icon,
    required this.title,
    this.subtitle,
    required this.selected,
    required this.onTap,
    this.rowKey,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final fg = selected ? palette.accentInk : palette.textPrimary;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        key: rowKey,
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 52),
          color: selected ? palette.tint(palette.fieldOnCard) : null,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            children: [
              if (icon != null) ...[
                AppIcon(
                  icon!,
                  size: 20,
                  color: selected ? palette.accentInk : palette.textSecondary,
                ),
                const SizedBox(width: 12),
              ],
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
                        maxLines: 2,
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
              const SizedBox(width: 10),
              SizedBox(
                width: 20,
                child: selected
                    ? AppIcon(AppIcons.check, size: 20, color: palette.accentInk)
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A row with a title (and optional hint) and an on/off toggle.
class ProductToggleRow extends StatelessWidget {
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  final Key? toggleKey;

  const ProductToggleRow({
    super.key,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
    this.toggleKey,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      toggled: value,
      button: true,
      label: title,
      excludeSemantics: true,
      child: GestureDetector(
        key: toggleKey,
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(!value),
        child: Container(
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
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
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        maxLines: 2,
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
              const SizedBox(width: 12),
              ProductToggle(value: value),
            ],
          ),
        ),
      ),
    );
  }
}

/// Visual-only switch (no ripple or overlay); the row handles taps.
class ProductToggle extends StatelessWidget {
  final bool value;

  const ProductToggle({super.key, required this.value});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOut,
      width: 48,
      height: 28,
      padding: const EdgeInsets.all(3),
      alignment: value ? Alignment.centerRight : Alignment.centerLeft,
      decoration: BoxDecoration(
        color: value
            ? palette.accentDeep
            : Color.alphaBlend(
                palette.textTertiary.withValues(alpha: 0.35),
                palette.fieldOnCard,
              ),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(
          color: palette.onAccent,
          borderRadius: BorderRadius.circular(11),
        ),
      ),
    );
  }
}

/// Small square button (stepper − / +). Dimmed when [onTap] is null.
class ProductStepButton extends StatelessWidget {
  final AppIconData icon;
  final VoidCallback? onTap;
  final String semanticLabel;
  final Key? buttonKey;

  const ProductStepButton({
    super.key,
    required this.icon,
    required this.onTap,
    required this.semanticLabel,
    this.buttonKey,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final enabled = onTap != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: semanticLabel,
      excludeSemantics: true,
      child: GestureDetector(
        key: buttonKey,
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: palette.card,
            borderRadius: BorderRadius.circular(12),
          ),
          child: AppIcon(
            icon,
            size: 20,
            color: enabled ? palette.textPrimary : palette.textTertiary,
          ),
        ),
      ),
    );
  }
}

/// Confirm dialog in the palette, no overlay on its buttons.
Future<bool> showProductConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String cancelLabel,
  required String confirmLabel,
}) async {
  final palette = context.palette;
  final noOverlay = TextButton.styleFrom(
    overlayColor: Colors.transparent,
    splashFactory: NoSplash.splashFactory,
    minimumSize: const Size(64, 44),
  );
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: palette.card,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: palette.textPrimary,
          letterSpacing: -0.3,
        ),
      ),
      content: Text(
        message,
        style: TextStyle(color: palette.textSecondary, fontSize: 14),
      ),
      actions: [
        TextButton(
          style: noOverlay,
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(
            cancelLabel,
            style: TextStyle(
              color: palette.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        TextButton(
          key: const Key('product-delete-confirm'),
          style: noOverlay,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(
            confirmLabel,
            style: TextStyle(color: palette.danger, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
  return result ?? false;
}
