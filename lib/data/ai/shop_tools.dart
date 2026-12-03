import 'package:salescheck_ai/salescheck_ai.dart';

import '../../domain/entities/stock_settings.dart';
import '../../domain/repositories/customer_repository.dart';
import '../../domain/repositories/expense_repository.dart';
import '../../domain/repositories/purchase_repository.dart';
import '../../domain/repositories/shop_profile_repository.dart';
import '../../domain/repositories/payment_repository.dart';
import '../../domain/repositories/product_repository.dart';
import '../../domain/repositories/sales_repository.dart';
import 'export/export_sink.dart';
import 'tools/add_sale_tool.dart';
import 'tools/business_tools.dart';
import 'tools/export_tools.dart';
import 'tools/product_write_tools.dart';
import 'tools/record_tools.dart';
import 'tools/report_tools.dart';
import 'tools/common.dart';
import 'tools/customer_tools.dart';
import 'tools/help_tool.dart';
import 'tools/product_tools.dart';
import 'tools/sales_tools.dart';
import 'tools/shop_tool_labels.dart';

export 'tools/shop_tool_labels.dart';

/// The assistant's shop actions, on top of the app's own repositories so
/// they go through the same checks as the screens.
///
/// Reads: sales_summary, sales_report, customers_with_dues, find_customer,
/// customer_details, search_products, low_stock_products, recent_sales,
/// get_business_profile, list_purchases, list_expenses, export_data (makes
/// a PDF or CSV file, changes nothing) and app_help (the how-to guide).
/// Writes (previewed, run only after the user confirms): add_customer,
/// update_customer, record_payment, add_sale, add_product, update_product,
/// adjust_stock, archive_product, bulk_update_prices,
/// update_business_profile, add_purchase, add_expense.
///
/// Previews show only [labels], [formatMoney] and the shop's data, so pass
/// translated labels. [now] is the clock for periods and new records.
List<AiTool> buildShopTools({
  required SalesRepository sales,
  required CustomerRepository customers,
  required ProductRepository products,
  required PaymentRepository payments,
  required StockSettings Function() stockSettings,
  required String Function(double amount) formatMoney,
  ShopToolLabels labels = const ShopToolLabels(),
  DateTime Function()? now,
  PurchaseRepository? purchases,
  ExpenseRepository? expenses,
  ShopProfileRepository? shopProfile,
  ExportSink? exports,
  PdfThemeLoader? pdfTheme,
}) {
  final ctx = ShopToolContext(
    sales: sales,
    customers: customers,
    products: products,
    payments: payments,
    stockSettings: stockSettings,
    formatMoney: formatMoney,
    labels: labels,
    now: now ?? DateTime.now,
    purchases: purchases,
    expenses: expenses,
    shopProfile: shopProfile,
    exports: exports,
  );
  return [
    SalesSummaryTool(ctx),
    CustomersWithDuesTool(ctx),
    FindCustomerTool(ctx),
    CustomerDetailsTool(ctx),
    SearchProductsTool(ctx),
    LowStockProductsTool(ctx),
    RecentSalesTool(ctx),
    AppHelpTool(),
    AddCustomerTool(ctx),
    RecordPaymentTool(ctx),
    AddSaleTool(ctx),
    ...productWriteTools(ctx),
    ...reportTools(ctx),
    ...exportTools(ctx, pdfTheme: pdfTheme),
    ...businessTools(ctx),
    ...recordTools(ctx),
  ];
}
