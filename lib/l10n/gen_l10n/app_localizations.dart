import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_as.dart';
import 'app_localizations_bn.dart';
import 'app_localizations_en.dart';
import 'app_localizations_hi.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'gen_l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('as'),
    Locale('bn'),
    Locale('en'),
    Locale('hi'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'Salescheck'**
  String get appTitle;

  /// No description provided for @selectLanguage.
  ///
  /// In en, this message translates to:
  /// **'Select Language'**
  String get selectLanguage;

  /// No description provided for @chooseLanguageSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Choose your preferred language for the app'**
  String get chooseLanguageSubtitle;

  /// No description provided for @continueButton.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get continueButton;

  /// No description provided for @welcomeToSalescheck.
  ///
  /// In en, this message translates to:
  /// **'Welcome to Salescheck'**
  String get welcomeToSalescheck;

  /// No description provided for @availableLanguages.
  ///
  /// In en, this message translates to:
  /// **'Available Languages'**
  String get availableLanguages;

  /// No description provided for @done.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get done;

  /// No description provided for @sales.
  ///
  /// In en, this message translates to:
  /// **'Sales'**
  String get sales;

  /// No description provided for @paid.
  ///
  /// In en, this message translates to:
  /// **'Paid'**
  String get paid;

  /// No description provided for @payLater.
  ///
  /// In en, this message translates to:
  /// **'Pay Later'**
  String get payLater;

  /// No description provided for @today.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get today;

  /// No description provided for @weekly.
  ///
  /// In en, this message translates to:
  /// **'Weekly'**
  String get weekly;

  /// No description provided for @monthly.
  ///
  /// In en, this message translates to:
  /// **'Monthly'**
  String get monthly;

  /// No description provided for @completeHistory.
  ///
  /// In en, this message translates to:
  /// **'Complete History'**
  String get completeHistory;

  /// No description provided for @dateRange.
  ///
  /// In en, this message translates to:
  /// **'Date Range'**
  String get dateRange;

  /// No description provided for @newSale.
  ///
  /// In en, this message translates to:
  /// **'New Sale'**
  String get newSale;

  /// No description provided for @editSale.
  ///
  /// In en, this message translates to:
  /// **'Edit Sale'**
  String get editSale;

  /// No description provided for @productAndPrice.
  ///
  /// In en, this message translates to:
  /// **'Product & Price'**
  String get productAndPrice;

  /// No description provided for @paymentAndCustomer.
  ///
  /// In en, this message translates to:
  /// **'Payment & Customer'**
  String get paymentAndCustomer;

  /// No description provided for @photosAndNotes.
  ///
  /// In en, this message translates to:
  /// **'Photos & Notes'**
  String get photosAndNotes;

  /// No description provided for @productInformation.
  ///
  /// In en, this message translates to:
  /// **'Product Information'**
  String get productInformation;

  /// No description provided for @productName.
  ///
  /// In en, this message translates to:
  /// **'Product Name'**
  String get productName;

  /// No description provided for @pricingAndProfit.
  ///
  /// In en, this message translates to:
  /// **'Pricing & Profit'**
  String get pricingAndProfit;

  /// No description provided for @costPrice.
  ///
  /// In en, this message translates to:
  /// **'Cost Price'**
  String get costPrice;

  /// No description provided for @sellingPrice.
  ///
  /// In en, this message translates to:
  /// **'Selling Price'**
  String get sellingPrice;

  /// No description provided for @discountPercent.
  ///
  /// In en, this message translates to:
  /// **'Discount (%)'**
  String get discountPercent;

  /// No description provided for @finalPrice.
  ///
  /// In en, this message translates to:
  /// **'Final Price'**
  String get finalPrice;

  /// No description provided for @calculatedProfit.
  ///
  /// In en, this message translates to:
  /// **'Calculated Profit'**
  String get calculatedProfit;

  /// No description provided for @margin.
  ///
  /// In en, this message translates to:
  /// **'Margin'**
  String get margin;

  /// No description provided for @paymentDetails.
  ///
  /// In en, this message translates to:
  /// **'Payment Details'**
  String get paymentDetails;

  /// No description provided for @paymentStatus.
  ///
  /// In en, this message translates to:
  /// **'Payment Status'**
  String get paymentStatus;

  /// No description provided for @method.
  ///
  /// In en, this message translates to:
  /// **'Method'**
  String get method;

  /// No description provided for @cash.
  ///
  /// In en, this message translates to:
  /// **'Cash'**
  String get cash;

  /// No description provided for @online.
  ///
  /// In en, this message translates to:
  /// **'Online'**
  String get online;

  /// No description provided for @customerDetails.
  ///
  /// In en, this message translates to:
  /// **'Customer Details'**
  String get customerDetails;

  /// No description provided for @customerName.
  ///
  /// In en, this message translates to:
  /// **'Customer Name'**
  String get customerName;

  /// No description provided for @phoneNumber.
  ///
  /// In en, this message translates to:
  /// **'Phone Number'**
  String get phoneNumber;

  /// No description provided for @additionalInfo.
  ///
  /// In en, this message translates to:
  /// **'Additional Info'**
  String get additionalInfo;

  /// No description provided for @notes.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get notes;

  /// No description provided for @receiptPhotos.
  ///
  /// In en, this message translates to:
  /// **'Receipt / Product Photos'**
  String get receiptPhotos;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @update.
  ///
  /// In en, this message translates to:
  /// **'Update'**
  String get update;

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// No description provided for @profile.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get profile;

  /// No description provided for @preferences.
  ///
  /// In en, this message translates to:
  /// **'Preferences'**
  String get preferences;

  /// No description provided for @currency.
  ///
  /// In en, this message translates to:
  /// **'Currency'**
  String get currency;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @backupAndRestoration.
  ///
  /// In en, this message translates to:
  /// **'Backup & Restoration'**
  String get backupAndRestoration;

  /// No description provided for @googleDrive.
  ///
  /// In en, this message translates to:
  /// **'Google Drive'**
  String get googleDrive;

  /// No description provided for @autoSync.
  ///
  /// In en, this message translates to:
  /// **'Auto-Sync'**
  String get autoSync;

  /// No description provided for @backupNow.
  ///
  /// In en, this message translates to:
  /// **'Backup Now'**
  String get backupNow;

  /// No description provided for @restoreData.
  ///
  /// In en, this message translates to:
  /// **'Restore Data'**
  String get restoreData;

  /// No description provided for @analytics.
  ///
  /// In en, this message translates to:
  /// **'Analytics'**
  String get analytics;

  /// No description provided for @customers.
  ///
  /// In en, this message translates to:
  /// **'Customers'**
  String get customers;

  /// No description provided for @home.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get home;

  /// No description provided for @transactions.
  ///
  /// In en, this message translates to:
  /// **'Transactions'**
  String get transactions;

  /// No description provided for @salesHistory.
  ///
  /// In en, this message translates to:
  /// **'Sales History'**
  String get salesHistory;

  /// No description provided for @overview.
  ///
  /// In en, this message translates to:
  /// **'Overview'**
  String get overview;

  /// No description provided for @salesTrend.
  ///
  /// In en, this message translates to:
  /// **'Sales Trend'**
  String get salesTrend;

  /// No description provided for @paymentMethods.
  ///
  /// In en, this message translates to:
  /// **'Payment Methods'**
  String get paymentMethods;

  /// No description provided for @recentSales.
  ///
  /// In en, this message translates to:
  /// **'Recent Sales'**
  String get recentSales;

  /// No description provided for @totalSales.
  ///
  /// In en, this message translates to:
  /// **'Total Sales'**
  String get totalSales;

  /// No description provided for @totalProfit.
  ///
  /// In en, this message translates to:
  /// **'Total Profit'**
  String get totalProfit;

  /// No description provided for @outstandingAmount.
  ///
  /// In en, this message translates to:
  /// **'Outstanding Amount'**
  String get outstandingAmount;

  /// No description provided for @noSalesFound.
  ///
  /// In en, this message translates to:
  /// **'No sales recorded yet.'**
  String get noSalesFound;

  /// No description provided for @sendReminder.
  ///
  /// In en, this message translates to:
  /// **'Send Reminder'**
  String get sendReminder;

  /// No description provided for @enterProductName.
  ///
  /// In en, this message translates to:
  /// **'Enter a product name.'**
  String get enterProductName;

  /// No description provided for @enterValidCostPrice.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid cost price.'**
  String get enterValidCostPrice;

  /// No description provided for @enterValidSellingPrice.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid selling price.'**
  String get enterValidSellingPrice;

  /// No description provided for @enterCustomerNamePayLater.
  ///
  /// In en, this message translates to:
  /// **'Enter customer name for Pay Later.'**
  String get enterCustomerNamePayLater;

  /// No description provided for @enterCustomerPhonePayLater.
  ///
  /// In en, this message translates to:
  /// **'Enter customer phone for Pay Later.'**
  String get enterCustomerPhonePayLater;

  /// No description provided for @phoneRequiredWithName.
  ///
  /// In en, this message translates to:
  /// **'Phone number is required when customer name is provided.'**
  String get phoneRequiredWithName;

  /// No description provided for @enterValidFinalPrice.
  ///
  /// In en, this message translates to:
  /// **'Final price must be a valid number.'**
  String get enterValidFinalPrice;

  /// No description provided for @enterCountryCode.
  ///
  /// In en, this message translates to:
  /// **'Enter country code (e.g. +91).'**
  String get enterCountryCode;

  /// No description provided for @paymentMethod.
  ///
  /// In en, this message translates to:
  /// **'Payment Method'**
  String get paymentMethod;

  /// No description provided for @paymentReceived.
  ///
  /// In en, this message translates to:
  /// **'Payment received'**
  String get paymentReceived;

  /// No description provided for @customerOwesPayment.
  ///
  /// In en, this message translates to:
  /// **'Customer owes payment'**
  String get customerOwesPayment;

  /// No description provided for @physicalCurrency.
  ///
  /// In en, this message translates to:
  /// **'Physical currency'**
  String get physicalCurrency;

  /// No description provided for @upiCardTransfer.
  ///
  /// In en, this message translates to:
  /// **'UPI, card, transfer'**
  String get upiCardTransfer;

  /// No description provided for @addPhoto.
  ///
  /// In en, this message translates to:
  /// **'Add Photo'**
  String get addPhoto;

  /// No description provided for @gallery.
  ///
  /// In en, this message translates to:
  /// **'Gallery'**
  String get gallery;

  /// No description provided for @chooseFromLibrary.
  ///
  /// In en, this message translates to:
  /// **'Choose from existing photo library'**
  String get chooseFromLibrary;

  /// No description provided for @camera.
  ///
  /// In en, this message translates to:
  /// **'Camera'**
  String get camera;

  /// No description provided for @takeNewPhoto.
  ///
  /// In en, this message translates to:
  /// **'Take a new photo with camera'**
  String get takeNewPhoto;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @unknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get unknown;

  /// No description provided for @customer.
  ///
  /// In en, this message translates to:
  /// **'Customer'**
  String get customer;

  /// No description provided for @error.
  ///
  /// In en, this message translates to:
  /// **'Error: {message}'**
  String error(String message);

  /// No description provided for @required.
  ///
  /// In en, this message translates to:
  /// **'Required'**
  String get required;

  /// No description provided for @deleted.
  ///
  /// In en, this message translates to:
  /// **'Deleted'**
  String get deleted;

  /// No description provided for @saleDeleted.
  ///
  /// In en, this message translates to:
  /// **'Sale deleted'**
  String get saleDeleted;

  /// No description provided for @saved.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get saved;

  /// No description provided for @saleRecorded.
  ///
  /// In en, this message translates to:
  /// **'Sale recorded!'**
  String get saleRecorded;

  /// No description provided for @updated.
  ///
  /// In en, this message translates to:
  /// **'Updated'**
  String get updated;

  /// No description provided for @saleUpdated.
  ///
  /// In en, this message translates to:
  /// **'Sale updated!'**
  String get saleUpdated;

  /// No description provided for @confirmDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete Sale?'**
  String get confirmDeleteTitle;

  /// No description provided for @confirmDeleteContent.
  ///
  /// In en, this message translates to:
  /// **'This action cannot be undone.'**
  String get confirmDeleteContent;

  /// No description provided for @pricing.
  ///
  /// In en, this message translates to:
  /// **'Pricing'**
  String get pricing;

  /// No description provided for @discount.
  ///
  /// In en, this message translates to:
  /// **'Discount'**
  String get discount;

  /// No description provided for @recordedOn.
  ///
  /// In en, this message translates to:
  /// **'Recorded on {dateTime}'**
  String recordedOn(String dateTime);

  /// No description provided for @noSalesFoundForFilter.
  ///
  /// In en, this message translates to:
  /// **'No {filter} sales found'**
  String noSalesFoundForFilter(String filter);

  /// No description provided for @loss.
  ///
  /// In en, this message translates to:
  /// **'Loss'**
  String get loss;

  /// No description provided for @profit.
  ///
  /// In en, this message translates to:
  /// **'Profit'**
  String get profit;

  /// No description provided for @count.
  ///
  /// In en, this message translates to:
  /// **'Count'**
  String get count;

  /// No description provided for @updateSale.
  ///
  /// In en, this message translates to:
  /// **'Update Sale'**
  String get updateSale;

  /// No description provided for @searchCustomers.
  ///
  /// In en, this message translates to:
  /// **'Search customers...'**
  String get searchCustomers;

  /// No description provided for @noCustomersYet.
  ///
  /// In en, this message translates to:
  /// **'No customers yet'**
  String get noCustomersYet;

  /// No description provided for @noCustomersSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Customers with \"Pay Later\" sales\nwill appear here.'**
  String get noCustomersSubtitle;

  /// No description provided for @totalOutstanding.
  ///
  /// In en, this message translates to:
  /// **'Total Outstanding'**
  String get totalOutstanding;

  /// No description provided for @due.
  ///
  /// In en, this message translates to:
  /// **'due'**
  String get due;

  /// No description provided for @paidOff.
  ///
  /// In en, this message translates to:
  /// **'Paid Off'**
  String get paidOff;

  /// No description provided for @creditCleared.
  ///
  /// In en, this message translates to:
  /// **'Credit Cleared!'**
  String get creditCleared;

  /// No description provided for @credit.
  ///
  /// In en, this message translates to:
  /// **'Credit'**
  String get credit;

  /// No description provided for @salesCount.
  ///
  /// In en, this message translates to:
  /// **'{count} sales'**
  String salesCount(int count);

  /// No description provided for @totalSpent.
  ///
  /// In en, this message translates to:
  /// **'Total Spent'**
  String get totalSpent;

  /// No description provided for @totalLoss.
  ///
  /// In en, this message translates to:
  /// **'Total Loss'**
  String get totalLoss;

  /// No description provided for @yourProfit.
  ///
  /// In en, this message translates to:
  /// **'Your Profit'**
  String get yourProfit;

  /// No description provided for @pending.
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get pending;

  /// No description provided for @salesForThisCustomer.
  ///
  /// In en, this message translates to:
  /// **'Sales for this customer\nwill appear here.'**
  String get salesForThisCustomer;

  /// No description provided for @exportPdf.
  ///
  /// In en, this message translates to:
  /// **'Export PDF'**
  String get exportPdf;

  /// No description provided for @revenue.
  ///
  /// In en, this message translates to:
  /// **'Revenue'**
  String get revenue;

  /// No description provided for @totalTransactions.
  ///
  /// In en, this message translates to:
  /// **'Total Transactions'**
  String get totalTransactions;

  /// No description provided for @profitTrend.
  ///
  /// In en, this message translates to:
  /// **'Profit Trend'**
  String get profitTrend;

  /// No description provided for @top5.
  ///
  /// In en, this message translates to:
  /// **'Top 5'**
  String get top5;

  /// No description provided for @noDataForPeriod.
  ///
  /// In en, this message translates to:
  /// **'No data for {period}'**
  String noDataForPeriod(String period);

  /// No description provided for @salesRecordedInThisPeriod.
  ///
  /// In en, this message translates to:
  /// **'Sales recorded in this period\nwill appear here.'**
  String get salesRecordedInThisPeriod;

  /// No description provided for @setProfileSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Set your name and business name'**
  String get setProfileSubtitle;

  /// No description provided for @chooseCurrencySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Choose your transaction currency'**
  String get chooseCurrencySubtitle;

  /// No description provided for @connected.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get connected;

  /// No description provided for @disconnected.
  ///
  /// In en, this message translates to:
  /// **'Disconnected'**
  String get disconnected;

  /// No description provided for @lastSync.
  ///
  /// In en, this message translates to:
  /// **'Last synced: {dateTime}'**
  String lastSync(String dateTime);

  /// No description provided for @syncFailed.
  ///
  /// In en, this message translates to:
  /// **'Sync failed'**
  String get syncFailed;

  /// No description provided for @ownerName.
  ///
  /// In en, this message translates to:
  /// **'Owner Name'**
  String get ownerName;

  /// No description provided for @businessName.
  ///
  /// In en, this message translates to:
  /// **'Business Name'**
  String get businessName;

  /// No description provided for @enterOwnerName.
  ///
  /// In en, this message translates to:
  /// **'Enter owner name'**
  String get enterOwnerName;

  /// No description provided for @enterBusinessName.
  ///
  /// In en, this message translates to:
  /// **'Enter business name'**
  String get enterBusinessName;

  /// No description provided for @connectedAs.
  ///
  /// In en, this message translates to:
  /// **'Connected as {email}'**
  String connectedAs(String email);

  /// No description provided for @connectToBackup.
  ///
  /// In en, this message translates to:
  /// **'Connect to backup your data'**
  String get connectToBackup;

  /// No description provided for @disconnectAccount.
  ///
  /// In en, this message translates to:
  /// **'Disconnect Google Account'**
  String get disconnectAccount;

  /// No description provided for @currentInterval.
  ///
  /// In en, this message translates to:
  /// **'Current interval: {interval}'**
  String currentInterval(String interval);

  /// No description provided for @uploadCurrentData.
  ///
  /// In en, this message translates to:
  /// **'Upload current data to Google Drive'**
  String get uploadCurrentData;

  /// No description provided for @chooseBackupToRestore.
  ///
  /// In en, this message translates to:
  /// **'Choose a backup to restore'**
  String get chooseBackupToRestore;

  /// No description provided for @autoSyncInterval.
  ///
  /// In en, this message translates to:
  /// **'Auto-Sync Interval'**
  String get autoSyncInterval;

  /// No description provided for @chooseBackupFrequency.
  ///
  /// In en, this message translates to:
  /// **'Choose how often your local data is backed up to Google Drive.'**
  String get chooseBackupFrequency;

  /// No description provided for @shopDetails.
  ///
  /// In en, this message translates to:
  /// **'Shop Details'**
  String get shopDetails;

  /// No description provided for @shopDetailsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'These details are used in payment reminders.'**
  String get shopDetailsSubtitle;

  /// No description provided for @saveDetails.
  ///
  /// In en, this message translates to:
  /// **'Save Details'**
  String get saveDetails;

  /// No description provided for @noBusinessName.
  ///
  /// In en, this message translates to:
  /// **'No business name added'**
  String get noBusinessName;

  /// No description provided for @status.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get status;

  /// No description provided for @optional.
  ///
  /// In en, this message translates to:
  /// **'Optional'**
  String get optional;

  /// No description provided for @enterName.
  ///
  /// In en, this message translates to:
  /// **'Enter name'**
  String get enterName;

  /// No description provided for @phoneWhatsapp.
  ///
  /// In en, this message translates to:
  /// **'Phone / WhatsApp'**
  String get phoneWhatsapp;

  /// No description provided for @notesHint.
  ///
  /// In en, this message translates to:
  /// **'Add any extra details...'**
  String get notesHint;

  /// No description provided for @photos.
  ///
  /// In en, this message translates to:
  /// **'Photos'**
  String get photos;

  /// No description provided for @saleSummary.
  ///
  /// In en, this message translates to:
  /// **'Sale Summary'**
  String get saleSummary;

  /// No description provided for @product.
  ///
  /// In en, this message translates to:
  /// **'Product'**
  String get product;

  /// No description provided for @next.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get next;

  /// No description provided for @estimatedProfit.
  ///
  /// In en, this message translates to:
  /// **'Estimated Profit'**
  String get estimatedProfit;

  /// No description provided for @estimatedLoss.
  ///
  /// In en, this message translates to:
  /// **'Estimated Loss'**
  String get estimatedLoss;

  /// No description provided for @searchSales.
  ///
  /// In en, this message translates to:
  /// **'Search sales...'**
  String get searchSales;

  /// No description provided for @records.
  ///
  /// In en, this message translates to:
  /// **'{count} records'**
  String records(int count);

  /// No description provided for @addProductPhotos.
  ///
  /// In en, this message translates to:
  /// **'Add Product Photos'**
  String get addProductPhotos;

  /// No description provided for @photoAttached.
  ///
  /// In en, this message translates to:
  /// **'{count} Photo Attached'**
  String photoAttached(int count);

  /// No description provided for @photosAttached.
  ///
  /// In en, this message translates to:
  /// **'{count} Photos Attached'**
  String photosAttached(int count);

  /// No description provided for @completeYourProfile.
  ///
  /// In en, this message translates to:
  /// **'Complete your profile'**
  String get completeYourProfile;

  /// No description provided for @completeProfileSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Add your details to personalize the reminder message.'**
  String get completeProfileSubtitle;

  /// No description provided for @yourName.
  ///
  /// In en, this message translates to:
  /// **'Your Name'**
  String get yourName;

  /// No description provided for @businessNameOptional.
  ///
  /// In en, this message translates to:
  /// **'Business Name (Optional)'**
  String get businessNameOptional;

  /// No description provided for @saveAndContinue.
  ///
  /// In en, this message translates to:
  /// **'Save & Continue'**
  String get saveAndContinue;

  /// No description provided for @sendReminderTo.
  ///
  /// In en, this message translates to:
  /// **'Send Reminder to {name}'**
  String sendReminderTo(String name);

  /// No description provided for @outstandingAmountLabel.
  ///
  /// In en, this message translates to:
  /// **'{amount} outstanding'**
  String outstandingAmountLabel(String amount);

  /// No description provided for @previewMessage.
  ///
  /// In en, this message translates to:
  /// **'Preview message'**
  String get previewMessage;

  /// No description provided for @sendSms.
  ///
  /// In en, this message translates to:
  /// **'Send SMS'**
  String get sendSms;

  /// No description provided for @share.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get share;

  /// No description provided for @editOwnerDetails.
  ///
  /// In en, this message translates to:
  /// **'Edit owner details'**
  String get editOwnerDetails;

  /// No description provided for @pleaseEnterYourName.
  ///
  /// In en, this message translates to:
  /// **'Please enter your name'**
  String get pleaseEnterYourName;

  /// No description provided for @numberFormat.
  ///
  /// In en, this message translates to:
  /// **'Number Format'**
  String get numberFormat;

  /// No description provided for @numberFormatHint.
  ///
  /// In en, this message translates to:
  /// **'How large amounts are shortened'**
  String get numberFormatHint;

  /// No description provided for @numberFormatIndian.
  ///
  /// In en, this message translates to:
  /// **'Indian · K, L, Cr'**
  String get numberFormatIndian;

  /// No description provided for @numberFormatInternational.
  ///
  /// In en, this message translates to:
  /// **'International · K, M, B'**
  String get numberFormatInternational;

  /// No description provided for @numberFormatFullNote.
  ///
  /// In en, this message translates to:
  /// **'Amounts below 1,000 always show in full.'**
  String get numberFormatFullNote;

  /// No description provided for @stepOfTotal.
  ///
  /// In en, this message translates to:
  /// **'Step {current} of {total}'**
  String stepOfTotal(int current, int total);

  /// No description provided for @products.
  ///
  /// In en, this message translates to:
  /// **'Products'**
  String get products;

  /// No description provided for @addProduct.
  ///
  /// In en, this message translates to:
  /// **'Add product'**
  String get addProduct;

  /// No description provided for @editProduct.
  ///
  /// In en, this message translates to:
  /// **'Edit product'**
  String get editProduct;

  /// No description provided for @deleteProduct.
  ///
  /// In en, this message translates to:
  /// **'Delete product'**
  String get deleteProduct;

  /// No description provided for @deleteProductConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete {name}? Past sales keep their records.'**
  String deleteProductConfirm(String name);

  /// No description provided for @productType.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get productType;

  /// No description provided for @typeStock.
  ///
  /// In en, this message translates to:
  /// **'Track stock'**
  String get typeStock;

  /// No description provided for @typeStockHint.
  ///
  /// In en, this message translates to:
  /// **'Count units and deduct them on each sale'**
  String get typeStockHint;

  /// No description provided for @typeNonStock.
  ///
  /// In en, this message translates to:
  /// **'No stock'**
  String get typeNonStock;

  /// No description provided for @typeNonStockHint.
  ///
  /// In en, this message translates to:
  /// **'Sell without counting units'**
  String get typeNonStockHint;

  /// No description provided for @typeService.
  ///
  /// In en, this message translates to:
  /// **'Service'**
  String get typeService;

  /// No description provided for @typeServiceHint.
  ///
  /// In en, this message translates to:
  /// **'Work or time, nothing to count'**
  String get typeServiceHint;

  /// No description provided for @inStock.
  ///
  /// In en, this message translates to:
  /// **'In stock'**
  String get inStock;

  /// No description provided for @unit.
  ///
  /// In en, this message translates to:
  /// **'Unit'**
  String get unit;

  /// No description provided for @stockLeft.
  ///
  /// In en, this message translates to:
  /// **'{qty} {unit} in stock'**
  String stockLeft(String qty, String unit);

  /// No description provided for @notTracked.
  ///
  /// In en, this message translates to:
  /// **'Not tracked'**
  String get notTracked;

  /// No description provided for @lowStock.
  ///
  /// In en, this message translates to:
  /// **'Low stock'**
  String get lowStock;

  /// No description provided for @outOfStock.
  ///
  /// In en, this message translates to:
  /// **'Out of stock'**
  String get outOfStock;

  /// No description provided for @belowZero.
  ///
  /// In en, this message translates to:
  /// **'Below zero'**
  String get belowZero;

  /// No description provided for @lowStockAlertAt.
  ///
  /// In en, this message translates to:
  /// **'Low-stock alert at'**
  String get lowStockAlertAt;

  /// No description provided for @whenStockRunsOut.
  ///
  /// In en, this message translates to:
  /// **'When stock runs out'**
  String get whenStockRunsOut;

  /// No description provided for @useDefault.
  ///
  /// In en, this message translates to:
  /// **'Use default'**
  String get useDefault;

  /// No description provided for @ruleAllow.
  ///
  /// In en, this message translates to:
  /// **'Warn and allow'**
  String get ruleAllow;

  /// No description provided for @ruleAllowHint.
  ///
  /// In en, this message translates to:
  /// **'Record the sale; stock can go below zero'**
  String get ruleAllowHint;

  /// No description provided for @ruleBlock.
  ///
  /// In en, this message translates to:
  /// **'Block sale'**
  String get ruleBlock;

  /// No description provided for @ruleBlockHint.
  ///
  /// In en, this message translates to:
  /// **'Stop sales beyond what\'s in stock'**
  String get ruleBlockHint;

  /// No description provided for @keepInReserve.
  ///
  /// In en, this message translates to:
  /// **'Keep in reserve'**
  String get keepInReserve;

  /// No description provided for @reserveHint.
  ///
  /// In en, this message translates to:
  /// **'Units that can\'t be sold when blocking'**
  String get reserveHint;

  /// No description provided for @stockRules.
  ///
  /// In en, this message translates to:
  /// **'Stock rules'**
  String get stockRules;

  /// No description provided for @stockSettings.
  ///
  /// In en, this message translates to:
  /// **'Stock settings'**
  String get stockSettings;

  /// No description provided for @defaultLowStock.
  ///
  /// In en, this message translates to:
  /// **'Default low-stock alert'**
  String get defaultLowStock;

  /// No description provided for @defaultReserve.
  ///
  /// In en, this message translates to:
  /// **'Default reserve'**
  String get defaultReserve;

  /// No description provided for @showLowStockOnHome.
  ///
  /// In en, this message translates to:
  /// **'Show low-stock card on Home'**
  String get showLowStockOnHome;

  /// No description provided for @trackStockByDefault.
  ///
  /// In en, this message translates to:
  /// **'New products track stock'**
  String get trackStockByDefault;

  /// No description provided for @stockSettingsHint.
  ///
  /// In en, this message translates to:
  /// **'Set stock rules here'**
  String get stockSettingsHint;

  /// No description provided for @productNameExists.
  ///
  /// In en, this message translates to:
  /// **'A product with this name already exists.'**
  String get productNameExists;

  /// No description provided for @searchProducts.
  ///
  /// In en, this message translates to:
  /// **'Search products...'**
  String get searchProducts;

  /// No description provided for @noProductsYet.
  ///
  /// In en, this message translates to:
  /// **'No products yet'**
  String get noProductsYet;

  /// No description provided for @addProductsInTab.
  ///
  /// In en, this message translates to:
  /// **'Add products in the Products tab'**
  String get addProductsInTab;

  /// No description provided for @addFromProducts.
  ///
  /// In en, this message translates to:
  /// **'Add from products'**
  String get addFromProducts;

  /// No description provided for @addAnotherItem.
  ///
  /// In en, this message translates to:
  /// **'Add another item'**
  String get addAnotherItem;

  /// No description provided for @addItemManually.
  ///
  /// In en, this message translates to:
  /// **'Add item manually'**
  String get addItemManually;

  /// No description provided for @selectProducts.
  ///
  /// In en, this message translates to:
  /// **'Select products'**
  String get selectProducts;

  /// No description provided for @addItems.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Add 1 item} other{Add {count} items}}'**
  String addItems(int count);

  /// No description provided for @items.
  ///
  /// In en, this message translates to:
  /// **'Items'**
  String get items;

  /// No description provided for @itemsCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item} other{{count} items}}'**
  String itemsCount(int count);

  /// Under a customer's due amount: how many sales are still unpaid.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 sale} other{{count} sales}}'**
  String dueSalesCount(int count);

  /// No description provided for @moreItems.
  ///
  /// In en, this message translates to:
  /// **'{name} +{count} more'**
  String moreItems(String name, int count);

  /// No description provided for @quantity.
  ///
  /// In en, this message translates to:
  /// **'Quantity'**
  String get quantity;

  /// No description provided for @unitPrice.
  ///
  /// In en, this message translates to:
  /// **'Unit price'**
  String get unitPrice;

  /// No description provided for @unitCost.
  ///
  /// In en, this message translates to:
  /// **'Unit cost'**
  String get unitCost;

  /// No description provided for @itemDiscount.
  ///
  /// In en, this message translates to:
  /// **'Item discount (%)'**
  String get itemDiscount;

  /// No description provided for @subtotal.
  ///
  /// In en, this message translates to:
  /// **'Subtotal'**
  String get subtotal;

  /// No description provided for @saleDiscount.
  ///
  /// In en, this message translates to:
  /// **'Sale discount (%)'**
  String get saleDiscount;

  /// No description provided for @total.
  ///
  /// In en, this message translates to:
  /// **'Total'**
  String get total;

  /// No description provided for @remove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get remove;

  /// No description provided for @onlyLeft.
  ///
  /// In en, this message translates to:
  /// **'Only {qty} left'**
  String onlyLeft(String qty);

  /// No description provided for @notEnoughStock.
  ///
  /// In en, this message translates to:
  /// **'Not enough stock for {name}'**
  String notEnoughStock(String name);

  /// No description provided for @notEnoughStockShort.
  ///
  /// In en, this message translates to:
  /// **'Not enough stock'**
  String get notEnoughStockShort;

  /// No description provided for @goesBelowZero.
  ///
  /// In en, this message translates to:
  /// **'{name} will go below zero'**
  String goesBelowZero(String name);

  /// No description provided for @nowLowOnStock.
  ///
  /// In en, this message translates to:
  /// **'{name} is low on stock'**
  String nowLowOnStock(String name);

  /// No description provided for @lowStockCard.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 product low on stock} other{{count} products low on stock}}'**
  String lowStockCard(int count);

  /// No description provided for @stockValue.
  ///
  /// In en, this message translates to:
  /// **'Stock value'**
  String get stockValue;

  /// No description provided for @addStock.
  ///
  /// In en, this message translates to:
  /// **'Add stock'**
  String get addStock;

  /// No description provided for @services.
  ///
  /// In en, this message translates to:
  /// **'Services'**
  String get services;

  /// No description provided for @topProducts.
  ///
  /// In en, this message translates to:
  /// **'Top products'**
  String get topProducts;

  /// No description provided for @soldCount.
  ///
  /// In en, this message translates to:
  /// **'{qty} sold'**
  String soldCount(String qty);

  /// No description provided for @itemsAndPrice.
  ///
  /// In en, this message translates to:
  /// **'Items & Price'**
  String get itemsAndPrice;

  /// No description provided for @selectPeriod.
  ///
  /// In en, this message translates to:
  /// **'Select Period'**
  String get selectPeriod;

  /// No description provided for @selectStartEndDates.
  ///
  /// In en, this message translates to:
  /// **'Select start and end dates'**
  String get selectStartEndDates;

  /// No description provided for @pickSpecificDate.
  ///
  /// In en, this message translates to:
  /// **'Pick a Specific Date'**
  String get pickSpecificDate;

  /// No description provided for @viewSalesForDay.
  ///
  /// In en, this message translates to:
  /// **'View sales for a single day'**
  String get viewSalesForDay;

  /// No description provided for @showCompleteHistory.
  ///
  /// In en, this message translates to:
  /// **'Show complete sales history across time'**
  String get showCompleteHistory;

  /// No description provided for @analyticsForDay.
  ///
  /// In en, this message translates to:
  /// **'See analytics for a single day'**
  String get analyticsForDay;

  /// No description provided for @analyticsAllTime.
  ///
  /// In en, this message translates to:
  /// **'See analytics across all time'**
  String get analyticsAllTime;

  /// No description provided for @business.
  ///
  /// In en, this message translates to:
  /// **'Business'**
  String get business;

  /// No description provided for @businessSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Shop profile, purchases and expenses'**
  String get businessSubtitle;

  /// No description provided for @shopProfile.
  ///
  /// In en, this message translates to:
  /// **'Shop profile'**
  String get shopProfile;

  /// No description provided for @shopProfileSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Address, GSTIN, UPI and invoice numbers'**
  String get shopProfileSubtitle;

  /// No description provided for @purchases.
  ///
  /// In en, this message translates to:
  /// **'Purchases'**
  String get purchases;

  /// No description provided for @purchasesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Stock bought from suppliers'**
  String get purchasesSubtitle;

  /// No description provided for @expenses.
  ///
  /// In en, this message translates to:
  /// **'Expenses'**
  String get expenses;

  /// No description provided for @expensesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Rent, salary and other costs'**
  String get expensesSubtitle;

  /// No description provided for @barcode.
  ///
  /// In en, this message translates to:
  /// **'Barcode'**
  String get barcode;

  /// No description provided for @scanBarcode.
  ///
  /// In en, this message translates to:
  /// **'Scan barcode'**
  String get scanBarcode;

  /// No description provided for @barcodeExists.
  ///
  /// In en, this message translates to:
  /// **'Another product already uses this barcode.'**
  String get barcodeExists;

  /// No description provided for @addCustomer.
  ///
  /// In en, this message translates to:
  /// **'Add customer'**
  String get addCustomer;

  /// No description provided for @editCustomer.
  ///
  /// In en, this message translates to:
  /// **'Edit customer'**
  String get editCustomer;

  /// No description provided for @newCustomer.
  ///
  /// In en, this message translates to:
  /// **'New customer'**
  String get newCustomer;

  /// No description provided for @customerTypeIndividual.
  ///
  /// In en, this message translates to:
  /// **'Individual'**
  String get customerTypeIndividual;

  /// No description provided for @customerTypeBusiness.
  ///
  /// In en, this message translates to:
  /// **'Business'**
  String get customerTypeBusiness;

  /// No description provided for @contactPerson.
  ///
  /// In en, this message translates to:
  /// **'Contact person'**
  String get contactPerson;

  /// No description provided for @gstin.
  ///
  /// In en, this message translates to:
  /// **'GSTIN'**
  String get gstin;

  /// No description provided for @pan.
  ///
  /// In en, this message translates to:
  /// **'PAN'**
  String get pan;

  /// No description provided for @emailLabel.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get emailLabel;

  /// No description provided for @billingAddress.
  ///
  /// In en, this message translates to:
  /// **'Billing address'**
  String get billingAddress;

  /// No description provided for @shippingAddress.
  ///
  /// In en, this message translates to:
  /// **'Shipping address'**
  String get shippingAddress;

  /// No description provided for @addressLine1.
  ///
  /// In en, this message translates to:
  /// **'Address line 1'**
  String get addressLine1;

  /// No description provided for @addressLine2.
  ///
  /// In en, this message translates to:
  /// **'Address line 2'**
  String get addressLine2;

  /// No description provided for @city.
  ///
  /// In en, this message translates to:
  /// **'City'**
  String get city;

  /// No description provided for @stateLabel.
  ///
  /// In en, this message translates to:
  /// **'State'**
  String get stateLabel;

  /// No description provided for @selectState.
  ///
  /// In en, this message translates to:
  /// **'Select state'**
  String get selectState;

  /// No description provided for @searchStates.
  ///
  /// In en, this message translates to:
  /// **'Search states...'**
  String get searchStates;

  /// No description provided for @pinCode.
  ///
  /// In en, this message translates to:
  /// **'PIN code'**
  String get pinCode;

  /// No description provided for @shippingSameAsBilling.
  ///
  /// In en, this message translates to:
  /// **'Shipping same as billing'**
  String get shippingSameAsBilling;

  /// No description provided for @openingBalance.
  ///
  /// In en, this message translates to:
  /// **'Opening balance'**
  String get openingBalance;

  /// No description provided for @openingBalanceHint.
  ///
  /// In en, this message translates to:
  /// **'Amount they already owe you'**
  String get openingBalanceHint;

  /// No description provided for @enterCustomerName.
  ///
  /// In en, this message translates to:
  /// **'Enter a name.'**
  String get enterCustomerName;

  /// No description provided for @enterPhoneNumber.
  ///
  /// In en, this message translates to:
  /// **'Enter a phone number.'**
  String get enterPhoneNumber;

  /// No description provided for @invalidPhone.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid phone number.'**
  String get invalidPhone;

  /// No description provided for @phoneExists.
  ///
  /// In en, this message translates to:
  /// **'{name} already has this number.'**
  String phoneExists(String name);

  /// No description provided for @openExisting.
  ///
  /// In en, this message translates to:
  /// **'Open existing'**
  String get openExisting;

  /// No description provided for @invalidGstin.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid 15-character GSTIN.'**
  String get invalidGstin;

  /// No description provided for @invalidPan.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid PAN (e.g. ABCDE1234F).'**
  String get invalidPan;

  /// No description provided for @invalidEmail.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid email address.'**
  String get invalidEmail;

  /// No description provided for @invalidPinCode.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid 6-digit PIN code.'**
  String get invalidPinCode;

  /// No description provided for @invalidAmount.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid amount.'**
  String get invalidAmount;

  /// No description provided for @gstinAutofillHint.
  ///
  /// In en, this message translates to:
  /// **'A valid GSTIN fills in PAN and state'**
  String get gstinAutofillHint;

  /// No description provided for @deleteCustomer.
  ///
  /// In en, this message translates to:
  /// **'Delete customer'**
  String get deleteCustomer;

  /// No description provided for @deleteCustomerConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete {name}? This can\'t be undone.'**
  String deleteCustomerConfirm(String name);

  /// No description provided for @archiveCustomer.
  ///
  /// In en, this message translates to:
  /// **'Archive customer'**
  String get archiveCustomer;

  /// No description provided for @archiveCustomerConfirm.
  ///
  /// In en, this message translates to:
  /// **'{name} has sales or payments, so they will be archived: hidden from your customer list, with their sales and payments kept.'**
  String archiveCustomerConfirm(String name);

  /// No description provided for @archive.
  ///
  /// In en, this message translates to:
  /// **'Archive'**
  String get archive;

  /// No description provided for @customerArchived.
  ///
  /// In en, this message translates to:
  /// **'Customer archived'**
  String get customerArchived;

  /// No description provided for @chooseCustomer.
  ///
  /// In en, this message translates to:
  /// **'Choose customer'**
  String get chooseCustomer;

  /// No description provided for @walkInHint.
  ///
  /// In en, this message translates to:
  /// **'Leave empty for a walk-in sale'**
  String get walkInHint;

  /// No description provided for @selectCustomerPayLater.
  ///
  /// In en, this message translates to:
  /// **'Choose a customer for Pay Later.'**
  String get selectCustomerPayLater;

  /// No description provided for @changeLabel.
  ///
  /// In en, this message translates to:
  /// **'Change'**
  String get changeLabel;

  /// No description provided for @removeCustomer.
  ///
  /// In en, this message translates to:
  /// **'Remove customer'**
  String get removeCustomer;

  /// No description provided for @customerExistsSelected.
  ///
  /// In en, this message translates to:
  /// **'{name} already has this number, so they were selected.'**
  String customerExistsSelected(String name);

  /// No description provided for @callCustomer.
  ///
  /// In en, this message translates to:
  /// **'Call'**
  String get callCustomer;

  /// No description provided for @amountDueShort.
  ///
  /// In en, this message translates to:
  /// **'{amount} due'**
  String amountDueShort(String amount);

  /// No description provided for @receivePayment.
  ///
  /// In en, this message translates to:
  /// **'Receive payment'**
  String get receivePayment;

  /// No description provided for @remind.
  ///
  /// In en, this message translates to:
  /// **'Remind'**
  String get remind;

  /// No description provided for @statement.
  ///
  /// In en, this message translates to:
  /// **'Statement'**
  String get statement;

  /// No description provided for @amountDueTitle.
  ///
  /// In en, this message translates to:
  /// **'Amount due'**
  String get amountDueTitle;

  /// No description provided for @includesOpeningBalance.
  ///
  /// In en, this message translates to:
  /// **'Includes opening balance {amount}'**
  String includesOpeningBalance(String amount);

  /// No description provided for @paymentsTitle.
  ///
  /// In en, this message translates to:
  /// **'Payments'**
  String get paymentsTitle;

  /// No description provided for @paymentsCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 payment} other{{count} payments}}'**
  String paymentsCount(int count);

  /// No description provided for @showAll.
  ///
  /// In en, this message translates to:
  /// **'Show all'**
  String get showAll;

  /// No description provided for @showLess.
  ///
  /// In en, this message translates to:
  /// **'Show less'**
  String get showLess;

  /// No description provided for @deletePayment.
  ///
  /// In en, this message translates to:
  /// **'Delete payment'**
  String get deletePayment;

  /// No description provided for @deletePaymentConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete this payment of {amount}? That amount will be due again.'**
  String deletePaymentConfirm(String amount);

  /// No description provided for @paymentDeleted.
  ///
  /// In en, this message translates to:
  /// **'Payment deleted'**
  String get paymentDeleted;

  /// No description provided for @paymentAmount.
  ///
  /// In en, this message translates to:
  /// **'Amount'**
  String get paymentAmount;

  /// No description provided for @paymentDate.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get paymentDate;

  /// No description provided for @paymentNote.
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get paymentNote;

  /// No description provided for @paymentNoteHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. cheque number, who paid'**
  String get paymentNoteHint;

  /// No description provided for @enterValidAmount.
  ///
  /// In en, this message translates to:
  /// **'Enter an amount greater than zero.'**
  String get enterValidAmount;

  /// No description provided for @amountMoreThanDue.
  ///
  /// In en, this message translates to:
  /// **'Cannot be more than the due amount {amount}.'**
  String amountMoreThanDue(String amount);

  /// No description provided for @paymentRecorded.
  ///
  /// In en, this message translates to:
  /// **'Payment received'**
  String get paymentRecorded;

  /// No description provided for @allocationClears.
  ///
  /// In en, this message translates to:
  /// **'Clears {items}'**
  String allocationClears(String items);

  /// No description provided for @allocationPartial.
  ///
  /// In en, this message translates to:
  /// **'{amount} towards {item}'**
  String allocationPartial(String amount, String item);

  /// No description provided for @saleOfDate.
  ///
  /// In en, this message translates to:
  /// **'Sale of {date}'**
  String saleOfDate(String date);

  /// No description provided for @statementDaySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Transactions on a single day'**
  String get statementDaySubtitle;

  /// No description provided for @statementAllSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Every transaction from the start'**
  String get statementAllSubtitle;

  /// No description provided for @statementFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not create the statement.'**
  String get statementFailed;

  /// No description provided for @paidNow.
  ///
  /// In en, this message translates to:
  /// **'Paid now'**
  String get paidNow;

  /// No description provided for @paidNowHint.
  ///
  /// In en, this message translates to:
  /// **'Part paid today; the rest stays due'**
  String get paidNowHint;

  /// No description provided for @paidNowTooHigh.
  ///
  /// In en, this message translates to:
  /// **'Paid now must be less than the final price. Choose Paid instead.'**
  String get paidNowTooHigh;

  /// No description provided for @paidNowInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid paid now amount.'**
  String get paidNowInvalid;

  /// No description provided for @paidSoFar.
  ///
  /// In en, this message translates to:
  /// **'Paid so far'**
  String get paidSoFar;

  /// No description provided for @remainingDue.
  ///
  /// In en, this message translates to:
  /// **'Remaining due'**
  String get remainingDue;

  /// No description provided for @remainingRecordedAsPayment.
  ///
  /// In en, this message translates to:
  /// **'{amount} will be recorded as a payment received today.'**
  String remainingRecordedAsPayment(String amount);

  /// No description provided for @reminderMessage.
  ///
  /// In en, this message translates to:
  /// **'Hello {customer}, your current outstanding balance at {business} is {amount}. Please clear it at your earliest convenience. Thanks, {owner}'**
  String reminderMessage(
    String customer,
    String business,
    String amount,
    String owner,
  );

  /// No description provided for @reminderMessageForItem.
  ///
  /// In en, this message translates to:
  /// **'Hello {customer}, your current outstanding balance at {business} is {amount} for \"{item}\". Please clear it at your earliest convenience. Thanks, {owner}'**
  String reminderMessageForItem(
    String customer,
    String business,
    String amount,
    String item,
    String owner,
  );

  /// No description provided for @reminderOwnersBusiness.
  ///
  /// In en, this message translates to:
  /// **'{owner}\'s Business'**
  String reminderOwnersBusiness(String owner);

  /// No description provided for @payViaUpiLine.
  ///
  /// In en, this message translates to:
  /// **'Pay via UPI: {link}'**
  String payViaUpiLine(String link);

  /// No description provided for @addressLabel.
  ///
  /// In en, this message translates to:
  /// **'Address'**
  String get addressLabel;

  /// No description provided for @notSet.
  ///
  /// In en, this message translates to:
  /// **'Not set'**
  String get notSet;

  /// No description provided for @gstSection.
  ///
  /// In en, this message translates to:
  /// **'GST'**
  String get gstSection;

  /// No description provided for @gstinStateHint.
  ///
  /// In en, this message translates to:
  /// **'State is filled in from the GSTIN.'**
  String get gstinStateHint;

  /// No description provided for @upiId.
  ///
  /// In en, this message translates to:
  /// **'UPI ID'**
  String get upiId;

  /// No description provided for @invalidUpiId.
  ///
  /// In en, this message translates to:
  /// **'Enter a UPI ID like name@bank.'**
  String get invalidUpiId;

  /// No description provided for @invoiceSettings.
  ///
  /// In en, this message translates to:
  /// **'Payments & invoices'**
  String get invoiceSettings;

  /// No description provided for @invoicePrefix.
  ///
  /// In en, this message translates to:
  /// **'Invoice prefix'**
  String get invoicePrefix;

  /// No description provided for @nextInvoiceNumber.
  ///
  /// In en, this message translates to:
  /// **'Next invoice number'**
  String get nextInvoiceNumber;

  /// No description provided for @nextInvoiceHint.
  ///
  /// In en, this message translates to:
  /// **'Goes up by one with each new sale.'**
  String get nextInvoiceHint;

  /// No description provided for @shopProfileSaved.
  ///
  /// In en, this message translates to:
  /// **'Shop profile saved'**
  String get shopProfileSaved;

  /// No description provided for @gstRate.
  ///
  /// In en, this message translates to:
  /// **'GST rate'**
  String get gstRate;

  /// No description provided for @hsnCode.
  ///
  /// In en, this message translates to:
  /// **'HSN code'**
  String get hsnCode;

  /// No description provided for @sacCode.
  ///
  /// In en, this message translates to:
  /// **'SAC code'**
  String get sacCode;

  /// No description provided for @invalidHsnCode.
  ///
  /// In en, this message translates to:
  /// **'Use 4 to 8 digits.'**
  String get invalidHsnCode;

  /// No description provided for @gstRatePercent.
  ///
  /// In en, this message translates to:
  /// **'GST {rate}%'**
  String gstRatePercent(String rate);

  /// No description provided for @shareInvoice.
  ///
  /// In en, this message translates to:
  /// **'Share invoice'**
  String get shareInvoice;

  /// No description provided for @invoiceFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t create the invoice.'**
  String get invoiceFailed;

  /// No description provided for @newPurchase.
  ///
  /// In en, this message translates to:
  /// **'New purchase'**
  String get newPurchase;

  /// No description provided for @purchaseDetails.
  ///
  /// In en, this message translates to:
  /// **'Purchase details'**
  String get purchaseDetails;

  /// No description provided for @purchaseSupplierName.
  ///
  /// In en, this message translates to:
  /// **'Supplier name'**
  String get purchaseSupplierName;

  /// No description provided for @purchaseSupplierPhone.
  ///
  /// In en, this message translates to:
  /// **'Supplier phone'**
  String get purchaseSupplierPhone;

  /// No description provided for @purchaseBillNumber.
  ///
  /// In en, this message translates to:
  /// **'Bill number'**
  String get purchaseBillNumber;

  /// Purchase row detail: the supplier's bill number.
  ///
  /// In en, this message translates to:
  /// **'Bill {number}'**
  String purchaseBillNo(String number);

  /// No description provided for @purchaseNoSupplier.
  ///
  /// In en, this message translates to:
  /// **'No supplier'**
  String get purchaseNoSupplier;

  /// No description provided for @purchaseAddItem.
  ///
  /// In en, this message translates to:
  /// **'Add item'**
  String get purchaseAddItem;

  /// Product search in the purchase form: add the typed name as an item not linked to a product.
  ///
  /// In en, this message translates to:
  /// **'Add \"{name}\" as a new item'**
  String purchaseAddNamed(String name);

  /// No description provided for @purchaseItemsRequired.
  ///
  /// In en, this message translates to:
  /// **'Add at least one item with a quantity.'**
  String get purchaseItemsRequired;

  /// No description provided for @purchaseUpdateCost.
  ///
  /// In en, this message translates to:
  /// **'Update product cost price'**
  String get purchaseUpdateCost;

  /// No description provided for @purchaseUpdateCostHint.
  ///
  /// In en, this message translates to:
  /// **'Products get this bill\'s unit cost as their cost price'**
  String get purchaseUpdateCostHint;

  /// No description provided for @purchaseSaved.
  ///
  /// In en, this message translates to:
  /// **'Purchase saved'**
  String get purchaseSaved;

  /// No description provided for @deletePurchaseTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete purchase?'**
  String get deletePurchaseTitle;

  /// No description provided for @deletePurchaseMessage.
  ///
  /// In en, this message translates to:
  /// **'Stock added by this purchase will be taken back out.'**
  String get deletePurchaseMessage;

  /// No description provided for @recordDate.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get recordDate;

  /// No description provided for @newExpense.
  ///
  /// In en, this message translates to:
  /// **'New expense'**
  String get newExpense;

  /// No description provided for @editExpense.
  ///
  /// In en, this message translates to:
  /// **'Edit expense'**
  String get editExpense;

  /// No description provided for @expenseAmount.
  ///
  /// In en, this message translates to:
  /// **'Amount'**
  String get expenseAmount;

  /// No description provided for @expenseCategory.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get expenseCategory;

  /// No description provided for @expenseEnterAmount.
  ///
  /// In en, this message translates to:
  /// **'Enter an amount above zero.'**
  String get expenseEnterAmount;

  /// No description provided for @deleteExpenseTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete expense?'**
  String get deleteExpenseTitle;

  /// No description provided for @deleteExpenseMessage.
  ///
  /// In en, this message translates to:
  /// **'This expense will be removed from your records.'**
  String get deleteExpenseMessage;

  /// No description provided for @expenseRent.
  ///
  /// In en, this message translates to:
  /// **'Rent'**
  String get expenseRent;

  /// No description provided for @expenseSalary.
  ///
  /// In en, this message translates to:
  /// **'Salary'**
  String get expenseSalary;

  /// No description provided for @expenseTransport.
  ///
  /// In en, this message translates to:
  /// **'Transport'**
  String get expenseTransport;

  /// No description provided for @expenseElectricity.
  ///
  /// In en, this message translates to:
  /// **'Electricity'**
  String get expenseElectricity;

  /// No description provided for @expenseSupplies.
  ///
  /// In en, this message translates to:
  /// **'Supplies'**
  String get expenseSupplies;

  /// No description provided for @expenseOther.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get expenseOther;

  /// No description provided for @previousMonth.
  ///
  /// In en, this message translates to:
  /// **'Previous month'**
  String get previousMonth;

  /// No description provided for @nextMonth.
  ///
  /// In en, this message translates to:
  /// **'Next month'**
  String get nextMonth;

  /// No description provided for @netProfit.
  ///
  /// In en, this message translates to:
  /// **'Net profit'**
  String get netProfit;

  /// No description provided for @barcodeNotFound.
  ///
  /// In en, this message translates to:
  /// **'No product with this barcode'**
  String get barcodeNotFound;

  /// No description provided for @barcodeScanHint.
  ///
  /// In en, this message translates to:
  /// **'Point the camera at a barcode'**
  String get barcodeScanHint;

  /// No description provided for @cameraAccessNeeded.
  ///
  /// In en, this message translates to:
  /// **'Camera access needed'**
  String get cameraAccessNeeded;

  /// No description provided for @cameraAccessBody.
  ///
  /// In en, this message translates to:
  /// **'Allow camera access in Settings to scan barcodes.'**
  String get cameraAccessBody;

  /// No description provided for @openSettings.
  ///
  /// In en, this message translates to:
  /// **'Open Settings'**
  String get openSettings;

  /// No description provided for @scannerUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Scanning is not available on this device.'**
  String get scannerUnavailable;

  /// No description provided for @flashlight.
  ///
  /// In en, this message translates to:
  /// **'Flashlight'**
  String get flashlight;

  /// No description provided for @barcodeAdded.
  ///
  /// In en, this message translates to:
  /// **'{name} added'**
  String barcodeAdded(String name);

  /// No description provided for @assistant.
  ///
  /// In en, this message translates to:
  /// **'Assistant'**
  String get assistant;

  /// No description provided for @aiProviderSection.
  ///
  /// In en, this message translates to:
  /// **'Provider'**
  String get aiProviderSection;

  /// No description provided for @aiYourProviders.
  ///
  /// In en, this message translates to:
  /// **'Your providers'**
  String get aiYourProviders;

  /// No description provided for @aiAddProvider.
  ///
  /// In en, this message translates to:
  /// **'Add provider'**
  String get aiAddProvider;

  /// No description provided for @aiEditProvider.
  ///
  /// In en, this message translates to:
  /// **'Edit provider'**
  String get aiEditProvider;

  /// No description provided for @aiKeysStoredSafely.
  ///
  /// In en, this message translates to:
  /// **'API keys are kept securely on this phone and are never backed up.'**
  String get aiKeysStoredSafely;

  /// No description provided for @aiNoModel.
  ///
  /// In en, this message translates to:
  /// **'No model chosen'**
  String get aiNoModel;

  /// No description provided for @aiProviderName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get aiProviderName;

  /// No description provided for @aiProviderNameHint.
  ///
  /// In en, this message translates to:
  /// **'My server'**
  String get aiProviderNameHint;

  /// No description provided for @aiEndpoint.
  ///
  /// In en, this message translates to:
  /// **'Endpoint'**
  String get aiEndpoint;

  /// No description provided for @aiEndpointInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a full address starting with https://'**
  String get aiEndpointInvalid;

  /// No description provided for @aiCustomEndpointWarning.
  ///
  /// In en, this message translates to:
  /// **'Your shop data used by the assistant is sent to this address. Only use one you trust.'**
  String get aiCustomEndpointWarning;

  /// No description provided for @aiApiKey.
  ///
  /// In en, this message translates to:
  /// **'API key'**
  String get aiApiKey;

  /// No description provided for @aiApiKeyHint.
  ///
  /// In en, this message translates to:
  /// **'Paste your API key'**
  String get aiApiKeyHint;

  /// No description provided for @aiApiKeyKept.
  ///
  /// In en, this message translates to:
  /// **'Saved. Leave empty to keep it.'**
  String get aiApiKeyKept;

  /// No description provided for @aiGetKey.
  ///
  /// In en, this message translates to:
  /// **'Get a key'**
  String get aiGetKey;

  /// No description provided for @aiModel.
  ///
  /// In en, this message translates to:
  /// **'Model'**
  String get aiModel;

  /// No description provided for @aiModelHint.
  ///
  /// In en, this message translates to:
  /// **'Choose or type a model'**
  String get aiModelHint;

  /// No description provided for @aiLoadModels.
  ///
  /// In en, this message translates to:
  /// **'Load'**
  String get aiLoadModels;

  /// No description provided for @aiChooseModel.
  ///
  /// In en, this message translates to:
  /// **'Choose a model'**
  String get aiChooseModel;

  /// No description provided for @aiNoModelsFound.
  ///
  /// In en, this message translates to:
  /// **'No models found for this key.'**
  String get aiNoModelsFound;

  /// No description provided for @aiSearchModels.
  ///
  /// In en, this message translates to:
  /// **'Search models'**
  String get aiSearchModels;

  /// No description provided for @aiTest.
  ///
  /// In en, this message translates to:
  /// **'Check connection'**
  String get aiTest;

  /// No description provided for @aiTesting.
  ///
  /// In en, this message translates to:
  /// **'Checking…'**
  String get aiTesting;

  /// No description provided for @aiTestReady.
  ///
  /// In en, this message translates to:
  /// **'Connected. This model can use the assistant\'s actions.'**
  String get aiTestReady;

  /// No description provided for @aiTestNoTools.
  ///
  /// In en, this message translates to:
  /// **'Connected, but this model can\'t use the assistant\'s actions. Choose another model.'**
  String get aiTestNoTools;

  /// No description provided for @aiErrorAuth.
  ///
  /// In en, this message translates to:
  /// **'The API key was rejected.'**
  String get aiErrorAuth;

  /// No description provided for @aiErrorRateLimit.
  ///
  /// In en, this message translates to:
  /// **'Too many requests or no credit left on this key.'**
  String get aiErrorRateLimit;

  /// No description provided for @aiErrorModel.
  ///
  /// In en, this message translates to:
  /// **'This model isn\'t available for this key.'**
  String get aiErrorModel;

  /// No description provided for @aiErrorNetwork.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t connect. Check the internet and the endpoint.'**
  String get aiErrorNetwork;

  /// No description provided for @aiErrorOther.
  ///
  /// In en, this message translates to:
  /// **'The provider returned an error: {message}'**
  String aiErrorOther(String message);

  /// No description provided for @aiDeleteProvider.
  ///
  /// In en, this message translates to:
  /// **'Delete provider'**
  String get aiDeleteProvider;

  /// No description provided for @aiDeleteProviderMessage.
  ///
  /// In en, this message translates to:
  /// **'{name} and its API key will be removed from this phone.'**
  String aiDeleteProviderMessage(String name);

  /// No description provided for @aiProviderOpenRouterHint.
  ///
  /// In en, this message translates to:
  /// **'Many models with one key'**
  String get aiProviderOpenRouterHint;

  /// No description provided for @aiProviderCustomHint.
  ///
  /// In en, this message translates to:
  /// **'Any OpenAI-compatible endpoint'**
  String get aiProviderCustomHint;

  /// No description provided for @aiChooseProvider.
  ///
  /// In en, this message translates to:
  /// **'Choose a provider'**
  String get aiChooseProvider;

  /// No description provided for @assistantInputHint.
  ///
  /// In en, this message translates to:
  /// **'Ask about sales, dues or stock'**
  String get assistantInputHint;

  /// No description provided for @assistantListening.
  ///
  /// In en, this message translates to:
  /// **'Listening…'**
  String get assistantListening;

  /// No description provided for @assistantDecideFirst.
  ///
  /// In en, this message translates to:
  /// **'Confirm or cancel above first'**
  String get assistantDecideFirst;

  /// No description provided for @assistantSend.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get assistantSend;

  /// No description provided for @assistantSpeak.
  ///
  /// In en, this message translates to:
  /// **'Speak'**
  String get assistantSpeak;

  /// No description provided for @assistantStopListening.
  ///
  /// In en, this message translates to:
  /// **'Stop listening'**
  String get assistantStopListening;

  /// No description provided for @assistantThinking.
  ///
  /// In en, this message translates to:
  /// **'Thinking'**
  String get assistantThinking;

  /// No description provided for @assistantConfirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get assistantConfirm;

  /// No description provided for @assistantConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Confirmed'**
  String get assistantConfirmed;

  /// No description provided for @assistantCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get assistantCancelled;

  /// No description provided for @assistantTryAgain.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get assistantTryAgain;

  /// No description provided for @assistantNotSetUp.
  ///
  /// In en, this message translates to:
  /// **'Choose an AI provider to start.'**
  String get assistantNotSetUp;

  /// No description provided for @assistantChooseProvider.
  ///
  /// In en, this message translates to:
  /// **'Choose AI provider'**
  String get assistantChooseProvider;

  /// No description provided for @assistantAiSettings.
  ///
  /// In en, this message translates to:
  /// **'AI settings'**
  String get assistantAiSettings;

  /// No description provided for @premiumTitle.
  ///
  /// In en, this message translates to:
  /// **'Salescheck Premium'**
  String get premiumTitle;

  /// No description provided for @premiumRowSubtitle.
  ///
  /// In en, this message translates to:
  /// **'AI chat with your own AI provider'**
  String get premiumRowSubtitle;

  /// No description provided for @premiumActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get premiumActive;

  /// No description provided for @premiumHeadline.
  ///
  /// In en, this message translates to:
  /// **'Get more from Salescheck'**
  String get premiumHeadline;

  /// No description provided for @premiumSubhead.
  ///
  /// In en, this message translates to:
  /// **'An AI assistant for your shop.'**
  String get premiumSubhead;

  /// No description provided for @premiumBenefitAssistant.
  ///
  /// In en, this message translates to:
  /// **'Ask about your sales, dues and stock in chat'**
  String get premiumBenefitAssistant;

  /// No description provided for @premiumMonthly.
  ///
  /// In en, this message translates to:
  /// **'Monthly'**
  String get premiumMonthly;

  /// No description provided for @premiumYearly.
  ///
  /// In en, this message translates to:
  /// **'Yearly'**
  String get premiumYearly;

  /// No description provided for @premiumPerMonth.
  ///
  /// In en, this message translates to:
  /// **'{price} / month'**
  String premiumPerMonth(String price);

  /// No description provided for @premiumPerYear.
  ///
  /// In en, this message translates to:
  /// **'{price} / year'**
  String premiumPerYear(String price);

  /// No description provided for @premiumSave.
  ///
  /// In en, this message translates to:
  /// **'Save {percent}%'**
  String premiumSave(int percent);

  /// No description provided for @premiumSubscribe.
  ///
  /// In en, this message translates to:
  /// **'Subscribe'**
  String get premiumSubscribe;

  /// No description provided for @premiumRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore purchases'**
  String get premiumRestore;

  /// No description provided for @premiumRestored.
  ///
  /// In en, this message translates to:
  /// **'Premium restored.'**
  String get premiumRestored;

  /// No description provided for @premiumNothingToRestore.
  ///
  /// In en, this message translates to:
  /// **'No Premium subscription was found for this store account.'**
  String get premiumNothingToRestore;

  /// No description provided for @premiumWelcome.
  ///
  /// In en, this message translates to:
  /// **'Welcome to Premium!'**
  String get premiumWelcome;

  /// No description provided for @premiumPending.
  ///
  /// In en, this message translates to:
  /// **'Waiting for the store to confirm your payment.'**
  String get premiumPending;

  /// No description provided for @premiumPurchaseFailed.
  ///
  /// In en, this message translates to:
  /// **'The purchase didn\'t go through. You haven\'t been charged.'**
  String get premiumPurchaseFailed;

  /// No description provided for @premiumAlreadyOwned.
  ///
  /// In en, this message translates to:
  /// **'This store account already has Premium. Tap Restore purchases.'**
  String get premiumAlreadyOwned;

  /// No description provided for @premiumUnconfirmed.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t confirm the purchase yet. If you were charged, tap Restore purchases.'**
  String get premiumUnconfirmed;

  /// No description provided for @premiumRestoreFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach the store. Check your internet and try again.'**
  String get premiumRestoreFailed;

  /// No description provided for @premiumNotOnDevice.
  ///
  /// In en, this message translates to:
  /// **'Premium isn\'t available on this device.'**
  String get premiumNotOnDevice;

  /// No description provided for @premiumUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Premium isn\'t available right now. Check your internet and try again.'**
  String get premiumUnavailable;

  /// No description provided for @premiumYouAreOn.
  ///
  /// In en, this message translates to:
  /// **'You\'re on Premium'**
  String get premiumYouAreOn;

  /// No description provided for @premiumRenewsOn.
  ///
  /// In en, this message translates to:
  /// **'Renews on {date}'**
  String premiumRenewsOn(String date);

  /// No description provided for @premiumEndsOn.
  ///
  /// In en, this message translates to:
  /// **'Ends on {date}'**
  String premiumEndsOn(String date);

  /// No description provided for @premiumManage.
  ///
  /// In en, this message translates to:
  /// **'Manage subscription'**
  String get premiumManage;

  /// No description provided for @premiumLegalApple.
  ///
  /// In en, this message translates to:
  /// **'Payment is charged to your Apple ID. The subscription renews automatically unless you cancel it at least 24 hours before the end of the period. Manage or cancel it in your App Store account settings.'**
  String get premiumLegalApple;

  /// No description provided for @premiumLegalGoogle.
  ///
  /// In en, this message translates to:
  /// **'Payment is charged to your Google Play account. The subscription renews automatically until you cancel it. Manage or cancel it in Google Play.'**
  String get premiumLegalGoogle;

  /// No description provided for @premiumPrivacy.
  ///
  /// In en, this message translates to:
  /// **'Privacy Policy'**
  String get premiumPrivacy;

  /// No description provided for @premiumTerms.
  ///
  /// In en, this message translates to:
  /// **'Terms of Use'**
  String get premiumTerms;

  /// No description provided for @assistantUpgradePremium.
  ///
  /// In en, this message translates to:
  /// **'Upgrade to Premium'**
  String get assistantUpgradePremium;

  /// No description provided for @assistantMicDenied.
  ///
  /// In en, this message translates to:
  /// **'Allow the microphone in Settings to speak to the Assistant.'**
  String get assistantMicDenied;

  /// No description provided for @assistantSpeechUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Speaking isn\'t available on this phone.'**
  String get assistantSpeechUnavailable;

  /// No description provided for @aiPayment.
  ///
  /// In en, this message translates to:
  /// **'Payment'**
  String get aiPayment;

  /// No description provided for @aiAmount.
  ///
  /// In en, this message translates to:
  /// **'Amount'**
  String get aiAmount;

  /// No description provided for @aiDue.
  ///
  /// In en, this message translates to:
  /// **'Due'**
  String get aiDue;

  /// No description provided for @aiDueNow.
  ///
  /// In en, this message translates to:
  /// **'Due now'**
  String get aiDueNow;

  /// No description provided for @aiDueAfter.
  ///
  /// In en, this message translates to:
  /// **'Due after'**
  String get aiDueAfter;

  /// No description provided for @aiWalkIn.
  ///
  /// In en, this message translates to:
  /// **'Walk-in customer'**
  String get aiWalkIn;

  /// No description provided for @aiStockLeft.
  ///
  /// In en, this message translates to:
  /// **'{product}: only {left} left'**
  String aiStockLeft(String product, String left);

  /// No description provided for @aiBelowZero.
  ///
  /// In en, this message translates to:
  /// **'{product} will go below zero'**
  String aiBelowZero(String product);

  /// No description provided for @assistantSettingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Assistant settings'**
  String get assistantSettingsTitle;

  /// No description provided for @assistantHistorySection.
  ///
  /// In en, this message translates to:
  /// **'Chat history'**
  String get assistantHistorySection;

  /// No description provided for @assistantKeepHistory.
  ///
  /// In en, this message translates to:
  /// **'Keep chat history'**
  String get assistantKeepHistory;

  /// No description provided for @assistantKeepHistoryHint.
  ///
  /// In en, this message translates to:
  /// **'Saved on this phone only, not in backups.'**
  String get assistantKeepHistoryHint;

  /// No description provided for @assistantStopSavingTitle.
  ///
  /// In en, this message translates to:
  /// **'Stop saving chats?'**
  String get assistantStopSavingTitle;

  /// No description provided for @assistantStopSavingMessage.
  ///
  /// In en, this message translates to:
  /// **'New chats won\'t be saved. Delete the chats already saved on this phone too?'**
  String get assistantStopSavingMessage;

  /// No description provided for @assistantKeepSaved.
  ///
  /// In en, this message translates to:
  /// **'Keep them'**
  String get assistantKeepSaved;

  /// No description provided for @assistantDeleteSaved.
  ///
  /// In en, this message translates to:
  /// **'Delete chats'**
  String get assistantDeleteSaved;

  /// No description provided for @assistantChats.
  ///
  /// In en, this message translates to:
  /// **'Chats'**
  String get assistantChats;

  /// No description provided for @assistantNewChat.
  ///
  /// In en, this message translates to:
  /// **'New chat'**
  String get assistantNewChat;

  /// No description provided for @assistantExpired.
  ///
  /// In en, this message translates to:
  /// **'Expired: nothing was changed'**
  String get assistantExpired;

  /// No description provided for @assistantSelect.
  ///
  /// In en, this message translates to:
  /// **'Select'**
  String get assistantSelect;

  /// No description provided for @assistantSelectAll.
  ///
  /// In en, this message translates to:
  /// **'Select all'**
  String get assistantSelectAll;

  /// No description provided for @assistantDeselectAll.
  ///
  /// In en, this message translates to:
  /// **'Deselect all'**
  String get assistantDeselectAll;

  /// No description provided for @assistantSearchChats.
  ///
  /// In en, this message translates to:
  /// **'Search chats'**
  String get assistantSearchChats;

  /// No description provided for @assistantDeleteChatsMessage.
  ///
  /// In en, this message translates to:
  /// **'They\'ll be removed from this phone. This can\'t be undone.'**
  String get assistantDeleteChatsMessage;

  /// No description provided for @assistantDeleteAllChats.
  ///
  /// In en, this message translates to:
  /// **'Delete all chats'**
  String get assistantDeleteAllChats;

  /// No description provided for @assistantDeleteAllChatsTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete all chats?'**
  String get assistantDeleteAllChatsTitle;

  /// No description provided for @yesterday.
  ///
  /// In en, this message translates to:
  /// **'Yesterday'**
  String get yesterday;

  /// No description provided for @assistantSelectedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} selected'**
  String assistantSelectedCount(int count);

  /// No description provided for @assistantDeleteChatsTitle.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Delete 1 chat?} other{Delete {count} chats?}}'**
  String assistantDeleteChatsTitle(int count);

  /// No description provided for @autoSyncOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get autoSyncOff;

  /// No description provided for @autoSyncDaily.
  ///
  /// In en, this message translates to:
  /// **'Daily'**
  String get autoSyncDaily;

  /// No description provided for @autoSyncOffHint.
  ///
  /// In en, this message translates to:
  /// **'Never back up automatically'**
  String get autoSyncOffHint;

  /// No description provided for @autoSyncDailyHint.
  ///
  /// In en, this message translates to:
  /// **'Back up every day'**
  String get autoSyncDailyHint;

  /// No description provided for @autoSyncWeeklyHint.
  ///
  /// In en, this message translates to:
  /// **'Back up once a week'**
  String get autoSyncWeeklyHint;

  /// No description provided for @autoSyncMonthlyHint.
  ///
  /// In en, this message translates to:
  /// **'Back up once a month'**
  String get autoSyncMonthlyHint;

  /// No description provided for @selectCurrency.
  ///
  /// In en, this message translates to:
  /// **'Select Currency'**
  String get selectCurrency;

  /// No description provided for @currencyInr.
  ///
  /// In en, this message translates to:
  /// **'Indian Rupee'**
  String get currencyInr;

  /// No description provided for @currencyUsd.
  ///
  /// In en, this message translates to:
  /// **'US Dollar'**
  String get currencyUsd;

  /// No description provided for @settingsUpdated.
  ///
  /// In en, this message translates to:
  /// **'Settings updated'**
  String get settingsUpdated;

  /// No description provided for @chooseBackup.
  ///
  /// In en, this message translates to:
  /// **'Choose Backup'**
  String get chooseBackup;

  /// No description provided for @success.
  ///
  /// In en, this message translates to:
  /// **'Success'**
  String get success;

  /// No description provided for @unknownDate.
  ///
  /// In en, this message translates to:
  /// **'Unknown date'**
  String get unknownDate;

  /// No description provided for @currencyChangedTo.
  ///
  /// In en, this message translates to:
  /// **'Currency changed to {code}'**
  String currencyChangedTo(String code);

  /// No description provided for @aiProdAdjustStock.
  ///
  /// In en, this message translates to:
  /// **'Adjust stock'**
  String get aiProdAdjustStock;

  /// No description provided for @aiProdArchiveProduct.
  ///
  /// In en, this message translates to:
  /// **'Archive product'**
  String get aiProdArchiveProduct;

  /// No description provided for @aiProdChangePrices.
  ///
  /// In en, this message translates to:
  /// **'Change prices'**
  String get aiProdChangePrices;

  /// No description provided for @aiProdName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get aiProdName;

  /// No description provided for @aiProdHsnCode.
  ///
  /// In en, this message translates to:
  /// **'HSN/SAC code'**
  String get aiProdHsnCode;

  /// No description provided for @aiProdStock.
  ///
  /// In en, this message translates to:
  /// **'Stock'**
  String get aiProdStock;

  /// No description provided for @aiProdChange.
  ///
  /// In en, this message translates to:
  /// **'Change'**
  String get aiProdChange;

  /// No description provided for @aiProdReason.
  ///
  /// In en, this message translates to:
  /// **'Reason'**
  String get aiProdReason;

  /// No description provided for @aiProdPrice.
  ///
  /// In en, this message translates to:
  /// **'Price'**
  String get aiProdPrice;

  /// No description provided for @aiProdRoundTo.
  ///
  /// In en, this message translates to:
  /// **'Round to'**
  String get aiProdRoundTo;

  /// No description provided for @aiProdWhatHappens.
  ///
  /// In en, this message translates to:
  /// **'What happens'**
  String get aiProdWhatHappens;

  /// No description provided for @aiProdNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get aiProdNone;

  /// No description provided for @aiProdWillArchive.
  ///
  /// In en, this message translates to:
  /// **'Archived: hidden from the catalogue, past records keep it'**
  String get aiProdWillArchive;

  /// No description provided for @aiProdWillDelete.
  ///
  /// In en, this message translates to:
  /// **'Deleted for good (never used in a sale or purchase)'**
  String get aiProdWillDelete;

  /// No description provided for @aiProdWillDeleteOrArchive.
  ///
  /// In en, this message translates to:
  /// **'Deleted, or archived if a purchase uses it'**
  String get aiProdWillDeleteOrArchive;

  /// No description provided for @aiProdFromTo.
  ///
  /// In en, this message translates to:
  /// **'{from} → {to}'**
  String aiProdFromTo(String from, String to);

  /// No description provided for @aiProdPercent.
  ///
  /// In en, this message translates to:
  /// **'{rate}%'**
  String aiProdPercent(String rate);

  /// No description provided for @aiProdQtyWithUnit.
  ///
  /// In en, this message translates to:
  /// **'{qty} {unit}'**
  String aiProdQtyWithUnit(String qty, String unit);

  /// No description provided for @aiProdSellingBelowCost.
  ///
  /// In en, this message translates to:
  /// **'{product} sells for less than it costs'**
  String aiProdSellingBelowCost(String product);

  /// No description provided for @aiProdMoreProducts.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{+1 more} other{+{count} more}}'**
  String aiProdMoreProducts(int count);

  /// No description provided for @aiReportCustomerDuesTitle.
  ///
  /// In en, this message translates to:
  /// **'Customer dues'**
  String get aiReportCustomerDuesTitle;

  /// No description provided for @aiReportFileNameRange.
  ///
  /// In en, this message translates to:
  /// **'{title} {from} to {to}'**
  String aiReportFileNameRange(String title, String from, String to);

  /// No description provided for @aiReportFileNameOn.
  ///
  /// In en, this message translates to:
  /// **'{title} {date}'**
  String aiReportFileNameOn(String title, String date);

  /// No description provided for @aiReportPeriod.
  ///
  /// In en, this message translates to:
  /// **'Period'**
  String get aiReportPeriod;

  /// No description provided for @aiReportAsOf.
  ///
  /// In en, this message translates to:
  /// **'As of'**
  String get aiReportAsOf;

  /// No description provided for @aiReportGeneratedOn.
  ///
  /// In en, this message translates to:
  /// **'Generated on'**
  String get aiReportGeneratedOn;

  /// No description provided for @aiReportDateRange.
  ///
  /// In en, this message translates to:
  /// **'{from} to {to}'**
  String aiReportDateRange(String from, String to);

  /// No description provided for @aiReportPageOf.
  ///
  /// In en, this message translates to:
  /// **'Page {page} of {pages}'**
  String aiReportPageOf(int page, int pages);

  /// No description provided for @aiReportNoRows.
  ///
  /// In en, this message translates to:
  /// **'Nothing to show.'**
  String get aiReportNoRows;

  /// No description provided for @aiReportTotals.
  ///
  /// In en, this message translates to:
  /// **'Totals'**
  String get aiReportTotals;

  /// No description provided for @aiReportCollected.
  ///
  /// In en, this message translates to:
  /// **'Collected'**
  String get aiReportCollected;

  /// No description provided for @aiReportStillDue.
  ///
  /// In en, this message translates to:
  /// **'Still due'**
  String get aiReportStillDue;

  /// No description provided for @aiReportStockValue.
  ///
  /// In en, this message translates to:
  /// **'Stock value (at cost)'**
  String get aiReportStockValue;

  /// No description provided for @aiReportTotalSpent.
  ///
  /// In en, this message translates to:
  /// **'Total spent'**
  String get aiReportTotalSpent;

  /// No description provided for @aiReportInvoice.
  ///
  /// In en, this message translates to:
  /// **'Invoice'**
  String get aiReportInvoice;

  /// No description provided for @aiReportPhone.
  ///
  /// In en, this message translates to:
  /// **'Phone'**
  String get aiReportPhone;

  /// No description provided for @aiReportPaid.
  ///
  /// In en, this message translates to:
  /// **'Paid'**
  String get aiReportPaid;

  /// No description provided for @aiReportDueSales.
  ///
  /// In en, this message translates to:
  /// **'Unpaid sales'**
  String get aiReportDueSales;

  /// No description provided for @aiReportLastSale.
  ///
  /// In en, this message translates to:
  /// **'Last sale'**
  String get aiReportLastSale;

  /// No description provided for @aiReportGstRate.
  ///
  /// In en, this message translates to:
  /// **'GST %'**
  String get aiReportGstRate;

  /// No description provided for @aiReportHsnCode.
  ///
  /// In en, this message translates to:
  /// **'HSN/SAC'**
  String get aiReportHsnCode;

  /// No description provided for @aiReportBillNo.
  ///
  /// In en, this message translates to:
  /// **'Bill no.'**
  String get aiReportBillNo;

  /// No description provided for @aiReportItemLine.
  ///
  /// In en, this message translates to:
  /// **'{name} x {quantity}'**
  String aiReportItemLine(String name, String quantity);

  /// No description provided for @aiBizUpdateProfile.
  ///
  /// In en, this message translates to:
  /// **'Update shop profile'**
  String get aiBizUpdateProfile;

  /// No description provided for @aiBizStateFromGstin.
  ///
  /// In en, this message translates to:
  /// **'State set from the GSTIN: {state}'**
  String aiBizStateFromGstin(String state);

  /// No description provided for @aiRecCustomerType.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get aiRecCustomerType;

  /// No description provided for @aiRecSupplier.
  ///
  /// In en, this message translates to:
  /// **'Supplier'**
  String get aiRecSupplier;

  /// No description provided for @aiRecYes.
  ///
  /// In en, this message translates to:
  /// **'Yes'**
  String get aiRecYes;

  /// No description provided for @aiRecNo.
  ///
  /// In en, this message translates to:
  /// **'No'**
  String get aiRecNo;

  /// No description provided for @aiRecItemLine.
  ///
  /// In en, this message translates to:
  /// **'{qty} × {item}'**
  String aiRecItemLine(String qty, String item);

  /// No description provided for @aiRecEachCost.
  ///
  /// In en, this message translates to:
  /// **'{unitCost} each · {lineTotal}'**
  String aiRecEachCost(String unitCost, String lineTotal);

  /// No description provided for @aiRecStockOf.
  ///
  /// In en, this message translates to:
  /// **'{product} stock'**
  String aiRecStockOf(String product);

  /// No description provided for @aiRecCostPriceOf.
  ///
  /// In en, this message translates to:
  /// **'{product} cost price'**
  String aiRecCostPriceOf(String product);

  /// No description provided for @aiRecToday.
  ///
  /// In en, this message translates to:
  /// **'{date} (today)'**
  String aiRecToday(String date);

  /// No description provided for @aiRecNotInCatalogue.
  ///
  /// In en, this message translates to:
  /// **'Not in your products, so no stock changes: {items}'**
  String aiRecNotInCatalogue(String items);

  /// No description provided for @aiFilePdf.
  ///
  /// In en, this message translates to:
  /// **'PDF'**
  String get aiFilePdf;

  /// No description provided for @aiFileSheet.
  ///
  /// In en, this message translates to:
  /// **'Sheet'**
  String get aiFileSheet;

  /// No description provided for @aiFileGone.
  ///
  /// In en, this message translates to:
  /// **'No longer on this phone'**
  String get aiFileGone;

  /// No description provided for @aiFileShareFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t share the file.'**
  String get aiFileShareFailed;

  /// No description provided for @backupFileTitle.
  ///
  /// In en, this message translates to:
  /// **'Save backup file'**
  String get backupFileTitle;

  /// No description provided for @backupFileSubtitle.
  ///
  /// In en, this message translates to:
  /// **'All your data in one file. Keep it private.'**
  String get backupFileSubtitle;

  /// No description provided for @restoreFileTitle.
  ///
  /// In en, this message translates to:
  /// **'Restore from file'**
  String get restoreFileTitle;

  /// No description provided for @restoreFileSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Open a Salescheck backup file'**
  String get restoreFileSubtitle;

  /// No description provided for @restoreConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Replace all data?'**
  String get restoreConfirmTitle;

  /// No description provided for @restoreConfirmHint.
  ///
  /// In en, this message translates to:
  /// **'Everything in Salescheck will be replaced with this backup.'**
  String get restoreConfirmHint;

  /// No description provided for @restoreBackupFrom.
  ///
  /// In en, this message translates to:
  /// **'Backup from {date}'**
  String restoreBackupFrom(String date);

  /// No description provided for @restoreReplaceAction.
  ///
  /// In en, this message translates to:
  /// **'Replace my data'**
  String get restoreReplaceAction;

  /// No description provided for @backupPreparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing backup…'**
  String get backupPreparing;

  /// No description provided for @backupRestoring.
  ///
  /// In en, this message translates to:
  /// **'Restoring…'**
  String get backupRestoring;

  /// No description provided for @backupRestored.
  ///
  /// In en, this message translates to:
  /// **'Your data is restored.'**
  String get backupRestored;

  /// No description provided for @backupNotValid.
  ///
  /// In en, this message translates to:
  /// **'This file isn\'t a Salescheck backup.'**
  String get backupNotValid;

  /// No description provided for @backupNeedsUpdate.
  ///
  /// In en, this message translates to:
  /// **'This backup is from a newer version of Salescheck. Update the app, then try again.'**
  String get backupNeedsUpdate;

  /// No description provided for @backupFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t make the backup.'**
  String get backupFailed;

  /// No description provided for @restoreFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t restore. Your data is unchanged.'**
  String get restoreFailed;

  /// No description provided for @paneSelectSale.
  ///
  /// In en, this message translates to:
  /// **'Select a sale to see its details.'**
  String get paneSelectSale;

  /// No description provided for @paneSelectCustomer.
  ///
  /// In en, this message translates to:
  /// **'Select a customer to see their sales and dues.'**
  String get paneSelectCustomer;

  /// No description provided for @paneSelectProduct.
  ///
  /// In en, this message translates to:
  /// **'Select a product to edit it.'**
  String get paneSelectProduct;

  /// No description provided for @premiumBenefitOwnKey.
  ///
  /// In en, this message translates to:
  /// **'Use your own AI provider: Gemini, ChatGPT, Claude and more'**
  String get premiumBenefitOwnKey;

  /// No description provided for @premiumBenefitPrivate.
  ///
  /// In en, this message translates to:
  /// **'Your key stays on this device. Chats go straight to your provider.'**
  String get premiumBenefitPrivate;

  /// No description provided for @assistantPremiumRequired.
  ///
  /// In en, this message translates to:
  /// **'AI chat is part of Salescheck Premium.'**
  String get assistantPremiumRequired;

  /// No description provided for @aiChatTitle.
  ///
  /// In en, this message translates to:
  /// **'AI chat'**
  String get aiChatTitle;

  /// No description provided for @aiChatLocked.
  ///
  /// In en, this message translates to:
  /// **'Included with Premium'**
  String get aiChatLocked;

  /// No description provided for @bulkMenuLabel.
  ///
  /// In en, this message translates to:
  /// **'Import and export'**
  String get bulkMenuLabel;

  /// No description provided for @bulkImport.
  ///
  /// In en, this message translates to:
  /// **'Import from a sheet'**
  String get bulkImport;

  /// No description provided for @bulkImportHint.
  ///
  /// In en, this message translates to:
  /// **'Add or update from a CSV file (Excel or Google Sheets)'**
  String get bulkImportHint;

  /// No description provided for @bulkImportSalesHint.
  ///
  /// In en, this message translates to:
  /// **'Add past sales from a CSV file. Stock doesn\'t change.'**
  String get bulkImportSalesHint;

  /// No description provided for @bulkTemplate.
  ///
  /// In en, this message translates to:
  /// **'Download template'**
  String get bulkTemplate;

  /// No description provided for @bulkTemplateHint.
  ///
  /// In en, this message translates to:
  /// **'A CSV with the columns to fill in, and examples'**
  String get bulkTemplateHint;

  /// No description provided for @bulkExport.
  ///
  /// In en, this message translates to:
  /// **'Export'**
  String get bulkExport;

  /// No description provided for @bulkExportHint.
  ///
  /// In en, this message translates to:
  /// **'Everything as a CSV file you can open in Excel'**
  String get bulkExportHint;

  /// No description provided for @bulkSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved.'**
  String get bulkSaved;

  /// No description provided for @bulkSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the file.'**
  String get bulkSaveFailed;

  /// No description provided for @bulkReadFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t read this file. Save it as CSV and try again.'**
  String get bulkReadFailed;

  /// No description provided for @bulkPreviewTitle.
  ///
  /// In en, this message translates to:
  /// **'Ready to import'**
  String get bulkPreviewTitle;

  /// No description provided for @bulkNothing.
  ///
  /// In en, this message translates to:
  /// **'Nothing to import from this file.'**
  String get bulkNothing;

  /// No description provided for @bulkWillAdd.
  ///
  /// In en, this message translates to:
  /// **'{count} new'**
  String bulkWillAdd(int count);

  /// No description provided for @bulkWillUpdate.
  ///
  /// In en, this message translates to:
  /// **'{count} updated'**
  String bulkWillUpdate(int count);

  /// No description provided for @bulkUnchanged.
  ///
  /// In en, this message translates to:
  /// **'{count} already in the app'**
  String bulkUnchanged(int count);

  /// No description provided for @bulkSkipped.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 row skipped} other{{count} rows skipped}}'**
  String bulkSkipped(int count);

  /// No description provided for @bulkImportButton.
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get bulkImportButton;

  /// No description provided for @bulkImported.
  ///
  /// In en, this message translates to:
  /// **'Imported {count}.'**
  String bulkImported(int count);

  /// No description provided for @bulkSomeFailed.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 row couldn\'t be saved.} other{{count} rows couldn\'t be saved.}}'**
  String bulkSomeFailed(int count);

  /// No description provided for @bulkIssueRow.
  ///
  /// In en, this message translates to:
  /// **'Row {line}: {problem}'**
  String bulkIssueRow(int line, String problem);

  /// No description provided for @bulkIssueNoHeader.
  ///
  /// In en, this message translates to:
  /// **'The first row needs the column names from the template.'**
  String get bulkIssueNoHeader;

  /// No description provided for @bulkIssueMissingName.
  ///
  /// In en, this message translates to:
  /// **'name is empty'**
  String get bulkIssueMissingName;

  /// No description provided for @bulkIssueMissingPhone.
  ///
  /// In en, this message translates to:
  /// **'phone is missing'**
  String get bulkIssueMissingPhone;

  /// No description provided for @bulkIssueMissingItem.
  ///
  /// In en, this message translates to:
  /// **'item is empty'**
  String get bulkIssueMissingItem;

  /// No description provided for @bulkIssueBadNumber.
  ///
  /// In en, this message translates to:
  /// **'{column} isn\'t a number'**
  String bulkIssueBadNumber(String column);

  /// No description provided for @bulkIssueBadDate.
  ///
  /// In en, this message translates to:
  /// **'date not understood (write it as 2026-11-13)'**
  String get bulkIssueBadDate;

  /// No description provided for @bulkIssuePayLaterPhone.
  ///
  /// In en, this message translates to:
  /// **'pay later needs the customer’s phone'**
  String get bulkIssuePayLaterPhone;

  /// No description provided for @bulkIssueDuplicate.
  ///
  /// In en, this message translates to:
  /// **'repeats an earlier row or an existing name'**
  String get bulkIssueDuplicate;

  /// No description provided for @bulkIssueBarcode.
  ///
  /// In en, this message translates to:
  /// **'barcode belongs to another product'**
  String get bulkIssueBarcode;

  /// No description provided for @bulkIssueFailed.
  ///
  /// In en, this message translates to:
  /// **'couldn\'t be saved'**
  String get bulkIssueFailed;

  /// No description provided for @appUpdateAvailableTitle.
  ///
  /// In en, this message translates to:
  /// **'Update available'**
  String get appUpdateAvailableTitle;

  /// No description provided for @appUpdateAvailableMessage.
  ///
  /// In en, this message translates to:
  /// **'A new version of Salescheck is ready.'**
  String get appUpdateAvailableMessage;

  /// No description provided for @appUpdateVersion.
  ///
  /// In en, this message translates to:
  /// **'Version {version}'**
  String appUpdateVersion(String version);

  /// No description provided for @appUpdateAction.
  ///
  /// In en, this message translates to:
  /// **'Update'**
  String get appUpdateAction;

  /// No description provided for @appUpdateLater.
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get appUpdateLater;

  /// No description provided for @appUpdateDownloadedTitle.
  ///
  /// In en, this message translates to:
  /// **'Update downloaded'**
  String get appUpdateDownloadedTitle;

  /// No description provided for @appUpdateDownloadedMessage.
  ///
  /// In en, this message translates to:
  /// **'Restart Salescheck to finish updating.'**
  String get appUpdateDownloadedMessage;

  /// No description provided for @appUpdateRestart.
  ///
  /// In en, this message translates to:
  /// **'Restart'**
  String get appUpdateRestart;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['as', 'bn', 'en', 'hi'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'as':
      return AppLocalizationsAs();
    case 'bn':
      return AppLocalizationsBn();
    case 'en':
      return AppLocalizationsEn();
    case 'hi':
      return AppLocalizationsHi();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
