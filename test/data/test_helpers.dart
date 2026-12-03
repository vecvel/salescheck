import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:vecvel_daily_sales/data/datasources/local/app_database.dart';
import 'package:vecvel_daily_sales/domain/entities/product_entity.dart';
import 'package:vecvel_daily_sales/domain/entities/sale_entity.dart';

AppDatabase memoryDb() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  return AppDatabase.forTesting(NativeDatabase.memory());
}

final DateTime t0 = DateTime(2026, 3, 14, 10, 30);

ProductEntity product(
  String name, {
  ProductType type = ProductType.stock,
  double cost = 10,
  double price = 15,
  double qty = 0,
  OutOfStockRule rule = OutOfStockRule.useDefault,
  double? reserve,
  double? low,
  String? unit = 'pcs',
}) =>
    ProductEntity(
      name: name,
      type: type,
      costPrice: cost,
      sellingPrice: price,
      stockQty: qty,
      outOfStockRule: rule,
      reserve: reserve,
      lowStockThreshold: low,
      unit: unit,
      createdAt: t0,
      updatedAt: t0,
    );

SaleItemEntity line(ProductEntity p, int id, double qty, {double discount = 0}) =>
    SaleItemEntity.fromProduct(p.copyWith(id: id), quantity: qty)
        .copyWith(discountPercent: discount);

SaleEntity saleOf(
  List<SaleItemEntity> items, {
  int? id,
  double discount = 0,
  DateTime? at,
  String status = 'paid',
}) {
  final s = SaleEntity.summaryFrom(items, discount);
  return SaleEntity(
    id: id,
    productName: s.label,
    buyingPrice: s.totalCost,
    sellingPrice: s.subtotal,
    discountedPrice: s.finalTotal,
    discount: discount,
    paymentType: 'cash',
    status: status,
    timestamp: at ?? t0,
    items: items,
  );
}
