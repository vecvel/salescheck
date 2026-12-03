/// Words the confirmation cards and files of the Products and stock tools (add, edit, stock in/out, archive, bulk price change).
/// English defaults; the app passes translated ones (see ShopToolLabels).
class ProductToolLabels {
  // Titles.
  final String addProduct;
  final String editProduct;
  final String adjustStock;
  final String archiveProduct;
  final String deleteProduct;
  final String changePrices;

  // Row labels.
  final String product;
  final String name;
  final String type;
  final String sellingPrice;
  final String costPrice;
  final String unit;
  final String gstRate;
  final String hsnCode;
  final String barcode;
  final String lowStockAlert;
  final String stock;
  final String change;
  final String reason;
  final String price;
  final String roundTo;
  final String products;
  final String whatHappens;

  // Values.
  final String typeStock;
  final String typeNonStock;
  final String typeService;

  /// Shown for a field that is cleared or empty.
  final String none;

  /// The product is used in past sales or purchases: it is hidden, records
  /// keep it.
  final String willArchive;

  /// Never used anywhere: deleted for good.
  final String willDelete;

  /// No sales use it, but purchases could not be checked.
  final String willDeleteOrArchive;

  /// An old value and the new one, e.g. "₹10.00 → ₹12.00".
  final String Function(String from, String to) fromTo;

  /// A GST rate, e.g. "18%". [rate] is the formatted number.
  final String Function(String rate) percent;

  /// A quantity with its unit, e.g. "12 pcs".
  final String Function(String qty, String unit) qtyWithUnit;

  /// Warning: the stock change leaves the product below zero.
  final String Function(String product) stockBelowZero;

  /// Warning: the product sells for less than it costs.
  final String Function(String product) sellingBelowCost;

  /// Last row of a capped list, e.g. "+4 more".
  final String Function(int count) moreProducts;

  const ProductToolLabels({
    this.addProduct = 'Add product',
    this.editProduct = 'Edit product',
    this.adjustStock = 'Adjust stock',
    this.archiveProduct = 'Archive product',
    this.deleteProduct = 'Delete product',
    this.changePrices = 'Change prices',
    this.product = 'Product',
    this.name = 'Name',
    this.type = 'Type',
    this.sellingPrice = 'Selling price',
    this.costPrice = 'Cost price',
    this.unit = 'Unit',
    this.gstRate = 'GST rate',
    this.hsnCode = 'HSN/SAC code',
    this.barcode = 'Barcode',
    this.lowStockAlert = 'Low-stock alert at',
    this.stock = 'Stock',
    this.change = 'Change',
    this.reason = 'Reason',
    this.price = 'Price',
    this.roundTo = 'Round to',
    this.products = 'Products',
    this.whatHappens = 'What happens',
    this.typeStock = 'Track stock',
    this.typeNonStock = 'No stock',
    this.typeService = 'Service',
    this.none = 'None',
    this.willArchive =
        'Archived: hidden from the catalogue, past records keep it',
    this.willDelete = 'Deleted for good (never used in a sale or purchase)',
    this.willDeleteOrArchive =
        'Deleted, or archived if a purchase uses it',
    this.fromTo = _fromTo,
    this.percent = _percent,
    this.qtyWithUnit = _qtyWithUnit,
    this.stockBelowZero = _stockBelowZero,
    this.sellingBelowCost = _sellingBelowCost,
    this.moreProducts = _moreProducts,
  });
}

String _fromTo(String from, String to) => '$from → $to';

String _percent(String rate) => '$rate%';

String _qtyWithUnit(String qty, String unit) => '$qty $unit';

String _stockBelowZero(String product) => '$product will go below zero';

String _sellingBelowCost(String product) =>
    '$product sells for less than it costs';

String _moreProducts(int count) => '+$count more';
