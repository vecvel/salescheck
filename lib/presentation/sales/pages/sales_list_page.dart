import '../widgets/sale_row.dart';
import '../../common/page_header.dart';
import '../../common/add_button.dart';
import '../../common/bottom_dock.dart';
import '../../common/split_pane.dart';
import '../../common/bulk_data_sheet.dart';
import '../../common/update_prompt.dart';
import 'dart:async';
import '../../../core/theme/app_icons.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/colors.dart';
import '../../../core/di/injection.dart';
import '../../../core/layout/adaptive.dart';
import '../../../core/network/preference_service.dart';
import '../../../core/utils/currency_utils.dart';
import '../../../domain/entities/sale_entity.dart';
import '../../../domain/premium/premium.dart';
import '../../../domain/repositories/product_repository.dart';
import '../../products/bloc/products_bloc.dart';
import '../../products/products_page.dart';
import '../../common/date_options_sheet.dart';
import '../bloc/sales_bloc.dart';
import '../widgets/share_paylater_sheet.dart';
import '../widgets/sale_detail_sheet.dart';
import '../../customers/credit/credit_format.dart';
import 'add_edit_sale_page.dart';
import 'analytics_page.dart';
import '../../assistant/assistant_page.dart';
import 'customers_page.dart';
import '../../settings/settings_page.dart';
import '../../common/shimmer_loading.dart';
import '../../../l10n/gen_l10n/app_localizations.dart';
import '../../common/empty_state_graphic.dart';

// Logo built from the same construction as scripts/generate_logo.py, drawn in
// the accent colour with the check knocked out of the page colour.
String _logoSvg(AppPalette p) => '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="90 80 360 330">
  <g fill="${_hex(p.accentInk)}">
    <rect x="140" y="270" width="50" height="110" rx="25"/>
    <rect x="215" y="190" width="50" height="190" rx="25"/>
    <rect x="290" y="110" width="50" height="270" rx="25"/>
  </g>
  <path d="M235 320L320 370L420 160" fill="none" stroke="${_hex(p.page)}" stroke-width="74" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M235 320L320 370L420 160" fill="none" stroke="${_hex(p.accentInk)}" stroke-width="50" stroke-linecap="round" stroke-linejoin="round"/>
</svg>
''';

String _hex(Color c) =>
    '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

/// True when [query] (already lower-case) matches the sale's label or the
/// name of any of its lines.
bool _saleMatches(SaleEntity sale, String query) {
  if (sale.productName.toLowerCase().contains(query)) return true;
  return sale.items.any((i) => i.name.toLowerCase().contains(query));
}

/// App shell: Products, Customers, Home, Analytics and Settings as bottom
/// tabs. Home is the centre tab and opens on launch; the Assistant opens from
/// the Home header. Tabs are built the first time they are opened; Home,
/// Products and Settings keep their state, Customers and Analytics reload each
/// time they open.
class SalesListPage extends StatefulWidget {
  const SalesListPage({super.key});

  @override
  State<SalesListPage> createState() => _SalesListPageState();
}

class _SalesListPageState extends State<SalesListPage> {
  static const int _productsTab = 0;
  static const int _customersTab = 1;
  static const int _homeTab = 2;
  static const int _analyticsTab = 3;
  static const int _settingsTab = 4;

  int _index = _homeTab;
  final Set<int> _opened = {_homeTab};
  final ValueNotifier<int> _homeRefresh = ValueNotifier(0);
  int _customersVisit = 0;
  int _analyticsVisit = 0;

  /// Bumped to rebuild Products with [_productsFilter] (e.g. from the Home
  /// low-stock card); a plain tab tap keeps the page as it was.
  int _productsVisit = 0;
  ProductFilter _productsFilter = ProductFilter.all;

  /// One long-lived catalogue subscription for the Home low-stock card and
  /// the Products tab badge, so neither flickers when Home rebuilds.
  StreamSubscription<List<ProductEntity>>? _productsSub;
  List<ProductEntity> _catalogue = const [];
  ValueListenable<StockSettings>? _stockSettings;

  /// Products low on stock (low, out or below zero) under the stock settings.
  final ValueNotifier<int> _lowStock = ValueNotifier(0);

  /// Tablets: each tab keeps its own stack of screens beside the side rail,
  /// so inner screens (a customer, the Assistant, Business) keep the rail.
  final _tabNavigators = List.generate(5, (_) => GlobalKey<NavigatorState>());

  /// Bumped each time a tab is opened or tapped again, so its split view
  /// starts with nothing selected ([TabVisit]).
  final _visits = List.generate(5, (_) => ValueNotifier<int>(0));

  /// Which tabs have an inner screen open (tablets only).
  final _innerOpen = List<bool>.filled(5, false);

  bool _canPopTab(int tab) => _tabNavigators[tab].currentState?.canPop() ?? false;

  void _syncInnerOpen() {
    var changed = false;
    for (var i = 0; i < _innerOpen.length; i++) {
      // An inner screen, or a page opened inside a split view's pane.
      final open =
          _canPopTab(i) ||
          PaneNavigator.canPopWithin(_tabNavigators[i].currentState);
      if (open != _innerOpen[i]) {
        _innerOpen[i] = open;
        changed = true;
      }
    }
    if (changed && mounted) setState(() {});
  }

  /// Back to the tab's first screen.
  void _popTabToRoot(int tab) =>
      _tabNavigators[tab].currentState?.popUntil((route) => route.isFirst);

  @override
  void initState() {
    super.initState();
    scheduleUpdateCheck(context);
    // Missing in widget tests that only register the sales stack.
    if (sl.isRegistered<ProductRepository>() &&
        sl.isRegistered<PreferenceService>()) {
      _stockSettings = sl<PreferenceService>().stockSettingsListenable
        ..addListener(_recountLowStock);
      _productsSub = sl<ProductRepository>().watchProducts().listen((list) {
        _catalogue = list;
        _recountLowStock();
      });
    }
  }

  void _recountLowStock() {
    final settings = _stockSettings?.value;
    if (settings == null) return;
    _lowStock.value =
        _catalogue.where((p) => isLowOnStock(p.status(settings))).length;
  }

  @override
  void dispose() {
    _productsSub?.cancel();
    _stockSettings?.removeListener(_recountLowStock);
    _lowStock.dispose();
    for (final v in _visits) {
      v.dispose();
    }
    _homeRefresh.dispose();
    super.dispose();
  }

  void _select(int index) {
    _visits[index].value++;
    if (index == _index) {
      // Tapping the open tab again goes back to its first screen.
      _popTabToRoot(index);
      return;
    }
    // A tab left on an inner screen comes back to it as it was.
    final inner = _canPopTab(index);
    setState(() {
      _index = index;
      _opened.add(index);
      if (index == _homeTab) _homeRefresh.value++;
      if (index == _customersTab && !inner) _customersVisit++;
      if (index == _analyticsTab && !inner) _analyticsVisit++;
    });
  }

  /// Opens the Products tab with [filter] applied, starting it fresh.
  void _openProducts(ProductFilter filter) {
    _popTabToRoot(_productsTab);
    setState(() {
      _productsFilter = filter;
      _productsVisit++;
      _index = _productsTab;
      _opened.add(_productsTab);
    });
  }

  void _openAddSale() {
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(builder: (context) => const AddEditSalePage()),
    ).then((_) {
      if (mounted) _homeRefresh.value++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).padding.bottom;
    // Tablets: tabs move to a rail on the left, pages get the full height.
    final tablet = Adaptive.isTablet(context);
    Widget tab(int i, Widget root) {
      if (!tablet) return root;
      return NotificationListener<NavigationNotification>(
        onNotification: (_) {
          _syncInnerOpen();
          return false;
        },
        child: Navigator(
          key: _tabNavigators[i],
          pages: [MaterialPage<void>(key: ValueKey('tab-$i'), child: root)],
          onDidRemovePage: (_) {},
        ),
      );
    }

    // In tab order: the list position is the tab id.
    final roots = <Widget>[
      _opened.contains(_productsTab)
          ? ProductsPage(
              key: ValueKey('products-$_productsVisit'),
              initialFilter: _productsFilter,
            )
          : const SizedBox.shrink(),
      _opened.contains(_customersTab)
          ? CustomersPage(key: ValueKey('customers-$_customersVisit'))
          : const SizedBox.shrink(),
      _HomeTab(
        refresh: _homeRefresh,
        onAddSale: _openAddSale,
        onOpenProducts: _openProducts,
        lowStock: _lowStock,
        stockSettings: _stockSettings,
      ),
      _opened.contains(_analyticsTab)
          ? AnalyticsPage(key: ValueKey('analytics-$_analyticsVisit'))
          : const SizedBox.shrink(),
      _opened.contains(_settingsTab)
          ? const SettingsPage()
          : const SizedBox.shrink(),
    ];
    final pages = IndexedStack(
      index: _index,
      children: [
        for (var i = 0; i < roots.length; i++)
          TabVisit(visits: _visits[i], child: tab(i, roots[i])),
      ],
    );
    final innerOpen = tablet && _innerOpen[_index];
    // Android back closes the open tab's inner screen before leaving the app.
    return PopScope(
      canPop: !innerOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        // A screen over the whole tab first, then a page inside a pane.
        final tab = _tabNavigators[_index].currentState;
        if (tab != null && tab.canPop()) {
          tab.maybePop();
        } else {
          PaneNavigator.popWithin(tab);
        }
      },
      child: Scaffold(
      backgroundColor: context.palette.page,
      body: Stack(
        children: [
          if (tablet)
            Row(
              children: [
                _SideRail(
                  index: _index,
                  onSelect: _select,
                  productsBadge: _lowStock,
                ),
                Expanded(child: pages),
              ],
            )
          else ...[
            pages,
            _BottomBar(
              index: _index,
              bottomInset: bottomInset,
              onSelect: _select,
              productsBadge: _lowStock,
            ),
          ],
        ],
      ),
      ),
    );
  }
}

class _HomeTab extends StatefulWidget {
  final ValueListenable<int> refresh;

  /// Switches to the Products tab with a filter (low-stock card).
  final ValueChanged<ProductFilter> onOpenProducts;

  /// Products low on stock, kept by the shell (see [_LowStockCard]).
  final ValueListenable<int> lowStock;
  final ValueListenable<StockSettings>? stockSettings;

  /// Opens New Sale (full screen, over the tabs).
  final VoidCallback onAddSale;

  const _HomeTab({
    required this.refresh,
    required this.onAddSale,
    required this.onOpenProducts,
    required this.lowStock,
    required this.stockSettings,
  });

  @override
  State<_HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<_HomeTab>
    with TickerProviderStateMixin, SplitSelection {
  DateTime _selectedDate = DateTime.now();
  bool _isAllDates = false;
  DateTimeRange? _selectedRange;
  late TabController _tabController;
  late final AnimationController _headerController;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  bool _searchOpen = false;

  /// Wide screens: the sale shown beside the list, once one is tapped.
  int? _selectedSaleId;

  @override
  void clearSelection() => _selectedSaleId = null;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(_onTabChanged);
    _headerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
      value: 1.0,
    );
    widget.refresh.addListener(_refresh);
    _searchController.addListener(() {
      setState(() {
        _searchQuery = _searchController.text.toLowerCase();
      });
    });
  }

  void _onTabChanged() {
    setState(() {});
  }

  void _refresh() {
    if (_isAllDates) {
      sl<SalesBloc>().add(FetchSales.all());
    } else if (_selectedRange != null) {
      sl<SalesBloc>().add(
          FetchSales.range(_selectedRange!.start, _selectedRange!.end));
    } else {
      sl<SalesBloc>().add(FetchSales(_selectedDate));
    }
  }

  // Safe stub for hot reload compatibility
  void _onTabAnimation() {}

  @override
  void dispose() {
    _tabController.animation?.removeListener(_onTabAnimation);
    _tabController.removeListener(_onTabChanged);
    _headerController.dispose();
    widget.refresh.removeListener(_refresh);
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  String _dateFormat(BuildContext context, String pattern, DateTime date) {
    final locale = Localizations.localeOf(context).toString();
    try {
      return DateFormat(pattern, locale).format(date);
    } catch (_) {
      return DateFormat(pattern, 'en').format(date);
    }
  }

  void _selectDate(BuildContext context, DateTime date) {
    setState(() {
      _selectedDate = date;
      _isAllDates = false;
      _selectedRange = null;
    });
    context.read<SalesBloc>().add(FetchSales(_selectedDate));
  }

  void _selectAllDates(BuildContext context) {
    setState(() {
      _isAllDates = true;
      _selectedRange = null;
    });
    context.read<SalesBloc>().add(FetchSales.all());
  }

  void _selectRange(BuildContext context, DateTimeRange range) {
    setState(() {
      _selectedRange = range;
      _isAllDates = false;
    });
    context.read<SalesBloc>().add(FetchSales.range(range.start, range.end));
  }

  bool _onScrollNotification(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical) return false;

    if (notification is ScrollUpdateNotification) {
      final dy = notification.scrollDelta ?? 0.0;
      // Scrolling down into content -> collapse immediately
      // Only collapse if list has enough scrollable content
      if (dy > 0 &&
          notification.metrics.pixels > 10 &&
          !notification.metrics.outOfRange &&
          notification.metrics.maxScrollExtent > 20) {
        if (_headerController.value > 0 && !_headerController.isAnimating) {
          _headerController.animateTo(0.0, curve: Curves.easeOutCubic);
        }
      } else if (dy < 0 &&
          notification.metrics.pixels <= 0 &&
          notification.metrics.extentBefore <= 0) {
        // Scrolled all the way back to the very first item (top of the list) -> reappear
        if (_headerController.value < 1.0 && !_headerController.isAnimating) {
          _headerController.animateTo(1.0, curve: Curves.easeOutCubic);
        }
      }
    } else if (notification is ScrollEndNotification) {
      // Stopped at the very first item at the top of the list -> ensure header is visible
      if (notification.metrics.pixels <= 0 &&
          notification.metrics.extentBefore <= 0 &&
          _headerController.value < 1.0 &&
          !_headerController.isAnimating) {
        _headerController.animateTo(1.0, curve: Curves.easeOutCubic);
      }
    }
    return false;
  }

  void _showReminder(BuildContext context, SaleEntity sale) {
    SharePaylaterSheet.show(
      context,
      customerName: sale.customerName ??
          AppLocalizations.of(context)?.customer ??
          'Customer',
      customerPhone: sale.customerPhone ?? '',
      amount: sale.amountDue,
      productName: saleLabel(context, sale),
    );
  }

  @override
  Widget build(BuildContext context) {

    return BlocProvider(
      create: (context) => sl<SalesBloc>()..add(FetchSales(_selectedDate)),
      child: Builder(
        builder: (context) {
          return Scaffold(
            backgroundColor: context.palette.page,
            body: Stack(
              children: [
                SafeArea(
                  bottom: false,
                  child: _twoPane(
                    context,
                    Column(
                    children: [
                      _buildHeader(context),
                      if (_searchOpen || _searchController.text.isNotEmpty)
                        _buildSearchBar(),
                      Expanded(
                        child: BlocBuilder<SalesBloc, SalesState>(
                          builder: (context, state) {
                            if (state is SalesLoading) {
                              return Column(
                                children: [
                                  _buildWeekStrip(context),
                                  if (_selectedRange != null)
                                    _buildActiveRangePill(context),
                                  const Expanded(child: SalesListShimmer()),
                                ],
                              );
                            } else if (state is SalesLoaded) {
                              return _buildLoaded(context, state);
                            } else if (state is SalesError) {
                              return Center(
                                child: Text('Error: ${state.message}'),
                              );
                            }
                            return const SizedBox.shrink();
                          },
                        ),
                      ),
                    ],
                  ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  /// Wide screens: the list on the left, the selected sale on the right.
  Widget _twoPane(BuildContext context, Widget list) => SplitPane(
    list: Stack(
      children: [
        list,
        AddButtonSlot(
          aboveTabBar: true,
          child: AddButton(
            label: AppLocalizations.of(context)?.newSale ?? 'New Sale',
            onTap: widget.onAddSale,
          ),
        ),
      ],
    ),
    detail: BlocBuilder<SalesBloc, SalesState>(
      builder: (context, state) {
        final sale = state is SalesLoaded ? _selectedSale(state.sales) : null;
        if (sale == null) {
          return PanePlaceholder(
            icon: AppIcons.receipt,
            text:
                AppLocalizations.of(context)?.paneSelectSale ??
                'Select a sale to see its details.',
          );
        }
        return SaleDetailPanel(
          key: ValueKey(sale.id),
          sale: sale,
          onChanged: _refresh,
        );
      },
    ),
  );

  /// The tapped sale, while it is still in [sales].
  SaleEntity? _selectedSale(List<SaleEntity> sales) {
    for (final s in sales) {
      if (s.id == _selectedSaleId) return s;
    }
    return null;
  }

  /// The Assistant is part of Premium: its button shows only with Premium.
  /// Without a Premium service (tests) it always shows.
  Widget _buildHeader(BuildContext context) {
    if (!sl.isRegistered<PremiumService>()) return _header(context, true);
    return ValueListenableBuilder<PremiumState>(
      valueListenable: sl<PremiumService>().state,
      builder: (context, premium, _) =>
          _header(context, premium.unlocks(PremiumFeature.assistant)),
    );
  }

  Widget _header(BuildContext context, bool assistant) {
    final l10n = AppLocalizations.of(context);
    return TabHeader(
      title: 'Salescheck',
      leading: SvgPicture.string(
        _logoSvg(context.palette),
        width: 28,
        height: 28,
      ),
      actions: [
        HeaderTile(
          key: const Key('home-search-toggle'),
          icon: AppIcons.search,
          label: l10n?.searchSales ?? 'Search sales',
          selected: _searchOpen,
          onTap: () {
            setState(() {
              _searchOpen = !_searchOpen;
              if (!_searchOpen) _searchController.clear();
            });
          },
        ),
        bulkDataTile(context, BulkKind.sales, onImported: _refresh),
        if (assistant)
          HeaderTile(
            key: const Key('home-assistant'),
            icon: AppIcons.aiChat,
            label: l10n?.assistant ?? 'Assistant',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const AssistantPage()),
            ),
          ),
      ],
    );
  }


  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Row(
        children: [
          Expanded(
            child: Container(
              height: 44,
              decoration: BoxDecoration(
                color: context.palette.fieldOnPage,
                borderRadius: BorderRadius.circular(12),
              ),
              child: TextField(
                controller: _searchController,
                autofocus: _searchOpen && _searchController.text.isEmpty,
                textAlignVertical: TextAlignVertical.center,
                style: TextStyle(
                  fontWeight: FontWeight.w500,
                  color: context.palette.textPrimary,
                  fontSize: 15,
                ),
                decoration: InputDecoration(
                  hintText: AppLocalizations.of(context)?.searchSales ??
                      'Search sales...',
                  hintStyle: TextStyle(
                    color: context.palette.textTertiary,
                    fontWeight: FontWeight.w400,
                    fontSize: 15,
                  ),
                  prefixIcon: AppIcon(
                    AppIcons.search,
                    size: 20,
                    color: context.palette.textTertiary,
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
            ),
          ),
          const SizedBox(width: 8),
          Semantics(
            button: true,
            label: AppLocalizations.of(context)?.cancel ?? 'Cancel',
            child: GestureDetector(
              onTap: () {
                FocusScope.of(context).unfocus();
                setState(() {
                  _searchOpen = false;
                  _searchController.clear();
                });
              },
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: context.palette.fieldOnPage,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: AppIcon(
                  AppIcons.close,
                  size: 21,
                  color: context.palette.textPrimary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Days ending today, or ending on the picked date when it falls
  /// outside the last week. Plus 'ALL' pill and calendar options button.
  Widget _buildWeekStrip(BuildContext context) {
    // Phones show 6 days; tablets show as many phone-sized pills as fit.
    return LayoutBuilder(builder: (context, constraints) {
    final count = Adaptive.isTablet(context)
        ? (((constraints.maxWidth - 32 - 40) / 61).floor() - 1).clamp(6, 21)
        : 6;
    final today = DateUtils.dateOnly(DateTime.now());
    final selected = DateUtils.dateOnly(_selectedDate);
    final inLastWeek = !selected.isAfter(today) &&
        today.difference(selected).inDays < count;
    final end = inLastWeek ? today : selected;
    final days =
        List.generate(count, (i) => end.subtract(Duration(days: count - 1 - i)));

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: () => _selectAllDates(context),
              child: _CompleteHistoryPill(selected: _isAllDates),
            ),
          ),
          const SizedBox(width: 5),
          for (final day in days) ...[
            Expanded(
              child: GestureDetector(
                onTap: () => _selectDate(context, day),
                child: _DayPill(
                  weekday: _dateFormat(context, 'EEEEE', day),
                  day: '${day.day}',
                  selected: !_isAllDates &&
                      _selectedRange == null &&
                      DateUtils.isSameDay(day, selected),
                  isToday: DateUtils.isSameDay(day, today),
                ),
              ),
            ),
            const SizedBox(width: 5),
          ],
          GestureDetector(
            onTap: () => _showDateOptionsSheet(context),
            child: Container(
              width: 40,
              height: 50,
              decoration: BoxDecoration(
                color: (_selectedRange != null)
                    ? context.palette.accentDeep
                    : context.palette.fieldOnPage,
                borderRadius: BorderRadius.circular(12),
              ),
              child: AppIcon(
                AppIcons.calendar,
                size: 20,
                color: (_selectedRange != null)
                    ? context.palette.onAccent
                    : context.palette.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
    });
  }

  void _showDateOptionsSheet(BuildContext context) {
    showDateOptionsSheet(
      context: context,
      selected: _isAllDates
          ? DateOption.completeHistory
          : _selectedRange != null
              ? DateOption.range
              : DateOption.specificDate,
      initialRange: _selectedRange,
      initialDate: _selectedDate,
      onRange: (range) => _selectRange(context, range),
      onDate: (date) => _selectDate(context, date),
      onCompleteHistory: () => _selectAllDates(context),
    );
  }

  Widget _buildActiveRangePill(BuildContext context) {
    if (_selectedRange == null) return const SizedBox.shrink();
    final s = _dateFormat(context, 'd MMM', _selectedRange!.start);
    final e = _dateFormat(context, 'd MMM yyyy', _selectedRange!.end);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: context.palette.tint(context.palette.page),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: context.palette.accentInk.withValues(alpha: 0.25),
                width: 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppIcon(
                  AppIcons.calendar,
                  size: 14,
                  color: context.palette.accentInk,
                ),
                const SizedBox(width: 6),
                Text(
                  '$s – $e',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: context.palette.accentInk,
                  ),
                ),
                const SizedBox(width: 6),
                GestureDetector(
                  onTap: () {
                    setState(() {
                      _selectedRange = null;
                      _selectedDate = DateTime.now();
                    });
                    context.read<SalesBloc>().add(FetchSales(_selectedDate));
                  },
                  child: Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: context.palette.accentInk.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: AppIcon(
                        AppIcons.close,
                        size: 10,
                        color: context.palette.accentInk,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoaded(BuildContext context, SalesLoaded state) {
    final allSales = state.sales;
    final filteredSales = _searchQuery.isNotEmpty
        ? allSales
            .where((s) => _saleMatches(s, _searchQuery))
            .toList()
        : allSales;

    final counts = [
      filteredSales.length,
      filteredSales.where((s) => s.status == 'paid').length,
      filteredSales.where((s) => s.status == 'pay later').length,
    ];

    List<SaleEntity> currentTabSales = filteredSales;
    if (_tabController.index == 1) {
      currentTabSales =
          filteredSales.where((s) => s.status == 'paid').toList();
    } else if (_tabController.index == 2) {
      currentTabSales =
          filteredSales.where((s) => s.status == 'pay later').toList();
    }

    // Pending = what is still owed (partly paid sales count their rest).
    final payLaterTotal =
        filteredSales.fold(0.0, (sum, s) => sum + s.amountDue);

    return Column(
      children: [
        AnimatedBuilder(
          animation: _headerController,
          builder: (context, child) {
            final v = _headerController.value;
            if (v == 0) return const SizedBox.shrink();
            return ClipRect(
              child: Align(
                alignment: Alignment.topCenter,
                heightFactor: v,
                child: Opacity(
                  opacity: v,
                  child: child,
                ),
              ),
            );
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildWeekStrip(context),
              if (_selectedRange != null) _buildActiveRangePill(context),
              _buildSummaryCard(context, currentTabSales, payLaterTotal),
              _LowStockCard(
                count: widget.lowStock,
                settings: widget.stockSettings,
                onOpen: widget.onOpenProducts,
              ),
              _buildFilterChips(counts),
            ],
          ),
        ),
        Expanded(
          child: NotificationListener<ScrollNotification>(
            onNotification: _onScrollNotification,
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildSalesList(context, state.sales, 'sales'),
                _buildSalesList(context, state.sales, 'paid'),
                _buildSalesList(context, state.sales, 'pay later'),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSummaryCard(
    BuildContext context,
    List<SaleEntity> sales,
    double payLaterTotal,
  ) {
    final l10n = AppLocalizations.of(context);
    final totalSales = sales.fold(
      0.0,
      (sum, item) => sum + item.discountedPrice,
    );
    final totalProfit = sales.fold(0.0, (sum, item) => sum + item.profit);

    final String dateLabel;
    if (_isAllDates) {
      dateLabel = l10n?.completeHistory ?? 'Complete History';
    } else if (_selectedRange != null) {
      final s = _dateFormat(context, 'd MMM', _selectedRange!.start);
      final e = _dateFormat(context, 'd MMM yyyy', _selectedRange!.end);
      dateLabel = '$s – $e';
    } else {
      final isToday = DateUtils.isSameDay(_selectedDate, DateTime.now());
      dateLabel = isToday
          ? l10n?.today ?? 'Today'
          : _dateFormat(context, 'd MMM yyyy', _selectedDate);
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 0),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      decoration: BoxDecoration(
        color: context.palette.card,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${l10n?.sales ?? 'Sales'} · $dateLabel',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 13, color: context.palette.textTertiary),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              CurrencyUtils.formatFull(totalSales),
              maxLines: 1,
              style: TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.6,
                color: context.palette.textPrimary,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Container(height: 1, color: context.palette.separator),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _MiniStat(
                  label: totalProfit < 0
                      ? l10n?.loss ?? 'Loss'
                      : l10n?.profit ?? 'Profit',
                  value: CurrencyUtils.signed(totalProfit, short: true),
                  fullValue: CurrencyUtils.signed(totalProfit),
                  color: totalProfit < 0 ? context.palette.danger : context.palette.success,
                ),
              ),
              Expanded(
                child: _MiniStat(
                  label: l10n?.count ?? 'Count',
                  value: '${sales.length}',
                  color: context.palette.textPrimary,
                ),
              ),
              Expanded(
                child: _MiniStat(
                  label: l10n?.pending ?? 'Pending',
                  value: CurrencyUtils.formatShort(payLaterTotal),
                  fullValue: CurrencyUtils.formatFull(payLaterTotal),
                  color: context.palette.warning,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChips(List<int> counts) {
    final l10n = AppLocalizations.of(context);
    final labels = [
      l10n?.sales ?? 'Sales',
      l10n?.paid ?? 'Paid',
      l10n?.payLater ?? 'Pay Later',
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: AnimatedBuilder(
        animation: _tabController.animation ?? _tabController,
        builder: (context, _) {
          final animVal = _tabController.animation?.value ??
              _tabController.index.toDouble();
          final activeIndex = animVal.round().clamp(0, 2);
          return Row(
            children: [
              for (int i = 0; i < labels.length; i++) ...[
                Flexible(
                  child: _FilterChip(
                    label: labels[i],
                    count: counts[i],
                    selected: i == activeIndex,
                    onTap: () => _tabController.animateTo(i),
                  ),
                ),
                if (i < labels.length - 1) const SizedBox(width: 8),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _buildSalesList(
    BuildContext context,
    List<SaleEntity> allSales,
    String filter,
  ) {
    List<SaleEntity> filteredSales = allSales;

    if (filter == 'paid') {
      filteredSales = allSales.where((s) => s.status == 'paid').toList();
    } else if (filter == 'pay later') {
      filteredSales = allSales.where((s) => s.status == 'pay later').toList();
    }

    if (_searchQuery.isNotEmpty) {
      filteredSales = filteredSales
          .where((s) => _saleMatches(s, _searchQuery))
          .toList();
    }

    if (filteredSales.isEmpty) {
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(32, 48, 32, 180),
        child: Center(
          child: EmptyStateGraphic(size: 120),
        ),
      );
    }

    final twoPane = SplitPane.isSplit(context);
    final selectedId = _selectedSale(allSales)?.id;
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 180),
      itemCount: filteredSales.length,
      itemBuilder: (context, index) {
        final sale = filteredSales[index];
        final isFirst = index == 0;
        final isLast = index == filteredSales.length - 1;
        final selected = twoPane && sale.id == selectedId;
        return Container(
          decoration: BoxDecoration(
            color: selected
                ? context.palette.tint(context.palette.card)
                : context.palette.card,
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(isFirst ? 16 : 0),
              bottom: Radius.circular(isLast ? 16 : 0),
            ),
          ),
          child: Column(
            children: [
              if (!isFirst)
                Container(
                  height: 1,
                  color: context.palette.separator,
                ),
              SaleRow(
                sale: sale,
                subtitle: _rowSubtitle(context, sale),
                onTap: twoPane
                    ? () => setState(() => _selectedSaleId = sale.id)
                    : () => showSaleDetailSheet(context, sale, onChanged: _refresh),
                onRemind: () => _showReminder(context, sale),
              ),
            ],
          ),
        );
      },
    );
  }

  String _rowSubtitle(BuildContext context, SaleEntity sale) {
    final l10n = AppLocalizations.of(context);
    // "₹750 due" instead of "Pay Later" once part of it is paid.
    final status = saleStatusLabel(l10n, sale);
    final method = sale.paymentType == 'cash'
        ? l10n?.cash ?? 'Cash'
        : l10n?.online ?? 'Online';
    return '$status · $method · ${_dateFormat(context, 'h:mm a', sale.timestamp)}';
  }
}

/// First pill of the Home week strip: shows the complete sales history.
class _CompleteHistoryPill extends StatelessWidget {
  final bool selected;

  const _CompleteHistoryPill({required this.selected});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      key: const Key('home-complete-history'),
      height: 50,
      decoration: BoxDecoration(
        color: selected ? palette.tint(palette.page) : palette.fieldOnPage,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Center(
        child: AppIcon(
          AppIcons.history,
          size: 22,
          color: selected ? palette.accentInk : palette.textPrimary,
          semanticLabel:
              AppLocalizations.of(context)?.completeHistory ??
                  'Complete History',
        ),
      ),
    );
  }
}

class _DayPill extends StatelessWidget {
  final String weekday;
  final String day;
  final bool selected;
  final bool isToday;

  const _DayPill({
    required this.weekday,
    required this.day,
    required this.selected,
    required this.isToday,
  });

  @override
  Widget build(BuildContext context) {
    final fg = selected ? context.palette.accentInk : context.palette.textPrimary;
    return Container(
      height: 50,
      decoration: BoxDecoration(
        color: selected ? context.palette.tint(context.palette.page) : context.palette.fieldOnPage,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            weekday,
            maxLines: 1,
            style: TextStyle(
              fontSize: 11,
              color: selected ? context.palette.accentInk : context.palette.textTertiary,
            ),
          ),
          Text(
            day,
            maxLines: 1,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: fg,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          // Small mark under today, so it stays findable when another day is picked.
          Container(
            width: 4,
            height: 4,
            margin: const EdgeInsets.only(top: 2),
            decoration: BoxDecoration(
              color: isToday ? context.palette.accentInk : Colors.transparent,
              shape: BoxShape.circle,
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final String label;
  final String value;
  final String? fullValue;
  final Color color;

  const _MiniStat({
    required this.label,
    required this.value,
    required this.color,
    this.fullValue,
  });

  @override
  Widget build(BuildContext context) {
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
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 12, color: context.palette.textTertiary),
        ),
        const SizedBox(height: 2),
        fullValue != null && fullValue != value
            ? Tooltip(message: fullValue!, child: valueText)
            : valueText,
      ],
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChip({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final fg = selected ? context.palette.accentInk : context.palette.textSecondary;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 36,
        padding: const EdgeInsets.only(left: 12, right: 6),
        decoration: BoxDecoration(
          color: selected ? context.palette.tint(context.palette.page) : context.palette.fieldOnPage,
          borderRadius: BorderRadius.circular(11),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Container(
              constraints: const BoxConstraints(minWidth: 22),
              height: 22,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected
                    ? context.palette.accentInk.withValues(alpha: 0.14)
                    : context.palette.textPrimary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(7),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: fg,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BottomTab extends StatelessWidget {
  final AppIconData icon;
  final String label;
  final Color base;
  final bool selected;
  final VoidCallback onTap;

  /// Count shown on the icon's corner (0 hides it).
  final int badge;

  const _BottomTab({
    super.key,
    required this.icon,
    required this.label,
    required this.base,
    required this.onTap,
    this.selected = false,
    this.badge = 0,
  });

  @override
  Widget build(BuildContext context) {
    final fg = selected ? context.palette.accentInk : context.palette.textTertiary;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Semantics(
        button: true,
        selected: selected,
        value: badge > 0 ? '$badge' : null,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // The bar behind is solid, so only the selected tile needs a fill.
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 48,
                  height: 34,
                  decoration: BoxDecoration(
                    color:
                        selected ? context.palette.tint(base) : Colors.transparent,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: AppIcon(icon, size: 22, color: fg),
                ),
                if (badge > 0)
                  Positioned(
                    top: -2,
                    right: 2,
                    child: Container(
                      constraints:
                          const BoxConstraints(minWidth: 16, minHeight: 16),
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: context.palette.warning,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        badge > 99 ? '99+' : '$badge',
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 10,
                          height: 1.2,
                          fontWeight: FontWeight.w700,
                          color: context.palette.page,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tablet navigation: the five tabs stacked down the left edge.
/// The side rail's width. On the Mac it is a little wider so the window
/// buttons above Home have the same space on their left, right and top.
double get _railWidth => MacWindowInset.applies ? 98 : 92;

class _SideRail extends StatelessWidget {
  final int index;
  final ValueChanged<int> onSelect;
  final ValueListenable<int> productsBadge;

  const _SideRail({
    required this.index,
    required this.onSelect,
    required this.productsBadge,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final p = context.palette;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final railColor = Color.lerp(p.page, Colors.black, isDark ? 0.25 : 0.03)!;
    // Home leads here; the phone bar keeps it in the middle, within thumb reach.
    final items = [
      (_SalesListPageState._homeTab, AppIcons.home, l10n?.home ?? 'Home'),
      (
        _SalesListPageState._productsTab,
        AppIcons.box,
        l10n?.products ?? 'Products',
      ),
      (
        _SalesListPageState._customersTab,
        AppIcons.users,
        l10n?.customers ?? 'Customers',
      ),
      (
        _SalesListPageState._analyticsTab,
        AppIcons.chart,
        l10n?.analytics ?? 'Analytics',
      ),
      (
        _SalesListPageState._settingsTab,
        AppIcons.cog,
        l10n?.settings ?? 'Settings',
      ),
    ];
    return Container(
      width: _railWidth,
      color: railColor,
      child: SafeArea(
        right: false,
        child: Column(
          children: [
            // Room for the window controls when the app runs in a window.
            // On the Mac they sit in the title area, just above Home.
            MacWindowDrag(
              child: SizedBox(
                width: double.infinity,
                height: MacWindowInset.applies ? MacWindowInset.height : 44,
              ),
            ),
            for (final (i, icon, label) in items) ...[
              SizedBox(
                width: _railWidth,
                child: i == _SalesListPageState._productsTab
                    ? ValueListenableBuilder<int>(
                        valueListenable: productsBadge,
                        builder: (context, badge, _) => _BottomTab(
                          key: const Key('tab-products'),
                          icon: icon,
                          label: label,
                          base: railColor,
                          badge: badge,
                          selected: index == i,
                          onTap: () => onSelect(i),
                        ),
                      )
                    : _BottomTab(
                        icon: icon,
                        label: label,
                        base: railColor,
                        selected: index == i,
                        onTap: () => onSelect(i),
                      ),
              ),
              const SizedBox(height: 22),
            ],
          ],
        ),
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  final int index;
  final double bottomInset;
  final ValueChanged<int> onSelect;

  /// Low-stock count shown as a badge on the Products tab.
  final ValueListenable<int> productsBadge;

  const _BottomBar({
    required this.index,
    required this.bottomInset,
    required this.onSelect,
    required this.productsBadge,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // Solid, in the bar colour shared with the docked buttons elsewhere,
    // with a hairline along the top.
    final p = context.palette;
    final barColor = BottomDock.barColor(context);

    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: barColor,
          border: Border(top: BorderSide(color: p.separator)),
        ),
        child: Padding(
            padding: EdgeInsets.fromLTRB(8, 6, 8, bottomInset + 8),
            child: Row(
              children: [
                for (final (i, icon, label) in [
                  (0, AppIcons.box, l10n?.products ?? 'Products'),
                  (1, AppIcons.users, l10n?.customers ?? 'Customers'),
                  (2, AppIcons.home, l10n?.home ?? 'Home'),
                  (3, AppIcons.chart, l10n?.analytics ?? 'Analytics'),
                  (4, AppIcons.cog, l10n?.settings ?? 'Settings'),
                ])
                  Expanded(
                    child: i == 0
                        ? ValueListenableBuilder<int>(
                            valueListenable: productsBadge,
                            builder: (context, badge, _) => _BottomTab(
                              key: const Key('tab-products'),
                              icon: icon,
                              label: label,
                              base: barColor,
                              badge: badge,
                              selected: index == i,
                              onTap: () => onSelect(i),
                            ),
                          )
                        : _BottomTab(
                            icon: icon,
                            label: label,
                            base: barColor,
                            selected: index == i,
                            onTap: () => onSelect(i),
                          ),
                  ),
              ],
            ),
          ),
      ),
    );
  }
}

/// Home card "N products low on stock": products that are low, out or below
/// zero (the set the Low stock filter shows). Hidden when the card is turned
/// off in Stock settings; opens Products filtered to Low stock. The count
/// comes from the shell's long-lived catalogue subscription, so the card
/// doesn't flicker when Home reloads.
class _LowStockCard extends StatelessWidget {
  final ValueListenable<int> count;
  final ValueListenable<StockSettings>? settings;
  final ValueChanged<ProductFilter> onOpen;

  const _LowStockCard({
    required this.count,
    required this.settings,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final settings = this.settings;
    if (settings == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: Listenable.merge([count, settings]),
      builder: (context, _) {
        final n = count.value;
        if (!settings.value.showLowStockOnHome || n == 0) {
          return const SizedBox.shrink();
        }
        return _buildCard(context, n, ProductFilter.low);
      },
    );
  }

  Widget _buildCard(BuildContext context, int count, ProductFilter filter) {
    final p = context.palette;
    final label = AppLocalizations.of(context)?.lowStockCard(count) ??
        '$count products low on stock';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      child: Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        child: GestureDetector(
          key: const Key('home-low-stock-card'),
          behavior: HitTestBehavior.opaque,
          onTap: () => onOpen(filter),
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: BoxDecoration(
              color: p.card,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: Color.alphaBlend(
                      p.warning.withValues(alpha: 0.14),
                      p.card,
                    ),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: AppIcon(AppIcons.box, size: 20, color: p.warning),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: p.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                AppIcon(
                  AppIcons.chevronRight,
                  size: 16,
                  color: p.textTertiary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
