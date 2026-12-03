import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vecvel_daily_sales/core/di/injection.dart';
import 'package:vecvel_daily_sales/core/network/preference_service.dart';
import 'package:vecvel_daily_sales/core/utils/gst.dart';
import 'package:vecvel_daily_sales/core/utils/phone_utils.dart';
import 'package:vecvel_daily_sales/domain/entities/customer.dart';
import 'package:vecvel_daily_sales/domain/repositories/customer_repository.dart';
import 'package:vecvel_daily_sales/presentation/customers/customer_form.dart';

/// Knows one customer (Anita, 9876543210); records what is added.
class _FakeCustomers implements CustomerRepository {
  final Customer anita = Customer(
    id: 1,
    name: 'Anita',
    phone: '9876543210',
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
  );
  final List<Customer> added = [];

  @override
  Future<Customer?> findByPhone(String countryCode, String phone) async =>
      normalizePhone(phone, countryCode: countryCode) == anita.phone
      ? anita
      : null;

  @override
  Future<int> addCustomer(Customer customer) async {
    if (customer.phone == anita.phone) throw DuplicatePhoneException(anita);
    added.add(customer);
    return 100 + added.length;
  }

  @override
  Future<CustomerSummary?> getCustomer(int id) async {
    if (id == anita.id) return CustomerSummary(customer: anita);
    final i = id - 101;
    if (i < 0 || i >= added.length) return null;
    return CustomerSummary(customer: added[i].copyWith(id: id));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _FakeCustomers repo;
  CustomerFormResult? result;
  var closed = false;

  setUp(() async {
    await sl.reset();
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    sl.registerLazySingleton(() => PreferenceService(prefs));
    repo = _FakeCustomers();
    result = null;
    closed = false;
  });

  Future<void> pumpForm(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1179, 4000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.exceptionAsString().contains('overflowed')) return;
      previous?.call(details);
    };
    addTearDown(() => FlutterError.onError = previous);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: GestureDetector(
                key: const Key('open-form'),
                onTap: () async {
                  result = await openCustomerForm(context, repository: repo);
                  closed = true;
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('open-form')));
    await tester.pumpAndSettle();
  }

  Future<void> tapSave(WidgetTester tester) async {
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
  }

  testWidgets('Save with nothing typed shows the required errors', (
    tester,
  ) async {
    await pumpForm(tester);
    await tapSave(tester);
    expect(find.text('Enter a name.'), findsOneWidget);
    expect(find.text('Enter a phone number.'), findsOneWidget);
    expect(closed, isFalse);
    expect(repo.added, isEmpty);
  });

  testWidgets('a taken phone offers to open the existing customer', (
    tester,
  ) async {
    await pumpForm(tester);
    await tester.enterText(find.byKey(const Key('customer-name-field')), 'Anu');
    await tester.enterText(
      find.byKey(const Key('customer-phone-field')),
      '98765 43210',
    );
    await tester.pumpAndSettle();

    expect(find.text('Anita already has this number.'), findsOneWidget);
    await tapSave(tester);
    expect(closed, isFalse);
    expect(repo.added, isEmpty);

    await tester.tap(find.byKey(const Key('customer-open-existing')));
    await tester.pumpAndSettle();
    expect(closed, isTrue);
    expect(result?.outcome, CustomerFormOutcome.openExisting);
    expect(result?.customer.id, 1);
  });

  testWidgets('a business GSTIN fills PAN and state, then saves', (
    tester,
  ) async {
    final gstin = '27AAPFU0939F1Z${gstinCheckChar('27AAPFU0939F1Z')}';
    await pumpForm(tester);
    await tester.tap(find.byKey(const Key('customer-type-1')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('customer-business-name-field')),
      'Ravi Traders',
    );
    await tester.enterText(
      find.byKey(const Key('customer-name-field')),
      'Ravi',
    );
    await tester.enterText(
      find.byKey(const Key('customer-phone-field')),
      '9123456789',
    );
    await tester.enterText(
      find.byKey(const Key('customer-gstin-field')),
      gstin.toLowerCase(),
    );
    await tester.pumpAndSettle();

    expect(find.text('AAPFU0939F'), findsOneWidget);
    expect(find.text('Maharashtra'), findsOneWidget);

    await tapSave(tester);
    expect(closed, isTrue);
    expect(result?.outcome, CustomerFormOutcome.saved);
    expect(repo.added, hasLength(1));
    final saved = repo.added.single;
    expect(saved.type, CustomerType.business);
    expect(saved.businessName, 'Ravi Traders');
    expect(saved.gstin, gstin);
    expect(saved.pan, 'AAPFU0939F');
    expect(saved.billingState, 'Maharashtra');
    expect(saved.phone, '9123456789');
  });

  testWidgets('an invalid email blocks saving', (tester) async {
    await pumpForm(tester);
    await tester.enterText(
      find.byKey(const Key('customer-name-field')),
      'Mona',
    );
    await tester.enterText(
      find.byKey(const Key('customer-phone-field')),
      '9000000001',
    );
    await tester.enterText(
      find.byKey(const Key('customer-email-field')),
      'mona@',
    );
    await tapSave(tester);
    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(closed, isFalse);
  });
}
