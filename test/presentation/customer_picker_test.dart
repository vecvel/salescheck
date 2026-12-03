import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vecvel_daily_sales/core/di/injection.dart';
import 'package:vecvel_daily_sales/core/network/preference_service.dart';
import 'package:vecvel_daily_sales/core/utils/phone_utils.dart';
import 'package:vecvel_daily_sales/domain/entities/customer.dart';
import 'package:vecvel_daily_sales/domain/repositories/customer_repository.dart';
import 'package:vecvel_daily_sales/presentation/customers/customer_picker_sheet.dart';

/// Two customers; adding a taken phone throws like the real repository.
class _FakeCustomers implements CustomerRepository {
  final List<Customer> customers = [
    Customer(
      id: 1,
      name: 'Anita',
      phone: '9876543210',
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    ),
    Customer(
      id: 2,
      name: 'Ravi',
      phone: '9123456789',
      type: CustomerType.business,
      businessName: 'Ravi Traders',
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    ),
  ];
  int adds = 0;

  @override
  Future<List<CustomerSummary>> getCustomers({
    bool includeArchived = false,
  }) async => [for (final c in customers) CustomerSummary(customer: c)];

  @override
  Future<int> addCustomer(Customer customer) async {
    final phone = normalizePhone(customer.phone);
    for (final c in customers) {
      if (c.phone == phone) throw DuplicatePhoneException(c);
    }
    adds++;
    final id = 10 + adds;
    customers.add(
      customer.copyWith(id: id, phone: phone, name: customer.name.trim()),
    );
    return id;
  }

  @override
  Future<CustomerSummary?> getCustomer(int id) async {
    for (final c in customers) {
      if (c.id == id) return CustomerSummary(customer: c);
    }
    return null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _FakeCustomers repo;
  Customer? picked;
  var closed = false;

  setUp(() async {
    await sl.reset();
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    sl.registerLazySingleton(() => PreferenceService(prefs));
    repo = _FakeCustomers();
    picked = null;
    closed = false;
  });

  Future<void> pumpPicker(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1179, 2556);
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
                key: const Key('open-picker'),
                onTap: () async {
                  picked = await showCustomerPicker(context, repository: repo);
                  closed = true;
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('open-picker')));
    await tester.pumpAndSettle();
  }

  testWidgets('search filters by business name and tapping picks', (
    tester,
  ) async {
    await pumpPicker(tester);
    expect(find.text('Anita'), findsOneWidget);
    expect(find.text('Ravi Traders'), findsOneWidget);
    expect(find.text('Ravi · 9123456789'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('customer-picker-search')),
      'traders',
    );
    await tester.pumpAndSettle();
    expect(find.text('Anita'), findsNothing);

    await tester.tap(find.text('Ravi Traders'));
    await tester.pumpAndSettle();
    expect(closed, isTrue);
    expect(picked?.id, 2);
  });

  testWidgets('quick add creates a customer from name and phone', (
    tester,
  ) async {
    await pumpPicker(tester);
    await tester.enterText(
      find.byKey(const Key('customer-picker-search')),
      'Mona',
    );
    await tester.tap(find.byKey(const Key('customer-picker-new')));
    await tester.pumpAndSettle();

    // The search text carried over as the name.
    expect(find.text('Mona'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('quick-customer-phone')),
      '90000 00001',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(closed, isTrue);
    expect(repo.adds, 1);
    expect(picked?.name, 'Mona');
    expect(picked?.phone, '9000000001');
  });

  testWidgets('quick add with a taken phone selects that customer', (
    tester,
  ) async {
    await pumpPicker(tester);
    await tester.enterText(
      find.byKey(const Key('customer-picker-search')),
      '98765 43210',
    );
    await tester.pumpAndSettle();
    expect(find.text('Anita'), findsOneWidget);
    expect(find.text('Ravi Traders'), findsNothing);

    await tester.tap(find.byKey(const Key('customer-picker-new')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('quick-customer-name')), 'Anu');
    await tester.tap(find.text('Save'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    expect(closed, isTrue);
    expect(repo.adds, 0);
    expect(picked?.id, 1);
    expect(picked?.name, 'Anita');
  });

  testWidgets('quick add needs a name and a valid phone', (tester) async {
    await pumpPicker(tester);
    await tester.tap(find.byKey(const Key('customer-picker-new')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('quick-customer-phone')),
      '123',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Enter a name.'), findsOneWidget);
    expect(find.text('Enter a valid phone number.'), findsOneWidget);
    expect(closed, isFalse);
  });
}
