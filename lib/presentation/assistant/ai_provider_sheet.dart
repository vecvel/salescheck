import 'dart:async';

import 'package:flutter/material.dart';
import 'package:salescheck_ai/salescheck_ai.dart';

import '../../core/theme/app_icons.dart';
import '../../core/theme/colors.dart';
import '../../data/ai/ai_settings_store.dart';
import '../../domain/repositories/assistant_chat_repository.dart';
import '../../l10n/gen_l10n/app_localizations.dart';
import 'ai_provider_form_sheet.dart';
import 'widgets/assistant_sheet_parts.dart';

/// Assistant settings: the user's own providers (add, edit and pick the
/// active one) and chat history.
class AiProviderSheet extends StatefulWidget {
  final AiSettingsStore store;
  final AiModelFactory? modelFactory;

  /// Saved chats; the history section is left out without it.
  final AssistantChatRepository? chats;

  const AiProviderSheet({
    super.key,
    required this.store,
    this.modelFactory,
    this.chats,
  });

  static Future<void> show(
    BuildContext context, {
    required AiSettingsStore store,
    AiModelFactory? modelFactory,
    AssistantChatRepository? chats,
  }) => AssistantSheetFrame.show<void>(
    context,
    (_) => AiProviderSheet(
      store: store,
      modelFactory: modelFactory,
      chats: chats,
    ),
  );

  @override
  State<AiProviderSheet> createState() => _AiProviderSheetState();
}

class _AiProviderSheetState extends State<AiProviderSheet> {
  StreamSubscription<int>? _sub;
  int _saved = 0;

  AiSettingsStore get store => widget.store;

  @override
  void initState() {
    super.initState();
    _sub = widget.chats?.watchChats().map((list) => list.length).listen((n) {
      if (mounted) setState(() => _saved = n);
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _openForm(BuildContext context, [AiProviderConfig? existing]) =>
      AiProviderFormSheet.show(
        context,
        store: store,
        existing: existing,
        modelFactory: widget.modelFactory,
      );

  /// Turning history off stops saving; the user decides about the chats
  /// already saved.
  Future<void> _setKeepHistory(bool keep) async {
    final l10n = AppLocalizations.of(context);
    await store.setKeepHistory(keep);
    final chats = widget.chats;
    if (keep || chats == null || _saved == 0 || !mounted) return;
    final delete = await showAssistantConfirm(
      context,
      title: l10n?.assistantStopSavingTitle ?? 'Stop saving chats?',
      message:
          l10n?.assistantStopSavingMessage ??
          "New chats won't be saved. Delete the chats already saved on this phone too?",
      confirmLabel: l10n?.assistantDeleteSaved ?? 'Delete chats',
      cancelLabel: l10n?.assistantKeepSaved ?? 'Keep them',
      confirmKey: const Key('ai-history-delete-saved'),
      cancelKey: const Key('ai-history-keep-saved'),
    );
    if (delete) await chats.deleteAllChats();
  }

  Future<void> _deleteAll() async {
    final l10n = AppLocalizations.of(context);
    final chats = widget.chats;
    if (chats == null) return;
    final ok = await showAssistantConfirm(
      context,
      title: l10n?.assistantDeleteAllChatsTitle ?? 'Delete all chats?',
      message:
          l10n?.assistantDeleteChatsMessage ??
          "They'll be removed from this phone. This can't be undone.",
      confirmLabel: l10n?.delete ?? 'Delete',
      confirmKey: const Key('ai-history-delete-all-confirm'),
    );
    if (ok) await chats.deleteAllChats();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final palette = context.palette;
    return ValueListenableBuilder<AiSettings>(
      valueListenable: store.settings,
      builder: (context, s, _) {
        return AssistantSheetFrame(
          title: l10n?.assistantSettingsTitle ?? 'Assistant settings',
          footer: AssistantButton(
            buttonKey: const Key('ai-provider-done'),
            label: l10n?.done ?? 'Done',
            onTap: () => Navigator.of(context).pop(),
          ),
          children: [
            AssistantSectionLabel(l10n?.aiYourProviders ?? 'Your providers'),
            AssistantOptionGroup(
              children: [
                for (final p in s.providers)
                  AssistantOptionRow(
                    rowKey: Key('ai-provider-row-${p.id}'),
                    title: p.name,
                    subtitle:
                        '${p.preset.label} · '
                        '${p.model.isEmpty ? (l10n?.aiNoModel ?? 'No model chosen') : p.model}',
                    selected: p.id == s.activeProviderId,
                    onTap: () => store.setActive(p.id),
                    trailing: _EditButton(
                      key: Key('ai-provider-edit-${p.id}'),
                      label: l10n?.aiEditProvider ?? 'Edit provider',
                      onTap: () => _openForm(context, p),
                    ),
                  ),
                AssistantOptionRow(
                  rowKey: const Key('ai-provider-add'),
                  icon: AppIcons.plus,
                  title: l10n?.aiAddProvider ?? 'Add provider',
                  showCheck: false,
                  onTap: () => _openForm(context),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(left: 2, top: 8),
              child: Text(
                l10n?.aiKeysStoredSafely ??
                    'API keys are kept securely on this phone and are never backed up.',
                style: TextStyle(fontSize: 12, color: palette.textTertiary),
              ),
            ),
            if (widget.chats != null) ...[
              const SizedBox(height: 20),
              AssistantSectionLabel(
                l10n?.assistantHistorySection ?? 'Chat history',
              ),
              AssistantOptionGroup(
                children: [
                  AssistantToggleRow(
                    toggleKey: const Key('ai-keep-history'),
                    title: l10n?.assistantKeepHistory ?? 'Keep chat history',
                    subtitle:
                        l10n?.assistantKeepHistoryHint ??
                        'Saved on this phone only, not in backups.',
                    value: s.keepHistory,
                    onChanged: _setKeepHistory,
                  ),
                  if (_saved > 0)
                    _DangerRow(
                      rowKey: const Key('ai-history-delete-all'),
                      label:
                          l10n?.assistantDeleteAllChats ?? 'Delete all chats',
                      onTap: _deleteAll,
                    ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }
}

class _EditButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _EditButton({super.key, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: 36,
          height: 36,
          child: AppIcon(
            AppIcons.edit,
            size: 18,
            color: context.palette.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _DangerRow extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final Key? rowKey;

  const _DangerRow({required this.label, required this.onTap, this.rowKey});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      button: true,
      child: GestureDetector(
        key: rowKey,
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            children: [
              AppIcon(AppIcons.trash, size: 19, color: palette.danger),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: palette.danger,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
