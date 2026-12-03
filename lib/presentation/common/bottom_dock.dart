import 'package:flutter/material.dart';

import '../../core/theme/colors.dart';

/// The bar pinned to the bottom of a screen or sheet that holds its main
/// buttons (or the chat input): one solid colour, with a hairline along the
/// top while content continues behind or below it.
///
/// Put a [DockScope] above both the scrolling content and the dock, and wrap
/// that content in a [DockScrollArea]; the dock then shows its line only
/// while there is more to scroll to. Without a scope the line always shows.
class BottomDock extends StatelessWidget {
  final Widget child;

  /// In a sheet the bar takes the sheet's colour; on a screen it takes the
  /// bar colour shared with the tab bar ([BottomDock.barColor]).
  final bool sheet;

  final double left;
  final double right;

  const BottomDock({
    super.key,
    required this.child,
    this.sheet = false,
    this.left = 16,
    this.right = 16,
  });

  /// Space below the buttons: clear of the home indicator or the Android
  /// navigation bar, and tight above the keyboard when it is open.
  static double bottomPadding(BuildContext context) {
    final media = MediaQuery.of(context);
    return media.viewInsets.bottom > 0 ? 12 : media.padding.bottom + 12;
  }

  /// The colour of bars on screens: a shade below the page.
  static Color barColor(BuildContext context) {
    final p = context.palette;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Color.lerp(p.page, Colors.black, isDark ? 0.25 : 0.03)!;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final below = DockScope.maybeOf(context);
    final line = Container(height: 1, color: p.separator);
    return Container(
      color: sheet ? p.card : barColor(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (below == null)
            line
          else
            ValueListenableBuilder<bool>(
              valueListenable: below,
              builder: (context, show, child) => AnimatedOpacity(
                opacity: show ? 1 : 0,
                duration: const Duration(milliseconds: 150),
                child: child,
              ),
              child: line,
            ),
          Padding(
            padding: EdgeInsets.fromLTRB(left, 10, right, bottomPadding(context)),
            child: child,
          ),
        ],
      ),
    );
  }
}

/// Tells the [BottomDock]s below it whether the content in its
/// [DockScrollArea] runs on past the bottom of the view.
class DockScope extends StatefulWidget {
  final Widget child;
  const DockScope({super.key, required this.child});

  static ValueNotifier<bool>? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<_DockScopeData>()
      ?.below;

  @override
  State<DockScope> createState() => _DockScopeState();
}

class _DockScopeState extends State<DockScope> {
  final _below = ValueNotifier<bool>(false);

  @override
  void dispose() {
    _below.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _DockScopeData(below: _below, child: widget.child);
}

class _DockScopeData extends InheritedWidget {
  final ValueNotifier<bool> below;
  const _DockScopeData({required this.below, required super.child});

  @override
  bool updateShouldNotify(_DockScopeData old) => old.below != below;
}

/// Wraps the scrolling content of a [DockScope]. Only its own vertical
/// scroll view counts, not lists nested inside it or fields in the dock.
class DockScrollArea extends StatelessWidget {
  final Widget child;
  const DockScrollArea({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final below = DockScope.maybeOf(context);
    if (below == null) return child;
    return NotificationListener<Notification>(
      onNotification: (n) {
        final ScrollMetrics? m;
        if (n is ScrollNotification && n.depth == 0) {
          m = n.metrics;
        } else if (n is ScrollMetricsNotification && n.depth == 0) {
          m = n.metrics;
        } else {
          m = null;
        }
        if (m != null && m.axis == Axis.vertical) {
          // In a reversed list the content below the view is before it.
          final rest = m.axisDirection == AxisDirection.up
              ? m.extentBefore
              : m.extentAfter;
          below.value = rest > 0.5;
        }
        return false;
      },
      child: child,
    );
  }
}
