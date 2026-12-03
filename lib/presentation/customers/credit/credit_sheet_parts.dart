import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_icons.dart';
import '../../../core/theme/colors.dart';
import '../widgets/customer_form_parts.dart';
import '../../common/bottom_dock.dart';

// Building blocks of the credit sheets (receive payment). They follow the
// product sheets' look; they only serve lib/presentation/customers/credit/**
// and the credit section.

/// Digits and one decimal point, so values are never negative.
final List<TextInputFormatter> creditDecimalFormatters = [
  FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
];

const TextInputType creditDecimalKeyboard = TextInputType.numberWithOptions(
  decimal: true,
);

/// An amount for an editable field: "1250", "99.5", "0.25" (no grouping).
String creditFieldAmount(double v) {
  final fixed = v.toStringAsFixed(2);
  return fixed.replaceFirst(RegExp(r'\.?0+$'), '');
}

/// Card-coloured bottom sheet: grabber, title, scrolling body and a docked
/// primary button. Keyboard-safe.
class CreditSheetFrame extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<Widget> children;
  final String primaryLabel;
  final VoidCallback onPrimary;
  final Key? primaryKey;

  const CreditSheetFrame({
    super.key,
    required this.title,
    this.subtitle,
    required this.children,
    required this.primaryLabel,
    required this.onPrimary,
    this.primaryKey,
  });

  static Future<T?> show<T>(BuildContext context, WidgetBuilder builder) {
    return showModalBottomSheet<T>(
      useRootNavigator: true,
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.palette.card,
      elevation: 0,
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
    final maxHeight = (media.size.height * 0.92 - keyboard).clamp(
      240.0,
      double.infinity,
    );

    return DockScope(child: Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: CustomerSheetWidth(
          maxWidth: CustomerSheetWidth.compact,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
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
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: palette.warning,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Flexible(
                child: DockScrollArea(child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: children,
                  ),
                )),
              ),
              BottomDock(
                sheet: true,
                child: CreditPrimaryButton(
                  key: primaryKey,
                  label: primaryLabel,
                  onTap: onPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    ));
  }
}

class CreditPrimaryButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final AppIconData? icon;

  const CreditPrimaryButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 48,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: palette.accentDeep,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                AppIcon(icon!, size: 18, color: palette.onAccent),
                const SizedBox(width: 8),
              ],
              Flexible(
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
            ],
          ),
        ),
      ),
    );
  }
}

/// Small grey label above a field or group.
class CreditFieldLabel extends StatelessWidget {
  final String text;

  const CreditFieldLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 2, bottom: 6),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 12, color: context.palette.textSecondary),
      ),
    );
  }
}

/// Borderless field on the card's field shade, with a label above and an
/// optional error or helper line below.
class CreditTextField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final String hint;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onChanged;
  final String? prefixText;
  final String? error;
  final String? helper;
  final bool strong;
  final int? maxLength;
  final TextCapitalization textCapitalization;
  final Key? fieldKey;

  const CreditTextField({
    super.key,
    required this.label,
    required this.controller,
    required this.hint,
    this.keyboardType,
    this.inputFormatters,
    this.onChanged,
    this.prefixText,
    this.error,
    this.helper,
    this.strong = false,
    this.maxLength,
    this.textCapitalization = TextCapitalization.none,
    this.fieldKey,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final below = error ?? helper;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        CreditFieldLabel(label),
        Container(
          height: 46,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: error != null
                ? palette.statusFill(palette.danger, palette.fieldOnCard)
                : palette.fieldOnCard,
            borderRadius: BorderRadius.circular(12),
          ),
          child: TextField(
            key: fieldKey,
            controller: controller,
            keyboardType: keyboardType,
            inputFormatters: [
              ...?inputFormatters,
              if (maxLength != null)
                LengthLimitingTextInputFormatter(maxLength),
            ],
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
        if (below != null)
          Padding(
            padding: const EdgeInsets.only(left: 2, top: 6),
            child: Text(
              below,
              style: TextStyle(
                fontSize: 12,
                height: 1.35,
                color: error != null ? palette.danger : palette.textTertiary,
              ),
            ),
          ),
      ],
    );
  }
}

/// Two or more equal-width choice chips (e.g. Cash / Online). Selection
/// changes colour only.
class CreditChoiceChips<T> extends StatelessWidget {
  final List<(T, String, AppIconData)> options;
  final T selected;
  final ValueChanged<T> onSelected;
  final String keyPrefix;

  const CreditChoiceChips({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelected,
    this.keyPrefix = 'credit-choice',
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Row(
      children: [
        for (var i = 0; i < options.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: Semantics(
              button: true,
              selected: options[i].$1 == selected,
              child: GestureDetector(
                key: Key('$keyPrefix-${options[i].$1}'),
                behavior: HitTestBehavior.opaque,
                onTap: () => onSelected(options[i].$1),
                child: Container(
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: options[i].$1 == selected
                        ? palette.tint(palette.fieldOnCard)
                        : palette.fieldOnCard,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      AppIcon(
                        options[i].$3,
                        size: 18,
                        color: options[i].$1 == selected
                            ? palette.accentInk
                            : palette.textSecondary,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          options[i].$2,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: options[i].$1 == selected
                                ? palette.accentInk
                                : palette.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// A tappable field-shaded row showing a value (e.g. the payment date).
class CreditValueRow extends StatelessWidget {
  final AppIconData icon;
  final String value;
  final VoidCallback onTap;
  final Key? rowKey;

  const CreditValueRow({
    super.key,
    required this.icon,
    required this.value,
    required this.onTap,
    this.rowKey,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      button: true,
      child: GestureDetector(
        key: rowKey,
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: palette.fieldOnCard,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              AppIcon(icon, size: 18, color: palette.textSecondary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: palette.textPrimary,
                  ),
                ),
              ),
              AppIcon(
                AppIcons.chevronDown,
                size: 18,
                color: palette.textTertiary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Confirm dialog in the palette, no overlay on its buttons.
Future<bool> showCreditConfirmDialog(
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
          key: const Key('credit-confirm'),
          style: noOverlay,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(
            confirmLabel,
            style: TextStyle(
              color: palette.danger,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );
  return result ?? false;
}
