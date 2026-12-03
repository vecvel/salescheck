// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Salescheck';

  @override
  String get selectLanguage => 'Select Language';

  @override
  String get chooseLanguageSubtitle =>
      'Choose your preferred language for the app';

  @override
  String get continueButton => 'Continue';

  @override
  String get welcomeToSalescheck => 'Welcome to Salescheck';

  @override
  String get availableLanguages => 'Available Languages';

  @override
  String get done => 'Done';

  @override
  String get sales => 'Sales';

  @override
  String get paid => 'Paid';

  @override
  String get payLater => 'Pay Later';

  @override
  String get today => 'Today';

  @override
  String get weekly => 'Weekly';

  @override
  String get monthly => 'Monthly';

  @override
  String get completeHistory => 'Complete History';

  @override
  String get dateRange => 'Date Range';

  @override
  String get newSale => 'New Sale';

  @override
  String get editSale => 'Edit Sale';

  @override
  String get productAndPrice => 'Product & Price';

  @override
  String get paymentAndCustomer => 'Payment & Customer';

  @override
  String get photosAndNotes => 'Photos & Notes';

  @override
  String get productInformation => 'Product Information';

  @override
  String get productName => 'Product Name';

  @override
  String get pricingAndProfit => 'Pricing & Profit';

  @override
  String get costPrice => 'Cost Price';

  @override
  String get sellingPrice => 'Selling Price';

  @override
  String get discountPercent => 'Discount (%)';

  @override
  String get finalPrice => 'Final Price';

  @override
  String get calculatedProfit => 'Calculated Profit';

  @override
  String get margin => 'Margin';

  @override
  String get paymentDetails => 'Payment Details';

  @override
  String get paymentStatus => 'Payment Status';

  @override
  String get method => 'Method';

  @override
  String get cash => 'Cash';

  @override
  String get online => 'Online';

  @override
  String get customerDetails => 'Customer Details';

  @override
  String get customerName => 'Customer Name';

  @override
  String get phoneNumber => 'Phone Number';

  @override
  String get additionalInfo => 'Additional Info';

  @override
  String get notes => 'Notes';

  @override
  String get receiptPhotos => 'Receipt / Product Photos';

  @override
  String get save => 'Save';

  @override
  String get update => 'Update';

  @override
  String get settings => 'Settings';

  @override
  String get profile => 'Profile';

  @override
  String get preferences => 'Preferences';

  @override
  String get currency => 'Currency';

  @override
  String get language => 'Language';

  @override
  String get backupAndRestoration => 'Backup & Restoration';

  @override
  String get googleDrive => 'Google Drive';

  @override
  String get autoSync => 'Auto-Sync';

  @override
  String get backupNow => 'Backup Now';

  @override
  String get restoreData => 'Restore Data';

  @override
  String get analytics => 'Analytics';

  @override
  String get customers => 'Customers';

  @override
  String get home => 'Home';

  @override
  String get transactions => 'Transactions';

  @override
  String get salesHistory => 'Sales History';

  @override
  String get overview => 'Overview';

  @override
  String get salesTrend => 'Sales Trend';

  @override
  String get paymentMethods => 'Payment Methods';

  @override
  String get recentSales => 'Recent Sales';

  @override
  String get totalSales => 'Total Sales';

  @override
  String get totalProfit => 'Total Profit';

  @override
  String get outstandingAmount => 'Outstanding Amount';

  @override
  String get noSalesFound => 'No sales recorded yet.';

  @override
  String get sendReminder => 'Send Reminder';

  @override
  String get enterProductName => 'Enter a product name.';

  @override
  String get enterValidCostPrice => 'Enter a valid cost price.';

  @override
  String get enterValidSellingPrice => 'Enter a valid selling price.';

  @override
  String get enterCustomerNamePayLater => 'Enter customer name for Pay Later.';

  @override
  String get enterCustomerPhonePayLater =>
      'Enter customer phone for Pay Later.';

  @override
  String get phoneRequiredWithName =>
      'Phone number is required when customer name is provided.';

  @override
  String get enterValidFinalPrice => 'Final price must be a valid number.';

  @override
  String get enterCountryCode => 'Enter country code (e.g. +91).';

  @override
  String get paymentMethod => 'Payment Method';

  @override
  String get paymentReceived => 'Payment received';

  @override
  String get customerOwesPayment => 'Customer owes payment';

  @override
  String get physicalCurrency => 'Physical currency';

  @override
  String get upiCardTransfer => 'UPI, card, transfer';

  @override
  String get addPhoto => 'Add Photo';

  @override
  String get gallery => 'Gallery';

  @override
  String get chooseFromLibrary => 'Choose from existing photo library';

  @override
  String get camera => 'Camera';

  @override
  String get takeNewPhoto => 'Take a new photo with camera';

  @override
  String get cancel => 'Cancel';

  @override
  String get delete => 'Delete';

  @override
  String get unknown => 'Unknown';

  @override
  String get customer => 'Customer';

  @override
  String error(String message) {
    return 'Error: $message';
  }

  @override
  String get required => 'Required';

  @override
  String get deleted => 'Deleted';

  @override
  String get saleDeleted => 'Sale deleted';

  @override
  String get saved => 'Saved';

  @override
  String get saleRecorded => 'Sale recorded!';

  @override
  String get updated => 'Updated';

  @override
  String get saleUpdated => 'Sale updated!';

  @override
  String get confirmDeleteTitle => 'Delete Sale?';

  @override
  String get confirmDeleteContent => 'This action cannot be undone.';

  @override
  String get pricing => 'Pricing';

  @override
  String get discount => 'Discount';

  @override
  String recordedOn(String dateTime) {
    return 'Recorded on $dateTime';
  }

  @override
  String noSalesFoundForFilter(String filter) {
    return 'No $filter sales found';
  }

  @override
  String get loss => 'Loss';

  @override
  String get profit => 'Profit';

  @override
  String get count => 'Count';

  @override
  String get updateSale => 'Update Sale';

  @override
  String get searchCustomers => 'Search customers...';

  @override
  String get noCustomersYet => 'No customers yet';

  @override
  String get noCustomersSubtitle =>
      'Customers with \"Pay Later\" sales\nwill appear here.';

  @override
  String get totalOutstanding => 'Total Outstanding';

  @override
  String get due => 'due';

  @override
  String get paidOff => 'Paid Off';

  @override
  String get creditCleared => 'Credit Cleared!';

  @override
  String get credit => 'Credit';

  @override
  String salesCount(int count) {
    return '$count sales';
  }

  @override
  String get totalSpent => 'Total Spent';

  @override
  String get totalLoss => 'Total Loss';

  @override
  String get yourProfit => 'Your Profit';

  @override
  String get pending => 'Pending';

  @override
  String get salesForThisCustomer =>
      'Sales for this customer\nwill appear here.';

  @override
  String get exportPdf => 'Export PDF';

  @override
  String get revenue => 'Revenue';

  @override
  String get totalTransactions => 'Total Transactions';

  @override
  String get profitTrend => 'Profit Trend';

  @override
  String get top5 => 'Top 5';

  @override
  String noDataForPeriod(String period) {
    return 'No data for $period';
  }

  @override
  String get salesRecordedInThisPeriod =>
      'Sales recorded in this period\nwill appear here.';

  @override
  String get setProfileSubtitle => 'Set your name and business name';

  @override
  String get chooseCurrencySubtitle => 'Choose your transaction currency';

  @override
  String get connected => 'Connected';

  @override
  String get disconnected => 'Disconnected';

  @override
  String lastSync(String dateTime) {
    return 'Last synced: $dateTime';
  }

  @override
  String get syncFailed => 'Sync failed';

  @override
  String get ownerName => 'Owner Name';

  @override
  String get businessName => 'Business Name';

  @override
  String get enterOwnerName => 'Enter owner name';

  @override
  String get enterBusinessName => 'Enter business name';

  @override
  String connectedAs(String email) {
    return 'Connected as $email';
  }

  @override
  String get connectToBackup => 'Connect to backup your data';

  @override
  String get disconnectAccount => 'Disconnect Google Account';

  @override
  String currentInterval(String interval) {
    return 'Current interval: $interval';
  }

  @override
  String get uploadCurrentData => 'Upload current data to Google Drive';

  @override
  String get chooseBackupToRestore => 'Choose a backup to restore';

  @override
  String get autoSyncInterval => 'Auto-Sync Interval';

  @override
  String get chooseBackupFrequency =>
      'Choose how often your local data is backed up to Google Drive.';

  @override
  String get shopDetails => 'Shop Details';

  @override
  String get shopDetailsSubtitle =>
      'These details are used in payment reminders.';

  @override
  String get saveDetails => 'Save Details';

  @override
  String get noBusinessName => 'No business name added';

  @override
  String get status => 'Status';

  @override
  String get optional => 'Optional';

  @override
  String get enterName => 'Enter name';

  @override
  String get phoneWhatsapp => 'Phone / WhatsApp';

  @override
  String get notesHint => 'Add any extra details...';

  @override
  String get photos => 'Photos';

  @override
  String get saleSummary => 'Sale Summary';

  @override
  String get product => 'Product';

  @override
  String get next => 'Next';

  @override
  String get estimatedProfit => 'Estimated Profit';

  @override
  String get estimatedLoss => 'Estimated Loss';

  @override
  String get searchSales => 'Search sales...';

  @override
  String records(int count) {
    return '$count records';
  }

  @override
  String get addProductPhotos => 'Add Product Photos';

  @override
  String photoAttached(int count) {
    return '$count Photo Attached';
  }

  @override
  String photosAttached(int count) {
    return '$count Photos Attached';
  }

  @override
  String get completeYourProfile => 'Complete your profile';

  @override
  String get completeProfileSubtitle =>
      'Add your details to personalize the reminder message.';

  @override
  String get yourName => 'Your Name';

  @override
  String get businessNameOptional => 'Business Name (Optional)';

  @override
  String get saveAndContinue => 'Save & Continue';

  @override
  String sendReminderTo(String name) {
    return 'Send Reminder to $name';
  }

  @override
  String outstandingAmountLabel(String amount) {
    return '$amount outstanding';
  }

  @override
  String get previewMessage => 'Preview message';

  @override
  String get sendSms => 'Send SMS';

  @override
  String get share => 'Share';

  @override
  String get editOwnerDetails => 'Edit owner details';

  @override
  String get pleaseEnterYourName => 'Please enter your name';

  @override
  String get numberFormat => 'Number Format';

  @override
  String get numberFormatHint => 'How large amounts are shortened';

  @override
  String get numberFormatIndian => 'Indian · K, L, Cr';

  @override
  String get numberFormatInternational => 'International · K, M, B';

  @override
  String get numberFormatFullNote => 'Amounts below 1,000 always show in full.';

  @override
  String stepOfTotal(int current, int total) {
    return 'Step $current of $total';
  }

  @override
  String get products => 'Products';

  @override
  String get addProduct => 'Add product';

  @override
  String get editProduct => 'Edit product';

  @override
  String get deleteProduct => 'Delete product';

  @override
  String deleteProductConfirm(String name) {
    return 'Delete $name? Past sales keep their records.';
  }

  @override
  String get productType => 'Type';

  @override
  String get typeStock => 'Track stock';

  @override
  String get typeStockHint => 'Count units and deduct them on each sale';

  @override
  String get typeNonStock => 'No stock';

  @override
  String get typeNonStockHint => 'Sell without counting units';

  @override
  String get typeService => 'Service';

  @override
  String get typeServiceHint => 'Work or time, nothing to count';

  @override
  String get inStock => 'In stock';

  @override
  String get unit => 'Unit';

  @override
  String stockLeft(String qty, String unit) {
    return '$qty $unit in stock';
  }

  @override
  String get notTracked => 'Not tracked';

  @override
  String get lowStock => 'Low stock';

  @override
  String get outOfStock => 'Out of stock';

  @override
  String get belowZero => 'Below zero';

  @override
  String get lowStockAlertAt => 'Low-stock alert at';

  @override
  String get whenStockRunsOut => 'When stock runs out';

  @override
  String get useDefault => 'Use default';

  @override
  String get ruleAllow => 'Warn and allow';

  @override
  String get ruleAllowHint => 'Record the sale; stock can go below zero';

  @override
  String get ruleBlock => 'Block sale';

  @override
  String get ruleBlockHint => 'Stop sales beyond what\'s in stock';

  @override
  String get keepInReserve => 'Keep in reserve';

  @override
  String get reserveHint => 'Units that can\'t be sold when blocking';

  @override
  String get stockRules => 'Stock rules';

  @override
  String get stockSettings => 'Stock settings';

  @override
  String get defaultLowStock => 'Default low-stock alert';

  @override
  String get defaultReserve => 'Default reserve';

  @override
  String get showLowStockOnHome => 'Show low-stock card on Home';

  @override
  String get trackStockByDefault => 'New products track stock';

  @override
  String get stockSettingsHint => 'Set stock rules here';

  @override
  String get productNameExists => 'A product with this name already exists.';

  @override
  String get searchProducts => 'Search products...';

  @override
  String get noProductsYet => 'No products yet';

  @override
  String get addProductsInTab => 'Add products in the Products tab';

  @override
  String get addFromProducts => 'Add from products';

  @override
  String get addAnotherItem => 'Add another item';

  @override
  String get addItemManually => 'Add item manually';

  @override
  String get selectProducts => 'Select products';

  @override
  String addItems(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Add $count items',
      one: 'Add 1 item',
    );
    return '$_temp0';
  }

  @override
  String get items => 'Items';

  @override
  String itemsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
    );
    return '$_temp0';
  }

  @override
  String dueSalesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sales',
      one: '1 sale',
    );
    return '$_temp0';
  }

  @override
  String moreItems(String name, int count) {
    return '$name +$count more';
  }

  @override
  String get quantity => 'Quantity';

  @override
  String get unitPrice => 'Unit price';

  @override
  String get unitCost => 'Unit cost';

  @override
  String get itemDiscount => 'Item discount (%)';

  @override
  String get subtotal => 'Subtotal';

  @override
  String get saleDiscount => 'Sale discount (%)';

  @override
  String get total => 'Total';

  @override
  String get remove => 'Remove';

  @override
  String onlyLeft(String qty) {
    return 'Only $qty left';
  }

  @override
  String notEnoughStock(String name) {
    return 'Not enough stock for $name';
  }

  @override
  String get notEnoughStockShort => 'Not enough stock';

  @override
  String goesBelowZero(String name) {
    return '$name will go below zero';
  }

  @override
  String nowLowOnStock(String name) {
    return '$name is low on stock';
  }

  @override
  String lowStockCard(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count products low on stock',
      one: '1 product low on stock',
    );
    return '$_temp0';
  }

  @override
  String get stockValue => 'Stock value';

  @override
  String get addStock => 'Add stock';

  @override
  String get services => 'Services';

  @override
  String get topProducts => 'Top products';

  @override
  String soldCount(String qty) {
    return '$qty sold';
  }

  @override
  String get itemsAndPrice => 'Items & Price';

  @override
  String get selectPeriod => 'Select Period';

  @override
  String get selectStartEndDates => 'Select start and end dates';

  @override
  String get pickSpecificDate => 'Pick a Specific Date';

  @override
  String get viewSalesForDay => 'View sales for a single day';

  @override
  String get showCompleteHistory => 'Show complete sales history across time';

  @override
  String get analyticsForDay => 'See analytics for a single day';

  @override
  String get analyticsAllTime => 'See analytics across all time';

  @override
  String get business => 'Business';

  @override
  String get businessSubtitle => 'Shop profile, purchases and expenses';

  @override
  String get shopProfile => 'Shop profile';

  @override
  String get shopProfileSubtitle => 'Address, GSTIN, UPI and invoice numbers';

  @override
  String get purchases => 'Purchases';

  @override
  String get purchasesSubtitle => 'Stock bought from suppliers';

  @override
  String get expenses => 'Expenses';

  @override
  String get expensesSubtitle => 'Rent, salary and other costs';

  @override
  String get barcode => 'Barcode';

  @override
  String get scanBarcode => 'Scan barcode';

  @override
  String get barcodeExists => 'Another product already uses this barcode.';

  @override
  String get addCustomer => 'Add customer';

  @override
  String get editCustomer => 'Edit customer';

  @override
  String get newCustomer => 'New customer';

  @override
  String get customerTypeIndividual => 'Individual';

  @override
  String get customerTypeBusiness => 'Business';

  @override
  String get contactPerson => 'Contact person';

  @override
  String get gstin => 'GSTIN';

  @override
  String get pan => 'PAN';

  @override
  String get emailLabel => 'Email';

  @override
  String get billingAddress => 'Billing address';

  @override
  String get shippingAddress => 'Shipping address';

  @override
  String get addressLine1 => 'Address line 1';

  @override
  String get addressLine2 => 'Address line 2';

  @override
  String get city => 'City';

  @override
  String get stateLabel => 'State';

  @override
  String get selectState => 'Select state';

  @override
  String get searchStates => 'Search states...';

  @override
  String get pinCode => 'PIN code';

  @override
  String get shippingSameAsBilling => 'Shipping same as billing';

  @override
  String get openingBalance => 'Opening balance';

  @override
  String get openingBalanceHint => 'Amount they already owe you';

  @override
  String get enterCustomerName => 'Enter a name.';

  @override
  String get enterPhoneNumber => 'Enter a phone number.';

  @override
  String get invalidPhone => 'Enter a valid phone number.';

  @override
  String phoneExists(String name) {
    return '$name already has this number.';
  }

  @override
  String get openExisting => 'Open existing';

  @override
  String get invalidGstin => 'Enter a valid 15-character GSTIN.';

  @override
  String get invalidPan => 'Enter a valid PAN (e.g. ABCDE1234F).';

  @override
  String get invalidEmail => 'Enter a valid email address.';

  @override
  String get invalidPinCode => 'Enter a valid 6-digit PIN code.';

  @override
  String get invalidAmount => 'Enter a valid amount.';

  @override
  String get gstinAutofillHint => 'A valid GSTIN fills in PAN and state';

  @override
  String get deleteCustomer => 'Delete customer';

  @override
  String deleteCustomerConfirm(String name) {
    return 'Delete $name? This can\'t be undone.';
  }

  @override
  String get archiveCustomer => 'Archive customer';

  @override
  String archiveCustomerConfirm(String name) {
    return '$name has sales or payments, so they will be archived: hidden from your customer list, with their sales and payments kept.';
  }

  @override
  String get archive => 'Archive';

  @override
  String get customerArchived => 'Customer archived';

  @override
  String get chooseCustomer => 'Choose customer';

  @override
  String get walkInHint => 'Leave empty for a walk-in sale';

  @override
  String get selectCustomerPayLater => 'Choose a customer for Pay Later.';

  @override
  String get changeLabel => 'Change';

  @override
  String get removeCustomer => 'Remove customer';

  @override
  String customerExistsSelected(String name) {
    return '$name already has this number, so they were selected.';
  }

  @override
  String get callCustomer => 'Call';

  @override
  String amountDueShort(String amount) {
    return '$amount due';
  }

  @override
  String get receivePayment => 'Receive payment';

  @override
  String get remind => 'Remind';

  @override
  String get statement => 'Statement';

  @override
  String get amountDueTitle => 'Amount due';

  @override
  String includesOpeningBalance(String amount) {
    return 'Includes opening balance $amount';
  }

  @override
  String get paymentsTitle => 'Payments';

  @override
  String paymentsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count payments',
      one: '1 payment',
    );
    return '$_temp0';
  }

  @override
  String get showAll => 'Show all';

  @override
  String get showLess => 'Show less';

  @override
  String get deletePayment => 'Delete payment';

  @override
  String deletePaymentConfirm(String amount) {
    return 'Delete this payment of $amount? That amount will be due again.';
  }

  @override
  String get paymentDeleted => 'Payment deleted';

  @override
  String get paymentAmount => 'Amount';

  @override
  String get paymentDate => 'Date';

  @override
  String get paymentNote => 'Note';

  @override
  String get paymentNoteHint => 'e.g. cheque number, who paid';

  @override
  String get enterValidAmount => 'Enter an amount greater than zero.';

  @override
  String amountMoreThanDue(String amount) {
    return 'Cannot be more than the due amount $amount.';
  }

  @override
  String get paymentRecorded => 'Payment received';

  @override
  String allocationClears(String items) {
    return 'Clears $items';
  }

  @override
  String allocationPartial(String amount, String item) {
    return '$amount towards $item';
  }

  @override
  String saleOfDate(String date) {
    return 'Sale of $date';
  }

  @override
  String get statementDaySubtitle => 'Transactions on a single day';

  @override
  String get statementAllSubtitle => 'Every transaction from the start';

  @override
  String get statementFailed => 'Could not create the statement.';

  @override
  String get paidNow => 'Paid now';

  @override
  String get paidNowHint => 'Part paid today; the rest stays due';

  @override
  String get paidNowTooHigh =>
      'Paid now must be less than the final price. Choose Paid instead.';

  @override
  String get paidNowInvalid => 'Enter a valid paid now amount.';

  @override
  String get paidSoFar => 'Paid so far';

  @override
  String get remainingDue => 'Remaining due';

  @override
  String remainingRecordedAsPayment(String amount) {
    return '$amount will be recorded as a payment received today.';
  }

  @override
  String reminderMessage(
    String customer,
    String business,
    String amount,
    String owner,
  ) {
    return 'Hello $customer, your current outstanding balance at $business is $amount. Please clear it at your earliest convenience. Thanks, $owner';
  }

  @override
  String reminderMessageForItem(
    String customer,
    String business,
    String amount,
    String item,
    String owner,
  ) {
    return 'Hello $customer, your current outstanding balance at $business is $amount for \"$item\". Please clear it at your earliest convenience. Thanks, $owner';
  }

  @override
  String reminderOwnersBusiness(String owner) {
    return '$owner\'s Business';
  }

  @override
  String payViaUpiLine(String link) {
    return 'Pay via UPI: $link';
  }

  @override
  String get addressLabel => 'Address';

  @override
  String get notSet => 'Not set';

  @override
  String get gstSection => 'GST';

  @override
  String get gstinStateHint => 'State is filled in from the GSTIN.';

  @override
  String get upiId => 'UPI ID';

  @override
  String get invalidUpiId => 'Enter a UPI ID like name@bank.';

  @override
  String get invoiceSettings => 'Payments & invoices';

  @override
  String get invoicePrefix => 'Invoice prefix';

  @override
  String get nextInvoiceNumber => 'Next invoice number';

  @override
  String get nextInvoiceHint => 'Goes up by one with each new sale.';

  @override
  String get shopProfileSaved => 'Shop profile saved';

  @override
  String get gstRate => 'GST rate';

  @override
  String get hsnCode => 'HSN code';

  @override
  String get sacCode => 'SAC code';

  @override
  String get invalidHsnCode => 'Use 4 to 8 digits.';

  @override
  String gstRatePercent(String rate) {
    return 'GST $rate%';
  }

  @override
  String get shareInvoice => 'Share invoice';

  @override
  String get invoiceFailed => 'Couldn\'t create the invoice.';

  @override
  String get newPurchase => 'New purchase';

  @override
  String get purchaseDetails => 'Purchase details';

  @override
  String get purchaseSupplierName => 'Supplier name';

  @override
  String get purchaseSupplierPhone => 'Supplier phone';

  @override
  String get purchaseBillNumber => 'Bill number';

  @override
  String purchaseBillNo(String number) {
    return 'Bill $number';
  }

  @override
  String get purchaseNoSupplier => 'No supplier';

  @override
  String get purchaseAddItem => 'Add item';

  @override
  String purchaseAddNamed(String name) {
    return 'Add \"$name\" as a new item';
  }

  @override
  String get purchaseItemsRequired => 'Add at least one item with a quantity.';

  @override
  String get purchaseUpdateCost => 'Update product cost price';

  @override
  String get purchaseUpdateCostHint =>
      'Products get this bill\'s unit cost as their cost price';

  @override
  String get purchaseSaved => 'Purchase saved';

  @override
  String get deletePurchaseTitle => 'Delete purchase?';

  @override
  String get deletePurchaseMessage =>
      'Stock added by this purchase will be taken back out.';

  @override
  String get recordDate => 'Date';

  @override
  String get newExpense => 'New expense';

  @override
  String get editExpense => 'Edit expense';

  @override
  String get expenseAmount => 'Amount';

  @override
  String get expenseCategory => 'Category';

  @override
  String get expenseEnterAmount => 'Enter an amount above zero.';

  @override
  String get deleteExpenseTitle => 'Delete expense?';

  @override
  String get deleteExpenseMessage =>
      'This expense will be removed from your records.';

  @override
  String get expenseRent => 'Rent';

  @override
  String get expenseSalary => 'Salary';

  @override
  String get expenseTransport => 'Transport';

  @override
  String get expenseElectricity => 'Electricity';

  @override
  String get expenseSupplies => 'Supplies';

  @override
  String get expenseOther => 'Other';

  @override
  String get previousMonth => 'Previous month';

  @override
  String get nextMonth => 'Next month';

  @override
  String get netProfit => 'Net profit';

  @override
  String get barcodeNotFound => 'No product with this barcode';

  @override
  String get barcodeScanHint => 'Point the camera at a barcode';

  @override
  String get cameraAccessNeeded => 'Camera access needed';

  @override
  String get cameraAccessBody =>
      'Allow camera access in Settings to scan barcodes.';

  @override
  String get openSettings => 'Open Settings';

  @override
  String get scannerUnavailable => 'Scanning is not available on this device.';

  @override
  String get flashlight => 'Flashlight';

  @override
  String barcodeAdded(String name) {
    return '$name added';
  }

  @override
  String get assistant => 'Assistant';

  @override
  String get aiProviderSection => 'Provider';

  @override
  String get aiYourProviders => 'Your providers';

  @override
  String get aiAddProvider => 'Add provider';

  @override
  String get aiEditProvider => 'Edit provider';

  @override
  String get aiKeysStoredSafely =>
      'API keys are kept securely on this phone and are never backed up.';

  @override
  String get aiNoModel => 'No model chosen';

  @override
  String get aiProviderName => 'Name';

  @override
  String get aiProviderNameHint => 'My server';

  @override
  String get aiEndpoint => 'Endpoint';

  @override
  String get aiEndpointInvalid => 'Enter a full address starting with https://';

  @override
  String get aiCustomEndpointWarning =>
      'Your shop data used by the assistant is sent to this address. Only use one you trust.';

  @override
  String get aiApiKey => 'API key';

  @override
  String get aiApiKeyHint => 'Paste your API key';

  @override
  String get aiApiKeyKept => 'Saved. Leave empty to keep it.';

  @override
  String get aiGetKey => 'Get a key';

  @override
  String get aiModel => 'Model';

  @override
  String get aiModelHint => 'Choose or type a model';

  @override
  String get aiLoadModels => 'Load';

  @override
  String get aiChooseModel => 'Choose a model';

  @override
  String get aiNoModelsFound => 'No models found for this key.';

  @override
  String get aiSearchModels => 'Search models';

  @override
  String get aiTest => 'Check connection';

  @override
  String get aiTesting => 'Checking…';

  @override
  String get aiTestReady =>
      'Connected. This model can use the assistant\'s actions.';

  @override
  String get aiTestNoTools =>
      'Connected, but this model can\'t use the assistant\'s actions. Choose another model.';

  @override
  String get aiErrorAuth => 'The API key was rejected.';

  @override
  String get aiErrorRateLimit =>
      'Too many requests or no credit left on this key.';

  @override
  String get aiErrorModel => 'This model isn\'t available for this key.';

  @override
  String get aiErrorNetwork =>
      'Couldn\'t connect. Check the internet and the endpoint.';

  @override
  String aiErrorOther(String message) {
    return 'The provider returned an error: $message';
  }

  @override
  String get aiDeleteProvider => 'Delete provider';

  @override
  String aiDeleteProviderMessage(String name) {
    return '$name and its API key will be removed from this phone.';
  }

  @override
  String get aiProviderOpenRouterHint => 'Many models with one key';

  @override
  String get aiProviderCustomHint => 'Any OpenAI-compatible endpoint';

  @override
  String get aiChooseProvider => 'Choose a provider';

  @override
  String get assistantInputHint => 'Ask about sales, dues or stock';

  @override
  String get assistantListening => 'Listening…';

  @override
  String get assistantDecideFirst => 'Confirm or cancel above first';

  @override
  String get assistantSend => 'Send';

  @override
  String get assistantSpeak => 'Speak';

  @override
  String get assistantStopListening => 'Stop listening';

  @override
  String get assistantThinking => 'Thinking';

  @override
  String get assistantConfirm => 'Confirm';

  @override
  String get assistantConfirmed => 'Confirmed';

  @override
  String get assistantCancelled => 'Cancelled';

  @override
  String get assistantTryAgain => 'Try again';

  @override
  String get assistantNotSetUp => 'Choose an AI provider to start.';

  @override
  String get assistantChooseProvider => 'Choose AI provider';

  @override
  String get assistantAiSettings => 'AI settings';

  @override
  String get premiumTitle => 'Salescheck Premium';

  @override
  String get premiumRowSubtitle => 'AI chat with your own AI provider';

  @override
  String get premiumActive => 'Active';

  @override
  String get premiumHeadline => 'Get more from Salescheck';

  @override
  String get premiumSubhead => 'An AI assistant for your shop.';

  @override
  String get premiumBenefitAssistant =>
      'Ask about your sales, dues and stock in chat';

  @override
  String get premiumMonthly => 'Monthly';

  @override
  String get premiumYearly => 'Yearly';

  @override
  String premiumPerMonth(String price) {
    return '$price / month';
  }

  @override
  String premiumPerYear(String price) {
    return '$price / year';
  }

  @override
  String premiumSave(int percent) {
    return 'Save $percent%';
  }

  @override
  String get premiumSubscribe => 'Subscribe';

  @override
  String get premiumRestore => 'Restore purchases';

  @override
  String get premiumRestored => 'Premium restored.';

  @override
  String get premiumNothingToRestore =>
      'No Premium subscription was found for this store account.';

  @override
  String get premiumWelcome => 'Welcome to Premium!';

  @override
  String get premiumPending => 'Waiting for the store to confirm your payment.';

  @override
  String get premiumPurchaseFailed =>
      'The purchase didn\'t go through. You haven\'t been charged.';

  @override
  String get premiumAlreadyOwned =>
      'This store account already has Premium. Tap Restore purchases.';

  @override
  String get premiumUnconfirmed =>
      'We couldn\'t confirm the purchase yet. If you were charged, tap Restore purchases.';

  @override
  String get premiumRestoreFailed =>
      'Couldn\'t reach the store. Check your internet and try again.';

  @override
  String get premiumNotOnDevice => 'Premium isn\'t available on this device.';

  @override
  String get premiumUnavailable =>
      'Premium isn\'t available right now. Check your internet and try again.';

  @override
  String get premiumYouAreOn => 'You\'re on Premium';

  @override
  String premiumRenewsOn(String date) {
    return 'Renews on $date';
  }

  @override
  String premiumEndsOn(String date) {
    return 'Ends on $date';
  }

  @override
  String get premiumManage => 'Manage subscription';

  @override
  String get premiumLegalApple =>
      'Payment is charged to your Apple ID. The subscription renews automatically unless you cancel it at least 24 hours before the end of the period. Manage or cancel it in your App Store account settings.';

  @override
  String get premiumLegalGoogle =>
      'Payment is charged to your Google Play account. The subscription renews automatically until you cancel it. Manage or cancel it in Google Play.';

  @override
  String get premiumPrivacy => 'Privacy Policy';

  @override
  String get premiumTerms => 'Terms of Use';

  @override
  String get assistantUpgradePremium => 'Upgrade to Premium';

  @override
  String get assistantMicDenied =>
      'Allow the microphone in Settings to speak to the Assistant.';

  @override
  String get assistantSpeechUnavailable =>
      'Speaking isn\'t available on this phone.';

  @override
  String get aiPayment => 'Payment';

  @override
  String get aiAmount => 'Amount';

  @override
  String get aiDue => 'Due';

  @override
  String get aiDueNow => 'Due now';

  @override
  String get aiDueAfter => 'Due after';

  @override
  String get aiWalkIn => 'Walk-in customer';

  @override
  String aiStockLeft(String product, String left) {
    return '$product: only $left left';
  }

  @override
  String aiBelowZero(String product) {
    return '$product will go below zero';
  }

  @override
  String get assistantSettingsTitle => 'Assistant settings';

  @override
  String get assistantHistorySection => 'Chat history';

  @override
  String get assistantKeepHistory => 'Keep chat history';

  @override
  String get assistantKeepHistoryHint =>
      'Saved on this phone only, not in backups.';

  @override
  String get assistantStopSavingTitle => 'Stop saving chats?';

  @override
  String get assistantStopSavingMessage =>
      'New chats won\'t be saved. Delete the chats already saved on this phone too?';

  @override
  String get assistantKeepSaved => 'Keep them';

  @override
  String get assistantDeleteSaved => 'Delete chats';

  @override
  String get assistantChats => 'Chats';

  @override
  String get assistantNewChat => 'New chat';

  @override
  String get assistantExpired => 'Expired: nothing was changed';

  @override
  String get assistantSelect => 'Select';

  @override
  String get assistantSelectAll => 'Select all';

  @override
  String get assistantDeselectAll => 'Deselect all';

  @override
  String get assistantSearchChats => 'Search chats';

  @override
  String get assistantDeleteChatsMessage =>
      'They\'ll be removed from this phone. This can\'t be undone.';

  @override
  String get assistantDeleteAllChats => 'Delete all chats';

  @override
  String get assistantDeleteAllChatsTitle => 'Delete all chats?';

  @override
  String get yesterday => 'Yesterday';

  @override
  String assistantSelectedCount(int count) {
    return '$count selected';
  }

  @override
  String assistantDeleteChatsTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Delete $count chats?',
      one: 'Delete 1 chat?',
    );
    return '$_temp0';
  }

  @override
  String get autoSyncOff => 'Off';

  @override
  String get autoSyncDaily => 'Daily';

  @override
  String get autoSyncOffHint => 'Never back up automatically';

  @override
  String get autoSyncDailyHint => 'Back up every day';

  @override
  String get autoSyncWeeklyHint => 'Back up once a week';

  @override
  String get autoSyncMonthlyHint => 'Back up once a month';

  @override
  String get selectCurrency => 'Select Currency';

  @override
  String get currencyInr => 'Indian Rupee';

  @override
  String get currencyUsd => 'US Dollar';

  @override
  String get settingsUpdated => 'Settings updated';

  @override
  String get chooseBackup => 'Choose Backup';

  @override
  String get success => 'Success';

  @override
  String get unknownDate => 'Unknown date';

  @override
  String currencyChangedTo(String code) {
    return 'Currency changed to $code';
  }

  @override
  String get aiProdAdjustStock => 'Adjust stock';

  @override
  String get aiProdArchiveProduct => 'Archive product';

  @override
  String get aiProdChangePrices => 'Change prices';

  @override
  String get aiProdName => 'Name';

  @override
  String get aiProdHsnCode => 'HSN/SAC code';

  @override
  String get aiProdStock => 'Stock';

  @override
  String get aiProdChange => 'Change';

  @override
  String get aiProdReason => 'Reason';

  @override
  String get aiProdPrice => 'Price';

  @override
  String get aiProdRoundTo => 'Round to';

  @override
  String get aiProdWhatHappens => 'What happens';

  @override
  String get aiProdNone => 'None';

  @override
  String get aiProdWillArchive =>
      'Archived: hidden from the catalogue, past records keep it';

  @override
  String get aiProdWillDelete =>
      'Deleted for good (never used in a sale or purchase)';

  @override
  String get aiProdWillDeleteOrArchive =>
      'Deleted, or archived if a purchase uses it';

  @override
  String aiProdFromTo(String from, String to) {
    return '$from → $to';
  }

  @override
  String aiProdPercent(String rate) {
    return '$rate%';
  }

  @override
  String aiProdQtyWithUnit(String qty, String unit) {
    return '$qty $unit';
  }

  @override
  String aiProdSellingBelowCost(String product) {
    return '$product sells for less than it costs';
  }

  @override
  String aiProdMoreProducts(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '+$count more',
      one: '+1 more',
    );
    return '$_temp0';
  }

  @override
  String get aiReportCustomerDuesTitle => 'Customer dues';

  @override
  String aiReportFileNameRange(String title, String from, String to) {
    return '$title $from to $to';
  }

  @override
  String aiReportFileNameOn(String title, String date) {
    return '$title $date';
  }

  @override
  String get aiReportPeriod => 'Period';

  @override
  String get aiReportAsOf => 'As of';

  @override
  String get aiReportGeneratedOn => 'Generated on';

  @override
  String aiReportDateRange(String from, String to) {
    return '$from to $to';
  }

  @override
  String aiReportPageOf(int page, int pages) {
    return 'Page $page of $pages';
  }

  @override
  String get aiReportNoRows => 'Nothing to show.';

  @override
  String get aiReportTotals => 'Totals';

  @override
  String get aiReportCollected => 'Collected';

  @override
  String get aiReportStillDue => 'Still due';

  @override
  String get aiReportStockValue => 'Stock value (at cost)';

  @override
  String get aiReportTotalSpent => 'Total spent';

  @override
  String get aiReportInvoice => 'Invoice';

  @override
  String get aiReportPhone => 'Phone';

  @override
  String get aiReportPaid => 'Paid';

  @override
  String get aiReportDueSales => 'Unpaid sales';

  @override
  String get aiReportLastSale => 'Last sale';

  @override
  String get aiReportGstRate => 'GST %';

  @override
  String get aiReportHsnCode => 'HSN/SAC';

  @override
  String get aiReportBillNo => 'Bill no.';

  @override
  String aiReportItemLine(String name, String quantity) {
    return '$name x $quantity';
  }

  @override
  String get aiBizUpdateProfile => 'Update shop profile';

  @override
  String aiBizStateFromGstin(String state) {
    return 'State set from the GSTIN: $state';
  }

  @override
  String get aiRecCustomerType => 'Type';

  @override
  String get aiRecSupplier => 'Supplier';

  @override
  String get aiRecYes => 'Yes';

  @override
  String get aiRecNo => 'No';

  @override
  String aiRecItemLine(String qty, String item) {
    return '$qty × $item';
  }

  @override
  String aiRecEachCost(String unitCost, String lineTotal) {
    return '$unitCost each · $lineTotal';
  }

  @override
  String aiRecStockOf(String product) {
    return '$product stock';
  }

  @override
  String aiRecCostPriceOf(String product) {
    return '$product cost price';
  }

  @override
  String aiRecToday(String date) {
    return '$date (today)';
  }

  @override
  String aiRecNotInCatalogue(String items) {
    return 'Not in your products, so no stock changes: $items';
  }

  @override
  String get aiFilePdf => 'PDF';

  @override
  String get aiFileSheet => 'Sheet';

  @override
  String get aiFileGone => 'No longer on this phone';

  @override
  String get aiFileShareFailed => 'Couldn\'t share the file.';

  @override
  String get backupFileTitle => 'Save backup file';

  @override
  String get backupFileSubtitle =>
      'All your data in one file. Keep it private.';

  @override
  String get restoreFileTitle => 'Restore from file';

  @override
  String get restoreFileSubtitle => 'Open a Salescheck backup file';

  @override
  String get restoreConfirmTitle => 'Replace all data?';

  @override
  String get restoreConfirmHint =>
      'Everything in Salescheck will be replaced with this backup.';

  @override
  String restoreBackupFrom(String date) {
    return 'Backup from $date';
  }

  @override
  String get restoreReplaceAction => 'Replace my data';

  @override
  String get backupPreparing => 'Preparing backup…';

  @override
  String get backupRestoring => 'Restoring…';

  @override
  String get backupRestored => 'Your data is restored.';

  @override
  String get backupNotValid => 'This file isn\'t a Salescheck backup.';

  @override
  String get backupNeedsUpdate =>
      'This backup is from a newer version of Salescheck. Update the app, then try again.';

  @override
  String get backupFailed => 'Couldn\'t make the backup.';

  @override
  String get restoreFailed => 'Couldn\'t restore. Your data is unchanged.';

  @override
  String get paneSelectSale => 'Select a sale to see its details.';

  @override
  String get paneSelectCustomer =>
      'Select a customer to see their sales and dues.';

  @override
  String get paneSelectProduct => 'Select a product to edit it.';

  @override
  String get premiumBenefitOwnKey =>
      'Use your own AI provider: Gemini, ChatGPT, Claude and more';

  @override
  String get premiumBenefitPrivate =>
      'Your key stays on this device. Chats go straight to your provider.';

  @override
  String get assistantPremiumRequired =>
      'AI chat is part of Salescheck Premium.';

  @override
  String get aiChatTitle => 'AI chat';

  @override
  String get aiChatLocked => 'Included with Premium';

  @override
  String get bulkMenuLabel => 'Import and export';

  @override
  String get bulkImport => 'Import from a sheet';

  @override
  String get bulkImportHint =>
      'Add or update from a CSV file (Excel or Google Sheets)';

  @override
  String get bulkImportSalesHint =>
      'Add past sales from a CSV file. Stock doesn\'t change.';

  @override
  String get bulkTemplate => 'Download template';

  @override
  String get bulkTemplateHint =>
      'A CSV with the columns to fill in, and examples';

  @override
  String get bulkExport => 'Export';

  @override
  String get bulkExportHint => 'Everything as a CSV file you can open in Excel';

  @override
  String get bulkSaved => 'Saved.';

  @override
  String get bulkSaveFailed => 'Couldn\'t save the file.';

  @override
  String get bulkReadFailed =>
      'Couldn\'t read this file. Save it as CSV and try again.';

  @override
  String get bulkPreviewTitle => 'Ready to import';

  @override
  String get bulkNothing => 'Nothing to import from this file.';

  @override
  String bulkWillAdd(int count) {
    return '$count new';
  }

  @override
  String bulkWillUpdate(int count) {
    return '$count updated';
  }

  @override
  String bulkUnchanged(int count) {
    return '$count already in the app';
  }

  @override
  String bulkSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count rows skipped',
      one: '1 row skipped',
    );
    return '$_temp0';
  }

  @override
  String get bulkImportButton => 'Import';

  @override
  String bulkImported(int count) {
    return 'Imported $count.';
  }

  @override
  String bulkSomeFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count rows couldn\'t be saved.',
      one: '1 row couldn\'t be saved.',
    );
    return '$_temp0';
  }

  @override
  String bulkIssueRow(int line, String problem) {
    return 'Row $line: $problem';
  }

  @override
  String get bulkIssueNoHeader =>
      'The first row needs the column names from the template.';

  @override
  String get bulkIssueMissingName => 'name is empty';

  @override
  String get bulkIssueMissingPhone => 'phone is missing';

  @override
  String get bulkIssueMissingItem => 'item is empty';

  @override
  String bulkIssueBadNumber(String column) {
    return '$column isn\'t a number';
  }

  @override
  String get bulkIssueBadDate => 'date not understood (write it as 2026-11-13)';

  @override
  String get bulkIssuePayLaterPhone => 'pay later needs the customer’s phone';

  @override
  String get bulkIssueDuplicate => 'repeats an earlier row or an existing name';

  @override
  String get bulkIssueBarcode => 'barcode belongs to another product';

  @override
  String get bulkIssueFailed => 'couldn\'t be saved';

  @override
  String get appUpdateAvailableTitle => 'Update available';

  @override
  String get appUpdateAvailableMessage =>
      'A new version of Salescheck is ready.';

  @override
  String appUpdateVersion(String version) {
    return 'Version $version';
  }

  @override
  String get appUpdateAction => 'Update';

  @override
  String get appUpdateLater => 'Later';

  @override
  String get appUpdateDownloadedTitle => 'Update downloaded';

  @override
  String get appUpdateDownloadedMessage =>
      'Restart Salescheck to finish updating.';

  @override
  String get appUpdateRestart => 'Restart';
}
