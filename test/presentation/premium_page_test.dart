import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toastification/toastification.dart';
import 'package:vecvel_daily_sales/domain/premium/premium.dart';
import 'package:vecvel_daily_sales/l10n/gen_l10n/app_localizations.dart';
import 'package:vecvel_daily_sales/presentation/premium/premium_page.dart';

import 'fake_premium.dart';

void main() {
  Future<void> pump(
    WidgetTester tester,
    FakePremium premium, {
    bool apple = true,
  }) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ToastificationWrapper(
        child: MaterialApp(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: PremiumPage(service: premium, appleStore: apple),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows both plans with store prices; yearly starts selected', (
    tester,
  ) async {
    final premium = FakePremium();
    await pump(tester, premium);

    expect(find.text('Salescheck Premium'), findsOneWidget);
    expect(
      find.text('Ask about your sales, dues and stock in chat'),
      findsOneWidget,
    );
    expect(find.text('₹199.00 / month'), findsOneWidget);
    expect(find.text('₹1,999.00 / year'), findsOneWidget);
    // 1999 against 12 × 199 = 2388.
    expect(find.text('Save 16%'), findsOneWidget);

    await tester.tap(find.byKey(const Key('premium-subscribe')));
    await tester.pumpAndSettle();
    expect(premium.bought.single.period, PremiumPeriod.yearly);
    expect(find.byKey(const Key('premium-active')), findsOneWidget);
    expect(find.text("You're on Premium"), findsOneWidget);
    expect(find.textContaining('Renews on'), findsOneWidget);
    expect(find.text('Manage subscription'), findsOneWidget);
    expect(find.byKey(const Key('premium-subscribe')), findsNothing);
    await tester.pump(const Duration(seconds: 6)); // let the toast go
  });

  testWidgets('choosing monthly buys monthly; cancelling changes nothing', (
    tester,
  ) async {
    final premium = FakePremium(outcome: PremiumPurchaseOutcome.cancelled);
    await pump(tester, premium);
    await tester.tap(find.byKey(const Key('premium-plan-monthly')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('premium-subscribe')));
    await tester.pumpAndSettle();
    expect(premium.bought.single.period, PremiumPeriod.monthly);
    expect(find.byKey(const Key('premium-active')), findsNothing);
    expect(find.byKey(const Key('premium-subscribe')), findsOneWidget);
  });

  testWidgets('restore says when nothing is found, and unlocks when it is', (
    tester,
  ) async {
    final premium = FakePremium();
    await pump(tester, premium);
    await tester.tap(find.byKey(const Key('premium-restore')));
    await tester.pumpAndSettle();
    expect(premium.restores, 1);
    expect(find.textContaining('No Premium subscription'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));

    premium.restoreFinds = true;
    await tester.tap(find.byKey(const Key('premium-restore')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('premium-active')), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets(
    'without plans it explains, still offers Restore, and can try again',
    (tester) async {
      final premium = FakePremium(plans: const []);
      await pump(tester, premium);
      expect(find.byKey(const Key('premium-unavailable')), findsOneWidget);
      expect(find.byKey(const Key('premium-subscribe')), findsNothing);
      expect(find.byKey(const Key('premium-restore')), findsOneWidget);

      premium.plans = const [monthlyPlan, yearlyPlan];
      await tester.tap(find.byKey(const Key('premium-retry')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('premium-subscribe')), findsOneWidget);
    },
  );

  testWidgets('shows the renewal terms for each store and the policy links', (
    tester,
  ) async {
    await pump(tester, FakePremium());
    expect(find.textContaining('charged to your Apple ID'), findsOneWidget);
    expect(find.byKey(const Key('premium-privacy')), findsOneWidget);
    expect(find.byKey(const Key('premium-terms')), findsOneWidget);

    await pump(tester, FakePremium(), apple: false);
    expect(find.textContaining('Google Play account'), findsOneWidget);
  });

  testWidgets('no saving badge when the plans are in different currencies', (
    tester,
  ) async {
    await pump(
      tester,
      FakePremium(
        plans: const [
          monthlyPlan,
          PremiumPlan(
            id: 'y',
            period: PremiumPeriod.yearly,
            price: r'$49.99',
            amount: 49.99,
            currencyCode: 'USD',
          ),
        ],
      ),
    );
    expect(find.textContaining('Save'), findsNothing);
  });

  testWidgets('where the store is not set up, it says so and offers nothing', (
    tester,
  ) async {
    await pump(
      tester,
      FakePremium(state: PremiumState.unavailable, plans: const []),
    );
    expect(
      find.text("Premium isn't available on this device."),
      findsOneWidget,
    );
    expect(find.byKey(const Key('premium-retry')), findsNothing);
    expect(find.byKey(const Key('premium-restore')), findsNothing);
  });

  testWidgets('a failed restore says the store could not be reached', (
    tester,
  ) async {
    await pump(tester, FakePremium(restoreFails: true));
    await tester.tap(find.byKey(const Key('premium-restore')));
    await tester.pumpAndSettle();
    expect(find.textContaining("Couldn't reach the store"), findsOneWidget);
    expect(find.textContaining('No Premium subscription'), findsNothing);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('already owned and unconfirmed purchases point to Restore', (
    tester,
  ) async {
    for (final (outcome, text) in [
      (PremiumPurchaseOutcome.alreadyOwned, 'already has Premium'),
      (PremiumPurchaseOutcome.unconfirmed, "couldn't confirm the purchase"),
    ]) {
      await pump(tester, FakePremium(outcome: outcome));
      await tester.tap(find.byKey(const Key('premium-subscribe')));
      await tester.pumpAndSettle();
      expect(find.textContaining(text), findsOneWidget);
      expect(find.textContaining("haven't been charged"), findsNothing);
      await tester.pump(const Duration(seconds: 6));
    }
  });
}
