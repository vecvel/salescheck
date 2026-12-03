import 'package:intl/intl.dart';

/// Words the confirmation cards and files of the Sales report and export tools (PDF and CSV files).
/// English defaults; the app passes translated ones (see ShopToolLabels).
///
/// The PDF is drawn with the bundled Latin font (Figtree, which has the ₹
/// sign), so text in a script it lacks (Devanagari, Tamil…) only shows when
/// the export tools are given a fallback font (see `exportTools`).
class ReportToolLabels {
  // File titles (also the start of the file names).
  final String productsTitle;
  final String salesTitle;
  final String customerDuesTitle;
  final String purchasesTitle;
  final String expensesTitle;

  /// File name without extension for a date range,
  /// e.g. "Sales 2026-10-01 to 2026-10-31".
  final String Function(String title, String from, String to) fileNameRange;

  /// File name without extension for a list as of one day,
  /// e.g. "Products 2026-11-05".
  final String Function(String title, String date) fileNameOn;

  // PDF header lines.
  final String period;
  final String asOf;
  final String generatedOn;

  /// A printed date range, e.g. "1 Oct 2026 to 31 Oct 2026".
  final String Function(String from, String to) dateRange;

  /// Page footer, e.g. "Page 1 of 3".
  final String Function(int page, int pages) pageOf;

  /// Printed when the table is empty.
  final String noRows;

  /// Dates printed in PDFs (CSV files use YYYY-MM-DD so sheets read them).
  final String Function(DateTime date) formatDate;

  // Totals.
  final String totals;
  final String salesCount;
  final String revenue;
  final String profit;
  final String collected;
  final String stillDue;
  final String productsCount;
  final String stockValue;
  final String customersCount;
  final String totalDue;
  final String purchasesCount;
  final String expensesCount;
  final String totalSpent;

  // Column headers.
  final String date;
  final String invoice;
  final String customer;
  final String phone;
  final String items;
  final String status;
  final String method;
  final String total;
  final String paid;
  final String due;
  final String dueSales;
  final String lastSale;
  final String product;
  final String type;
  final String unit;
  final String costPrice;
  final String sellingPrice;
  final String stock;
  final String gstRate;
  final String hsnCode;
  final String barcode;
  final String supplier;
  final String billNumber;
  final String category;
  final String note;
  final String amount;

  // Values.
  final String paidStatus;
  final String payLater;
  final String cash;
  final String online;
  final String credit;
  final String walkIn;
  final String stockType;
  final String nonStockType;
  final String serviceType;
  final String rent;
  final String salary;
  final String transport;
  final String electricity;
  final String supplies;
  final String other;

  /// One line of a sale or purchase in the Items cell, e.g. "Kurta x 2".
  final String Function(String name, String quantity) itemLine;

  const ReportToolLabels({
    this.productsTitle = 'Products',
    this.salesTitle = 'Sales',
    this.customerDuesTitle = 'Customer dues',
    this.purchasesTitle = 'Purchases',
    this.expensesTitle = 'Expenses',
    this.fileNameRange = _fileNameRange,
    this.fileNameOn = _fileNameOn,
    this.period = 'Period',
    this.asOf = 'As of',
    this.generatedOn = 'Generated on',
    this.dateRange = _dateRange,
    this.pageOf = _pageOf,
    this.noRows = 'Nothing to show.',
    this.formatDate = _formatDate,
    this.totals = 'Totals',
    this.salesCount = 'Sales',
    this.revenue = 'Revenue',
    this.profit = 'Profit',
    this.collected = 'Collected',
    this.stillDue = 'Still due',
    this.productsCount = 'Products',
    this.stockValue = 'Stock value (at cost)',
    this.customersCount = 'Customers',
    this.totalDue = 'Total due',
    this.purchasesCount = 'Purchases',
    this.expensesCount = 'Expenses',
    this.totalSpent = 'Total spent',
    this.date = 'Date',
    this.invoice = 'Invoice',
    this.customer = 'Customer',
    this.phone = 'Phone',
    this.items = 'Items',
    this.status = 'Status',
    this.method = 'Method',
    this.total = 'Total',
    this.paid = 'Paid',
    this.due = 'Due',
    this.dueSales = 'Unpaid sales',
    this.lastSale = 'Last sale',
    this.product = 'Product',
    this.type = 'Type',
    this.unit = 'Unit',
    this.costPrice = 'Cost price',
    this.sellingPrice = 'Selling price',
    this.stock = 'Stock',
    this.gstRate = 'GST %',
    this.hsnCode = 'HSN/SAC',
    this.barcode = 'Barcode',
    this.supplier = 'Supplier',
    this.billNumber = 'Bill no.',
    this.category = 'Category',
    this.note = 'Note',
    this.amount = 'Amount',
    this.paidStatus = 'Paid',
    this.payLater = 'Pay later',
    this.cash = 'Cash',
    this.online = 'Online',
    this.credit = 'Credit',
    this.walkIn = 'Walk-in customer',
    this.stockType = 'Stock',
    this.nonStockType = 'Non-stock',
    this.serviceType = 'Service',
    this.rent = 'Rent',
    this.salary = 'Salary',
    this.transport = 'Transport',
    this.electricity = 'Electricity',
    this.supplies = 'Supplies',
    this.other = 'Other',
    this.itemLine = _itemLine,
  });

  /// [cash], [online] or [credit] for a stored payment method (others as
  /// stored).
  String methodName(String method) => switch (method) {
    'cash' => cash,
    'online' => online,
    'credit' => credit,
    _ => method,
  };

  /// The label of a stored expense category (unknown ones as stored).
  String categoryName(String category) => switch (category) {
    'rent' => rent,
    'salary' => salary,
    'transport' => transport,
    'electricity' => electricity,
    'supplies' => supplies,
    'other' => other,
    _ => category,
  };
}

String _fileNameRange(String title, String from, String to) =>
    '$title $from to $to';

String _fileNameOn(String title, String date) => '$title $date';

String _dateRange(String from, String to) => '$from to $to';

String _pageOf(int page, int pages) => 'Page $page of $pages';

String _formatDate(DateTime d) => DateFormat('d MMM yyyy', 'en_US').format(d);

String _itemLine(String name, String quantity) => '$name x $quantity';
