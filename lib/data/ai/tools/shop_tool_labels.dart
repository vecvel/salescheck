import 'labels/business_labels.dart';
import 'labels/product_labels.dart';
import 'labels/records_labels.dart';
import 'labels/report_labels.dart';

export 'labels/business_labels.dart';
export 'labels/product_labels.dart';
export 'labels/records_labels.dart';
export 'labels/report_labels.dart';

/// Words the assistant's confirmation cards show. Everything a preview
/// displays comes from here, the money formatter and the shop's own data,
/// so the UI passes translated labels and nothing is left in English.
///
/// The defaults are English.
class ShopToolLabels {
  // Titles.
  final String addSale;
  final String addCustomer;
  final String recordPayment;

  // Row labels.
  final String customer;
  final String newCustomer;
  final String businessName;
  final String phone;
  final String items;
  final String discount;
  final String total;
  final String payment;
  final String amount;
  final String paidNow;
  final String due;
  final String dueNow;
  final String dueAfter;
  final String method;
  final String note;

  // Values.
  final String cash;
  final String online;
  final String paid;
  final String payLater;
  final String walkIn;

  /// Stock warning for a line that leaves little stock, e.g.
  /// "Kurta set: only 2 left". [left] is the formatted quantity.
  final String Function(String product, String left) stockLeft;

  /// Stock warning for a line that takes stock below zero.
  final String Function(String product) belowZero;

  /// Summary label of a sale with several lines, stored on the sale
  /// ("Kurta set +2 more"). Same as `AppLocalizations.moreItems`.
  final String Function(String first, int more) moreItems;

  // Labels of the other tool areas.
  final ProductToolLabels product;
  final ReportToolLabels report;
  final BusinessToolLabels business;
  final RecordToolLabels records;

  const ShopToolLabels({
    this.addSale = 'Add sale',
    this.addCustomer = 'Add customer',
    this.recordPayment = 'Record payment',
    this.customer = 'Customer',
    this.newCustomer = 'New customer',
    this.businessName = 'Business name',
    this.phone = 'Phone',
    this.items = 'Items',
    this.discount = 'Discount',
    this.total = 'Total',
    this.payment = 'Payment',
    this.amount = 'Amount',
    this.paidNow = 'Paid now',
    this.due = 'Due',
    this.dueNow = 'Due now',
    this.dueAfter = 'Due after',
    this.method = 'Method',
    this.note = 'Note',
    this.cash = 'Cash',
    this.online = 'Online',
    this.paid = 'Paid',
    this.payLater = 'Pay later',
    this.walkIn = 'Walk-in customer',
    this.stockLeft = _stockLeft,
    this.belowZero = _belowZero,
    this.moreItems = _moreItems,
    this.product = const ProductToolLabels(),
    this.report = const ReportToolLabels(),
    this.business = const BusinessToolLabels(),
    this.records = const RecordToolLabels(),
  });

  /// [cash] or [online] for a stored payment method.
  String methodName(String method) => method == 'online' ? online : cash;
}

String _stockLeft(String product, String left) => '$product: only $left left';

String _belowZero(String product) => '$product will go below zero';

String _moreItems(String first, int more) => '$first +$more more';
