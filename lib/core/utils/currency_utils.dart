import '../theme/app_icons.dart';
import 'package:intl/intl.dart';
import '../di/injection.dart';
import '../network/preference_service.dart';

class CurrencyUtils {
  static String get currencySymbol {
    final currency = sl<PreferenceService>().getCurrency();
    return currency == 'INR' ? '₹' : '\$';
  }

  static String format(double amount) {
    return '$currencySymbol${amount.toStringAsFixed(2)}';
  }

  static String formatCompact(double amount) {
    return NumberFormat.compactCurrency(
      symbol: currencySymbol,
      decimalDigits: amount < 1000 ? 2 : 1,
    ).format(amount);
  }

  static bool get _isIndianFormat =>
      sl<PreferenceService>().getNumberFormat() == 'indian';

  /// Full amount with grouping that follows the number format setting:
  /// ₹12,50,000 (Indian) or ₹1,250,000 (International). Up to 2 decimals.
  static String formatFull(double amount) {
    final pattern = _isIndianFormat ? '#,##,##0.##' : '#,##0.##';
    return '$currencySymbol${NumberFormat(pattern, 'en_US').format(amount.abs())}';
  }

  /// Shorthand for tight spaces (tiles, chips, chart axes). Below 1,000 the
  /// full amount is shown. Indian: K, L, Cr. International: K, M, B.
  static String formatShort(double amount) {
    final value = amount.abs();
    final units = _isIndianFormat
        ? const [(1e7, 'Cr'), (1e5, 'L'), (1e3, 'K')]
        : const [(1e9, 'B'), (1e6, 'M'), (1e3, 'K')];
    for (final (unit, suffix) in units) {
      if (value >= unit) {
        final scaled = value / unit;
        final digits = scaled < 10 ? 2 : (scaled < 100 ? 1 : 0);
        final pattern = digits == 0 ? '0' : '0.${'#' * digits}';
        final text = NumberFormat(pattern, 'en_US').format(scaled);
        return '$currencySymbol$text$suffix';
      }
    }
    return formatFull(value);
  }

  /// Adds a + or − sign in front of a full or short amount.
  static String signed(double amount, {bool short = false}) {
    final text = short ? formatShort(amount) : formatFull(amount);
    return '${amount < 0 ? '−' : '+'}$text';
  }

  static AppIconData get currencyIcon {
    final currency = sl<PreferenceService>().getCurrency();
    return currency == 'INR' ? AppIcons.rupee : AppIcons.dollar;
  }
}
