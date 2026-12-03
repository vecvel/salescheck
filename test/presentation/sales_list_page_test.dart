import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vecvel_daily_sales/data/ai/ai_settings_store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vecvel_daily_sales/core/di/injection.dart';
import 'package:vecvel_daily_sales/core/network/preference_service.dart';
import 'package:vecvel_daily_sales/core/theme/app_icons.dart';
import 'package:vecvel_daily_sales/core/utils/currency_utils.dart';
import 'package:vecvel_daily_sales/domain/entities/sale_entity.dart';
import 'package:vecvel_daily_sales/domain/premium/premium.dart';
import 'package:vecvel_daily_sales/domain/repositories/sales_repository.dart';
import 'package:vecvel_daily_sales/l10n/gen_l10n/app_localizations.dart';
import 'package:vecvel_daily_sales/presentation/sales/bloc/sales_bloc.dart';
import 'package:vecvel_daily_sales/presentation/sales/pages/sales_list_page.dart';
import 'package:vecvel_daily_sales/presentation/sales/widgets/sale_detail_sheet.dart';

import 'fake_premium.dart';

class _FakeSalesRepository implements SalesRepository {
  final List<DateTime> requestedDates = [];
  bool requestedAllSales = false;
  final List<SaleEntity> sales;

  _FakeSalesRepository(this.sales);

  @override
  Future<List<SaleEntity>> getSalesByDate(DateTime date) async {
    requestedDates.add(date);
    return sales;
  }

  @override
  Future<List<SaleEntity>> getAllSales() async {
    requestedAllSales = true;
    return sales;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

SaleEntity _sale(int id, String name, double cost, double price, String status, String type) =>
    SaleEntity(
      id: id,
      productName: name,
      buyingPrice: cost,
      sellingPrice: price,
      discountedPrice: price,
      discount: 0,
      paymentType: type,
      status: status,
      customerName: status == 'pay later' ? 'Someone' : null,
      customerPhone: status == 'pay later' ? '1234567890' : null,
      timestamp: DateTime.now(),
    );

void main() {
  late _FakeSalesRepository repo;

  setUp(() async {
    await sl.reset();
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    repo = _FakeSalesRepository([
      _sale(1, 'Cotton saree', 900, 1250, 'paid', 'cash'),
      _sale(2, 'Phone cover', 200, 400, 'pay later', 'cash'),
      _sale(3, 'Rice 5 kg', 280, 320, 'paid', 'online'),
    ]);
    sl.registerLazySingleton(() => PreferenceService(prefs));
    sl.registerLazySingleton(
      () => AiSettingsStore(prefs, keys: _NoKeys()),
    );
    sl.registerLazySingleton<SalesRepository>(() => repo);
    sl.registerLazySingleton(() => SalesBloc(repository: sl()));
  });

  Future<void> pumpHome(
    WidgetTester tester, {
    Size size = const Size(1179, 2556),
    double ratio = 3,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = ratio;
    addTearDown(tester.view.reset);
    // The test font is wider than Figtree; layout overflow is checked on device, not here.
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.exceptionAsString().contains('overflowed')) return;
      previous?.call(details);
    };
    addTearDown(() => FlutterError.onError = previous);
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(375, 812),
        builder: (_, _) => const MaterialApp(
          localizationsDelegates: [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: SalesListPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openSearch(WidgetTester tester) async {
    if (find.byType(TextField).evaluate().isEmpty) {
      await tester.tap(find.byKey(const Key('home-search-toggle')));
      await tester.pumpAndSettle();
    }
  }

  testWidgets('Assistant button sits right of search and opens the Assistant', (tester) async {
    await pumpHome(tester);
    final search = tester.getCenter(find.byKey(const Key('home-search-toggle')));
    final assistant = tester.getCenter(find.byKey(const Key('home-assistant')));
    expect(assistant.dx, greaterThan(search.dx));
    expect(assistant.dy, search.dy);
    expect(find.text('Settings'), findsOneWidget);

    await tester.tap(find.byKey(const Key('home-assistant')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('assistant-empty')), findsOneWidget);

    await tester.tap(find.byKey(const Key('assistant-back')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('assistant-empty')), findsNothing);
    expect(find.byKey(const Key('home-assistant')), findsOneWidget);
  });

  testWidgets('the Assistant button shows only with Premium', (tester) async {
    final premium = FakePremium();
    sl.registerSingleton<PremiumService>(premium);
    addTearDown(() => sl.unregister<PremiumService>());
    await pumpHome(tester);
    expect(find.byKey(const Key('home-assistant')), findsNothing);

    premium.current = const PremiumState(available: true, active: true);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home-assistant')), findsOneWidget);
  });

  testWidgets('on a tablet inner screens keep the side rail', (tester) async {
    // iPad Pro 13-inch, portrait.
    await pumpHome(tester, size: const Size(2064, 2752), ratio: 2);
    Finder newSale() => find.byWidgetPredicate(
          (w) => w is Semantics && w.properties.label == 'New Sale',
        );
    expect(newSale(), findsOneWidget);

    await tester.tap(find.byKey(const Key('home-assistant')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('assistant-empty')), findsOneWidget);
    expect(find.byKey(const Key('tab-products')), findsOneWidget);
    expect(newSale(), findsNothing);

    // Tapping the open tab again goes back to its first screen.
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('assistant-empty')), findsNothing);
    expect(find.byKey(const Key('home-assistant')), findsOneWidget);
    expect(newSale(), findsOneWidget);
  });

  testWidgets('wide screens show a sale beside the list only once tapped', (
    tester,
  ) async {
    // iPad Pro 13-inch, landscape.
    await pumpHome(tester, size: const Size(2752, 2064), ratio: 2);
    expect(find.byKey(const Key('split-placeholder')), findsOneWidget);
    expect(find.byType(SaleDetailPanel), findsNothing);

    await tester.tap(find.text('Phone cover'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('split-placeholder')), findsNothing);
    expect(find.byType(SaleDetailPanel), findsOneWidget);

    // Coming back to the tab (here, tapping it again) starts afresh.
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('split-placeholder')), findsOneWidget);
    expect(find.byType(SaleDetailPanel), findsNothing);
  });

  testWidgets('loads today\'s sales and lists them', (tester) async {
    await pumpHome(tester);
    expect(repo.requestedDates, isNotEmpty);
    expect(DateUtils.isSameDay(repo.requestedDates.first, DateTime.now()), isTrue);
    expect(find.text('Cotton saree'), findsOneWidget);
    expect(find.text('Phone cover'), findsOneWidget);
    expect(find.text('Rice 5 kg'), findsOneWidget);
  });

  testWidgets('Paid and Pay Later filters show only matching sales', (tester) async {
    await pumpHome(tester);
    await tester.tap(find.text('Paid'));
    await tester.pumpAndSettle();
    expect(find.text('Cotton saree'), findsOneWidget);
    expect(find.text('Phone cover'), findsNothing);

    await tester.tap(find.text('Pay Later'));
    await tester.pumpAndSettle();
    expect(find.text('Phone cover'), findsOneWidget);
    expect(find.text('Cotton saree'), findsNothing);
  });

  testWidgets('search filters by product name', (tester) async {
    await pumpHome(tester);
    await openSearch(tester);
    await tester.enterText(find.byType(TextField), 'rice');
    await tester.pumpAndSettle();
    expect(find.text('Rice 5 kg'), findsOneWidget);
    expect(find.text('Cotton saree'), findsNothing);
  });

  testWidgets('reminder bell only on pay later sales, add button present', (tester) async {
    await pumpHome(tester);
    expect(
      find.byWidgetPredicate((w) => w is AppIcon && w.icon == AppIcons.bell),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate((w) => w is AppIcon && w.icon == AppIcons.plus),
      findsOneWidget,
    );
  });

  testWidgets('tapping a day in the week strip loads that day', (tester) async {
    await pumpHome(tester);
    final yesterday = DateTime.now().subtract(const Duration(days: 1));
    await tester.tap(find.text('${yesterday.day}').first);
    await tester.pumpAndSettle();
    expect(DateUtils.isSameDay(repo.requestedDates.last, yesterday), isTrue);
  });

  test('number shorthand follows the Indian or International setting', () async {
    final prefs = sl<PreferenceService>();
    expect(CurrencyUtils.formatShort(640), '₹640');
    expect(CurrencyUtils.formatShort(3580), '₹3.58K');
    expect(CurrencyUtils.formatShort(148200), '₹1.48L');
    expect(CurrencyUtils.formatShort(25000000), '₹2.5Cr');
    expect(CurrencyUtils.formatFull(1250000), '₹12,50,000');
    await prefs.setNumberFormat('international');
    expect(CurrencyUtils.formatShort(148200), '₹148K');
    expect(CurrencyUtils.formatShort(25000000), '₹25M');
    expect(CurrencyUtils.formatFull(1250000), '₹1,250,000');
    expect(CurrencyUtils.signed(-10), '−₹10');
  });

  testWidgets('tapping a sale opens its details', (tester) async {
    await pumpHome(tester);
    await tester.tap(find.text('Phone cover'));
    await tester.pumpAndSettle();
    expect(find.text('Cost Price'), findsOneWidget);
    expect(find.text('Final Price'), findsOneWidget);
    expect(find.text('Someone'), findsWidgets);
  });

  testWidgets('tapping the complete history pill in the week strip loads all sales', (tester) async {
    await pumpHome(tester);
    await tester.tap(find.byKey(const Key('home-complete-history')));
    await tester.pumpAndSettle();
    expect(repo.requestedAllSales, isTrue);
  });

  testWidgets('tapping calendar tile opens date filter options sheet', (tester) async {
    await pumpHome(tester);
    await tester.tap(
      find.byWidgetPredicate((w) => w is AppIcon && w.icon == AppIcons.calendar).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Date Range'), findsOneWidget);
    expect(find.text('Pick a Specific Date'), findsOneWidget);
    expect(find.text('Complete History'), findsOneWidget);
  });
}

/// Key storage for tests: nothing saved.
class _NoKeys implements AiKeyStore {
  @override
  Future<String?> read(String providerId) async => null;
  @override
  Future<void> write(String providerId, String key) async {}
  @override
  Future<void> delete(String providerId) async {}
}
