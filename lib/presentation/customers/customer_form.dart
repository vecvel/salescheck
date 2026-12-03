import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/di/injection.dart';
import '../../core/layout/adaptive.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_toast.dart';
import '../../core/theme/colors.dart';
import '../../core/utils/currency_utils.dart';
import '../../core/utils/phone_utils.dart';
import '../../domain/entities/customer.dart';
import '../../domain/repositories/customer_repository.dart';
import '../../l10n/gen_l10n/app_localizations.dart';
import '../products/widgets/product_sheet_parts.dart';
import 'customer_draft.dart';
import 'widgets/customer_form_parts.dart';

/// Opens the add / edit customer form. Pass [customer] to edit; for a new
/// customer [initialName] / [initialPhone] pre-fill the fields. Resolves to
/// the saved customer (with its id), or `null` when dismissed or deleted.
/// When the phone belongs to someone else and the user picks "Open
/// existing", that existing customer is returned.
Future<Customer?> showCustomerForm(
  BuildContext context, {
  Customer? customer,
  String? initialName,
  String? initialPhone,
}) async {
  final result = await openCustomerForm(
    context,
    customer: customer,
    initialName: initialName,
    initialPhone: initialPhone,
  );
  return switch (result?.outcome) {
    CustomerFormOutcome.saved ||
    CustomerFormOutcome.openExisting => result!.customer,
    _ => null,
  };
}

/// How the customer form was closed (other than dismissing it).
enum CustomerFormOutcome {
  /// Added or updated; [CustomerFormResult.customer] is the saved row.
  saved,

  /// Hard-deleted (the customer had no sales or payments).
  deleted,

  /// Archived instead of deleted (they had sales or payments).
  archived,

  /// The phone belongs to [CustomerFormResult.customer] and the user chose
  /// to open that customer (restored when it was archived).
  openExisting,
}

class CustomerFormResult {
  final CustomerFormOutcome outcome;
  final Customer customer;

  const CustomerFormResult(this.outcome, this.customer);
}

/// [showCustomerForm] with the full outcome, for callers that react to a
/// delete / archive or "Open existing" differently from a save.
Future<CustomerFormResult?> openCustomerForm(
  BuildContext context, {
  Customer? customer,
  String? initialName,
  String? initialPhone,
  CustomerRepository? repository,
}) {
  return ProductSheetFrame.show<CustomerFormResult>(
    context,
    (_) => CustomerFormSheet(
      customer: customer,
      initialName: initialName,
      initialPhone: initialPhone,
      repository: repository,
    ),
  );
}

/// Upper-cases letters and drops anything that is not A–Z or 0–9 (GSTIN,
/// PAN).
class _UpperAlnumFormatter extends TextInputFormatter {
  const _UpperAlnumFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = newValue.text.toUpperCase().replaceAll(
      RegExp(r'[^A-Z0-9]'),
      '',
    );
    if (text == newValue.text) return newValue;
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

class CustomerFormSheet extends StatefulWidget {
  final Customer? customer;
  final String? initialName;
  final String? initialPhone;

  /// Defaults to the app's [CustomerRepository]; tests pass their own.
  final CustomerRepository? repository;

  const CustomerFormSheet({
    super.key,
    this.customer,
    this.initialName,
    this.initialPhone,
    this.repository,
  });

  @override
  State<CustomerFormSheet> createState() => _CustomerFormSheetState();
}

class _CustomerFormSheetState extends State<CustomerFormSheet> {
  late final CustomerRepository _repo =
      widget.repository ?? sl<CustomerRepository>();

  late final TextEditingController _name;
  late final TextEditingController _countryCode;
  late final TextEditingController _phone;
  late final TextEditingController _businessName;
  late final TextEditingController _gstin;
  late final TextEditingController _pan;
  late final TextEditingController _email;
  late final TextEditingController _billing1;
  late final TextEditingController _billing2;
  late final TextEditingController _billingCity;
  late final TextEditingController _billingPin;
  late final TextEditingController _shipping1;
  late final TextEditingController _shipping2;
  late final TextEditingController _shippingCity;
  late final TextEditingController _shippingPin;
  late final TextEditingController _notes;
  late final TextEditingController _opening;

  late CustomerType _type;
  String? _billingState;
  String? _shippingState;
  late bool _sameShipping;

  bool _submitted = false;
  bool _busy = false;

  /// Another customer with the typed phone (checked as you type).
  Customer? _duplicate;
  int _phoneCheck = 0;

  bool get _isEditing => widget.customer?.id != null;

  @override
  void initState() {
    super.initState();
    final c = widget.customer;
    TextEditingController ctl(String? v) =>
        TextEditingController(text: v ?? '');
    _type = c?.type ?? CustomerType.individual;
    _name = ctl(c?.name ?? widget.initialName?.trim());
    _countryCode = ctl(c?.countryCode ?? defaultCountryCode);
    _phone = ctl(c?.phone ?? widget.initialPhone?.trim());
    _businessName = ctl(c?.businessName);
    _gstin = ctl(c?.gstin);
    _pan = ctl(c?.pan);
    _email = ctl(c?.email);
    _billing1 = ctl(c?.billingAddress1);
    _billing2 = ctl(c?.billingAddress2);
    _billingCity = ctl(c?.billingCity);
    _billingPin = ctl(c?.billingPincode);
    _billingState = c?.billingState;
    _sameShipping = c?.shippingSameAsBilling ?? true;
    _shipping1 = ctl(c?.shippingAddress1);
    _shipping2 = ctl(c?.shippingAddress2);
    _shippingCity = ctl(c?.shippingCity);
    _shippingPin = ctl(c?.shippingPincode);
    _shippingState = c?.shippingState;
    _notes = ctl(c?.notes);
    final opening = c?.openingBalance ?? 0;
    _opening = ctl(opening > 0 ? fieldQty(opening) : '');
    if (_phone.text.isNotEmpty) _checkPhone();
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _countryCode,
      _phone,
      _businessName,
      _gstin,
      _pan,
      _email,
      _billing1,
      _billing2,
      _billingCity,
      _billingPin,
      _shipping1,
      _shipping2,
      _shippingCity,
      _shippingPin,
      _notes,
      _opening,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  CustomerDraft _draft() => CustomerDraft(
    type: _type,
    name: _name.text,
    countryCode: _countryCode.text,
    phone: _phone.text,
    businessName: _businessName.text,
    gstin: _gstin.text,
    pan: _pan.text,
    email: _email.text,
    billingAddress1: _billing1.text,
    billingAddress2: _billing2.text,
    billingCity: _billingCity.text,
    billingState: _billingState,
    billingPincode: _billingPin.text,
    shippingSameAsBilling: _sameShipping,
    shippingAddress1: _shipping1.text,
    shippingAddress2: _shipping2.text,
    shippingCity: _shippingCity.text,
    shippingState: _shippingState,
    shippingPincode: _shippingPin.text,
    notes: _notes.text,
    openingBalance: _opening.text,
  );

  // ── Phone duplicate check ─────────────────────────────────────────────────

  void _onPhoneChanged(String _) {
    setState(() => _duplicate = null);
    _checkPhone();
  }

  Future<void> _checkPhone() async {
    final check = ++_phoneCheck;
    final cc = _countryCode.text;
    final phone = _phone.text;
    if (!isValidCustomerPhone(phone, countryCode: cc)) return;
    final found = await _repo.findByPhone(cc, phone);
    if (!mounted || check != _phoneCheck) return;
    if (found != null && found.id != widget.customer?.id) {
      setState(() => _duplicate = found);
    }
  }

  Future<void> _openExisting() async {
    var existing = _duplicate;
    if (existing == null || _busy) return;
    _busy = true;
    try {
      if (existing.isArchived) {
        existing = existing.copyWith(isArchived: false);
        await _repo.updateCustomer(existing);
      }
      if (!mounted) return;
      Navigator.of(
        context,
      ).pop(CustomerFormResult(CustomerFormOutcome.openExisting, existing));
    } catch (e) {
      if (mounted) _showError(e);
    } finally {
      _busy = false;
    }
  }

  // ── GSTIN autofill ────────────────────────────────────────────────────────

  void _onGstinChanged(String value) {
    final fill = gstinAutofill(value);
    setState(() {
      if (fill == null) return;
      _pan.text = fill.pan;
      if (fill.state != null) _billingState = fill.state!.name;
    });
  }

  // ── Errors ────────────────────────────────────────────────────────────────

  String? _errorFor(
    CustomerField field,
    Map<CustomerField, CustomerFieldError> errors,
    AppLocalizations? l10n,
  ) {
    final error = errors[field];
    if (error == null) return null;
    // GSTIN shows as soon as all 15 characters are in; the rest after Save.
    final live =
        field == CustomerField.gstin && _gstin.text.trim().length >= 15;
    if (!_submitted && !live) return null;
    return switch (field) {
      CustomerField.name => l10n?.enterCustomerName ?? 'Enter a name.',
      CustomerField.phone =>
        error == CustomerFieldError.required
            ? l10n?.enterPhoneNumber ?? 'Enter a phone number.'
            : l10n?.invalidPhone ?? 'Enter a valid phone number.',
      CustomerField.businessName =>
        l10n?.enterBusinessName ?? 'Enter business name',
      CustomerField.gstin =>
        l10n?.invalidGstin ?? 'Enter a valid 15-character GSTIN.',
      CustomerField.pan =>
        l10n?.invalidPan ?? 'Enter a valid PAN (e.g. ABCDE1234F).',
      CustomerField.email =>
        l10n?.invalidEmail ?? 'Enter a valid email address.',
      CustomerField.billingPincode || CustomerField.shippingPincode =>
        l10n?.invalidPinCode ?? 'Enter a valid 6-digit PIN code.',
      CustomerField.openingBalance =>
        l10n?.invalidAmount ?? 'Enter a valid amount.',
    };
  }

  void _showError(Object e) {
    final l10n = AppLocalizations.of(context);
    AppToast.showError(
      context,
      title: l10n?.error(e.toString()) ?? 'Error: $e',
    );
  }

  // ── Actions ───────────────────────────────────────────────────────────────

  Future<void> _save() async {
    if (_busy) return;
    setState(() => _submitted = true);
    final draft = _draft();
    if (draft.validate().isNotEmpty || _duplicate != null) return;

    _busy = true;
    try {
      final customer = draft.toCustomer(base: widget.customer);
      final int id;
      if (_isEditing) {
        await _repo.updateCustomer(customer);
        id = customer.id!;
      } else {
        id = await _repo.addCustomer(customer);
      }
      final saved =
          (await _repo.getCustomer(id))?.customer ?? customer.copyWith(id: id);
      if (!mounted) return;
      Navigator.of(
        context,
      ).pop(CustomerFormResult(CustomerFormOutcome.saved, saved));
    } on DuplicatePhoneException catch (e) {
      if (mounted) setState(() => _duplicate = e.existing);
    } catch (e) {
      if (mounted) _showError(e);
    } finally {
      _busy = false;
    }
  }

  Future<void> _delete() async {
    final customer = widget.customer;
    final id = customer?.id;
    if (customer == null || id == null || _busy) return;
    final l10n = AppLocalizations.of(context);
    final summary = await _repo.getCustomer(id);
    if (!mounted) return;
    // deleteOrArchiveCustomer keeps anyone with sales or payments.
    final keeps =
        summary != null &&
        (summary.salesCount > 0 || summary.totalPaid > 0.005);
    final name = customer.displayName;
    final confirmed = await showProductConfirmDialog(
      context,
      title: keeps
          ? l10n?.archiveCustomer ?? 'Archive customer'
          : l10n?.deleteCustomer ?? 'Delete customer',
      message: keeps
          ? l10n?.archiveCustomerConfirm(name) ??
                '$name has sales or payments, so they will be archived: hidden '
                    'from your customer list, with their sales and payments kept.'
          : l10n?.deleteCustomerConfirm(name) ??
                "Delete $name? This can't be undone.",
      cancelLabel: l10n?.cancel ?? 'Cancel',
      confirmLabel: keeps
          ? l10n?.archive ?? 'Archive'
          : l10n?.delete ?? 'Delete',
    );
    if (!confirmed || !mounted) return;
    _busy = true;
    try {
      final deleted = await _repo.deleteOrArchiveCustomer(id);
      if (!mounted) return;
      Navigator.of(context).pop(
        CustomerFormResult(
          deleted ? CustomerFormOutcome.deleted : CustomerFormOutcome.archived,
          customer.copyWith(isArchived: !deleted),
        ),
      );
    } catch (e) {
      if (mounted) _showError(e);
    } finally {
      _busy = false;
    }
  }

  Future<void> _pickState({required bool billing}) async {
    final picked = await showStatePicker(
      context,
      selected: billing ? _billingState : _shippingState,
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (billing) {
        _billingState = picked.name;
      } else {
        _shippingState = picked.name;
      }
    });
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final palette = context.palette;
    final errors = _draft().validate();
    final isBusiness = _type == CustomerType.business;
    String? err(CustomerField f) => _errorFor(f, errors, l10n);
    final optional = l10n?.optional ?? 'Optional';
    void rebuild(String _) => setState(() {});
    // Tablets pair short fields side by side.
    final wide = Adaptive.isTablet(context);

    final duplicate = _duplicate;
    final phoneError = duplicate != null
        ? l10n?.phoneExists(duplicate.displayName) ??
              '${duplicate.displayName} already has this number.'
        : err(CustomerField.phone);

    final panField = CustomerTextField(
      fieldKey: const Key('customer-pan-field'),
      label: l10n?.pan ?? 'PAN',
      controller: _pan,
      hint: optional,
      maxLength: 10,
      inputFormatters: const [_UpperAlnumFormatter()],
      textCapitalization: TextCapitalization.characters,
      error: err(CustomerField.pan),
      onChanged: rebuild,
    );
    final emailField = CustomerTextField(
      fieldKey: const Key('customer-email-field'),
      label: l10n?.emailLabel ?? 'Email',
      controller: _email,
      hint: optional,
      keyboardType: TextInputType.emailAddress,
      maxLength: 120,
      error: err(CustomerField.email),
      onChanged: rebuild,
    );

    return CustomerSheetWidth(
      child: ProductSheetFrame(
        title: _isEditing
            ? l10n?.editCustomer ?? 'Edit customer'
            : l10n?.addCustomer ?? 'Add customer',
        primaryLabel: l10n?.save ?? 'Save',
        onPrimary: _save,
        children: [
          CustomerSegmented(
            keyPrefix: 'customer-type',
            labels: [
              l10n?.customerTypeIndividual ?? 'Individual',
              l10n?.customerTypeBusiness ?? 'Business',
            ],
            selected: isBusiness ? 1 : 0,
            onSelected: (i) => setState(
              () => _type = i == 1
                  ? CustomerType.business
                  : CustomerType.individual,
            ),
          ),
          const SizedBox(height: 16),
          if (isBusiness) ...[
            CustomerTextField(
              fieldKey: const Key('customer-business-name-field'),
              label: l10n?.businessName ?? 'Business Name',
              controller: _businessName,
              hint: l10n?.enterBusinessName ?? 'Enter business name',
              textCapitalization: TextCapitalization.words,
              maxLength: 100,
            ),
            const SizedBox(height: 16),
          ],
          CustomerTextField(
            fieldKey: const Key('customer-name-field'),
            label: isBusiness
                ? l10n?.contactPerson ?? 'Contact person'
                : l10n?.customerName ?? 'Customer Name',
            controller: _name,
            hint: l10n?.enterName ?? 'Enter name',
            textCapitalization: TextCapitalization.words,
            maxLength: 80,
            error: err(CustomerField.name),
            onChanged: rebuild,
          ),
          const SizedBox(height: 16),
          CustomerPhoneField(
            fieldKey: const Key('customer-phone-field'),
            label: l10n?.phoneNumber ?? 'Phone Number',
            countryCodeController: _countryCode,
            phoneController: _phone,
            hint: l10n?.phoneWhatsapp ?? 'Phone / WhatsApp',
            error: phoneError,
            onChanged: _onPhoneChanged,
            errorAction: duplicate == null
                ? null
                : Semantics(
                    button: true,
                    child: GestureDetector(
                      key: const Key('customer-open-existing'),
                      behavior: HitTestBehavior.opaque,
                      onTap: _openExisting,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text(
                          l10n?.openExisting ?? 'Open existing',
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: palette.accentInk,
                          ),
                        ),
                      ),
                    ),
                  ),
          ),
          const SizedBox(height: 16),
          if (isBusiness) ...[
            CustomerTextField(
              fieldKey: const Key('customer-gstin-field'),
              label: l10n?.gstin ?? 'GSTIN',
              controller: _gstin,
              hint: optional,
              maxLength: 15,
              inputFormatters: const [_UpperAlnumFormatter()],
              textCapitalization: TextCapitalization.characters,
              helper:
                  l10n?.gstinAutofillHint ??
                  'A valid GSTIN fills in PAN and state',
              error: err(CustomerField.gstin),
              onChanged: _onGstinChanged,
            ),
            const SizedBox(height: 16),
          ],
          if (wide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: panField),
                const SizedBox(width: 12),
                Expanded(child: emailField),
              ],
            )
          else ...[
            panField,
            const SizedBox(height: 16),
            emailField,
          ],
          const SizedBox(height: 16),
          ProductSectionLabel(
            l10n?.billingAddress ?? 'Billing address',
            trailing: optional,
          ),
          ..._addressFields(
            l10n,
            wide: wide,
            keyPrefix: 'customer-billing',
            line1: _billing1,
            line2: _billing2,
            city: _billingCity,
            pin: _billingPin,
            state: _billingState,
            pinError: err(CustomerField.billingPincode),
            onPickState: () => _pickState(billing: true),
          ),
          const SizedBox(height: 12),
          ProductOptionGroup(
            children: [
              ProductToggleRow(
                toggleKey: const Key('customer-same-shipping'),
                title:
                    l10n?.shippingSameAsBilling ?? 'Shipping same as billing',
                value: _sameShipping,
                onChanged: (v) => setState(() => _sameShipping = v),
              ),
            ],
          ),
          if (!_sameShipping) ...[
            const SizedBox(height: 16),
            ProductSectionLabel(
              l10n?.shippingAddress ?? 'Shipping address',
              trailing: optional,
            ),
            ..._addressFields(
              l10n,
              wide: wide,
              keyPrefix: 'customer-shipping',
              line1: _shipping1,
              line2: _shipping2,
              city: _shippingCity,
              pin: _shippingPin,
              state: _shippingState,
              pinError: err(CustomerField.shippingPincode),
              onPickState: () => _pickState(billing: false),
            ),
          ],
          const SizedBox(height: 16),
          CustomerTextField(
            fieldKey: const Key('customer-opening-field'),
            label: l10n?.openingBalance ?? 'Opening balance',
            controller: _opening,
            hint: '0.00',
            prefixText: CurrencyUtils.currencySymbol,
            keyboardType: decimalKeyboard,
            inputFormatters: decimalFormatters,
            helper: l10n?.openingBalanceHint ?? 'Amount they already owe you',
            error: err(CustomerField.openingBalance),
            onChanged: rebuild,
          ),
          const SizedBox(height: 16),
          CustomerTextField(
            fieldKey: const Key('customer-notes-field'),
            label: l10n?.notes ?? 'Notes',
            controller: _notes,
            hint: l10n?.notesHint ?? 'Add any extra details...',
            textCapitalization: TextCapitalization.sentences,
            maxLength: 500,
            maxLines: 4,
          ),
          if (_isEditing) ...[
            const SizedBox(height: 20),
            _buildDeleteButton(l10n),
          ],
        ],
      ),
    );
  }

  List<Widget> _addressFields(
    AppLocalizations? l10n, {
    required bool wide,
    required String keyPrefix,
    required TextEditingController line1,
    required TextEditingController line2,
    required TextEditingController city,
    required TextEditingController pin,
    required String? state,
    required String? pinError,
    required VoidCallback onPickState,
  }) {
    final cityField = CustomerTextField(
      fieldKey: Key('$keyPrefix-city'),
      controller: city,
      hint: l10n?.city ?? 'City',
      textCapitalization: TextCapitalization.words,
      maxLength: 60,
    );
    final pinField = CustomerTextField(
      fieldKey: Key('$keyPrefix-pin'),
      controller: pin,
      hint: l10n?.pinCode ?? 'PIN code',
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      maxLength: 6,
      error: pinError,
      onChanged: (_) => setState(() {}),
    );
    final stateField = CustomerSelectField(
      fieldKey: Key('$keyPrefix-state'),
      value: state,
      hint: l10n?.selectState ?? 'Select state',
      onTap: onPickState,
    );
    return [
      CustomerTextField(
        fieldKey: Key('$keyPrefix-line1'),
        controller: line1,
        hint: l10n?.addressLine1 ?? 'Address line 1',
        textCapitalization: TextCapitalization.words,
        maxLength: 120,
      ),
      const SizedBox(height: 8),
      CustomerTextField(
        fieldKey: Key('$keyPrefix-line2'),
        controller: line2,
        hint: l10n?.addressLine2 ?? 'Address line 2',
        textCapitalization: TextCapitalization.words,
        maxLength: 120,
      ),
      const SizedBox(height: 8),
      if (wide)
        // City, state and PIN on one line.
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 3, child: cityField),
            const SizedBox(width: 8),
            Expanded(flex: 3, child: stateField),
            const SizedBox(width: 8),
            Expanded(flex: 2, child: pinField),
          ],
        )
      else ...[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: cityField),
            const SizedBox(width: 8),
            Expanded(child: pinField),
          ],
        ),
        const SizedBox(height: 8),
        stateField,
      ],
    ];
  }

  Widget _buildDeleteButton(AppLocalizations? l10n) {
    final palette = context.palette;
    return Semantics(
      button: true,
      child: GestureDetector(
        key: const Key('customer-delete'),
        behavior: HitTestBehavior.opaque,
        onTap: _delete,
        child: SizedBox(
          height: 44,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AppIcon(AppIcons.trash, size: 18, color: palette.danger),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  l10n?.deleteCustomer ?? 'Delete customer',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: palette.danger,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
