// Mapping and ledger helpers shared by the sales, customer and payment
// repositories. Not part of the domain API.
import 'dart:convert';

import 'package:drift/drift.dart';

import '../../core/utils/phone_utils.dart';
import '../../domain/entities/customer.dart';
import '../../domain/entities/sale_entity.dart';
import '../datasources/local/app_database.dart';

/// Amounts closer than this are equal (rupees).
const double moneyEpsilon = 0.005;

/// Start of [d]'s day in ms.
int dayStartMs(DateTime d) => DateTime(d.year, d.month, d.day).millisecondsSinceEpoch;

/// Last millisecond of [d]'s day.
int dayEndMs(DateTime d) =>
    DateTime(d.year, d.month, d.day + 1).millisecondsSinceEpoch - 1;

String? blankToNull(String? s) {
  final t = s?.trim();
  return t == null || t.isEmpty ? null : t;
}

// ---------------------------------------------------------------- customers

Customer customerFromRow(CustomerRow r) => Customer(
      id: r.id,
      name: r.name,
      phone: r.phone,
      countryCode: r.countryCode,
      type: CustomerType.fromDb(r.type),
      businessName: r.businessName,
      gstin: r.gstin,
      pan: r.pan,
      email: r.email,
      billingAddress1: r.billingAddress1,
      billingAddress2: r.billingAddress2,
      billingCity: r.billingCity,
      billingState: r.billingState,
      billingPincode: r.billingPincode,
      shippingSameAsBilling: r.shippingSameAsBilling == 1,
      shippingAddress1: r.shippingAddress1,
      shippingAddress2: r.shippingAddress2,
      shippingCity: r.shippingCity,
      shippingState: r.shippingState,
      shippingPincode: r.shippingPincode,
      notes: r.notes,
      openingBalance: r.openingBalance,
      isArchived: r.isArchived == 1,
      createdAt: DateTime.fromMillisecondsSinceEpoch(r.createdAt),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(r.updatedAt),
    );

/// Every column except id (phone/countryCode as given: normalise first).
CustomersCompanion customerToCompanion(Customer c) => CustomersCompanion(
      name: Value(c.name.trim()),
      phone: Value(c.phone),
      countryCode: Value(c.countryCode),
      type: Value(c.type.dbValue),
      businessName: Value(blankToNull(c.businessName)),
      gstin: Value(blankToNull(c.gstin)?.toUpperCase()),
      pan: Value(blankToNull(c.pan)?.toUpperCase()),
      email: Value(blankToNull(c.email)),
      billingAddress1: Value(blankToNull(c.billingAddress1)),
      billingAddress2: Value(blankToNull(c.billingAddress2)),
      billingCity: Value(blankToNull(c.billingCity)),
      billingState: Value(blankToNull(c.billingState)),
      billingPincode: Value(blankToNull(c.billingPincode)),
      shippingSameAsBilling: Value(c.shippingSameAsBilling ? 1 : 0),
      shippingAddress1: Value(blankToNull(c.shippingAddress1)),
      shippingAddress2: Value(blankToNull(c.shippingAddress2)),
      shippingCity: Value(blankToNull(c.shippingCity)),
      shippingState: Value(blankToNull(c.shippingState)),
      shippingPincode: Value(blankToNull(c.shippingPincode)),
      notes: Value(blankToNull(c.notes)),
      openingBalance: Value(c.openingBalance),
      isArchived: Value(c.isArchived ? 1 : 0),
      createdAt: Value(c.createdAt.millisecondsSinceEpoch),
      updatedAt: Value(c.updatedAt.millisecondsSinceEpoch),
    );

Future<CustomerRow?> customerRowByPhone(
    AppDatabase db, String countryCode, String phone) {
  return (db.select(db.customers)
        ..where((t) => t.countryCode.equals(countryCode) & t.phone.equals(phone)))
      .getSingleOrNull();
}

/// [sale] linked to its customer (see `SalesRepository.addSale`): an
/// existing customerId wins; otherwise a phone finds or creates the
/// customer. Archived customers that get a new sale are unarchived.
Future<SaleEntity> linkSaleCustomer(AppDatabase db, SaleEntity sale) async {
  final name = blankToNull(sale.customerName);
  final rawPhone = sale.customerPhone?.trim() ?? '';
  final cc = normalizeCountryCode(sale.countryCode);
  final phone = rawPhone.isEmpty ? '' : normalizePhone(rawPhone, countryCode: cc);

  if (sale.customerId != null) {
    final row = await (db.select(db.customers)
          ..where((t) => t.id.equals(sale.customerId!)))
        .getSingleOrNull();
    if (row != null) {
      return sale.copyWith(
        customerName: name ?? customerFromRow(row).displayName,
        customerPhone: phone.isNotEmpty ? phone : row.phone,
        countryCode: phone.isNotEmpty ? cc : row.countryCode,
      );
    }
  }
  if (phone.isEmpty) return sale.copyWith(customerId: null);

  final existing = await customerRowByPhone(db, cc, phone);
  final int id;
  if (existing != null) {
    id = existing.id;
    if (existing.isArchived == 1) {
      await (db.update(db.customers)..where((t) => t.id.equals(id))).write(
          CustomersCompanion(
              isArchived: const Value(0),
              updatedAt: Value(DateTime.now().millisecondsSinceEpoch)));
    }
  } else {
    final now = DateTime.now().millisecondsSinceEpoch;
    id = await db.into(db.customers).insert(CustomersCompanion.insert(
          name: name ?? phone,
          phone: phone,
          countryCode: Value(cc),
          createdAt: now,
          updatedAt: now,
        ));
  }
  return sale.copyWith(
    customerId: id,
    customerName: name,
    customerPhone: phone,
    countryCode: cc,
  );
}

// ---------------------------------------------------------------- sales

SaleItemEntity saleItemFromRow(SaleItemRow r) => SaleItemEntity(
      id: r.id,
      productId: r.productId,
      name: r.name,
      itemType: SaleItemType.fromDb(r.itemType),
      quantity: r.quantity,
      unitCost: r.unitCost,
      unitPrice: r.unitPrice,
      discountPercent: r.discountPercent,
      taxRate: r.taxRate,
      hsnCode: r.hsnCode,
    );

SaleEntity saleFromRow(Sale s, List<SaleItemEntity> items, double amountPaid) {
  List<String>? images;
  if (s.images != null) {
    try {
      images = List<String>.from(jsonDecode(s.images!));
    } catch (_) {}
  }
  return SaleEntity(
    id: s.id,
    productName: s.productName,
    buyingPrice: s.buyingPrice,
    sellingPrice: s.sellingPrice,
    discountedPrice: s.discountedPrice,
    discount: s.discount,
    paymentType: s.paymentType,
    status: s.status,
    customerName: s.customerName,
    customerPhone: s.customerPhone,
    countryCode: s.countryCode,
    notes: s.notes,
    timestamp: DateTime.fromMillisecondsSinceEpoch(s.timestamp),
    isClosed: s.isClosed == 1,
    activities: s.activities,
    images: images,
    items: items,
    customerId: s.customerId,
    invoiceNumber: s.invoiceNumber,
    amountPaid: amountPaid,
  );
}

/// Sale rows → entities with items and amountPaid. [all] = the rows are every
/// sale (one query for all items/payments instead of id chunks).
Future<List<SaleEntity>> loadSaleEntities(AppDatabase db, List<Sale> rows,
    {bool all = false}) async {
  final ids = rows.map((s) => s.id).toList();
  final items = all ? await db.getAllSaleItems() : await db.getItemsForSales(ids);
  final paid = all ? await db.paidByAllSales() : await db.paidBySale(ids);
  final bySale = <int, List<SaleItemEntity>>{};
  for (final i in items) {
    (bySale[i.saleId] ??= []).add(saleItemFromRow(i));
  }
  return [
    for (final s in rows) saleFromRow(s, bySale[s.id] ?? const [], paid[s.id] ?? 0),
  ];
}

Future<double> paidForSale(AppDatabase db, int saleId) async =>
    (await db.paidBySale([saleId]))[saleId] ?? 0;

/// Flips a pay-later sale to paid once its payments reach its total.
Future<void> settleSaleIfPaid(AppDatabase db, int saleId) async {
  final sale = await (db.select(db.sales)..where((t) => t.id.equals(saleId)))
      .getSingleOrNull();
  if (sale == null || sale.status != SaleStatus.payLater) return;
  final paid = await paidForSale(db, saleId);
  if (paid >= sale.discountedPrice - moneyEpsilon) {
    await (db.update(db.sales)..where((t) => t.id.equals(saleId)))
        .write(const SalesCompanion(status: Value(SaleStatus.paid)));
  }
}

/// Flips a paid sale that has payments back to pay later when they no longer
/// cover its total (after a payment was deleted).
Future<void> reopenSaleIfShort(AppDatabase db, int saleId) async {
  final sale = await (db.select(db.sales)..where((t) => t.id.equals(saleId)))
      .getSingleOrNull();
  if (sale == null || sale.status != SaleStatus.paid) return;
  final paid = await paidForSale(db, saleId);
  if (paid < sale.discountedPrice - moneyEpsilon) {
    await (db.update(db.sales)..where((t) => t.id.equals(saleId)))
        .write(const SalesCompanion(status: Value(SaleStatus.payLater)));
  }
}

// ---------------------------------------------------------------- dues

/// What a customer owes, oldest first.
class CustomerDues {
  /// Opening balance still unpaid.
  final double openingDue;

  /// Pay-later sales with something due: (sale id, amount due), by
  /// timestamp then id.
  final List<(int, double)> sales;

  const CustomerDues(this.openingDue, this.sales);

  double get total => openingDue + sales.fold(0.0, (s, e) => s + e.$2);
}

Future<double> openingPaid(AppDatabase db, int customerId) async {
  final row = await db.customSelect(
    'SELECT COALESCE(SUM(amount), 0) AS paid FROM payments '
    'WHERE customer_id = ? AND sale_id IS NULL',
    variables: [Variable.withInt(customerId)],
    readsFrom: {db.payments},
  ).getSingle();
  return row.read<double>('paid');
}

Future<CustomerDues> customerDues(AppDatabase db, CustomerRow customer) async {
  final openingLeft = customer.openingBalance - await openingPaid(db, customer.id);
  final sales = await (db.select(db.sales)
        ..where((t) =>
            t.customerId.equals(customer.id) & t.status.equals(SaleStatus.payLater))
        ..orderBy([(t) => OrderingTerm.asc(t.timestamp), (t) => OrderingTerm.asc(t.id)]))
      .get();
  final paid = await db.paidBySale(sales.map((s) => s.id).toList());
  final due = <(int, double)>[];
  for (final s in sales) {
    final d = SaleEntity.dueFor(s.status, s.discountedPrice, paid[s.id] ?? 0);
    if (d > 0) due.add((s.id, d));
  }
  return CustomerDues(openingLeft > moneyEpsilon ? openingLeft : 0, due);
}
