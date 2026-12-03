import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/layout/adaptive.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/colors.dart';

/// Wide screens (iPad, desktop): a list on the left and the selected item
/// on the right, in a card. Home, Customers, Products and the Assistant
/// all use it, so they share one look. Nothing is picked for the
/// person: until they tap an item the right side says what to do.
///
/// Below [Adaptive.twoPaneWidth] only [list] shows, and the screen opens
/// items the phone way (a new screen or a sheet). Check [isSplit] to decide.
class SplitPane extends StatelessWidget {
  final Widget list;

  /// The selected item, shown as a phone-sized window ([PaneWindow]), or
  /// a [PanePlaceholder] while nothing is selected.
  final Widget detail;

  /// The detail sits in a rounded card, for what a phone shows as a sheet
  /// (a sale, a product). Off for what a phone shows as a page of its own
  /// (a customer, the Assistant's chat), which draws its own
  /// cards on the page colour.
  final bool carded;

  /// A fixed width for the list, giving the detail the rest (the Assistant,
  /// where the chat matters most). By default the detail gets a share.
  final double? listWidth;

  const SplitPane({
    super.key,
    required this.list,
    required this.detail,
    this.carded = true,
    this.listWidth,
  });

  /// Whether the screen is wide enough for list and detail side by side.
  static bool isSplit(BuildContext context) => Adaptive.isTwoPane(context);

  /// The detail's share of the width, and its least width: at least a
  /// phone's, so the phone layout it uses is never squeezed.
  static const double _detailShare = 0.45;
  static const double _detailMin = 400;

  @override
  Widget build(BuildContext context) {
    if (!isSplit(context)) return list;
    final p = context.palette;
    final content = PaneWindow(carded: carded, child: detail);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final detailWidth = listWidth != null
            ? width - listWidth!
            : (width * _detailShare)
                  .clamp(math.min(_detailMin, width / 2), width / 2)
                  .toDouble();
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: list),
            SizedBox(
              width: detailWidth,
              child: carded
                  ? Container(
                      // On the Mac the card has the same space above it as to its right.
                      margin: EdgeInsets.fromLTRB(0, MacWindowInset.applies ? 16 : 8, 16, 16),
                      decoration: BoxDecoration(
                        color: p.card,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: content,
                    )
                  : DecoratedBox(
                      // On top, so a page's own background can't hide it.
                      position: DecorationPosition.foreground,
                      decoration: BoxDecoration(
                        border: Border(left: BorderSide(color: p.separator)),
                      ),
                      child: content,
                    ),
            ),
          ],
        );
      },
    );
  }
}

/// Lays [child] out as its own small window: it sees the pane's size, not
/// the screen's, and no system insets. Content in a pane is phone-sized,
/// so it uses its phone layout unchanged instead of squeezing a tablet one.
class PaneWindow extends StatelessWidget {
  final Widget child;

  /// The pane sits in a rounded card ([SplitPane.carded]).
  final bool carded;
  const PaneWindow({super.key, required this.child, this.carded = false});

  /// Whether [context] is inside a pane drawn as a card.
  static bool isInCard(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_PaneScope>() != null;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return LayoutBuilder(
      builder: (context, constraints) => MediaQuery(
        data: media.copyWith(
          size: constraints.biggest,
          padding: EdgeInsets.zero,
          viewPadding: EdgeInsets.zero,
        ),
        child: carded ? _PaneScope(child: child) : child,
      ),
    );
  }
}

class _PaneScope extends InheritedWidget {
  const _PaneScope({required super.child});

  @override
  bool updateShouldNotify(_PaneScope oldWidget) => false;
}

/// A screen stack inside a pane, so a page opened from the detail (another
/// customer, say) stays in the pane. Give it a key per selected item to
/// start a fresh stack when the selection changes. The first page has no
/// back button ([PageHeader] hides it when there is nothing to go back to).
class PaneNavigator extends StatefulWidget {
  final Widget root;
  const PaneNavigator({super.key, required this.root});

  /// Pane stacks on screen, newest last, for Android's back button.
  static final List<NavigatorState> _open = [];

  /// Closes the newest page opened inside a pane under [scope] (a tab's
  /// navigator). Returns whether one was closed.
  static bool popWithin(NavigatorState? scope) {
    if (scope == null) return false;
    for (final nav in _open.reversed) {
      if (!nav.mounted || !nav.canPop()) continue;
      final owner = nav.context.findAncestorStateOfType<NavigatorState>();
      if (owner == scope) {
        nav.pop();
        return true;
      }
    }
    return false;
  }

  /// Whether a pane under [scope] has a page to close.
  static bool canPopWithin(NavigatorState? scope) =>
      scope != null &&
      _open.any(
        (nav) =>
            nav.mounted &&
            nav.canPop() &&
            nav.context.findAncestorStateOfType<NavigatorState>() == scope,
      );

  @override
  State<PaneNavigator> createState() => _PaneNavigatorState();
}

class _PaneNavigatorState extends State<PaneNavigator> {
  final _key = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final nav = _key.currentState;
      if (mounted && nav != null) PaneNavigator._open.add(nav);
    });
  }

  @override
  void dispose() {
    PaneNavigator._open.removeWhere((nav) => nav == _key.currentState);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Navigator(
    key: _key,
    pages: [MaterialPage<void>(child: widget.root)],
    onDidRemovePage: (_) {},
  );
}

/// The quiet prompt in a [SplitPane]'s detail while nothing is selected:
/// what to tap, under the screen's icon.
class PanePlaceholder extends StatelessWidget {
  final AppIconData icon;
  final String text;
  const PanePlaceholder({super.key, required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: p.fieldOnPage,
                shape: BoxShape.circle,
              ),
              child: AppIcon(icon, size: 24, color: p.textSecondary),
            ),
            const SizedBox(height: 14),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 260),
              child: Text(
                text,
                key: const Key('split-placeholder'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.4,
                  color: p.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tells a tab's screens each time the person comes back to that tab (or
/// taps it again), so a split view starts with nothing selected.
class TabVisit extends InheritedWidget {
  final ValueListenable<int> visits;

  const TabVisit({super.key, required this.visits, required super.child});

  static ValueListenable<int>? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TabVisit>()?.visits;

  @override
  bool updateShouldNotify(TabVisit oldWidget) => visits != oldWidget.visits;
}

/// For a screen with a [SplitPane]: forgets the item shown beside the list
/// whenever the person comes back to its tab ([TabVisit]).
mixin SplitSelection<T extends StatefulWidget> on State<T> {
  ValueListenable<int>? _visits;

  /// Clears the selected item (called inside setState).
  void clearSelection();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visits = TabVisit.of(context);
    if (visits != _visits) {
      _visits?.removeListener(_onVisit);
      _visits = visits?..addListener(_onVisit);
    }
  }

  void _onVisit() {
    if (mounted) setState(clearSelection);
  }

  @override
  void dispose() {
    _visits?.removeListener(_onVisit);
    super.dispose();
  }
}
