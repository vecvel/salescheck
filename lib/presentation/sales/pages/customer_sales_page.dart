import '../widgets/sale_row.dart';
import 'dart:math' as math;


import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/colors.dart';
import '../../../core/di/injection.dart';
import '../../../core/layout/adaptive.dart';
import '../../common/page_header.dart';
import '../../../core/utils/currency_utils.dart';
import '../../../domain/entities/sale_entity.dart';
import '../../customers/widgets/customer_credit_section.dart';
import '../../customers/widgets/customer_profile_header.dart';
import '../bloc/customer_bloc.dart';
import '../widgets/share_paylater_sheet.dart';
import '../../customers/credit/credit_format.dart';
import '../widgets/sale_detail_sheet.dart';
import '../../common/shimmer_loading.dart';
import '../../../../l10n/gen_l10n/app_localizations.dart';
import '../../common/empty_state_graphic.dart';

/// Customer detail: profile header ([CustomerProfileHeader], Feature A),
/// totals, credit section ([CustomerCreditSection], Feature B) and the
/// customer's sales. Opened by customer id.
class CustomerSalesPage extends StatelessWidget {
  final int customerId;
  const CustomerSalesPage({super.key, required this.customerId});

  void _refresh(BuildContext context) =>
      context.read<CustomerBloc>().add(FetchCustomerSales(customerId));

  String _dateFormat(BuildContext context, String pattern, DateTime date) {
    final locale = Localizations.localeOf(context).toString();
    try {
      return DateFormat(pattern, locale).format(date);
    } catch (_) {
      return DateFormat(pattern, 'en').format(date);
    }
  }

  String _rowSubtitle(BuildContext context, SaleEntity sale) {
    final l10n = AppLocalizations.of(context);
    // "₹750 due" for a part-paid sale, like Home.
    final status = saleStatusLabel(l10n, sale);
    final method = sale.paymentType == 'cash'
        ? l10n?.cash ?? 'Cash'
        : l10n?.online ?? 'Online';
    return '$status · $method · ${_dateFormat(context, 'MMM d, yyyy', sale.timestamp)}';
  }

  /// Opens the same read-only sale sheet as Home (Edit is inside it).
  void _openSale(BuildContext context, SaleEntity sale) {
    showSaleDetailSheet(
      context,
      sale,
      onChanged: () {
        if (context.mounted) _refresh(context);
      },
    );
  }

  void _showReminder(
    BuildContext context,
    SaleEntity sale,
    String name,
    String phone,
  ) {
    SharePaylaterSheet.show(
      context,
      customerName: sale.customerName ?? name,
      customerPhone: sale.customerPhone ?? phone,
      amount: sale.amountDue,
      productName: saleLabel(context, sale),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return BlocProvider(
      create: (context) =>
          sl<CustomerBloc>()..add(FetchCustomerSales(customerId)),
      child: Scaffold(
        backgroundColor: palette.page,
        body: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeader(context),
              Expanded(
                child: BlocBuilder<CustomerBloc, CustomerState>(
                  builder: (context, state) {
                    if (state is CustomerLoading) {
                      return const SalesListShimmer();
                    }

                    if (state is CustomerError) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: Text(
                            AppLocalizations.of(
                                  context,
                                )?.error(state.message) ??
                                'Error: ${state.message}',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: palette.danger),
                          ),
                        ),
                      );
                    }

                    if (state is CustomerSalesLoaded) {
                      return _buildLoaded(context, state);
                    }

                    return const SizedBox.shrink();
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    // Lines up with the body: its cards sit 16 in, inside the centred
    // readable column when a tablet shows one column (see _buildLoaded).
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final column =
            Adaptive.isTablet(context) && width < Adaptive.twoPaneWidth
            ? math.max(0.0, (width - Adaptive.readableWidth) / 2)
            : 0.0;
        return PageHeader(
          title: AppLocalizations.of(context)?.salesHistory ?? 'Sales History',
          inset: 16 + column,
        );
      },
    );
  }

  Widget _buildLoaded(BuildContext context, CustomerSalesLoaded state) {
    final palette = context.palette;
    final l10n = AppLocalizations.of(context);
    final summary = state.customer;
    final currentName = summary.displayName;

    final totalSpent = state.sales.fold<double>(
      0,
      (sum, s) => sum + s.discountedPrice,
    );
    final totalProfit = state.sales.fold<double>(0, (sum, s) => sum + s.profit);
    final pendingCount = summary.dueSalesCount;
    final bottomPadding = 32.0 + MediaQuery.of(context).padding.bottom;

    // ── Customer + totals card ─────────────────────
    final profileCard = Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      child: Container(
        decoration: BoxDecoration(
          color: palette.card,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            CustomerProfileHeader(
              summary: summary,
              onChanged: () => _refresh(context),
            ),
            Container(height: 1, color: palette.separator),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _Stat(
                      label: l10n?.totalSpent ?? 'Total Spent',
                      value: CurrencyUtils.formatShort(totalSpent),
                      tooltip: CurrencyUtils.formatFull(totalSpent),
                      color: palette.textPrimary,
                    ),
                  ),
                  _StatDivider(),
                  Expanded(
                    child: _Stat(
                      label: totalProfit < 0
                          ? (l10n?.totalLoss ?? 'Total Loss')
                          : (l10n?.yourProfit ?? 'Your Profit'),
                      value: CurrencyUtils.signed(totalProfit, short: true),
                      tooltip: CurrencyUtils.signed(totalProfit),
                      color: totalProfit < 0 ? palette.danger : palette.success,
                    ),
                  ),
                  _StatDivider(),
                  Expanded(
                    child: _Stat(
                      label: l10n?.pending ?? 'Pending',
                      value: '$pendingCount',
                      color: pendingCount > 0
                          ? palette.warning
                          : palette.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    // ── Credit (Feature B) ────────────────────
    final credit = CustomerCreditSection(
      summary: summary,
      onChanged: () => _refresh(context),
    );

    List<Widget> salesSlivers({required double labelTop}) => [
      // ── Empty State ───────────────────────────
      if (state.sales.isEmpty)
        SliverFillRemaining(
          hasScrollBody: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(24, 24, 24, bottomPadding),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  EmptyStateGraphic(size: 96),
                  const SizedBox(height: 14),
                  Text(
                    l10n?.noSalesFound ?? 'No sales found',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: palette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    l10n?.salesForThisCustomer ??
                        'Sales for this customer\nwill appear here.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.4,
                      color: palette.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        )
      else ...[
        // ── Section label ─────────────────────
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, labelTop, 20, 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    l10n?.transactions ?? 'Transactions',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: palette.textTertiary),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  l10n?.records(state.sales.length) ??
                      '${state.sales.length} records',
                  maxLines: 1,
                  style: TextStyle(fontSize: 13, color: palette.textTertiary),
                ),
              ],
            ),
          ),
        ),

        // ── Sale rows (one grouped card) ──────
        SliverPadding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, bottomPadding),
          sliver: SliverToBoxAdapter(
            child: Container(
              decoration: BoxDecoration(
                color: palette.card,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  for (int i = 0; i < state.sales.length; i++) ...[
                    if (i > 0) Container(height: 1, color: palette.separator),
                    SaleRow(
                      sale: state.sales[i],
                      subtitle: _rowSubtitle(context, state.sales[i]),
                      onTap: () => _openSale(context, state.sales[i]),
                      onRemind: () => _showReminder(
                        context,
                        state.sales[i],
                        currentName,
                        summary.phone,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    ];

    if (!Adaptive.isTablet(context)) {
      return CustomScrollView(
        slivers: [
          SliverToBoxAdapter(child: profileCard),
          SliverToBoxAdapter(child: credit),
          ...salesSlivers(labelTop: 20),
        ],
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        if (width >= Adaptive.twoPaneWidth) {
          // Two panes: customer and credit on the left, sales on the right.
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: _profilePaneWidth,
                child: CustomScrollView(
                  slivers: [
                    SliverToBoxAdapter(child: profileCard),
                    SliverPadding(
                      padding: EdgeInsets.only(bottom: bottomPadding),
                      sliver: SliverToBoxAdapter(child: credit),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: CustomScrollView(slivers: salesSlivers(labelTop: 4)),
              ),
            ],
          );
        }

        // Narrower tablets: one column centred at a readable width.
        final side = ((width - Adaptive.readableWidth) / 2).clamp(
          0.0,
          double.infinity,
        );
        Widget centred(Widget sliver) => SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: side),
          sliver: sliver,
        );
        return CustomScrollView(
          slivers: [
            centred(SliverToBoxAdapter(child: profileCard)),
            centred(SliverToBoxAdapter(child: credit)),
            for (final sliver in salesSlivers(labelTop: 20)) centred(sliver),
          ],
        );
      },
    );
  }

  /// Width of the customer + credit column in the two-pane tablet layout.
  static const double _profilePaneWidth = 380;
}

// ── Stats ──────────────────────────────────────────────────────────────────

class _StatDivider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      margin: const EdgeInsets.symmetric(vertical: 12),
      color: context.palette.separator,
    );
  }
}

class _Stat extends StatelessWidget {
  final String label;
  final String value;
  final String? tooltip;
  final Color color;

  const _Stat({
    required this.label,
    required this.value,
    required this.color,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final valueText = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(
        value,
        maxLines: 1,
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: color,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, color: palette.textTertiary),
          ),
          const SizedBox(height: 3),
          tooltip != null
              ? Tooltip(message: tooltip!, child: valueText)
              : valueText,
        ],
      ),
    );
  }
}

// ── Sale row (matches the home list) ─────────────────────────────────────────

