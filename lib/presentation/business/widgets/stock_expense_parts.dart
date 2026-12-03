import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../../core/layout/adaptive.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/colors.dart';
import '../../common/bottom_dock.dart';

// Building blocks for the Purchases and Expenses pages and their sheets
// (same look as the Products sheets; that folder keeps its own copies).

/// Quantities without trailing zeros: "12", "0.5", "1,250".
String formatRecordQty(double qty) =>
    NumberFormat('#,##0.##', 'en_US').format(qty);

/// A number as text for an editable field: no grouping, "" for 0.
String fieldNumber(double value) =>
    value == 0 ? '' : NumberFormat('0.##', 'en_US').format(value);

/// Digits and one decimal point.
final List<TextInputFormatter> recordDecimalFormatters = [
  FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
];

const TextInputType recordDecimalKeyboard = TextInputType.numberWithOptions(
  decimal: true,
);

/// Card-coloured bottom sheet: grabber, title, scrolling body and an
/// optional docked primary button. Keyboard-safe.
class RecordSheetFrame extends StatelessWidget {
  final String title;
  final List<Widget> children;
  final String? primaryLabel;
  final VoidCallback? onPrimary;
  final Key? primaryKey;

  /// Below the primary button (e.g. a delete action in edit mode).
  final Widget? footer;

  const RecordSheetFrame({
    super.key,
    required this.title,
    required this.children,
    this.primaryLabel,
    this.onPrimary,
    this.primaryKey,
    this.footer,
  });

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
    final maxHeight = (media.size.height * 0.92 - keyboard).clamp(
      240.0,
      double.infinity,
    );
    final hasDock = primaryLabel != null || footer != null;

    return DockScope(child: Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        // The sheet spans the screen; its content stays readable on tablets.
        child: TabletReadable(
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
                  ],
                ),
              ),
              Flexible(
                child: DockScrollArea(child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    0,
                    16,
                    hasDock ? 16 : 16 + media.padding.bottom,
                  ),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: children,
                  ),
                )),
              ),
              if (hasDock)
                BottomDock(
                  sheet: true,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (primaryLabel != null)
                        RecordPrimaryButton(
                          key: primaryKey,
                          label: primaryLabel!,
                          onTap: onPrimary ?? () {},
                        ),
                      if (primaryLabel != null && footer != null)
                        const SizedBox(height: 8),
                      ?footer,
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    ));
  }
}

/// Two fields side by side on tablets (top-aligned); on phones they stay
/// stacked with [gap] between them. Spread into a column's children.
List<Widget> recordFieldPair(
  BuildContext context,
  Widget first,
  Widget second, {
  double gap = 14,
}) {
  if (!Adaptive.isTablet(context)) {
    return [first, SizedBox(height: gap), second];
  }
  return [
    Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: first),
        const SizedBox(width: 12),
        Expanded(child: second),
      ],
    ),
  ];
}

class RecordPrimaryButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final bool destructive;

  const RecordPrimaryButton({
    super.key,
    required this.label,
    required this.onTap,
    this.destructive = false,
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
            color: destructive ? palette.dangerDeep : palette.accentDeep,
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

/// Text-only destructive action (e.g. "Delete" under the save button).
class RecordDangerTextButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const RecordDangerTextButton({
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
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 44,
          alignment: Alignment.center,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppIcon(AppIcons.trash, size: 18, color: palette.danger),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: palette.danger,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Small textSecondary label above a group, with optional trailing text.
class RecordSectionLabel extends StatelessWidget {
  final String text;
  final String? trailing;

  const RecordSectionLabel(this.text, {super.key, this.trailing});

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

/// Borderless field on the field shade, with a label above and an optional
/// error line below. [label] may be null for compact inline fields.
class RecordTextField extends StatelessWidget {
  final String? label;
  final TextEditingController controller;
  final String hint;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onChanged;
  final String? prefixText;
  final String? error;
  final bool strong;
  final bool autofocus;
  final int? maxLength;
  final int maxLines;
  final TextCapitalization textCapitalization;
  final Key? fieldKey;
  final Color? fill;

  const RecordTextField({
    super.key,
    this.label,
    required this.controller,
    required this.hint,
    this.keyboardType,
    this.inputFormatters,
    this.onChanged,
    this.prefixText,
    this.error,
    this.strong = false,
    this.autofocus = false,
    this.maxLength,
    this.maxLines = 1,
    this.textCapitalization = TextCapitalization.none,
    this.fieldKey,
    this.fill,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final base = fill ?? palette.fieldOnCard;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null) RecordSectionLabel(label!),
        Container(
          constraints: const BoxConstraints(minHeight: 46),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: error != null
                ? palette.statusFill(palette.danger, base)
                : base,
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
            autofocus: autofocus,
            onChanged: onChanged,
            minLines: 1,
            maxLines: maxLines,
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
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(left: 2, top: 6),
            child: Text(
              error!,
              style: TextStyle(fontSize: 12, color: palette.danger),
            ),
          ),
      ],
    );
  }
}

/// Rows inside one fieldOnCard group, separated by full-width dividers.
class RecordGroup extends StatelessWidget {
  final List<Widget> children;

  const RecordGroup({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      decoration: BoxDecoration(
        color: palette.fieldOnCard,
        borderRadius: BorderRadius.circular(14),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) Container(height: 1, color: palette.separator),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// Tappable row with an icon, a label and a value, ending in a chevron.
class RecordValueRow extends StatelessWidget {
  final AppIconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;
  final Key? rowKey;

  const RecordValueRow({
    super.key,
    required this.icon,
    required this.label,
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
          constraints: const BoxConstraints(minHeight: 50),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              AppIcon(icon, size: 20, color: palette.textSecondary),
              const SizedBox(width: 12),
              Text(
                label,
                style: TextStyle(fontSize: 15, color: palette.textSecondary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: palette.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              AppIcon(
                AppIcons.chevronRight,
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

/// A row with a title (and optional hint) and an on/off toggle.
class RecordToggleRow extends StatelessWidget {
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  final Key? toggleKey;

  const RecordToggleRow({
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
              AnimatedContainer(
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
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One option of [RecordChoiceChips].
class RecordChoice<T> {
  final T value;
  final String label;
  final AppIconData? icon;

  const RecordChoice(this.value, this.label, {this.icon});
}

/// Single-select chips (payment type, expense category). With [expand] the
/// chips share one row equally; otherwise they wrap.
class RecordChoiceChips<T> extends StatelessWidget {
  final List<RecordChoice<T>> choices;
  final T selected;
  final ValueChanged<T> onSelected;
  final bool expand;
  final String keyPrefix;

  const RecordChoiceChips({
    super.key,
    required this.choices,
    required this.selected,
    required this.onSelected,
    this.expand = false,
    this.keyPrefix = 'choice',
  });

  Widget _chip(BuildContext context, RecordChoice<T> c) {
    final palette = context.palette;
    final on = c.value == selected;
    final fg = on ? palette.accentInk : palette.textSecondary;
    return Semantics(
      button: true,
      selected: on,
      child: GestureDetector(
        key: Key('$keyPrefix-${c.value}'),
        behavior: HitTestBehavior.opaque,
        onTap: () => onSelected(c.value),
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: on ? palette.tint(palette.fieldOnCard) : palette.fieldOnCard,
            borderRadius: BorderRadius.circular(11),
          ),
          child: Row(
            mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (c.icon != null) ...[
                AppIcon(c.icon!, size: 17, color: fg),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  c.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: fg,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (expand) {
      return Row(
        children: [
          for (var i = 0; i < choices.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(child: _chip(context, choices[i])),
          ],
        ],
      );
    }
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [for (final c in choices) _chip(context, c)],
    );
  }
}

/// Confirm dialog in the palette, no overlay on its buttons.
Future<bool> showRecordConfirmDialog(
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
          key: const Key('record-delete-confirm'),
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
