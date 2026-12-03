import '../../../core/layout/adaptive.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/app_icons.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/theme/colors.dart';
import '../../../../core/di/injection.dart';
import '../../../../core/utils/currency_utils.dart';
import '../../../../core/utils/upi.dart';
import '../../../../domain/entities/shop_profile.dart';
import '../../../../domain/repositories/settings_repository.dart';
import '../../../../domain/repositories/shop_profile_repository.dart';
import '../../../../data/datasources/local/app_database.dart';
import '../../../../l10n/gen_l10n/app_localizations.dart';

/// Payment reminder for a customer: SMS or share a message with the amount
/// due. [amount] is what is still owed (`SaleEntity.amountDue` for one sale,
/// `CustomerSummary.totalDue` for the customer). When the shop profile has a
/// UPI ID, the message ends with a "Pay via UPI" link for that amount.
class SharePaylaterSheet extends StatefulWidget {
  final String customerName;
  final String customerPhone;
  final double amount;
  final String? productName;

  const SharePaylaterSheet({
    super.key,
    required this.customerName,
    required this.customerPhone,
    required this.amount,
    this.productName,
  });

  static void show(
    BuildContext context, {
    required String customerName,
    required String customerPhone,
    required double amount,
    String? productName,
  }) {
    showModalBottomSheet(
      useRootNavigator: true,
      context: context,
      isScrollControlled: true,
      backgroundColor: context.palette.card,
      elevation: 0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => SharePaylaterSheet(
        customerName: customerName,
        customerPhone: customerPhone,
        amount: amount,
        productName: productName,
      ),
    );
  }

  @override
  State<SharePaylaterSheet> createState() => _SharePaylaterSheetState();
}

class _SharePaylaterSheetState extends State<SharePaylaterSheet> {
  final _ownerNameController = TextEditingController();
  final _businessNameController = TextEditingController();
  bool _isLoading = true;
  Setting? _settings;
  ShopProfile? _profile;
  bool _showForm = false;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final settings = await sl<SettingsRepository>().getSettings();
    ShopProfile? profile;
    try {
      profile = await sl<ShopProfileRepository>().get();
    } catch (_) {
      profile = null;
    }
    if (!mounted) return;
    setState(() {
      _settings = settings;
      _profile = profile;
      _isLoading = false;
      if (settings?.shopOwnerName == null || settings!.shopOwnerName!.isEmpty) {
        _showForm = true;
      } else {
        _ownerNameController.text = settings.shopOwnerName!;
        _businessNameController.text = settings.businessName ?? '';
      }
    });
  }

  @override
  void dispose() {
    _ownerNameController.dispose();
    _businessNameController.dispose();
    super.dispose();
  }

  String get _businessName {
    final ownerName = _settings?.shopOwnerName ?? '';
    final business = _settings?.businessName?.trim();
    if (business != null && business.isNotEmpty) return business;
    return AppLocalizations.of(context)?.reminderOwnersBusiness(ownerName) ??
        "$ownerName's Business";
  }

  /// "upi://pay?..." for the amount due, or null without a UPI ID.
  String? get _upiLink {
    final upiId = _profile?.upiId?.trim();
    if (upiId == null || upiId.isEmpty) return null;
    final payee = _settings?.businessName?.trim().isNotEmpty == true
        ? _settings!.businessName!.trim()
        : (_settings?.shopOwnerName?.trim() ?? '');
    return upiPayUri(
      upiId: upiId,
      payeeName: payee,
      amount: widget.amount > 0 ? widget.amount : null,
    ).toString();
  }

  String get _generatedMessage {
    final l10n = AppLocalizations.of(context);
    final ownerName = _settings?.shopOwnerName ?? '';
    final businessName = _businessName;
    final amount = CurrencyUtils.format(widget.amount);
    final item = widget.productName;

    final base = item != null
        ? l10n?.reminderMessageForItem(
                widget.customerName, businessName, amount, item, ownerName) ??
            'Hello ${widget.customerName}, your current outstanding balance at $businessName is $amount for "$item". Please clear it at your earliest convenience. Thanks, $ownerName'
        : l10n?.reminderMessage(
                widget.customerName, businessName, amount, ownerName) ??
            'Hello ${widget.customerName}, your current outstanding balance at $businessName is $amount. Please clear it at your earliest convenience. Thanks, $ownerName';
    final link = _upiLink;
    return appendUpiLine(
      base,
      link == null ? null : l10n?.payViaUpiLine(link) ?? 'Pay via UPI: $link',
    );
  }

  Future<void> _saveAndContinue() async {
    if (_ownerNameController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context)?.pleaseEnterYourName ?? 'Please enter your name')),
      );
      return;
    }

    await sl<SettingsRepository>().saveSettings(
      shopOwnerName: _ownerNameController.text.trim(),
      businessName: _businessNameController.text.trim(),
    );

    final settings = await sl<SettingsRepository>().getSettings();
    ShopProfile? profile;
    try {
      profile = await sl<ShopProfileRepository>().get();
    } catch (_) {
      profile = null;
    }
    if (!mounted) return;
    setState(() {
      _settings = settings;
      _profile = profile;
      _showForm = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = AppLocalizations.of(context);

    if (_isLoading) {
      return SizedBox(
        height: 200,
        child: Center(
          child: CircularProgressIndicator(color: palette.accentInk),
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        // Tablets: a centred readable column, like the other sheets.
        child: TabletReadable(child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 5,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: palette.fieldOnPage,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            if (_showForm) ...[
              Text(
                l10n?.completeYourProfile ?? 'Complete your profile',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: palette.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                l10n?.completeProfileSubtitle ??
                    'Add your details to personalize the reminder message.',
                style: TextStyle(
                  fontSize: 13,
                  height: 1.4,
                  color: palette.textSecondary,
                ),
              ),
              const SizedBox(height: 16),
              _SheetField(
                controller: _ownerNameController,
                hint: l10n?.yourName ?? 'Your Name',
                icon: AppIcons.user,
              ),
              const SizedBox(height: 10),
              _SheetField(
                controller: _businessNameController,
                hint: l10n?.businessNameOptional ?? 'Business Name (Optional)',
                icon: AppIcons.store,
              ),
              const SizedBox(height: 20),
              GestureDetector(
                onTap: _saveAndContinue,
                child: Container(
                  height: 48,
                  width: double.infinity,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: palette.accentDeep,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    l10n?.saveAndContinue ?? 'Save & Continue',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: palette.onAccent,
                    ),
                  ),
                ),
              ),
            ] else ...[
              Text(
                l10n?.sendReminderTo(widget.customerName) ??
                    'Send Reminder to ${widget.customerName}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: palette.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                l10n?.outstandingAmountLabel(
                      CurrencyUtils.formatFull(widget.amount),
                    ) ??
                    '${CurrencyUtils.formatFull(widget.amount)} outstanding',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: palette.warning,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: palette.fieldOnCard,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n?.previewMessage ?? 'Preview message',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: palette.textTertiary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _generatedMessage,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.45,
                        color: palette.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Container(
                decoration: BoxDecoration(
                  color: palette.fieldOnCard,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: [
                    _ShareTile(
                      icon: AppIcons.message,
                      label: l10n?.sendSms ?? 'Send SMS',
                      onTap: () async {
                        Navigator.pop(context);
                        final uri = Uri.parse(
                          'sms:${widget.customerPhone}?body=${Uri.encodeComponent(_generatedMessage)}',
                        );
                        if (await canLaunchUrl(uri)) await launchUrl(uri);
                      },
                    ),
                    Container(
                      height: 1,
                      color: palette.separator,
                    ),
                    _ShareTile(
                      icon: AppIcons.share,
                      label: l10n?.share ?? 'Share',
                      onTap: () {
                        Navigator.pop(context);
                        Share.share(_generatedMessage);
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Center(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    setState(() => _showForm = true);
                  },
                  child: Container(
                    height: 44,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AppIcon(
                          AppIcons.edit,
                          size: 16,
                          color: palette.accentInk,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            l10n?.editOwnerDetails ?? 'Edit owner details',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: palette.accentInk,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
            SizedBox(height: MediaQuery.of(context).padding.bottom + 12),
          ],
        )),
      ),
    );
  }
}

class _SheetField extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final AppIconData icon;

  const _SheetField({
    required this.controller,
    required this.hint,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      height: 48,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: palette.fieldOnCard,
        borderRadius: BorderRadius.circular(12),
      ),
      child: TextField(
        controller: controller,
        textAlignVertical: TextAlignVertical.center,
        cursorColor: palette.accentInk,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w500,
          color: palette.textPrimary,
        ),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w400,
            color: palette.textTertiary,
          ),
          prefixIcon: AppIcon(icon, size: 20, color: palette.textTertiary),
          filled: false,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          isDense: true,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        ),
      ),
    );
  }
}

class _ShareTile extends StatelessWidget {
  final AppIconData icon;
  final String label;
  final VoidCallback onTap;

  const _ShareTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: palette.card,
                borderRadius: BorderRadius.circular(10),
              ),
              child: AppIcon(icon, size: 19, color: palette.textPrimary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.w500,
                  fontSize: 15,
                  color: palette.textPrimary,
                ),
              ),
            ),
            AppIcon(
              AppIcons.chevronRight,
              size: 20,
              color: palette.textTertiary,
            ),
          ],
        ),
      ),
    );
  }
}
