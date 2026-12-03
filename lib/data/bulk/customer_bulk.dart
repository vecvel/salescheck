import '../../core/utils/phone_utils.dart';
import '../../domain/entities/customer.dart';
import '../../domain/repositories/customer_repository.dart';
import '../ai/export/export_table.dart';
import 'bulk_common.dart';

/// Customers as a sheet, for the template, the export and the import.
///
/// On import a row updates the customer with the same phone number; other
/// rows become new customers. Empty cells leave an existing customer's
/// details as they are. The Due column is exported for reading only.
class CustomerBulk {
  final CustomerRepository customers;
  final DateTime Function() now;

  CustomerBulk(this.customers, {DateTime Function()? now}) : now = now ?? DateTime.now;

  static const name = BulkColumn('Name', ExportColumnKind.text, ['Customer', 'Customer name']);
  static const phone = BulkColumn('Phone', ExportColumnKind.code, ['Mobile', 'Phone number', 'Mobile number', 'Contact']);
  static const countryCode = BulkColumn('Country code', ExportColumnKind.code, ['Code']);
  static const business = BulkColumn('Business name', ExportColumnKind.text, ['Business', 'Company', 'Shop']);
  static const gstin = BulkColumn('GSTIN', ExportColumnKind.code, ['GST number', 'GST no']);
  static const email = BulkColumn('Email', ExportColumnKind.text, ['E-mail']);
  static const address = BulkColumn('Address', ExportColumnKind.text, ['Address line 1', 'Street']);
  static const city = BulkColumn('City', ExportColumnKind.text, ['Town']);
  static const state = BulkColumn('State');
  static const pincode = BulkColumn('Pincode', ExportColumnKind.code, ['PIN', 'PIN code', 'Postal code', 'Zip']);
  static const opening = BulkColumn('Opening due', ExportColumnKind.money, ['Opening balance', 'Old due', 'Previous due']);
  static const notes = BulkColumn('Notes', ExportColumnKind.text, ['Note', 'Remarks']);
  static const due = BulkColumn('Due', ExportColumnKind.money);

  static const columns = [name, phone, countryCode, business, gstin, email, address, city, state, pincode, opening, notes];

  ExportTable template() => ExportTable(
    columns: [for (final c in columns) c.export],
    rows: const [
      ['Ritu Sharma', '9876543210', '+91', null, null, null, 'MG Road', 'Guwahati', 'Assam', '781001', 600, null],
      ['Das Traders', '9123456780', '+91', 'Das Traders', '18AABCD1234E1Z5', 'das@example.com', null, 'Barpeta', 'Assam', '781301', 0, 'Wholesale'],
    ],
  );

  Future<ExportTable> export() async {
    final list = await customers.getCustomers();
    return ExportTable(
      columns: [for (final c in [...columns, due]) c.export],
      rows: [
        for (final s in list)
          [
            s.customer.name,
            s.customer.phone,
            s.customer.countryCode,
            s.customer.businessName,
            s.customer.gstin,
            s.customer.email,
            s.customer.billingAddress1,
            s.customer.billingCity,
            s.customer.billingState,
            s.customer.billingPincode,
            s.customer.openingBalance,
            s.customer.notes,
            s.totalDue,
          ],
      ],
    );
  }

  Future<BulkPlan> plan(String csv) async {
    final sheet = BulkSheet.read(csv, columns, required: name);
    if (sheet == null) {
      return BulkPlan(toAdd: 0, toUpdate: 0, issues: const [BulkRowIssue(1, BulkIssue.noHeader)]);
    }
    final issues = <BulkRowIssue>[];
    final steps = <Future<void> Function()>[];
    final lines = <int>[];
    final seen = <String>{};
    var adds = 0, updates = 0;

    for (var i = 0; i < sheet.length; i++) {
      final line = sheet.lineOf(i);
      final customerName = sheet.text(i, name);
      if (customerName == null) {
        issues.add(BulkRowIssue(line, BulkIssue.missingName));
        continue;
      }
      final cc = normalizeCountryCode(sheet.text(i, countryCode));
      final number = normalizePhone(sheet.cell(i, phone), countryCode: cc);
      if (number.isEmpty) {
        issues.add(BulkRowIssue(line, BulkIssue.missingPhone));
        continue;
      }
      if (!seen.add('$cc $number')) {
        issues.add(BulkRowIssue(line, BulkIssue.duplicateInSheet));
        continue;
      }
      double? openingDue;
      try {
        openingDue = parseBulkNumber(sheet.cell(i, opening));
      } on FormatException {
        issues.add(BulkRowIssue(line, BulkIssue.badNumber, opening.header));
        continue;
      }
      final businessName = sheet.text(i, business);
      final at = now();
      final existing = await customers.findByPhone(cc, number);
      if (existing == null) {
        final customer = Customer(
          name: customerName,
          phone: number,
          countryCode: cc,
          type: businessName == null ? CustomerType.individual : CustomerType.business,
          businessName: businessName,
          gstin: sheet.text(i, gstin),
          email: sheet.text(i, email),
          billingAddress1: sheet.text(i, address),
          billingCity: sheet.text(i, city),
          billingState: sheet.text(i, state),
          billingPincode: sheet.text(i, pincode),
          openingBalance: openingDue ?? 0,
          notes: sheet.text(i, notes),
          createdAt: at,
          updatedAt: at,
        );
        adds++;
        steps.add(() => customers.addCustomer(customer));
      } else {
        final updated = existing.copyWith(
          name: customerName,
          type: businessName == null ? null : CustomerType.business,
          businessName: businessName ?? existing.businessName,
          gstin: sheet.text(i, gstin) ?? existing.gstin,
          email: sheet.text(i, email) ?? existing.email,
          billingAddress1: sheet.text(i, address) ?? existing.billingAddress1,
          billingCity: sheet.text(i, city) ?? existing.billingCity,
          billingState: sheet.text(i, state) ?? existing.billingState,
          billingPincode: sheet.text(i, pincode) ?? existing.billingPincode,
          openingBalance: openingDue,
          notes: sheet.text(i, notes) ?? existing.notes,
          isArchived: false,
          updatedAt: at,
        );
        updates++;
        steps.add(() => customers.updateCustomer(updated));
      }
      lines.add(line);
    }
    return BulkPlan(toAdd: adds, toUpdate: updates, issues: issues, steps: steps, stepLines: lines);
  }
}
