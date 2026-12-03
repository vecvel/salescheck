import 'package:flutter/material.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/colors.dart';

/// Wraps any widget so it satisfies the [Icon] type constraint required by
/// Flutter's [showDatePicker] and [showDateRangePicker] parameters.
class AppCustomIcon extends Icon {
  final Widget child;
  const AppCustomIcon(this.child, {super.key}) : super(Icons.edit);

  @override
  Widget build(BuildContext context) => child;
}

/// English pickers use Indian day-month order ("Sat, 7 Nov"), like the rest
/// of the app; other languages keep their own format.
Locale? _pickerLocale(BuildContext context) {
  final locale = Localizations.maybeLocaleOf(context);
  return locale?.languageCode == 'en' ? const Locale('en', 'IN') : null;
}

Widget _pickerTheme(BuildContext context, Widget child) {
  final palette = context.palette;
  final field = UnderlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: BorderSide.none,
  );
  return Theme(
    data: Theme.of(context).copyWith(
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: palette.fieldOnCard,
        border: field,
        enabledBorder: field,
        focusedBorder: field,
      ),
    ),
    child: child,
  );
}

/// Opens the date picker with the app's custom edit icon replacing the
/// default Material edit icon, matching the app's design system.
Future<DateTime?> showAppDatePicker({
  required BuildContext context,
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
}) {
  final palette = context.palette;
  return showDatePicker(
    context: context,
    initialDate: initialDate,
    firstDate: firstDate,
    lastDate: lastDate,
    locale: _pickerLocale(context),
    switchToInputEntryModeIcon: AppCustomIcon(
      AppIcon(AppIcons.edit, size: 20, color: palette.textPrimary),
    ),
    switchToCalendarEntryModeIcon: AppCustomIcon(
      AppIcon(AppIcons.calendar, size: 20, color: palette.textPrimary),
    ),
    builder: (context, child) => _pickerTheme(context, child!),
  );
}

/// Opens the date range picker with the app's custom edit icon replacing the
/// default Material edit icon, matching the app's design system.
///
/// Flutter shows the range calendar full screen. That suits phones, but on a
/// tablet the seven columns spread across the whole display, so there it sits
/// in a centred card instead.
Future<DateTimeRange?> showAppDateRangePicker({
  required BuildContext context,
  DateTimeRange? initialDateRange,
  DateTime? firstDate,
  DateTime? lastDate,
}) {
  final palette = context.palette;
  return showDateRangePicker(
    context: context,
    initialDateRange: initialDateRange,
    firstDate: firstDate ?? DateTime(2000),
    lastDate: lastDate ?? DateUtils.dateOnly(DateTime.now()),
    locale: _pickerLocale(context),
    switchToInputEntryModeIcon: AppCustomIcon(
      AppIcon(AppIcons.edit, size: 20, color: palette.textPrimary),
    ),
    switchToCalendarEntryModeIcon: AppCustomIcon(
      AppIcon(AppIcons.calendar, size: 20, color: palette.textPrimary),
    ),
    builder: (context, child) {
      final themed = _pickerTheme(context, child!);
      final size = MediaQuery.sizeOf(context);
      if (size.width < 560) return themed;
      return Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 560,
            maxHeight: (size.height * 0.86).clamp(480.0, 820.0),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: themed,
          ),
        ),
      );
    },
  );
}
