import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import '../../../core/theme/app_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../core/theme/colors.dart';
import '../../../../core/theme/app_toast.dart';
import '../../../../domain/entities/sale_entity.dart';
import '../../../../core/di/injection.dart';
import '../../../core/layout/adaptive.dart';
import '../../../core/network/preference_service.dart';
import '../../../core/utils/currency_utils.dart';
import '../../../core/utils/image_utils.dart';
import '../../../core/utils/avatar_utils.dart';
import '../../../core/utils/invoice_pdf.dart';
import '../../../core/utils/phone_utils.dart';
import '../../../domain/entities/customer.dart';
import '../../../domain/entities/payment.dart';
import '../../../domain/entities/product_entity.dart' show stockEpsilon;
import '../../../domain/repositories/payment_repository.dart';
import '../../../domain/repositories/sales_repository.dart';
import '../../../domain/services/stock_service.dart';
import '../bloc/sales_bloc.dart';
import '../../common/bottom_dock.dart';
import '../../customers/customer_picker_sheet.dart';
import '../widgets/product_picker_sheet.dart';
import '../widgets/sale_item_sheet.dart';
import '../../customers/credit/credit_allocation.dart';
import '../../../../presentation/sales/bloc/customer_bloc.dart';
import '../../../../l10n/gen_l10n/app_localizations.dart';
// ─────────────────────────────────────────────────────────────────────────────
//  Page
// ─────────────────────────────────────────────────────────────────────────────

class AddEditSalePage extends StatefulWidget {
  final SaleEntity? sale;
  const AddEditSalePage({super.key, this.sale});

  @override
  State<AddEditSalePage> createState() => _AddEditSalePageState();
}

class _AddEditSalePageState extends State<AddEditSalePage> {
  final ImagePicker _picker = ImagePicker();
  List<String> _imagePaths = [];

  late PageController _pageController;
  int _currentStep = 0;

  late TextEditingController _productNameController;
  late TextEditingController _buyingPriceController;
  late TextEditingController _sellingPriceController;
  late TextEditingController _discountedPriceController;
  late TextEditingController _discountController;
  late TextEditingController _customerNameController;
  late TextEditingController _customerPhoneController;
  late TextEditingController _countryCodeController;
  late TextEditingController _notesController;

  /// The sale's customer (`customers.id`); null for a walk-in sale. The
  /// name / phone controllers hold that customer's snapshot for the sale.
  int? _customerId;

  String _paymentType = 'cash';
  String _status = 'paid';

  // ── Part payments (pay later) ──────────────────────────────────────────
  /// "Paid now" of a new pay-later sale, saved as its initial payment.
  late TextEditingController _paidNowController;
  String _paidNowMethod = PaymentMethod.cash;

  /// Line items in items mode. Empty = simple mode: one hand-typed line held
  /// by the product name / cost / selling price fields.
  List<SaleItemEntity> _items = [];

  /// Latest stock check per product id (items mode only).
  Map<int, StockIssue> _issues = {};
  int _stockGen = 0;

  /// Products already warned about going below zero (warn once).
  final Set<int> _warnedNegative = {};

  /// What the sale being edited took before, per product id.
  Map<int, double> _previousDemand = const {};

  bool _busy = false;
  bool _usedItemsMode = false;

  /// Wide tablets show every section at once (no step pager).
  bool _twoPane = false;

  bool get _isEditing => widget.sale != null;
  bool get _itemsMode => _items.isNotEmpty;

  double get _buyingPrice =>
      double.tryParse(_buyingPriceController.text) ?? 0;
  double get _finalPrice =>
      double.tryParse(_discountedPriceController.text) ?? 0;
  double get _sellingPrice =>
      double.tryParse(_sellingPriceController.text) ?? 0;
  double get _discountPercent =>
      double.tryParse(_discountController.text) ?? 0;
  double get _itemsSubtotal =>
      _items.fold(0.0, (sum, item) => sum + item.lineTotal);
  double get _itemsCost => _items.fold(0.0, (sum, item) => sum + item.lineCost);

  /// Amount the sale discount applies to: the selling price in simple mode,
  /// the lines' subtotal in items mode.
  double get _baseSubtotal => _itemsMode ? _itemsSubtotal : _sellingPrice;
  double get _totalCost => _itemsMode ? _itemsCost : _buyingPrice;
  double get _profitAmount => _finalPrice - _totalCost;
  double get _profitPercent =>
      _totalCost > 0 ? (_profitAmount / _totalCost) * 100 : 0;
  bool get _isProfit => _profitAmount >= 0;
  bool get _showProfitLoss => _totalCost > 0 && _finalPrice > 0;

  /// A line simple mode can show: hand-typed, qty 1, no line discount.
  static bool _isSimpleLine(SaleItemEntity line) =>
      line.isManual &&
      line.productId == null &&
      (line.quantity - 1).abs() < stockEpsilon &&
      line.discountPercent.abs() < stockEpsilon;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();

    final sale = widget.sale;
    if (sale != null) {
      final lines = sale.effectiveItems;
      if (!(lines.length == 1 && _isSimpleLine(lines.first))) {
        _items = List.of(lines);
        _usedItemsMode = true;
      }
      _previousDemand = StockService.demandOf(sale.items);
    }

    _productNameController =
        TextEditingController(text: widget.sale?.productName);
    // Whole numbers show without ".0" (9600, not 9600.0).
    String amount(double? v) => v == null ? '' : formatAmountInput(v);
    final discount = widget.sale?.discount ?? 0;
    _buyingPriceController =
        TextEditingController(text: amount(widget.sale?.buyingPrice));
    _sellingPriceController =
        TextEditingController(text: amount(widget.sale?.sellingPrice));
    _discountedPriceController =
        TextEditingController(text: amount(widget.sale?.discountedPrice));
    _discountController = TextEditingController(
        text: discount == discount.roundToDouble()
            ? discount.toStringAsFixed(0)
            : discount.toString());
    _customerNameController =
        TextEditingController(text: widget.sale?.customerName);
    _customerPhoneController =
        TextEditingController(text: widget.sale?.customerPhone);
    _countryCodeController =
        TextEditingController(text: widget.sale?.countryCode ?? '+91');
    _notesController = TextEditingController(text: widget.sale?.notes);
    _customerId = widget.sale?.customerId;
    _paidNowController = TextEditingController();

    if (widget.sale != null) {
      _paymentType = widget.sale!.paymentType;
      _status = widget.sale!.status;
      if (widget.sale!.images != null) {
        _imagePaths = List.from(widget.sale!.images!);
      }
    }
    if (_itemsMode) _refreshStock();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final twoPane = Adaptive.isTwoPane(context);
    if (twoPane == _twoPane) return;
    // Switching layouts (iPad rotation, split view) starts at the first step.
    _currentStep = 0;
    if (!twoPane) {
      // The pager was not shown in two panes; give it a fresh controller.
      _pageController.dispose();
      _pageController = PageController(keepPage: false);
    }
    _twoPane = twoPane;
  }

  @override
  void dispose() {
    _pageController.dispose();
    _productNameController.dispose();
    _buyingPriceController.dispose();
    _sellingPriceController.dispose();
    _discountedPriceController.dispose();
    _discountController.dispose();
    _customerNameController.dispose();
    _customerPhoneController.dispose();
    _countryCodeController.dispose();
    _notesController.dispose();
    _paidNowController.dispose();
    super.dispose();
  }

  // ── Price logic ────────────────────────────────────────────────────────────

  void _handlePriceChange(String field, String value) {
    double selling =
        field == 'sellingPrice' ? (double.tryParse(value) ?? 0) : _baseSubtotal;
    double discounted = field == 'discountedPrice'
        ? (double.tryParse(value) ?? 0)
        : _finalPrice;
    double discPercent = field == 'discount'
        ? (double.tryParse(value) ?? 0)
        : (double.tryParse(_discountController.text) ?? 0);

    if (field == 'sellingPrice') {
      if (selling > 0) {
        final calcFinal = selling - (selling * discPercent) / 100;
        _discountedPriceController.text =
            calcFinal == calcFinal.roundToDouble()
                ? calcFinal.toStringAsFixed(0)
                : calcFinal.toStringAsFixed(2);
      } else {
        _discountedPriceController.text = '';
      }
    } else if (field == 'discount') {
      if (selling > 0) {
        final calcFinal = selling - (selling * discPercent) / 100;
        _discountedPriceController.text =
            calcFinal == calcFinal.roundToDouble()
                ? calcFinal.toStringAsFixed(0)
                : calcFinal.toStringAsFixed(2);
      }
    } else if (field == 'discountedPrice') {
      if (selling > 0) {
        final calcDisc = (((selling - discounted) / selling) * 100);
        final clampedDisc = calcDisc < 0 ? 0.0 : calcDisc;
        _discountController.text =
            clampedDisc == clampedDisc.roundToDouble()
                ? clampedDisc.toStringAsFixed(0)
                : clampedDisc.toStringAsFixed(1);
      }
    }
    setState(() {});
  }

  /// Recomputes the final price from the base amount and the discount %.
  void _syncFinalPrice() {
    final base = _baseSubtotal;
    if (base > 0) {
      _discountedPriceController.text =
          formatAmountInput(base - (base * _discountPercent) / 100);
    } else {
      _discountedPriceController.text = _itemsMode ? '0' : '';
    }
  }

  // ── Line items ─────────────────────────────────────────────────────────────

  bool get _simpleHasInput =>
      _productNameController.text.trim().isNotEmpty ||
      _buyingPriceController.text.trim().isNotEmpty ||
      _sellingPriceController.text.trim().isNotEmpty;

  SaleItemEntity get _simpleLine => SaleItemEntity.manual(
        name: _productNameController.text.trim(),
        cost: _buyingPrice,
        price: _sellingPrice,
      );

  /// The sale's lines as they will be saved.
  List<SaleItemEntity> _currentItems() =>
      _itemsMode ? List.of(_items) : [_simpleLine];

  /// Applies a new list of lines. One plain manual line goes back to simple
  /// mode; no lines at all leaves an empty simple form.
  void _setItems(List<SaleItemEntity> items) {
    setState(() {
      if (items.isEmpty) {
        _items = [];
        _productNameController.text = '';
        _buyingPriceController.text = '';
        _sellingPriceController.text = '';
      } else if (items.length == 1 && _isSimpleLine(items.first)) {
        final line = items.first;
        _items = [];
        _productNameController.text = line.name;
        _buyingPriceController.text = formatAmountInput(line.unitCost);
        _sellingPriceController.text = formatAmountInput(line.unitPrice);
      } else {
        _items = List.of(items);
        _usedItemsMode = true;
      }
      _syncFinalPrice();
    });
    _refreshStock();
  }

  /// Lines to add new ones to. In simple mode the typed line is kept (it must
  /// be valid) unless nothing was typed. Null when validation failed.
  List<SaleItemEntity>? _baseLinesForAdding() {
    if (_itemsMode) return List.of(_items);
    if (!_simpleHasInput) return [];
    if (!_validateStep(0)) return null;
    return [_simpleLine];
  }

  Future<void> _addFromProducts() async {
    final base = _baseLinesForAdding();
    if (base == null) return;
    final picked = await showProductPickerSheet(
      context,
      inSale: StockService.demandOf(base),
      previouslyTaken: _previousDemand,
    );
    if (!mounted || picked == null || picked.isEmpty) return;
    final lines = List.of(base);
    for (final item in picked) {
      final index = item.productId == null
          ? -1
          : lines.indexWhere((l) => l.productId == item.productId);
      if (index >= 0) {
        // Take the picked item's type so the line follows the product's
        // current type (it may have changed since the line was added).
        lines[index] = lines[index].copyWith(
          itemType: item.itemType,
          quantity: lines[index].quantity + item.quantity,
        );
      } else {
        lines.add(item);
      }
    }
    _setItems(lines);
  }

  Future<void> _addManualItem() async {
    final base = _baseLinesForAdding();
    if (base == null) return;
    final result = await showSaleItemSheet(context);
    final item = result?.item;
    if (!mounted || item == null) return;
    _setItems([...base, item]);
  }

  Future<void> _openLine(int index) async {
    final line = _items[index];
    final productId = line.productId;
    var otherQty = 0.0;
    if (productId != null) {
      for (var i = 0; i < _items.length; i++) {
        if (i != index && _items[i].productId == productId) {
          otherQty += _items[i].quantity;
        }
      }
    }
    final result = await showSaleItemSheet(
      context,
      item: line,
      stock: productId == null ? null : _issues[productId],
      otherQty: otherQty,
    );
    if (!mounted || result == null || index >= _items.length) return;
    final lines = List.of(_items);
    if (result.removed) {
      lines.removeAt(index);
    } else {
      lines[index] = result.item!;
    }
    _setItems(lines);
  }

  // ── Stock checks ───────────────────────────────────────────────────────────

  Future<List<StockIssue>> _checkStock(List<SaleItemEntity> items) async {
    if (!items.any((i) => i.linksProduct)) return const [];
    return sl<StockService>().checkSale(
      items,
      sl<PreferenceService>().getStockSettings(),
      excludeSaleId: widget.sale?.id,
    );
  }

  static Map<int, StockIssue> _issueMap(Iterable<StockIssue> issues) => {
        for (final issue in issues)
          if (issue.product.id != null) issue.product.id!: issue,
      };

  /// Refreshes the stock chips shown on the lines.
  Future<void> _refreshStock() async {
    final gen = ++_stockGen;
    final items = _items;
    if (!items.any((i) => i.linksProduct)) {
      if (_issues.isNotEmpty) setState(() => _issues = {});
      return;
    }
    try {
      final issues = await _checkStock(items);
      if (!mounted || gen != _stockGen) return;
      setState(() => _issues = _issueMap(issues));
    } catch (_) {
      // Chips are a heads-up only; the repository enforces the rules.
    }
  }

  /// "Name" or "Name +n more" for a list of stock issues.
  String _namesOf(List<StockIssue> issues) {
    final first = issues.first.product.name;
    if (issues.length == 1) return first;
    final more = issues.length - 1;
    return AppLocalizations.of(context)?.moreItems(first, more) ??
        '$first +$more more';
  }

  void _showBlockedToast(List<StockIssue> blocked) {
    if (blocked.isEmpty) return;
    final l10n = AppLocalizations.of(context);
    final left = blocked.first.sellable;
    final names = _namesOf(blocked);
    AppToast.showError(
      context,
      title: l10n?.notEnoughStock(names) ?? 'Not enough stock for $names',
      description: left <= stockEpsilon
          ? (l10n?.outOfStock ?? 'Out of stock')
          : (l10n?.onlyLeft(formatQty(left)) ?? 'Only ${formatQty(left)} left'),
    );
  }

  /// Checks the lines against stock. Blocked lines stop the flow (null);
  /// lines that go below zero get a one-time warning and pass.
  Future<List<StockIssue>?> _validateStock() async {
    final items = _currentItems();
    if (!items.any((i) => i.linksProduct)) return const [];
    List<StockIssue> issues;
    try {
      issues = await _checkStock(items);
    } catch (_) {
      // Could not check here; the repository still enforces block rules.
      return const [];
    }
    if (!mounted) return null;
    _stockGen++;
    setState(() => _issues = _issueMap(issues));
    final blocked = issues.where((i) => i.blocked).toList();
    if (blocked.isNotEmpty) {
      _showBlockedToast(blocked);
      return null;
    }
    final negatives = issues
        .where((i) => i.goesNegative && !_warnedNegative.contains(i.product.id))
        .toList();
    if (negatives.isNotEmpty) {
      _warnedNegative.addAll(negatives.map((i) => i.product.id).whereType<int>());
      final l10n = AppLocalizations.of(context);
      final names = _namesOf(negatives);
      AppToast.showInfo(
        context,
        title: l10n?.notEnoughStockShort ?? 'Not enough stock',
        description: l10n?.goesBelowZero(names) ?? '$names will go below zero',
      );
    }
    return issues;
  }

  void _showItemsStep() {
    if (_currentStep == 0) return;
    _pageController.animateToPage(
      0,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
  }

  // ── Step Navigation & Validation ──────────────────────────────────────────

  bool _validateStep(int step) {
    if (step == 0 && _itemsMode) {
      if (double.tryParse(_discountedPriceController.text) == null) {
        _showErrorToast(AppLocalizations.of(context)?.enterValidFinalPrice ?? 'Final price must be a valid number.');
        return false;
      }
    } else if (step == 0) {
      if (_productNameController.text.trim().isEmpty) {
        _showErrorToast(AppLocalizations.of(context)?.enterProductName ?? 'Enter a product name.');
        return false;
      }
      if (double.tryParse(_buyingPriceController.text) == null) {
        _showErrorToast(AppLocalizations.of(context)?.enterValidCostPrice ?? 'Enter a valid cost price.');
        return false;
      }
      if (double.tryParse(_sellingPriceController.text) == null) {
        _showErrorToast(AppLocalizations.of(context)?.enterValidSellingPrice ?? 'Enter a valid selling price.');
        return false;
      }
      if (double.tryParse(_discountedPriceController.text) == null) {
        _showErrorToast(AppLocalizations.of(context)?.enterValidFinalPrice ?? 'Final price must be a valid number.');
        return false;
      }
    } else if (step == 1) {
      // Pay Later needs a customer to owe the amount; a paid sale may be
      // a walk-in (no customer).
      if (_status == 'pay later' &&
          _customerId == null &&
          _customerPhoneController.text.trim().isEmpty) {
        _showErrorToast(AppLocalizations.of(context)?.selectCustomerPayLater ?? 'Choose a customer for Pay Later.');
        return false;
      }
      if (_status == 'pay later' && !_isEditing) {
        final (_, error) = parsePaidNow(_paidNowController.text, _finalPrice);
        if (error == PaidNowError.invalid) {
          _showErrorToast(AppLocalizations.of(context)?.paidNowInvalid ?? 'Enter a valid paid now amount.');
          return false;
        }
        if (error == PaidNowError.notLessThanTotal) {
          _showErrorToast(AppLocalizations.of(context)?.paidNowTooHigh ?? 'Paid now must be less than the final price. Choose Paid instead.');
          return false;
        }
      }
    }
    return true;
  }

  Future<void> _nextStep() async {
    if (_busy) return;
    if (!_validateStep(_currentStep)) return;
    if (_currentStep == 0) {
      _busy = true;
      final ok = await _validateStock() != null;
      _busy = false;
      if (!ok || !mounted) return;
    }
    if (_currentStep < 2) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  void _previousStep() {
    if (_currentStep > 0) {
      _pageController.previousPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  Future<void> _goToStep(int step) async {
    if (_busy) return;
    if (step >= _currentStep) {
      if (!_validateStep(_currentStep)) return;
      if (_currentStep == 0 && step > 0) {
        _busy = true;
        final ok = await _validateStock() != null;
        _busy = false;
        if (!ok || !mounted) return;
      }
    }
    _pageController.animateToPage(
      step,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
  }

  // ── Selections (replace the old dropdown sheets, same state changes) ───────

  void _selectStatus(String val) => setState(() {
        _status = val;
        if (val == 'pay later') _paymentType = 'cash';
      });

  void _selectPaymentType(String val) => setState(() => _paymentType = val);

  // ── Image picker ───────────────────────────────────────────────────────────

  Future<void> _pickFrom(ImageSource source) async {
    final img = await _picker.pickImage(source: source);
    if (img != null) {
      final p = await ImageUtils.saveImagePermanently(img.path);
      setState(() => _imagePaths.add(p));
    }
  }

  void _removeImage(int index) {
    ImageUtils.deleteImage(_imagePaths[index]);
    setState(() => _imagePaths.removeAt(index));
  }

  // ── Delete / Save ──────────────────────────────────────────────────────────

  void _confirmDelete() {
    final palette = context.palette;
    final noOverlay = TextButton.styleFrom(
      overlayColor: Colors.transparent,
      splashFactory: NoSplash.splashFactory,
      minimumSize: const Size(64, 44),
    );
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: palette.card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
            AppLocalizations.of(context)?.confirmDeleteTitle ?? 'Delete Sale?',
            style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: palette.textPrimary,
                letterSpacing: -0.3)),
        content: Text(
            AppLocalizations.of(context)?.confirmDeleteContent ??
                'This action cannot be undone.',
            style: TextStyle(color: palette.textSecondary, fontSize: 14)),
        actions: [
          TextButton(
              style: noOverlay,
              onPressed: () => Navigator.pop(ctx),
              child: Text(AppLocalizations.of(context)?.cancel ?? 'Cancel',
                  style: TextStyle(
                      color: palette.textSecondary,
                      fontWeight: FontWeight.w600))),
          TextButton(
            style: noOverlay,
            onPressed: () {
              Navigator.pop(ctx);
              sl<SalesBloc>().add(DeleteSaleEvent(widget.sale!.id!));
              AppToast.showInfo(context, title: AppLocalizations.of(context)?.deleted ?? 'Deleted', description: AppLocalizations.of(context)?.saleDeleted ?? 'Sale deleted');
              Navigator.pop(context);
            },
            child: Text(AppLocalizations.of(context)?.delete ?? 'Delete',
                style: TextStyle(
                    color: palette.danger, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  void _showErrorToast(String msg) => AppToast.showError(
        context,
        title: AppLocalizations.of(context)?.required ?? 'Required',
        description: msg,
      );

  Future<void> _saveSale() async {
    if (_busy) return;
    if (!_validateStep(0) || !_validateStep(1)) return;
    _busy = true;
    try {
      await _saveSaleChecked();
    } finally {
      _busy = false;
    }
  }

  /// "Paid now" of a new pay-later sale (0 when blank or not pay later).
  double get _paidNow {
    if (_isEditing || _status != SaleStatus.payLater) return 0;
    final (amount, error) = parsePaidNow(_paidNowController.text, _finalPrice);
    return error == null ? amount : 0;
  }

  /// What the sale being edited has received through payments.
  double get _paidSoFar => widget.sale?.amountPaid ?? 0;

  /// Editing a part-paid pay-later sale and switching it to Paid: the rest
  /// is recorded as a payment received today (method = the chosen one), so
  /// the customer's statement shows when it was settled.
  bool get _recordsRemainder =>
      _isEditing &&
      widget.sale!.isPayLater &&
      _paidSoFar > creditEpsilon &&
      _status == SaleStatus.paid;

  double get _remainingAfterPaid {
    final left = _finalPrice - _paidSoFar;
    return left > creditEpsilon ? left : 0;
  }

  Future<void> _saveSaleChecked() async {
    final issues = await _validateStock();
    if (!mounted) return;
    if (issues == null) {
      _showItemsStep();
      return;
    }

    final items = _currentItems();
    final discount = double.tryParse(_discountController.text) ?? 0.0;
    final summary = SaleEntity.summaryFrom(
      items,
      discount,
      moreLabel: AppLocalizations.of(context)?.moreItems,
    );

    final sale = SaleEntity(
      id: widget.sale?.id,
      productName:
          _itemsMode ? summary.label : _productNameController.text.trim(),
      buyingPrice: _itemsMode ? summary.totalCost : _buyingPrice,
      sellingPrice: _itemsMode ? summary.subtotal : _sellingPrice,
      discountedPrice: _finalPrice,
      discount: discount,
      paymentType: _paymentType,
      // Kept pay later until the remainder is recorded below, which flips it.
      status: _recordsRemainder ? SaleStatus.payLater : _status,
      customerName: _customerNameController.text.isEmpty
          ? null : _customerNameController.text.trim(),
      customerPhone: _customerPhoneController.text.isEmpty
          ? null : _customerPhoneController.text.trim(),
      countryCode: _countryCodeController.text.isEmpty
          ? null : _countryCodeController.text.trim(),
      notes: _notesController.text.isEmpty ? null : _notesController.text.trim(),
      timestamp: widget.sale?.timestamp ?? DateTime.now(),
      isClosed: widget.sale?.isClosed ?? false,
      activities: widget.sale?.activities,
      images: _imagePaths.isNotEmpty ? _imagePaths : null,
      items: items,
      // The picked customer (kept from the sale when editing); null for a
      // walk-in, or an old sale with only a snapshot phone (linked by phone).
      customerId: _customerId,
      invoiceNumber: widget.sale?.invoiceNumber,
      amountPaid: widget.sale?.amountPaid ?? 0,
    );

    // Saved through the repository directly (same work as AddSaleEvent /
    // UpdateSaleEvent) so a block-rule failure can be shown here.
    try {
      if (!_isEditing) {
        final paidNow = _paidNow;
        await sl<SalesRepository>().addSale(
          sale,
          initialPayment: paidNow > creditEpsilon
              ? InitialPayment(amount: paidNow, method: _paidNowMethod)
              : null,
        );
      } else {
        final remainder = _recordsRemainder ? _remainingAfterPaid : 0.0;
        await sl<SalesRepository>().updateSale(sale);
        if (remainder > creditEpsilon) {
          await sl<PaymentRepository>()
              .recordSalePayment(sale.id!, remainder, _paymentType);
        }
      }
    } on InsufficientStockException catch (e) {
      if (!mounted) return;
      setState(() {
        _stockGen++;
        _issues = {..._issues, ..._issueMap(e.issues)};
      });
      _showBlockedToast(e.issues);
      _showItemsStep();
      return;
    } catch (e) {
      if (!mounted) return;
      AppToast.showError(
        context,
        title: AppLocalizations.of(context)?.error(e.toString()) ?? 'Error: $e',
      );
      return;
    }

    sl<SalesBloc>().add(FetchSales(sale.timestamp));
    sl<CustomerBloc>().add(FetchCustomers());
    if (!mounted) return;
    if (!_isEditing) {
      AppToast.showSuccess(context, title: AppLocalizations.of(context)?.saved ?? 'Saved', description: AppLocalizations.of(context)?.saleRecorded ?? 'Sale recorded!');
    } else {
      AppToast.showSuccess(context, title: AppLocalizations.of(context)?.updated ?? 'Updated', description: AppLocalizations.of(context)?.saleUpdated ?? 'Sale updated!');
    }
    final low = issues.where((i) => i.goesLow).toList();
    if (low.isNotEmpty) {
      final names = _namesOf(low);
      AppToast.showInfo(
        context,
        title: AppLocalizations.of(context)?.lowStock ?? 'Low stock',
        description: AppLocalizations.of(context)?.nowLowOnStock(names) ??
            '$names is low on stock',
      );
    }
    Navigator.pop(context, sale);
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.palette.page,
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        bottom: false,
        child: _twoPane ? _buildTwoPane() : Column(
          children: [
            _readable(_buildHeader()),
            _readable(_buildStepBar()),
            Expanded(
              child: DockScope(child: Stack(
                children: [
                  PageView(
                    controller: _pageController,
                    onPageChanged: (index) => setState(() => _currentStep = index),
                    children: [
                      _buildProductStep(),
                      _buildPaymentCustomerStep(),
                      _buildPhotosNotesStep(),
                    ],
                  ),
                  _buildDock(),
                ],
              )),
            ),
          ],
        ),
      ),
    );
  }

  /// Tablets below two panes: the step pager's content keeps a readable
  /// width, centred. Phones are unchanged.
  Widget _readable(Widget child) =>
      Adaptive.isTablet(context) ? ReadableWidth(child: child) : child;

  // ── Two panes (wide tablets) ───────────────────────────────────────────────

  static const double _twoPaneMaxWidth = 1160;
  static const double _sidePaneWidth = 400;

  /// Items and pricing on the left; payment, customer, photos, notes, the
  /// summary and Save on the right. Same fields and checks as the steps.
  Widget _buildTwoPane() {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return Column(
      children: [
        ReadableWidth(maxWidth: _twoPaneMaxWidth, child: _buildHeader()),
        Expanded(
          child: ReadableWidth(
            maxWidth: _twoPaneMaxWidth,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _paneList(
                    _productStepChildren(),
                    EdgeInsets.fromLTRB(16, 12, 8, bottomInset + 16),
                  ),
                ),
                SizedBox(
                  width: _sidePaneWidth,
                  child: DockScope(child: Column(
                    children: [
                      Expanded(
                        child: DockScrollArea(child: _paneList(
                          [
                            ..._paymentCustomerChildren(),
                            const SizedBox(height: 16),
                            ..._photosNotesChildren(),
                          ],
                          const EdgeInsets.fromLTRB(8, 12, 16, 16),
                        )),
                      ),
                      _buildSaveBar(),
                    ],
                  )),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _paneList(List<Widget> children, EdgeInsets padding) => ListView(
        padding: padding,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: children,
      );

  /// Final price and the Save / Update button at the foot of the right pane.
  Widget _buildSaveBar() {
    final palette = context.palette;
    final l10n = AppLocalizations.of(context);
    return BottomDock(
      left: 8,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    l10n?.finalPrice ?? 'Final Price',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        TextStyle(fontSize: 14, color: palette.textSecondary),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      CurrencyUtils.formatFull(_finalPrice),
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.3,
                        color: palette.textPrimary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          _DockButton(
            label: _isEditing
                ? (l10n?.update ?? 'Update')
                : (l10n?.save ?? 'Save'),
            leadingIcon: _isEditing ? AppIcons.check : AppIcons.plus,
            onTap: _saveSale,
          ),
        ],
      ),
    );
  }

  // ── Header ─────────────────────────────────────────────────────────────────

  Widget _buildHeader() {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 6, 16, 6),
      child: Row(
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              if (_currentStep > 0) {
                _previousStep();
              } else {
                Navigator.pop(context);
              }
            },
            child: SizedBox(
              width: 44,
              height: 44,
              child: AppIcon(AppIcons.back,
                  size: 30, color: palette.textPrimary),
            ),
          ),
          Expanded(
            child: Text(
              _isEditing
                  ? (AppLocalizations.of(context)?.editSale ?? 'Edit Sale')
                  : (AppLocalizations.of(context)?.newSale ?? 'New Sale'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: palette.textPrimary,
                letterSpacing: -0.3,
              ),
            ),
          ),
          if (_isEditing && widget.sale?.id != null) ...[
            Semantics(
              button: true,
              label: AppLocalizations.of(context)?.shareInvoice ??
                  'Share invoice',
              child: GestureDetector(
                key: const Key('sale-share-invoice'),
                behavior: HitTestBehavior.opaque,
                onTap: () => shareInvoice(context, widget.sale!),
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: palette.fieldOnPage,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: AppIcon(AppIcons.doc,
                      size: 21, color: palette.textPrimary),
                ),
              ),
            ),
            const SizedBox(width: 8),
          ],
          if (_isEditing)
            GestureDetector(
              onTap: _confirmDelete,
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: palette.fieldOnPage,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: AppIcon(AppIcons.trash,
                    size: 21, color: palette.danger),
              ),
            ),
        ],
      ),
    );
  }

  // ── Step bar ───────────────────────────────────────────────────────────────

  Widget _buildStepBar() {
    final palette = context.palette;
    final l10n = AppLocalizations.of(context);
    final steps = [
      l10n?.itemsAndPrice ?? 'Items & Price',
      l10n?.paymentAndCustomer ?? 'Payment & Customer',
      l10n?.photosAndNotes ?? 'Photos & Notes',
    ];
    final doneColor = Color.alphaBlend(
        palette.accentDeep.withValues(alpha: 0.45), palette.fieldOnPage);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: List.generate(steps.length, (index) {
              final color = index == _currentStep
                  ? palette.accentDeep
                  : (index < _currentStep ? doneColor : palette.fieldOnPage);
              return Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _goToStep(index),
                  child: Padding(
                    padding: EdgeInsets.only(
                        left: index == 0 ? 0 : 3,
                        right: index == steps.length - 1 ? 0 : 3,
                        top: 10,
                        bottom: 10),
                    child: Container(
                      height: 4,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                    text:
                        '${l10n?.stepOfTotal(_currentStep + 1, steps.length) ?? 'Step ${_currentStep + 1} of ${steps.length}'} · '),
                TextSpan(
                  text: steps[_currentStep],
                  style: TextStyle(
                      color: palette.accentInk, fontWeight: FontWeight.w600),
                ),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 13, color: palette.textTertiary),
          ),
        ],
      ),
    );
  }

  // ── Docked actions ─────────────────────────────────────────────────────────

  Widget _buildDock() {
    final l10n = AppLocalizations.of(context);
    final isLast = _currentStep >= 2;
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: BottomDock(
        child: _readableDock(Row(
            children: [
              if (_currentStep > 0) ...[
                SizedBox(
                  width: 104,
                  child: _DockButton(
                    label: MaterialLocalizations.of(context).backButtonTooltip,
                    onTap: _previousStep,
                    primary: false,
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: _DockButton(
                  label: !isLast
                      ? (l10n?.next ?? 'Next')
                      : (_isEditing
                          ? (l10n?.update ?? 'Update')
                          : (l10n?.save ?? 'Save')),
                  leadingIcon: isLast
                      ? (_isEditing ? AppIcons.check : AppIcons.plus)
                      : null,
                  trailingIcon: isLast ? null : AppIcons.chevronRight,
                  onTap: isLast ? _saveSale : _nextStep,
                ),
              ),
            ],
          )),
      ),
    );
  }

  /// Tablets: the dock's buttons line up with the centred content while the
  /// bar still spans the screen.
  Widget _readableDock(Widget child) => Adaptive.isTablet(context)
      ? Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints:
                const BoxConstraints(maxWidth: Adaptive.readableWidth),
            child: child,
          ),
        )
      : child;

  // ── Step pages ─────────────────────────────────────────────────────────────

  Widget _stepList(List<Widget> children) => _readable(DockScrollArea(child: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          12,
          16,
          MediaQuery.paddingOf(context).bottom + 96,
        ),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: children,
      )));

  Widget _buildProductStep() => _stepList(_productStepChildren());

  List<Widget> _productStepChildren() =>
      _itemsMode ? _itemsStepChildren() : _simpleStepChildren();

  static final _priceFormatters = [
    FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*'))
  ];
  static const _priceKeyboard = TextInputType.numberWithOptions(decimal: true);

  /// Simple mode: today's single-product form plus the two add buttons.
  List<Widget> _simpleStepChildren() {
    final l10n = AppLocalizations.of(context);

    return [
      _SectionLabel(l10n?.productInformation ?? 'Product Information'),
      _FormCard(children: [
        _CustomField(
          label: l10n?.productName ?? 'Product Name',
          child: _ModernTextField(
            controller: _productNameController,
            hint: l10n?.productName ?? 'e.g. Cotton T-Shirt',
            autofocus: !_isEditing && !_usedItemsMode,
          ),
        ),
      ]),
      const SizedBox(height: 16),
      _SectionLabel(l10n?.pricingAndProfit ?? 'Pricing & Profit'),
      _FormCard(children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _CustomField(
                label: l10n?.costPrice ?? 'Cost Price',
                child: _ModernTextField(
                  controller: _buyingPriceController,
                  hint: '0.00',
                  prefixText: CurrencyUtils.currencySymbol,
                  keyboardType: _priceKeyboard,
                  inputFormatters: _priceFormatters,
                  onChanged: (v) => _handlePriceChange('buyingPrice', v),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _CustomField(
                label: l10n?.sellingPrice ?? 'Selling Price',
                child: _ModernTextField(
                  controller: _sellingPriceController,
                  hint: '0.00',
                  prefixText: CurrencyUtils.currencySymbol,
                  keyboardType: _priceKeyboard,
                  inputFormatters: _priceFormatters,
                  onChanged: (v) => _handlePriceChange('sellingPrice', v),
                ),
              ),
            ),
          ],
        ),
        _buildDiscountRow(l10n?.discountPercent ?? 'Discount (%)'),
        if (_showProfitLoss) _buildProfitRow(),
      ]),
      const SizedBox(height: 12),
      _buildAddButtons(
        secondLabel: l10n?.addAnotherItem ?? 'Add another item',
      ),
    ];
  }

  /// Items mode: the lines, the add buttons and the sale summary.
  List<Widget> _itemsStepChildren() {
    final l10n = AppLocalizations.of(context);
    final palette = context.palette;

    final rows = <Widget>[];
    for (var i = 0; i < _items.length; i++) {
      if (i > 0) rows.add(Container(height: 1, color: palette.separator));
      final line = _items[i];
      final issue = line.linksProduct ? _issues[line.productId] : null;
      rows.add(_LineRow(
        item: line,
        chip: _chipFor(issue),
        error: issue != null && issue.blocked
            ? (l10n?.notEnoughStockShort ?? 'Not enough stock')
            : null,
        onTap: () => _openLine(i),
      ));
    }

    return [
      _SectionLabel(
        l10n?.items ?? 'Items',
        trailing: l10n?.itemsCount(_items.length) ?? '${_items.length} items',
      ),
      Container(
        decoration: BoxDecoration(
          color: palette.card,
          borderRadius: BorderRadius.circular(16),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(mainAxisSize: MainAxisSize.min, children: rows),
      ),
      const SizedBox(height: 12),
      _buildAddButtons(
        secondLabel: l10n?.addItemManually ?? 'Add item manually',
      ),
      const SizedBox(height: 16),
      _SectionLabel(l10n?.pricingAndProfit ?? 'Pricing & Profit'),
      _FormCard(children: [
        Row(
          children: [
            Expanded(
              child: Text(
                l10n?.subtotal ?? 'Subtotal',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 14, color: palette.textSecondary),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  CurrencyUtils.formatFull(_itemsSubtotal),
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
              ),
            ),
          ],
        ),
        _buildDiscountRow(l10n?.saleDiscount ?? 'Sale discount (%)'),
        if (_showProfitLoss) _buildProfitRow(),
      ]),
    ];
  }

  /// Small stock chip for a line, from its product's stock check.
  (String, Color)? _chipFor(StockIssue? issue) {
    if (issue == null) return null;
    final l10n = AppLocalizations.of(context);
    final palette = context.palette;
    if (issue.blocked) {
      final left = issue.sellable;
      return (
        left <= stockEpsilon
            ? (l10n?.outOfStock ?? 'Out of stock')
            : (l10n?.onlyLeft(formatQty(left)) ?? 'Only ${formatQty(left)} left'),
        palette.danger,
      );
    }
    if (issue.goesNegative) {
      return (l10n?.notEnoughStockShort ?? 'Not enough stock', palette.warning);
    }
    if (issue.goesLow) return (l10n?.lowStock ?? 'Low stock', palette.warning);
    return null;
  }

  /// Sale discount % and final price; editing either updates the other.
  Widget _buildDiscountRow(String discountLabel) {
    final l10n = AppLocalizations.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _CustomField(
            label: discountLabel,
            child: _ModernTextField(
              controller: _discountController,
              hint: '0',
              suffixText: '%',
              keyboardType: _priceKeyboard,
              inputFormatters: _priceFormatters,
              onChanged: (v) => _handlePriceChange('discount', v),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _CustomField(
            label: l10n?.finalPrice ?? 'Final Price',
            child: _ModernTextField(
              controller: _discountedPriceController,
              hint: '0.00',
              prefixText: CurrencyUtils.currencySymbol,
              strong: true,
              keyboardType: _priceKeyboard,
              inputFormatters: _priceFormatters,
              onChanged: (v) => _handlePriceChange('discountedPrice', v),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildProfitRow() {
    final l10n = AppLocalizations.of(context);
    final palette = context.palette;
    final profitColor = _isProfit ? palette.success : palette.danger;
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              _isProfit
                  ? (l10n?.estimatedProfit ?? 'Estimated Profit')
                  : (l10n?.estimatedLoss ?? 'Estimated Loss'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 14, color: palette.textSecondary),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                CurrencyUtils.signed(_profitAmount),
                maxLines: 1,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: profitColor,
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: palette.statusFill(profitColor, palette.card),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '${_profitPercent.abs().toStringAsFixed(1)}%',
              maxLines: 1,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: profitColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAddButtons({required String secondLabel}) {
    final l10n = AppLocalizations.of(context);
    if (Adaptive.isTablet(context)) {
      // Tablets have the room to put them side by side.
      return Row(
        children: [
          Expanded(
            child: _SecondaryButton(
              icon: AppIcons.box,
              label: l10n?.addFromProducts ?? 'Add from products',
              onTap: _addFromProducts,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _SecondaryButton(
              icon: AppIcons.plus,
              label: secondLabel,
              onTap: _addManualItem,
            ),
          ),
        ],
      );
    }
    // Stacked full width: side by side, the labels truncate on phones and in
    // the longer translations.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SecondaryButton(
          icon: AppIcons.box,
          label: l10n?.addFromProducts ?? 'Add from products',
          onTap: _addFromProducts,
        ),
        const SizedBox(height: 8),
        _SecondaryButton(
          icon: AppIcons.plus,
          label: secondLabel,
          onTap: _addManualItem,
        ),
      ],
    );
  }

  Widget _buildPaymentCustomerStep() =>
      _stepList(_paymentCustomerChildren());

  List<Widget> _paymentCustomerChildren() {
    final l10n = AppLocalizations.of(context);
    return [
      _SectionLabel(l10n?.paymentDetails ?? 'Payment Details'),
      _FormCard(children: [
        _CustomField(
          label: l10n?.paymentStatus ?? 'Payment Status',
          child: _OptionGroup(
            children: [
              _OptionRow(
                title: l10n?.paid ?? 'Paid',
                hint: l10n?.paymentReceived ?? 'Payment received',
                selected: _status == 'paid',
                onTap: () => _selectStatus('paid'),
              ),
              _OptionRow(
                title: l10n?.payLater ?? 'Pay Later',
                hint: l10n?.customerOwesPayment ?? 'Customer owes payment',
                selected: _status == 'pay later',
                onTap: () => _selectStatus('pay later'),
              ),
            ],
          ),
        ),
        if (_status == 'paid')
          _CustomField(
            label: l10n?.method ?? 'Method',
            child: _OptionGroup(
              children: [
                _OptionRow(
                  title: l10n?.cash ?? 'Cash',
                  hint: l10n?.physicalCurrency ?? 'Physical currency',
                  selected: _paymentType == 'cash',
                  onTap: () => _selectPaymentType('cash'),
                ),
                _OptionRow(
                  title: l10n?.online ?? 'Online',
                  hint: l10n?.upiCardTransfer ?? 'UPI, card, transfer',
                  selected: _paymentType == 'online',
                  onTap: () => _selectPaymentType('online'),
                ),
              ],
            ),
          ),
        ..._buildPartPayment(l10n),
      ]),
      const SizedBox(height: 16),
      _SectionLabel(
        l10n?.customerDetails ?? 'Customer Details',
        trailing: _status == 'pay later' ? null : (l10n?.optional ?? 'Optional'),
      ),
      _FormCard(children: [
        _CustomField(
          label: l10n?.customer ?? 'Customer',
          child: _CustomerSelector(
            name: _customerNameController.text.trim(),
            phone: _customerPhoneController.text.trim(),
            countryCode: _countryCodeController.text.trim(),
            required: _status == 'pay later',
            onPick: _pickCustomer,
            onClear: _clearCustomer,
          ),
        ),
      ]),
    ];
  }

  // ── Customer ───────────────────────────────────────────────────────────────

  Future<void> _pickCustomer() async {
    final picked = await showCustomerPicker(context, selectedId: _customerId);
    if (picked == null || !mounted) return;
    _setCustomer(picked);
  }

  /// Links [customer] and copies their name / phone into the sale snapshot.
  void _setCustomer(Customer customer) {
    setState(() {
      _customerId = customer.id;
      _customerNameController.text = customer.displayName;
      _customerPhoneController.text = customer.phone;
      _countryCodeController.text = customer.countryCode;
    });
  }

  void _clearCustomer() {
    setState(() {
      _customerId = null;
      _customerNameController.clear();
      _customerPhoneController.clear();
      _countryCodeController.text = defaultCountryCode;
    });
  }

  /// Pay-later extras: "Paid now" (+ method) for a new sale; paid so far and
  /// remaining due when editing a part-paid sale; a note when switching such
  /// a sale to Paid records the rest as a payment.
  List<Widget> _buildPartPayment(AppLocalizations? l10n) {
    final palette = context.palette;
    final isPayLater = _status == SaleStatus.payLater;
    return [
      if (isPayLater && !_isEditing) ...[
        _CustomField(
          label: l10n?.paidNow ?? 'Paid now',
          trailing: l10n?.optional ?? 'Optional',
          child: _ModernTextField(
            controller: _paidNowController,
            hint: l10n?.paidNowHint ?? 'Part paid today; the rest stays due',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
            ],
            prefixText: CurrencyUtils.currencySymbol,
            onChanged: (_) => setState(() {}),
          ),
        ),
        if (_paidNow > creditEpsilon)
          _CustomField(
            label: l10n?.method ?? 'Method',
            child: _OptionGroup(
              children: [
                _OptionRow(
                  title: l10n?.cash ?? 'Cash',
                  hint: l10n?.physicalCurrency ?? 'Physical currency',
                  selected: _paidNowMethod == PaymentMethod.cash,
                  onTap: () =>
                      setState(() => _paidNowMethod = PaymentMethod.cash),
                ),
                _OptionRow(
                  title: l10n?.online ?? 'Online',
                  hint: l10n?.upiCardTransfer ?? 'UPI, card, transfer',
                  selected: _paidNowMethod == PaymentMethod.online,
                  onTap: () =>
                      setState(() => _paidNowMethod = PaymentMethod.online),
                ),
              ],
            ),
          ),
      ],
      if (isPayLater && _isEditing && _paidSoFar > creditEpsilon)
        Container(
          key: const Key('sale-paid-so-far'),
          decoration: BoxDecoration(
            color: palette.fieldOnCard,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _SummaryRow(
                label: l10n?.paidSoFar ?? 'Paid so far',
                value: CurrencyUtils.formatFull(_paidSoFar),
                strong: true,
                valueColor: palette.success,
              ),
              Container(height: 1, color: palette.separator),
              _SummaryRow(
                label: l10n?.remainingDue ?? 'Remaining due',
                value: CurrencyUtils.formatFull(_remainingAfterPaid),
                strong: true,
                valueColor: palette.warning,
              ),
            ],
          ),
        ),
      if (_recordsRemainder && _remainingAfterPaid > creditEpsilon)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Text(
            l10n?.remainingRecordedAsPayment(
                  CurrencyUtils.formatFull(_remainingAfterPaid),
                ) ??
                '${CurrencyUtils.formatFull(_remainingAfterPaid)} will be recorded as a payment received today.',
            style: TextStyle(
              fontSize: 12,
              height: 1.35,
              color: palette.textTertiary,
            ),
          ),
        ),
    ];
  }

  Widget _buildPhotosNotesStep() => _stepList(_photosNotesChildren());

  List<Widget> _photosNotesChildren() {
    final l10n = AppLocalizations.of(context);
    final palette = context.palette;
    final count = _imagePaths.length;
    final countLabel = count == 0
        ? null
        : (count > 1
            ? (l10n?.photosAttached(count) ?? '$count Photos Attached')
            : (l10n?.photoAttached(count) ?? '$count Photo Attached'));
    final isPayLater = _status == 'pay later';
    final paymentLabel = isPayLater
        ? (l10n?.payLater ?? 'Pay Later')
        : '${l10n?.paid ?? 'Paid'} · ${_paymentType == 'cash' ? (l10n?.cash ?? 'Cash') : (l10n?.online ?? 'Online')}';

    return [
      _SectionLabel(
        l10n?.additionalInfo ?? 'Additional Info',
        trailing: l10n?.optional ?? 'Optional',
      ),
      _FormCard(children: [
        _CustomField(
          label: l10n?.photos ?? 'Photos',
          trailing: countLabel,
          child: LayoutBuilder(
            builder: (context, constraints) {
              const gap = 8.0;
              final size = (constraints.maxWidth - gap * 3) / 4;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (var i = 0; i < _imagePaths.length; i++)
                    _PhotoThumb(
                      path: _imagePaths[i],
                      size: size,
                      onRemove: () => _removeImage(i),
                    ),
                  // Computers have no camera source in the photo picker.
                  if (_cameraPhotos)
                    _PhotoSourceTile(
                      size: size,
                      icon: AppIcons.camera,
                      label: l10n?.camera ?? 'Camera',
                      onTap: () => _pickFrom(ImageSource.camera),
                    ),
                  _PhotoSourceTile(
                    size: size,
                    icon: AppIcons.image,
                    label: l10n?.gallery ?? 'Gallery',
                    onTap: () => _pickFrom(ImageSource.gallery),
                  ),
                ],
              );
            },
          ),
        ),
        _CustomField(
          label: l10n?.notes ?? 'Notes',
          child: _ModernTextField(
            controller: _notesController,
            hint: l10n?.notesHint ?? 'Add any extra details...',
            maxLines: 3,
          ),
        ),
      ]),
      const SizedBox(height: 16),
      _SectionLabel(l10n?.saleSummary ?? 'Sale Summary'),
      Container(
        decoration: BoxDecoration(
          color: palette.card,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            if (_itemsMode)
              _SummaryRow(
                label: l10n?.items ?? 'Items',
                value: SaleEntity.labelFor(_items, moreLabel: l10n?.moreItems),
              )
            else
              _SummaryRow(
                label: l10n?.product ?? 'Product',
                value: _productNameController.text.trim().isEmpty
                    ? '—'
                    : _productNameController.text.trim(),
              ),
            _SummaryRow(
              label: l10n?.finalPrice ?? 'Final Price',
              value: CurrencyUtils.formatFull(_finalPrice),
              strong: true,
            ),
            if (_showProfitLoss)
              _SummaryRow(
                label: _isProfit
                    ? (l10n?.estimatedProfit ?? 'Estimated Profit')
                    : (l10n?.estimatedLoss ?? 'Estimated Loss'),
                value: CurrencyUtils.signed(_profitAmount),
                strong: true,
                valueColor: _isProfit ? palette.success : palette.danger,
              ),
            _SummaryRow(
              label: l10n?.paymentStatus ?? 'Payment Status',
              value: paymentLabel,
              strong: true,
              valueColor: isPayLater ? palette.warning : palette.success,
            ),
            if (isPayLater && (_paidNow > creditEpsilon || _paidSoFar > creditEpsilon)) ...[
              _SummaryRow(
                label: _isEditing
                    ? (l10n?.paidSoFar ?? 'Paid so far')
                    : (l10n?.paidNow ?? 'Paid now'),
                value: CurrencyUtils.formatFull(
                    _isEditing ? _paidSoFar : _paidNow),
                valueColor: palette.success,
              ),
              _SummaryRow(
                label: l10n?.remainingDue ?? 'Remaining due',
                value: CurrencyUtils.formatFull(_isEditing
                    ? _remainingAfterPaid
                    : (_finalPrice - _paidNow).clamp(0, double.infinity)),
                strong: true,
                valueColor: palette.warning,
              ),
            ],
            if (_customerNameController.text.trim().isNotEmpty)
              _SummaryRow(
                label: l10n?.customer ?? 'Customer',
                value: _customerNameController.text.trim(),
              ),
          ],
        ),
      ),
    ];
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  UI components
// ─────────────────────────────────────────────────────────────────────────────

/// The sale's customer as a field: "Choose customer" when empty (walk-in),
/// otherwise avatar, name and phone with a clear button. Tap to pick.
class _CustomerSelector extends StatelessWidget {
  final String name;
  final String phone;
  final String countryCode;
  final bool required;
  final VoidCallback onPick;
  final VoidCallback onClear;

  const _CustomerSelector({
    required this.name,
    required this.phone,
    required this.countryCode,
    required this.required,
    required this.onPick,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = AppLocalizations.of(context);
    final empty = name.isEmpty && phone.isEmpty;
    final title = empty
        ? l10n?.chooseCustomer ?? 'Choose customer'
        : (name.isNotEmpty ? name : '$countryCode $phone');
    final subtitle = empty
        ? (required
            ? l10n?.selectCustomerPayLater ?? 'Choose a customer for Pay Later.'
            : l10n?.walkInHint ?? 'Leave empty for a walk-in sale')
        : (name.isNotEmpty && phone.isNotEmpty ? '$countryCode $phone' : null);

    return Semantics(
      button: true,
      child: GestureDetector(
        key: const Key('sale-customer-field'),
        behavior: HitTestBehavior.opaque,
        onTap: onPick,
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.fromLTRB(12, 9, 6, 9),
          decoration: BoxDecoration(
            color: palette.fieldOnCard,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              if (empty)
                SizedBox(
                  width: 34,
                  height: 34,
                  child: AppIcon(
                    AppIcons.user,
                    size: 22,
                    color: palette.textTertiary,
                  ),
                )
              else
                NameAvatar(name: title, size: 34, fontSize: 14),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: empty ? palette.accentInk : palette.textPrimary,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: palette.textTertiary,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 6),
              if (empty)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: AppIcon(
                    AppIcons.chevronRight,
                    size: 18,
                    color: palette.textTertiary,
                  ),
                )
              else ...[
                Text(
                  l10n?.changeLabel ?? 'Change',
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: palette.accentInk,
                  ),
                ),
                Semantics(
                  button: true,
                  label: l10n?.removeCustomer ?? 'Remove customer',
                  excludeSemantics: true,
                  child: GestureDetector(
                    key: const Key('sale-customer-clear'),
                    behavior: HitTestBehavior.opaque,
                    onTap: onClear,
                    child: SizedBox(
                      width: 40,
                      height: 40,
                      child: AppIcon(
                        AppIcons.clearCircle,
                        size: 19,
                        color: palette.textTertiary,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String title;
  final String? trailing;

  const _SectionLabel(this.title, {this.trailing});

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontSize: 13, color: context.palette.textTertiary);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(title,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: style),
          ),
          if (trailing != null)
            Text(trailing!, maxLines: 1, style: style),
        ],
      ),
    );
  }
}

class _FormCard extends StatelessWidget {
  final List<Widget> children;

  const _FormCard({required this.children});

  @override
  Widget build(BuildContext context) {
    final spaced = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) spaced.add(const SizedBox(height: 12));
      spaced.add(children[i]);
    }
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.palette.card,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: spaced,
      ),
    );
  }
}

class _CustomField extends StatelessWidget {
  final String label;
  final String? trailing;
  final Widget child;

  const _CustomField({required this.label, required this.child, this.trailing});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: palette.textSecondary),
                ),
              ),
              if (trailing != null)
                Text(
                  trailing!,
                  maxLines: 1,
                  style: TextStyle(fontSize: 12, color: palette.textTertiary),
                ),
            ],
          ),
        ),
        child,
      ],
    );
  }
}

class _ModernTextField extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final int maxLines;
  final void Function(String)? onChanged;
  final bool strong;
  final bool autofocus;
  final String? prefixText;
  final String? suffixText;

  const _ModernTextField({
    required this.controller,
    required this.hint,
    this.keyboardType,
    this.inputFormatters,
    this.maxLines = 1,
    this.onChanged,
    this.strong = false,
    this.autofocus = false,
    this.prefixText,
    this.suffixText,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final affixStyle = TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.w500,
      color: palette.textTertiary,
    );
    return Container(
      constraints: const BoxConstraints(minHeight: 46),
      alignment: maxLines > 1 ? Alignment.topLeft : Alignment.center,
      decoration: BoxDecoration(
        color: palette.fieldOnCard,
        borderRadius: BorderRadius.circular(12),
      ),
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        inputFormatters: inputFormatters,
        maxLines: maxLines,
        minLines: maxLines > 1 ? maxLines : null,
        autofocus: autofocus,
        onChanged: onChanged,
        textAlignVertical: TextAlignVertical.center,
        cursorColor: palette.accentInk,
        style: TextStyle(
          fontSize: 15,
          fontWeight: strong ? FontWeight.w700 : FontWeight.w500,
          color: palette.textPrimary,
        ),
        decoration: InputDecoration(
          hintText: hint,
          hintMaxLines: maxLines,
          hintStyle: TextStyle(
            fontSize: 15,
            color: palette.textTertiary,
            fontWeight: FontWeight.w400,
          ),
          prefixText: prefixText != null ? '$prefixText ' : null,
          prefixStyle: affixStyle,
          suffixText: suffixText,
          suffixStyle: affixStyle,
          filled: false,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          disabledBorder: InputBorder.none,
          errorBorder: InputBorder.none,
          focusedErrorBorder: InputBorder.none,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        ),
      ),
    );
  }
}

/// Full-width choice rows inside one fieldOnCard group.
class _OptionGroup extends StatelessWidget {
  final List<Widget> children;

  const _OptionGroup({required this.children});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) {
        rows.add(Container(
          height: 1,
          color: palette.separator,
        ));
      }
      rows.add(children[i]);
    }
    return Container(
      decoration: BoxDecoration(
        color: palette.fieldOnCard,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: rows),
    );
  }
}

class _OptionRow extends StatelessWidget {
  final String title;
  final String hint;
  final bool selected;
  final VoidCallback onTap;

  const _OptionRow({
    required this.title,
    required this.hint,
    required this.onTap,
    this.selected = false,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 54),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: selected ? palette.accentInk : palette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    hint,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: palette.textTertiary),
                  ),
                ],
              ),
            ),
            if (selected) ...[
              const SizedBox(width: 8),
              AppIcon(AppIcons.check, size: 20, color: palette.accentInk),
            ],
          ],
        ),
      ),
    );
  }
}

class _PhotoThumb extends StatelessWidget {
  final String path;
  final double size;
  final VoidCallback onRemove;

  const _PhotoThumb({
    required this.path,
    required this.size,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        children: [
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Container(
                color: palette.fieldOnCard,
                child: Image.file(File(path), fit: BoxFit.cover),
              ),
            ),
          ),
          Positioned(
            top: 0,
            right: 0,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onRemove,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: palette.dangerDeep,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: AppIcon(AppIcons.close,
                      size: 14, color: palette.onAccent),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PhotoSourceTile extends StatelessWidget {
  final double size;
  final AppIconData icon;
  final String label;
  final VoidCallback onTap;

  const _PhotoSourceTile({
    required this.size,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: size,
        height: size,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          color: palette.tint(palette.fieldOnCard),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AppIcon(icon, size: 22, color: palette.accentInk),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: palette.accentInk,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final String value;
  final bool strong;
  final Color? valueColor;

  const _SummaryRow({
    required this.label,
    required this.value,
    this.strong = false,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      constraints: const BoxConstraints(minHeight: 46),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Text(
            label,
            maxLines: 1,
            style: TextStyle(fontSize: 14, color: palette.textSecondary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 14,
                fontWeight: strong ? FontWeight.w700 : FontWeight.w500,
                color: valueColor ?? palette.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DockButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final bool primary;
  final AppIconData? leadingIcon;
  final AppIconData? trailingIcon;

  const _DockButton({
    required this.label,
    required this.onTap,
    this.primary = true,
    this.leadingIcon,
    this.trailingIcon,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final fg = primary ? palette.onAccent : palette.textPrimary;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: primary ? palette.accentDeep : palette.fieldOnPage,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (leadingIcon != null) ...[
              AppIcon(leadingIcon!, size: 19, color: fg),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
            ),
            if (trailingIcon != null) ...[
              const SizedBox(width: 4),
              AppIcon(trailingIcon!, size: 20, color: fg),
            ],
          ],
        ),
      ),
    );
  }
}

/// Secondary action on the page background: fieldOnPage fill, no ripple.
class _SecondaryButton extends StatelessWidget {
  final AppIconData icon;
  final String label;
  final VoidCallback onTap;

  const _SecondaryButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: palette.fieldOnPage,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AppIcon(icon, size: 18, color: palette.textPrimary),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: palette.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One sale line in the items card: name, `qty × unit price`, line total,
/// an optional stock chip and an error line when the stock rule blocks it.
class _LineRow extends StatelessWidget {
  final SaleItemEntity item;
  final (String, Color)? chip;
  final String? error;
  final VoidCallback onTap;

  const _LineRow({
    required this.item,
    required this.onTap,
    this.chip,
    this.error,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final discount = item.discountPercent > 0
        ? '  ·  −${formatQty(item.discountPercent)}%'
        : '';
    final chip = this.chip;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 62),
        padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: chip == null
                    ? palette.fieldOnCard
                    : palette.statusFill(chip.$2, palette.card),
                borderRadius: BorderRadius.circular(10),
              ),
              child: AppIcon(
                saleItemIcon(item.itemType),
                size: 19,
                color: chip == null ? palette.textSecondary : chip.$2,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    item.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: palette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${formatQty(item.quantity)} × ${CurrencyUtils.formatFull(item.unitPrice)}$discount',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: palette.textTertiary),
                  ),
                  if (error != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      error!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: palette.danger,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 10),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 128),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      CurrencyUtils.formatFull(item.lineTotal),
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: palette.textPrimary,
                      ),
                    ),
                  ),
                  if (chip != null) ...[
                    const SizedBox(height: 4),
                    Container(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: palette.statusFill(chip.$2, palette.card),
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Text(
                        chip.$1,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: chip.$2,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 4),
            AppIcon(AppIcons.chevronRight, size: 18, color: palette.textTertiary),
          ],
        ),
      ),
    );
  }
}

/// Whether the photo picker can take a photo here: phones and tablets yes,
/// Mac, Windows and Linux only pick files.
bool get _cameraPhotos =>
    kIsWeb || !(Platform.isMacOS || Platform.isWindows || Platform.isLinux);
