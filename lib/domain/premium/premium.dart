import 'package:flutter/foundation.dart';

/// What Salescheck Premium unlocks. Every paid feature checks
/// [PremiumState.active]; a new feature is a new entry here, never a new
/// store product. List only features that have shipped.
enum PremiumFeature {
  /// The Assistant (AI chat), with the person's own AI provider and key.
  assistant,
}

/// The RevenueCat entitlement both subscriptions unlock.
const premiumEntitlementId = 'premium';

const privacyPolicyUrl = 'https://vecvel.com/ios/salescheck/privacy';

/// Terms of use: Apple's standard licence agreement on the App Store, our
/// terms on Google Play.
const appleTermsOfUseUrl =
    'https://www.apple.com/legal/internet-services/itunes/dev/stdeula/';
const googleTermsOfUseUrl = 'https://vecvel.com/ios/salescheck/terms';

enum PremiumPeriod { monthly, yearly }

/// One subscription the store can sell, with its price already formatted
/// for the buyer's country by the store.
@immutable
class PremiumPlan {
  final String id;
  final PremiumPeriod period;

  /// Localised by the store, e.g. "₹199.00" or "$4.99".
  final String price;
  final double amount;
  final String currencyCode;

  const PremiumPlan({
    required this.id,
    required this.period,
    required this.price,
    required this.amount,
    required this.currencyCode,
  });
}

@immutable
class PremiumState {
  /// Subscriptions can be bought on this device (store set up, supported
  /// platform). False in builds without RevenueCat keys.
  final bool available;
  final bool active;

  /// When the current period ends; null for a lifetime grant.
  final DateTime? periodEnds;
  final bool willRenew;

  /// The store's own page for managing or cancelling.
  final String? manageUrl;

  const PremiumState({
    required this.available,
    required this.active,
    this.periodEnds,
    this.willRenew = false,
    this.manageUrl,
  });

  static const unavailable = PremiumState(available: false, active: false);

  bool unlocks(PremiumFeature feature) => active;

  @override
  bool operator ==(Object other) =>
      other is PremiumState &&
      other.available == available &&
      other.active == active &&
      other.periodEnds == periodEnds &&
      other.willRenew == willRenew &&
      other.manageUrl == manageUrl;

  @override
  int get hashCode =>
      Object.hash(available, active, periodEnds, willRenew, manageUrl);
}

enum PremiumPurchaseOutcome {
  purchased,

  /// The buyer closed the store sheet.
  cancelled,

  /// Waiting on the store, e.g. a parent's approval or a pending payment.
  pending,

  /// The store says this account already subscribes, but Restore did not
  /// bring Premium to this install.
  alreadyOwned,

  /// The store may have charged, but the purchase could not be confirmed
  /// (network or store trouble). Restore fixes it once it goes through.
  unconfirmed,

  /// Refused before any charge, e.g. purchases not allowed on this device.
  failed,
}

enum PremiumRestoreOutcome { restored, nothingFound, failed }

/// Buying, restoring and watching Salescheck Premium. The RevenueCat app
/// user id is a random id for this install.
abstract class PremiumService {
  ValueListenable<PremiumState> get state;

  /// Connects to the store. Safe to call more than once.
  Future<void> start();

  /// Monthly first, then yearly. Empty when the store can't be reached.
  Future<List<PremiumPlan>> loadPlans();

  Future<PremiumPurchaseOutcome> buy(PremiumPlan plan);

  Future<PremiumRestoreOutcome> restore();
}
