import 'package:salescheck_ai/salescheck_ai.dart';

import '../../../domain/entities/customer.dart';
import '../../../domain/entities/sale_entity.dart';
import '../../../domain/entities/stock_settings.dart';
import '../../../domain/repositories/customer_repository.dart';
import '../../../domain/repositories/expense_repository.dart';
import '../../../domain/repositories/purchase_repository.dart';
import '../../../domain/repositories/shop_profile_repository.dart';
import '../../../domain/repositories/payment_repository.dart';
import '../../../domain/repositories/product_repository.dart';
import '../../../domain/repositories/sales_repository.dart';
import '../../../domain/services/stock_service.dart';
import '../export/export_sink.dart';
import 'shop_tool_labels.dart';

/// What every shop tool works with: the app's own repositories and
/// settings, plus the labels and money format for previews.
class ShopToolContext {
  final SalesRepository sales;
  final CustomerRepository customers;
  final ProductRepository products;
  final PaymentRepository payments;
  final StockSettings Function() stockSettings;
  final String Function(double amount) formatMoney;
  final ShopToolLabels labels;
  final DateTime Function() now;

  /// Optional: tools that need these say so when they are missing.
  final PurchaseRepository? purchases;
  final ExpenseRepository? expenses;
  final ShopProfileRepository? shopProfile;

  /// Where export tools save their files.
  final ExportSink? exports;

  const ShopToolContext({
    required this.sales,
    required this.customers,
    required this.products,
    required this.payments,
    required this.stockSettings,
    required this.formatMoney,
    required this.labels,
    required this.now,
    this.purchases,
    this.expenses,
    this.shopProfile,
    this.exports,
  });

  /// [value], or an [AiToolError] saying this feature is not set up.
  T need<T>(T? value, String what) =>
      value ?? (throw AiToolError('$what is not available in this app.'));

  StockService get stock => StockService(products: products, sales: sales);

  /// The customer with totals, or an [AiToolError] the model can act on.
  Future<CustomerSummary> customer(int id) async {
    final found = await customers.getCustomer(id);
    if (found == null) {
      throw AiToolError(
        'No customer with id $id. Use find_customer to get the right id.',
      );
    }
    return found;
  }
}

/// Most items a list result carries.
const int maxListItems = 25;

// ---------------------------------------------------------------- args

/// Reads tool arguments the way models send them: numbers may come as
/// strings, blanks count as missing. Wrong types become [AiToolError]s.
extension ToolArgs on Map<String, Object?> {
  String? optString(String key) {
    final v = this[key];
    if (v == null) return null;
    if (v is String) {
      final t = v.trim();
      return t.isEmpty ? null : t;
    }
    if (v is num || v is bool) return v.toString();
    throw AiToolError('$key must be text.');
  }

  String reqString(String key) =>
      optString(key) ?? (throw AiToolError('$key is required.'));

  double? optNum(String key) {
    final v = this[key];
    if (v == null) return null;
    double? d;
    if (v is num) {
      d = v.toDouble();
    } else if (v is String) {
      final t = v.trim().replaceAll(',', '');
      if (t.isEmpty) return null;
      d = double.tryParse(t);
    }
    if (d == null || d.isNaN || d.isInfinite) {
      throw AiToolError('$key must be a number.');
    }
    return d;
  }

  double reqNum(String key) =>
      optNum(key) ?? (throw AiToolError('$key is required.'));

  int? optInt(String key) {
    final d = optNum(key);
    if (d == null) return null;
    if (d != d.roundToDouble()) {
      throw AiToolError('$key must be a whole number.');
    }
    return d.toInt();
  }

  int reqInt(String key) =>
      optInt(key) ?? (throw AiToolError('$key is required.'));

  /// One of [values]; [fallback] when missing.
  String optEnum(String key, List<String> values, {String? fallback}) {
    final v = optString(key)?.toLowerCase();
    if (v == null) {
      if (fallback != null) return fallback;
      throw AiToolError('$key is required (one of ${values.join(', ')}).');
    }
    if (!values.contains(v)) {
      throw AiToolError('$key must be one of ${values.join(', ')}.');
    }
    return v;
  }

  /// A list of objects (e.g. sale items).
  List<Map<String, Object?>> objectList(String key) {
    final v = this[key];
    if (v == null) return const [];
    if (v is! List) throw AiToolError('$key must be a list.');
    return [
      for (final e in v)
        if (e is Map)
          e.map((k, value) => MapEntry(k.toString(), value as Object?))
        else
          throw AiToolError('Each entry of $key must be an object.'),
    ];
  }

  /// A limit between 1 and [max]; [fallback] when missing.
  int limit(String key, {required int fallback, int max = maxListItems}) {
    final v = optInt(key) ?? fallback;
    if (v < 1) return 1;
    return v > max ? max : v;
  }
}

/// `YYYY-MM-DD`.
String isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${_two(d.month)}-${_two(d.day)}';

/// `YYYY-MM-DD HH:mm`.
String isoDateTime(DateTime d) =>
    '${isoDate(d)} ${_two(d.hour)}:${_two(d.minute)}';

String _two(int v) => v.toString().padLeft(2, '0');

/// Parses `YYYY-MM-DD` (time ignored).
DateTime parseIsoDate(String key, String text) {
  final m = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})').firstMatch(text.trim());
  if (m != null) {
    final y = int.parse(m.group(1)!);
    final mo = int.parse(m.group(2)!);
    final d = int.parse(m.group(3)!);
    final date = DateTime(y, mo, d);
    if (date.month == mo && date.day == d) return date;
  }
  throw AiToolError('$key must be a date like 2026-03-14.');
}

/// Money for the model: the stored value to the paisa, so floating-point
/// noise (1349.9999999) never reaches the reply. Stored amounts are never
/// rounded.
double money(double v) {
  final r = double.parse(v.toStringAsFixed(2));
  return r == 0 ? 0 : r; // no -0.0
}

/// Quantity without trailing zeros: 2, 0.5, 1.25.
String formatQty(double qty) {
  if ((qty - qty.roundToDouble()).abs() < 1e-9) return qty.round().toString();
  final text = qty.toStringAsFixed(2);
  return text.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
}

/// Quantity for the model (a whole number when whole).
num qty(double v) => (v - v.roundToDouble()).abs() < 1e-9 ? v.round() : v;

/// A compact customer line for results.
Map<String, Object?> customerJson(CustomerSummary s) => {
  'id': s.id,
  'name': s.displayName,
  if (s.customer.isBusiness && s.customer.name != s.displayName)
    'contact_name': s.customer.name,
  'phone': s.customer.fullPhone,
  'due': money(s.totalDue),
  'last_sale_date': s.lastSaleAt == null ? null : isoDate(s.lastSaleAt!),
  if (s.customer.isArchived) 'archived': true,
};

/// A compact sale line for results.
Map<String, Object?> saleJson(SaleEntity s) => {
  'id': s.id,
  'invoice_number': s.invoiceNumber,
  'date': isoDateTime(s.timestamp),
  'items': s.productName,
  'total': money(s.discountedPrice),
  'status': s.isPayLater ? 'pay_later' : 'paid',
  'due': money(s.amountDue),
  if (s.customerName != null && s.customerName!.isNotEmpty)
    'customer': s.customerName,
  if (s.customerId != null) 'customer_id': s.customerId,
};
