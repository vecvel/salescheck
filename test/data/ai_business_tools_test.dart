import 'package:flutter_test/flutter_test.dart';
import 'package:salescheck_ai/salescheck_ai.dart';
import 'package:vecvel_daily_sales/data/ai/tools/business_tools.dart';
import 'package:vecvel_daily_sales/data/ai/tools/common.dart';
import 'package:vecvel_daily_sales/data/ai/tools/shop_tool_labels.dart';
import 'package:vecvel_daily_sales/data/datasources/local/app_database.dart';
import 'package:vecvel_daily_sales/data/repositories/customer_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/payment_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/product_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/sales_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/settings_repository_impl.dart';
import 'package:vecvel_daily_sales/data/repositories/shop_profile_repository_impl.dart';
import 'package:vecvel_daily_sales/domain/entities/shop_profile.dart';
import 'package:vecvel_daily_sales/domain/entities/stock_settings.dart';

import 'test_helpers.dart';

const _allowedSchemaKeys = {
  'type',
  'properties',
  'required',
  'description',
  'enum',
  'items',
};

void _checkSchema(Object? node, String path) {
  if (node is! Map) return;
  for (final key in node.keys) {
    expect(_allowedSchemaKeys, contains(key), reason: '$path.$key');
  }
  final props = node['properties'];
  if (props is Map) {
    props.forEach((k, v) => _checkSchema(v, '$path.$k'));
  }
  _checkSchema(node['items'], '$path[]');
}

/// Valid GSTINs (correct check character).
const String mhGstin = '27AAPFU0939F1ZV'; // Maharashtra
const String kaGstin = '29AAGCB7383J1Z4'; // Karnataka
const String legacyGstin = '25AAPFU0939F1ZZ'; // Daman and Diu (old code)

void main() {
  late AppDatabase db;
  late ShopProfileRepositoryImpl profiles;
  late List<AiTool> tools;

  ShopToolContext context({
    bool withProfile = true,
    ShopToolLabels labels = const ShopToolLabels(),
  }) {
    const settings = StockSettings();
    return ShopToolContext(
      sales: SalesRepositoryImpl(db, stockSettings: () => settings),
      customers: CustomerRepositoryImpl(db),
      products: ProductRepositoryImpl(db),
      payments: PaymentRepositoryImpl(db),
      stockSettings: () => settings,
      formatMoney: (v) => '₹${v.toStringAsFixed(2)}',
      labels: labels,
      now: () => DateTime(2026, 3, 18, 12),
      shopProfile: withProfile ? profiles : null,
    );
  }

  setUp(() {
    db = memoryDb();
    profiles = ShopProfileRepositoryImpl(db);
    tools = businessTools(context());
  });
  tearDown(() => db.close());

  AiTool tool(String name) => tools.firstWhere((t) => t.name == name);

  Future<Map<String, Object?>> run(String name, Map<String, Object?> args) async =>
      (await tool(name).run(args)) as Map<String, Object?>;

  Future<AiPreview> preview(Map<String, Object?> args) =>
      tool('update_business_profile').preview(args);

  Matcher toolError(String part) => throwsA(
        isA<AiToolError>().having((e) => e.message, 'message', contains(part)),
      );

  Future<void> seed() => profiles.save(const ShopProfile(
        shopOwnerName: 'Ramesh',
        businessName: 'Ramesh Textiles',
        phone: '98765 43210',
        email: 'ramesh@example.com',
        address: 'MG Road, Pune',
        state: 'Maharashtra',
        gstin: mhGstin,
        upiId: 'ramesh@okaxis',
        invoicePrefix: 'RT-',
        nextInvoiceNumber: 42,
      ));

  group('specs', () {
    test('names, kinds and schemas', () {
      expect(tools.map((t) => t.name), ['get_business_profile', 'update_business_profile']);
      expect(tool('get_business_profile').kind, AiToolKind.read);
      expect(tool('update_business_profile').kind, AiToolKind.write);
      for (final t in tools) {
        expect(t.spec.description, isNotEmpty);
        expect(t.spec.parameters['type'], 'object');
        _checkSchema(t.spec.parameters, t.name);
      }
      final props =
          tool('update_business_profile').spec.parameters['properties'] as Map;
      expect(props.keys, containsAll([
        'owner_name',
        'business_name',
        'phone',
        'email',
        'address',
        'state',
        'gstin',
        'upi_id',
        'invoice_prefix',
        'clear_fields',
      ]));
      expect(props.containsKey('next_invoice_number'), isFalse);
      expect(tool('update_business_profile').spec.description, contains('ask'));
    });

    test('without a shop profile repository the tools say so', () async {
      final none = businessTools(context(withProfile: false));
      await expectLater(
        none.first.run(const {}),
        toolError('The shop profile is not available'),
      );
      await expectLater(
        none.last.preview(const {'owner_name': 'X'}),
        toolError('The shop profile is not available'),
      );
    });
  });

  group('get_business_profile', () {
    test('defaults when nothing is saved', () async {
      final r = await run('get_business_profile', const {});
      expect(r['invoice_prefix'], 'INV-');
      expect(r['next_invoice_number'], 1);
      expect(r['next_invoice'], 'INV-0001');
      expect(r['not_set'], [
        'owner_name',
        'business_name',
        'phone',
        'email',
        'address',
        'state',
        'gstin',
        'upi_id',
      ]);
      expect(r.containsKey('owner_name'), isFalse);
    });

    test('returns every saved field', () async {
      await seed();
      final r = await run('get_business_profile', const {});
      expect(r, {
        'owner_name': 'Ramesh',
        'business_name': 'Ramesh Textiles',
        'phone': '98765 43210',
        'email': 'ramesh@example.com',
        'address': 'MG Road, Pune',
        'state': 'Maharashtra',
        'gstin': mhGstin,
        'upi_id': 'ramesh@okaxis',
        'state_code': '27',
        'invoice_prefix': 'RT-',
        'next_invoice_number': 42,
        'next_invoice': 'RT-0042',
        'not_set': <String>[],
      });
    });
  });

  group('update_business_profile preview', () {
    test('shows old -> new for each changed field only', () async {
      await seed();
      final p = await preview(const {
        'owner_name': 'Suresh',
        'business_name': 'Ramesh Textiles', // unchanged
        'email': 'suresh@example.com',
      });
      expect(p.title, 'Update shop profile');
      expect(p.rows, [
        ('Owner name', 'Ramesh → Suresh'),
        ('Email', 'ramesh@example.com → suresh@example.com'),
      ]);
      expect(p.warning, isNull);
    });

    test('empty fields show Not set', () async {
      final p = await preview(const {'business_name': 'Asha Stores'});
      expect(p.rows, [('Business name', 'Not set → Asha Stores')]);
      await seed();
      final c = await preview(const {
        'clear_fields': ['email', 'upi_id'],
      });
      expect(c.rows, [
        ('Email', 'ramesh@example.com → Not set'),
        ('UPI ID', 'ramesh@okaxis → Not set'),
      ]);
    });

    test('a new prefix also shows the next invoice number', () async {
      await seed();
      final p = await preview(const {'invoice_prefix': 'SC/'});
      expect(p.rows, [
        ('Invoice prefix', 'RT- → SC/'),
        ('Next invoice number', 'RT-0042 → SC/0042'),
      ]);
    });

    test('a GSTIN fills in its state, with a warning', () async {
      await seed();
      final p = await preview(const {'gstin': '29aagcb7383j1z4'});
      expect(p.rows, [
        ('State', 'Maharashtra → Karnataka'),
        ('GSTIN', '$mhGstin → $kaGstin'),
      ]);
      expect(p.warning, 'State set from the GSTIN: Karnataka');
    });

    test('a GSTIN with the same state gives no warning', () async {
      final p = await preview(const {'gstin': mhGstin, 'state': 'maharashtra'});
      expect(p.rows, [
        ('State', 'Not set → Maharashtra'),
        ('GSTIN', 'Not set → $mhGstin'),
      ]);
      expect(p.warning, isNull);
    });

    test('a GSTIN with an old state code leaves the state alone', () async {
      await seed();
      final p = await preview(const {'gstin': legacyGstin});
      expect(p.rows, [('GSTIN', '$mhGstin → $legacyGstin')]);
      expect(p.warning, isNull);
    });

    test('state by name or GST code is stored by its proper name', () async {
      final byName = await preview(const {'state': '  tamil nadu '});
      expect(byName.rows, [('State', 'Not set → Tamil Nadu')]);
      final byCode = await preview(const {'state': '7'});
      expect(byCode.rows, [('State', 'Not set → Delhi')]);
    });

    test('uses translated labels', () async {
      await seed();
      final hi = businessTools(context(
        labels: ShopToolLabels(
          business: BusinessToolLabels(
            updateProfile: 'दुकान प्रोफ़ाइल बदलें',
            phone: 'फ़ोन',
            notSet: 'खाली',
            change: (a, b) => '$a ⇒ $b',
          ),
        ),
      ));
      final p = await hi.last.preview(const {'clear_fields': ['phone']});
      expect(p.title, 'दुकान प्रोफ़ाइल बदलें');
      expect(p.rows, [('फ़ोन', '98765 43210 ⇒ खाली')]);
    });
  });

  group('update_business_profile asks or refuses', () {
    test('nothing given: ask what to change', () async {
      await expectLater(preview(const {}), toolError('Ask the user what to change'));
      await expectLater(
        preview(const {'owner_name': '  ', 'clear_fields': <String>[]}),
        toolError('Ask the user what to change'),
      );
    });

    test('nothing changes: refused', () async {
      await seed();
      await expectLater(
        preview(const {'owner_name': 'Ramesh', 'invoice_prefix': 'RT-'}),
        toolError('Nothing to change'),
      );
      await expectLater(
        preview(const {'gstin': mhGstin}),
        toolError('Nothing to change'),
      );
      // Clearing an already empty field changes nothing either.
      await profiles.save((await profiles.get()).copyWith(address: null));
      await expectLater(
        preview(const {
          'clear_fields': ['address'],
        }),
        toolError('Nothing to change'),
      );
    });

    test('next invoice number cannot be changed', () async {
      await expectLater(
        preview(const {'next_invoice_number': 100}),
        toolError('next invoice number cannot be changed'),
      );
    });

    test('invalid GSTIN', () async {
      for (final bad in ['27AAPFU0939F1ZA', '27AAPFU0939F', 'hello', '99AAPFU0939F1ZV']) {
        await expectLater(
          preview({'gstin': bad}),
          toolError('Ask the user to check the GSTIN'),
          reason: bad,
        );
      }
    });

    test('GSTIN and state that disagree: ask which is right', () async {
      await expectLater(
        preview(const {'gstin': mhGstin, 'state': 'Karnataka'}),
        toolError('Ask the user which state is right'),
      );
      await expectLater(
        preview(const {
          'gstin': mhGstin,
          'clear_fields': ['state'],
        }),
        toolError('Ask the user which state is right'),
      );
    });

    test('unknown or old state', () async {
      for (final bad in ['Atlantis', '99', 'Daman and Diu', '25']) {
        await expectLater(
          preview({'state': bad}),
          toolError('Ask the user which state'),
          reason: bad,
        );
      }
    });

    test('invalid email', () async {
      await expectLater(
        preview(const {'email': 'ramesh@'}),
        toolError('Ask the user to check the email'),
      );
    });

    test('invalid UPI ID', () async {
      for (final bad in ['ramesh', '@ybl', 'a b@ybl']) {
        await expectLater(
          preview({'upi_id': bad}),
          toolError('Ask the user to check the UPI ID'),
          reason: bad,
        );
      }
    });

    test('invalid phone', () async {
      for (final bad in ['98765abc10', '---', '(022) 1234']) {
        await expectLater(
          preview({'phone': bad}),
          toolError('Ask the user for the shop phone number'),
          reason: bad,
        );
      }
      await expectLater(
        preview({'phone': '9' * 21}),
        toolError('phone can be at most 20 characters'),
      );
    });

    test('invalid invoice prefix', () async {
      await expectLater(
        preview(const {'invoice_prefix': 'INV #'}),
        toolError('Ask the user for another invoice prefix'),
      );
      await expectLater(
        preview(const {'invoice_prefix': 'ABCDEFGHIJK'}),
        toolError('invoice_prefix can be at most 10 characters'),
      );
    });

    test('length limits of the Shop profile page', () async {
      await expectLater(
        preview({'owner_name': 'a' * 81}),
        toolError('owner_name can be at most 80'),
      );
      await expectLater(
        preview({'business_name': 'a' * 81}),
        toolError('business_name can be at most 80'),
      );
      await expectLater(
        preview({'address': 'a' * 241}),
        toolError('address can be at most 240'),
      );
      await expectLater(
        preview({'email': '${'a' * 120}@example.com'}),
        toolError('email can be at most 120'),
      );
      expect(
        (await preview({'owner_name': 'a' * 80})).rows,
        hasLength(1),
      );
    });

    test('clear_fields rules', () async {
      await seed();
      await expectLater(
        preview(const {
          'clear_fields': ['owner_name'],
        }),
        toolError('owner name cannot be emptied'),
      );
      await expectLater(
        preview(const {
          'clear_fields': ['invoice_prefix'],
        }),
        toolError('invoice prefix cannot be emptied'),
      );
      await expectLater(
        preview(const {
          'clear_fields': ['next_invoice_number'],
        }),
        toolError('clear_fields can only have'),
      );
      await expectLater(
        preview(const {'clear_fields': 5}),
        toolError('clear_fields must be a list'),
      );
      await expectLater(
        preview(const {
          'email': 'x@example.com',
          'clear_fields': ['email'],
        }),
        toolError('Ask the user which they want'),
      );
    });

    test('a failed check does not touch the database', () async {
      await seed();
      final before = await profiles.get();
      await expectLater(
        tool('update_business_profile').run(const {'email': 'bad'}),
        throwsA(isA<AiToolError>()),
      );
      expect(await profiles.get(), before);
    });
  });

  group('update_business_profile run', () {
    test('preview alone does not save', () async {
      await seed();
      await preview(const {'owner_name': 'Suresh'});
      expect((await profiles.get()).shopOwnerName, 'Ramesh');
    });

    test('saves only the changed fields and keeps the invoice counter', () async {
      await seed();
      // A sale takes an invoice number between preview and confirm.
      await preview(const {'business_name': 'Suresh Sarees', 'upi_id': 'suresh@ybl'});
      expect(await db.takeNextInvoiceNumber(), 'RT-0042');
      final r = await run('update_business_profile', const {
        'business_name': 'Suresh Sarees',
        'upi_id': 'suresh@ybl',
      });
      expect(r['updated'], ['business_name', 'upi_id']);
      final saved = await profiles.get();
      expect(saved, const ShopProfile(
        shopOwnerName: 'Ramesh',
        businessName: 'Suresh Sarees',
        phone: '98765 43210',
        email: 'ramesh@example.com',
        address: 'MG Road, Pune',
        state: 'Maharashtra',
        gstin: mhGstin,
        upiId: 'suresh@ybl',
        invoicePrefix: 'RT-',
        nextInvoiceNumber: 43,
      ));
      final profile = r['profile'] as Map<String, Object?>;
      expect(profile['business_name'], 'Suresh Sarees');
      expect(profile['next_invoice'], 'RT-0043');
    });

    test('the Settings page sees the same row', () async {
      await SettingsRepositoryImpl(db)
          .saveSettings(shopOwnerName: 'Ramesh', businessName: 'Old name');
      expect((await run('get_business_profile', const {}))['owner_name'], 'Ramesh');
      await run('update_business_profile', const {
        'owner_name': 'Suresh',
        'business_name': 'New name',
      });
      final settings = await SettingsRepositoryImpl(db).getSettings();
      expect(settings!.shopOwnerName, 'Suresh');
      expect(settings.businessName, 'New name');
      expect(await db.select(db.settings).get(), hasLength(1));
    });

    test('GSTIN is stored upper case with its state; clears store null', () async {
      await seed();
      await run('update_business_profile', const {
        'gstin': '29 aagcb 7383 j1z4',
        'clear_fields': ['email', 'address'],
      });
      final saved = await profiles.get();
      expect(saved.gstin, kaGstin);
      expect(saved.state, 'Karnataka');
      expect(saved.email, isNull);
      expect(saved.address, isNull);
      expect(saved.upiId, 'ramesh@okaxis');
    });

    test('a new prefix is used by the next sale; the counter is unchanged', () async {
      await seed();
      await run('update_business_profile', const {'invoice_prefix': 'SC/'});
      final saved = await profiles.get();
      expect(saved.invoicePrefix, 'SC/');
      expect(saved.nextInvoiceNumber, 42);
      expect(await db.takeNextInvoiceNumber(), 'SC/0042');
    });

    test('run refuses when nothing changes any more', () async {
      await seed();
      await expectLater(
        tool('update_business_profile').run(const {'phone': '98765 43210'}),
        toolError('Nothing to change'),
      );
    });

    test('works on a fresh database with no settings row', () async {
      final r = await run('update_business_profile', const {
        'owner_name': 'Asha',
        'phone': '+91 98765-43210',
      });
      expect(r['updated'], ['owner_name', 'phone']);
      final saved = await profiles.get();
      expect(saved.shopOwnerName, 'Asha');
      expect(saved.phone, '+91 98765-43210');
      expect(saved.invoicePrefix, 'INV-');
      expect(saved.nextInvoiceNumber, 1);
    });
  });
}
