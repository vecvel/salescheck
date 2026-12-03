import 'package:drift/drift.dart';

@TableIndex(name: 'sales_customer_id_idx', columns: {#customerId})
@TableIndex(name: 'sales_invoice_number_idx', columns: {#invoiceNumber})
class Sales extends Table {
  IntColumn get id => integer().autoIncrement()();
  // Sale summary (kept so every screen that reads a sale as one row works):
  // productName = label, buyingPrice = total cost, sellingPrice = subtotal,
  // discount = sale-level discount %, discountedPrice = final total.
  TextColumn get productName => text()();
  RealColumn get buyingPrice => real()();
  RealColumn get sellingPrice => real()();
  RealColumn get discountedPrice => real()();
  RealColumn get discount => real()();
  TextColumn get paymentType => text()(); // cash, online
  TextColumn get status => text()(); // paid, pay later
  TextColumn get customerName => text().nullable()();
  TextColumn get customerPhone => text().nullable()();
  TextColumn get countryCode => text().nullable()();
  TextColumn get notes => text().nullable()();
  IntColumn get timestamp => integer()();
  IntColumn get isClosed => integer().withDefault(const Constant(0))();
  TextColumn get activities => text().nullable()(); // JSON string
  TextColumn get images => text().nullable()(); // JSON string (list of paths)
  // v3: the customer this sale belongs to (customerName/customerPhone/
  // countryCode above stay as the sale-time snapshot) and its invoice number.
  IntColumn get customerId => integer()
      .nullable()
      .references(Customers, #id, onDelete: KeyAction.setNull)();
  TextColumn get invoiceNumber => text().nullable()();
}

/// Shop profile: a single row (id 1).
class Settings extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get shopOwnerName => text().nullable()();
  TextColumn get businessName => text().nullable()();
  // v3
  TextColumn get shopPhone => text().nullable()();
  TextColumn get shopEmail => text().nullable()();
  TextColumn get shopAddress => text().nullable()();
  TextColumn get shopState => text().nullable()();
  TextColumn get shopGstin => text().nullable()();
  TextColumn get upiId => text().nullable()();
  TextColumn get invoicePrefix => text().withDefault(const Constant('INV-'))();
  IntColumn get nextInvoiceNumber => integer().withDefault(const Constant(1))();
}

/// People and businesses the shop sells to. Phone is digits only (national
/// number); (country_code, phone) is unique.
@DataClassName('CustomerRow')
@TableIndex(
    name: 'customers_phone_idx', columns: {#countryCode, #phone}, unique: true)
class Customers extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get phone => text()();
  TextColumn get countryCode => text().withDefault(const Constant('+91'))();
  TextColumn get type =>
      text().withDefault(const Constant('individual'))(); // individual | business
  TextColumn get businessName => text().nullable()();
  TextColumn get gstin => text().nullable()();
  TextColumn get pan => text().nullable()();
  TextColumn get email => text().nullable()();
  TextColumn get billingAddress1 => text().nullable()();
  TextColumn get billingAddress2 => text().nullable()();
  TextColumn get billingCity => text().nullable()();
  TextColumn get billingState => text().nullable()();
  TextColumn get billingPincode => text().nullable()();
  IntColumn get shippingSameAsBilling => integer().withDefault(const Constant(1))();
  TextColumn get shippingAddress1 => text().nullable()();
  TextColumn get shippingAddress2 => text().nullable()();
  TextColumn get shippingCity => text().nullable()();
  TextColumn get shippingState => text().nullable()();
  TextColumn get shippingPincode => text().nullable()();
  TextColumn get notes => text().nullable()();
  RealColumn get openingBalance => real().withDefault(const Constant(0.0))();
  IntColumn get isArchived => integer().withDefault(const Constant(0))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
}

/// Money received from a customer. Linked to a sale (settles that sale) or
/// not (settles the customer's opening balance).
@DataClassName('PaymentRow')
@TableIndex(name: 'payments_sale_id_idx', columns: {#saleId})
@TableIndex(name: 'payments_customer_id_idx', columns: {#customerId})
class Payments extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get customerId => integer()
      .nullable()
      .references(Customers, #id, onDelete: KeyAction.setNull)();
  IntColumn get saleId => integer()
      .nullable()
      .references(Sales, #id, onDelete: KeyAction.cascade)();
  RealColumn get amount => real()();
  TextColumn get method => text()(); // cash | online
  TextColumn get note => text().nullable()();
  IntColumn get timestamp => integer()();
}

/// Stock bought from a supplier.
@DataClassName('PurchaseRow')
class Purchases extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get supplierName => text().nullable()();
  TextColumn get supplierPhone => text().nullable()();
  TextColumn get billNumber => text().nullable()();
  TextColumn get notes => text().nullable()();
  TextColumn get paymentType => text().withDefault(const Constant('cash'))();
  RealColumn get total => real()();
  IntColumn get timestamp => integer()();
}

@DataClassName('PurchaseItemRow')
@TableIndex(name: 'purchase_items_purchase_id_idx', columns: {#purchaseId})
class PurchaseItems extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get purchaseId =>
      integer().references(Purchases, #id, onDelete: KeyAction.cascade)();
  IntColumn get productId => integer()
      .nullable()
      .references(Products, #id, onDelete: KeyAction.setNull)();
  TextColumn get name => text()();
  RealColumn get quantity => real()();
  RealColumn get unitCost => real()();
  RealColumn get lineTotal => real()();
  IntColumn get position => integer().withDefault(const Constant(0))();
}

@DataClassName('ExpenseRow')
class Expenses extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get category => text()();
  RealColumn get amount => real()();
  TextColumn get note => text().nullable()();
  TextColumn get paymentType => text().withDefault(const Constant('cash'))();
  IntColumn get timestamp => integer()();
}

/// Catalogue of things the shop sells.
@DataClassName('ProductRow')
@TableIndex(name: 'products_barcode_idx', columns: {#barcode})
class Products extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get type => text()(); // stock | nonstock | service
  RealColumn get costPrice => real().withDefault(const Constant(0.0))();
  RealColumn get sellingPrice => real().withDefault(const Constant(0.0))();
  TextColumn get unit => text().nullable()();
  RealColumn get stockQty => real().withDefault(const Constant(0.0))();
  RealColumn get lowStockThreshold => real().nullable()(); // null = app default
  TextColumn get outOfStockRule => text().nullable()(); // null/default | block | allow
  RealColumn get reserve => real().nullable()(); // null = app default
  IntColumn get isArchived => integer().withDefault(const Constant(0))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  // v3
  RealColumn get taxRate => real().withDefault(const Constant(0.0))(); // GST %
  TextColumn get hsnCode => text().nullable()();
  TextColumn get barcode => text().nullable()();
}

/// Line items of a sale. Name and prices are snapshots taken at sale time.
@DataClassName('SaleItemRow')
@TableIndex(name: 'sale_items_sale_id_idx', columns: {#saleId})
class SaleItems extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get saleId =>
      integer().references(Sales, #id, onDelete: KeyAction.cascade)();
  IntColumn get productId => integer()
      .nullable()
      .references(Products, #id, onDelete: KeyAction.setNull)();
  TextColumn get name => text()();
  TextColumn get itemType => text()(); // manual | stock | nonstock | service
  RealColumn get quantity => real().withDefault(const Constant(1.0))();
  RealColumn get unitCost => real()();
  RealColumn get unitPrice => real()();
  RealColumn get discountPercent => real().withDefault(const Constant(0.0))();
  RealColumn get lineCost => real()();
  RealColumn get lineTotal => real()();
  IntColumn get position => integer().withDefault(const Constant(0))();
  // v3: snapshots of the product's GST rate and HSN code (manual lines 0/null).
  RealColumn get taxRate => real().withDefault(const Constant(0.0))();
  TextColumn get hsnCode => text().nullable()();
}
