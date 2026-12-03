/// Words the confirmation cards and files of the Customer edit, purchase and expense tools.
/// English defaults; the app passes translated ones (see ShopToolLabels).
class RecordToolLabels {
  // Titles.
  final String updateCustomer;
  final String addPurchase;
  final String addExpense;

  // Customer rows.
  final String customer;
  final String name;
  final String phone;
  final String businessName;
  final String customerType;
  final String individual;
  final String business;

  /// Shown for a value that was empty before an edit.
  final String notSet;

  // Purchase and expense rows.
  final String total;
  final String payment;
  final String date;
  final String supplier;
  final String supplierPhone;
  final String billNumber;
  final String notes;
  final String updateCostPrice;
  final String yes;
  final String no;
  final String category;
  final String amount;
  final String cash;
  final String online;

  // Expense categories (same words as the Expenses screen).
  final String expenseRent;
  final String expenseSalary;
  final String expenseTransport;
  final String expenseElectricity;
  final String expenseSupplies;
  final String expenseOther;

  /// An old value and the new one, e.g. "9876543210 → 9123456780".
  final String Function(String from, String to) change;

  /// Row label of one purchase line, e.g. "10 × Rice". [qty] is formatted.
  final String Function(String qty, String item) itemLine;

  /// Row value of one purchase line, e.g. "₹45.00 each · ₹450.00".
  final String Function(String unitCost, String lineTotal) eachCost;

  /// Row label of a product's stock change, e.g. "Rice stock".
  final String Function(String product) stockOf;

  /// Row label of a product's cost price change, e.g. "Rice cost price".
  final String Function(String product) costPriceOf;

  /// A date on a card, e.g. "14 Mar 2026".
  final String Function(DateTime date) formatDate;

  /// A date that is today, e.g. "14 Mar 2026 (today)". [date] is formatted.
  final String Function(String date) today;

  /// Warning for purchase lines that are not catalogue products.
  final String Function(String items) notInCatalogue;

  const RecordToolLabels({
    this.updateCustomer = 'Edit customer',
    this.addPurchase = 'Add purchase',
    this.addExpense = 'Add expense',
    this.customer = 'Customer',
    this.name = 'Name',
    this.phone = 'Phone',
    this.businessName = 'Business name',
    this.customerType = 'Type',
    this.individual = 'Individual',
    this.business = 'Business',
    this.notSet = 'None',
    this.total = 'Total',
    this.payment = 'Payment',
    this.date = 'Date',
    this.supplier = 'Supplier',
    this.supplierPhone = 'Supplier phone',
    this.billNumber = 'Bill number',
    this.notes = 'Notes',
    this.updateCostPrice = 'Update cost price',
    this.yes = 'Yes',
    this.no = 'No',
    this.category = 'Category',
    this.amount = 'Amount',
    this.cash = 'Cash',
    this.online = 'Online',
    this.expenseRent = 'Rent',
    this.expenseSalary = 'Salary',
    this.expenseTransport = 'Transport',
    this.expenseElectricity = 'Electricity',
    this.expenseSupplies = 'Supplies',
    this.expenseOther = 'Other',
    this.change = _change,
    this.itemLine = _itemLine,
    this.eachCost = _eachCost,
    this.stockOf = _stockOf,
    this.costPriceOf = _costPriceOf,
    this.formatDate = _formatDate,
    this.today = _today,
    this.notInCatalogue = _notInCatalogue,
  });

  /// [cash] or [online] for a stored payment type.
  String paymentName(String type) => type == 'online' ? online : cash;

  /// The word for a stored expense category.
  String categoryName(String category) => switch (category) {
    'rent' => expenseRent,
    'salary' => expenseSalary,
    'transport' => expenseTransport,
    'electricity' => expenseElectricity,
    'supplies' => expenseSupplies,
    _ => expenseOther,
  };
}

String _change(String from, String to) => '$from → $to';

String _itemLine(String qty, String item) => '$qty × $item';

String _eachCost(String unitCost, String lineTotal) =>
    '$unitCost each · $lineTotal';

String _stockOf(String product) => '$product stock';

String _costPriceOf(String product) => '$product cost price';

const List<String> _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String _formatDate(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';

String _today(String date) => '$date (today)';

String _notInCatalogue(String items) =>
    'Not in your products, so no stock changes: $items';
