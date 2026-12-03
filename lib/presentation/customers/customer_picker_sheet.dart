import 'package:flutter/material.dart';

import '../../core/di/injection.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_toast.dart';
import '../../core/theme/colors.dart';
import '../../core/utils/avatar_utils.dart';
import '../../core/utils/currency_utils.dart';
import '../../core/utils/phone_utils.dart';
import '../../domain/entities/customer.dart';
import '../../domain/repositories/customer_repository.dart';
import '../../l10n/gen_l10n/app_localizations.dart';
import '../common/empty_state_graphic.dart';
import '../products/widgets/product_sheet_parts.dart';
import 'customer_draft.dart';
import 'widgets/customer_form_parts.dart';

/// Picks the customer of a sale: search by name, business name, phone or
/// GSTIN, or quick-add a new one with just a name and phone. A phone that
/// is already taken selects that customer instead. Resolves to the chosen
/// customer, or null when dismissed.
Future<Customer?> showCustomerPicker(
  BuildContext context, {
  int? selectedId,
  CustomerRepository? repository,
}) {
  return ProductSheetFrame.show<Customer>(
    context,
    (_) => CustomerPickerSheet(selectedId: selectedId, repository: repository),
  );
}

class CustomerPickerSheet extends StatefulWidget {
  final int? selectedId;

  /// Defaults to the app's [CustomerRepository]; tests pass their own.
  final CustomerRepository? repository;

  const CustomerPickerSheet({super.key, this.selectedId, this.repository});

  @override
  State<CustomerPickerSheet> createState() => _CustomerPickerSheetState();
}

class _CustomerPickerSheetState extends State<CustomerPickerSheet> {
  late final CustomerRepository _repo =
      widget.repository ?? sl<CustomerRepository>();

  final TextEditingController _search = TextEditingController();
  final TextEditingController _name = TextEditingController();
  final TextEditingController _countryCode = TextEditingController(
    text: defaultCountryCode,
  );
  final TextEditingController _phone = TextEditingController();

  List<CustomerSummary>? _customers;
  bool _adding = false;
  bool _submitted = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await _repo.getCustomers();
      if (mounted) setState(() => _customers = list);
    } catch (e) {
      if (mounted) setState(() => _customers = const []);
    }
  }

  @override
  void dispose() {
    _search.dispose();
    _name.dispose();
    _countryCode.dispose();
    _phone.dispose();
    super.dispose();
  }

  /// Switches to quick add, carrying over the search text as the phone
  /// (when it is a number) or the name.
  void _startAdding() {
    final q = _search.text.trim();
    final isPhone = q.isNotEmpty && RegExp(r'^[\d\s+\-()]+$').hasMatch(q);
    setState(() {
      _adding = true;
      if (isPhone) {
        _phone.text = q.replaceAll(RegExp(r'[^\d ]'), '');
      } else {
        _name.text = q;
      }
    });
  }

  Map<CustomerField, CustomerFieldError> _quickErrors() {
    final all = CustomerDraft(
      name: _name.text,
      phone: _phone.text,
      countryCode: _countryCode.text,
    ).validate();
    return {
      for (final e in all.entries)
        if (e.key == CustomerField.name || e.key == CustomerField.phone)
          e.key: e.value,
    };
  }

  Future<void> _saveNew() async {
    if (_busy) return;
    setState(() => _submitted = true);
    if (_quickErrors().isNotEmpty) return;
    final l10n = AppLocalizations.of(context);
    _busy = true;
    try {
      final result = await quickAddCustomer(
        _repo,
        name: _name.text,
        phone: _phone.text,
        countryCode: _countryCode.text,
      );
      if (!mounted) return;
      if (result.existed) {
        final name = result.customer.displayName;
        AppToast.showInfo(
          context,
          title:
              l10n?.customerExistsSelected(name) ??
              '$name already has this number, so they were selected.',
        );
      }
      Navigator.of(context).pop(result.customer);
    } catch (e) {
      if (!mounted) return;
      AppToast.showError(
        context,
        title: l10n?.error(e.toString()) ?? 'Error: $e',
      );
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (_adding) {
      final errors = _submitted
          ? _quickErrors()
          : const <CustomerField, CustomerFieldError>{};
      final nameError = errors.containsKey(CustomerField.name)
          ? l10n?.enterCustomerName ?? 'Enter a name.'
          : null;
      final phoneError = switch (errors[CustomerField.phone]) {
        CustomerFieldError.required =>
          l10n?.enterPhoneNumber ?? 'Enter a phone number.',
        CustomerFieldError.invalid =>
          l10n?.invalidPhone ?? 'Enter a valid phone number.',
        null => null,
      };
      return CustomerSheetWidth(
        maxWidth: CustomerSheetWidth.compact,
        child: ProductSheetFrame(
          title: l10n?.newCustomer ?? 'New customer',
          primaryLabel: l10n?.save ?? 'Save',
          onPrimary: _saveNew,
          children: [
            CustomerTextField(
              fieldKey: const Key('quick-customer-name'),
              label: l10n?.customerName ?? 'Customer Name',
              controller: _name,
              hint: l10n?.enterName ?? 'Enter name',
              autofocus: _name.text.isEmpty,
              textCapitalization: TextCapitalization.words,
              maxLength: 80,
              error: nameError,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 16),
            CustomerPhoneField(
              fieldKey: const Key('quick-customer-phone'),
              label: l10n?.phoneNumber ?? 'Phone Number',
              countryCodeController: _countryCode,
              phoneController: _phone,
              hint: l10n?.phoneWhatsapp ?? 'Phone / WhatsApp',
              autofocus: _name.text.isNotEmpty && _phone.text.isEmpty,
              error: phoneError,
              onChanged: (_) => setState(() {}),
            ),
          ],
        ),
      );
    }

    final palette = context.palette;
    final all = _customers;
    final visible = all == null ? null : filterCustomers(all, _search.text);

    return CustomerSheetWidth(
      maxWidth: CustomerSheetWidth.compact,
      child: ProductSheetFrame(
        title: l10n?.chooseCustomer ?? 'Choose customer',
        children: [
          CustomerTextField(
            fieldKey: const Key('customer-picker-search'),
            controller: _search,
            hint: l10n?.searchCustomers ?? 'Search customers...',
            onChanged: (_) => setState(() {}),
            trailing: Padding(
              padding: const EdgeInsets.only(right: 12),
              child: AppIcon(
                AppIcons.search,
                size: 19,
                color: palette.textTertiary,
              ),
            ),
          ),
          const SizedBox(height: 12),
          ProductOptionGroup(
            children: [
              Semantics(
                button: true,
                child: GestureDetector(
                  key: const Key('customer-picker-new'),
                  behavior: HitTestBehavior.opaque,
                  onTap: _startAdding,
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 52),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Row(
                      children: [
                        AppIcon(
                          AppIcons.plus,
                          size: 20,
                          color: palette.accentInk,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            l10n?.newCustomer ?? 'New customer',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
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
          ),
          const SizedBox(height: 12),
          if (visible != null && visible.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: EmptyStateGraphic(size: 96)),
            )
          else if (visible != null)
            ProductOptionGroup(
              children: [
                for (final s in visible)
                  _PickerRow(
                    key: Key('customer-picker-row-${s.id}'),
                    summary: s,
                    selected: s.id == widget.selectedId,
                    onTap: () => Navigator.of(context).pop(s.customer),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _PickerRow extends StatelessWidget {
  final CustomerSummary summary;
  final bool selected;
  final VoidCallback onTap;

  const _PickerRow({
    super.key,
    required this.summary,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = AppLocalizations.of(context);
    final c = summary.customer;
    final name = summary.displayName;
    final subtitle = customerSubtitle(c);
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          color: selected ? palette.tint(palette.fieldOnCard) : null,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              NameAvatar(name: name, size: 34, fontSize: 14),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: selected
                            ? palette.accentInk
                            : palette.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: palette.textTertiary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              if (summary.hasDue) ...[
                const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 110),
                  child: Text(
                    '${CurrencyUtils.formatShort(summary.totalDue)} ${l10n?.due ?? 'due'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: palette.warning,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
              if (selected) ...[
                const SizedBox(width: 8),
                AppIcon(AppIcons.check, size: 20, color: palette.accentInk),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
