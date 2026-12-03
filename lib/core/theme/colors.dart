import 'package:flutter/material.dart';

/// Redesign palette "Clay & Ink". Surfaces are borderless and layered by
/// shade: page, then card, then field. Light and dark follow the system
/// setting; read it with `context.palette`.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  final Color page;
  final Color card;
  final Color fieldOnCard;
  final Color fieldOnPage;
  final Color textPrimary;
  final Color textSecondary;
  final Color textTertiary;
  final Color accentDeep; // filled buttons, white text on top
  final Color accentInk; // accent text and icons
  final Color onAccent;
  final Color success; // profit, paid
  final Color warning; // pay later, amounts owed
  final Color danger; // loss
  final Color dangerDeep; // filled destructive buttons, white text on top
  final Color separator;

  const AppPalette({
    required this.page,
    required this.card,
    required this.fieldOnCard,
    required this.fieldOnPage,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.accentDeep,
    required this.accentInk,
    required this.onAccent,
    required this.success,
    required this.warning,
    required this.danger,
    required this.dangerDeep,
    required this.separator,
  });

  static const light = AppPalette(
    page: Color(0xFFF5F3EF),
    card: Color(0xFFFFFFFF),
    fieldOnCard: Color(0xFFF3F0EB),
    fieldOnPage: Color(0xFFEAE6E0),
    textPrimary: Color(0xFF1D1B18),
    textSecondary: Color(0xFF4E4942),
    textTertiary: Color(0xFF6E675E),
    accentDeep: Color(0xFFB04F2C),
    accentInk: Color(0xFFA84A28),
    onAccent: Color(0xFFFFFFFF),
    success: Color(0xFF2E7A4C),
    warning: Color(0xFF94590C),
    danger: Color(0xFFB23A30),
    dangerDeep: Color(0xFFA8352C),
    separator: Color(0x141D1B18),
  );

  static const dark = AppPalette(
    page: Color(0xFF121110),
    card: Color(0xFF1D1B19),
    fieldOnCard: Color(0xFF292623),
    fieldOnPage: Color(0xFF23211E),
    textPrimary: Color(0xFFF3EFE9),
    textSecondary: Color(0xFFC9C1B6),
    textTertiary: Color(0xFF9A9186),
    accentDeep: Color(0xFFB04F2C),
    accentInk: Color(0xFFEE9671),
    onAccent: Color(0xFFFFFFFF),
    success: Color(0xFF6BC28D),
    warning: Color(0xFFE2A64B),
    danger: Color(0xFFF08A80),
    dangerDeep: Color(0xFFA8352C),
    separator: Color(0x1FF3EFE9),
  );

  /// Selected backgrounds: a low-opacity accent tint over a solid base.
  Color tint(Color base) =>
      Color.alphaBlend(accentInk.withValues(alpha: 0.09), base);

  /// Status fill (paid, pay later, loss) over a solid base.
  Color statusFill(Color status, Color base) =>
      Color.alphaBlend(status.withValues(alpha: 0.13), base);

  @override
  AppPalette copyWith() => this;

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppPalette(
      page: l(page, other.page),
      card: l(card, other.card),
      fieldOnCard: l(fieldOnCard, other.fieldOnCard),
      fieldOnPage: l(fieldOnPage, other.fieldOnPage),
      textPrimary: l(textPrimary, other.textPrimary),
      textSecondary: l(textSecondary, other.textSecondary),
      textTertiary: l(textTertiary, other.textTertiary),
      accentDeep: l(accentDeep, other.accentDeep),
      accentInk: l(accentInk, other.accentInk),
      onAccent: l(onAccent, other.onAccent),
      success: l(success, other.success),
      warning: l(warning, other.warning),
      danger: l(danger, other.danger),
      dangerDeep: l(dangerDeep, other.dangerDeep),
      separator: l(separator, other.separator),
    );
  }
}

extension AppPaletteContext on BuildContext {
  AppPalette get palette =>
      Theme.of(this).extension<AppPalette>() ?? AppPalette.light;
}
