import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/di/injection.dart';
import '../../core/layout/adaptive.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_toast.dart';
import '../../core/theme/colors.dart';
import '../../domain/premium/premium.dart';
import '../../l10n/gen_l10n/app_localizations.dart';
import '../business/widgets/business_scaffold.dart';

/// Opens the Premium screen. Shared by Settings and the Assistant's
/// free-limit message, so there is one place to buy Premium.
/// Full screen, over the tablet side rail too.
Future<void> openPremium(BuildContext context, {PremiumService? service}) =>
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (_) => PremiumPage(service: service ?? sl<PremiumService>()),
      ),
    );

/// Salescheck Premium: what it unlocks, the plans with the store's own
/// prices, subscribe, restore and manage. Apple and Google require the
/// price, period, renewal terms and policy links on this screen.
class PremiumPage extends StatefulWidget {
  final PremiumService service;

  /// For tests: which store's wording to show. Defaults to the platform.
  final bool? appleStore;

  const PremiumPage({super.key, required this.service, this.appleStore});

  @override
  State<PremiumPage> createState() => _PremiumPageState();
}

class _PremiumPageState extends State<PremiumPage> {
  List<PremiumPlan>? _plans;
  PremiumPlan? _selected;
  bool _busy = false;

  bool get _apple => widget.appleStore ?? (!kIsWeb && Platform.isIOS);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _plans = null);
    final plans = await widget.service.loadPlans();
    if (!mounted) return;
    setState(() {
      _plans = plans;
      // Yearly is the better deal, so it starts selected.
      _selected = plans.isEmpty
          ? null
          : plans.firstWhere(
              (p) => p.period == PremiumPeriod.yearly,
              orElse: () => plans.first,
            );
    });
  }

  Future<void> _subscribe() async {
    final plan = _selected;
    if (plan == null || _busy) return;
    final l10n = AppLocalizations.of(context);
    setState(() => _busy = true);
    final outcome = await widget.service.buy(plan);
    if (!mounted) return;
    setState(() => _busy = false);
    switch (outcome) {
      case PremiumPurchaseOutcome.purchased:
        AppToast.showSuccess(
          context,
          title: l10n?.premiumWelcome ?? 'Welcome to Premium!',
        );
      case PremiumPurchaseOutcome.pending:
        AppToast.showInfo(
          context,
          title:
              l10n?.premiumPending ??
              'Waiting for the store to confirm your payment.',
        );
      case PremiumPurchaseOutcome.alreadyOwned:
        AppToast.showInfo(
          context,
          title:
              l10n?.premiumAlreadyOwned ??
              'This store account already has Premium. Tap Restore purchases.',
        );
      case PremiumPurchaseOutcome.unconfirmed:
        AppToast.showError(
          context,
          title:
              l10n?.premiumUnconfirmed ??
              "We couldn't confirm the purchase yet. If you were charged, tap Restore purchases.",
        );
      case PremiumPurchaseOutcome.failed:
        AppToast.showError(
          context,
          title:
              l10n?.premiumPurchaseFailed ??
              "The purchase didn't go through. You haven't been charged.",
        );
      case PremiumPurchaseOutcome.cancelled:
        break;
    }
  }

  Future<void> _restore() async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    setState(() => _busy = true);
    final outcome = await widget.service.restore();
    if (!mounted) return;
    setState(() => _busy = false);
    switch (outcome) {
      case PremiumRestoreOutcome.restored:
        AppToast.showSuccess(
          context,
          title: l10n?.premiumRestored ?? 'Premium restored.',
        );
      case PremiumRestoreOutcome.nothingFound:
        AppToast.showInfo(
          context,
          title:
              l10n?.premiumNothingToRestore ??
              'No Premium subscription was found for this store account.',
        );
      case PremiumRestoreOutcome.failed:
        AppToast.showError(
          context,
          title:
              l10n?.premiumRestoreFailed ??
              "Couldn't reach the store. Check your internet and try again.",
        );
    }
  }

  Future<void> _open(String? url) async {
    if (url == null) return;
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    // No canLaunchUrl check: Android hides browsers from it unless the
    // manifest declares https queries, and launchUrl reports failure itself.
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      // Nothing to open it with; the link simply does nothing.
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return BusinessScaffold(
      title: l10n?.premiumTitle ?? 'Salescheck Premium',
      // On tablets everything sits in a centred column.
      body: ReadableGutter(
        builder: (context, gutter) => ValueListenableBuilder<PremiumState>(
          valueListenable: widget.service.state,
          builder: (context, state, _) => ListView(
            key: const Key('premium-list'),
            padding: EdgeInsets.fromLTRB(
              gutter,
              4,
              gutter,
              24 + MediaQuery.of(context).padding.bottom,
            ),
            children: [
              const _Hero(),
              const SizedBox(height: 16),
              const _Benefits(),
              const SizedBox(height: 20),
              if (state.active)
                _ActiveCard(
                  state: state,
                  onManage: () => _open(state.manageUrl),
                )
              else
                ..._buySection(context, l10n, state),
              const SizedBox(height: 18),
              _Legal(
                apple: _apple,
                onPrivacy: () => _open(privacyPolicyUrl),
                onTerms: () =>
                    _open(_apple ? appleTermsOfUseUrl : googleTermsOfUseUrl),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _buySection(
    BuildContext context,
    AppLocalizations? l10n,
    PremiumState state,
  ) {
    final p = context.palette;
    final plans = _plans;
    // Restore is always offered where the store is reachable, even when the
    // plans fail to load (Apple requires a way to restore).
    final restore = Center(
      child: GestureDetector(
        key: const Key('premium-restore'),
        behavior: HitTestBehavior.opaque,
        onTap: _busy ? null : _restore,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
          child: Text(
            l10n?.premiumRestore ?? 'Restore purchases',
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
              color: _busy ? p.textTertiary : p.accentInk,
            ),
          ),
        ),
      ),
    );
    if (plans == null) {
      return const [
        SizedBox(
          height: 120,
          child: Center(child: CircularProgressIndicator.adaptive()),
        ),
      ];
    }
    if (plans.isEmpty) {
      return [
        Container(
          key: const Key('premium-unavailable'),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: p.card,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                state.available
                    ? (l10n?.premiumUnavailable ??
                          "Premium isn't available right now. Check your internet and try again.")
                    : (l10n?.premiumNotOnDevice ??
                          "Premium isn't available on this device."),
                style: TextStyle(fontSize: 14.5, color: p.textSecondary),
              ),
              if (state.available) ...[
                const SizedBox(height: 8),
                GestureDetector(
                  key: const Key('premium-retry'),
                  behavior: HitTestBehavior.opaque,
                  onTap: _load,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(
                      l10n?.assistantTryAgain ?? 'Try again',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        color: p.accentInk,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (state.available) ...[const SizedBox(height: 4), restore],
      ];
    }
    final monthly = plans
        .where((x) => x.period == PremiumPeriod.monthly)
        .firstOrNull;
    Widget tile(PremiumPlan plan) => _PlanTile(
      plan: plan,
      selected: plan.id == _selected?.id,
      saving: plan.period == PremiumPeriod.yearly && monthly != null
          ? _savingPercent(monthly, plan)
          : null,
      onTap: _busy ? null : () => setState(() => _selected = plan),
    );
    return [
      // Tablets show the plans side by side, equally tall.
      if (Adaptive.isTablet(context) && plans.length > 1) ...[
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < plans.length; i++) ...[
                if (i > 0) const SizedBox(width: 10),
                Expanded(child: tile(plans[i])),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
      ] else
        for (final plan in plans) ...[tile(plan), const SizedBox(height: 10)],
      const SizedBox(height: 6),
      _AccentButton(
        key: const Key('premium-subscribe'),
        label: l10n?.premiumSubscribe ?? 'Subscribe',
        busy: _busy,
        onTap: _selected == null || _busy ? null : _subscribe,
      ),
      const SizedBox(height: 4),
      restore,
    ];
  }
}

/// Whole-percent saving of the yearly plan against twelve months, when
/// both are in the same currency.
int? _savingPercent(PremiumPlan monthly, PremiumPlan yearly) {
  if (monthly.currencyCode != yearly.currencyCode || monthly.amount <= 0) {
    return null;
  }
  final percent = ((1 - yearly.amount / (monthly.amount * 12)) * 100).floor();
  return percent > 0 ? percent : null;
}

class _Hero extends StatelessWidget {
  const _Hero();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l10n = AppLocalizations.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 20, 18, 20),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: p.accentDeep,
              borderRadius: BorderRadius.circular(16),
            ),
            alignment: Alignment.center,
            child: AppIcon(AppIcons.premium, size: 28, color: p.onAccent),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n?.premiumHeadline ?? 'Get more from Salescheck',
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                    color: p.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  l10n?.premiumSubhead ?? 'An AI assistant for your shop.',
                  style: TextStyle(fontSize: 14, color: p.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Benefits extends StatelessWidget {
  const _Benefits();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l10n = AppLocalizations.of(context);
    final items = [
      (
        AppIcons.aiChat,
        l10n?.premiumBenefitAssistant ??
            'Ask about your sales, dues and stock in chat',
      ),
      (
        AppIcons.sliders,
        l10n?.premiumBenefitOwnKey ??
            'Use your own AI provider: Gemini, ChatGPT, Claude and more',
      ),
      (
        AppIcons.info,
        l10n?.premiumBenefitPrivate ??
            'Your key stays on this device. Chats go straight to your provider.',
      ),
    ];
    return Container(
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(16),
      ),
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        children: [
          for (final (icon, text) in items)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  AppIcon(icon, size: 20, color: p.accentInk),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      text,
                      style: TextStyle(fontSize: 14.5, color: p.textPrimary),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _PlanTile extends StatelessWidget {
  final PremiumPlan plan;
  final bool selected;
  final int? saving;
  final VoidCallback? onTap;

  const _PlanTile({
    required this.plan,
    required this.selected,
    required this.saving,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l10n = AppLocalizations.of(context);
    final yearly = plan.period == PremiumPeriod.yearly;
    return GestureDetector(
      key: Key('premium-plan-${plan.period.name}'),
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
        decoration: BoxDecoration(
          color: p.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? p.accentInk : p.separator,
            width: selected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            AppIcon(
              selected ? AppIcons.check : AppIcons.premium,
              size: 20,
              color: selected ? p.accentInk : p.textTertiary,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        yearly
                            ? (l10n?.premiumYearly ?? 'Yearly')
                            : (l10n?.premiumMonthly ?? 'Monthly'),
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                          color: p.textPrimary,
                        ),
                      ),
                      if (saving != null) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: p.accentDeep,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            l10n?.premiumSave(saving!) ?? 'Save $saving%',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: p.onAccent,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    yearly
                        ? (l10n?.premiumPerYear(plan.price) ??
                              '${plan.price} / year')
                        : (l10n?.premiumPerMonth(plan.price) ??
                              '${plan.price} / month'),
                    style: TextStyle(fontSize: 14, color: p.textSecondary),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActiveCard extends StatelessWidget {
  final PremiumState state;
  final VoidCallback onManage;

  const _ActiveCard({required this.state, required this.onManage});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).toString();
    String? when;
    if (state.periodEnds != null) {
      try {
        when = DateFormat.yMMMd(locale).format(state.periodEnds!);
      } catch (_) {
        when = DateFormat.yMMMd('en_US').format(state.periodEnds!);
      }
    }
    return Container(
      key: const Key('premium-active'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppIcon(AppIcons.check, size: 20, color: p.success),
              const SizedBox(width: 8),
              Text(
                l10n?.premiumYouAreOn ?? "You're on Premium",
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: p.textPrimary,
                ),
              ),
            ],
          ),
          if (when != null) ...[
            const SizedBox(height: 6),
            Text(
              state.willRenew
                  ? (l10n?.premiumRenewsOn(when) ?? 'Renews on $when')
                  : (l10n?.premiumEndsOn(when) ?? 'Ends on $when'),
              style: TextStyle(fontSize: 14, color: p.textSecondary),
            ),
          ],
          if (state.manageUrl != null) ...[
            const SizedBox(height: 8),
            GestureDetector(
              key: const Key('premium-manage'),
              behavior: HitTestBehavior.opaque,
              onTap: onManage,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  l10n?.premiumManage ?? 'Manage subscription',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: p.accentInk,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Legal extends StatelessWidget {
  final bool apple;
  final VoidCallback onPrivacy;
  final VoidCallback onTerms;

  const _Legal({
    required this.apple,
    required this.onPrivacy,
    required this.onTerms,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l10n = AppLocalizations.of(context);
    final style = TextStyle(fontSize: 12.5, color: p.textTertiary, height: 1.4);
    final link = style.copyWith(
      color: p.textSecondary,
      fontWeight: FontWeight.w600,
      decoration: TextDecoration.underline,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          apple
              ? (l10n?.premiumLegalApple ??
                    'Payment is charged to your Apple ID. The subscription renews automatically unless you cancel it at least 24 hours before the end of the period. Manage or cancel it in your App Store account settings.')
              : (l10n?.premiumLegalGoogle ??
                    'Payment is charged to your Google Play account. The subscription renews automatically until you cancel it. Manage or cancel it in Google Play.'),
          style: style,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 16,
          children: [
            GestureDetector(
              key: const Key('premium-privacy'),
              onTap: onPrivacy,
              child: Text(
                l10n?.premiumPrivacy ?? 'Privacy Policy',
                style: link,
              ),
            ),
            GestureDetector(
              key: const Key('premium-terms'),
              onTap: onTerms,
              child: Text(l10n?.premiumTerms ?? 'Terms of Use', style: link),
            ),
          ],
        ),
      ],
    );
  }
}

class _AccentButton extends StatelessWidget {
  final String label;
  final bool busy;
  final VoidCallback? onTap;

  const _AccentButton({
    super.key,
    required this.label,
    required this.busy,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 52,
        decoration: BoxDecoration(
          color: onTap == null && !busy
              ? p.accentDeep.withValues(alpha: 0.5)
              : p.accentDeep,
          borderRadius: BorderRadius.circular(14),
        ),
        alignment: Alignment.center,
        child: busy
            ? SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.4,
                  color: p.onAccent,
                ),
              )
            : Text(
                label,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: p.onAccent,
                ),
              ),
      ),
    );
  }
}
