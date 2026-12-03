import 'package:flutter_test/flutter_test.dart';
import 'package:vecvel_daily_sales/domain/entities/product_entity.dart';
import 'package:vecvel_daily_sales/domain/entities/sale_entity.dart';
import 'package:vecvel_daily_sales/domain/entities/stock_settings.dart';

import 'test_helpers.dart';

void main() {
  const s = StockSettings();

  test('summaryFrom computes label, cost, subtotal and final total', () {
    final items = [
      const SaleItemEntity(name: 'Silk dupatta', quantity: 2, unitCost: 100, unitPrice: 150),
      const SaleItemEntity(
          name: 'Bangles', quantity: 3, unitCost: 20, unitPrice: 50, discountPercent: 10),
    ];
    final sum = SaleEntity.summaryFrom(items, 5);
    expect(sum.label, 'Silk dupatta +1 more');
    expect(sum.totalCost, 260);
    expect(sum.subtotal, closeTo(300 + 135, 1e-9));
    expect(sum.finalTotal, closeTo(435 * 0.95, 1e-9));
    expect(
      SaleEntity.summaryFrom(items, 0, moreLabel: (f, n) => '$f & $n').label,
      'Silk dupatta & 1',
    );
    expect(SaleEntity.summaryFrom(items.take(1).toList(), 0).label, 'Silk dupatta');
    expect(SaleEntity.summaryFrom(const [], 0).label, '');
  });

  test('sale without items exposes one manual line from its summary', () {
    final sale = SaleEntity(
      productName: 'Rice 5 kg',
      buyingPrice: 280,
      sellingPrice: 320,
      discountedPrice: 320,
      discount: 0,
      paymentType: 'cash',
      status: 'paid',
      timestamp: t0,
    );
    expect(sale.isSimple, isTrue);
    expect(sale.effectiveItems.single.lineTotal, 320);
    expect(sale.effectiveItems.single.isManual, isTrue);
    expect(sale.copyWith(notes: 'x').notes, 'x');
    expect(sale.copyWith(notes: 'x').copyWith(notes: null).notes, isNull);
  });

  test('stock status, effective rule, reserve and sellable qty', () {
    expect(product('A', qty: 10).status(s), StockStatus.ok);
    expect(product('A', qty: 5).status(s), StockStatus.low);
    expect(product('A', qty: 0).status(s), StockStatus.out);
    expect(product('A', qty: -1).status(s), StockStatus.negative);
    expect(product('A', qty: 3, low: 2).status(s), StockStatus.ok);
    expect(product('A', type: ProductType.service).status(s), StockStatus.untracked);

    final blockDefault = s.copyWith(defaultRule: OutOfStockRule.block, defaultReserve: 2);
    expect(product('A', qty: 10).effectiveRule(s), OutOfStockRule.allow);
    expect(product('A', qty: 10).sellableQty(s), double.infinity);
    expect(product('A', qty: 10).effectiveRule(blockDefault), OutOfStockRule.block);
    expect(product('A', qty: 10).sellableQty(blockDefault), 8);
    expect(product('A', qty: 10, reserve: 0).sellableQty(blockDefault), 10);
    expect(product('A', qty: 10, rule: OutOfStockRule.allow).sellableQty(blockDefault),
        double.infinity);
    expect(product('A', qty: 10, rule: OutOfStockRule.block).sellableQty(s), 10);
  });

  test('enum db values round-trip', () {
    for (final t in ProductType.values) {
      expect(ProductType.fromDb(t.dbValue), t);
    }
    for (final r in OutOfStockRule.values) {
      expect(OutOfStockRule.fromDb(r.dbValue), r);
    }
    expect(OutOfStockRule.fromDb('default'), OutOfStockRule.useDefault);
    for (final t in SaleItemType.values) {
      expect(SaleItemType.fromDb(t.dbValue), t);
    }
  });
}
