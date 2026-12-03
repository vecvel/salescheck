import 'package:flutter/material.dart';
import 'package:salescheck_ai/salescheck_ai.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_icons.dart';
import '../../core/theme/colors.dart';
import '../../data/ai/ai_settings_store.dart';
import '../../l10n/gen_l10n/app_localizations.dart';
import 'widgets/assistant_sheet_parts.dart';

/// Builds the chat model for a provider and key. Tests swap in a fake so
/// nothing reaches the network.
typedef AiModelFactory =
    AiChatModel Function(AiProviderConfig config, String apiKey);

AiChatModel _defaultFactory(AiProviderConfig config, String apiKey) =>
    buildChatModel(config, apiKey: apiKey);

/// The providers a user can add themselves, in the order shown.
const userProviderKinds = [
  AiProviderKind.gemini,
  AiProviderKind.claude,
  AiProviderKind.openai,
  AiProviderKind.grok,
  AiProviderKind.openrouter,
  AiProviderKind.custom,
];

/// The text for an [AiException] in the user's language.
String aiErrorText(AppLocalizations? l10n, AiException e) => switch (e.kind) {
  AiErrorKind.auth => l10n?.aiErrorAuth ?? 'The API key was rejected.',
  AiErrorKind.rateLimit =>
    l10n?.aiErrorRateLimit ??
        'Too many requests or no credit left on this key.',
  AiErrorKind.model =>
    l10n?.aiErrorModel ?? 'This model isn\'t available for this key.',
  AiErrorKind.network =>
    l10n?.aiErrorNetwork ??
        'Couldn\'t connect. Check the internet and the endpoint.',
  AiErrorKind.badResponse || AiErrorKind.provider =>
    l10n?.aiErrorOther(e.message) ??
        'The provider returned an error: ${e.message}',
};

/// Add or edit one of the user's own providers: pick the provider, paste
/// the key, pick a model, test it and save.
class AiProviderFormSheet extends StatefulWidget {
  final AiSettingsStore store;
  final AiProviderConfig? existing;

  /// Defaults to [buildChatModel].
  final AiModelFactory? modelFactory;

  const AiProviderFormSheet({
    super.key,
    required this.store,
    this.existing,
    this.modelFactory,
  });

  static Future<void> show(
    BuildContext context, {
    required AiSettingsStore store,
    AiProviderConfig? existing,
    AiModelFactory? modelFactory,
  }) => AssistantSheetFrame.show<void>(
    context,
    (_) => AiProviderFormSheet(
      store: store,
      existing: existing,
      modelFactory: modelFactory,
    ),
  );

  @override
  State<AiProviderFormSheet> createState() => _AiProviderFormSheetState();
}

class _AiProviderFormSheetState extends State<AiProviderFormSheet> {
  late AiProviderKind _kind;
  late final TextEditingController _name;
  late final TextEditingController _endpoint;
  final TextEditingController _key = TextEditingController();
  late final TextEditingController _model;

  bool _hasSavedKey = false;
  bool _busy = false;
  bool _submitted = false;
  String? _result;
  _ResultTone _tone = _ResultTone.neutral;

  bool get _editing => widget.existing != null;
  AiModelFactory get _factory => widget.modelFactory ?? _defaultFactory;
  AiProviderPreset get _preset => AiProviderPreset.of(_kind);
  bool get _custom => _kind == AiProviderKind.custom;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _kind = e?.kind ?? AiProviderKind.gemini;
    // Only Custom has a name of its own; presets use their label.
    _name = TextEditingController(
      text: e != null && e.kind == AiProviderKind.custom ? e.name : '',
    );
    _endpoint = TextEditingController(text: _custom ? e?.baseUrl ?? '' : '');
    _model = TextEditingController(text: e?.model ?? '');
    if (e != null) {
      widget.store.readKey(e.id).then((k) {
        if (mounted && k != null && k.isNotEmpty) {
          setState(() => _hasSavedKey = true);
        }
      });
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _endpoint.dispose();
    _key.dispose();
    _model.dispose();
    super.dispose();
  }

  void _pickKind(AiProviderKind kind) {
    if (kind == _kind) return;
    setState(() {
      _kind = kind;
      _model.clear();
      _clearResult();
    });
  }

  Future<void> _chooseKind() async {
    final kind = await _ProviderPickerSheet.show(context, selected: _kind);
    if (kind != null && mounted) _pickKind(kind);
  }

  void _clearResult() {
    _result = null;
    _tone = _ResultTone.neutral;
  }

  String get _baseUrl => _custom ? _endpoint.text.trim() : _preset.baseUrl;

  String get _resolvedName => _custom ? _name.text.trim() : _preset.label;

  AiProviderConfig _config() => AiProviderConfig(
    id: widget.existing?.id ?? '',
    kind: _kind,
    name: _resolvedName,
    baseUrl: _baseUrl,
    model: _model.text.trim(),
  );

  /// The key typed now, else the saved one.
  Future<String?> _apiKey() async {
    final typed = _key.text.trim();
    if (typed.isNotEmpty) return typed;
    final id = widget.existing?.id;
    return id == null ? null : widget.store.readKey(id);
  }

  bool get _endpointValid {
    if (!_custom) return true;
    final uri = Uri.tryParse(_endpoint.text.trim());
    return uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty;
  }

  String? _required(String text) {
    if (!_submitted || text.trim().isNotEmpty) return null;
    return AppLocalizations.of(context)?.required ?? 'Required';
  }

  Future<void> _loadModels() async {
    final l10n = AppLocalizations.of(context);
    final key = await _apiKey();
    if (!mounted) return;
    if (key == null || key.isEmpty || !_endpointValid) {
      setState(() => _submitted = true);
      return;
    }
    setState(() {
      _busy = true;
      _clearResult();
    });
    try {
      final models = await _factory(_config(), key).listModels();
      if (!mounted) return;
      setState(() => _busy = false);
      if (models.isEmpty) {
        setState(() {
          _result = l10n?.aiNoModelsFound ?? 'No models found for this key.';
          _tone = _ResultTone.warning;
        });
        return;
      }
      final picked = await _ModelPickerSheet.show(context, models);
      if (picked != null && mounted) {
        setState(() => _model.text = picked);
      }
    } on AiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _result = aiErrorText(l10n, e);
        _tone = _ResultTone.error;
      });
    }
  }

  Future<void> _test() async {
    final l10n = AppLocalizations.of(context);
    setState(() => _submitted = true);
    final key = await _apiKey();
    if (!mounted ||
        key == null ||
        key.isEmpty ||
        !_endpointValid ||
        _model.text.trim().isEmpty) {
      return;
    }
    setState(() {
      _busy = true;
      _result = l10n?.aiTesting ?? 'Checking…';
      _tone = _ResultTone.neutral;
    });
    final r = await testConnection(_factory(_config(), key));
    if (!mounted) return;
    setState(() {
      _busy = false;
      switch (r.status) {
        case AiConnectionStatus.ready:
          _result =
              l10n?.aiTestReady ??
              'Connected. This model can use the assistant\'s actions.';
          _tone = _ResultTone.success;
        case AiConnectionStatus.noToolCalling:
          _result =
              l10n?.aiTestNoTools ??
              'Connected, but this model can\'t use the assistant\'s actions. '
                  'Choose another model.';
          _tone = _ResultTone.warning;
        case AiConnectionStatus.failed:
          _result = aiErrorText(l10n, r.error!);
          _tone = _ResultTone.error;
      }
    });
  }

  Future<void> _save() async {
    setState(() => _submitted = true);
    final typedKey = _key.text.trim();
    final hasKey = typedKey.isNotEmpty || _hasSavedKey;
    if ((_custom && _name.text.trim().isEmpty) ||
        !_endpointValid ||
        !hasKey ||
        _model.text.trim().isEmpty) {
      return;
    }
    final store = widget.store;
    final id = widget.existing?.id ?? store.newProviderId();
    final config = AiProviderConfig(
      id: id,
      kind: _kind,
      name: _resolvedName,
      baseUrl: _baseUrl,
      model: _model.text.trim(),
    );
    await store.saveProvider(
      config,
      apiKey: typedKey.isEmpty ? null : typedKey,
    );
    await store.setActive(id);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final l10n = AppLocalizations.of(context);
    final existing = widget.existing!;
    final palette = context.palette;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: palette.card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          l10n?.aiDeleteProvider ?? 'Delete provider',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: palette.textPrimary,
          ),
        ),
        content: Text(
          l10n?.aiDeleteProviderMessage(existing.name) ??
              '${existing.name} and its API key will be removed from this phone.',
          style: TextStyle(color: palette.textSecondary, fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              l10n?.cancel ?? 'Cancel',
              style: TextStyle(color: palette.textSecondary),
            ),
          ),
          TextButton(
            key: const Key('ai-provider-delete-confirm'),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              l10n?.delete ?? 'Delete',
              style: TextStyle(
                color: palette.danger,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await widget.store.deleteProvider(existing.id);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _openKeyPage() async {
    final url = _preset.keyPageUrl;
    if (url == null) return;
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final palette = context.palette;
    final keyMissing = _submitted && _key.text.trim().isEmpty && !_hasSavedKey;
    return AssistantSheetFrame(
      title: _editing
          ? (l10n?.aiEditProvider ?? 'Edit provider')
          : (l10n?.aiAddProvider ?? 'Add provider'),
      footer: Row(
        children: [
          Expanded(
            child: AssistantButton(
              buttonKey: const Key('ai-provider-test'),
              label: l10n?.aiTest ?? 'Check connection',
              primary: false,
              onTap: _busy ? null : _test,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: AssistantButton(
              buttonKey: const Key('ai-provider-save'),
              label: l10n?.save ?? 'Save',
              onTap: _busy ? null : _save,
            ),
          ),
        ],
      ),
      children: [
        AssistantSelectField(
          fieldKey: const Key('ai-provider-kind'),
          label: l10n?.aiProviderSection ?? 'Provider',
          value: _preset.label,
          // The provider is fixed once saved; add a new one to change it.
          onTap: _editing || _busy ? null : _chooseKind,
        ),
        if (_custom) ...[
          const SizedBox(height: 14),
          AssistantTextField(
            fieldKey: const Key('ai-provider-name'),
            label: l10n?.aiProviderName ?? 'Name',
            controller: _name,
            hint: l10n?.aiProviderNameHint ?? 'My server',
            error: _required(_name.text),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 14),
          AssistantTextField(
            fieldKey: const Key('ai-provider-endpoint'),
            label: l10n?.aiEndpoint ?? 'Endpoint',
            controller: _endpoint,
            hint: 'https://example.com/v1',
            keyboardType: TextInputType.url,
            error: _submitted && !_endpointValid
                ? (l10n?.aiEndpointInvalid ??
                      'Enter a full address starting with https://')
                : null,
            helper:
                l10n?.aiCustomEndpointWarning ??
                'Your shop data used by the assistant is sent to this address. '
                    'Only use one you trust.',
            onChanged: (_) => setState(_clearResult),
          ),
        ],
        const SizedBox(height: 14),
        AssistantTextField(
          fieldKey: const Key('ai-provider-key'),
          label: l10n?.aiApiKey ?? 'API key',
          controller: _key,
          hint: l10n?.aiApiKeyHint ?? 'Paste your API key',
          obscure: true,
          error: keyMissing ? (l10n?.required ?? 'Required') : null,
          helper: _hasSavedKey
              ? (l10n?.aiApiKeyKept ?? 'Saved. Leave empty to keep it.')
              : null,
          onChanged: (_) => setState(_clearResult),
          trailing: _preset.keyPageUrl == null
              ? null
              : AssistantFieldAction(
                  actionKey: const Key('ai-provider-get-key'),
                  label: l10n?.aiGetKey ?? 'Get a key',
                  onTap: _openKeyPage,
                ),
        ),
        const SizedBox(height: 14),
        AssistantTextField(
          fieldKey: const Key('ai-provider-model'),
          label: l10n?.aiModel ?? 'Model',
          controller: _model,
          hint: l10n?.aiModelHint ?? 'Choose or type a model',
          error: _required(_model.text),
          onChanged: (_) => setState(_clearResult),
          trailing: AssistantFieldAction(
            actionKey: const Key('ai-provider-load-models'),
            label: l10n?.aiLoadModels ?? 'Load',
            onTap: _busy ? null : _loadModels,
          ),
        ),
        if (_result != null) ...[
          const SizedBox(height: 14),
          Text(
            _result!,
            key: const Key('ai-provider-result'),
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: switch (_tone) {
                _ResultTone.success => palette.success,
                _ResultTone.warning => palette.warning,
                _ResultTone.error => palette.danger,
                _ResultTone.neutral => palette.textSecondary,
              },
            ),
          ),
        ],
        if (_editing) ...[
          const SizedBox(height: 22),
          // Same as the product form's "Delete product".
          Semantics(
            button: true,
            child: GestureDetector(
              key: const Key('ai-provider-delete'),
              behavior: HitTestBehavior.opaque,
              onTap: _busy ? null : _delete,
              child: SizedBox(
                height: 44,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AppIcon(AppIcons.trash, size: 18, color: palette.danger),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        l10n?.aiDeleteProvider ?? 'Delete provider',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: palette.danger,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

enum _ResultTone { neutral, success, warning, error }

/// Picks one of [userProviderKinds]; returns it, or null when dismissed.
class _ProviderPickerSheet extends StatelessWidget {
  final AiProviderKind selected;
  const _ProviderPickerSheet({required this.selected});

  static Future<AiProviderKind?> show(
    BuildContext context, {
    required AiProviderKind selected,
  }) => AssistantSheetFrame.show<AiProviderKind>(
    context,
    (_) => _ProviderPickerSheet(selected: selected),
  );

  /// Who makes it, or what it is; brand names stay untranslated.
  static String? _hint(AppLocalizations? l10n, AiProviderKind kind) =>
      switch (kind) {
        AiProviderKind.gemini => 'Google',
        AiProviderKind.claude => 'Anthropic',
        AiProviderKind.openai => 'ChatGPT',
        AiProviderKind.grok => 'xAI',
        AiProviderKind.openrouter =>
          l10n?.aiProviderOpenRouterHint ?? 'Many models with one key',
        AiProviderKind.custom =>
          l10n?.aiProviderCustomHint ?? 'Any OpenAI-compatible endpoint',
      };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AssistantSheetFrame(
      title: l10n?.aiChooseProvider ?? 'Choose a provider',
      children: [
        AssistantOptionGroup(
          children: [
            for (final kind in userProviderKinds)
              AssistantOptionRow(
                rowKey: Key('ai-kind-${kind.name}'),
                title: AiProviderPreset.of(kind).label,
                subtitle: _hint(l10n, kind),
                selected: kind == selected,
                onTap: () => Navigator.of(context).pop(kind),
              ),
          ],
        ),
      ],
    );
  }
}

/// Lists the provider's models with a search box; returns the picked id.
class _ModelPickerSheet extends StatefulWidget {
  final List<String> models;
  const _ModelPickerSheet(this.models);

  static Future<String?> show(BuildContext context, List<String> models) =>
      AssistantSheetFrame.show<String>(
        context,
        (_) => _ModelPickerSheet(models),
      );

  @override
  State<_ModelPickerSheet> createState() => _ModelPickerSheetState();
}

class _ModelPickerSheetState extends State<_ModelPickerSheet> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final q = _search.text.trim().toLowerCase();
    final shown = [
      for (final m in widget.models)
        if (q.isEmpty || m.toLowerCase().contains(q)) m,
    ];
    return AssistantSheetFrame(
      title: l10n?.aiChooseModel ?? 'Choose a model',
      children: [
        AssistantTextField(
          fieldKey: const Key('ai-model-search'),
          label: l10n?.aiSearchModels ?? 'Search models',
          controller: _search,
          hint: 'gpt, claude, gemini…',
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        if (shown.isNotEmpty)
          AssistantOptionGroup(
            children: [
              for (final m in shown)
                AssistantOptionRow(
                  rowKey: Key('ai-model-$m'),
                  title: m,
                  showCheck: false,
                  onTap: () => Navigator.of(context).pop(m),
                ),
            ],
          ),
      ],
    );
  }
}
