import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'core/di/injection.dart';
import 'data/bulk/customer_bulk.dart';
import 'data/bulk/product_bulk.dart';
import 'data/bulk/sale_bulk.dart';
import 'domain/repositories/customer_repository.dart';
import 'domain/repositories/product_repository.dart';
import 'domain/repositories/sales_repository.dart';
import 'main.dart' as app;
import 'presentation/sales/bloc/sales_bloc.dart';

/// The app with sample shop data, for store screenshots only:
/// `flutter build macos -t lib/main_demo.dart`. It starts the normal app,
/// then imports `products.csv`, `customers.csv` and `sales.csv` from the
/// `demo` folder in the app's documents, the same way Import does.
/// Importing twice adds nothing new. Store builds use lib/main.dart.
Future<void> main() async {
  await app.main();
  final dir = Directory('${(await getApplicationDocumentsDirectory()).path}/demo');
  Future<String?> read(String name) async {
    final f = File('${dir.path}/$name');
    return await f.exists() ? f.readAsString() : null;
  }

  final products = await read('products.csv');
  if (products != null) await (await ProductBulk(sl<ProductRepository>()).plan(products)).apply();
  final customers = await read('customers.csv');
  if (customers != null) await (await CustomerBulk(sl<CustomerRepository>()).plan(customers)).apply();
  final sales = await read('sales.csv');
  if (sales != null) await (await SaleBulk(sl<SalesRepository>()).plan(sales)).apply();
  // Home loaded before the import finished.
  sl<SalesBloc>().add(FetchSales(DateTime.now()));
}
