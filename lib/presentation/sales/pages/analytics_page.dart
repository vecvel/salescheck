import '../../common/page_header.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/app_icons.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/colors.dart';
import '../../../core/di/injection.dart';
import '../../../core/layout/adaptive.dart';
import '../../../core/utils/pdf_generator.dart';
import '../../../core/utils/currency_utils.dart';
import '../../../domain/entities/sale_entity.dart';
import '../../common/date_options_sheet.dart';
import '../bloc/analytics_bloc.dart';
import '../widgets/analytics_charts.dart';
import '../../../../l10n/gen_l10n/app_localizations.dart';

/// One entry of the Analytics "Top products" list.
class TopProduct {
  final String name;
  final double quantity;

  /// Σ lineTotal × (1 − sale discount / 100): what the line actually brought in.
  final double revenue;

  const TopProduct({
    required this.name,
    required this.quantity,
    required this.revenue,
  });
}

/// Aggregates every line of [sales] by product (or by name for lines that
/// are not linked to a product) and returns the [limit] best by revenue.
/// Sales without stored lines count as one manual line from their summary.
List<TopProduct> topProductsFor(List<SaleEntity> sales, {int limit = 5}) {
  final names = <String, String>{};
  final quantities = <String, double>{};
  final revenues = <String, double>{};
  for (final sale in sales) {
    final factor = 1 - sale.discount / 100;
    for (final item in sale.effectiveItems) {
      final key = item.productId != null
          ? 'p:${item.productId}'
          : 'n:${item.name.trim().toLowerCase()}';
      // Keep the first name seen; sales arrive newest first, so a renamed
      // product shows its latest name.
      names.putIfAbsent(key, () => item.name.trim());
      quantities[key] = (quantities[key] ?? 0) + item.quantity;
      revenues[key] = (revenues[key] ?? 0) + item.lineTotal * factor;
    }
  }
  final keys = revenues.keys.toList()
    ..sort((a, b) {
      final byRevenue = revenues[b]!.compareTo(revenues[a]!);
      return byRevenue != 0
          ? byRevenue
          : quantities[b]!.compareTo(quantities[a]!);
    });
  return [
    for (final key in keys.take(limit))
      TopProduct(
        name: names[key]!,
        quantity: quantities[key]!,
        revenue: revenues[key]!,
      ),
  ];
}

/// Quantity for display: whole numbers without decimals, otherwise up to 2.
String _formatQty(double qty) => NumberFormat('#,##0.##', 'en_US').format(qty);

/// The Analytics tab.
class AnalyticsPage extends StatefulWidget {
  const AnalyticsPage({super.key});

  @override
  State<AnalyticsPage> createState() => _AnalyticsPageState();
}

class _AnalyticsPageState extends State<AnalyticsPage> {
  // 0: Today, 1: Weekly, 2: Monthly (tabs); from the calendar sheet:
  // 3: Complete history, 4: Date range, 5: A specific day
  int _selectedTab = 0;
  DateTimeRange? _customRange;
  DateTime? _specificDate;
  late final AnalyticsBloc _analyticsBloc;

  @override
  void initState() {
    super.initState();
    _analyticsBloc = sl<AnalyticsBloc>();
    _fetchForTab(_selectedTab);
  }

  @override
  void dispose() {
    _analyticsBloc.close();
    super.dispose();
  }

  void _fetchForTab(int tab) {
    final now = DateTime.now();
    if (tab == 0) {
      _analyticsBloc.add(FetchAnalytics(now, now));
    } else if (tab == 1) {
      _analyticsBloc.add(FetchAnalytics(now.subtract(const Duration(days: 7)), now));
    } else if (tab == 2) {
      _analyticsBloc.add(FetchAnalytics(DateTime(now.year, now.month, 1), now));
    } else if (tab == 3) {
      _analyticsBloc.add(FetchAnalytics.all());
    } else if (tab == 4 && _customRange != null) {
      _analyticsBloc.add(FetchAnalytics(_customRange!.start, _customRange!.end));
    } else if (tab == 5 && _specificDate != null) {
      _analyticsBloc.add(FetchAnalytics(_specificDate, _specificDate));
    }
  }

  void _selectTab(int index) {
    if (_selectedTab == index) return;
    setState(() {
      _selectedTab = index;
    });
    _fetchForTab(index);
  }

  void _openDateOptions(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    showDateOptionsSheet(
      context: context,
      daySubtitle:
          l10n?.analyticsForDay ?? 'See analytics for a single day',
      completeHistorySubtitle:
          l10n?.analyticsAllTime ?? 'See analytics across all time',
      selected: switch (_selectedTab) {
        3 => DateOption.completeHistory,
        4 => DateOption.range,
        5 => DateOption.specificDate,
        _ => DateOption.none,
      },
      initialRange: _customRange,
      initialDate: _specificDate,
      onRange: (range) {
        setState(() {
          _selectedTab = 4;
          _customRange = range;
        });
        _fetchForTab(4);
      },
      onDate: (date) {
        setState(() {
          _selectedTab = 5;
          _specificDate = date;
        });
        _fetchForTab(5);
      },
      onCompleteHistory: () => _selectTab(3),
    );
  }

  String _currentTitle(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    switch (_selectedTab) {
      case 0:
        return l10n?.today ?? 'Today';
      case 1:
        return l10n?.weekly ?? 'Weekly';
      case 2:
        return l10n?.monthly ?? 'Monthly';
      case 3:
        return l10n?.completeHistory ?? 'Complete History';
      case 4:
        if (_customRange != null) {
          final locale = Localizations.localeOf(context).toString();
          final s = DateFormat('d MMM', locale).format(_customRange!.start);
          final e = DateFormat('d MMM yyyy', locale).format(_customRange!.end);
          return '$s – $e';
        }
        return l10n?.dateRange ?? 'Date Range';
      case 5:
        if (_specificDate != null) {
          final locale = Localizations.localeOf(context).toString();
          return DateFormat('d MMM yyyy', locale).format(_specificDate!);
        }
        return l10n?.pickSpecificDate ?? 'Pick a Specific Date';
      default:
        return l10n?.today ?? 'Today';
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = AppLocalizations.of(context);
    final titles = [
      l10n?.today ?? 'Today',
      l10n?.weekly ?? 'Weekly',
      l10n?.monthly ?? 'Monthly',
    ];
    final tablet = Adaptive.isTablet(context);
    // Tablets show tabs in a side rail, so there's no bottom bar to clear.
    final bottomPadding = !tablet
        ? 180.0
        : 32.0 + MediaQuery.of(context).padding.bottom;

    final currentTitle = _currentTitle(context);

    return BlocProvider.value(
      value: _analyticsBloc,
      child: Scaffold(
        backgroundColor: palette.page,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              TabHeader(
                title: l10n?.analytics ?? 'Analytics',
                actions: [_ExportButton(title: currentTitle)],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: Row(
                    children: [
                      Expanded(
                        child: _SegmentedControl(
                          labels: titles,
                          selected: _selectedTab < 3 ? _selectedTab : -1,
                          onSelected: _selectTab,
                        ),
                      ),
                      const SizedBox(width: 8),
                      _PeriodIconButton(
                        key: const Key('analytics-date-options'),
                        icon: AppIcons.calendar,
                        semanticLabel: l10n?.selectPeriod ?? 'Select Period',
                        selected: _selectedTab >= 3,
                        onTap: () => _openDateOptions(context),
                      ),
                    ],
                  ),
              ),
              if (_selectedTab >= 3)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: palette.fieldOnPage,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AppIcon(
                                _selectedTab == 3
                                    ? AppIcons.history
                                    : AppIcons.calendar,
                                size: 14,
                                color: palette.accentInk),
                            const SizedBox(width: 6),
                            Text(
                              currentTitle,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: palette.textPrimary,
                              ),
                            ),
                            const SizedBox(width: 8),
                            GestureDetector(
                              onTap: () => _selectTab(0),
                              child: AppIcon(AppIcons.close,
                                  size: 14, color: palette.textTertiary),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: _AnalyticsContentView(
                  title: currentTitle,
                  bottomPadding: bottomPadding,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Export PDF, available once the selected period has loaded sales.
class _ExportButton extends StatelessWidget {
  final String title;

  const _ExportButton({required this.title});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return BlocBuilder<AnalyticsBloc, AnalyticsState>(
      builder: (context, state) {
        // Not while another period is loading: the sales on screen would
        // still be the previous period's, exported under the new title.
        final ready =
            state is AnalyticsLoaded && !state.pending && state.sales.isNotEmpty;
        return Opacity(
          opacity: ready ? 1 : 0.45,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: ready
                ? () => PdfGenerator.generateAndShareReport(state.sales, title,
                    expenses: state.expenses)
                : null,
            child: Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: palette.fieldOnPage,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppIcon(AppIcons.doc,
                      size: 16, color: palette.textPrimary),
                  const SizedBox(width: 6),
                  Text(
                    AppLocalizations.of(context)?.exportPdf ?? 'Export PDF',
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: palette.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

// ── Period icon button ─────────────────────────────────────────────────────────

/// Square calendar button beside the segmented control. Filled with the
/// accent while a period picked from its sheet is the one shown.
class _PeriodIconButton extends StatelessWidget {
  final AppIconData icon;
  final String semanticLabel;
  final bool selected;
  final VoidCallback onTap;

  const _PeriodIconButton({
    super.key,
    required this.icon,
    required this.semanticLabel,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: selected ? palette.accentDeep : palette.fieldOnPage,
            borderRadius: BorderRadius.circular(12),
          ),
          child: AppIcon(
            icon,
            size: 20,
            color: selected ? palette.onAccent : palette.textPrimary,
            semanticLabel: semanticLabel,
          ),
        ),
      ),
    );
  }
}

// ── Segmented control ──────────────────────────────────────────────────────────

class _SegmentedControl extends StatelessWidget {
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelected;

  const _SegmentedControl({
    required this.labels,
    required this.selected,
    required this.onSelected,
  });

  Widget _buildLabel(
    BuildContext context,
    String text,
    bool isSelected,
    AppPalette palette,
  ) {
    final color = isSelected ? palette.textPrimary : palette.textTertiary;
    return Center(
      child: AnimatedDefaultTextStyle(
        duration: const Duration(milliseconds: 180),
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: color,
        ),
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      height: 40,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: palette.fieldOnPage,
        borderRadius: BorderRadius.circular(12),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final count = labels.length;
          final tabWidth = constraints.maxWidth / count;
          final tabHeight = constraints.maxHeight;

          return Stack(
            children: [
              // Sliding white/card background indicator
              if (selected >= 0 && selected < count)
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeInOutCubic,
                  left: selected * tabWidth,
                  top: 0,
                  width: tabWidth,
                  height: tabHeight,
                  child: Container(
                    decoration: BoxDecoration(
                      color: palette.card,
                      borderRadius: BorderRadius.circular(9),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.04),
                          blurRadius: 4,
                          offset: const Offset(0, 1),
                        ),
                      ],
                    ),
                  ),
                ),
              // Tab items
              Row(
                children: [
                  for (int i = 0; i < count; i++)
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => onSelected(i),
                        child: Container(
                          height: tabHeight,
                          alignment: Alignment.center,
                          child: _buildLabel(
                            context,
                            labels[i],
                            i == selected,
                            palette,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

// ── Tab body ───────────────────────────────────────────────────────────────────

class _AnalyticsContentView extends StatelessWidget {
  final String title;
  final double bottomPadding;

  const _AnalyticsContentView({
    required this.title,
    required this.bottomPadding,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = AppLocalizations.of(context);

    return BlocBuilder<AnalyticsBloc, AnalyticsState>(
      builder: (context, state) {
        if (state is AnalyticsLoading) {
          return Center(
            child: CircularProgressIndicator(color: palette.accentInk),
          );
        }

        if (state is AnalyticsError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                l10n?.error(state.message) ?? 'Error: ${state.message}',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: palette.danger),
              ),
            ),
          );
        }

        if (state is AnalyticsLoaded) {
          // A period with expenses but no sales still shows its totals.
          if (state.sales.isEmpty && state.expenses == 0) {
            return _EmptyState(
              title: title,
              bottomPadding: bottomPadding,
            );
          }

          final topProducts = topProductsFor(state.sales);
          final profit = state.totalProfit;
          final netProfit = state.netProfit;

          final stats = _Card(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: IntrinsicHeight(
              child: Row(
                children: [
                  Expanded(
                    child: _Stat(
                      label: l10n?.revenue ?? 'Revenue',
                      value: CurrencyUtils.formatShort(state.totalSales),
                      tooltip: CurrencyUtils.formatFull(state.totalSales),
                      color: palette.textPrimary,
                    ),
                  ),
                  const _VSeparator(),
                  Expanded(
                    child: _Stat(
                      label: l10n?.profit ?? 'Profit',
                      value: CurrencyUtils.signed(profit, short: true),
                      tooltip: CurrencyUtils.signed(profit),
                      color: profit < 0 ? palette.danger : palette.success,
                    ),
                  ),
                  const _VSeparator(),
                  Expanded(
                    child: _Stat(
                      label: l10n?.transactions ?? 'Transactions',
                      value: '${state.count}',
                      tooltip: l10n?.totalTransactions ?? 'Total Transactions',
                      color: palette.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          );

          // Expenses & net profit
          final costs = _Card(
            key: const Key('analytics-net-profit-card'),
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: IntrinsicHeight(
              child: Row(
                children: [
                  Expanded(
                    child: _Stat(
                      label: l10n?.expenses ?? 'Expenses',
                      value: CurrencyUtils.formatShort(state.expenses),
                      tooltip: CurrencyUtils.formatFull(state.expenses),
                      color: palette.textPrimary,
                    ),
                  ),
                  const _VSeparator(),
                  Expanded(
                    child: _Stat(
                      label: l10n?.netProfit ?? 'Net profit',
                      value: CurrencyUtils.signed(netProfit, short: true),
                      tooltip: CurrencyUtils.signed(netProfit),
                      color: netProfit < 0 ? palette.danger : palette.success,
                    ),
                  ),
                ],
              ),
            ),
          );

          final trend = state.sales.isEmpty
              ? null
              : _Card(
                  padding: const EdgeInsets.fromLTRB(12, 14, 16, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(left: 4, bottom: 10),
                        child: _CardLabel(l10n?.profitTrend ?? 'Profit Trend'),
                      ),
                      ProfitLineChart(sales: state.sales),
                    ],
                  ),
                );

          final payments = state.sales.isEmpty
              ? null
              : _Card(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _CardLabel(l10n?.paymentMethods ?? 'Payment Methods'),
                      const SizedBox(height: 10),
                      PaymentMethodsBar(sales: state.sales),
                    ],
                  ),
                );

          // Top products (by revenue)
          final topHeader = Padding(
            padding: const EdgeInsets.only(left: 4, right: 4, bottom: 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    l10n?.topProducts ?? 'Top products',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      color: palette.textTertiary,
                    ),
                  ),
                ),
                Text(
                  l10n?.top5 ?? 'Top 5',
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 12,
                    color: palette.textTertiary,
                  ),
                ),
              ],
            ),
          );
          final topCard = topProducts.isEmpty
              ? null
              : _Card(
                  child: Column(
                    children: [
                      for (int i = 0; i < topProducts.length; i++) ...[
                        if (i > 0)
                          Container(
                            height: 1,
                            color: palette.separator,
                          ),
                        _RankRow(
                          rank: i + 1,
                          name: topProducts[i].name,
                          subtitle: l10n?.soldCount(
                                _formatQty(topProducts[i].quantity),
                              ) ??
                              '${_formatQty(topProducts[i].quantity)} sold',
                          amount: topProducts[i].revenue,
                        ),
                      ],
                    ],
                  ),
                );

          if (!Adaptive.isTablet(context)) {
            return ListView(
              padding: EdgeInsets.fromLTRB(16, 4, 16, bottomPadding),
              children: [
                stats,
                const SizedBox(height: 12),
                costs,
                if (trend != null) ...[const SizedBox(height: 12), trend],
                if (payments != null) ...[
                  const SizedBox(height: 12),
                  payments,
                ],
                if (topCard != null) ...[
                  const SizedBox(height: 20),
                  topHeader,
                  topCard,
                ],
              ],
            );
          }

          // Tablets: all stats in one row; the chart beside payments and top
          // products when there's room, otherwise the cards two across.
          final top = topCard == null
              ? null
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [topHeader, topCard],
                );
          return LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= Adaptive.twoPaneWidth;
              final columns = Adaptive.columnsFor(
                constraints.maxWidth - 32,
                max: 2,
              );
              return ListView(
                padding: EdgeInsets.fromLTRB(16, 4, 16, bottomPadding),
                children: [
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(flex: 3, child: stats),
                        const SizedBox(width: 12),
                        Expanded(flex: 2, child: costs),
                      ],
                    ),
                  ),
                  if (wide && trend != null && payments != null) ...[
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 3, child: trend),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              payments,
                              if (top != null) ...[
                                const SizedBox(height: 12),
                                top,
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ] else ...[
                    if (trend != null) ...[const SizedBox(height: 12), trend],
                    _CardGrid(
                      columns: columns,
                      children: [?payments, ?top],
                    ),
                  ],
                ],
              );
            },
          );
        }

        return const SizedBox.shrink();
      },
    );
  }
}

/// Cards in rows of [columns], top-aligned, each row after a 12pt gap.
class _CardGrid extends StatelessWidget {
  final int columns;
  final List<Widget> children;

  const _CardGrid({required this.columns, required this.children});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < children.length; i += columns) ...[
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var j = i; j < i + columns; j++) ...[
                if (j > i) const SizedBox(width: 12),
                Expanded(
                  child: j < children.length
                      ? children[j]
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

// ── Pieces ─────────────────────────────────────────────────────────────────────

class _Card extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const _Card({super.key, required this.child, this.padding = EdgeInsets.zero});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: context.palette.card,
        borderRadius: BorderRadius.circular(16),
      ),
      child: child,
    );
  }
}

class _CardLabel extends StatelessWidget {
  final String text;
  const _CardLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: 13, color: context.palette.textTertiary),
    );
  }
}

class _VSeparator extends StatelessWidget {
  const _VSeparator();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      margin: const EdgeInsets.symmetric(vertical: 4),
      color: context.palette.separator,
    );
  }
}

class _Stat extends StatelessWidget {
  final String label;
  final String value;
  final String tooltip;
  final Color color;

  const _Stat({
    required this.label,
    required this.value,
    required this.tooltip,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, color: context.palette.textTertiary),
          ),
          const SizedBox(height: 4),
          Tooltip(
            message: tooltip,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                  color: color,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RankRow extends StatelessWidget {
  final int rank;
  final String name;
  final String subtitle;
  final double amount;

  const _RankRow({
    required this.rank,
    required this.name,
    required this.subtitle,
    required this.amount,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: palette.fieldOnCard,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '$rank',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: palette.textSecondary,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: palette.textTertiary),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 130),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                CurrencyUtils.formatFull(amount),
                maxLines: 1,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: palette.textPrimary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Empty State ────────────────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  final String title;
  final double bottomPadding;

  const _EmptyState({required this.title, required this.bottomPadding});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomPadding / 2),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: palette.fieldOnPage,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: AppIcon(
                  AppIcons.chart,
                  size: 30,
                  color: palette.textTertiary,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                AppLocalizations.of(context)?.noDataForPeriod(title) ??
                    'No data for $title',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: palette.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                AppLocalizations.of(context)?.salesRecordedInThisPeriod ??
                    'Sales recorded in this period\nwill appear here.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: palette.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
