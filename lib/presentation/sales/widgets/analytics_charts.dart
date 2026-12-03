import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../../core/layout/adaptive.dart';
import '../../../../core/theme/colors.dart';
import '../../../../core/utils/currency_utils.dart';
import '../../../../domain/entities/sale_entity.dart';
import '../../../../l10n/gen_l10n/app_localizations.dart';

/// Daily profit as a soft area line. Drawn flat on whatever card holds it.
class ProfitLineChart extends StatelessWidget {
  final List<SaleEntity> sales;
  const ProfitLineChart({super.key, required this.sales});

  @override
  Widget build(BuildContext context) {
    if (sales.isEmpty) return const SizedBox.shrink();
    if (!Adaptive.isTablet(context)) {
      return _chart(context, height: 168, maxLabels: 5);
    }
    // Tablets: taller, with about one date label per 100pt of width.
    return LayoutBuilder(
      builder: (context, constraints) => _chart(
        context,
        height: 260,
        maxLabels: math.max(5, ((constraints.maxWidth - 44) / 100).floor()),
      ),
    );
  }

  Widget _chart(
    BuildContext context, {
    required double height,
    required int maxLabels,
  }) {
    final palette = context.palette;
    final locale = Localizations.localeOf(context).toString();
    DateFormat dayLabel;
    try {
      dayLabel = DateFormat('d MMM', locale);
    } catch (_) {
      dayLabel = DateFormat('d MMM');
    }

    // Group sales by day and calculate total profit
    final Map<String, double> dailyProfit = {};
    for (var sale in sales) {
      final dateKey = DateFormat('yyyy-MM-dd').format(sale.timestamp);
      dailyProfit[dateKey] = (dailyProfit[dateKey] ?? 0) + sale.profit;
    }

    final sortedDates = dailyProfit.keys.toList()..sort();
    final List<FlSpot> spots = [];
    for (int i = 0; i < sortedDates.length; i++) {
      spots.add(FlSpot(i.toDouble(), dailyProfit[sortedDates[i]]!));
    }

    // Y range always includes zero so a single day still reads as a level.
    final values = spots.map((s) => s.y);
    double minY = math.min(0, values.reduce(math.min));
    double maxY = math.max(0, values.reduce(math.max));
    if (maxY == minY) maxY = minY + 1;
    final yInterval = _niceInterval((maxY - minY) / 2);
    minY = (minY / yInterval).floor() * yInterval;
    maxY = (maxY / yInterval).ceil() * yInterval;

    final single = spots.length == 1;
    final minX = single ? -0.5 : 0.0;
    final maxX = single ? 0.5 : (spots.length - 1).toDouble();
    final xStep = math.max(1, (spots.length / maxLabels).ceil());

    final labelStyle = TextStyle(fontSize: 10, color: palette.textTertiary);

    return SizedBox(
      height: height,
      child: LineChart(
        LineChartData(
          minX: minX,
          maxX: maxX,
          minY: minY,
          maxY: maxY,
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            horizontalInterval: yInterval,
            getDrawingHorizontalLine: (_) =>
                FlLine(color: palette.separator, strokeWidth: 1),
          ),
          titlesData: FlTitlesData(
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 22,
                interval: 1,
                getTitlesWidget: (value, meta) {
                  final i = value.round();
                  if ((value - i).abs() > 0.01 ||
                      i < 0 ||
                      i >= sortedDates.length) {
                    return const SizedBox.shrink();
                  }
                  final isLast = i == sortedDates.length - 1;
                  if (i % xStep != 0 && !isLast) {
                    return const SizedBox.shrink();
                  }
                  if (!isLast && sortedDates.length - 1 - i < xStep) {
                    // Keep the last label from colliding with its neighbour.
                    return const SizedBox.shrink();
                  }
                  final date = DateTime.parse(sortedDates[i]);
                  return SideTitleWidget(
                    meta: meta,
                    space: 6,
                    child: Text(dayLabel.format(date),
                        maxLines: 1, style: labelStyle),
                  );
                },
              ),
            ),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 44,
                interval: yInterval,
                getTitlesWidget: (value, meta) {
                  final text = value < 0
                      ? '−${CurrencyUtils.formatShort(value)}'
                      : CurrencyUtils.formatShort(value);
                  return SideTitleWidget(
                    meta: meta,
                    space: 6,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(text, maxLines: 1, style: labelStyle),
                    ),
                  );
                },
              ),
            ),
            topTitles:
                const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles:
                const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          ),
          borderData: FlBorderData(show: false),
          lineTouchData: LineTouchData(
            handleBuiltInTouches: true,
            getTouchedSpotIndicator: (bar, indexes) => indexes
                .map((_) => TouchedSpotIndicatorData(
                      FlLine(color: palette.separator, strokeWidth: 1),
                      FlDotData(
                        getDotPainter: (spot, percent, bar, index) =>
                            FlDotCirclePainter(
                          radius: 3.5,
                          color: palette.success,
                          strokeWidth: 0,
                          strokeColor: Colors.transparent,
                        ),
                      ),
                    ))
                .toList(),
            touchTooltipData: LineTouchTooltipData(
              getTooltipColor: (_) => palette.fieldOnCard,
              tooltipBorderRadius: BorderRadius.circular(10),
              getTooltipItems: (touched) => touched
                  .map((t) => LineTooltipItem(
                        CurrencyUtils.signed(t.y),
                        TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: palette.textPrimary,
                        ),
                      ))
                  .toList(),
            ),
          ),
          lineBarsData: [
            LineChartBarData(
              spots: spots,
              isCurved: spots.length > 2,
              preventCurveOverShooting: true,
              color: palette.success,
              barWidth: 2,
              isStrokeCapRound: true,
              dotData: FlDotData(
                show: true,
                checkToShowDot: (spot, bar) => spot.x == spots.last.x,
                getDotPainter: (spot, percent, bar, index) =>
                    FlDotCirclePainter(
                  radius: 3.5,
                  color: palette.success,
                  strokeWidth: 0,
                  strokeColor: Colors.transparent,
                ),
              ),
              belowBarData: BarAreaData(
                show: !single,
                color: palette.success.withValues(alpha: 0.12),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static double _niceInterval(double raw) {
    if (raw <= 0) return 1;
    final exp = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
    final f = raw / exp;
    final nice = f <= 1 ? 1 : (f <= 2 ? 2 : (f <= 5 ? 5 : 10));
    return nice * exp;
  }
}

/// Cash vs online revenue as a horizontal split bar with a legend.
class PaymentMethodsBar extends StatelessWidget {
  final List<SaleEntity> sales;
  const PaymentMethodsBar({super.key, required this.sales});

  @override
  Widget build(BuildContext context) {
    if (sales.isEmpty) return const SizedBox.shrink();
    final palette = context.palette;
    final l10n = AppLocalizations.of(context);

    final cashSales = sales.where((s) => s.paymentType == 'cash');
    final onlineSales = sales.where((s) => s.paymentType == 'online');
    final cashAmount =
        cashSales.fold<double>(0, (sum, s) => sum + s.discountedPrice);
    final onlineAmount =
        onlineSales.fold<double>(0, (sum, s) => sum + s.discountedPrice);

    // Share by amount; fall back to count when every amount is zero.
    double cashShare;
    final totalAmount = cashAmount + onlineAmount;
    if (totalAmount > 0) {
      cashShare = cashAmount / totalAmount;
    } else {
      final total = cashSales.length + onlineSales.length;
      cashShare = total == 0 ? 0 : cashSales.length / total;
    }
    final hasData = totalAmount > 0 || cashSales.isNotEmpty || onlineSales.isNotEmpty;
    final onlineShare = hasData ? 1 - cashShare : 0.0;

    final cashColor = palette.accentDeep;
    final onlineColor = Color.alphaBlend(
      palette.accentDeep.withValues(alpha: 0.35),
      palette.fieldOnCard,
    );

    final cashFlex = (cashShare * 1000).round();
    final onlineFlex = (onlineShare * 1000).round();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: Container(
            height: 12,
            color: palette.fieldOnCard,
            child: Row(
              children: [
                if (cashFlex > 0)
                  Expanded(flex: cashFlex, child: Container(color: cashColor)),
                if (cashFlex > 0 && onlineFlex > 0) const SizedBox(width: 2),
                if (onlineFlex > 0)
                  Expanded(
                      flex: onlineFlex, child: Container(color: onlineColor)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _LegendItem(
                color: cashColor,
                label: l10n?.cash ?? 'Cash',
                amount: cashAmount,
                share: cashShare,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _LegendItem(
                color: onlineColor,
                label: l10n?.online ?? 'Online',
                amount: onlineAmount,
                share: onlineShare,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _LegendItem extends StatelessWidget {
  final Color color;
  final String label;
  final double amount;
  final double share;

  const _LegendItem({
    required this.color,
    required this.label,
    required this.amount,
    required this.share,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Row(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 13, color: palette.textSecondary),
          ),
        ),
        const SizedBox(width: 6),
        Tooltip(
          message: CurrencyUtils.formatFull(amount),
          child: Text(
            CurrencyUtils.formatShort(amount),
            maxLines: 1,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: palette.textPrimary,
            ),
          ),
        ),
        const SizedBox(width: 4),
        Text(
          '${(share * 100).round()}%',
          maxLines: 1,
          style: TextStyle(fontSize: 12, color: palette.textTertiary),
        ),
      ],
    );
  }
}
