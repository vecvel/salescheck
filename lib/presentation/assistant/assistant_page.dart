import '../common/split_pane.dart';
import '../common/page_header.dart';
import '../common/bottom_dock.dart';
import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:salescheck_ai/salescheck_ai.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/di/injection.dart';
import '../../core/layout/adaptive.dart';
import '../../core/network/preference_service.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/colors.dart';
import '../../core/utils/currency_utils.dart';
import '../../data/ai/ai_settings_store.dart';
import '../../data/ai/export/export_sink.dart';
import '../../data/ai/shop_tools.dart';
import '../../domain/repositories/purchase_repository.dart';
import '../../domain/repositories/expense_repository.dart';
import '../../data/ai/tool_router.dart';
import '../../data/ai/export/app_export_sink.dart';
import '../../domain/repositories/assistant_chat_repository.dart';
import '../../domain/repositories/customer_repository.dart';
import '../../domain/repositories/payment_repository.dart';
import '../../domain/repositories/product_repository.dart';
import '../../domain/repositories/sales_repository.dart';
import '../../domain/repositories/shop_profile_repository.dart';
import '../../l10n/gen_l10n/app_localizations.dart';
import 'ai_provider_form_sheet.dart';
import '../../domain/premium/premium.dart';
import '../premium/premium_page.dart';
import 'ai_error_notice.dart';
import 'ai_provider_sheet.dart';
import 'assistant_controller.dart';
import 'assistant_speech.dart';
import 'chats_page.dart';

/// The Assistant, opened from the Home header: a chat you can type or
/// speak into. Reads answer straight away; changes show a preview card
/// with Confirm and Cancel. Chats are saved on the phone while Keep chat
/// history is on, and reopened from the Chats list. The AI provider and
/// history are set with the sliders.
class AssistantPage extends StatefulWidget {
  /// Defaults to the app's store; tests pass their own.
  final AiSettingsStore? store;

  /// Defaults to the app's [PremiumService]. AI chat needs Premium; without
  /// a service (tests) it is always unlocked.
  final PremiumService? premium;

  final AiModelFactory? modelFactory;

  /// The shop actions the Assistant may use. Tests pass fakes.
  final List<AiTool> Function()? tools;
  final AssistantSpeech? speech;

  /// Overrides the chat model from [store]; for tests.
  final Future<AiChatModel?> Function()? model;

  /// Where chats are saved. Defaults to the app's; none means no history.
  final AssistantChatRepository? chats;

  /// Opens the share sheet for a file card. Defaults to [shareExportedFile];
  /// tests pass their own.
  final FileShare? shareFile;

  /// The folder file cards look for their files in. Defaults to the
  /// documents folder; tests pass their own.
  final Future<Directory> Function()? documents;

  const AssistantPage({
    super.key,
    this.store,
    this.premium,
    this.modelFactory,
    this.tools,
    this.speech,
    this.model,
    this.chats,
    this.shareFile,
    this.documents,
  });

  @override
  State<AssistantPage> createState() => _AssistantPageState();
}

class _AssistantPageState extends State<AssistantPage> {
  late final AiSettingsStore _store = widget.store ?? sl<AiSettingsStore>();
  late final PremiumService? _premium =
      widget.premium ??
      (sl.isRegistered<PremiumService>() ? sl<PremiumService>() : null);
  late final AssistantSpeech _speech = widget.speech ?? PhoneSpeech();
  late final AssistantChatRepository? _chats =
      widget.chats ??
      (sl.isRegistered<AssistantChatRepository>()
          ? sl<AssistantChatRepository>()
          : null);
  late final AssistantController _chat;
  final _input = TextEditingController();
  final _scroll = ScrollController();
  StreamSubscription<int>? _savedCount;
  int _saved = 0;
  String? _shopName;
  bool _listening = false;

  @override
  void initState() {
    super.initState();
    _chat = AssistantController(
      model: widget.model ?? _store.activeModel,
      tools: widget.tools ?? _shopTools,
      systemPrompt: () => assistantSystemPrompt(
        now: DateTime.now(),
        currencySymbol: CurrencyUtils.currencySymbol,
        shopName: _shopName,
      ),
      chats: _chats,
      keepHistory: () => _store.settings.value.keepHistory,
      // Only the tools a message needs go to the model: faster and cheaper.
      router: const ToolRouter(),
      allowed: () => _premium?.state.value.active ?? true,
    )..addListener(_onChat);
    _store.settings.addListener(_chat.providerChanged);
    _store.settings.addListener(_onSettings);
    // After buying Premium the locked message gives way to the chat.
    _premium?.state.addListener(_onPremium);
    _savedCount = _chats?.watchChats().map((list) => list.length).listen((n) {
      if (mounted && n != _saved) setState(() => _saved = n);
    }, onError: (_) {});
    _input.addListener(_onInput);
    if (sl.isRegistered<ShopProfileRepository>()) {
      sl<ShopProfileRepository>()
          .get()
          .then((p) => _shopName = p.businessName)
          .catchError((_) => null);
    }
  }

  @override
  void dispose() {
    _store.settings.removeListener(_chat.providerChanged);
    _store.settings.removeListener(_onSettings);
    _premium?.state.removeListener(_onPremium);
    _savedCount?.cancel();
    _chat
      ..removeListener(_onChat)
      ..dispose();
    if (_listening) _speech.stop();
    _input.removeListener(_onInput);
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onInput() => setState(() {});

  /// Keep chat history was switched: the Chats button follows it.
  void _onSettings() {
    if (mounted) setState(() {});
  }

  /// The Chats list is there while history is on, or while saved chats
  /// remain after it was switched off.
  bool get _showChats =>
      _chats != null && (_store.settings.value.keepHistory || _saved > 0);

  Future<void> _openChats() async {
    final repo = _chats;
    if (repo == null || _chat.busy) return;
    if (_listening) await _toggleListening();
    if (!mounted) return;
    final id = await ChatsPage.show(
      context,
      chats: repo,
      currentId: _chat.chatId,
    );
    if (!mounted) return;
    if (id != null && id != _chat.chatId) {
      await _openChat(id);
      return;
    }
    // The open chat may have been deleted from the list: start afresh.
    final current = _chat.chatId;
    if (current != null && await repo.getChat(current) == null && mounted) {
      _chat.newChat();
    }
  }

  /// Continues saved chat [id] (from the Chats list).
  Future<void> _openChat(int id) async {
    if (_chat.busy || id == _chat.chatId) return;
    if (_listening) await _toggleListening();
    _input.clear();
    await _chat.open(id);
    _jumpToEnd();
  }

  /// Chats deleted from the list beside the chat: leave the open one.
  void _chatsDeleted(List<int> ids) {
    if (ids.contains(_chat.chatId)) _chat.newChat();
  }

  void _newChat() {
    if (_chat.busy) return;
    if (_listening) _toggleListening();
    _input.clear();
    _chat.newChat();
  }

  void _jumpToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  /// The real shop actions, with preview cards in the app's language.
  List<AiTool> _shopTools() {
    if (!sl.isRegistered<SalesRepository>() ||
        !sl.isRegistered<CustomerRepository>() ||
        !sl.isRegistered<ProductRepository>() ||
        !sl.isRegistered<PaymentRepository>()) {
      return const [];
    }
    final l10n = mounted ? AppLocalizations.of(context) : null;
    return buildShopTools(
      sales: sl<SalesRepository>(),
      customers: sl<CustomerRepository>(),
      products: sl<ProductRepository>(),
      payments: sl<PaymentRepository>(),
      stockSettings: () => sl<PreferenceService>().getStockSettings(),
      formatMoney: CurrencyUtils.formatFull,
      labels: l10n == null
          ? const ShopToolLabels()
          : _labels(l10n, Localizations.localeOf(context).toString()),
      purchases: _optional<PurchaseRepository>(),
      expenses: _optional<ExpenseRepository>(),
      shopProfile: _optional<ShopProfileRepository>(),
      // Exported PDFs and sheets show as a card in this chat.
      exports: AppExportSink(onSaved: _chat.addFile),
    );
  }

  static T? _optional<T extends Object>() =>
      sl.isRegistered<T>() ? sl<T>() : null;

  /// A date as the app shows it, e.g. "14 Mar 2026", in [locale] (English
  /// if the locale has no date symbols).
  static String _date(DateTime d, String locale) {
    try {
      return DateFormat('d MMM yyyy', locale).format(d);
    } catch (_) {
      return DateFormat('d MMM yyyy', 'en').format(d);
    }
  }

  static ShopToolLabels _labels(AppLocalizations l, String locale) =>
      ShopToolLabels(
        addSale: l.newSale,
        addCustomer: l.addCustomer,
        recordPayment: l.receivePayment,
        customer: l.customer,
        newCustomer: l.newCustomer,
        businessName: l.businessName,
        phone: l.phoneNumber,
        items: l.items,
        discount: l.discount,
        total: l.total,
        payment: l.aiPayment,
        amount: l.aiAmount,
        paidNow: l.paidNow,
        due: l.aiDue,
        dueNow: l.aiDueNow,
        dueAfter: l.aiDueAfter,
        method: l.method,
        note: l.notes,
        cash: l.cash,
        online: l.online,
        paid: l.paid,
        payLater: l.payLater,
        walkIn: l.aiWalkIn,
        stockLeft: (product, left) => l.aiStockLeft(product, left),
        belowZero: (product) => l.aiBelowZero(product),
        moreItems: (first, more) => l.moreItems(first, more),
        product: ProductToolLabels(
          addProduct: l.addProduct,
          editProduct: l.editProduct,
          adjustStock: l.aiProdAdjustStock,
          archiveProduct: l.aiProdArchiveProduct,
          deleteProduct: l.deleteProduct,
          changePrices: l.aiProdChangePrices,
          product: l.product,
          name: l.aiProdName,
          type: l.productType,
          sellingPrice: l.sellingPrice,
          costPrice: l.costPrice,
          unit: l.unit,
          gstRate: l.gstRate,
          hsnCode: l.aiProdHsnCode,
          barcode: l.barcode,
          lowStockAlert: l.lowStockAlertAt,
          stock: l.aiProdStock,
          change: l.aiProdChange,
          reason: l.aiProdReason,
          price: l.aiProdPrice,
          roundTo: l.aiProdRoundTo,
          products: l.products,
          whatHappens: l.aiProdWhatHappens,
          typeStock: l.typeStock,
          typeNonStock: l.typeNonStock,
          typeService: l.typeService,
          none: l.aiProdNone,
          willArchive: l.aiProdWillArchive,
          willDelete: l.aiProdWillDelete,
          willDeleteOrArchive: l.aiProdWillDeleteOrArchive,
          fromTo: (from, to) => l.aiProdFromTo(from, to),
          percent: (rate) => l.aiProdPercent(rate),
          qtyWithUnit: (qty, unit) => l.aiProdQtyWithUnit(qty, unit),
          stockBelowZero: (product) => l.aiBelowZero(product),
          sellingBelowCost: (product) => l.aiProdSellingBelowCost(product),
          moreProducts: (count) => l.aiProdMoreProducts(count),
        ),
        report: ReportToolLabels(
          productsTitle: l.products,
          salesTitle: l.sales,
          customerDuesTitle: l.aiReportCustomerDuesTitle,
          purchasesTitle: l.purchases,
          expensesTitle: l.expenses,
          fileNameRange: (title, from, to) =>
              l.aiReportFileNameRange(title, from, to),
          fileNameOn: (title, date) => l.aiReportFileNameOn(title, date),
          period: l.aiReportPeriod,
          asOf: l.aiReportAsOf,
          generatedOn: l.aiReportGeneratedOn,
          dateRange: (from, to) => l.aiReportDateRange(from, to),
          pageOf: (page, pages) => l.aiReportPageOf(page, pages),
          noRows: l.aiReportNoRows,
          formatDate: (d) => _date(d, locale),
          totals: l.aiReportTotals,
          salesCount: l.sales,
          revenue: l.revenue,
          profit: l.profit,
          collected: l.aiReportCollected,
          stillDue: l.aiReportStillDue,
          productsCount: l.products,
          stockValue: l.aiReportStockValue,
          customersCount: l.customers,
          totalDue: l.totalOutstanding,
          purchasesCount: l.purchases,
          expensesCount: l.expenses,
          totalSpent: l.aiReportTotalSpent,
          date: l.recordDate,
          invoice: l.aiReportInvoice,
          customer: l.customer,
          phone: l.aiReportPhone,
          items: l.items,
          status: l.status,
          method: l.method,
          total: l.total,
          paid: l.aiReportPaid,
          due: l.aiDue,
          dueSales: l.aiReportDueSales,
          lastSale: l.aiReportLastSale,
          product: l.product,
          type: l.productType,
          unit: l.unit,
          costPrice: l.costPrice,
          sellingPrice: l.sellingPrice,
          stock: l.aiProdStock,
          gstRate: l.aiReportGstRate,
          hsnCode: l.aiReportHsnCode,
          barcode: l.barcode,
          supplier: l.aiRecSupplier,
          billNumber: l.aiReportBillNo,
          category: l.expenseCategory,
          note: l.paymentNote,
          amount: l.aiAmount,
          paidStatus: l.paid,
          payLater: l.payLater,
          cash: l.cash,
          online: l.online,
          credit: l.credit,
          walkIn: l.aiWalkIn,
          stockType: l.aiProdStock,
          nonStockType: l.typeNonStock,
          serviceType: l.typeService,
          rent: l.expenseRent,
          salary: l.expenseSalary,
          transport: l.expenseTransport,
          electricity: l.expenseElectricity,
          supplies: l.expenseSupplies,
          other: l.expenseOther,
          itemLine: (name, quantity) => l.aiReportItemLine(name, quantity),
        ),
        business: BusinessToolLabels(
          updateProfile: l.aiBizUpdateProfile,
          ownerName: l.ownerName,
          businessName: l.businessName,
          phone: l.phoneNumber,
          email: l.emailLabel,
          address: l.addressLabel,
          state: l.stateLabel,
          gstin: l.gstin,
          upiId: l.upiId,
          invoicePrefix: l.invoicePrefix,
          nextInvoiceNumber: l.nextInvoiceNumber,
          notSet: l.notSet,
          change: (from, to) => l.aiProdFromTo(from, to),
          stateFromGstin: (state) => l.aiBizStateFromGstin(state),
        ),
        records: RecordToolLabels(
          updateCustomer: l.editCustomer,
          addPurchase: l.newPurchase,
          addExpense: l.newExpense,
          customer: l.customer,
          name: l.aiProdName,
          phone: l.phoneNumber,
          businessName: l.businessName,
          customerType: l.aiRecCustomerType,
          individual: l.customerTypeIndividual,
          business: l.customerTypeBusiness,
          notSet: l.aiProdNone,
          total: l.total,
          payment: l.aiPayment,
          date: l.recordDate,
          supplier: l.aiRecSupplier,
          supplierPhone: l.purchaseSupplierPhone,
          billNumber: l.purchaseBillNumber,
          notes: l.notes,
          updateCostPrice: l.purchaseUpdateCost,
          yes: l.aiRecYes,
          no: l.aiRecNo,
          category: l.expenseCategory,
          amount: l.aiAmount,
          cash: l.cash,
          online: l.online,
          expenseRent: l.expenseRent,
          expenseSalary: l.expenseSalary,
          expenseTransport: l.expenseTransport,
          expenseElectricity: l.expenseElectricity,
          expenseSupplies: l.expenseSupplies,
          expenseOther: l.expenseOther,
          change: (from, to) => l.aiProdFromTo(from, to),
          itemLine: (qty, item) => l.aiRecItemLine(qty, item),
          eachCost: (unitCost, lineTotal) =>
              l.aiRecEachCost(unitCost, lineTotal),
          stockOf: (product) => l.aiRecStockOf(product),
          costPriceOf: (product) => l.aiRecCostPriceOf(product),
          formatDate: (d) => _date(d, locale),
          today: (date) => l.aiRecToday(date),
          notInCatalogue: (items) => l.aiRecNotInCatalogue(items),
        ),
      );

  void _onChat() {
    setState(() {});
    // Keep the newest message in view.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _onPremium() {
    _chat.providerChanged();
    if (mounted) setState(() {});
  }

  void _openProviders() => AiProviderSheet.show(
    context,
    store: _store,
    modelFactory: widget.modelFactory,
    chats: _chats,
  );

  Widget _errorBubble(
    BuildContext context,
    AppLocalizations? l10n,
    AiException error,
  ) {
    final notice = aiErrorNotice(l10n, error);
    VoidCallback? run(AiNoticeAction a) => switch (a) {
      AiNoticeAction.retry => _chat.busy ? null : _chat.retry,
      AiNoticeAction.providers => _openProviders,
    };
    return _NoticeBubble(
      key: const Key('assistant-error'),
      text: notice.text,
      danger: true,
      actionLabel: notice.primaryLabel,
      onAction: run(notice.primary),
      actionKey: Key('assistant-error-${notice.primary.name}'),
      secondaryLabel: notice.secondaryLabel,
      onSecondary: notice.secondary == null ? null : run(notice.secondary!),
      secondaryKey: notice.secondary == null
          ? null
          : Key('assistant-error-${notice.secondary!.name}'),
    );
  }

  Future<void> _send([String? spoken]) async {
    final text = (spoken ?? _input.text).trim();
    if (text.isEmpty || !_chat.canSend) return;
    _input.clear();
    await _chat.send(text);
  }

  Future<void> _toggleListening() async {
    if (_listening) {
      await _speech.stop();
      if (mounted) setState(() => _listening = false);
      return;
    }
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final problem = await _speech.prepare();
    if (!mounted) return;
    if (problem != null) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            problem == SpeechProblem.denied
                ? (l10n?.assistantMicDenied ??
                      'Allow the microphone in Settings to speak to the Assistant.')
                : (l10n?.assistantSpeechUnavailable ??
                      "Speaking isn't available on this phone."),
          ),
        ),
      );
      return;
    }
    final locale = await _speech.localeFor(language);
    if (!mounted) return;
    setState(() => _listening = true);
    _input.clear();
    await _speech.listen(
      localeId: locale,
      onText: (text, done) {
        if (!mounted) return;
        _input.value = TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        );
        if (done) {
          setState(() => _listening = false);
          // Say it, and it's sent: changes still wait for Confirm.
          unawaited(_send(text));
        }
      },
      onStopped: () {
        if (mounted && _listening) setState(() => _listening = false);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l10n = AppLocalizations.of(context);
    final entries = _chat.entries;
    // Wide screens keep the saved chats beside the chat.
    final split = SplitPane.isSplit(context) && _showChats;
    // Measured rather than the screen width: on tablets this page sits
    // beside the side rail.
    final chat = LayoutBuilder(
      builder: (context, constraints) {
        // The list scrolls edge to edge; on tablets its content sits in the
        // centred chat column.
        final side = Adaptive.isTablet(context)
            ? math.max(16.0, (constraints.maxWidth - _chatColumnWidth) / 2 + 16)
            : 16.0;
        return DockScope(child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeader(
              title: l10n?.assistant ?? 'Assistant',
              backKey: const Key('assistant-back'),
              // Beside the list, the back button is on the list's header.
              showBack: split ? false : null,
              inset: side,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_showChats && !split) ...[
                    HeaderTile(
                      key: const Key('assistant-chats'),
                      icon: AppIcons.history,
                      label: l10n?.assistantChats ?? 'Chats',
                      onTap: _chat.busy ? null : _openChats,
                    ),
                    const SizedBox(width: 8),
                  ],
                  HeaderTile(
                    key: const Key('assistant-new-chat'),
                    icon: AppIcons.compose,
                    label: l10n?.assistantNewChat ?? 'New chat',
                    onTap: _chat.busy || entries.isEmpty ? null : _newChat,
                  ),
                  const SizedBox(width: 8),
                  HeaderTile(
                    key: const Key('assistant-settings'),
                    icon: AppIcons.sliders,
                    label: l10n?.assistantSettingsTitle ?? 'Assistant settings',
                    onTap: _openProviders,
                  ),
                ],
              ),
            ),
            Expanded(
              child: entries.isEmpty && !_chat.busy
                  ? const _EmptyChat()
                  : DockScrollArea(child: ListView(
                      key: const Key('assistant-messages'),
                      controller: _scroll,
                      padding: EdgeInsets.fromLTRB(side, 8, side, 16),
                      children: [
                        for (final e in entries)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: _entry(e),
                          ),
                        if (_chat.busy) const _ThinkingBubble(),
                      ],
                    )),
            ),
            _InputBar(
              controller: _input,
              listening: _listening,
              enabled: _chat.canSend,
              waitingForDecision: _chat.awaitingDecision,
              onSend: () => _send(),
              onMic: _toggleListening,
            ),
          ],
        ));
      },
    );
    return Scaffold(
      backgroundColor: p.page,
      body: SafeArea(
        bottom: false,
        child: split
            ? SplitPane(
                listWidth: _chatsListWidth,
                carded: false,
                list: ChatsPage(
                  chats: _chats!,
                  currentId: _chat.chatId,
                  onOpen: _openChat,
                  onDeleted: _chatsDeleted,
                ),
                detail: chat,
              )
            : chat,
      ),
    );
  }

  Widget _entry(ChatEntry e) {
    final l10n = AppLocalizations.of(context);
    return switch (e) {
      UserEntry(:final text) => _Bubble(text: text, mine: true),
      AssistantEntry(:final text) => _Bubble(text: text, mine: false),
      ProposalEntry() => _ProposalCard(
        entry: e,
        enabled: !_chat.busy,
        onConfirm: () => _chat.confirm(e),
        onCancel: () => _chat.cancel(e),
      ),
      FileEntry() => AssistantFileCard(
        entry: e,
        share: widget.shareFile ?? shareExportedFile,
        root: widget.documents,
      ),
      ErrorEntry(:final error) => _errorBubble(context, l10n, error),
      LockedEntry() => _NoticeBubble(
        key: const Key('assistant-locked'),
        text:
            l10n?.assistantPremiumRequired ??
            'AI chat is part of Salescheck Premium.',
        danger: false,
        actionLabel: l10n?.assistantUpgradePremium ?? 'Upgrade to Premium',
        onAction: () => openPremium(context, service: _premium),
      ),
      NotSetUpEntry() => _NoticeBubble(
        key: const Key('assistant-not-set-up'),
        text: l10n?.assistantNotSetUp ?? 'Choose an AI provider to start.',
        danger: false,
        actionLabel: l10n?.assistantChooseProvider ?? 'Choose AI provider',
        onAction: _openProviders,
      ),
    };
  }
}

/// Width of the saved chats list beside the chat on wide screens.
const double _chatsListWidth = 340;

/// Width of the centred chat column on tablets, gutters included.
const double _chatColumnWidth = 760;

/// The width chat bubbles size against: the screen on phones, the chat
/// column on tablets.
double _chatWidth(BuildContext context) {
  final width = MediaQuery.sizeOf(context).width;
  return Adaptive.isTablet(context) ? math.min(width, _chatColumnWidth) : width;
}

/// Caps [child] to the chat column on tablets.
Widget _readable(BuildContext context, Widget child) =>
    Adaptive.isTablet(context)
    ? ReadableWidth(maxWidth: _chatColumnWidth, child: child)
    : child;

/// The Assistant's side of the chat: white on the light page, and the
/// stronger field shade in dark mode, where the card colour is too close to
/// the page to read as a bubble.
Color _replySurface(BuildContext context) {
  final p = context.palette;
  return Theme.of(context).brightness == Brightness.dark
      ? p.fieldOnCard
      : p.card;
}

/// A secondary button on [_replySurface], one step lighter than it.
Color _replyControl(BuildContext context) {
  final p = context.palette;
  return Theme.of(context).brightness == Brightness.dark
      ? Color.lerp(p.fieldOnCard, p.textPrimary, 0.08)!
      : p.fieldOnCard;
}

class _EmptyChat extends StatelessWidget {
  const _EmptyChat();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Center(
      child: Container(
        key: const Key('assistant-empty'),
        width: 120,
        height: 120,
        decoration: BoxDecoration(color: p.fieldOnPage, shape: BoxShape.circle),
        alignment: Alignment.center,
        child: AppIcon(AppIcons.aiChat, size: 52, color: p.textSecondary),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  final String text;
  final bool mine;
  const _Bubble({required this.text, required this.mine});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: _chatWidth(context) * 0.8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: mine ? p.accentDeep : _replySurface(context),
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(18),
              topRight: const Radius.circular(18),
              bottomLeft: Radius.circular(mine ? 18 : 6),
              bottomRight: Radius.circular(mine ? 6 : 18),
            ),
          ),
          child: SelectableText(
            text,
            style: TextStyle(
              fontSize: 15,
              height: 1.35,
              color: mine ? p.onAccent : p.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

class _ThinkingBubble extends StatefulWidget {
  const _ThinkingBubble();

  @override
  State<_ThinkingBubble> createState() => _ThinkingBubbleState();
}

class _ThinkingBubbleState extends State<_ThinkingBubble>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat();

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      label: AppLocalizations.of(context)?.assistantThinking ?? 'Thinking',
      child: Align(
        key: const Key('assistant-thinking'),
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: _replySurface(context),
            borderRadius: BorderRadius.circular(18),
          ),
          child: AnimatedBuilder(
            animation: _anim,
            builder: (context, _) => Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < 3; i++) ...[
                  if (i > 0) const SizedBox(width: 5),
                  Opacity(
                    // Each dot brightens in turn.
                    opacity: (_anim.value * 3).floor() % 3 == i ? 1 : 0.35,
                    child: Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: p.textTertiary,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// What a change will do, with Confirm and Cancel; after the decision it
/// shows the outcome instead of the buttons.
class _ProposalCard extends StatelessWidget {
  final ProposalEntry entry;
  final bool enabled;
  final VoidCallback onConfirm;
  final VoidCallback onCancel;

  const _ProposalCard({
    required this.entry,
    required this.enabled,
    required this.onConfirm,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l10n = AppLocalizations.of(context);
    final card = Container(
      key: const Key('assistant-proposal'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _replySurface(context),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, proposal) in entry.proposals.indexed) ...[
            if (i > 0) ...[
              const SizedBox(height: 12),
              Container(height: 1, color: p.separator),
              const SizedBox(height: 12),
            ],
            Text(
              proposal.preview.title,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: p.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            for (final (label, value) in proposal.preview.rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        style: TextStyle(
                          fontSize: 13.5,
                          color: p.textSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Flexible(
                      child: Text(
                        value,
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: p.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (proposal.preview.warning != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppIcon(AppIcons.alertTriangle, size: 16, color: p.warning),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        proposal.preview.warning!,
                        style: TextStyle(fontSize: 13, color: p.warning),
                      ),
                    ),
                  ],
                ),
              ),
          ],
          const SizedBox(height: 14),
          switch (entry.status) {
            ProposalStatus.pending => Row(
              children: [
                Expanded(
                  child: _CardButton(
                    key: const Key('assistant-cancel'),
                    label: l10n?.cancel ?? 'Cancel',
                    primary: false,
                    onTap: enabled ? onCancel : null,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _CardButton(
                    key: const Key('assistant-confirm'),
                    label: l10n?.assistantConfirm ?? 'Confirm',
                    primary: true,
                    onTap: enabled ? onConfirm : null,
                  ),
                ),
              ],
            ),
            ProposalStatus.confirmed => _Outcome(
              icon: AppIcons.check,
              text: l10n?.assistantConfirmed ?? 'Confirmed',
              color: p.success,
            ),
            ProposalStatus.cancelled => _Outcome(
              icon: AppIcons.close,
              text: l10n?.assistantCancelled ?? 'Cancelled',
              color: p.textTertiary,
            ),
            ProposalStatus.expired => _Outcome(
              icon: AppIcons.expired,
              text: l10n?.assistantExpired ?? 'Expired: nothing was changed',
              color: p.textTertiary,
            ),
          },
        ],
      ),
    );
    if (!Adaptive.isTablet(context)) return card;
    // Tablets: a reply-sized card, so Confirm and Cancel stay phone-sized.
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: card,
      ),
    );
  }
}

/// Shares [file]; [origin] is where the share sheet points from on iPad.
typedef FileShare = Future<void> Function(ExportedFile file, Rect? origin);

/// The system share sheet for a file the Assistant saved.
Future<void> shareExportedFile(ExportedFile file, Rect? origin) async {
  await Share.shareXFiles([
    XFile(file.path, mimeType: file.mimeType, name: file.name),
  ], sharePositionOrigin: origin);
}

/// The file card's words in the app's language (English when there are no
/// translations, as in some tests).
class _FileText {
  final AppLocalizations? _l;

  _FileText(BuildContext context) : _l = AppLocalizations.of(context);

  String get pdf => _l?.aiFilePdf ?? 'PDF';
  String get sheet => _l?.aiFileSheet ?? 'Sheet';
  String get share => _l?.share ?? 'Share';
  String get gone => _l?.aiFileGone ?? 'No longer on this phone';
  String get shareFailed => _l?.aiFileShareFailed ?? "Couldn't share the file.";
}

/// A sheet (table) outline, for CSV and spreadsheet files.
const _sheetIcon = AppIconData(
  '<rect x="4" y="4" width="16" height="16" rx="2"/>'
  '<path d="M4 9.5h16M4 15h16M10 9.5V20"/>',
);

/// A file the Assistant made, with its name and Share. When the file is
/// gone from the phone (deleted, or a chat restored on another phone) the
/// card says so and Share is off.
class AssistantFileCard extends StatefulWidget {
  final FileEntry entry;
  final FileShare share;

  /// Whether the file is still there; defaults to the file system.
  final bool Function(String path)? exists;

  /// The folder [FileEntry.path] is under. Defaults to the documents
  /// folder, which iOS may move on app updates and restores.
  final Future<Directory> Function()? root;

  const AssistantFileCard({
    super.key,
    required this.entry,
    required this.share,
    this.exists,
    this.root,
  });

  @override
  State<AssistantFileCard> createState() => _AssistantFileCardState();
}

class _AssistantFileCardState extends State<AssistantFileCard> {
  /// Null while the first check runs.
  bool? _present;
  bool _sharing = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  /// The file where it is now, or null when it is gone.
  Future<ExportedFile?> _find() async {
    try {
      final root = await (widget.root ?? getApplicationDocumentsDirectory)();
      final file = widget.entry.fileIn(root.path);
      final there = (widget.exists ?? (path) => File(path).existsSync())(
        file.path,
      );
      return there ? file : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _refresh() async {
    final path = widget.entry.path;
    final there = await _find() != null;
    if (mounted && widget.entry.path == path) {
      setState(() => _present = there);
    }
  }

  @override
  void didUpdateWidget(covariant AssistantFileCard old) {
    super.didUpdateWidget(old);
    if (old.entry.path != widget.entry.path) _refresh();
  }

  Future<void> _share() async {
    if (_sharing) return;
    final box = context.findRenderObject();
    final origin = box is RenderBox && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final failed = _FileText(context).shareFailed;
    setState(() => _sharing = true);
    try {
      // It may have been deleted since the card was drawn.
      final file = await _find();
      if (file == null) {
        if (mounted) setState(() => _present = false);
        return;
      }
      await widget.share(file, origin);
    } catch (_) {
      messenger?.showSnackBar(SnackBar(content: Text(failed)));
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final entry = widget.entry;
    final text = _FileText(context);
    final kind = entry.isPdf ? text.pdf : text.sheet;
    // Drawn as there until the first check says otherwise.
    final present = _present ?? true;
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: _chatWidth(context) * 0.85),
        child: Container(
          key: const Key('assistant-file'),
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
          decoration: BoxDecoration(
            color: _replySurface(context),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: _replyControl(context),
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: AppIcon(
                  entry.isPdf ? AppIcons.doc : _sheetIcon,
                  key: Key(
                    entry.isPdf ? 'assistant-file-pdf' : 'assistant-file-sheet',
                  ),
                  size: 22,
                  color: present ? p.accentInk : p.textTertiary,
                  semanticLabel: kind,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      entry.name,
                      key: const Key('assistant-file-name'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        color: present ? p.textPrimary : p.textTertiary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      present ? kind : text.gone,
                      key: const Key('assistant-file-status'),
                      style: TextStyle(fontSize: 13, color: p.textSecondary),
                    ),
                  ],
                ),
              ),
              if (_present == true) ...[
                const SizedBox(width: 10),
                Semantics(
                  button: true,
                  enabled: !_sharing,
                  child: GestureDetector(
                    key: const Key('assistant-file-share'),
                    behavior: HitTestBehavior.opaque,
                    onTap: _sharing ? null : _share,
                    child: Opacity(
                      opacity: _sharing ? 0.5 : 1,
                      child: Container(
                        height: 36,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: p.accentDeep,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AppIcon(
                              AppIcons.share,
                              size: 16,
                              color: p.onAccent,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              text.share,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: p.onAccent,
                              ),
                            ),
                          ],
                        ),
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

class _Outcome extends StatelessWidget {
  final AppIconData icon;
  final String text;
  final Color color;
  const _Outcome({required this.icon, required this.text, required this.color});

  @override
  Widget build(BuildContext context) => Row(
    key: const Key('assistant-proposal-outcome'),
    children: [
      AppIcon(icon, size: 16, color: color),
      const SizedBox(width: 6),
      Flexible(
        child: Text(
          text,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ),
    ],
  );
}

class _CardButton extends StatelessWidget {
  final String label;
  final bool primary;
  final VoidCallback? onTap;

  const _CardButton({
    super.key,
    required this.label,
    required this.primary,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      enabled: onTap != null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Opacity(
          opacity: onTap != null ? 1 : 0.5,
          child: Container(
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: primary ? p.accentDeep : _replyControl(context),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: primary ? p.onAccent : p.textPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A short message from the app (not the model) with one action.
class _NoticeBubble extends StatelessWidget {
  final String text;
  final bool danger;
  final String actionLabel;
  final VoidCallback? onAction;
  final Key? actionKey;

  /// An optional second, quieter button next to the first.
  final String? secondaryLabel;
  final VoidCallback? onSecondary;
  final Key? secondaryKey;

  const _NoticeBubble({
    super.key,
    required this.text,
    required this.danger,
    required this.actionLabel,
    required this.onAction,
    this.actionKey,
    this.secondaryLabel,
    this.onSecondary,
    this.secondaryKey,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
        decoration: BoxDecoration(
          color: danger
              ? p.statusFill(p.danger, _replySurface(context))
              : _replySurface(context),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              text,
              style: TextStyle(
                fontSize: 14.5,
                color: danger ? p.danger : p.textPrimary,
              ),
            ),
            Wrap(
              spacing: 20,
              children: [
                _action(p, actionLabel, onAction, actionKey, primary: true),
                if (secondaryLabel != null)
                  _action(
                    p,
                    secondaryLabel!,
                    onSecondary,
                    secondaryKey,
                    primary: false,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _action(
    AppPalette p,
    String label,
    VoidCallback? onTap,
    Key? key, {
    required bool primary,
  }) => GestureDetector(
    key: key,
    behavior: HitTestBehavior.opaque,
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 14,
          fontWeight: primary ? FontWeight.w600 : FontWeight.w500,
          color: onTap == null
              ? p.textTertiary
              : primary
              ? p.accentInk
              : p.textSecondary,
        ),
      ),
    ),
  );
}

class _InputBar extends StatelessWidget {
  final TextEditingController controller;
  final bool listening;
  final bool enabled;
  final bool waitingForDecision;
  final VoidCallback onSend;
  final VoidCallback onMic;

  const _InputBar({
    required this.controller,
    required this.listening,
    required this.enabled,
    required this.waitingForDecision,
    required this.onSend,
    required this.onMic,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l10n = AppLocalizations.of(context);
    final hasText = controller.text.trim().isNotEmpty;
    final showSend = hasText && !listening;
    final hint = listening
        ? (l10n?.assistantListening ?? 'Listening…')
        : waitingForDecision
        ? (l10n?.assistantDecideFirst ?? 'Confirm or cancel above first')
        : (l10n?.assistantInputHint ?? 'Ask about sales, dues or stock');
    return BottomDock(
      child: _readable(context, Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              decoration: BoxDecoration(
                color: p.fieldOnPage,
                borderRadius: BorderRadius.circular(24),
              ),
              alignment: Alignment.centerLeft,
              child: TextField(
                key: const Key('assistant-input'),
                controller: controller,
                enabled: enabled && !listening,
                minLines: 1,
                maxLines: 5,
                // Keeps a message to a sensible size for any provider.
                maxLength: assistantMaxInput,
                maxLengthEnforcement: MaxLengthEnforcement.enforced,
                buildCounter:
                    (
                      _, {
                      required currentLength,
                      required isFocused,
                      maxLength,
                    }) => null,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => onSend(),
                cursorColor: p.accentInk,
                style: TextStyle(fontSize: 15, color: p.textPrimary),
                decoration: InputDecoration(
                  hintText: hint,
                  hintMaxLines: 1,
                  hintStyle: TextStyle(fontSize: 15, color: p.textTertiary),
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  disabledBorder: InputBorder.none,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 14,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          _RoundButton(
            key: Key(showSend ? 'assistant-send' : 'assistant-mic'),
            icon: showSend
                ? AppIcons.send
                : listening
                ? AppIcons.stop
                : AppIcons.mic,
            label: showSend
                ? (l10n?.assistantSend ?? 'Send')
                : listening
                ? (l10n?.assistantStopListening ?? 'Stop listening')
                : (l10n?.assistantSpeak ?? 'Speak'),
            filled: showSend || listening,
            onTap: enabled ? (showSend ? onSend : onMic) : null,
          ),
        ],
      )),
    );
  }
}

class _RoundButton extends StatelessWidget {
  final AppIconData icon;
  final String label;
  final bool filled;
  final VoidCallback? onTap;

  const _RoundButton({
    super.key,
    required this.icon,
    required this.label,
    required this.filled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Opacity(
          opacity: onTap != null ? 1 : 0.5,
          child: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: filled ? p.accentDeep : p.fieldOnPage,
              shape: BoxShape.circle,
            ),
            child: AppIcon(
              icon,
              size: 22,
              color: filled ? p.onAccent : p.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

