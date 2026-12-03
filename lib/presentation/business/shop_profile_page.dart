import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/di/injection.dart';
import '../../core/layout/adaptive.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_toast.dart';
import '../../core/theme/colors.dart';
import '../../core/utils/gst.dart';
import '../../data/datasources/local/app_database.dart' show formatInvoiceNumber;
import '../../domain/entities/shop_profile.dart';
import '../../domain/repositories/shop_profile_repository.dart';
import '../../l10n/gen_l10n/app_localizations.dart';
import '../common/bottom_dock.dart';
import 'widgets/business_scaffold.dart';

/// Opens the Shop profile page (from the Business page).
Future<void> openShopProfile(BuildContext context) => Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ShopProfilePage()),
    );

/// Loose UPI ID check: `name@handle`.
bool isValidUpiId(String value) => RegExp(
      r'^[A-Za-z0-9][A-Za-z0-9._-]{0,255}@[A-Za-z][A-Za-z0-9.-]{1,63}$',
    ).hasMatch(value.trim());

/// Loose email check: `something@domain.tld`.
bool isValidEmail(String value) =>
    RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]{2,}$').hasMatch(value.trim());

/// The shop's own details used on invoices, reminders and UPI links:
/// name, contact, address, state, GSTIN, UPI ID and invoice numbering.
class ShopProfilePage extends StatefulWidget {
  const ShopProfilePage({super.key});

  @override
  State<ShopProfilePage> createState() => _ShopProfilePageState();
}

class _ShopProfilePageState extends State<ShopProfilePage> {
  final _business = TextEditingController();
  final _owner = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _address = TextEditingController();
  final _gstin = TextEditingController();
  final _upi = TextEditingController();
  final _prefix = TextEditingController();

  ShopProfile? _profile;
  String? _state;
  bool _submitted = false;
  bool _saving = false;

  ShopProfileRepository get _repo => sl<ShopProfileRepository>();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await _repo.get();
    if (!mounted) return;
    setState(() {
      _profile = p;
      _business.text = p.businessName ?? '';
      _owner.text = p.shopOwnerName ?? '';
      _phone.text = p.phone ?? '';
      _email.text = p.email ?? '';
      _address.text = p.address ?? '';
      _gstin.text = p.gstin ?? '';
      _upi.text = p.upiId ?? '';
      _prefix.text = p.invoicePrefix;
      _state = stateByName(p.state)?.name ?? _blank(p.state);
    });
  }

  @override
  void dispose() {
    for (final c in [_business, _owner, _phone, _email, _address, _gstin, _upi, _prefix]) {
      c.dispose();
    }
    super.dispose();
  }

  static String? _blank(String? v) {
    final t = v?.trim();
    return t == null || t.isEmpty ? null : t;
  }

  // ── Validation ────────────────────────────────────────────────────────────

  String? _gstinError(AppLocalizations? l10n) {
    final g = _gstin.text.trim();
    if (g.isEmpty || isValidGstin(g)) return null;
    // Wait until the full 15 characters (or a save) before complaining.
    if (!_submitted && g.length < 15) return null;
    return l10n?.invalidGstin ?? 'Enter a valid 15-character GSTIN.';
  }

  String? _emailError(AppLocalizations? l10n) {
    final e = _email.text.trim();
    if (!_submitted || e.isEmpty || isValidEmail(e)) return null;
    return l10n?.invalidEmail ?? 'Enter a valid email address.';
  }

  String? _upiError(AppLocalizations? l10n) {
    final u = _upi.text.trim();
    if (!_submitted || u.isEmpty || isValidUpiId(u)) return null;
    return l10n?.invalidUpiId ?? 'Enter a UPI ID like name@bank.';
  }

  void _onGstinChanged(String value) {
    final code = stateCodeFromGstin(value);
    final state = stateByCode(code);
    setState(() {
      if (state != null && !state.legacy) _state = state.name;
    });
  }

  // ── Actions ───────────────────────────────────────────────────────────────

  Future<void> _pickState() async {
    final picked = await _StatePickerSheet.show(context, selected: _state);
    if (picked == null || !mounted) return;
    setState(() => _state = picked.isEmpty ? null : picked);
  }

  Future<void> _save() async {
    if (_saving) return;
    final l10n = AppLocalizations.of(context);
    setState(() => _submitted = true);
    if (_gstinError(l10n) != null || _emailError(l10n) != null || _upiError(l10n) != null) {
      return;
    }
    setState(() => _saving = true);
    try {
      // Re-read so the invoice counter moved by a sale meanwhile is kept.
      final current = await _repo.get();
      final prefix = _prefix.text.trim();
      await _repo.save(current.copyWith(
        businessName: _blank(_business.text),
        shopOwnerName: _blank(_owner.text),
        phone: _blank(_phone.text),
        email: _blank(_email.text),
        address: _blank(_address.text),
        state: _state,
        gstin: _blank(_gstin.text)?.toUpperCase(),
        upiId: _blank(_upi.text),
        invoicePrefix: prefix.isEmpty ? 'INV-' : prefix,
      ));
      if (!mounted) return;
      AppToast.showSuccess(context, title: l10n?.shopProfileSaved ?? 'Shop profile saved');
      Navigator.of(context).maybePop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final palette = context.palette;
    final profile = _profile;

    return BusinessScaffold(
      title: l10n?.shopProfile ?? 'Shop profile',
      body: profile == null
          ? const SizedBox.shrink()
          // On tablets the form and its save button sit in a centred column.
          : ReadableGutter(builder: (context, gutter) => DockScope(child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: DockScrollArea(child: ListView(
                    padding: EdgeInsets.fromLTRB(gutter, 4, gutter, 16),
                    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                    children: [
                      _Section(
                        title: l10n?.shopDetails ?? 'Shop Details',
                        children: [
                          ..._pair(
                            context,
                            _Field(
                              fieldKey: const Key('shop-business-field'),
                              label: l10n?.businessName ?? 'Business Name',
                              controller: _business,
                              textCapitalization: TextCapitalization.words,
                              maxLength: 80,
                            ),
                            _Field(
                              fieldKey: const Key('shop-owner-field'),
                              label: l10n?.ownerName ?? 'Owner Name',
                              controller: _owner,
                              textCapitalization: TextCapitalization.words,
                              maxLength: 80,
                            ),
                          ),
                          ..._pair(
                            context,
                            _Field(
                              fieldKey: const Key('shop-phone-field'),
                              label: l10n?.phoneNumber ?? 'Phone Number',
                              controller: _phone,
                              keyboardType: TextInputType.phone,
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(RegExp(r'[0-9+ \-]')),
                              ],
                              maxLength: 20,
                            ),
                            _Field(
                              fieldKey: const Key('shop-email-field'),
                              label: l10n?.emailLabel ?? 'Email',
                              controller: _email,
                              hint: l10n?.optional ?? 'Optional',
                              keyboardType: TextInputType.emailAddress,
                              maxLength: 120,
                              error: _emailError(l10n),
                              onChanged: (_) => setState(() {}),
                            ),
                          ),
                          _Field(
                            fieldKey: const Key('shop-address-field'),
                            label: l10n?.addressLabel ?? 'Address',
                            controller: _address,
                            textCapitalization: TextCapitalization.sentences,
                            maxLines: 3,
                            maxLength: 240,
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      _Section(
                        title: l10n?.gstSection ?? 'GST',
                        children: [
                          ..._pair(
                            context,
                            _Field(
                              fieldKey: const Key('shop-gstin-field'),
                              label: l10n?.gstin ?? 'GSTIN',
                              controller: _gstin,
                              hint: l10n?.optional ?? 'Optional',
                              textCapitalization: TextCapitalization.characters,
                              inputFormatters: [
                                _UpperCaseFormatter(),
                                FilteringTextInputFormatter.allow(RegExp(r'[A-Z0-9]')),
                              ],
                              maxLength: 15,
                              error: _gstinError(l10n),
                              helper: isValidGstin(_gstin.text)
                                  ? l10n?.gstinStateHint ?? 'State is filled in from the GSTIN.'
                                  : null,
                              onChanged: _onGstinChanged,
                            ),
                            _PickerField(
                              fieldKey: const Key('shop-state-field'),
                              label: l10n?.stateLabel ?? 'State',
                              value: _state,
                              hint: l10n?.selectState ?? 'Select state',
                              onTap: _pickState,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      _Section(
                        title: l10n?.invoiceSettings ?? 'Payments & invoices',
                        children: [
                          ..._pair(
                            context,
                            _Field(
                              fieldKey: const Key('shop-upi-field'),
                              label: l10n?.upiId ?? 'UPI ID',
                              controller: _upi,
                              hint: 'name@bank',
                              keyboardType: TextInputType.emailAddress,
                              maxLength: 120,
                              error: _upiError(l10n),
                              onChanged: (_) => setState(() {}),
                            ),
                            _Field(
                              fieldKey: const Key('shop-prefix-field'),
                              label: l10n?.invoicePrefix ?? 'Invoice prefix',
                              controller: _prefix,
                              hint: 'INV-',
                              textCapitalization: TextCapitalization.characters,
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9/_\-]')),
                              ],
                              maxLength: 10,
                              onChanged: (_) => setState(() {}),
                            ),
                          ),
                          _ReadOnlyField(
                            fieldKey: const Key('shop-next-invoice'),
                            label: l10n?.nextInvoiceNumber ?? 'Next invoice number',
                            value: formatInvoiceNumber(
                              _prefix.text.trim().isEmpty ? 'INV-' : _prefix.text.trim(),
                              profile.nextInvoiceNumber,
                            ),
                            helper: l10n?.nextInvoiceHint ??
                                'Goes up by one with each new sale.',
                          ),
                        ],
                      ),
                    ],
                  )),
                ),
                BottomDock(
                  left: gutter,
                  right: gutter,
                  child: Semantics(
                    button: true,
                    child: GestureDetector(
                      key: const Key('shop-save'),
                      behavior: HitTestBehavior.opaque,
                      onTap: _save,
                      child: Container(
                        height: 48,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: palette.accentDeep,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          l10n?.save ?? 'Save',
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: palette.onAccent,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ))),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  Parts
// ─────────────────────────────────────────────────────────────────────────────

class _UpperCaseFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) =>
      newValue.copyWith(text: newValue.text.toUpperCase());
}

/// Two fields side by side on tablets; on phones they stay two rows of the
/// [_Section]. Spread into its children.
List<Widget> _pair(BuildContext context, Widget first, Widget second) {
  if (!Adaptive.isTablet(context)) return [first, second];
  return [
    Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: first),
        const SizedBox(width: 12),
        Expanded(child: second),
      ],
    ),
  ];
}

/// A titled card holding fields, spaced 14 apart.
class _Section extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const _Section({required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: palette.textSecondary,
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: palette.card,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) const SizedBox(height: 14),
                children[i],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _FieldLabel extends StatelessWidget {
  final String text;

  const _FieldLabel(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: 2, bottom: 6),
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 12, color: context.palette.textSecondary),
        ),
      );
}

class _BelowText extends StatelessWidget {
  final String? error;
  final String? helper;

  const _BelowText({this.error, this.helper});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final text = error ?? helper;
    if (text == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(left: 2, top: 6),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          color: error != null ? palette.danger : palette.textTertiary,
        ),
      ),
    );
  }
}

/// Borderless text field on the field shade of the card, label above,
/// error or helper below.
class _Field extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final String? hint;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onChanged;
  final String? error;
  final String? helper;
  final int maxLines;
  final int? maxLength;
  final TextCapitalization textCapitalization;
  final Key? fieldKey;

  const _Field({
    required this.label,
    required this.controller,
    this.hint,
    this.keyboardType,
    this.inputFormatters,
    this.onChanged,
    this.error,
    this.helper,
    this.maxLines = 1,
    this.maxLength,
    this.textCapitalization = TextCapitalization.none,
    this.fieldKey,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final multiline = maxLines > 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _FieldLabel(label),
        Container(
          constraints: const BoxConstraints(minHeight: 46),
          alignment: multiline ? Alignment.topLeft : Alignment.center,
          decoration: BoxDecoration(
            color: error != null
                ? palette.statusFill(palette.danger, palette.fieldOnCard)
                : palette.fieldOnCard,
            borderRadius: BorderRadius.circular(12),
          ),
          child: TextField(
            key: fieldKey,
            controller: controller,
            keyboardType: multiline ? TextInputType.multiline : keyboardType,
            inputFormatters: [
              ...?inputFormatters,
              if (maxLength != null) LengthLimitingTextInputFormatter(maxLength),
            ],
            onChanged: onChanged,
            minLines: multiline ? 2 : 1,
            maxLines: maxLines,
            textCapitalization: textCapitalization,
            textAlignVertical: multiline ? TextAlignVertical.top : TextAlignVertical.center,
            cursorColor: palette.accentInk,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w500,
              color: palette.textPrimary,
            ),
            decoration: InputDecoration(
              hintText: hint,
              hintMaxLines: 1,
              hintStyle: TextStyle(
                fontSize: 15,
                color: palette.textTertiary,
                fontWeight: FontWeight.w400,
              ),
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              disabledBorder: InputBorder.none,
              errorBorder: InputBorder.none,
              focusedErrorBorder: InputBorder.none,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            ),
          ),
        ),
        _BelowText(error: error, helper: helper),
      ],
    );
  }
}

/// A field-shaped row that opens a picker.
class _PickerField extends StatelessWidget {
  final String label;
  final String? value;
  final String hint;
  final VoidCallback onTap;
  final Key? fieldKey;

  const _PickerField({
    required this.label,
    required this.value,
    required this.hint,
    required this.onTap,
    this.fieldKey,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _FieldLabel(label),
        Semantics(
          button: true,
          child: GestureDetector(
            key: fieldKey,
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: Container(
              height: 46,
              padding: const EdgeInsets.only(left: 14, right: 10),
              decoration: BoxDecoration(
                color: palette.fieldOnCard,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      value ?? hint,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: value != null ? FontWeight.w500 : FontWeight.w400,
                        color: value != null ? palette.textPrimary : palette.textTertiary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  AppIcon(AppIcons.chevronDown, size: 18, color: palette.textTertiary),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Non-editable value in the field shade, with a helper line.
class _ReadOnlyField extends StatelessWidget {
  final String label;
  final String value;
  final String? helper;
  final Key? fieldKey;

  const _ReadOnlyField({
    required this.label,
    required this.value,
    this.helper,
    this.fieldKey,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _FieldLabel(label),
        Container(
          height: 46,
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: palette.fieldOnCard,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            value,
            key: fieldKey,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: palette.textSecondary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        _BelowText(helper: helper),
      ],
    );
  }
}

/// Searchable list of states and union territories (legacy codes hidden).
/// Resolves to the picked state's name, `''` for "Not set", or `null` when
/// dismissed.
class _StatePickerSheet extends StatefulWidget {
  final String? selected;

  const _StatePickerSheet({this.selected});

  static Future<String?> show(BuildContext context, {String? selected}) {
    return showModalBottomSheet<String>(
      useRootNavigator: true,
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.palette.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _StatePickerSheet(selected: selected),
    );
  }

  @override
  State<_StatePickerSheet> createState() => _StatePickerSheetState();
}

class _StatePickerSheetState extends State<_StatePickerSheet> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final palette = context.palette;
    final media = MediaQuery.of(context);
    final query = _search.text.trim().toLowerCase();
    final states = indianStates
        .where((s) => !s.legacy)
        .where((s) => query.isEmpty || s.name.toLowerCase().contains(query) || s.code == query)
        .toList()
      ..sort((a, b) => a.name.compareTo(b.name));

    final rows = <Widget>[
      if (query.isEmpty)
        _StateRow(
          title: l10n?.notSet ?? 'Not set',
          selected: widget.selected == null,
          onTap: () => Navigator.pop(context, ''),
        ),
      for (final s in states)
        _StateRow(
          key: Key('state-${s.code}'),
          title: s.name,
          code: s.code,
          selected: widget.selected == s.name,
          onTap: () => Navigator.pop(context, s.name),
        ),
    ];

    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: SizedBox(
        height: media.size.height * 0.75,
        child: TabletReadable(child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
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
                  Text(
                    l10n?.selectState ?? 'Select state',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                      color: palette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    height: 44,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: palette.fieldOnCard,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        AppIcon(AppIcons.search, size: 18, color: palette.textTertiary),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            key: const Key('state-search'),
                            controller: _search,
                            onChanged: (_) => setState(() {}),
                            cursorColor: palette.accentInk,
                            style: TextStyle(fontSize: 15, color: palette.textPrimary),
                            decoration: InputDecoration(
                              hintText: l10n?.searchStates ?? 'Search states...',
                              hintStyle: TextStyle(fontSize: 15, color: palette.textTertiary),
                              filled: false,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              isDense: true,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.separated(
                padding: EdgeInsets.only(bottom: 12 + media.padding.bottom),
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                itemCount: rows.length,
                separatorBuilder: (_, _) => Container(height: 1, color: palette.separator),
                itemBuilder: (_, i) => rows[i],
              ),
            ),
          ],
        )),
      ),
    );
  }
}

class _StateRow extends StatelessWidget {
  final String title;
  final String? code;
  final bool selected;
  final VoidCallback onTap;

  const _StateRow({
    super.key,
    required this.title,
    this.code,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 50),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: selected ? palette.accentInk : palette.textPrimary,
                  ),
                ),
              ),
              if (code != null) ...[
                const SizedBox(width: 8),
                Text(
                  code!,
                  style: TextStyle(
                    fontSize: 13,
                    color: palette.textTertiary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
              const SizedBox(width: 10),
              SizedBox(
                width: 20,
                child: selected
                    ? AppIcon(AppIcons.check, size: 20, color: palette.accentInk)
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
