import 'package:flutter/foundation.dart';

import '../../domain/premium/premium.dart';

/// A pretend store with the App Store's own prices, used only to take the
/// review screenshot of the Premium screen. Builds turn it on with
/// `--dart-define=PREMIUM_DEMO=true`; it can never sell anything.
class DemoPremiumService implements PremiumService {
  static const enabled = bool.fromEnvironment('PREMIUM_DEMO');

  final _state = ValueNotifier<PremiumState>(
    const PremiumState(available: true, active: false),
  );

  @override
  ValueListenable<PremiumState> get state => _state;

  @override
  Future<void> start() async {}

  @override
  Future<List<PremiumPlan>> loadPlans() async => const [
    PremiumPlan(
      id: 'monthly',
      period: PremiumPeriod.monthly,
      price: r'$4.99',
      amount: 4.99,
      currencyCode: 'USD',
    ),
    PremiumPlan(
      id: 'yearly',
      period: PremiumPeriod.yearly,
      price: r'$49.99',
      amount: 49.99,
      currencyCode: 'USD',
    ),
  ];

  @override
  Future<PremiumPurchaseOutcome> buy(PremiumPlan plan) async =>
      PremiumPurchaseOutcome.failed;

  @override
  Future<PremiumRestoreOutcome> restore() async =>
      PremiumRestoreOutcome.nothingFound;
}
