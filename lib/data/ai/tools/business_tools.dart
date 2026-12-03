import 'package:salescheck_ai/salescheck_ai.dart';

import '../../../core/utils/gst.dart';
import '../../../domain/entities/shop_profile.dart';
import '../../../domain/repositories/shop_profile_repository.dart';
import '../../../presentation/business/shop_profile_page.dart'
    show isValidEmail, isValidUpiId;
import '../../datasources/local/app_database.dart' show formatInvoiceNumber;
import 'common.dart';
import 'shop_tool_labels.dart';

/// The shop profile tools: read the shop's own details and change them.
///
/// Both write the single `settings` row through [ShopProfileRepository],
/// the same row the Settings page profile sheet (`SettingsRepository`) and
/// the Shop profile page use, so a change shows on both screens.
List<AiTool> businessTools(ShopToolContext ctx) => [
  GetBusinessProfileTool(ctx),
  UpdateBusinessProfileTool(ctx),
];

/// What the screens use when no prefix is saved.
const String _defaultPrefix = 'INV-';

// Field limits of the Shop profile page.
const int _maxName = 80;
const int _maxPhone = 20;
const int _maxEmail = 120;
const int _maxAddress = 240;
const int _maxUpi = 120;
const int _maxPrefix = 10;

final RegExp _phoneChars = RegExp(r'^[0-9+ \-]+$');
final RegExp _prefixChars = RegExp(r'^[A-Za-z0-9/_\-]+$');

/// The fields the tools know, in the order of the Shop profile page.
enum _Field {
  ownerName('owner_name'),
  businessName('business_name'),
  phone('phone'),
  email('email'),
  address('address'),
  state('state'),
  gstin('gstin'),
  upiId('upi_id'),
  invoicePrefix('invoice_prefix');

  final String key;
  const _Field(this.key);

  String? of(ShopProfile p) => switch (this) {
    _Field.ownerName => p.shopOwnerName,
    _Field.businessName => p.businessName,
    _Field.phone => p.phone,
    _Field.email => p.email,
    _Field.address => p.address,
    _Field.state => p.state,
    _Field.gstin => p.gstin,
    _Field.upiId => p.upiId,
    _Field.invoicePrefix => p.invoicePrefix,
  };

  String label(BusinessToolLabels l) => switch (this) {
    _Field.ownerName => l.ownerName,
    _Field.businessName => l.businessName,
    _Field.phone => l.phone,
    _Field.email => l.email,
    _Field.address => l.address,
    _Field.state => l.state,
    _Field.gstin => l.gstin,
    _Field.upiId => l.upiId,
    _Field.invoicePrefix => l.invoicePrefix,
  };
}

/// Fields that can be emptied. The owner name is required by the Settings
/// profile sheet, and an empty invoice prefix means `INV-` on the Shop
/// profile page, so neither is cleared.
const List<_Field> _clearable = [
  _Field.businessName,
  _Field.phone,
  _Field.email,
  _Field.address,
  _Field.state,
  _Field.gstin,
  _Field.upiId,
];

String? _blank(String? v) {
  final t = v?.trim();
  return t == null || t.isEmpty ? null : t;
}

/// The profile for the model: set fields, plus which ones are empty.
Map<String, Object?> _profileJson(ShopProfile p) {
  final prefix = p.invoicePrefix.isEmpty ? _defaultPrefix : p.invoicePrefix;
  final state = stateByName(p.state);
  return {
    for (final f in _Field.values)
      if (f != _Field.invoicePrefix && _blank(f.of(p)) != null)
        f.key: f.of(p),
    if (state != null) 'state_code': state.code,
    'invoice_prefix': prefix,
    'next_invoice_number': p.nextInvoiceNumber,
    'next_invoice': formatInvoiceNumber(prefix, p.nextInvoiceNumber),
    'not_set': [
      for (final f in _Field.values)
        if (f != _Field.invoicePrefix && _blank(f.of(p)) == null) f.key,
    ],
  };
}

/// The shop's own details as saved.
class GetBusinessProfileTool extends AiTool {
  final ShopToolContext ctx;
  const GetBusinessProfileTool(this.ctx);

  @override
  AiToolKind get kind => AiToolKind.read;

  @override
  AiToolSpec get spec => const AiToolSpec(
    name: 'get_business_profile',
    description:
        'The shop\'s own details used on invoices, reminders and UPI '
        'links: owner name, business name, phone, email, address, state, '
        'GSTIN, UPI ID, invoice prefix and the next invoice number. '
        'not_set lists the empty fields.',
  );

  @override
  Future<Object?> run(Map<String, Object?> args) async {
    final repo = ctx.need(ctx.shopProfile, 'The shop profile');
    return _profileJson(await repo.get());
  }
}

/// The checked change: the profile before and after, what changed.
class _Plan {
  final ShopProfile before;
  final ShopProfile after;
  final List<_Field> changed;

  /// The state name filled in from a new GSTIN, as the page does.
  final String? stateFromGstin;

  const _Plan(this.before, this.after, this.changed, this.stateFromGstin);
}

/// Changes the shop's details, with the Shop profile page's checks.
class UpdateBusinessProfileTool extends AiTool {
  final ShopToolContext ctx;
  const UpdateBusinessProfileTool(this.ctx);

  BusinessToolLabels get _l => ctx.labels.business;

  @override
  AiToolKind get kind => AiToolKind.write;

  @override
  AiToolSpec get spec => AiToolSpec(
    name: 'update_business_profile',
    description:
        'Changes the shop\'s own details (shown on the Settings and Shop '
        'profile pages, invoices and reminders). Pass only the fields the '
        'user wants changed, with the exact value they gave; never guess a '
        'value. If the user did not say the new value, ask them. To empty '
        'a field, list it in clear_fields. A valid GSTIN also sets the '
        'state. The next invoice number cannot be changed. The user '
        'confirms before it is saved.',
    parameters: {
      'type': 'object',
      'properties': {
        'owner_name': {
          'type': 'string',
          'description': 'Shop owner\'s name (cannot be emptied).',
        },
        'business_name': {'type': 'string'},
        'phone': {
          'type': 'string',
          'description': 'Shop phone: digits, spaces, + and -.',
        },
        'email': {'type': 'string'},
        'address': {'type': 'string'},
        'state': {
          'type': 'string',
          'description': 'Indian state or union territory, e.g. Maharashtra.',
        },
        'gstin': {
          'type': 'string',
          'description': '15-character GSTIN, e.g. 27AAPFU0939F1ZV.',
        },
        'upi_id': {
          'type': 'string',
          'description': 'UPI ID like name@bank.',
        },
        'invoice_prefix': {
          'type': 'string',
          'description':
              'Start of new invoice numbers, e.g. INV- or SC/. Up to 10 '
              'letters, digits, /, _ or -.',
        },
        'clear_fields': {
          'type': 'array',
          'description': 'Fields to empty.',
          'items': {
            'type': 'string',
            'enum': [for (final f in _clearable) f.key],
          },
        },
      },
    },
  );

  static AiToolError _tooLong(String key, int max) =>
      AiToolError('$key can be at most $max characters.');

  /// The validated new value of [f] from [args], or null when not given.
  String? _value(_Field f, Map<String, Object?> args) {
    final v = args.optString(f.key);
    if (v == null) return null;
    switch (f) {
      case _Field.ownerName:
      case _Field.businessName:
        if (v.length > _maxName) throw _tooLong(f.key, _maxName);
        return v;
      case _Field.phone:
        if (v.length > _maxPhone) throw _tooLong(f.key, _maxPhone);
        if (!_phoneChars.hasMatch(v) || !v.contains(RegExp(r'[0-9]'))) {
          throw AiToolError(
            'Ask the user for the shop phone number again: "$v" may only '
            'have digits, spaces, + and -.',
          );
        }
        return v;
      case _Field.email:
        if (v.length > _maxEmail) throw _tooLong(f.key, _maxEmail);
        if (!isValidEmail(v)) {
          throw AiToolError(
            'Ask the user to check the email: "$v" is not an email address '
            'like name@example.com.',
          );
        }
        return v;
      case _Field.address:
        if (v.length > _maxAddress) throw _tooLong(f.key, _maxAddress);
        return v;
      case _Field.state:
        final code = RegExp(r'^\d{1,2}$').hasMatch(v);
        final state = code ? stateByCode(v) : stateByName(v);
        if (state == null || state.legacy) {
          throw AiToolError(
            'Ask the user which state the shop is in: "$v" is not an '
            'Indian state or union territory name (like Maharashtra).',
          );
        }
        return state.name;
      case _Field.gstin:
        final g = v.replaceAll(RegExp(r'\s'), '').toUpperCase();
        if (!isValidGstin(g)) {
          throw AiToolError(
            'Ask the user to check the GSTIN: "$v" is not a valid '
            '15-character GSTIN (like 27AAPFU0939F1ZV).',
          );
        }
        return g;
      case _Field.upiId:
        if (v.length > _maxUpi) throw _tooLong(f.key, _maxUpi);
        if (!isValidUpiId(v)) {
          throw AiToolError(
            'Ask the user to check the UPI ID: "$v" is not a UPI ID like '
            'name@bank.',
          );
        }
        return v;
      case _Field.invoicePrefix:
        if (v.length > _maxPrefix) throw _tooLong(f.key, _maxPrefix);
        if (!_prefixChars.hasMatch(v)) {
          throw AiToolError(
            'Ask the user for another invoice prefix: "$v" may only have '
            'letters, digits, /, _ and -.',
          );
        }
        return v;
    }
  }

  Set<_Field> _clears(Map<String, Object?> args) {
    final raw = args['clear_fields'];
    if (raw == null) return const {};
    final list = raw is List ? raw : (raw is String ? [raw] : null);
    if (list == null) {
      throw const AiToolError('clear_fields must be a list of field names.');
    }
    final out = <_Field>{};
    for (final e in list) {
      final key = e.toString().trim().toLowerCase();
      if (key.isEmpty) continue;
      if (key == _Field.ownerName.key) {
        throw const AiToolError(
          'The owner name cannot be emptied; the Settings page needs it. '
          'Ask the user for the new owner name instead.',
        );
      }
      if (key == _Field.invoicePrefix.key) {
        throw const AiToolError(
          'The invoice prefix cannot be emptied. Ask the user which prefix '
          'to use (the default is INV-).',
        );
      }
      final f = _clearable.where((f) => f.key == key).firstOrNull;
      if (f == null) {
        throw AiToolError(
          'clear_fields can only have ${_clearable.map((f) => f.key).join(', ')}.',
        );
      }
      out.add(f);
    }
    return out;
  }

  Future<_Plan> _plan(Map<String, Object?> args) async {
    final repo = ctx.need(ctx.shopProfile, 'The shop profile');
    if (args['next_invoice_number'] != null) {
      throw const AiToolError(
        'The next invoice number cannot be changed; it goes up by one with '
        'each new sale.',
      );
    }
    final values = <_Field, String>{
      for (final f in _Field.values) f: ?_value(f, args),
    };
    final clears = _clears(args);
    for (final f in clears) {
      if (values.containsKey(f)) {
        throw AiToolError(
          '${f.key} is both given and in clear_fields. Ask the user which '
          'they want.',
        );
      }
    }
    if (values.isEmpty && clears.isEmpty) {
      throw const AiToolError(
        'Ask the user what to change in the shop profile and the new value.',
      );
    }

    // A valid GSTIN fills in its state, as on the Shop profile page.
    String? stateFromGstin;
    final gstin = values[_Field.gstin];
    if (gstin != null) {
      final gstState = stateByCode(stateCodeFromGstin(gstin));
      if (gstState != null && !gstState.legacy) {
        final given = values[_Field.state];
        if (clears.contains(_Field.state) ||
            (given != null && given != gstState.name)) {
          throw AiToolError(
            'Ask the user which state is right: GSTIN $gstin is registered '
            'in ${gstState.name}, but the state was given as '
            '${given ?? 'empty'}.',
          );
        }
        values[_Field.state] = gstState.name;
        if (given == null) stateFromGstin = gstState.name;
      }
    }

    final before = await repo.get();
    String? next(_Field f, String? current) => clears.contains(f)
        ? null
        : (values.containsKey(f) ? values[f] : current);
    final after = before.copyWith(
      shopOwnerName: next(_Field.ownerName, before.shopOwnerName),
      businessName: next(_Field.businessName, before.businessName),
      phone: next(_Field.phone, before.phone),
      email: next(_Field.email, before.email),
      address: next(_Field.address, before.address),
      state: next(_Field.state, before.state),
      gstin: next(_Field.gstin, before.gstin),
      upiId: next(_Field.upiId, before.upiId),
      invoicePrefix: values[_Field.invoicePrefix],
    );
    final changed = [
      for (final f in _Field.values)
        if (_blank(f.of(before)) != _blank(f.of(after))) f,
    ];
    if (changed.isEmpty) {
      throw const AiToolError(
        'Nothing to change: the shop profile already has these details.',
      );
    }
    return _Plan(
      before,
      after,
      changed,
      changed.contains(_Field.state) ? stateFromGstin : null,
    );
  }

  @override
  Future<AiPreview> preview(Map<String, Object?> args) async {
    final plan = await _plan(args);
    String shown(String? v) => _blank(v) ?? _l.notSet;
    final rows = <(String, String)>[
      for (final f in plan.changed)
        (f.label(_l), _l.change(shown(f.of(plan.before)), shown(f.of(plan.after)))),
      if (plan.changed.contains(_Field.invoicePrefix))
        (
          _l.nextInvoiceNumber,
          _l.change(
            formatInvoiceNumber(
              plan.before.invoicePrefix,
              plan.before.nextInvoiceNumber,
            ),
            formatInvoiceNumber(
              plan.after.invoicePrefix,
              plan.before.nextInvoiceNumber,
            ),
          ),
        ),
    ];
    return AiPreview(
      title: _l.updateProfile,
      rows: rows,
      warning: plan.stateFromGstin == null
          ? null
          : _l.stateFromGstin(plan.stateFromGstin!),
    );
  }

  @override
  Future<Object?> run(Map<String, Object?> args) async {
    final repo = ctx.need(ctx.shopProfile, 'The shop profile');
    // Planned on a fresh read so an invoice number taken meanwhile is kept.
    final plan = await _plan(args);
    await repo.save(plan.after);
    return {
      'updated': [for (final f in plan.changed) f.key],
      'profile': _profileJson(await repo.get()),
    };
  }
}
