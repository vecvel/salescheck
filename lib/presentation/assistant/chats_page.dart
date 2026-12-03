import '../common/page_header.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/layout/adaptive.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/colors.dart';
import '../../domain/entities/assistant_chat.dart';
import '../../domain/repositories/assistant_chat_repository.dart';
import '../../l10n/gen_l10n/app_localizations.dart';
import 'widgets/assistant_sheet_parts.dart';

/// The saved Assistant chats, newest first. Tap one to continue it; swipe
/// it away, or long-press (or Select) to pick several and delete them.
/// Pops with the id of the chat to open, or null.
///
/// Beside the chat on wide screens ([embedded]) it calls [onOpen] instead
/// of popping; its back button then leaves the Assistant.
class ChatsPage extends StatefulWidget {
  final AssistantChatRepository chats;

  /// The chat on the Assistant screen, marked in the list.
  final int? currentId;

  /// For tests; defaults to the clock.
  final DateTime Function()? now;

  /// Set when the list sits beside the chat: opens a chat in place.
  final ValueChanged<int>? onOpen;

  /// Chats just deleted, so the Assistant can leave one that is open.
  final ValueChanged<List<int>>? onDeleted;

  const ChatsPage({
    super.key,
    required this.chats,
    this.currentId,
    this.now,
    this.onOpen,
    this.onDeleted,
  });

  bool get embedded => onOpen != null;

  static Future<int?> show(
    BuildContext context, {
    required AssistantChatRepository chats,
    int? currentId,
  }) => Navigator.of(context).push<int>(
    MaterialPageRoute(
      builder: (_) => ChatsPage(chats: chats, currentId: currentId),
    ),
  );

  @override
  State<ChatsPage> createState() => _ChatsPageState();
}

class _ChatsPageState extends State<ChatsPage> {
  final _search = TextEditingController();
  StreamSubscription<List<AssistantChatSummary>>? _sub;
  List<AssistantChatSummary>? _all;

  /// Swiped away: hidden at once, before the list stream catches up.
  final Set<int> _removed = {};
  final Set<int> _selected = {};
  bool _selecting = false;

  @override
  void initState() {
    super.initState();
    _sub = widget.chats.watchChats().listen(
      (list) {
        if (!mounted) return;
        setState(() {
          _all = list;
          final ids = list.map((c) => c.id).toSet();
          _removed.retainAll(ids);
          _selected.retainAll(ids);
        });
      },
      onError: (_) {
        if (mounted) setState(() => _all ??= const []);
      },
    );
    _search.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _sub?.cancel();
    _search.dispose();
    super.dispose();
  }

  List<AssistantChatSummary> get _visible {
    final q = _search.text.trim().toLowerCase();
    return [
      for (final c in _all ?? const <AssistantChatSummary>[])
        if (!_removed.contains(c.id) &&
            (q.isEmpty ||
                c.title.toLowerCase().contains(q) ||
                c.preview.toLowerCase().contains(q)))
          c,
    ];
  }

  void _startSelecting([int? first]) {
    FocusScope.of(context).unfocus();
    setState(() {
      _selecting = true;
      if (first != null) _selected.add(first);
    });
  }

  void _stopSelecting() => setState(() {
    _selecting = false;
    _selected.clear();
  });

  void _toggle(int id) => setState(() {
    if (!_selected.remove(id)) _selected.add(id);
  });

  void _toggleAll(List<AssistantChatSummary> visible) => setState(() {
    final ids = visible.map((c) => c.id);
    if (ids.every(_selected.contains)) {
      _selected.removeAll(ids);
    } else {
      _selected.addAll(ids);
    }
  });

  Future<bool> _confirmDelete(int count) {
    final l10n = AppLocalizations.of(context);
    return showAssistantConfirm(
      context,
      title:
          l10n?.assistantDeleteChatsTitle(count) ??
          (count == 1 ? 'Delete 1 chat?' : 'Delete $count chats?'),
      message:
          l10n?.assistantDeleteChatsMessage ??
          "They'll be removed from this phone. This can't be undone.",
      confirmLabel: l10n?.delete ?? 'Delete',
      confirmKey: const Key('chats-delete-confirm'),
    );
  }

  Future<void> _deleteSelected() async {
    final ids = _selected.toList();
    if (ids.isEmpty || !await _confirmDelete(ids.length)) return;
    setState(() => _removed.addAll(ids));
    _stopSelecting();
    await widget.chats.deleteChats(ids);
    widget.onDeleted?.call(ids);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l10n = AppLocalizations.of(context);
    final all = _all;
    final visible = _visible;
    final hasChats = all != null && all.any((c) => !_removed.contains(c.id));
    final allSelected =
        visible.isNotEmpty && visible.every((c) => _selected.contains(c.id));
    return PopScope(
      canPop: !_selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _selecting) _stopSelecting();
      },
      child: Scaffold(
        backgroundColor: p.page,
        body: SafeArea(
          bottom: false,
          child: LayoutBuilder(builder: (context, constraints) {
          final side = _readableInset(context, constraints.maxWidth);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Lines up with the list's readable column on tablets.
              PageHeader(
                title: _selecting
                    ? (l10n?.assistantSelectedCount(_selected.length) ??
                          '${_selected.length} selected')
                    : (l10n?.assistantChats ?? 'Chats'),
                titleKey: const Key('chats-title'),
                backKey: const Key('chats-back'),
                inset: 16 + side,
                rightInset: 12 + side,
                leading: _selecting
                    ? HeaderIconButton(
                        key: const Key('chats-stop-selecting'),
                        icon: AppIcons.close,
                        size: 24,
                        label: l10n?.cancel ?? 'Cancel',
                        onTap: _stopSelecting,
                      )
                    : null,
                trailing: hasChats
                    ? _TextAction(
                        key: Key(_selecting ? 'chats-select-all' : 'chats-select'),
                        label: _selecting
                            ? (allSelected
                                  ? (l10n?.assistantDeselectAll ?? 'Deselect all')
                                  : (l10n?.assistantSelectAll ?? 'Select all'))
                            : (l10n?.assistantSelect ?? 'Select'),
                        onTap: _selecting
                            ? (visible.isEmpty ? null : () => _toggleAll(visible))
                            : () => _startSelecting(),
                      )
                    : null,
              ),
              if (hasChats)
                Padding(
                  padding: EdgeInsets.fromLTRB(16 + side, 0, 16 + side, 8),
                  child: _SearchField(controller: _search),
                ),
              Expanded(
                child: all == null
                    ? const SizedBox.shrink()
                    : visible.isEmpty
                    ? const _EmptyChats()
                    : ListView.builder(
                        key: const Key('chats-list'),
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: EdgeInsets.only(
                          left: side,
                          right: side,
                          bottom: _selecting
                              ? 8
                              : MediaQuery.of(context).padding.bottom + 8,
                        ),
                        itemCount: visible.length,
                        itemBuilder: (context, i) {
                          final chat = visible[i];
                          final row = _ChatRow(
                            chat: chat,
                            date: _dateLabel(context, chat.updatedAt),
                            selecting: _selecting,
                            selected: _selected.contains(chat.id),
                            current: chat.id == widget.currentId,
                            tintCurrent: widget.embedded,
                            showDivider: i < visible.length - 1,
                            onTap: _selecting
                                ? () => _toggle(chat.id)
                                : () => widget.embedded
                                      ? widget.onOpen!(chat.id)
                                      : Navigator.of(context).pop(chat.id),
                            onLongPress: _selecting
                                ? () => _toggle(chat.id)
                                : () => _startSelecting(chat.id),
                          );
                          if (_selecting) return row;
                          return Dismissible(
                            key: ValueKey('chat-${chat.id}'),
                            direction: DismissDirection.endToStart,
                            confirmDismiss: (_) => _confirmDelete(1),
                            onDismissed: (_) {
                              setState(() => _removed.add(chat.id));
                              widget.chats
                                  .deleteChats([chat.id])
                                  .then((_) => widget.onDeleted?.call([chat.id]));
                            },
                            background: Container(
                              color: p.danger,
                              alignment: Alignment.centerRight,
                              padding: const EdgeInsets.only(right: 24),
                              child: AppIcon(
                                AppIcons.trash,
                                size: 22,
                                color: p.onAccent,
                              ),
                            ),
                            child: row,
                          );
                        },
                      ),
              ),
              if (_selecting)
                _DeleteBar(
                  count: _selected.length,
                  onDelete: _selected.isEmpty ? null : _deleteSelected,
                ),
            ],
          );
          }),
        ),
      ),
    );
  }

  /// Time for today, "Yesterday", then the date (with the year once it
  /// isn't this year).
  String _dateLabel(BuildContext context, DateTime at) {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).toString();
    final now = (widget.now ?? DateTime.now)();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(at.year, at.month, at.day);
    final daysAgo = today.difference(day).inDays;
    try {
      if (daysAgo <= 0) return DateFormat.jm(locale).format(at);
      if (daysAgo == 1) return l10n?.yesterday ?? 'Yesterday';
      if (at.year == now.year) return DateFormat('d MMM', locale).format(at);
      return DateFormat('d MMM yyyy', locale).format(at);
    } catch (_) {
      return DateFormat('d MMM yyyy').format(at);
    }
  }
}

/// Extra side margin on tablets that centres the list, search and delete
/// bar in a readable column; the list still scrolls edge to edge. Zero on
/// phones.
double _readableInset(BuildContext context, double width) {
  if (!Adaptive.isTablet(context)) return 0;
  return width > Adaptive.readableWidth
      ? (width - Adaptive.readableWidth) / 2
      : 0;
}

class _ChatRow extends StatelessWidget {
  final AssistantChatSummary chat;
  final String date;
  final bool selecting;
  final bool selected;
  final bool current;

  /// Tint the open chat, as lists beside a detail do.
  final bool tintCurrent;
  final bool showDivider;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  const _ChatRow({
    this.tintCurrent = false,
    required this.chat,
    required this.date,
    required this.selecting,
    required this.selected,
    required this.current,
    required this.showDivider,
    required this.onTap,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      selected: selecting && selected,
      child: GestureDetector(
        key: Key('chat-row-${chat.id}'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        onLongPress: onLongPress,
        child: Container(
          color: (selecting && selected) || (!selecting && tintCurrent && current)
              ? p.tint(p.page)
              : p.page,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Row(
                  children: [
                    AnimatedSize(
                      duration: const Duration(milliseconds: 160),
                      curve: Curves.easeOut,
                      child: selecting
                          ? Padding(
                              padding: const EdgeInsets.only(right: 12),
                              child: _SelectMark(selected: selected),
                            )
                          : const SizedBox.shrink(),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              if (current) ...[
                                Container(
                                  key: const Key('chat-row-current'),
                                  width: 7,
                                  height: 7,
                                  decoration: BoxDecoration(
                                    color: p.accentInk,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 6),
                              ],
                              Expanded(
                                child: Text(
                                  chat.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    color: p.textPrimary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Text(
                                date,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: p.textTertiary,
                                ),
                              ),
                            ],
                          ),
                          if (chat.preview.isNotEmpty &&
                              chat.preview != chat.title) ...[
                            const SizedBox(height: 3),
                            Text(
                              chat.preview,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13.5,
                                height: 1.3,
                                color: p.textSecondary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (showDivider) Container(height: 1, color: p.separator),
            ],
          ),
        ),
      ),
    );
  }
}

class _SelectMark extends StatelessWidget {
  final bool selected;
  const _SelectMark({required this.selected});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        color: selected ? p.accentDeep : Colors.transparent,
        shape: BoxShape.circle,
        border: Border.all(
          color: selected ? p.accentDeep : p.textTertiary,
          width: 1.6,
        ),
      ),
      child: selected
          ? AppIcon(AppIcons.check, size: 15, color: p.onAccent)
          : null,
    );
  }
}

class _DeleteBar extends StatelessWidget {
  final int count;
  final VoidCallback? onDelete;
  const _DeleteBar({required this.count, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l10n = AppLocalizations.of(context);
    return LayoutBuilder(builder: (context, constraints) {
    final side = 16 + _readableInset(context, constraints.maxWidth);
    return Container(
      decoration: BoxDecoration(
        color: p.page,
        border: Border(top: BorderSide(color: p.separator)),
      ),
      padding: EdgeInsets.fromLTRB(
        side,
        10,
        side,
        Adaptive.bottomBarPadding(context, min: 12),
      ),
      child: Semantics(
        button: true,
        enabled: onDelete != null,
        child: GestureDetector(
          key: const Key('chats-delete'),
          behavior: HitTestBehavior.opaque,
          onTap: onDelete,
          child: Opacity(
            opacity: onDelete != null ? 1 : 0.45,
            child: Container(
              height: 50,
              decoration: BoxDecoration(
                color: p.statusFill(p.danger, p.page),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AppIcon(AppIcons.trash, size: 19, color: p.danger),
                  const SizedBox(width: 8),
                  Text(
                    count > 0
                        ? '${l10n?.delete ?? 'Delete'} ($count)'
                        : (l10n?.delete ?? 'Delete'),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: p.danger,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    });
  }
}

class _SearchField extends StatelessWidget {
  final TextEditingController controller;
  const _SearchField({required this.controller});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      height: 44,
      decoration: BoxDecoration(
        color: p.fieldOnPage,
        borderRadius: BorderRadius.circular(12),
      ),
      alignment: Alignment.center,
      child: TextField(
        key: const Key('chats-search'),
        controller: controller,
        textAlignVertical: TextAlignVertical.center,
        cursorColor: p.accentInk,
        style: TextStyle(
          fontWeight: FontWeight.w500,
          fontSize: 15,
          color: p.textPrimary,
        ),
        decoration: InputDecoration(
          hintText:
              AppLocalizations.of(context)?.assistantSearchChats ??
              'Search chats',
          hintStyle: TextStyle(
            color: p.textTertiary,
            fontWeight: FontWeight.w400,
            fontSize: 15,
          ),
          prefixIcon: AppIcon(AppIcons.search, size: 20, color: p.textTertiary),
          filled: false,
          border: InputBorder.none,
          focusedBorder: InputBorder.none,
          enabledBorder: InputBorder.none,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(
            vertical: 12,
            horizontal: 12,
          ),
        ),
      ),
    );
  }
}

class _EmptyChats extends StatelessWidget {
  const _EmptyChats();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Center(
      child: Container(
        key: const Key('chats-empty'),
        width: 120,
        height: 120,
        decoration: BoxDecoration(color: p.fieldOnPage, shape: BoxShape.circle),
        alignment: Alignment.center,
        child: AppIcon(AppIcons.history, size: 50, color: p.textSecondary),
      ),
    );
  }
}

class _TextAction extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  const _TextAction({super.key, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      enabled: onTap != null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: onTap != null ? p.accentInk : p.textTertiary,
            ),
          ),
        ),
      ),
    );
  }
}
