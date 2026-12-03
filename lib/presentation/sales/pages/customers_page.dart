import '../../common/bulk_data_sheet.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import '../../../core/theme/app_icons.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../core/theme/colors.dart';
import '../../../core/di/injection.dart';
import '../../../core/layout/adaptive.dart';
import '../../../core/utils/avatar_utils.dart';
import '../../../core/theme/app_toast.dart';
import '../../../core/utils/currency_utils.dart';
import '../../../domain/entities/customer.dart';
import '../../customers/customer_draft.dart';
import '../../customers/customer_form.dart';
import '../bloc/customer_bloc.dart';
import '../widgets/share_paylater_sheet.dart';
import 'customer_sales_page.dart';
import '../../../../l10n/gen_l10n/app_localizations.dart';
import '../../common/add_button.dart';
import '../../common/empty_state_graphic.dart';
import '../../common/page_header.dart';
import '../../common/split_pane.dart';
import '../../../domain/repositories/customer_repository.dart';

class CustomersPage extends StatefulWidget {
  const CustomersPage({super.key});

  @override
  State<CustomersPage> createState() => _CustomersPageState();
}

class _CustomersPageState extends State<CustomersPage> with SplitSelection {
  final TextEditingController _searchController = TextEditingController();

  /// Search bar shown under the header, opened from the header's search icon
  /// (same pattern as Products and Home).
  bool _searchOpen = false;

  /// The bloc created by this page's BlocProvider.
  CustomerBloc? _bloc;

  /// Outstanding total across all customers; the search only filters the
  /// rows (on this page), so the card keeps showing the overall figure.
  double? _totalOutstanding;

  /// The customer shown beside the list on wide screens.
  int? _selectedId;

  @override
  void clearSelection() => _selectedId = null;

  /// Keeps the list current while a customer is open beside it.
  StreamSubscription<void>? _changes;

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      if (mounted) setState(() {});
    });
    if (sl.isRegistered<CustomerRepository>()) {
      _changes = sl<CustomerRepository>().watchCustomers().skip(1).listen(
        (_) => _bloc?.add(FetchCustomers(silent: true)),
      );
    }
  }

  @override
  void dispose() {
    _changes?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  /// The customer tapped, while it is still in [customers].
  int? _shownId(List<CustomerSummary> customers) {
    for (final c in customers) {
      if (c.id == _selectedId) return c.id;
    }
    return null;
  }

  void _toggleSearch() {
    setState(() {
      _searchOpen = !_searchOpen;
      if (!_searchOpen) _searchController.clear();
    });
  }

  void _closeSearch() {
    FocusScope.of(context).unfocus();
    setState(() {
      _searchOpen = false;
      _searchController.clear();
    });
  }

  Future<void> _addCustomer(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final result = await openCustomerForm(context);
    if (result == null || !context.mounted) return;
    switch (result.outcome) {
      case CustomerFormOutcome.saved:
        AppToast.showSuccess(
          context,
          title: l10n?.saved ?? 'Saved',
          description: result.customer.displayName,
        );
        _bloc?.add(FetchCustomers());
      case CustomerFormOutcome.openExisting:
        final id = result.customer.id;
        if (id != null) _openCustomerId(context, id);
      case CustomerFormOutcome.deleted || CustomerFormOutcome.archived:
        _bloc?.add(FetchCustomers());
    }
  }

  void _openCustomerId(BuildContext context, int id) {
    if (SplitPane.isSplit(context)) {
      setState(() => _selectedId = id);
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => CustomerSalesPage(customerId: id)),
    ).then((_) {
      if (context.mounted) _bloc?.add(FetchCustomers());
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    // Tablets have no bottom tab bar (tabs are a side rail).
    final tablet = Adaptive.isTablet(context);
    final bottomPadding = !tablet
        ? 180.0
        : 100.0 + bottomInset;

    return BlocProvider(
      create: (context) => _bloc = sl<CustomerBloc>()..add(FetchCustomers()),
      child: Scaffold(
        backgroundColor: palette.page,
        body: SafeArea(
          bottom: false,
          child: SplitPane(
            // The detail is a page of its own (the customer), not a sheet.
            carded: false,
            detail: BlocBuilder<CustomerBloc, CustomerState>(
              builder: (context, state) {
                final id = state is CustomersLoaded
                    ? _shownId(
                        filterCustomers(state.customers, _searchController.text),
                      )
                    : null;
                if (id == null) {
                  return PanePlaceholder(
                    icon: AppIcons.users,
                    text:
                        AppLocalizations.of(context)?.paneSelectCustomer ??
                        'Select a customer to see their sales and dues.',
                  );
                }
                return PaneNavigator(
                  key: ValueKey('customer-$id'),
                  root: CustomerSalesPage(customerId: id),
                );
              },
            ),
            list: Stack(
          children: [
            LayoutBuilder(
                builder: (context, constraints) {
                  final layout = _ListLayout.of(
                    tablet: tablet,
                    width: constraints.maxWidth,
                  );
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildHeader(context, layout.gutter),
                      if (_searchOpen) _buildSearchBar(context, layout),
                      Expanded(
                        child: BlocBuilder<CustomerBloc, CustomerState>(
                          builder: (context, state) {
                            if (state is CustomersLoaded) {
                              _totalOutstanding = state.customers.fold<double>(
                                0,
                                (sum, c) => sum + c.totalDue,
                              );
                            }

                            return CustomScrollView(
                              keyboardDismissBehavior:
                                  ScrollViewKeyboardDismissBehavior.onDrag,
                              slivers: [
                                if (_totalOutstanding != null)
                                  SliverToBoxAdapter(
                                    child: Padding(
                                      padding: EdgeInsets.fromLTRB(
                                        layout.gutter,
                                        4,
                                        layout.gutter,
                                        12,
                                      ),
                                      child: _OutstandingCard(
                                        total: _totalOutstanding!,
                                      ),
                                    ),
                                  ),
                                ..._buildBody(
                                  context,
                                  state,
                                  bottomPadding,
                                  layout,
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    ],
                  );
                },
              ),
            AddButtonSlot(
              aboveTabBar: true,
              child: Builder(
                builder: (context) => AddButton(
                  key: const Key('customers-add'),
                  label:
                      AppLocalizations.of(context)?.addCustomer ??
                      'Add customer',
                  onTap: () => _addCustomer(context),
                ),
              ),
            ),
          ],
        ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, double gutter) {
    final title = AppLocalizations.of(context)?.customers ?? 'Customers';

    final searchTile = HeaderTile(
      key: const Key('customers-search-toggle'),
      icon: AppIcons.search,
      label:
          AppLocalizations.of(context)?.searchCustomers ??
          'Search customers...',
      selected: _searchOpen,
      onTap: _toggleSearch,
    );

    return TabHeader(
      title: title,
      actions: [searchTile, bulkDataTile(context, BulkKind.customers)],
      inset: gutter,
    );
  }

  Widget _buildSearchBar(BuildContext context, _ListLayout layout) {
    final palette = context.palette;
    final l10n = AppLocalizations.of(context);
    final bar = Padding(
      padding: EdgeInsets.fromLTRB(layout.gutter, 0, layout.gutter, 12),
      child: Row(
        children: [
          Expanded(child: _buildSearchField(context)),
          const SizedBox(width: 8),
          Semantics(
            button: true,
            label: l10n?.cancel ?? 'Cancel',
            child: GestureDetector(
              key: const Key('customers-search-close'),
              onTap: _closeSearch,
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: palette.fieldOnPage,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: AppIcon(
                  AppIcons.close,
                  size: 21,
                  color: palette.textPrimary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
    // Spans the list's width on tablets too, so its edges line up.
    return bar;
  }

  Widget _buildSearchField(BuildContext context) {
    final palette = context.palette;
    return Container(
      height: 44,
      decoration: BoxDecoration(
        color: palette.fieldOnPage,
        borderRadius: BorderRadius.circular(12),
      ),
      alignment: Alignment.center,
      child: TextField(
        key: const Key('customers-search-field'),
        controller: _searchController,
        autofocus: _searchController.text.isEmpty,
        textAlignVertical: TextAlignVertical.center,
        cursorColor: palette.accentInk,
        style: TextStyle(
          fontWeight: FontWeight.w500,
          fontSize: 15,
          color: palette.textPrimary,
        ),
        decoration: InputDecoration(
          hintText:
              AppLocalizations.of(context)?.searchCustomers ??
              'Search customers...',
          hintStyle: TextStyle(
            color: palette.textTertiary,
            fontWeight: FontWeight.w400,
            fontSize: 15,
          ),
          prefixIcon: AppIcon(
            AppIcons.search,
            size: 20,
            color: palette.textTertiary,
          ),
          filled: false,
          border: InputBorder.none,
          focusedBorder: InputBorder.none,
          enabledBorder: InputBorder.none,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(
            vertical: 12,
            horizontal: 12,
          ),
        ),
      ),
    );
  }

  List<Widget> _buildBody(
    BuildContext context,
    CustomerState state,
    double bottomPadding,
    _ListLayout layout,
  ) {
    final palette = context.palette;
    final l10n = AppLocalizations.of(context);

    if (state is CustomerLoading) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Padding(
            padding: EdgeInsets.only(bottom: bottomPadding),
            child: Center(
              child: CircularProgressIndicator(color: palette.accentInk),
            ),
          ),
        ),
      ];
    }

    if (state is CustomerError) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(24, 0, 24, bottomPadding),
            child: Center(
              child: Text(
                l10n?.error(state.message) ?? 'Error: ${state.message}',
                textAlign: TextAlign.center,
                style: TextStyle(color: palette.danger),
              ),
            ),
          ),
        ),
      ];
    }

    if (state is CustomersLoaded) {
      final customers = filterCustomers(
        state.customers,
        _searchController.text,
      );
      if (customers.isEmpty) {
        return [
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(24, 24, 24, bottomPadding),
              child: Center(child: EmptyStateGraphic(size: 96)),
            ),
          ),
        ];
      }

      final shownId = SplitPane.isSplit(context) ? _shownId(customers) : null;
      Widget rowFor(CustomerSummary customer) => _CustomerRow(
        customer: customer,
        selected: customer.id == shownId,
        onTap: () => _openCustomerId(context, customer.id),
        onRemind: () => SharePaylaterSheet.show(
          context,
          customerName: customer.displayName,
          customerPhone: customer.phone,
          amount: customer.totalDue,
        ),
      );

      final rows = <Widget>[];
      final columns = layout.columns;
      for (int i = 0; i < customers.length; i += columns) {
        if (i > 0) {
          rows.add(Container(height: 1, color: palette.separator));
        }
        if (columns == 1) {
          rows.add(rowFor(customers[i]));
          continue;
        }
        // Wide tablets: two customers per line, split by a hairline.
        rows.add(
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (int c = 0; c < columns; c++) ...[
                  if (c > 0) Container(width: 1, color: palette.separator),
                  Expanded(
                    child: i + c < customers.length
                        ? rowFor(customers[i + c])
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          ),
        );
      }

      return [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            layout.gutter,
            0,
            layout.gutter,
            bottomPadding,
          ),
          sliver: SliverToBoxAdapter(
            child: Container(
              decoration: BoxDecoration(
                color: palette.card,
                borderRadius: BorderRadius.circular(16),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(children: rows),
            ),
          ),
        ),
      ];
    }

    return const [SliverToBoxAdapter(child: SizedBox.shrink())];
  }
}

/// Horizontal layout of the list: phones use a 16pt gutter and one column;
/// tablets centre the content (720 for one column, up to 1040 for two) so
/// amounts stay close to the names.
class _ListLayout {
  final bool tablet;
  final double gutter;
  final int columns;

  const _ListLayout._(this.tablet, this.gutter, this.columns);


  factory _ListLayout.of({required bool tablet, required double width}) {
    if (!tablet) return const _ListLayout._(false, 16, 1);
    final columns = Adaptive.columnsFor(width - 32, minTileWidth: 380, max: 2);
    final content = columns == 1
        ? Adaptive.readableWidth
        : Adaptive.twoColumnWidth;
    final gutter = ((width - content) / 2).clamp(16.0, double.infinity);
    return _ListLayout._(true, gutter, columns);
  }
}

class _OutstandingCard extends StatelessWidget {
  final double total;

  const _OutstandingCard({required this.total});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            AppLocalizations.of(context)?.totalOutstanding ??
                'Total Outstanding',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 13, color: palette.textTertiary),
          ),
          const SizedBox(height: 4),
          Tooltip(
            message: CurrencyUtils.formatFull(total),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                CurrencyUtils.formatShort(total),
                maxLines: 1,
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.5,
                  color: palette.warning,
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

class _CustomerRow extends StatelessWidget {
  final CustomerSummary customer;
  final VoidCallback onTap;
  final VoidCallback onRemind;

  /// Open beside the list on wide screens.
  final bool selected;

  const _CustomerRow({
    required this.customer,
    required this.onTap,
    required this.onRemind,
    this.selected = false,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = AppLocalizations.of(context);
    final name = customer.displayName;
    final hasCredit = customer.hasDue;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        color: selected ? palette.tint(palette.card) : null,
        padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
        child: Row(
          children: [
            NameAvatar(name: name, size: 36, fontSize: 15),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: palette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    customerSubtitle(customer.customer),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: palette.textTertiary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (hasCredit) ...[
              Tooltip(
                message: CurrencyUtils.formatFull(customer.totalDue),
                child: _Status(
                  label:
                      '${CurrencyUtils.formatShort(customer.totalDue)} ${l10n?.due ?? 'due'}',
                  subLabel: customer.dueSalesCount > 0
                      ? (l10n?.dueSalesCount(customer.dueSalesCount) ??
                            '${customer.dueSalesCount} sales')
                      : null,
                  color: palette.warning,
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: onRemind,
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: palette.fieldOnCard,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: AppIcon(
                    AppIcons.bell,
                    size: 19,
                    color: palette.warning,
                  ),
                ),
              ),
            ] else
              _Status(
                label: l10n?.paidOff ?? 'Paid Off',
                color: palette.success,
              ),
          ],
        ),
      ),
    );
  }
}

/// Right-hand status text of a customer row: the amount due (with how many
/// sales are unpaid underneath) or "Paid Off". Plain text, no badge; one
/// step smaller than the customer's name so the name stays the lead.
class _Status extends StatelessWidget {
  final String label;
  final String? subLabel;
  final Color color;

  const _Status({required this.label, this.subLabel, required this.color});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 120),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (subLabel != null) ...[
            const SizedBox(height: 2),
            Text(
              subLabel!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: palette.textTertiary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
