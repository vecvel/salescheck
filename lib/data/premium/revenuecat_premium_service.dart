import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../../domain/premium/premium.dart';

/// [PremiumService] on RevenueCat, which wraps Apple's and Google's billing.
///
/// The keys are RevenueCat's public SDK keys (made to ship inside apps, not
/// secrets). Builds pass them with
/// `--dart-define=REVENUECAT_IOS_KEY=appl_… --dart-define=REVENUECAT_ANDROID_KEY=goog_…`;
/// without them Premium shows as unavailable and nothing is sold.
class RevenueCatPremiumService implements PremiumService {
  static const _iosKey = String.fromEnvironment('REVENUECAT_IOS_KEY');
  static const _androidKey = String.fromEnvironment('REVENUECAT_ANDROID_KEY');

  /// A random id for this install (see AiSettingsStore.installId).
  final String Function() appUserId;

  final _state = ValueNotifier<PremiumState>(PremiumState.unavailable);
  final _packages = <String, Package>{};
  Future<void>? _starting;

  RevenueCatPremiumService({required this.appUserId});

  @override
  ValueListenable<PremiumState> get state => _state;

  String get _apiKey {
    if (kIsWeb) return '';
    // The Apple key serves the Mac too (one App Store app, universal
    // purchase). Windows and Linux have no store: Premium is unavailable.
    if (Platform.isIOS || Platform.isMacOS) return _iosKey;
    if (Platform.isAndroid) return _androidKey;
    return '';
  }

  @override
  Future<void> start() => _starting ??= _start();

  Future<void> _start() async {
    final key = _apiKey.trim();
    if (key.isEmpty) return;
    try {
      await Purchases.configure(
        PurchasesConfiguration(key)..appUserID = appUserId(),
      );
    } on PlatformException {
      _starting = null; // try again next time
      return;
    }
    _state.value = const PremiumState(available: true, active: false);
    Purchases.addCustomerInfoUpdateListener(_apply);
    try {
      _apply(await Purchases.getCustomerInfo());
    } on PlatformException {
      // Offline: the listener fills it in once the store answers.
    }
  }

  void _apply(CustomerInfo info) {
    final e = info.entitlements.active[premiumEntitlementId];
    _state.value = PremiumState(
      available: true,
      active: e != null,
      periodEnds: e?.expirationDate == null
          ? null
          : DateTime.tryParse(e!.expirationDate!)?.toLocal(),
      willRenew: e?.willRenew ?? false,
      manageUrl: info.managementURL,
    );
  }

  @override
  Future<List<PremiumPlan>> loadPlans() async {
    await start();
    if (!_state.value.available) return const [];
    try {
      final offering = (await Purchases.getOfferings()).current;
      if (offering == null) return const [];
      _packages.clear();
      final plans = <PremiumPlan>[];
      for (final (period, package) in [
        (PremiumPeriod.monthly, offering.monthly),
        (PremiumPeriod.yearly, offering.annual),
      ]) {
        if (package == null) continue;
        final product = package.storeProduct;
        _packages[package.identifier] = package;
        plans.add(
          PremiumPlan(
            id: package.identifier,
            period: period,
            price: product.priceString,
            amount: product.price,
            currencyCode: product.currencyCode,
          ),
        );
      }
      return plans;
    } on PlatformException {
      return const [];
    }
  }

  @override
  Future<PremiumPurchaseOutcome> buy(PremiumPlan plan) async {
    final package = _packages[plan.id];
    if (package == null) return PremiumPurchaseOutcome.failed;
    try {
      final result = await Purchases.purchase(PurchaseParams.package(package));
      _apply(result.customerInfo);
      return _state.value.active
          ? PremiumPurchaseOutcome.purchased
          : PremiumPurchaseOutcome.pending;
    } on PlatformException catch (e) {
      switch (PurchasesErrorHelper.getErrorCode(e)) {
        case PurchasesErrorCode.purchaseCancelledError:
          return PremiumPurchaseOutcome.cancelled;
        case PurchasesErrorCode.paymentPendingError:
          return PremiumPurchaseOutcome.pending;
        // Already subscribed on this store account, e.g. after a reinstall
        // gave this phone a new install id: bring it over.
        case PurchasesErrorCode.productAlreadyPurchasedError:
        case PurchasesErrorCode.receiptAlreadyInUseError:
        case PurchasesErrorCode.receiptInUseByOtherSubscriberError:
          return await restore() == PremiumRestoreOutcome.restored
              ? PremiumPurchaseOutcome.purchased
              : PremiumPurchaseOutcome.alreadyOwned;
        // Refused before the store sheet: nothing was charged.
        case PurchasesErrorCode.purchaseNotAllowedError:
        case PurchasesErrorCode.purchaseInvalidError:
        case PurchasesErrorCode.productNotAvailableForPurchaseError:
        case PurchasesErrorCode.ineligibleError:
        case PurchasesErrorCode.insufficientPermissionsError:
        case PurchasesErrorCode.operationAlreadyInProgressError:
          return PremiumPurchaseOutcome.failed;
        // Network, store or backend trouble: the charge may have happened.
        default:
          return PremiumPurchaseOutcome.unconfirmed;
      }
    }
  }

  @override
  Future<PremiumRestoreOutcome> restore() async {
    await start();
    if (!_state.value.available) return PremiumRestoreOutcome.failed;
    try {
      _apply(await Purchases.restorePurchases());
    } on PlatformException {
      return PremiumRestoreOutcome.failed;
    }
    return _state.value.active
        ? PremiumRestoreOutcome.restored
        : PremiumRestoreOutcome.nothingFound;
  }
}
