import '../common/page_header.dart';
import '../../core/layout/adaptive.dart';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/theme/app_icons.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:vecvel_daily_sales/core/theme/colors.dart';
import 'package:vecvel_daily_sales/core/theme/app_toast.dart';
import '../../core/di/injection.dart';
import '../../core/utils/currency_utils.dart';
import '../../logic/sync/sync_bloc.dart';
import '../../logic/locale/locale_cubit.dart';
import '../../core/network/preference_service.dart';
import '../../domain/repositories/settings_repository.dart';
import '../../data/backup/backup_service.dart';
import '../../data/datasources/local/app_database.dart';
import '../../domain/repositories/sales_repository.dart'
    show UnsupportedBackupFormatException;
import '../../l10n/gen_l10n/app_localizations.dart';
import '../../data/ai/ai_settings_store.dart';
import '../../domain/premium/premium.dart';
import '../../domain/repositories/assistant_chat_repository.dart';
import '../assistant/ai_provider_sheet.dart';
import '../business/business_page.dart';
import '../premium/premium_page.dart';
import '../onboarding/language_selection_page.dart';

// Currency data model
class _Currency {
  final String code;
  final String label;
  final String symbol;

  const _Currency({
    required this.code,
    required this.label,
    required this.symbol,
  });
}

const _currencies = [
  _Currency(code: 'INR', label: 'Indian Rupee', symbol: '₹'),
  _Currency(code: 'USD', label: 'US Dollar', symbol: '\$'),
];

/// [_Currency.label] in the app's language.
String _currencyName(AppLocalizations? l10n, _Currency c) => switch (c.code) {
  'INR' => l10n?.currencyInr ?? c.label,
  'USD' => l10n?.currencyUsd ?? c.label,
  _ => c.label,
};

/// Same rules as [CurrencyUtils.formatShort], but for a given number format,
/// so the Number Format sheet can preview both choices side by side.
String _shortExample(double amount, bool indian) {
  final value = amount.abs();
  final units = indian
      ? const [(1e7, 'Cr'), (1e5, 'L'), (1e3, 'K')]
      : const [(1e9, 'B'), (1e6, 'M'), (1e3, 'K')];
  final symbol = CurrencyUtils.currencySymbol;
  for (final (unit, suffix) in units) {
    if (value >= unit) {
      final scaled = value / unit;
      final digits = scaled < 10 ? 2 : (scaled < 100 ? 1 : 0);
      final pattern = digits == 0 ? '0' : '0.${'#' * digits}';
      return '$symbol${NumberFormat(pattern, 'en_US').format(scaled)}$suffix';
    }
  }
  final pattern = indian ? '#,##,##0.##' : '#,##0.##';
  return '$symbol${NumberFormat(pattern, 'en_US').format(value)}';
}

/// The Settings tab.
class SettingsPage extends StatefulWidget {
  /// Defaults to the app's [PremiumService]. The row shows only where
  /// Premium can be bought (store keys set, supported platform) or is active.
  final PremiumService? premium;

  const SettingsPage({super.key, this.premium});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final PremiumService? _premium =
      widget.premium ??
      (sl.isRegistered<PremiumService>() ? sl<PremiumService>() : null);
  late String _currentCurrency;
  late String _autoSyncInterval;
  late String _numberFormat;
  final _ownerNameController = TextEditingController();
  final _businessNameController = TextEditingController();
  Setting? _settings;

  /// AI chat: its settings with Premium, the Premium screen without.
  Widget _aiChatRow(BuildContext context, PremiumState premium) {
    final l10n = AppLocalizations.of(context);
    final unlocked = premium.unlocks(PremiumFeature.assistant);
    return _SettingsRow(
      leading: const _RowIcon(AppIcons.aiChat),
      title: l10n?.aiChatTitle ?? 'AI chat',
      subtitle: unlocked ? null : (l10n?.aiChatLocked ?? 'Included with Premium'),
      showChevron: true,
      onTap: () {
        if (!unlocked || !sl.isRegistered<AiSettingsStore>()) {
          openPremium(context, service: _premium);
          return;
        }
        AiProviderSheet.show(
          context,
          store: sl<AiSettingsStore>(),
          chats: sl.isRegistered<AssistantChatRepository>()
              ? sl<AssistantChatRepository>()
              : null,
        );
      },
    );
  }

  @override
  void initState() {
    super.initState();
    _currentCurrency = sl<PreferenceService>().getCurrency();
    _autoSyncInterval = sl<PreferenceService>().getAutoSyncInterval();
    _numberFormat = sl<PreferenceService>().getNumberFormat();
    _loadSettings();
    // Silent reconnection attempt
    sl<SyncBloc>().add(InitializeSync());
  }

  String _getLanguageName(String code) {
    switch (code) {
      case 'hi':
        return 'हिंदी (Hindi)';
      case 'bn':
        return 'বাংলা (Bengali)';
      case 'as':
        return 'অসমীয়া (Assamese)';
      default:
        return 'English';
    }
  }

  /// Shown under the backup rows while a backup file is made or restored.
  String? _fileBusy;

  /// Makes a backup file and opens the share sheet (Files, WhatsApp, Drive…).
  Future<void> _saveBackupFile(BuildContext rowContext) async {
    final l10n = AppLocalizations.of(context);
    final box = rowContext.findRenderObject() as RenderBox?;
    final origin =
        box == null ? null : box.localToGlobal(Offset.zero) & box.size;
    setState(() => _fileBusy = l10n?.backupPreparing ?? 'Preparing backup…');
    try {
      final file = await sl<BackupService>().createForSharing();
      if (!mounted) return;
      setState(() => _fileBusy = null);
      await Share.shareXFiles(
        [XFile(file.path, mimeType: 'application/zip')],
        sharePositionOrigin: origin,
      );
    } catch (_) {
      if (mounted) {
        AppToast.showError(
          context,
          title: l10n?.backupFailed ?? "Couldn't make the backup.",
        );
      }
    } finally {
      if (mounted && _fileBusy != null) setState(() => _fileBusy = null);
    }
  }

  /// Opens a backup file, shows what it holds, and restores it on yes.
  Future<void> _restoreFromFile() async {
    final l10n = AppLocalizations.of(context);
    final picked = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(
          label: 'Salescheck backup',
          extensions: ['zip', 'json'],
          uniformTypeIdentifiers: ['public.zip-archive', 'public.json'],
          mimeTypes: [
            'application/zip',
            'application/x-zip-compressed',
            'application/json',
            'application/octet-stream',
          ],
        ),
      ],
    );
    if (picked == null || !mounted) return;
    final backups = sl<BackupService>();
    setState(() => _fileBusy = l10n?.backupRestoring ?? 'Restoring…');
    final OpenedBackup opened;
    try {
      opened = await backups.open(File(picked.path));
    } catch (e) {
      if (mounted) {
        setState(() => _fileBusy = null);
        AppToast.showError(
          context,
          title: e is UnsupportedBackupFormatException
              ? (l10n?.backupNeedsUpdate ??
                    'This backup is from a newer version of Salescheck. Update the app, then try again.')
              : (l10n?.backupNotValid ?? "This file isn't a Salescheck backup."),
        );
      }
      return;
    }
    if (!mounted) {
      await opened.discard();
      return;
    }
    setState(() => _fileBusy = null);
    if (!await _confirmRestore(opened.summary)) {
      await opened.discard();
      return;
    }
    if (!mounted) return;
    setState(() => _fileBusy = l10n?.backupRestoring ?? 'Restoring…');
    try {
      await backups.restore(opened);
      if (!mounted) return;
      _reloadAfterRestore();
      AppToast.showSuccess(
        context,
        title: l10n?.backupRestored ?? 'Your data is restored.',
      );
    } catch (_) {
      if (mounted) {
        AppToast.showError(
          context,
          title:
              l10n?.restoreFailed ?? "Couldn't restore. Your data is unchanged.",
        );
      }
    } finally {
      if (mounted) setState(() => _fileBusy = null);
    }
  }

  /// Asks before a restore replaces everything, showing what the backup has.
  Future<bool> _confirmRestore(BackupSummary summary) async {
    final l10n = AppLocalizations.of(context);
    final palette = context.palette;
    final locale = Localizations.localeOf(context).toString();
    String count(int n) {
      try {
        return NumberFormat.decimalPattern(locale).format(n);
      } catch (_) {
        return NumberFormat.decimalPattern().format(n);
      }
    }

    final rows = <(String, int)>[
      (l10n?.sales ?? 'Sales', summary.sales),
      (l10n?.products ?? 'Products', summary.products),
      (l10n?.customers ?? 'Customers', summary.customers),
      (l10n?.purchases ?? 'Purchases', summary.purchases),
      (l10n?.expenses ?? 'Expenses', summary.expenses),
    ];
    final ok = await showModalBottomSheet<bool>(
      useRootNavigator: true,
      context: context,
      backgroundColor: palette.card,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheet) => _SheetBody(
        title: l10n?.restoreConfirmTitle ?? 'Replace all data?',
        hint:
            l10n?.restoreConfirmHint ??
            'Everything in Salescheck will be replaced with this backup.',
        children: [
          if (summary.createdAt != null) ...[
            Text(
              l10n?.restoreBackupFrom(_backupDate(sheet, summary.createdAt)) ??
                  'Backup from ${_backupDate(sheet, summary.createdAt)}',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: palette.textSecondary,
              ),
            ),
            const SizedBox(height: 8),
          ],
          _OptionGroup(
            children: [
              for (final (label, n) in rows)
                _SummaryRow(label: label, value: count(n)),
            ],
          ),
          const SizedBox(height: 16),
          _PrimaryButton(
            label: l10n?.restoreReplaceAction ?? 'Replace my data',
            onTap: () => Navigator.pop(sheet, true),
          ),
          const SizedBox(height: 4),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => Navigator.pop(sheet, false),
            child: Container(
              height: 44,
              alignment: Alignment.center,
              child: Text(
                l10n?.cancel ?? 'Cancel',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: palette.textSecondary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  /// After a restore this screen shows the restored shop and preferences.
  void _reloadAfterRestore() {
    setState(() {
      _currentCurrency = sl<PreferenceService>().getCurrency();
      _numberFormat = sl<PreferenceService>().getNumberFormat();
    });
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final settings = await sl<SettingsRepository>().getSettings();
    setState(() {
      _settings = settings;
      if (settings != null) {
        _ownerNameController.text = settings.shopOwnerName ?? '';
        _businessNameController.text = settings.businessName ?? '';
      }
    });
  }

  @override
  void dispose() {
    _ownerNameController.dispose();
    _businessNameController.dispose();
    super.dispose();
  }

  void _updateCurrency(String newCode) {
    setState(() => _currentCurrency = newCode);
    sl<PreferenceService>().setCurrency(newCode);
    final l10n = AppLocalizations.of(context);
    AppToast.showSuccess(
      context,
      title: l10n?.settingsUpdated ?? 'Settings updated',
      description:
          l10n?.currencyChangedTo(newCode) ?? 'Currency changed to $newCode',
    );
  }

  void _updateAutoSync(String interval) {
    setState(() => _autoSyncInterval = interval);
    sl<SyncBloc>().add(UpdateAutoSyncInterval(interval));
  }

  void _updateNumberFormat(String format) {
    setState(() => _numberFormat = format);
    sl<PreferenceService>().setNumberFormat(format);
  }

  /// "Indian · K, L, Cr" -> "Indian" for the trailing value of the row.
  String _shortLabel(String label) => label.split(' · ').first;

  Future<T?> _openSheet<T>(WidgetBuilder builder) {
    return showModalBottomSheet<T>(
      useRootNavigator: true,
      context: context,
      isScrollControlled: true,
      backgroundColor: context.palette.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: builder,
    );
  }

  void _showProfileSheet() {
    _openSheet(
      (context) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: _SheetBody(
          title: AppLocalizations.of(context)?.shopDetails ?? 'Shop Details',
          hint:
              AppLocalizations.of(context)?.shopDetailsSubtitle ??
              'These details are used in payment reminders.',
          children: [
            _SheetField(
              controller: _ownerNameController,
              icon: AppIcons.user,
              hint:
                  '${AppLocalizations.of(context)?.ownerName ?? 'Shop Owner Name'} *',
            ),
            const SizedBox(height: 10),
            _SheetField(
              controller: _businessNameController,
              icon: AppIcons.store,
              hint:
                  AppLocalizations.of(context)?.businessNameOptional ??
                  'Business Name (Optional)',
            ),
            const SizedBox(height: 20),
            _PrimaryButton(
              label:
                  AppLocalizations.of(context)?.saveDetails ?? 'Save Details',
              onTap: () async {
                if (_ownerNameController.text.trim().isEmpty) {
                  AppToast.showError(
                    context,
                    title: AppLocalizations.of(context)?.required ?? 'Required',
                    description:
                        AppLocalizations.of(context)?.enterOwnerName ??
                        'Please enter shop owner name',
                  );
                  return;
                }
                final navigator = Navigator.of(context);
                await sl<SettingsRepository>().saveSettings(
                  shopOwnerName: _ownerNameController.text.trim(),
                  businessName: _businessNameController.text.trim(),
                );
                _loadSettings();
                navigator.pop();
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showCurrencyPicker() {
    _openSheet(
      (context) => _SheetBody(
        title:
            AppLocalizations.of(context)?.selectCurrency ?? 'Select Currency',
        hint:
            AppLocalizations.of(context)?.chooseCurrencySubtitle ??
            'Choose your preferred currency for display and transactions.',
        children: [
          _OptionGroup(
            children: [
              for (final currency in _currencies)
                _OptionRow(
                  leadingText: currency.symbol,
                  title: _currencyName(AppLocalizations.of(context), currency),
                  subtitle: currency.code,
                  selected: currency.code == _currentCurrency,
                  onTap: () {
                    _updateCurrency(currency.code);
                    Navigator.pop(context);
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }

  void _showLanguagePicker() {
    final localeCubit = context.read<LocaleCubit>();
    _openSheet(
      (sheetContext) => _SheetBody(
        title:
            AppLocalizations.of(sheetContext)?.selectLanguage ??
            'Select Language',
        hint:
            AppLocalizations.of(sheetContext)?.chooseLanguageSubtitle ??
            'Choose your preferred language for the app',
        children: [
          _OptionGroup(
            children: [
              for (final language in LanguageSelectionPage.supportedLanguages)
                _OptionRow(
                  key: Key('language-${language.code}'),
                  leadingText: language.shortCode,
                  title: language.nativeName,
                  subtitle: language.name,
                  selected: language.code == localeCubit.state.languageCode,
                  onTap: () {
                    localeCubit.changeLocale(language.code);
                    Navigator.pop(sheetContext);
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }

  void _showNumberFormatPicker() {
    final l10n = AppLocalizations.of(context);
    const samples = [3580.0, 148200.0, 25000000.0];
    String examples(bool indian) =>
        samples.map((v) => _shortExample(v, indian)).join(' · ');

    _openSheet(
      (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          Widget option(String value, String label) => _OptionRow(
            title: label,
            subtitle: examples(value == 'indian'),
            selected: _numberFormat == value,
            onTap: () {
              _updateNumberFormat(value);
              setSheetState(() {});
            },
          );
          return _SheetBody(
            title: l10n?.numberFormat ?? 'Number Format',
            hint: l10n?.numberFormatHint ?? 'How large amounts are shortened',
            children: [
              _OptionGroup(
                children: [
                  option(
                    'indian',
                    l10n?.numberFormatIndian ?? 'Indian · K, L, Cr',
                  ),
                  option(
                    'international',
                    l10n?.numberFormatInternational ??
                        'International · K, M, B',
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                l10n?.numberFormatFullNote ??
                    'Amounts below 1,000 always show in full.',
                style: TextStyle(
                  fontSize: 13,
                  color: context.palette.textTertiary,
                ),
              ),
              const SizedBox(height: 20),
              _PrimaryButton(
                label: l10n?.done ?? 'Done',
                onTap: () => Navigator.pop(sheetContext),
              ),
            ],
          );
        },
      ),
    );
  }

  /// The Auto-Sync interval's name in the app's language.
  static String _intervalLabel(AppLocalizations? l10n, String interval) =>
      switch (interval) {
        'off' => l10n?.autoSyncOff ?? 'Off',
        'daily' => l10n?.autoSyncDaily ?? 'Daily',
        'weekly' => l10n?.weekly ?? 'Weekly',
        _ => l10n?.monthly ?? 'Monthly',
      };

  void _showAutoSyncPicker() {
    final l10n = AppLocalizations.of(context);
    final intervals = [
      {
        'value': 'off',
        'label': _intervalLabel(l10n, 'off'),
        'subtitle': l10n?.autoSyncOffHint ?? 'Never back up automatically',
        'icon': AppIcons.syncOff,
      },
      {
        'value': 'daily',
        'label': _intervalLabel(l10n, 'daily'),
        'subtitle': l10n?.autoSyncDailyHint ?? 'Back up every day',
        'icon': AppIcons.calendarDay,
      },
      {
        'value': 'weekly',
        'label': _intervalLabel(l10n, 'weekly'),
        'subtitle': l10n?.autoSyncWeeklyHint ?? 'Back up once a week',
        'icon': AppIcons.calendarWeek,
      },
      {
        'value': 'monthly',
        'label': _intervalLabel(l10n, 'monthly'),
        'subtitle': l10n?.autoSyncMonthlyHint ?? 'Back up once a month',
        'icon': AppIcons.calendarMonth,
      },
    ];

    _openSheet(
      (context) => _SheetBody(
        title:
            AppLocalizations.of(context)?.autoSyncInterval ??
            'Auto-Sync Interval',
        hint:
            AppLocalizations.of(context)?.chooseBackupFrequency ??
            'Choose how often your local data is backed up to Google Drive.',
        children: [
          _OptionGroup(
            children: [
              for (final interval in intervals)
                _OptionRow(
                  icon: interval['icon'] as AppIconData,
                  title: interval['label'] as String,
                  subtitle: interval['subtitle'] as String,
                  selected: interval['value'] == _autoSyncInterval,
                  onTap: () {
                    _updateAutoSync(interval['value'] as String);
                    Navigator.pop(context);
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = AppLocalizations.of(context);
    final selectedCurrency = _currencies.firstWhere(
      (c) => c.code == _currentCurrency,
    );
    final hasProfile =
        _settings?.shopOwnerName != null &&
        _settings!.shopOwnerName!.isNotEmpty;
    final lastSync = sl<PreferenceService>().getLastSyncTime();
    final packageInfo = sl<PackageInfo>();
    final numberFormatLabel = _shortLabel(
      _numberFormat == 'international'
          ? (l10n?.numberFormatInternational ?? 'International')
          : (l10n?.numberFormatIndian ?? 'Indian'),
    );

    return BlocProvider.value(
      value: sl<SyncBloc>(),
      child: Scaffold(
        backgroundColor: palette.page,
        body: SafeArea(
          bottom: false,
          // Full width like the other tabs. On tablets the sections flow
          // left to right in two columns, wrapping onto new rows.
          child: LayoutBuilder(builder: (context, constraints) {
          const gutter = 16.0;
          const gap = 16.0;
          final content = constraints.maxWidth - gutter * 2;
          final columns = Adaptive.isTablet(context)
              ? Adaptive.columnsFor(content, minTileWidth: 340, max: 2)
              : 1;
          final sectionWidth = (content - gap * (columns - 1)) / columns;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TabHeader(title: l10n?.settings ?? 'Settings'),
              Expanded(
                child: BlocConsumer<SyncBloc, SyncState>(
                  listener: (context, state) async {
                    if (state is BackupReadyToRestore) {
                      final bloc = context.read<SyncBloc>();
                      final ok = await _confirmRestore(state.backup.summary);
                      bloc.add(
                        ok
                            ? ConfirmRestore(state.backup)
                            : CancelRestore(state.backup),
                      );
                      return;
                    }
                    if (state is SyncSuccess && state.restored) {
                      _reloadAfterRestore();
                    }
                    if (state is SyncSuccess &&
                        !state.message.contains('Connected')) {
                      AppToast.showSuccess(
                        context,
                        title: l10n?.success ?? 'Success',
                        description: state.message,
                      );
                    } else if (state is SyncError) {
                      AppToast.showError(
                        context,
                        title: l10n?.syncFailed ?? 'Sync failed',
                        description: state.message,
                      );
                    }
                  },
                  builder: (context, state) {
                    final syncBloc = context.read<SyncBloc>();
                    final isConnected =
                        syncBloc.isConnected ||
                        (state is SyncSuccess && state.userEmail != null);
                    final userEmail =
                        syncBloc.userEmail ??
                        (state is SyncSuccess ? state.userEmail : null);
                    final intervalLabel = _intervalLabel(
                      l10n,
                      _autoSyncInterval,
                    );

                    // The shop's own settings, then the app's.
                    final shop = <Widget>[
                        _SectionLabel(
                          l10n?.profile ?? 'Profile',
                          isFirst: true,
                        ),
                        _GroupCard(
                          children: [
                            if (hasProfile)
                              _ProfileRow(
                                name: _settings!.shopOwnerName!,
                                business:
                                    _settings!.businessName?.isNotEmpty == true
                                    ? _settings!.businessName!
                                    : (l10n?.noBusinessName ??
                                          'No business name added'),
                                onTap: _showProfileSheet,
                              )
                            else
                              _SettingsRow(
                                leading: _RowIcon(AppIcons.store),
                                title: l10n?.profile ?? 'Shop Details',
                                subtitle:
                                    l10n?.setProfileSubtitle ??
                                    'Set your name and business name',
                                showChevron: true,
                                onTap: _showProfileSheet,
                              ),
                            _SettingsRow(
                              leading: const _RowIcon(AppIcons.building),
                              title: l10n?.business ?? 'Business',
                              subtitle:
                                  l10n?.businessSubtitle ??
                                  'Shop profile, purchases and expenses',
                              showChevron: true,
                              onTap: () => openBusiness(context),
                            ),
                          ],
                        ),
                        // After the shop's own details: the shop first, then its plan.
                        if (_premium != null) ...[
                          const SizedBox(height: 12),
                          ValueListenableBuilder<PremiumState>(
                            valueListenable: _premium.state,
                            builder: (context, premium, _) =>
                                !premium.available && !premium.active
                                ? const SizedBox.shrink()
                                : _GroupCard(
                              children: [
                                KeyedSubtree(
                                  key: const Key('settings-premium'),
                                  child: _SettingsRow(
                                    leading: _RowIcon(
                                      AppIcons.premium,
                                      color: context.palette.accentInk,
                                    ),
                                    title:
                                        l10n?.premiumTitle ??
                                        'Salescheck Premium',
                                    subtitle: premium.active
                                        ? null
                                        : (l10n?.premiumRowSubtitle ??
                                              'AI chat with your own AI provider'),
                                    value: premium.active
                                        ? (l10n?.premiumActive ?? 'Active')
                                        : null,
                                    showChevron: true,
                                    onTap: () =>
                                        openPremium(context, service: _premium),
                                  ),
                                ),
                                KeyedSubtree(
                                  key: const Key('settings-ai-chat'),
                                  child: _aiChatRow(context, premium),
                                ),
                              ],
                            ),
                          ),
                        ],
                    ];
                    final preferences = <Widget>[
                        _SectionLabel(
                          l10n?.preferences ?? 'Preferences',
                          isFirst: columns > 1,
                        ),
                        _GroupCard(
                          children: [
                            _SettingsRow(
                              leading: _RowIcon(
                                _currentCurrency == 'INR'
                                    ? AppIcons.rupee
                                    : AppIcons.dollar,
                              ),
                              title: l10n?.currency ?? 'Currency',
                              value: selectedCurrency.code,
                              showChevron: true,
                              onTap: _showCurrencyPicker,
                            ),
                            _SettingsRow(
                              leading: _RowIcon(AppIcons.hash),
                              title: l10n?.numberFormat ?? 'Number Format',
                              value: numberFormatLabel,
                              showChevron: true,
                              onTap: _showNumberFormatPicker,
                            ),
                            _SettingsRow(
                              leading: _RowIcon(AppIcons.globe),
                              title: l10n?.language ?? 'Language',
                              value: _getLanguageName(
                                context.watch<LocaleCubit>().state.languageCode,
                              ),
                              showChevron: true,
                              onTap: _showLanguagePicker,
                            ),
                          ],
                        ),
                    ];
                    final backup = <Widget>[
                        _SectionLabel(
                          l10n?.backupAndRestoration ?? 'Backup & Restoration',
                          isFirst: columns > 1,
                        ),
                        _GroupCard(
                          children: [
                            Builder(
                              builder: (rowContext) => _SettingsRow(
                                leading: const _RowIcon(AppIcons.doc),
                                title:
                                    l10n?.backupFileTitle ?? 'Save backup file',
                                subtitle:
                                    l10n?.backupFileSubtitle ??
                                    'All your data in one file. Keep it private.',
                                onTap: _fileBusy != null || state is SyncInProgress
                                    ? null
                                    : () => _saveBackupFile(rowContext),
                              ),
                            ),
                            _SettingsRow(
                              leading: const _RowIcon(AppIcons.history),
                              title:
                                  l10n?.restoreFileTitle ?? 'Restore from file',
                              subtitle:
                                  l10n?.restoreFileSubtitle ??
                                  'Open a Salescheck backup file',
                              showChevron: true,
                              onTap: _fileBusy != null || state is SyncInProgress
                                  ? null
                                  : _restoreFromFile,
                            ),
                            _SettingsRow(
                              leading: _RowIcon(
                                AppIcons.drive,
                                color: isConnected
                                    ? palette.accentInk
                                    : palette.textSecondary,
                              ),
                              title: l10n?.googleDrive ?? 'Google Drive',
                              subtitle: isConnected
                                  ? (l10n?.connectedAs(userEmail ?? '') ??
                                        'Connected as $userEmail')
                                  : (l10n?.connectToBackup ??
                                        'Connect to backup your data'),
                              showChevron: !isConnected,
                              onTap: isConnected
                                  ? null
                                  : () => context.read<SyncBloc>().add(
                                      ConnectDrive(),
                                    ),
                            ),
                            if (isConnected) ...[
                              _SettingsRow(
                                leading: _RowIcon(AppIcons.sync),
                                title: l10n?.autoSync ?? 'Auto-Sync',
                                subtitle:
                                    l10n?.currentInterval(intervalLabel) ??
                                    'Current interval: $intervalLabel',
                                showChevron: true,
                                onTap: _showAutoSyncPicker,
                              ),
                              _SettingsRow(
                                leading: const _RowIcon(AppIcons.upload),
                                title: l10n?.backupNow ?? 'Backup Now',
                                subtitle: lastSync != null
                                    ? (l10n?.lastSync(
                                            lastSync
                                                .toLocal()
                                                .toString()
                                                .split('.')
                                                .first,
                                          ) ??
                                          'Last sync: ${lastSync.toLocal().toString().split('.').first}')
                                    : (l10n?.uploadCurrentData ??
                                          'Upload current data to Google Drive'),
                                onTap: () => context.read<SyncBloc>().add(
                                  TriggerBackup(),
                                ),
                              ),
                              _SettingsRow(
                                leading: const _RowIcon(AppIcons.download),
                                title: l10n?.restoreData ?? 'Restore Data',
                                subtitle:
                                    l10n?.chooseBackupToRestore ??
                                    'Choose a backup to restore',
                                showChevron: true,
                                onTap: () {
                                  context.read<SyncBloc>().add(ListBackups());
                                  _showBackupsSheet(context);
                                },
                              ),
                              _SettingsRow(
                                leading: _RowIcon(
                                  AppIcons.logout,
                                  color: palette.danger,
                                ),
                                title:
                                    l10n?.disconnectAccount ??
                                    'Disconnect Google Account',
                                titleColor: palette.danger,
                                onTap: () {
                                  context.read<SyncBloc>().add(
                                    DisconnectDrive(),
                                  );
                                },
                              ),
                            ],
                          ],
                        ),
                        if (_fileBusy != null || state is SyncInProgress)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            child: Column(
                              children: [
                                SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                    color: palette.accentInk,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  _fileBusy ??
                                      (state as SyncInProgress).message,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: palette.textTertiary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                    ];
                    // The version sits at the bottom of the screen, clear of
                    // the home indicator and the phone tab bar, or after the
                    // sections when they run longer than the screen.
                    final versionBottom =
                        MediaQuery.paddingOf(context).bottom +
                        (Adaptive.isTablet(context) ? 16 : 84);
                    return CustomScrollView(
                      slivers: [
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(
                            gutter,
                            4,
                            gutter,
                            0,
                          ),
                          sliver: SliverList.list(
                      children: [
                        if (columns > 1)
                          Wrap(
                            spacing: gap,
                            runSpacing: 20,
                            children: [
                              for (final section in [shop, preferences, backup])
                                SizedBox(
                                  width: sectionWidth,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: section,
                                  ),
                                ),
                            ],
                          )
                        else ...[
                          ...shop,
                          ...preferences,
                          ...backup,
                        ],
                      ],
                          ),
                        ),
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            child: Padding(
                              padding: EdgeInsets.fromLTRB(
                                gutter,
                                32,
                                gutter,
                                versionBottom,
                              ),
                              child: Text(
                                'Version ${packageInfo.version}',
                                key: const Key('settings-version'),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: palette.textTertiary,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          );
          }),
        ),
      ),
    );
  }

  void _showBackupsSheet(BuildContext context) {
    final palette = context.palette;
    final maxListHeight = MediaQuery.of(context).size.height * 0.4;

    showModalBottomSheet(
      useRootNavigator: true,
      context: context,
      backgroundColor: palette.card,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) {
        return BlocProvider.value(
          value: sl<SyncBloc>(),
          child: _SheetBody(
            title:
                AppLocalizations.of(context)?.chooseBackup ?? 'Choose Backup',
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxListHeight),
                child: BlocBuilder<SyncBloc, SyncState>(
                  builder: (context, state) {
                    if (state is BackupsListLoaded) {
                      if (state.backups.isEmpty) {
                        return _SheetMessage('No backups found.');
                      }
                      return Container(
                        decoration: BoxDecoration(
                          color: palette.fieldOnCard,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: ListView.separated(
                          shrinkWrap: true,
                          padding: EdgeInsets.zero,
                          itemCount: state.backups.length,
                          separatorBuilder: (context, index) =>
                              Container(height: 1, color: palette.separator),
                          itemBuilder: (context, index) {
                            final file = state.backups[index];
                            return _OptionRow(
                              icon: AppIcons.upload,
                              title: file.name ?? 'Unknown Backup',
                              subtitle: _backupDate(context, file.createdTime),
                              trailingIcon: AppIcons.download,
                              onTap: () {
                                context.read<SyncBloc>().add(
                                  RestoreFromBackup(file.id!),
                                );
                                Navigator.pop(context);
                              },
                            );
                          },
                        ),
                      );
                    } else if (state is SyncInProgress) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 32),
                          child: SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: palette.accentInk,
                            ),
                          ),
                        ),
                      );
                    }
                    return _SheetMessage('Loading backups...');
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Helper widgets
// ---------------------------------------------------------------------------

class _SectionLabel extends StatelessWidget {
  final String text;
  final bool isFirst;
  const _SectionLabel(this.text, {this.isFirst = false});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(4, isFirst ? 4 : 18, 4, 6),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 13, color: context.palette.textTertiary),
      ),
    );
  }
}

/// One card per section; rows separated by inset separators.
class _GroupCard extends StatelessWidget {
  final List<Widget> children;
  const _GroupCard({required this.children});

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (int i = 0; i < children.length; i++) {
      if (i > 0) {
        rows.add(Container(height: 1, color: context.palette.separator));
      }
      rows.add(children[i]);
    }
    return Container(
      decoration: BoxDecoration(
        color: context.palette.card,
        borderRadius: BorderRadius.circular(16),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: rows),
    );
  }
}

class _RowIcon extends StatelessWidget {
  final AppIconData icon;
  final Color? color;
  const _RowIcon(this.icon, {this.color});

  @override
  Widget build(BuildContext context) {
    return _LeadingTile(
      child: AppIcon(
        icon,
        size: 18,
        color: color ?? context.palette.textSecondary,
      ),
    );
  }
}

class _LeadingTile extends StatelessWidget {
  final Widget child;
  const _LeadingTile({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: context.palette.fieldOnCard,
        borderRadius: BorderRadius.circular(10),
      ),
      alignment: Alignment.center,
      child: child,
    );
  }
}

class _SettingsRow extends StatelessWidget {
  final Widget leading;
  final String title;
  final String? subtitle;
  final String? value;
  final bool showChevron;
  final Color? titleColor;
  final VoidCallback? onTap;

  const _SettingsRow({
    required this.leading,
    required this.title,
    this.subtitle,
    this.value,
    this.showChevron = false,
    this.titleColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              leading,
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
                        fontWeight: FontWeight.w500,
                        color: titleColor ?? palette.textPrimary,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: palette.textTertiary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (value != null) ...[
                const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 140),
                  child: Text(
                    value!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14, color: palette.textTertiary),
                  ),
                ),
              ],
              if (showChevron) ...[
                const SizedBox(width: 2),
                AppIcon(
                  AppIcons.chevronRight,
                  size: 20,
                  color: palette.textTertiary,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileRow extends StatelessWidget {
  final String name;
  final String business;
  final VoidCallback onTap;

  const _ProfileRow({
    required this.name,
    required this.business,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final trimmed = name.trim();
    final initial = trimmed.isEmpty
        ? '?'
        : trimmed.characters.first.toUpperCase();
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: palette.tint(palette.card),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                initial,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: palette.accentInk,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    name,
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
                    business,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: palette.textTertiary),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            _LeadingTile(
              child: AppIcon(
                AppIcons.edit,
                size: 16,
                color: palette.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bottom sheet content: grabber, title, optional hint, then children.
class _SheetBody extends StatelessWidget {
  final String title;
  final String? hint;
  final List<Widget> children;

  const _SheetBody({required this.title, this.hint, required this.children});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
        child: TabletReadable(child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 5,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: palette.fieldOnPage,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.3,
                color: palette.textPrimary,
              ),
            ),
            if (hint != null) ...[
              const SizedBox(height: 4),
              Text(
                hint!,
                style: TextStyle(fontSize: 13, color: palette.textTertiary),
              ),
            ],
            const SizedBox(height: 16),
            ...children,
          ],
        )),
      ),
    );
  }
}

/// Grouped options inside a sheet (field shade on the card-coloured sheet).
class _OptionGroup extends StatelessWidget {
  final List<Widget> children;
  const _OptionGroup({required this.children});

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (int i = 0; i < children.length; i++) {
      if (i > 0) {
        rows.add(Container(height: 1, color: context.palette.separator));
      }
      rows.add(children[i]);
    }
    return Container(
      decoration: BoxDecoration(
        color: context.palette.fieldOnCard,
        borderRadius: BorderRadius.circular(14),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: rows),
    );
  }
}

class _OptionRow extends StatelessWidget {
  final AppIconData? icon;
  final String? leadingText;
  final String title;
  final String? subtitle;
  final bool selected;
  final AppIconData? trailingIcon;
  final VoidCallback onTap;

  const _OptionRow({
    super.key,
    this.icon,
    this.leadingText,
    required this.title,
    this.subtitle,
    this.selected = false,
    this.trailingIcon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final fg = selected ? palette.accentInk : palette.textPrimary;
    final iconColor = selected ? palette.accentInk : palette.textSecondary;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            children: [
              if (icon != null || leadingText != null) ...[
                // Same tile as the language list: card shade on the
                // field-shaded group, accent tint when selected.
                Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected
                        ? palette.accentInk.withValues(alpha: 0.16)
                        : palette.card,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: icon != null
                      ? AppIcon(icon!, size: 18, color: iconColor)
                      : Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              leadingText!,
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: iconColor,
                              ),
                            ),
                          ),
                        ),
                ),
                const SizedBox(width: 12),
              ],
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
                        fontWeight: FontWeight.w500,
                        color: fg,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: palette.textTertiary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (selected) ...[
                const SizedBox(width: 10),
                AppIcon(AppIcons.check, size: 20, color: palette.accentInk),
              ] else if (trailingIcon != null) ...[
                const SizedBox(width: 10),
                AppIcon(trailingIcon!, size: 20, color: palette.accentInk),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A label and a number, one line of a backup's contents.
class _SummaryRow extends StatelessWidget {
  final String label;
  final String value;
  const _SummaryRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 15, color: palette.textPrimary),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: palette.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _SheetField extends StatelessWidget {
  final TextEditingController controller;
  final AppIconData icon;
  final String hint;

  const _SheetField({
    required this.controller,
    required this.icon,
    required this.hint,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      height: 48,
      decoration: BoxDecoration(
        color: palette.fieldOnCard,
        borderRadius: BorderRadius.circular(12),
      ),
      alignment: Alignment.center,
      child: TextField(
        controller: controller,
        cursorColor: palette.accentInk,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w500,
          color: palette.textPrimary,
        ),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(fontSize: 14, color: palette.textTertiary),
          prefixIcon: AppIcon(icon, size: 20, color: palette.textTertiary),
          filled: false,
          isDense: true,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 14,
          ),
        ),
      ),
    );
  }
}

class _PrimaryButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _PrimaryButton({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: palette.accentDeep,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: palette.onAccent,
          ),
        ),
      ),
    );
  }
}

class _SheetMessage extends StatelessWidget {
  final String text;
  const _SheetMessage(this.text);

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 32),
        child: Text(
          text,
          style: TextStyle(fontSize: 14, color: context.palette.textTertiary),
        ),
      ),
    );
  }
}

/// When a Drive backup was made, in the app's language.
String _backupDate(BuildContext context, DateTime? at) {
  final l10n = AppLocalizations.of(context);
  if (at == null) return l10n?.unknownDate ?? 'Unknown date';
  final locale = Localizations.localeOf(context).toString();
  try {
    return DateFormat('d MMM yyyy, h:mm a', locale).format(at.toLocal());
  } catch (_) {
    return DateFormat('d MMM yyyy, h:mm a').format(at.toLocal());
  }
}
