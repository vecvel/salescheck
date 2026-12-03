import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// One outline icon: SVG path data on a 24x24 grid, drawn with a 1.8 stroke
/// and round caps and joins (the redesign reference set).
@immutable
class AppIconData {
  final String body;
  const AppIconData(this.body);
}

/// The app's icon set. Use with [AppIcon], like Material's `Icon`.
class AppIcons {
  AppIcons._();

  static const back = AppIconData('<path d="M15 6l-6 6 6 6"/>');
  static const chevronRight = AppIconData('<path d="M9 6l6 6-6 6"/>');
  static const chevronDown = AppIconData('<path d="M6 9l6 6 6-6"/>');
  static const close = AppIconData('<path d="M6 6l12 12M18 6L6 18"/>');
  static const clearCircle = AppIconData('<circle cx="12" cy="12" r="8.5"/><path d="M9.2 9.2l5.6 5.6M14.8 9.2l-5.6 5.6"/>');
  static const plus = AppIconData('<path d="M12 5v14M5 12h14"/>');
  static const check = AppIconData('<path d="M5 12.5l4.5 4.5L19 7.5"/>');
  static const search = AppIconData('<circle cx="11" cy="11" r="6.5"/><path d="M16 16l4.5 4.5"/>');
  /// Sliders: per-screen options (stock settings on the Products tab).
  static const sliders = AppIconData('<path d="M4 7h9M18 7h2M4 17h4M13 17h7"/><circle cx="15.5" cy="7" r="2.3"/><circle cx="10.5" cy="17" r="2.3"/>');
  static const home = AppIconData('<path d="M4 10.5L12 4l8 6.5V20H4z"/><path d="M10 20v-5h4v5"/>');
  static const users = AppIconData('<circle cx="9" cy="8.5" r="3.5"/><path d="M3 20c0-3.3 2.7-5.5 6-5.5s6 2.2 6 5.5M15.5 5.2a3.5 3.5 0 0 1 0 6.6M17.5 14.8c2 .7 3.5 2.6 3.5 5.2"/>');
  static const user = AppIconData('<circle cx="12" cy="8.5" r="4"/><path d="M4.5 20.5c0-3.8 3.4-6.5 7.5-6.5s7.5 2.7 7.5 6.5"/>');
  static const chart = AppIconData('<path d="M5 20v-7M10 20V6M15 20v-9M20 20V9"/>');
  static const calendar = AppIconData('<rect x="3.5" y="5" width="17" height="15.5" rx="3"/><path d="M3.5 10h17M8 3v4M16 3v4"/>');
  static const calendarDay = AppIconData('<rect x="3.5" y="5" width="17" height="15.5" rx="3"/><path d="M3.5 10h17M8 3v4M16 3v4"/><circle cx="12" cy="15" r="1.4"/>');
  static const calendarWeek = AppIconData('<rect x="3.5" y="5" width="17" height="15.5" rx="3"/><path d="M3.5 10h17M8 3v4M16 3v4M7.5 15h9"/>');
  static const calendarMonth = AppIconData('<rect x="3.5" y="5" width="17" height="15.5" rx="3"/><path d="M3.5 10h17M8 3v4M16 3v4M7.5 13.5h1M11.5 13.5h1M15.5 13.5h1M7.5 17h1M11.5 17h1"/>');
  static const bell = AppIconData('<path d="M6 16v-5a6 6 0 0 1 12 0v5l1.5 2h-15z"/><path d="M10 20.5h4"/>');
  static const paid = AppIconData('<circle cx="12" cy="12" r="8.5"/><path d="M8.2 12.3l2.6 2.6 5-5.4"/>');
  static const later = AppIconData('<circle cx="12" cy="12" r="8.5"/><path d="M12 7.5V12l3 2"/>');
  static const edit = AppIconData('<path d="M4 20h4L19 9l-4-4L4 16z"/><path d="M13 7l4 4"/>');
  static const trash = AppIconData('<path d="M4 7h16M9 7V4.5h6V7M6.5 7l1 13h9l1-13M10 11v5M14 11v5"/>');
  static const share = AppIconData('<circle cx="6" cy="12" r="2.5"/><circle cx="18" cy="6" r="2.5"/><circle cx="18" cy="18" r="2.5"/><path d="M8.2 10.8l7.6-3.6M8.2 13.2l7.6 3.6"/>');
  static const message = AppIconData('<path d="M4 5h16v11H9l-5 4z"/><path d="M8.5 10.5h.01M12 10.5h.01M15.5 10.5h.01"/>');
  static const upload = AppIconData('<path d="M12 15V4M7.5 8.5L12 4l4.5 4.5M4 15v5h16v-5"/>');
  static const download = AppIconData('<path d="M12 4v11M7.5 10.5L12 15l4.5-4.5M4 15v5h16v-5"/>');
  static const sync = AppIconData('<path d="M19 8a7.5 7.5 0 0 0-13.5-1M5 16a7.5 7.5 0 0 0 13.5 1"/><path d="M5 3v4h4M19 21v-4h-4"/>');
  static const syncOff = AppIconData('<path d="M19 8a7.5 7.5 0 0 0-10.6-3.2M5 16a7.5 7.5 0 0 0 10.6 3.2"/><path d="M4 4l16 16"/>');
  static const drive = AppIconData('<path d="M9 4h6l6 10.5-3 5H6l-3-5z"/><path d="M3 14.5h18M9 4l6 10.5"/>');
  static const logout = AppIconData('<path d="M10 4H5v16h5M14 8l4 4-4 4M18 12H9"/>');
  static const globe = AppIconData('<circle cx="12" cy="12" r="8.5"/><path d="M3.5 12h17M12 3.5c2.4 2.6 3.4 5.3 3.4 8.5s-1 5.9-3.4 8.5c-2.4-2.6-3.4-5.3-3.4-8.5s1-5.9 3.4-8.5z"/>');
  static const rupee = AppIconData('<path d="M7 5h10M7 9h10M7 5h3a4 4 0 0 1 0 8H7l7 7"/>');
  static const dollar = AppIconData('<path d="M12 3.5v17M16.5 7.5c-.6-1.5-2.3-2.5-4.5-2.5-2.6 0-4.5 1.4-4.5 3.3 0 4.4 9 2.5 9 7 0 1.9-2 3.2-4.5 3.2-2.3 0-4.1-1-4.7-2.6"/>');
  static const hash = AppIconData('<path d="M9 4L7 20M17 4l-2 16M4.5 9h16M3.5 15h16"/>');
  static const store = AppIconData('<path d="M4 9.5L5.5 4h13L20 9.5M4 9.5V20h16V9.5M4 9.5h16"/><path d="M9.5 20v-5h5v5"/>');
  static const camera = AppIconData('<path d="M4 8h3.5L9 5.5h6L16.5 8H20v11H4z"/><circle cx="12" cy="13.5" r="3.5"/>');
  static const image = AppIconData('<rect x="3.5" y="4.5" width="17" height="15" rx="2.5"/><circle cx="9" cy="10" r="1.8"/><path d="M4 17l5-4.5 4 3.5 3-2.5 4.5 3.5"/>');
  static const doc = AppIconData('<path d="M6 3h8l4 4v14H6zM14 3v4h4M9 13h6M9 17h4"/>');
  static const info = AppIconData('<circle cx="12" cy="12" r="8.5"/><path d="M12 11v5M12 8h.01"/>');
  static const alert = AppIconData('<circle cx="12" cy="12" r="8.5"/><path d="M12 7.5v5M12 16h.01"/>');
  /// Clock with a counter-clockwise arrow along the bottom: complete history
  /// (all dates).
  static const history = AppIconData('<path d="M12 20A8 8 0 1 0 6.34 17.66L8.7 20"/><path d="M4.5 20h4.2v-4.2"/><path d="M12 8v4.2l3 1.8"/>');
  /// Package / cube: stock-tracked products, Products tab.
  static const box = AppIconData('<path d="M12 3.5l8 4.25v8.5L12 20.5l-8-4.25v-8.5z"/><path d="M4 7.75l8 4.25 8-4.25M12 12v8.5M8 5.6l8 4.3"/>');
  /// Price tag: products sold without counting stock.
  static const tag = AppIconData('<path d="M3.5 4.5v6.3a1.5 1.5 0 0 0 .44 1.06l8.2 8.2a1.5 1.5 0 0 0 2.12 0l6.3-6.3a1.5 1.5 0 0 0 0-2.12l-8.2-8.2A1.5 1.5 0 0 0 11.3 3H5a1.5 1.5 0 0 0-1.5 1.5z"/><circle cx="8.5" cy="8" r="1.6"/>');
  /// Briefcase: services.
  static const service = AppIconData('<rect x="3.5" y="7" width="17" height="12.5" rx="2.5"/><path d="M9 7V5.5A1.5 1.5 0 0 1 10.5 4h3A1.5 1.5 0 0 1 15 5.5V7M3.5 12.5h17M12 11.5v2"/>');
  static const minus = AppIconData('<path d="M5 12h14"/>');
  /// Delivery truck: transport expenses.
  static const truck = AppIconData('<path d="M3.5 6h10v10h-10z"/><path d="M13.5 9.5h3.8l3.2 3.5V16h-7"/><circle cx="7.5" cy="17.8" r="1.7"/><circle cx="17" cy="17.8" r="1.7"/>');
  /// Lightning bolt: electricity expenses.
  static const bolt = AppIconData('<path d="M13 3.5L5.5 13.5H12l-1 7 7.5-10H12z"/>');
  /// Round chat bubble with a concentric outer arc: the Assistant button on Home.
  static const aiChat = AppIconData('<path d="M9.77 17.89C8.26 17.62 5.89 18.42 4.8 19.1C4.86 16.01 4.08 14.12 3.85 11.43A7.2 7.2 0 1 1 9.77 17.89z"/><path d="M19.14 3.98A10.6 10.6 0 0 1 15.5 20.4"/>');
  /// Microphone: speak to the Assistant.
  static const mic = AppIconData('<rect x="9" y="3" width="6" height="11.5" rx="3"/><path d="M5.5 11.5a6.5 6.5 0 0 0 13 0M12 18v3"/>');
  /// Arrow up: send a message.
  /// The [edit] pencil (same nib, width and collar, shorter) breaking out of
  /// an r 8.5 circle, with the same gap on both sides: start a new chat.
  static const compose = AppIconData('<path d="M12 3.5A8.5 8.5 0 1 0 20.5 12"/><path d="M9.5 14.5h4l7-7-4-4-7 7z"/><path d="M14.5 5.5l4 4"/>');
  /// Crown with a base line: Salescheck Premium.
  static const premium = AppIconData('<path d="M4 8.5l4 3.5 4-6.5 4 6.5 4-3.5-1.5 9h-13z"/><path d="M6 20.5h12"/>');
  /// Struck-through clock: a change that can no longer be confirmed.
  static const expired = AppIconData('<circle cx="12" cy="12" r="8.5"/><path d="M12 7.5V12l3 2M5.9 5.9l12.2 12.2"/>');
  static const send = AppIconData('<path d="M12 19V5.5M6 11l6-6 6 6"/>');
  /// Rounded square: stop listening.
  static const stop = AppIconData('<rect x="7" y="7" width="10" height="10" rx="2.5"/>');
  /// Gear: the Settings tab.
  static const cog = AppIconData('<path d="M12.22 2h-.44a2 2 0 0 0-2 2v.18a2 2 0 0 1-1 1.73l-.43.25a2 2 0 0 1-2 0l-.15-.08a2 2 0 0 0-2.73.73l-.22.38a2 2 0 0 0 .73 2.73l.15.1a2 2 0 0 1 1 1.72v.51a2 2 0 0 1-1 1.74l-.15.09a2 2 0 0 0-.73 2.73l.22.38a2 2 0 0 0 2.73.73l.15-.08a2 2 0 0 1 2 0l.43.25a2 2 0 0 1 1 1.73V20a2 2 0 0 0 2 2h.44a2 2 0 0 0 2-2v-.18a2 2 0 0 1 1-1.73l.43-.25a2 2 0 0 1 2 0l.15.08a2 2 0 0 0 2.73-.73l.22-.39a2 2 0 0 0-.73-2.73l-.15-.08a2 2 0 0 1-1-1.74v-.5a2 2 0 0 1 1-1.74l.15-.09a2 2 0 0 0 .73-2.73l-.22-.38a2 2 0 0 0-2.73-.73l-.15.08a2 2 0 0 1-2 0l-.43-.25a2 2 0 0 1-1-1.73V4a2 2 0 0 0-2-2z"/><circle cx="12" cy="12" r="3"/>');
  static const alertTriangle = AppIconData('<path d="M10.3 4.6L3.2 17a2 2 0 0 0 1.7 3h14.2a2 2 0 0 0 1.7-3L13.7 4.6a2 2 0 0 0-3.4 0z"/><path d="M12 9.5v4M12 16.8h.01"/>');
  /// Vertical bars: a product's barcode.
  static const barcode = AppIconData('<path d="M4 6v12M7 6v12M10 6v12M14 6v12M17 6v12M20 6v12"/>');
  /// Viewfinder corners with a scan line: scan a barcode.
  static const scan = AppIconData('<path d="M4 8V5.5A1.5 1.5 0 0 1 5.5 4H8M16 4h2.5A1.5 1.5 0 0 1 20 5.5V8M20 16v2.5a1.5 1.5 0 0 1-1.5 1.5H16M8 20H5.5A1.5 1.5 0 0 1 4 18.5V16M7 12h10"/>');
  /// Office building: the Business page.
  static const building = AppIconData('<path d="M5 20.5V5a1.5 1.5 0 0 1 1.5-1.5h7A1.5 1.5 0 0 1 15 5v15.5M15 10h3a1.5 1.5 0 0 1 1.5 1.5v9M3.5 20.5h17M8.5 7.5h3M8.5 11h3M8.5 14.5h3"/>');
  /// Shopping cart: purchases (stock bought in).
  static const cart = AppIconData('<circle cx="9" cy="19.5" r="1.3"/><circle cx="17" cy="19.5" r="1.3"/><path d="M3 4h2.2l2.1 10.5a1.5 1.5 0 0 0 1.5 1.2h8.4a1.5 1.5 0 0 0 1.5-1.1L20.5 8H6.1"/>');
  /// Wallet: expenses.
  static const wallet = AppIconData('<path d="M4.5 8V6.5A2 2 0 0 1 6.5 4.5H17V8"/><rect x="4.5" y="8" width="15.5" height="11.5" rx="2.5"/><path d="M15.5 13.75h1.5"/>');
  /// Receipt with a torn edge: invoices and bills.
  static const receipt = AppIconData('<path d="M6 3.5h12v17l-2.5-1.5-2 1.5-1.5-1.5-1.5 1.5-2-1.5L6 20.5z"/><path d="M9 8h6M9 11.5h6M9 15h3"/>');
  /// Telephone handset: call a customer.
  static const phone = AppIconData('<path d="M5.2 4h3.1l1.6 4.2-2.1 1.4a11 11 0 0 0 6.6 6.6l1.4-2.1 4.2 1.6v3.1a1.5 1.5 0 0 1-1.6 1.5C10.9 19.8 4.2 13.1 3.7 5.6A1.5 1.5 0 0 1 5.2 4z"/>');
  /// Envelope: email address.
  static const mail = AppIconData('<rect x="3.5" y="5.5" width="17" height="13" rx="2.5"/><path d="M4.5 7.5l7.5 5.5 7.5-5.5"/>');
  /// Map pin: an address.
  static const mapPin = AppIconData('<path d="M12 20.5s-6.5-5.4-6.5-10.8a6.5 6.5 0 0 1 13 0c0 5.4-6.5 10.8-6.5 10.8z"/><circle cx="12" cy="9.7" r="2.3"/>');
  /// Lightning bolt: the torch on the barcode scanner.
  static const flash = AppIconData('<path d="M13.5 3L5.5 13.5h6l-1 7.5 8-10.5h-6z"/>');
}

/// Draws an [AppIconData]. Takes size and colour from the surrounding
/// [IconTheme] when not given, like Material's `Icon`.
class AppIcon extends StatelessWidget {
  final AppIconData icon;
  final double? size;
  final Color? color;
  final String? semanticLabel;

  const AppIcon(this.icon, {super.key, this.size, this.color, this.semanticLabel});

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final s = size ?? theme.size ?? 24;
    final c = color ?? theme.color ?? const Color(0xFF000000);
    final hex = (c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0');
    final svg =
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" '
        'stroke="#$hex" stroke-opacity="${c.a}" stroke-width="1.8" '
        'stroke-linecap="round" stroke-linejoin="round">${icon.body}</svg>';
    return Semantics(
      label: semanticLabel,
      excludeSemantics: semanticLabel == null,
      // Like Material's Icon: under tight constraints (a fixed-size tile),
      // stay at the requested size, centred.
      child: SizedBox(
        width: s,
        height: s,
        child: Center(child: SvgPicture.string(svg, width: s, height: s)),
      ),
    );
  }
}
