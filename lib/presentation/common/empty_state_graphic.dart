import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../core/theme/colors.dart';

/// The empty clipboard graphic (assets/icons/empty_sales.svg), drawn in the
/// current palette so it follows light and dark mode.
class EmptyStateGraphic extends StatelessWidget {
  final double size;

  const EmptyStateGraphic({super.key, this.size = 120});

  static String _hex(Color c) =>
      '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final line = _hex(Color.lerp(p.card, p.textTertiary, 0.5)!);
    final svg =
        '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 120 120">
  <circle cx="60" cy="60" r="50" fill="${_hex(p.fieldOnPage)}"/>
  <rect x="38" y="28" width="44" height="64" rx="8" fill="${_hex(p.card)}" stroke="$line" stroke-width="2"/>
  <path d="M 50 28 L 50 24 C 50 22, 70 22, 70 24 L 70 28 Z" fill="$line"/>
  <circle cx="60" cy="24" r="2" fill="${_hex(p.textTertiary)}"/>
  <line x1="48" y1="42" x2="72" y2="42" stroke="$line" stroke-width="2.5" stroke-dasharray="3 3" stroke-linecap="round"/>
  <line x1="48" y1="54" x2="66" y2="54" stroke="$line" stroke-width="2.5" stroke-dasharray="3 3" stroke-linecap="round"/>
  <line x1="48" y1="66" x2="72" y2="66" stroke="$line" stroke-width="2.5" stroke-dasharray="3 3" stroke-linecap="round"/>
  <line x1="48" y1="78" x2="60" y2="78" stroke="$line" stroke-width="2.5" stroke-dasharray="3 3" stroke-linecap="round"/>
  <circle cx="82" cy="74" r="14" fill="${_hex(p.accentDeep)}"/>
  <path d="M 76 74 L 88 74 M 82 68 L 82 80" fill="none" stroke="${_hex(p.onAccent)}" stroke-width="2.5" stroke-linecap="round"/>
</svg>''';
    return SvgPicture.string(svg, width: size, height: size);
  }
}
