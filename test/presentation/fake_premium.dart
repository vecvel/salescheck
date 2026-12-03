import 'package:flutter/foundation.dart';
import 'package:vecvel_daily_sales/domain/premium/premium.dart';

const monthlyPlan = PremiumPlan(
  id: r'$rc_monthly',
  period: PremiumPeriod.monthly,
  price: '₹199.00',
  amount: 199,
  currencyCode: 'INR',
);
const yearlyPlan = PremiumPlan(
  id: r'$rc_annual',
  period: PremiumPeriod.yearly,
  price: '₹1,999.00',
  amount: 1999,
  currencyCode: 'INR',
);

/// A store that never touches Apple or Google.
class FakePremium implements PremiumService {
  final ValueNotifier<PremiumState> _state;
  List<PremiumPlan> plans;
  PremiumPurchaseOutcome outcome;
  bool restoreFinds;
  bool restoreFails;
  final bought = <PremiumPlan>[];
  int restores = 0;

  FakePremium({
    PremiumState state = const PremiumState(available: true, active: false),
    this.plans = const [monthlyPlan, yearlyPlan],
    this.outcome = PremiumPurchaseOutcome.purchased,
    this.restoreFinds = false,
    this.restoreFails = false,
  }) : _state = ValueNotifier(state);

  @override
  ValueListenable<PremiumState> get state => _state;

  set current(PremiumState s) => _state.value = s;

  @override
  Future<void> start() async {}

  @override
  Future<List<PremiumPlan>> loadPlans() async => plans;

  @override
  Future<PremiumPurchaseOutcome> buy(PremiumPlan plan) async {
    bought.add(plan);
    if (outcome == PremiumPurchaseOutcome.purchased) {
      _state.value = PremiumState(
        available: true,
        active: true,
        periodEnds: DateTime(2027, 11, 5),
        willRenew: true,
        manageUrl: 'https://apps.apple.com/account/subscriptions',
      );
    }
    return outcome;
  }

  @override
  Future<PremiumRestoreOutcome> restore() async {
    restores++;
    if (restoreFails) return PremiumRestoreOutcome.failed;
    if (restoreFinds) {
      _state.value = const PremiumState(available: true, active: true);
      return PremiumRestoreOutcome.restored;
    }
    return PremiumRestoreOutcome.nothingFound;
  }
}
