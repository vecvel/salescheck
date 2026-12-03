import 'package:flutter_test/flutter_test.dart';
import 'package:vecvel_daily_sales/core/utils/gst.dart';
import 'package:vecvel_daily_sales/data/datasources/local/app_database.dart';
import 'package:vecvel_daily_sales/data/repositories/customer_repository_impl.dart';
import 'package:vecvel_daily_sales/domain/entities/customer.dart';
import 'package:vecvel_daily_sales/presentation/customers/customer_draft.dart';

import '../data/test_helpers.dart';

/// A valid GSTIN for Maharashtra (27) with PAN AAPFU0939F.
final String validGstin = '27AAPFU0939F1Z${gstinCheckChar('27AAPFU0939F1Z')}';

CustomerSummary summaryOf(Customer c) => CustomerSummary(customer: c);

Customer person(
  int id,
  String name,
  String phone, {
  CustomerType type = CustomerType.individual,
  String? businessName,
  String? gstin,
}) => Customer(
  id: id,
  name: name,
  phone: phone,
  type: type,
  businessName: businessName,
  gstin: gstin,
  createdAt: t0,
  updatedAt: t0,
);

void main() {
  group('field checks', () {
    test('email', () {
      expect(isValidEmail('anita@shop.in'), isTrue);
      expect(isValidEmail(' a.b+c@x.co '), isTrue);
      expect(isValidEmail('anita@shop'), isFalse);
      expect(isValidEmail('anita shop@x.in'), isFalse);
      expect(isValidEmail('@x.in'), isFalse);
    });

    test('PIN code is six digits not starting with 0', () {
      expect(isValidPinCode('560038'), isTrue);
      expect(isValidPinCode('060038'), isFalse);
      expect(isValidPinCode('56003'), isFalse);
      expect(isValidPinCode('5600381'), isFalse);
      expect(isValidPinCode('56OO38'), isFalse);
    });

    test('Indian phones normalise to ten digits', () {
      expect(isValidCustomerPhone('98765 43210'), isTrue);
      expect(isValidCustomerPhone('+91 98765-43210'), isTrue);
      expect(isValidCustomerPhone('09876543210'), isTrue);
      expect(isValidCustomerPhone('98765'), isFalse);
      expect(isValidCustomerPhone('987654321012'), isFalse);
      expect(isValidCustomerPhone('7911123456', countryCode: '+44'), isTrue);
      expect(isValidCustomerPhone('12', countryCode: '+44'), isFalse);
    });

    test('rupees: blank is 0, junk or negative is rejected', () {
      expect(parseRupees(''), 0);
      expect(parseRupees(' 1,250.50 '), 1250.5);
      expect(parseRupees('abc'), isNull);
      expect(parseRupees('-5'), isNull);
    });

    test('a valid GSTIN gives PAN and state', () {
      final fill = gstinAutofill(validGstin.toLowerCase());
      expect(fill, isNotNull);
      expect(fill!.pan, 'AAPFU0939F');
      expect(fill.state?.name, 'Maharashtra');
      final wrongCheck =
          validGstin.substring(0, 14) + (validGstin[14] == 'A' ? 'B' : 'A');
      expect(gstinAutofill(wrongCheck), isNull);
      expect(gstinAutofill('27AAPFU0939F'), isNull);
    });
  });

  group('CustomerDraft.validate', () {
    test('name and phone are required', () {
      final errors = const CustomerDraft().validate();
      expect(errors[CustomerField.name], CustomerFieldError.required);
      expect(errors[CustomerField.phone], CustomerFieldError.required);
      expect(errors.length, 2);
    });

    test('a minimal individual is valid', () {
      const draft = CustomerDraft(name: 'Anita', phone: '9876543210');
      expect(draft.validate(), isEmpty);
    });

    test('bad optional fields are flagged', () {
      const draft = CustomerDraft(
        name: 'Anita',
        phone: '98765',
        pan: 'ABC',
        email: 'nope',
        billingPincode: '12',
        openingBalance: 'x',
      );
      final errors = draft.validate();
      expect(errors[CustomerField.phone], CustomerFieldError.invalid);
      expect(errors[CustomerField.pan], CustomerFieldError.invalid);
      expect(errors[CustomerField.email], CustomerFieldError.invalid);
      expect(errors[CustomerField.billingPincode], CustomerFieldError.invalid);
      expect(errors[CustomerField.openingBalance], CustomerFieldError.invalid);
    });

    test('GSTIN is checked only for a business', () {
      const individual = CustomerDraft(
        name: 'A',
        phone: '9876543210',
        gstin: 'BAD',
      );
      expect(individual.validate(), isEmpty);
      final business = CustomerDraft(
        type: CustomerType.business,
        name: 'A',
        phone: '9876543210',
        gstin: 'BAD',
      );
      expect(
        business.validate()[CustomerField.gstin],
        CustomerFieldError.invalid,
      );
      final good = CustomerDraft(
        type: CustomerType.business,
        name: 'A',
        phone: '9876543210',
        gstin: validGstin.toLowerCase(),
      );
      expect(good.validate(), isEmpty);
    });

    test('shipping PIN is checked only when shipping differs', () {
      const same = CustomerDraft(
        name: 'A',
        phone: '9876543210',
        shippingPincode: '1',
      );
      expect(same.validate(), isEmpty);
      const separate = CustomerDraft(
        name: 'A',
        phone: '9876543210',
        shippingSameAsBilling: false,
        shippingPincode: '1',
      );
      expect(
        separate.validate()[CustomerField.shippingPincode],
        CustomerFieldError.invalid,
      );
    });
  });

  group('CustomerDraft.toCustomer', () {
    test('trims, normalises and stores blanks as null', () {
      final c = const CustomerDraft(
        name: '  Anita  ',
        countryCode: '91',
        phone: '+91 98765-43210',
        pan: 'aapfu0939f',
        email: '  ',
        billingCity: ' Pune ',
        billingState: 'Maharashtra',
        openingBalance: '250',
        notes: '',
      ).toCustomer(now: t0);
      expect(c.name, 'Anita');
      expect(c.countryCode, '+91');
      expect(c.phone, '9876543210');
      expect(c.pan, 'AAPFU0939F');
      expect(c.email, isNull);
      expect(c.billingCity, 'Pune');
      expect(c.billingState, 'Maharashtra');
      expect(c.openingBalance, 250);
      expect(c.notes, isNull);
      expect(c.createdAt, t0);
    });

    test('an individual drops business name and GSTIN', () {
      final c = CustomerDraft(
        name: 'Anita',
        phone: '9876543210',
        businessName: 'Anita Stores',
        gstin: validGstin,
      ).toCustomer(now: t0);
      expect(c.businessName, isNull);
      expect(c.gstin, isNull);
      expect(c.displayName, 'Anita');
    });

    test('a business keeps them, upper-cased', () {
      final c = CustomerDraft(
        type: CustomerType.business,
        name: 'Ravi',
        phone: '9876543210',
        businessName: 'Ravi Traders',
        gstin: validGstin.toLowerCase(),
      ).toCustomer(now: t0);
      expect(c.gstin, validGstin);
      expect(c.displayName, 'Ravi Traders');
    });

    test('shipping fields are cleared while same as billing', () {
      const base = CustomerDraft(
        name: 'A',
        phone: '9876543210',
        shippingAddress1: 'Godown 4',
        shippingState: 'Assam',
      );
      final same = base.toCustomer(now: t0);
      expect(same.shippingSameAsBilling, isTrue);
      expect(same.shippingAddress1, isNull);
      expect(same.shippingState, isNull);
      final separate = const CustomerDraft(
        name: 'A',
        phone: '9876543210',
        shippingSameAsBilling: false,
        shippingAddress1: 'Godown 4',
        shippingState: 'Assam',
      ).toCustomer(now: t0);
      expect(separate.shippingAddress1, 'Godown 4');
      expect(separate.shippingState, 'Assam');
    });

    test('editing keeps id, createdAt and the archive flag', () {
      final base = person(
        7,
        'Old',
        '9876543210',
      ).copyWith(createdAt: DateTime(2020), isArchived: true);
      final c = const CustomerDraft(
        name: 'New',
        phone: '9876543210',
      ).toCustomer(base: base, now: t0);
      expect(c.id, 7);
      expect(c.createdAt, DateTime(2020));
      expect(c.isArchived, isTrue);
      expect(c.name, 'New');
    });
  });

  group('filterCustomers', () {
    final list = [
      summaryOf(person(1, 'Anita Das', '9876543210')),
      summaryOf(
        person(
          2,
          'Ravi',
          '9123456789',
          type: CustomerType.business,
          businessName: 'Ravi Traders',
          gstin: validGstin,
        ),
      ),
      summaryOf(person(3, 'Mona', '9000000001')),
    ];
    List<int> ids(String q) =>
        filterCustomers(list, q).map((s) => s.id).toList();

    test('blank query keeps everyone', () => expect(ids('  '), [1, 2, 3]));
    test('name, any case', () => expect(ids('anita'), [1]));
    test('business name', () => expect(ids('traders'), [2]));
    test(
      'GSTIN',
      () => expect(ids(validGstin.substring(0, 8).toLowerCase()), [2]),
    );
    test('phone digits with spacing', () => expect(ids('98765 432'), [1]));
    test('phone with country code', () => expect(ids('+91 9123'), [2]));
    test('no match', () => expect(ids('zzz'), isEmpty));
  });

  test('subtitle of a business row shows the person', () {
    expect(
      customerSubtitle(
        person(
          2,
          'Ravi',
          '9123456789',
          type: CustomerType.business,
          businessName: 'Ravi Traders',
        ),
      ),
      'Ravi · 9123456789',
    );
    expect(customerSubtitle(person(1, 'Anita', '9876543210')), '9876543210');
  });

  group('quickAddCustomer', () {
    late AppDatabase db;
    late CustomerRepositoryImpl repo;

    setUp(() {
      db = memoryDb();
      repo = CustomerRepositoryImpl(db);
    });
    tearDown(() => db.close());

    test('adds a new customer with a normalised phone', () async {
      final r = await quickAddCustomer(
        repo,
        name: ' Anita ',
        phone: '+91 98765-43210',
        countryCode: '91',
      );
      expect(r.existed, isFalse);
      expect(r.customer.id, isNotNull);
      expect(r.customer.name, 'Anita');
      expect(r.customer.phone, '9876543210');
      expect(r.customer.countryCode, '+91');
      expect((await repo.getCustomers()).length, 1);
    });

    test('a taken phone selects the existing customer', () async {
      final first = await quickAddCustomer(
        repo,
        name: 'Anita',
        phone: '9876543210',
      );
      final again = await quickAddCustomer(
        repo,
        name: 'Someone else',
        phone: '09876543210',
      );
      expect(again.existed, isTrue);
      expect(again.customer.id, first.customer.id);
      expect(again.customer.name, 'Anita');
      expect((await repo.getCustomers()).length, 1);
    });

    test('an archived match is restored and selected', () async {
      final first = await quickAddCustomer(
        repo,
        name: 'Anita',
        phone: '9876543210',
      );
      final id = first.customer.id!;
      await repo.updateCustomer(first.customer.copyWith(isArchived: true));
      expect(await repo.getCustomers(), isEmpty);

      final again = await quickAddCustomer(
        repo,
        name: 'Anita',
        phone: '9876543210',
      );
      expect(again.existed, isTrue);
      expect(again.customer.id, id);
      expect(again.customer.isArchived, isFalse);
      expect((await repo.getCustomers()).map((s) => s.id), [id]);
    });

    test('an empty name is rejected', () async {
      expect(
        () => quickAddCustomer(repo, name: '  ', phone: '9876543210'),
        throwsArgumentError,
      );
    });
  });
}
