import 'package:flutter/material.dart';

import '../../../core/layout/adaptive.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/colors.dart';
import '../../../l10n/gen_l10n/app_localizations.dart';
import '../../common/bottom_dock.dart';

// Building blocks for the Assistant's bottom sheets, in the same style as
// the Products sheets. They only serve lib/presentation/assistant/**.

/// Card-coloured bottom sheet: grabber, title, scrolling body and an
/// optional docked [footer]. Keyboard-safe.
class AssistantSheetFrame extends StatelessWidget {
  final String title;
  final List<Widget> children;
  final Widget? footer;

  const AssistantSheetFrame({
    super.key,
    required this.title,
    required this.children,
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
    if (!Adaptive.isTablet(context)) return _frame(context, 16);
    // Tablets: the sheet spans the screen; its content stays in a centred
    // readable column.
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return _frame(
          context,
          width > Adaptive.readableWidth + 32
              ? (width - Adaptive.readableWidth) / 2
              : 16,
        );
      },
    );
  }

  Widget _frame(BuildContext context, double side) {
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
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(side, 10, side, 12),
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
                padding: EdgeInsets.fromLTRB(side, 0, side, 16),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children,
                ),
              )),
            ),
            if (footer != null)
              BottomDock(
                sheet: true,
                left: side,
                right: side,
                child: footer!,
              ),
          ],
        ),
      ),
    ));
  }
}

/// Full-width button: accent fill when [primary], field shade otherwise.
/// Dimmed and inert while [onTap] is null.
class AssistantButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final bool primary;
  final Key? buttonKey;

  const AssistantButton({
    super.key,
    required this.label,
    required this.onTap,
    this.primary = true,
    this.buttonKey,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final enabled = onTap != null;
    final bg = primary ? palette.accentDeep : palette.fieldOnCard;
    final fg = primary ? palette.onAccent : palette.textPrimary;
    return Semantics(
      button: true,
      enabled: enabled,
      child: GestureDetector(
        key: buttonKey,
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Opacity(
          opacity: enabled ? 1 : 0.5,
          child: Container(
            height: 48,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(12),
            ),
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
        ),
      ),
    );
  }
}

/// Small label above a group.
class AssistantSectionLabel extends StatelessWidget {
  final String text;
  const AssistantSectionLabel(this.text, {super.key});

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

/// Borderless field on the field shade, label above, error or helper below.
class AssistantTextField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final String hint;
  final String? error;
  final String? helper;
  final bool obscure;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onChanged;
  final Widget? trailing;
  final Key? fieldKey;

  const AssistantTextField({
    super.key,
    required this.label,
    required this.controller,
    required this.hint,
    this.error,
    this.helper,
    this.obscure = false,
    this.keyboardType,
    this.onChanged,
    this.trailing,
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
        AssistantSectionLabel(label),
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
                  obscureText: obscure,
                  autocorrect: false,
                  enableSuggestions: !obscure,
                  keyboardType: keyboardType,
                  onChanged: onChanged,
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

/// A field-shaped row that opens a picker: label above, the value and a
/// down chevron. Read-only (no chevron) when [onTap] is null.
class AssistantSelectField extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback? onTap;
  final Key? fieldKey;

  const AssistantSelectField({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
    this.fieldKey,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        AssistantSectionLabel(label),
        Semantics(
          button: onTap != null,
          label: label,
          value: value,
          excludeSemantics: true,
          child: GestureDetector(
            key: fieldKey,
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: Container(
              height: 46,
              padding: const EdgeInsets.only(left: 14, right: 12),
              decoration: BoxDecoration(
                color: palette.fieldOnCard,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: onTap != null
                            ? palette.textPrimary
                            : palette.textSecondary,
                      ),
                    ),
                  ),
                  if (onTap != null) ...[
                    const SizedBox(width: 6),
                    AppIcon(
                      AppIcons.chevronDown,
                      size: 18,
                      color: palette.textTertiary,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Small text button that sits inside a field's right edge.
class AssistantFieldAction extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final Key? actionKey;

  const AssistantFieldAction({
    super.key,
    required this.label,
    required this.onTap,
    this.actionKey,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      button: true,
      enabled: onTap != null,
      child: GestureDetector(
        key: actionKey,
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: onTap != null ? palette.accentInk : palette.textTertiary,
            ),
          ),
        ),
      ),
    );
  }
}

/// Rows inside one field-shade group, separated by full-width dividers.
class AssistantOptionGroup extends StatelessWidget {
  final List<Widget> children;
  const AssistantOptionGroup({super.key, required this.children});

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

/// A selectable row: optional icon, title, hint, check when [selected],
/// and an optional [trailing] widget (e.g. an edit button).
class AssistantOptionRow extends StatelessWidget {
  final AppIconData? icon;
  final String title;
  final String? subtitle;
  final bool selected;
  final bool showCheck;
  final VoidCallback? onTap;
  final Widget? trailing;
  final Key? rowKey;

  const AssistantOptionRow({
    super.key,
    this.icon,
    required this.title,
    this.subtitle,
    this.selected = false,
    this.showCheck = true,
    required this.onTap,
    this.trailing,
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
              if (showCheck) ...[
                const SizedBox(width: 10),
                SizedBox(
                  width: 20,
                  child: selected
                      ? AppIcon(
                          AppIcons.check,
                          size: 20,
                          color: palette.accentInk,
                        )
                      : null,
                ),
              ],
              if (trailing != null) ...[const SizedBox(width: 6), trailing!],
            ],
          ),
        ),
      ),
    );
  }
}

/// A row with a title (and optional hint) and an on/off toggle.
class AssistantToggleRow extends StatelessWidget {
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  final Key? toggleKey;

  const AssistantToggleRow({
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

/// A two-button question in the app's dialog style. True when the
/// [confirmLabel] button was tapped; [danger] paints it red.
Future<bool> showAssistantConfirm(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  String? cancelLabel,
  bool danger = true,
  Key? confirmKey,
  Key? cancelKey,
}) async {
  final palette = context.palette;
  final l10n = AppLocalizations.of(context);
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
        ),
      ),
      content: Text(
        message,
        style: TextStyle(color: palette.textSecondary, fontSize: 14),
      ),
      actions: [
        TextButton(
          key: cancelKey,
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(
            cancelLabel ?? l10n?.cancel ?? 'Cancel',
            style: TextStyle(color: palette.textSecondary),
          ),
        ),
        TextButton(
          key: confirmKey,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(
            confirmLabel,
            style: TextStyle(
              color: danger ? palette.danger : palette.accentInk,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );
  return result == true;
}
