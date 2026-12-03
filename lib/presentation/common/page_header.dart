import 'package:flutter/material.dart';

import '../../core/layout/adaptive.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/colors.dart';
import 'split_pane.dart';

/// Title style shared by every inner screen's header.
TextStyle pageTitleStyle(BuildContext context) => TextStyle(
  fontSize: 18,
  fontWeight: FontWeight.w700,
  letterSpacing: -0.3,
  color: context.palette.textPrimary,
);

/// Header row of an inner screen: back button, title and actions.
///
/// [inset] is where the screen's content starts from each side (16 on
/// phones), so the header lines up with it ([Adaptive.headerPadding]). The
/// back button shows when there is a screen to go back to, so it is hidden
/// on the first page of a split view's pane.
class PageHeader extends StatelessWidget {
  final String title;
  final Key? titleKey;

  /// Replaces the back button (e.g. a close button while selecting).
  final Widget? leading;
  final Key? backKey;
  final Widget? trailing;
  final double inset;

  /// Right padding when the actions carry their own (text buttons).
  final double? rightInset;

  /// Overrides the automatic back button (shown when there is a screen to
  /// go back to).
  final bool? showBack;

  const PageHeader({
    super.key,
    required this.title,
    this.titleKey,
    this.leading,
    this.backKey,
    this.trailing,
    this.inset = 16,
    this.rightInset,
    this.showBack,
  });

  @override
  Widget build(BuildContext context) => MacWindowDrag(child: _content(context));

  Widget _content(BuildContext context) {
    final lead =
        leading ??
        ((showBack ?? Navigator.of(context).canPop())
            ? HeaderIconButton(
                key: backKey,
                icon: AppIcons.back,
                label: MaterialLocalizations.of(context).backButtonTooltip,
                onTap: () => Navigator.of(context).maybePop(),
              )
            : null);
    var padding = Adaptive.headerPadding(inset);
    if (lead == null) padding = padding.copyWith(left: inset);
    if (rightInset != null) padding = padding.copyWith(right: rightInset);
    // On the Mac a full-window page keeps the same space above its header as
    // at the window's right edge (there is no title bar above it).
    if (MacWindowInset.applies && !PaneWindow.isInCard(context)) {
      padding = padding.copyWith(top: 16);
    }
    return Padding(
      padding: padding,
      child: SizedBox(
        height: 44,
        child: Row(
          children: [
            if (lead != null) ...[lead, const SizedBox(width: 2)],
            Expanded(
              child: Text(
                title,
                key: titleKey,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: pageTitleStyle(context),
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

/// A 44-point plain icon button for headers (back, close).
class HeaderIconButton extends StatelessWidget {
  final AppIconData icon;
  final String label;
  final VoidCallback onTap;
  final double size;

  const HeaderIconButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.size = 28,
  });

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        width: 44,
        height: 44,
        child: AppIcon(icon, size: size, color: context.palette.textPrimary),
      ),
    ),
  );
}

/// The 44-point square button in screen headers (search, scan, filters,
/// chats). [selected] tints it while its panel is open; a null [onTap]
/// dims it.
class HeaderTile extends StatelessWidget {
  final AppIconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool selected;

  const HeaderTile({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.selected = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      enabled: onTap != null,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Opacity(
          opacity: onTap != null ? 1 : 0.4,
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: selected ? p.tint(p.page) : p.fieldOnPage,
              borderRadius: BorderRadius.circular(12),
            ),
            child: AppIcon(
              icon,
              size: 21,
              color: selected ? p.accentInk : p.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

/// Title row of a tab screen (Home, Products, Customers, Analytics,
/// Settings): a large title, optionally after a [leading] mark, and the
/// screen's header buttons. [inset] is where the content starts, so every
/// tab's title sits at the same place.
class TabHeader extends StatelessWidget {
  final String title;
  final Widget? leading;
  final List<Widget> actions;
  final double inset;

  const TabHeader({
    super.key,
    required this.title,
    this.leading,
    this.actions = const [],
    this.inset = 16,
  });

  @override
  Widget build(BuildContext context) => MacWindowDrag(child: _content(context));

  Widget _content(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      leading != null ? inset : inset + 4,
      // On the Mac the same space above the header as at the right edge.
      MacWindowInset.applies ? 16 : 8,
      inset,
      12,
    ),
    child: SizedBox(
      height: 44,
      child: Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 8)],
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.4,
                color: context.palette.textPrimary,
              ),
            ),
          ),
          for (var i = 0; i < actions.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            actions[i],
          ],
        ],
      ),
    ),
  );
}
