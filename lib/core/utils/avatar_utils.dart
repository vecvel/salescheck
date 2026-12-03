import 'package:flutter/material.dart';
import '../theme/colors.dart';

/// Generates a deterministic avatar (initials + background color) from a name.
class AvatarUtils {
  AvatarUtils._();

  // ── Palette ──────────────────────────────────────────────────────────────
  static const List<Color> _palette = [
    Color(0xFFEF5350),
    Color(0xFFEC407A),
    Color(0xFFAB47BC),
    Color(0xFF7E57C2),
    Color(0xFF5C6BC0),
    Color(0xFF42A5F5),
    Color(0xFF26C6DA),
    Color(0xFF26A69A),
    Color(0xFF66BB6A),
    Color(0xFF9CCC65),
    Color(0xFFD4E157),
    Color(0xFFFFCA28),
    Color(0xFFFFA726),
    Color(0xFFFF7043),
    Color(0xFF8D6E63),
    Color(0xFF78909C),
  ];

  static final Set<Color> _darkTextColors = {
    const Color(0xFFD4E157),
    const Color(0xFFFFCA28),
  };

  // ── Core helpers ──────────────────────────────────────────────────────────

  static int _hash(String name) {
    final s = name.trim().toLowerCase();
    int h = 5381;
    for (final unit in s.codeUnits) {
      h = ((h << 5) + h) ^ unit;
    }
    return h.abs();
  }

  static Color backgroundColor(String name) {
    if (name.trim().isEmpty) return const Color(0xFF90A4AE);
    return _palette[_hash(name) % _palette.length];
  }

  static Color foregroundColor(String name) {
    final bg = backgroundColor(name);
    return _darkTextColors.contains(bg) ? const Color(0xFF1A1A1A) : Colors.white;
  }

  /// Extract up to [maxInitials] characters as initials
  static String initials(String name, {int maxInitials = 2}) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '?';

    final parts = trimmed.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();

    if (parts.isEmpty) return '?';

    String result = '';

    if (parts.length == 1) {
      // Single word → take first maxInitials letters
      final word = parts.first;
      result = word.substring(0, word.length.clamp(1, maxInitials)).toUpperCase();
    } else {
      // Multiple words → take first letter of first and last (or up to maxInitials)
      for (int i = 0; i < parts.length && result.length < maxInitials; i++) {
        if (parts[i].isNotEmpty) {
          result += parts[i][0];
        }
      }
      // If we still have less than maxInitials, try taking more from first word
      if (result.length < maxInitials && parts.first.length > 1) {
        final extra = parts.first.substring(1, (maxInitials - result.length + 1).clamp(0, parts.first.length));
        result += extra;
      }
    }

    return result.toUpperCase();
  }
}

// ── Enhanced Widget ─────────────────────────────────────────────────────────

class NameAvatar extends StatelessWidget {
  final String name;

  /// Diameter of the avatar
  final double size;

  /// Maximum number of characters to show in initials (default: 2)
  final int maxInitials;

  /// Whether to show the number of characters used (e.g., "AB 2")
  final bool showInitialsCount;

  /// Override font size. Defaults to size * 0.38
  final double? fontSize;

  /// Font weight for the initials
  final FontWeight fontWeight;

  /// Clip shape. Defaults to a rounded square (redesign); pass
  /// [BoxShape.circle] for a circle.
  final BoxShape shape;

  /// Border radius (used when shape is rectangle)
  final BorderRadius? borderRadius;

  /// Optional border
  final Border? border;

  /// Background opacity (useful for glassmorphism or subtle effects)
  final double backgroundOpacity;

  /// Custom text style (overrides color, fontSize, fontWeight, etc.)
  final TextStyle? textStyle;

  /// Custom child (completely overrides the Text widget)
  final Widget? child;

  const NameAvatar({
    super.key,
    required this.name,
    this.size = 40,
    this.maxInitials = 1,
    this.showInitialsCount = false,
    this.fontSize,
    this.fontWeight = FontWeight.w700,
    this.shape = BoxShape.rectangle,
    this.borderRadius,
    this.border,
    this.backgroundOpacity = 1.0,
    this.textStyle,
    this.child,
  });

  @override
  Widget build(BuildContext context) {
    // Palette-based: accent tint over the card with accent ink initials,
    // so avatars follow light/dark mode instead of bright per-name colours.
    final palette = context.palette;
    final bg = palette.tint(palette.card).withValues(alpha: backgroundOpacity);
    final defaultFg = palette.accentInk;
    final initialsText = AvatarUtils.initials(name, maxInitials: maxInitials);

    final effectiveFontSize = fontSize ?? size * 0.38;

    // Build display text
    final displayText = showInitialsCount && maxInitials > 1
        ? '$initialsText $maxInitials'
        : initialsText;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bg,
        shape: shape,
        borderRadius: shape == BoxShape.rectangle
            ? (borderRadius ?? BorderRadius.circular(size * 0.27))
            : null,
        border: border,
      ),
      alignment: Alignment.center,
      child: child ??
          Text(
            displayText,
            style: textStyle ??
                TextStyle(
                  color: defaultFg,
                  fontSize: effectiveFontSize,
                  fontWeight: fontWeight,
                  height: 1,
                  letterSpacing: showInitialsCount ? 0.2 : 0.5,
                ),
            textAlign: TextAlign.center,
          ),
    );
  }
}