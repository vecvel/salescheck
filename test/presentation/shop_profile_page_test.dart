import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vecvel_daily_sales/core/di/injection.dart';
import 'package:vecvel_daily_sales/core/utils/gst.dart';
import 'package:vecvel_daily_sales/domain/entities/shop_profile.dart';
import 'package:vecvel_daily_sales/domain/repositories/shop_profile_repository.dart';
import 'package:vecvel_daily_sales/l10n/gen_l10n/app_localizations.dart';
import 'package:vecvel_daily_sales/presentation/business/shop_profile_page.dart';

class _FakeShopProfileRepository implements ShopProfileRepository {
  ShopProfile profile;
  final List<ShopProfile> saved = [];

  _FakeShopProfileRepository(this.profile);

  @override
  Future<ShopProfile> get() async => profile;

  @override
  Future<void> save(ShopProfile p) async {
    saved.add(p);
    profile = p;
  }

  @override
  Stream<ShopProfile> watch() => Stream.value(profile);
}

void main() {
  late _FakeShopProfileRepository repo;

  setUp(() async {
    await sl.reset();
    repo = _FakeShopProfileRepository(
      const ShopProfile(businessName: 'Ma Durga Store', nextInvoiceNumber: 42),
    );
    sl.registerLazySingleton<ShopProfileRepository>(() => repo);
  });

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1179, 5400);
    // Tall enough that every section is built (the list is lazy).
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.exceptionAsString().contains('overflowed')) return;
      previous?.call(details);
    };
    addTearDown(() => FlutterError.onError = previous);
    await tester.pumpWidget(const MaterialApp(
      locale: Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: ShopProfilePage(),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('loads the profile and shows the next invoice number', (tester) async {
    await pump(tester);
    expect(find.text('Ma Durga Store'), findsOneWidget);
    expect(find.text('INV-0042'), findsOneWidget);
  });

  testWidgets('a valid GSTIN fills the state; save keeps the counter', (tester) async {
    await pump(tester);
    final gstin = '18AABCU9603R1Z${gstinCheckChar('18AABCU9603R1Z')}';
    await tester.enterText(find.byKey(const Key('shop-gstin-field')), gstin.toLowerCase());
    await tester.pump();
    expect(find.text('Assam'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('shop-upi-field')), 'madurga@okaxis');
    await tester.ensureVisible(find.byKey(const Key('shop-save')));
    await tester.tap(find.byKey(const Key('shop-save')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));

    expect(repo.saved, hasLength(1));
    final p = repo.saved.single;
    expect(p.gstin, gstin);
    expect(p.state, 'Assam');
    expect(p.upiId, 'madurga@okaxis');
    expect(p.nextInvoiceNumber, 42);
    expect(p.invoicePrefix, 'INV-');
  });

  testWidgets('an invalid GSTIN or UPI ID blocks saving', (tester) async {
    await pump(tester);
    final wrongCheck = gstinCheckChar('18AABCU9603R1Z') == 'A' ? 'B' : 'A';
    await tester.enterText(
        find.byKey(const Key('shop-gstin-field')), '18AABCU9603R1Z$wrongCheck');
    await tester.pump();
    expect(find.text('Enter a valid 15-character GSTIN.'), findsOneWidget);
    expect(find.text('Assam'), findsNothing);
    await tester.enterText(find.byKey(const Key('shop-gstin-field')), '');
    await tester.enterText(find.byKey(const Key('shop-upi-field')), 'not-a-upi');
    await tester.ensureVisible(find.byKey(const Key('shop-save')));
    await tester.tap(find.byKey(const Key('shop-save')));
    await tester.pumpAndSettle();
    expect(find.text('Enter a UPI ID like name@bank.'), findsOneWidget);
    expect(repo.saved, isEmpty);
  });
}
