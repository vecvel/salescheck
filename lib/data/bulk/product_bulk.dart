import '../../domain/entities/product_entity.dart';
import '../../domain/repositories/product_repository.dart';
import '../ai/export/export_table.dart';
import 'bulk_common.dart';

/// Products as a sheet: the template, the export and the import all use
/// these columns, so an exported sheet can be edited and imported back.
///
/// On import a row updates the product with the same barcode, else the
/// same name (any case); other rows become new products. Empty cells
/// leave an existing product's value as it is.
class ProductBulk {
  final ProductRepository products;
  final DateTime Function() now;

  ProductBulk(this.products, {DateTime Function()? now}) : now = now ?? DateTime.now;

  static const name = BulkColumn('Name', ExportColumnKind.text, ['Product', 'Product name', 'Item']);
  static const type = BulkColumn('Type', ExportColumnKind.text, ['Product type']);
  static const unit = BulkColumn('Unit');
  static const cost = BulkColumn('Cost price', ExportColumnKind.money, ['Cost', 'Buying price', 'Purchase price']);
  static const price = BulkColumn('Selling price', ExportColumnKind.money, ['Price', 'Sale price', 'MRP', 'Rate']);
  static const stock = BulkColumn('Stock', ExportColumnKind.number, ['Stock qty', 'Quantity', 'Qty', 'In stock']);
  static const lowStock = BulkColumn('Low stock alert', ExportColumnKind.number, ['Low stock', 'Reorder level']);
  static const gst = BulkColumn('GST %', ExportColumnKind.number, ['GST', 'Tax', 'Tax %', 'GST rate']);
  static const hsn = BulkColumn('HSN', ExportColumnKind.code, ['HSN code', 'SAC', 'HSN/SAC']);
  static const barcode = BulkColumn('Barcode', ExportColumnKind.code, ['EAN', 'UPC', 'SKU']);

  static const columns = [name, type, unit, cost, price, stock, lowStock, gst, hsn, barcode];

  static String typeText(ProductType t) => switch (t) {
    ProductType.stock => 'stock',
    ProductType.nonStock => 'non-stock',
    ProductType.service => 'service',
  };

  static ProductType? _type(String v) {
    final k = v.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
    if (k.isEmpty) return null;
    if (k.startsWith('serv')) return ProductType.service;
    if (k.startsWith('non') || k == 'untracked') return ProductType.nonStock;
    return ProductType.stock;
  }

  ExportTable template() => ExportTable(
    columns: [for (final c in columns) c.export],
    rows: const [
      ['Basmati rice 1 kg', 'stock', 'kg', 90, 120, 25, 5, 5, '1006', '8901234567890'],
      ['Phone repair', 'service', null, 0, 300, null, null, 18, '998716', null],
    ],
  );

  Future<ExportTable> export() async {
    final list = await products.getProducts();
    return ExportTable(
      columns: [for (final c in columns) c.export],
      rows: [
        for (final p in list)
          [
            p.name,
            typeText(p.type),
            p.unit,
            p.costPrice,
            p.sellingPrice,
            p.tracksStock ? p.stockQty : null,
            p.lowStockThreshold,
            p.taxRate,
            p.hsnCode,
            p.barcode,
          ],
      ],
    );
  }

  Future<BulkPlan> plan(String csv) async {
    final sheet = BulkSheet.read(csv, columns, required: name);
    if (sheet == null) {
      return BulkPlan(toAdd: 0, toUpdate: 0, issues: const [BulkRowIssue(1, BulkIssue.noHeader)]);
    }
    final existing = await products.getProducts();
    final byName = {for (final p in existing) p.name.trim().toLowerCase(): p};
    final byBarcode = {
      for (final p in existing)
        if (p.barcode?.trim().isNotEmpty ?? false) p.barcode!.trim(): p,
    };
    final seen = <String>{};
    final seenCodes = <String>{};
    final issues = <BulkRowIssue>[];
    final steps = <Future<void> Function()>[];
    final lines = <int>[];
    var adds = 0, updates = 0;

    for (var i = 0; i < sheet.length; i++) {
      final line = sheet.lineOf(i);
      final productName = sheet.text(i, name);
      if (productName == null) {
        issues.add(BulkRowIssue(line, BulkIssue.missingName));
        continue;
      }
      final key = productName.toLowerCase();
      final code = sheet.text(i, barcode);
      if (!seen.add(key) || (code != null && !seenCodes.add(code))) {
        issues.add(BulkRowIssue(line, BulkIssue.duplicateInSheet));
        continue;
      }
      final numbers = <BulkColumn, double?>{};
      BulkColumn? bad;
      for (final c in [cost, price, stock, lowStock, gst]) {
        try {
          numbers[c] = parseBulkNumber(sheet.cell(i, c));
        } on FormatException {
          bad = c;
          break;
        }
      }
      if (bad != null) {
        issues.add(BulkRowIssue(line, BulkIssue.badNumber, bad.header));
        continue;
      }
      final match = (code == null ? null : byBarcode[code]) ?? byName[key];
      final codeOwner = code == null ? null : byBarcode[code];
      if (codeOwner != null && match != null && codeOwner.id != match.id) {
        issues.add(BulkRowIssue(line, BulkIssue.barcodeTaken));
        continue;
      }
      final at = now();
      final kind = _type(sheet.cell(i, type));
      final unitText = sheet.text(i, unit);
      final hsnText = sheet.text(i, hsn);
      if (match == null) {
        final product = ProductEntity(
          name: productName,
          type: kind ?? ProductType.stock,
          unit: unitText,
          costPrice: numbers[cost] ?? 0,
          sellingPrice: numbers[price] ?? 0,
          stockQty: numbers[stock] ?? 0,
          lowStockThreshold: numbers[lowStock],
          taxRate: numbers[gst] ?? 0,
          hsnCode: hsnText,
          barcode: code,
          createdAt: at,
          updatedAt: at,
        );
        adds++;
        steps.add(() => _save(() => products.addProduct(product)));
      } else {
        final updated = match.copyWith(
          name: productName,
          type: kind,
          unit: unitText ?? match.unit,
          costPrice: numbers[cost],
          sellingPrice: numbers[price],
          stockQty: numbers[stock],
          lowStockThreshold: numbers[lowStock] ?? match.lowStockThreshold,
          taxRate: numbers[gst],
          hsnCode: hsnText ?? match.hsnCode,
          barcode: code ?? match.barcode,
          updatedAt: at,
        );
        updates++;
        steps.add(() => _save(() => products.updateProduct(updated)));
      }
      lines.add(line);
    }
    return BulkPlan(toAdd: adds, toUpdate: updates, issues: issues, steps: steps, stepLines: lines);
  }

  Future<void> _save(Future<Object?> Function() write) async {
    try {
      await write();
    } on DuplicateBarcodeException {
      throw const BulkStepException(BulkIssue.barcodeTaken);
    } on DuplicateProductNameException {
      throw const BulkStepException(BulkIssue.duplicateInSheet);
    }
  }
}
