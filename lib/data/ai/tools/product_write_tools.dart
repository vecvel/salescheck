import 'package:salescheck_ai/salescheck_ai.dart';

import '../../../domain/entities/product_entity.dart';
import '../../../domain/repositories/product_repository.dart';
import 'common.dart';
import 'shop_tool_labels.dart';

/// The Assistant's product and stock changes: add, edit, stock in/out,
/// archive and bulk price change. They follow the product form
/// (`ProductFormSheet`) and [ProductRepository]: names unique among
/// non-archived products (any case), barcodes unique, prices and counts
/// never negative, GST from the form's rates, HSN/SAC 4 to 8 digits, and
/// name, barcode and unit no longer than the form's fields allow.
List<AiTool> productWriteTools(ShopToolContext ctx) => [
  AddProductTool(ctx),
  UpdateProductTool(ctx),
  AdjustStockTool(ctx),
  ArchiveProductTool(ctx),
  BulkUpdatePricesTool(ctx),
];

// ------------------------------------------------------------ shared

/// GST rates the product form offers.
const List<double> productGstRates = [0, 5, 12, 18, 28];

const List<String> _typeValues = ['stock', 'no_stock', 'service'];

/// Fields only stock-tracked products have.
const List<String> _stockOnlyFields = ['unit', 'low_stock_threshold'];

// Field limits of the product form.
const int _nameMax = 80;
const int _barcodeMax = 64;
const int _unitMax = 12;

extension on Map<String, Object?> {
  /// Optional text no longer than [max] characters.
  String? optText(String key, int max) {
    final v = optString(key);
    if (v != null && v.length > max) {
      throw AiToolError(
        '$key can be at most $max characters. Ask the user for a shorter one.',
      );
    }
    return v;
  }

  /// true/false, also as text; false when missing.
  bool optFlag(String key) {
    final v = this[key];
    if (v == null) return false;
    if (v is bool) return v;
    if (v is String) {
      final t = v.trim().toLowerCase();
      if (t.isEmpty || t == 'false' || t == 'no') return false;
      if (t == 'true' || t == 'yes') return true;
    }
    throw AiToolError('$key must be true or false.');
  }
}

bool _validHsn(String code) => RegExp(r'^\d{4,8}$').hasMatch(code.trim());

/// To the paisa, so 10% of ₹15 is ₹16.50, not ₹16.500000000000004.
double _roundMoney(double v) {
  final r = double.parse(v.toStringAsFixed(2));
  return r == 0 ? 0 : r;
}

bool _same(double a, double b) => (a - b).abs() < 0.005;

String _typeName(ProductType t) => switch (t) {
  ProductType.stock => 'stock',
  ProductType.nonStock => 'no_stock',
  ProductType.service => 'service',
};

String _typeLabel(ProductToolLabels l, ProductType t) => switch (t) {
  ProductType.stock => l.typeStock,
  ProductType.nonStock => l.typeNonStock,
  ProductType.service => l.typeService,
};

String _qtyText(ProductToolLabels l, double q, String? unit) {
  final u = unit?.trim();
  return u == null || u.isEmpty ? formatQty(q) : l.qtyWithUnit(formatQty(q), u);
}

String _rateText(ProductToolLabels l, double rate) =>
    l.percent(formatQty(rate));

Map<String, Object?> _productJson(ProductEntity p) => {
  'id': p.id,
  'name': p.name,
  'type': _typeName(p.type),
  'selling_price': money(p.sellingPrice),
  'cost_price': money(p.costPrice),
  if (p.unit != null) 'unit': p.unit,
  if (p.tracksStock) 'stock': qty(p.stockQty),
  if (p.tracksStock && p.lowStockThreshold != null)
    'low_stock_threshold': qty(p.lowStockThreshold!),
  'tax_rate': qty(p.taxRate),
  if (p.hsnCode != null) 'hsn_code': p.hsnCode,
  if (p.barcode != null) 'barcode': p.barcode,
};

ProductType? _readType(Map<String, Object?> args) {
  final raw = args.optString('type');
  if (raw == null) return null;
  final v = raw.toLowerCase().replaceAll(RegExp(r'[\s-]+'), '_');
  switch (v) {
    case 'stock':
      return ProductType.stock;
    case 'no_stock':
    case 'nonstock':
    case 'non_stock':
      return ProductType.nonStock;
    case 'service':
      return ProductType.service;
  }
  throw AiToolError('type must be one of ${_typeValues.join(', ')}.');
}

int _productId(Map<String, Object?> args) =>
    args.optInt('product_id') ??
    (throw const AiToolError(
      'product_id is required. Use search_products to find it.',
    ));

/// A product that is still in the catalogue.
Future<ProductEntity> _activeProduct(ShopToolContext ctx, int id) async {
  final p = await ctx.products.getProduct(id);
  if (p == null) {
    throw AiToolError(
      'No product with id $id. Use search_products to get the right id.',
    );
  }
  if (p.isArchived) {
    throw AiToolError(
      '${p.name} (id $id) is archived and no longer in the catalogue.',
    );
  }
  return p;
}

Future<void> _checkName(
  ShopToolContext ctx,
  String name, {
  int? exceptId,
}) async {
  final key = name.trim().toLowerCase();
  final clash = (await ctx.products.getProducts()).where(
    (p) => p.id != exceptId && p.name.trim().toLowerCase() == key,
  );
  if (clash.isNotEmpty) {
    throw AiToolError(
      'A product called "${clash.first.name}" already exists '
      '(id ${clash.first.id}). Ask the user for a different name, or use '
      'update_product to change the existing one.',
    );
  }
}

Future<void> _checkBarcode(
  ShopToolContext ctx,
  String? code, {
  int? exceptId,
}) async {
  if (code == null) return;
  final other = await ctx.products.findByBarcode(code);
  if (other != null && other.id != exceptId) {
    throw AiToolError(
      'Barcode $code is already used by ${other.name} (id ${other.id}). '
      'Ask the user to check the barcode.',
    );
  }
}

/// Turns the repository's duplicate errors into messages the model can use.
Future<T> _saving<T>(Future<T> Function() save) async {
  try {
    return await save();
  } on DuplicateProductNameException catch (e) {
    throw AiToolError(
      'A product called "${e.name}" already exists. Ask the user for a '
      'different name.',
    );
  } on DuplicateBarcodeException catch (e) {
    throw AiToolError(
      'Barcode ${e.barcode} is already used by another product. Ask the '
      'user to check the barcode.',
    );
  }
}

/// The product fields add_product and update_product share, checked the
/// way the form checks them. Missing fields stay `null`.
class _Fields {
  final String? name;
  final ProductType? type;
  final double? sellingPrice;
  final double? costPrice;
  final String? unit;
  final double? taxRate;
  final String? hsnCode;
  final String? barcode;
  final double? lowStock;

  const _Fields({
    this.name,
    this.type,
    this.sellingPrice,
    this.costPrice,
    this.unit,
    this.taxRate,
    this.hsnCode,
    this.barcode,
    this.lowStock,
  });

  static _Fields read(Map<String, Object?> args) {
    double? price(String key, String what) {
      final v = args.optNum(key);
      if (v != null && v < 0) throw AiToolError('$what cannot be negative.');
      return v;
    }

    final tax = args.optNum('tax_rate');
    if (tax != null && !productGstRates.any((r) => _same(r, tax))) {
      throw AiToolError(
        'tax_rate must be one of ${productGstRates.map(formatQty).join(', ')} '
        '(GST %). Ask the user which rate applies.',
      );
    }
    final hsn = args.optString('hsn_code');
    if (hsn != null && !_validHsn(hsn)) {
      throw const AiToolError(
        'hsn_code must be 4 to 8 digits. Ask the user for the right code.',
      );
    }
    final low = args.optNum('low_stock_threshold');
    if (low != null && low < 0) {
      throw const AiToolError('low_stock_threshold cannot be negative.');
    }
    return _Fields(
      name: args.optText('name', _nameMax),
      type: _readType(args),
      sellingPrice: price('selling_price', 'selling_price'),
      costPrice: price('cost_price', 'cost_price'),
      unit: args.optText('unit', _unitMax),
      taxRate: tax == null
          ? null
          : productGstRates.firstWhere((r) => _same(r, tax)),
      hsnCode: hsn,
      barcode: args.optText('barcode', _barcodeMax),
      lowStock: low,
    );
  }
}

/// Parameters add_product and update_product share.
Map<String, Object?> _fieldProperties() => {
  'name': {
    'type': 'string',
    'description': 'Product name, at most $_nameMax characters.',
  },
  'type': {
    'type': 'string',
    'enum': _typeValues,
    'description':
        'stock: count units and deduct them on each sale. no_stock: sold '
        'without counting. service: work or time.',
  },
  'selling_price': {
    'type': 'number',
    'description': 'Price the customer pays for one unit.',
  },
  'cost_price': {
    'type': 'number',
    'description': 'What the shop pays for one unit.',
  },
  'unit': {
    'type': 'string',
    'description':
        'Stock products only, e.g. pcs, kg, m, l, box; at most '
        '$_unitMax characters.',
  },
  'tax_rate': {
    'type': 'number',
    'description': 'GST percent: 0, 5, 12, 18 or 28.',
  },
  'hsn_code': {
    'type': 'string',
    'description': 'HSN (goods) or SAC (services) code, 4 to 8 digits.',
  },
  'barcode': {
    'type': 'string',
    'description':
        'Barcode or EAN, at most $_barcodeMax characters; no other '
        'product may use it.',
  },
  'low_stock_threshold': {
    'type': 'number',
    'description':
        'Stock products only: warn when stock falls to this. Leave out '
        'to use the shop default.',
  },
};

// ------------------------------------------------------------ add

/// Adds a catalogue product like the Add product form.
class AddProductTool extends AiTool {
  final ShopToolContext ctx;
  const AddProductTool(this.ctx);

  @override
  AiToolKind get kind => AiToolKind.write;

  @override
  AiToolSpec get spec => AiToolSpec(
    name: 'add_product',
    description:
        'Adds a product to the catalogue. Required: name (no other '
        'product may have it), type, selling_price, cost_price, and for '
        'type stock also stock_qty (units in hand now). If any of these '
        'is missing, ask the user; never guess them. Only when the user '
        'says they do not know the cost price or the stock, pass 0. '
        'Optional: unit, tax_rate, hsn_code, barcode, '
        'low_stock_threshold. The user confirms before it is saved.',
    parameters: {
      'type': 'object',
      'properties': {
        ..._fieldProperties(),
        'stock_qty': {
          'type': 'number',
          'description': 'Type stock only: units in hand now (may be 0).',
        },
      },
      // Not marked required, so a missing field comes back as "ask the
      // user" instead of being made up.
    },
  );

  Future<ProductEntity> _plan(Map<String, Object?> args) async {
    final f = _Fields.read(args);
    final name =
        f.name ??
        (throw const AiToolError('Ask the user for the product name.'));
    final type =
        f.type ??
        (throw AiToolError(
          'Ask the user whether $name is a stock item (units are counted), '
          'a no-stock item, or a service.',
        ));
    final selling =
        f.sellingPrice ??
        (throw AiToolError('Ask the user for the selling price of $name.'));
    final cost =
        f.costPrice ??
        (throw AiToolError(
          'Ask the user for the cost price of $name (what the shop pays '
          'for one). Pass 0 only if they say they do not know.',
        ));
    final tracks = type == ProductType.stock;
    final stockQty = args.optNum('stock_qty');
    if (tracks) {
      if (stockQty == null) {
        throw AiToolError(
          'Ask the user how many $name they have in stock now (0 is fine).',
        );
      }
      if (stockQty < 0) {
        throw const AiToolError('stock_qty cannot be negative.');
      }
    } else if ((stockQty != null && stockQty != 0) ||
        f.unit != null ||
        f.lowStock != null) {
      throw AiToolError(
        '${type == ProductType.service ? 'A service' : 'A no-stock item'} '
        'has no stock, so leave out stock_qty, ${_stockOnlyFields.join(' and ')}.',
      );
    }
    await _checkName(ctx, name);
    await _checkBarcode(ctx, f.barcode);
    final now = ctx.now();
    return ProductEntity(
      name: name,
      type: type,
      costPrice: cost,
      sellingPrice: selling,
      unit: tracks ? f.unit : null,
      stockQty: tracks ? stockQty! : 0,
      lowStockThreshold: tracks ? f.lowStock : null,
      taxRate: f.taxRate ?? 0,
      hsnCode: f.hsnCode,
      barcode: f.barcode,
      createdAt: now,
      updatedAt: now,
    );
  }

  @override
  Future<AiPreview> preview(Map<String, Object?> args) async {
    final p = await _plan(args);
    final l = ctx.labels.product;
    final fmt = ctx.formatMoney;
    return AiPreview(
      title: l.addProduct,
      rows: [
        (l.name, p.name),
        (l.type, _typeLabel(l, p.type)),
        (l.sellingPrice, fmt(p.sellingPrice)),
        (l.costPrice, fmt(p.costPrice)),
        if (p.tracksStock) (l.stock, _qtyText(l, p.stockQty, p.unit)),
        if (p.unit != null) (l.unit, p.unit!),
        if (p.lowStockThreshold != null)
          (l.lowStockAlert, _qtyText(l, p.lowStockThreshold!, p.unit)),
        if (args.optNum('tax_rate') != null)
          (l.gstRate, _rateText(l, p.taxRate)),
        if (p.hsnCode != null) (l.hsnCode, p.hsnCode!),
        if (p.barcode != null) (l.barcode, p.barcode!),
      ],
      warning: p.sellingPrice < p.costPrice - 0.005
          ? l.sellingBelowCost(p.name)
          : null,
    );
  }

  @override
  Future<Object?> run(Map<String, Object?> args) async {
    final p = await _plan(args);
    final id = await _saving(() => ctx.products.addProduct(p));
    final saved = await ctx.products.getProduct(id);
    return {'added': true, 'product': _productJson(saved ?? p)};
  }
}

// ------------------------------------------------------------ update

/// One field that changes, for the preview.
class _Diff {
  final String label;
  final String from;
  final String to;
  const _Diff(this.label, this.from, this.to);
}

/// Edits a product like the Edit product form (stock goes through
/// adjust_stock).
class UpdateProductTool extends AiTool {
  final ShopToolContext ctx;
  const UpdateProductTool(this.ctx);

  static const List<String> _clearable = [
    'unit',
    'hsn_code',
    'barcode',
    'low_stock_threshold',
  ];

  @override
  AiToolKind get kind => AiToolKind.write;

  @override
  AiToolSpec get spec => AiToolSpec(
    name: 'update_product',
    description:
        'Changes a product: pass product_id (from search_products) and '
        'only the fields the user wants changed. Use clear to remove a '
        'unit, hsn_code, barcode or low_stock_threshold. Names and '
        'barcodes must stay unique. Use adjust_stock for stock counts. '
        'Never fill in a value the user did not give; ask instead. The '
        'user confirms before it is saved.',
    parameters: {
      'type': 'object',
      'properties': {
        'product_id': {
          'type': 'integer',
          'description': 'From search_products.',
        },
        ..._fieldProperties(),
        'clear': {
          'type': 'array',
          'description': 'Fields to empty.',
          'items': {'type': 'string', 'enum': _clearable},
        },
      },
      'required': ['product_id'],
    },
  );

  List<String> _clearList(Map<String, Object?> args) {
    final v = args['clear'];
    if (v == null) return const [];
    final list = v is List ? v : [v];
    final out = <String>[];
    for (final e in list) {
      final key = e?.toString().trim().toLowerCase() ?? '';
      if (key.isEmpty) continue;
      if (!_clearable.contains(key)) {
        throw AiToolError('clear can only hold ${_clearable.join(', ')}.');
      }
      out.add(key);
    }
    return out;
  }

  Future<(ProductEntity, ProductEntity, List<_Diff>)> _plan(
    Map<String, Object?> args,
  ) async {
    final old = await _activeProduct(ctx, _productId(args));
    final f = _Fields.read(args);
    final clear = _clearList(args);
    for (final key in clear) {
      if (args.optString(key) != null) {
        throw AiToolError('$key is both set and cleared; pick one.');
      }
    }
    final type = f.type ?? old.type;
    final tracks = type == ProductType.stock;
    if (!tracks && (f.unit != null || f.lowStock != null)) {
      throw AiToolError(
        '${old.name} does not track stock, so it has no '
        '${_stockOnlyFields.join(' or ')}.',
      );
    }
    final name = f.name ?? old.name;
    if (name.trim().toLowerCase() != old.name.trim().toLowerCase()) {
      await _checkName(ctx, name, exceptId: old.id);
    }
    final barcode = clear.contains('barcode') ? null : f.barcode ?? old.barcode;
    if (barcode != null && barcode != old.barcode) {
      await _checkBarcode(ctx, barcode, exceptId: old.id);
    }
    final next = old.copyWith(
      name: name,
      type: type,
      sellingPrice: f.sellingPrice,
      costPrice: f.costPrice,
      unit: clear.contains('unit') ? null : f.unit ?? old.unit,
      taxRate: f.taxRate,
      hsnCode: clear.contains('hsn_code') ? null : f.hsnCode ?? old.hsnCode,
      barcode: barcode,
      lowStockThreshold: clear.contains('low_stock_threshold')
          ? null
          : f.lowStock ?? old.lowStockThreshold,
      updatedAt: ctx.now(),
    );

    final l = ctx.labels.product;
    final fmt = ctx.formatMoney;
    String text(String? v) => v == null || v.trim().isEmpty ? l.none : v;
    String qtyOrNone(double? v) => v == null ? l.none : formatQty(v);
    final diffs = <_Diff>[
      if (next.name != old.name) _Diff(l.name, old.name, next.name),
      if (next.type != old.type)
        _Diff(l.type, _typeLabel(l, old.type), _typeLabel(l, next.type)),
      if (!_same(next.sellingPrice, old.sellingPrice))
        _Diff(l.sellingPrice, fmt(old.sellingPrice), fmt(next.sellingPrice)),
      if (!_same(next.costPrice, old.costPrice))
        _Diff(l.costPrice, fmt(old.costPrice), fmt(next.costPrice)),
      if (next.unit != old.unit) _Diff(l.unit, text(old.unit), text(next.unit)),
      if (!_same(next.taxRate, old.taxRate))
        _Diff(l.gstRate, _rateText(l, old.taxRate), _rateText(l, next.taxRate)),
      if (next.hsnCode != old.hsnCode)
        _Diff(l.hsnCode, text(old.hsnCode), text(next.hsnCode)),
      if (next.barcode != old.barcode)
        _Diff(l.barcode, text(old.barcode), text(next.barcode)),
      if (next.lowStockThreshold != old.lowStockThreshold)
        _Diff(
          l.lowStockAlert,
          qtyOrNone(old.lowStockThreshold),
          qtyOrNone(next.lowStockThreshold),
        ),
    ];
    if (diffs.isEmpty) {
      throw AiToolError(
        'Nothing changes: ${old.name} already has these values. Ask the '
        'user what they want to change.',
      );
    }
    return (old, next, diffs);
  }

  @override
  Future<AiPreview> preview(Map<String, Object?> args) async {
    final (old, next, diffs) = await _plan(args);
    final l = ctx.labels.product;
    final pricesChanged =
        !_same(next.sellingPrice, old.sellingPrice) ||
        !_same(next.costPrice, old.costPrice);
    return AiPreview(
      title: l.editProduct,
      rows: [
        (l.product, old.name),
        for (final d in diffs) (d.label, l.fromTo(d.from, d.to)),
      ],
      warning: pricesChanged && next.sellingPrice < next.costPrice - 0.005
          ? l.sellingBelowCost(next.name)
          : null,
    );
  }

  @override
  Future<Object?> run(Map<String, Object?> args) async {
    final (_, next, diffs) = await _plan(args);
    await _saving(() => ctx.products.updateProduct(next));
    final saved = await ctx.products.getProduct(next.id!);
    return {
      'updated': true,
      'changed_fields': diffs.length,
      'product': _productJson(saved ?? next),
    };
  }
}

// ------------------------------------------------------------ stock

/// Stock in or out, or a new count, like the stock stepper of the form.
class AdjustStockTool extends AiTool {
  final ShopToolContext ctx;
  const AdjustStockTool(this.ctx);

  @override
  AiToolKind get kind => AiToolKind.write;

  @override
  AiToolSpec get spec => const AiToolSpec(
    name: 'adjust_stock',
    description:
        'Changes the stock of a product that tracks stock. Pass '
        'product_id (from search_products) and exactly one of: change '
        '(units added, or removed when negative) or set_to (the new '
        'count after a stock check). If the user did not say how many, '
        'ask; never guess. reason is optional. Services and no-stock '
        'items have no stock. The user confirms first.',
    parameters: {
      'type': 'object',
      'properties': {
        'product_id': {
          'type': 'integer',
          'description': 'From search_products.',
        },
        'change': {
          'type': 'number',
          'description': 'Units to add (positive) or remove (negative).',
        },
        'set_to': {'type': 'number', 'description': 'The new stock count.'},
        'reason': {
          'type': 'string',
          'description': 'Why, e.g. new delivery, damaged, stock check.',
        },
      },
      'required': ['product_id'],
    },
  );

  Future<(ProductEntity, double, String?)> _plan(
    Map<String, Object?> args,
  ) async {
    final p = await _activeProduct(ctx, _productId(args));
    if (!p.tracksStock) {
      throw AiToolError(
        '${p.name} does not track stock '
        '(${p.type == ProductType.service ? 'it is a service' : 'it is a no-stock item'}), '
        'so it has no stock to change.',
      );
    }
    final change = args.optNum('change');
    final setTo = args.optNum('set_to');
    if (change == null && setTo == null) {
      throw AiToolError(
        'Ask the user how many ${p.name} to add or remove, or what the new '
        'stock count is.',
      );
    }
    if (change != null && setTo != null) {
      throw const AiToolError('Pass either change or set_to, not both.');
    }
    if (setTo != null && setTo < 0) {
      throw const AiToolError(
        'set_to cannot be negative. Use change to take stock out.',
      );
    }
    final next = setTo ?? p.stockQty + change!;
    if ((next - p.stockQty).abs() <= stockEpsilon) {
      throw AiToolError(
        'Nothing changes: ${p.name} already has ${formatQty(p.stockQty)} '
        'in stock.',
      );
    }
    return (p, next, args.optString('reason'));
  }

  @override
  Future<AiPreview> preview(Map<String, Object?> args) async {
    final (p, next, reason) = await _plan(args);
    final l = ctx.labels.product;
    final delta = next - p.stockQty;
    final sign = delta > 0 ? '+' : '−';
    return AiPreview(
      title: l.adjustStock,
      rows: [
        (l.product, p.name),
        (l.change, '$sign${_qtyText(l, delta.abs(), p.unit)}'),
        (l.stock, l.fromTo(formatQty(p.stockQty), _qtyText(l, next, p.unit))),
        if (reason != null) (l.reason, reason),
      ],
      warning: next < -stockEpsilon ? l.stockBelowZero(p.name) : null,
    );
  }

  @override
  Future<Object?> run(Map<String, Object?> args) async {
    final (p, next, reason) = await _plan(args);
    final delta = next - p.stockQty;
    await ctx.products.adjustStock(p.id!, delta);
    final saved = await ctx.products.getProduct(p.id!);
    final now = saved?.stockQty ?? next;
    return {
      'product_id': p.id,
      'name': p.name,
      'old_stock': qty(p.stockQty),
      'change': qty(delta),
      'new_stock': qty(now),
      if (now < -stockEpsilon) 'below_zero': true,
      'reason': ?reason,
    };
  }
}

// ------------------------------------------------------------ archive

enum _Removal { archive, delete, deleteOrArchive }

/// Deletes a product like the form's Delete button: used ones are
/// archived so past sales and purchases keep them.
class ArchiveProductTool extends AiTool {
  final ShopToolContext ctx;
  const ArchiveProductTool(this.ctx);

  @override
  AiToolKind get kind => AiToolKind.write;

  @override
  AiToolSpec get spec => const AiToolSpec(
    name: 'archive_product',
    description:
        'Removes a product from the catalogue. Pass product_id (from '
        'search_products). A product used in past sales or purchases is '
        'archived (hidden, records keep it); one never used is deleted. '
        'The user confirms first.',
    parameters: {
      'type': 'object',
      'properties': {
        'product_id': {
          'type': 'integer',
          'description': 'From search_products.',
        },
      },
      'required': ['product_id'],
    },
  );

  Future<(ProductEntity, _Removal)> _plan(Map<String, Object?> args) async {
    final p = await _activeProduct(ctx, _productId(args));
    final sold = (await ctx.sales.getAllSales()).any(
      (s) => s.items.any((i) => i.productId == p.id),
    );
    if (sold) return (p, _Removal.archive);
    final purchases = ctx.purchases;
    if (purchases == null) return (p, _Removal.deleteOrArchive);
    final bought = (await purchases.getPurchases()).any(
      (b) => b.items.any((i) => i.productId == p.id),
    );
    return (p, bought ? _Removal.archive : _Removal.delete);
  }

  @override
  Future<AiPreview> preview(Map<String, Object?> args) async {
    final (p, removal) = await _plan(args);
    final l = ctx.labels.product;
    return AiPreview(
      title: removal == _Removal.archive ? l.archiveProduct : l.deleteProduct,
      rows: [
        (l.product, p.name),
        if (p.tracksStock) (l.stock, _qtyText(l, p.stockQty, p.unit)),
        (
          l.whatHappens,
          switch (removal) {
            _Removal.archive => l.willArchive,
            _Removal.delete => l.willDelete,
            _Removal.deleteOrArchive => l.willDeleteOrArchive,
          },
        ),
      ],
    );
  }

  @override
  Future<Object?> run(Map<String, Object?> args) async {
    final (p, _) = await _plan(args);
    final deleted = await ctx.products.deleteProduct(p.id!);
    return {
      'product_id': p.id,
      'name': p.name,
      'result': deleted ? 'deleted' : 'archived',
    };
  }
}

// ------------------------------------------------------------ bulk prices

class _PriceChange {
  final ProductEntity product;
  final double from;
  final double to;
  const _PriceChange(this.product, this.from, this.to);
}

class _BulkPlan {
  final bool selling;
  final double? percent;
  final double? amount;
  final double? roundTo;
  final List<_PriceChange> changes;
  const _BulkPlan({
    required this.selling,
    required this.percent,
    required this.amount,
    required this.roundTo,
    required this.changes,
  });
}

/// Raises or lowers the selling or cost price of several products.
class BulkUpdatePricesTool extends AiTool {
  final ShopToolContext ctx;
  const BulkUpdatePricesTool(this.ctx);

  /// Product rows the preview lists before "+N more".
  static const int previewRows = 10;

  static const List<String> _fields = ['selling_price', 'cost_price'];

  @override
  AiToolKind get kind => AiToolKind.write;

  @override
  AiToolSpec get spec => const AiToolSpec(
    name: 'bulk_update_prices',
    description:
        'Changes the selling or cost price of several products at once. '
        'Choose products with product_ids (from search_products), '
        'name_contains, or both (then a product must match both), or '
        'all_products=true for the whole catalogue (alone, without '
        'product_ids or name_contains). If the user says all products, '
        'pass all_products=true. field '
        'says which price. Give exactly one of percent (e.g. 10 or -5) '
        'or amount (money added, negative to lower). round_to rounds '
        'each new price to the nearest multiple (e.g. 1 or 10). If the '
        'user did not say which price, which products or how much, ask; '
        'never guess. The user sees every change and confirms first.',
    parameters: {
      'type': 'object',
      'properties': {
        'product_ids': {
          'type': 'array',
          'items': {'type': 'integer'},
          'description': 'Products to change.',
        },
        'name_contains': {
          'type': 'string',
          'description': 'Change products whose name contains this text.',
        },
        'all_products': {
          'type': 'boolean',
          'description':
              'true to change every product in the catalogue (archived '
              'ones excepted).',
        },
        'field': {
          'type': 'string',
          'enum': _fields,
          'description': 'Which price to change.',
        },
        'percent': {
          'type': 'number',
          'description': 'Percent change, e.g. 10 or -5.',
        },
        'amount': {
          'type': 'number',
          'description': 'Money added to each price; negative lowers it.',
        },
        'round_to': {
          'type': 'number',
          'description': 'Round new prices to a multiple of this.',
        },
      },
      'required': ['field'],
    },
  );

  List<int> _ids(Map<String, Object?> args) {
    final v = args['product_ids'];
    if (v == null) return const [];
    final list = v is List ? v : [v];
    return [
      for (final e in list)
        {'id': e}.optInt('id') ??
            (throw const AiToolError('product_ids must be whole numbers.')),
    ];
  }

  Future<_BulkPlan> _plan(Map<String, Object?> args) async {
    final ids = _ids(args);
    final contains = args.optString('name_contains');
    final everything = args.optFlag('all_products');
    if (everything && (ids.isNotEmpty || contains != null)) {
      throw const AiToolError(
        'Pass all_products=true alone, or product_ids and/or name_contains, '
        'not both.',
      );
    }
    if (!everything && ids.isEmpty && contains == null) {
      throw const AiToolError(
        'Ask the user which products to change (pass product_ids, '
        'name_contains, or all_products=true).',
      );
    }
    if (args.optString('field') == null) {
      throw const AiToolError(
        'Ask the user whether to change the selling price or the cost price.',
      );
    }
    final selling = args.optEnum('field', _fields) == 'selling_price';
    final percent = args.optNum('percent');
    final amount = args.optNum('amount');
    if (percent == null && amount == null) {
      throw const AiToolError(
        'Ask the user how much to change the prices by (a percent or an '
        'amount).',
      );
    }
    if (percent != null && amount != null) {
      throw const AiToolError('Pass either percent or amount, not both.');
    }
    if ((percent ?? amount!) == 0) {
      throw const AiToolError('A change of 0 changes nothing.');
    }
    final roundTo = args.optNum('round_to');
    if (roundTo != null && roundTo <= 0) {
      throw const AiToolError('round_to must be more than 0.');
    }

    final all = await ctx.products.getProducts();
    var picked = all;
    if (ids.isNotEmpty) {
      final byId = {for (final p in all) p.id: p};
      final missing = ids.where((id) => !byId.containsKey(id)).toList();
      if (missing.isNotEmpty) {
        throw AiToolError(
          'No product with id ${missing.join(', ')} in the catalogue. Use '
          'search_products to get the right ids.',
        );
      }
      final wanted = ids.toSet();
      picked = all.where((p) => wanted.contains(p.id)).toList();
    }
    if (contains != null) {
      final q = contains.toLowerCase();
      picked = picked.where((p) => p.name.toLowerCase().contains(q)).toList();
    }
    if (picked.isEmpty) {
      throw AiToolError(
        'No products match${contains == null ? '' : ' "$contains"'}. Ask '
        'the user which products they mean.',
      );
    }

    final changes = <_PriceChange>[];
    for (final p in picked) {
      final from = selling ? p.sellingPrice : p.costPrice;
      var to = percent != null ? from * (1 + percent / 100) : from + amount!;
      if (roundTo != null) to = (to / roundTo).round() * roundTo;
      to = _roundMoney(to);
      if (to < 0) {
        throw AiToolError(
          'That takes the price of ${p.name} below zero. Ask the user for a '
          'smaller change.',
        );
      }
      if (!_same(from, to)) changes.add(_PriceChange(p, from, to));
    }
    if (changes.isEmpty) {
      throw const AiToolError(
        'Nothing changes: after rounding every price stays the same.',
      );
    }
    return _BulkPlan(
      selling: selling,
      percent: percent,
      amount: amount,
      roundTo: roundTo,
      changes: changes,
    );
  }

  @override
  Future<AiPreview> preview(Map<String, Object?> args) async {
    final plan = await _plan(args);
    final l = ctx.labels.product;
    final fmt = ctx.formatMoney;
    final String change;
    if (plan.percent != null) {
      final pct = plan.percent!;
      change = l.percent('${pct > 0 ? '+' : '−'}${formatQty(pct.abs())}');
    } else {
      final a = plan.amount!;
      change = '${a > 0 ? '+' : '−'}${fmt(a.abs())}';
    }
    final rest = plan.changes.length - previewRows;
    final belowCost = plan.changes.where((c) {
      final sell = plan.selling ? c.to : c.product.sellingPrice;
      final cost = plan.selling ? c.product.costPrice : c.to;
      return sell < cost - 0.005;
    });
    return AiPreview(
      title: l.changePrices,
      rows: [
        (l.price, plan.selling ? l.sellingPrice : l.costPrice),
        (l.change, change),
        if (plan.roundTo != null) (l.roundTo, fmt(plan.roundTo!)),
        (l.products, '${plan.changes.length}'),
        for (final c in plan.changes.take(previewRows))
          (c.product.name, l.fromTo(fmt(c.from), fmt(c.to))),
        if (rest > 0) (l.moreProducts(rest), ''),
      ],
      warning: belowCost.isEmpty
          ? null
          : l.sellingBelowCost(belowCost.first.product.name),
    );
  }

  @override
  Future<Object?> run(Map<String, Object?> args) async {
    final plan = await _plan(args);
    final done = <_PriceChange>[];
    final failed = <String>[];
    for (final c in plan.changes) {
      final next = plan.selling
          ? c.product.copyWith(sellingPrice: c.to, updatedAt: ctx.now())
          : c.product.copyWith(costPrice: c.to, updatedAt: ctx.now());
      try {
        await ctx.products.updateProduct(next);
        done.add(c);
      } on DuplicateProductNameException {
        failed.add(c.product.name);
      } on DuplicateBarcodeException {
        failed.add(c.product.name);
      }
    }
    return {
      'field': plan.selling ? 'selling_price' : 'cost_price',
      'updated': done.length,
      'products': [
        for (final c in done.take(maxListItems))
          {
            'id': c.product.id,
            'name': c.product.name,
            'old': money(c.from),
            'new': money(c.to),
          },
      ],
      if (failed.isNotEmpty) 'not_updated': failed,
    };
  }
}
