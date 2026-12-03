import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Tablet layout helpers.
///
/// Screens lay out at the device's real width (no stretching of the phone
/// layout). Controls keep their phone size; on wide screens the extra room is
/// used for more columns, side panes and readable content widths instead.
abstract final class Adaptive {
  /// Below this logical width the phone layout is used unchanged.
  static const double tabletWidth = 600;

  /// From here the layout can afford two panes (list + detail).
  static const double twoPaneWidth = 840;

  /// Comfortable width for forms, settings and single-column content.
  static const double readableWidth = 720;

  /// Widest a two-column list gets (Customers), so the columns stay close
  /// together.
  static const double twoColumnWidth = 1040;

  /// Tablets get everything drawn slightly larger so phone-sized controls
  /// don't look small on a big screen.
  static const double tabletZoom = 1.12;

  static bool isTablet(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= tabletWidth;

  static bool isTwoPane(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= twoPaneWidth;

  /// Padding for an inner screen's header row (back button, title, actions)
  /// so it lines up with the screen's content, which starts [inset] from
  /// each side. The back button's 44-point box is pulled left so its arrow
  /// meets the content edge. With the phone inset of 16 this is the phone
  /// header unchanged.
  static EdgeInsets headerPadding(
    double inset, {
    double minRight = 16,
    double top = 4,
    double bottom = 8,
  }) => EdgeInsets.fromLTRB(
    math.max(4, inset - 12),
    top,
    math.max(minRight, inset),
    bottom,
  );

  /// Bottom padding for a bar pinned to the bottom of the screen (the chat
  /// input, an action bar): above the keyboard when it is up, else clear of
  /// the system bar. iOS's inset already leaves room around the home
  /// indicator; Android's is only the navigation bar, so a gap is added
  /// there. [min] applies where there is no inset at all.
  static double bottomBarPadding(BuildContext context, {double min = 10}) {
    final media = MediaQuery.of(context);
    if (media.viewInsets.bottom > 0) return 8;
    final inset = media.padding.bottom;
    if (inset > 0 && Theme.of(context).platform == TargetPlatform.android) {
      return inset + 8;
    }
    return math.max(inset, min);
  }

  /// Number of grid columns for cards of roughly [minTileWidth] each.
  static int columnsFor(double width, {double minTileWidth = 320, int max = 4}) {
    final n = (width / minTileWidth).floor();
    return n.clamp(1, max);
  }
}

/// Draws its child [Adaptive.tabletZoom] times larger on tablets, with the
/// layout width divided by the same factor, so the whole UI (text, icons,
/// paddings) grows a little without anything stretching. Phones are untouched.
class TabletZoom extends StatelessWidget {
  final Widget child;
  const TabletZoom({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final size = media.size;
    if (size.shortestSide < Adaptive.tabletWidth) return child;
    const k = Adaptive.tabletZoom;
    final logical = Size(size.width / k, size.height / k);
    return MediaQuery(
      data: media.copyWith(
        size: logical,
        padding: media.padding / k,
        viewPadding: media.viewPadding / k,
        viewInsets: media.viewInsets / k,
        systemGestureInsets: media.systemGestureInsets / k,
        devicePixelRatio: media.devicePixelRatio * k,
      ),
      child: FittedBox(
        fit: BoxFit.fill,
        alignment: Alignment.topLeft,
        child: SizedBox.fromSize(size: logical, child: child),
      ),
    );
  }
}

/// Centres [child] and caps its width (forms, settings, single lists).
class ReadableWidth extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  const ReadableWidth({
    super.key,
    required this.child,
    this.maxWidth = Adaptive.readableWidth,
  });

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}

/// Gives [builder] the side padding for a full-width scroll view: [phone] on
/// phones, and on tablets enough to keep the content in a centred column of
/// at most [maxWidth]. The scroll view itself stays full width.
class ReadableGutter extends StatelessWidget {
  final double phone;
  final double maxWidth;
  final Widget Function(BuildContext context, double gutter) builder;

  const ReadableGutter({
    super.key,
    this.phone = 16,
    this.maxWidth = Adaptive.readableWidth,
    required this.builder,
  });

  @override
  Widget build(BuildContext context) {
    if (!Adaptive.isTablet(context)) return builder(context, phone);
    return LayoutBuilder(
      builder: (context, constraints) => builder(
        context,
        math.max(phone, (constraints.maxWidth - maxWidth) / 2),
      ),
    );
  }
}

/// On tablets, centres [child] at a width of at most [maxWidth] and keeps its
/// own height, so it also works inside bottom sheets. Phones get [child]
/// unchanged.
class TabletReadable extends StatelessWidget {
  final Widget child;
  final double maxWidth;

  const TabletReadable({
    super.key,
    required this.child,
    this.maxWidth = Adaptive.readableWidth,
  });

  @override
  Widget build(BuildContext context) {
    if (!Adaptive.isTablet(context)) return child;
    return Center(
      heightFactor: 1,
      child: SizedBox(width: maxWidth, child: child),
    );
  }
}

/// On the Mac the window has no title bar: the app draws to the top edge
/// and the window buttons sit at the top of the sidebar, above Home. Only
/// the sidebar leaves room for them ([height]); pages start at the top.
abstract final class MacWindowInset {
  /// The height of the window's title area (a unified toolbar), with the
  /// window buttons centred in it.
  static const double height = 52;

  static bool get applies => !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;
}

/// Lets the person drag the Mac window by [child] (a page header, the top
/// of the sidebar). Flutter takes every mouse event, so a drag that starts
/// here asks the window to move. Taps on buttons inside still work.
class MacWindowDrag extends StatelessWidget {
  final Widget child;
  const MacWindowDrag({super.key, required this.child});

  static const _channel = MethodChannel('salescheck/window');

  @override
  Widget build(BuildContext context) {
    if (!MacWindowInset.applies) return child;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanStart: (_) => _channel.invokeMethod<void>('startDrag'),
      child: child,
    );
  }
}
