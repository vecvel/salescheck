import 'package:flutter/material.dart';

import '../../core/layout/adaptive.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/colors.dart';
import '../../l10n/gen_l10n/app_localizations.dart';
import 'app_date_picker.dart';

/// Which option of [showDateOptionsSheet] is currently in effect, so its tile
/// shows a check.
enum DateOption { none, range, specificDate, completeHistory }

/// The "Select Period" sheet behind the calendar buttons on Home and
/// Analytics: a date range, a single day, or the complete history.
///
/// Picking a range or day closes the sheet, opens the matching picker and
/// reports the result; dismissing a picker reports nothing.
///
/// [daySubtitle] and [completeHistorySubtitle] replace the default wording,
/// which talks about sales, for screens that show something else.
Future<void> showDateOptionsSheet({
  required BuildContext context,
  required DateOption selected,
  String? daySubtitle,
  String? completeHistorySubtitle,
  DateTimeRange? initialRange,
  DateTime? initialDate,
  required ValueChanged<DateTimeRange> onRange,
  required ValueChanged<DateTime> onDate,
  required VoidCallback onCompleteHistory,
}) {
  final l10n = AppLocalizations.of(context);
  final palette = context.palette;
  return showModalBottomSheet(
    useRootNavigator: true,
    context: context,
    backgroundColor: palette.card,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      final content = Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 5,
                margin: const EdgeInsets.only(bottom: 20),
                decoration: BoxDecoration(
                  color: palette.fieldOnPage,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            Text(
              l10n?.selectPeriod ?? 'Select Period',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: palette.textPrimary,
              ),
            ),
            const SizedBox(height: 16),
            _DateOptionTile(
              key: const Key('date-option-range'),
              icon: AppIcons.calendar,
              title: l10n?.dateRange ?? 'Date Range',
              subtitle:
                  l10n?.selectStartEndDates ?? 'Select start and end dates',
              selected: selected == DateOption.range,
              onTap: () async {
                Navigator.pop(ctx);
                // Sales can't be in the future, so the calendars stop at today.
                final today = DateUtils.dateOnly(DateTime.now());
                final range = initialRange;
                final picked = await showAppDateRangePicker(
                  context: context,
                  initialDateRange: range == null || range.end.isAfter(today)
                      ? null
                      : range,
                  firstDate: DateTime(2000),
                  lastDate: today,
                );
                if (picked != null && context.mounted) onRange(picked);
              },
            ),
            const SizedBox(height: 10),
            _DateOptionTile(
              key: const Key('date-option-day'),
              icon: AppIcons.edit,
              title: l10n?.pickSpecificDate ?? 'Pick a Specific Date',
              subtitle:
                  daySubtitle ??
                  l10n?.viewSalesForDay ??
                  'View sales for a single day',
              selected: selected == DateOption.specificDate,
              onTap: () async {
                Navigator.pop(ctx);
                final today = DateUtils.dateOnly(DateTime.now());
                final start = initialDate ?? today;
                final date = await showAppDatePicker(
                  context: context,
                  initialDate: start.isAfter(today) ? today : start,
                  firstDate: DateTime(2000),
                  lastDate: today,
                );
                if (date != null && context.mounted) onDate(date);
              },
            ),
            const SizedBox(height: 10),
            _DateOptionTile(
              key: const Key('date-option-all'),
              icon: AppIcons.history,
              title: l10n?.completeHistory ?? 'Complete History',
              subtitle:
                  completeHistorySubtitle ??
                  l10n?.showCompleteHistory ??
                  'Show complete sales history across time',
              selected: selected == DateOption.completeHistory,
              onTap: () {
                Navigator.pop(ctx);
                onCompleteHistory();
              },
            ),
          ],
        ),
      );
      // The sheet spans the screen; on tablets the options stay at a
      // comfortable width in the middle.
      return SafeArea(
        child: Adaptive.isTablet(ctx)
            ? Center(
                heightFactor: 1,
                child: SizedBox(width: 600, child: content),
              )
            : content,
      );
    },
  );
}

class _DateOptionTile extends StatelessWidget {
  final AppIconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  const _DateOptionTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.selected = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: selected ? p.tint(p.card) : p.fieldOnCard,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: p.accentInk.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Center(child: AppIcon(icon, size: 20, color: p.accentInk)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: p.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(fontSize: 12, color: p.textTertiary),
                  ),
                ],
              ),
            ),
            if (selected)
              AppIcon(AppIcons.check, size: 18, color: p.accentInk)
            else
              AppIcon(AppIcons.chevronRight, size: 16, color: p.textTertiary),
          ],
        ),
      ),
    );
  }
}
