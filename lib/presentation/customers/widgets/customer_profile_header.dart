import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_toast.dart';
import '../../../core/theme/colors.dart';
import '../../../core/utils/avatar_utils.dart';
import '../../../domain/entities/customer.dart';
import '../../../l10n/gen_l10n/app_localizations.dart';
import '../../sales/pages/customer_sales_page.dart';
import '../customer_form.dart';

/// Top of the customer detail page (inside the totals card, above the
/// stats row): avatar, name (with a Business badge), phone to call, GSTIN,
/// email and address when present, and an Edit button. [onChanged] runs
/// after the customer is edited; deleting or archiving closes the page.
class CustomerProfileHeader extends StatelessWidget {
  final CustomerSummary summary;
  final VoidCallback onChanged;

  const CustomerProfileHeader({
    super.key,
    required this.summary,
    required this.onChanged,
  });

  Future<void> _edit(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final result = await openCustomerForm(context, customer: summary.customer);
    if (result == null || !context.mounted) return;
    final name = result.customer.displayName;
    switch (result.outcome) {
      case CustomerFormOutcome.saved:
        AppToast.showSuccess(
          context,
          title: l10n?.updated ?? 'Updated',
          description: name,
        );
        onChanged();
      case CustomerFormOutcome.deleted:
        AppToast.showInfo(
          context,
          title: l10n?.deleted ?? 'Deleted',
          description: name,
        );
        Navigator.of(context).maybePop();
      case CustomerFormOutcome.archived:
        AppToast.showInfo(
          context,
          title: l10n?.customerArchived ?? 'Customer archived',
          description: name,
        );
        Navigator.of(context).maybePop();
      case CustomerFormOutcome.openExisting:
        final id = result.customer.id;
        if (id == null) return;
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => CustomerSalesPage(customerId: id)),
        );
    }
  }

  Future<void> _call() async {
    final c = summary.customer;
    final uri = Uri(scheme: 'tel', path: '${c.countryCode}${c.phone}');
    if (await canLaunchUrl(uri)) await launchUrl(uri);
  }

  /// Address lines joined: "12 MG Road, Indiranagar, Bengaluru, Karnataka
  /// 560038".
  static String? _address(Customer c) {
    final tail = [c.billingState, c.billingPincode]
        .whereType<String>()
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .join(' ');
    final parts = [c.billingAddress1, c.billingAddress2, c.billingCity, tail]
        .whereType<String>()
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    return parts.isEmpty ? null : parts.join(', ');
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = AppLocalizations.of(context);
    final customer = summary.customer;
    final name = summary.displayName;
    final person = customer.name.trim();
    final address = _address(customer);
    final gstin = customer.gstin?.trim() ?? '';
    final email = customer.email?.trim() ?? '';

    final details = <Widget>[
      if (customer.isBusiness && person.isNotEmpty && person != name)
        _DetailLine(icon: AppIcons.user, text: person),
      if (gstin.isNotEmpty)
        _DetailLine(
          icon: AppIcons.receipt,
          text: '${l10n?.gstin ?? 'GSTIN'} $gstin',
          tabular: true,
        ),
      if (email.isNotEmpty) _DetailLine(icon: AppIcons.mail, text: email),
      if (address != null)
        _DetailLine(icon: AppIcons.mapPin, text: address, maxLines: 3),
    ];

    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              NameAvatar(name: name, size: 48, fontSize: 18),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: palette.textPrimary,
                            ),
                          ),
                        ),
                        if (customer.isBusiness) ...[
                          const SizedBox(width: 6),
                          _Badge(
                            label: l10n?.customerTypeBusiness ?? 'Business',
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Semantics(
                      button: true,
                      label: l10n?.callCustomer ?? 'Call',
                      child: GestureDetector(
                        key: const Key('customer-header-call'),
                        behavior: HitTestBehavior.opaque,
                        onTap: _call,
                        child: Text(
                          '${customer.fullPhone} · ${l10n?.salesCount(summary.salesCount) ?? '${summary.salesCount} sales'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            color: palette.textTertiary,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _HeaderButton(
                buttonKey: const Key('customer-header-call-button'),
                icon: AppIcons.phone,
                semanticLabel: l10n?.callCustomer ?? 'Call',
                onTap: _call,
              ),
              const SizedBox(width: 8),
              _HeaderButton(
                buttonKey: const Key('customer-header-edit'),
                icon: AppIcons.edit,
                semanticLabel: l10n?.editCustomer ?? 'Edit customer',
                onTap: () => _edit(context),
              ),
            ],
          ),
          if (details.isNotEmpty) ...[
            const SizedBox(height: 12),
            for (var i = 0; i < details.length; i++) ...[
              if (i > 0) const SizedBox(height: 6),
              details[i],
            ],
          ],
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final String label;

  const _Badge({required this.label});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: palette.tint(palette.card),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: palette.accentInk,
        ),
      ),
    );
  }
}

class _DetailLine extends StatelessWidget {
  final AppIconData icon;
  final String text;
  final int maxLines;
  final bool tabular;

  const _DetailLine({
    required this.icon,
    required this.text,
    this.maxLines = 1,
    this.tabular = false,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: AppIcon(icon, size: 16, color: palette.textTertiary),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            maxLines: maxLines,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              height: 1.3,
              color: palette.textSecondary,
              fontFeatures: tabular
                  ? const [FontFeature.tabularFigures()]
                  : null,
            ),
          ),
        ),
      ],
    );
  }
}

class _HeaderButton extends StatelessWidget {
  final AppIconData icon;
  final String semanticLabel;
  final VoidCallback onTap;
  final Key? buttonKey;

  const _HeaderButton({
    required this.icon,
    required this.semanticLabel,
    required this.onTap,
    this.buttonKey,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      button: true,
      label: semanticLabel,
      excludeSemantics: true,
      child: GestureDetector(
        key: buttonKey,
        onTap: onTap,
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: palette.fieldOnCard,
            borderRadius: BorderRadius.circular(10),
          ),
          child: AppIcon(icon, size: 18, color: palette.textPrimary),
        ),
      ),
    );
  }
}
