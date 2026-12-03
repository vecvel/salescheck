import 'chat_model.dart';
import 'messages.dart';
import 'tools.dart';

/// The result of one round with the assistant.
class AiTurn {
  /// What the assistant said (may be empty while it waits for a decision).
  final String text;

  /// Writes waiting for the user. Call [AiEngine.resolve] to continue.
  final List<AiProposal> proposals;

  /// True when the step limit ended the round before a final answer.
  final bool stoppedEarly;

  const AiTurn({
    this.text = '',
    this.proposals = const [],
    this.stoppedEarly = false,
  });

  bool get needsConfirmation => proposals.isNotEmpty;
}

/// Chooses which of the registered [tools] the model is offered on the
/// next step, given the conversation so far ([history] ends with the
/// message the model is about to answer). Only the returned tools' specs
/// are sent; a returned tool that is not registered is ignored.
typedef AiToolSelector =
    Iterable<AiTool> Function(List<AiMessage> history, List<AiTool> tools);

/// Runs a conversation with tool calling.
///
/// Read tools run as soon as the model asks for them. Write tools are
/// previewed and wait: the turn comes back with [AiTurn.proposals], and
/// nothing is written until [resolve] is called with the user's choice.
/// Declined writes are reported to the model as cancelled.
class AiEngine {
  final AiChatModel model;
  final String? system;
  final int maxSteps;
  final int maxTokens;
  final Map<String, AiTool> _tools;

  /// Picks the tools offered on each step; all of them when null. A call
  /// to any registered tool still runs, offered or not.
  final AiToolSelector? selectTools;

  final List<AiMessage> _history = [];
  final List<AiProposal> _pending = [];

  /// [history] continues a saved conversation. Changes that were still
  /// waiting for the user are closed as expired (see [expiredResult]): a
  /// preview from earlier can't be confirmed later, as stock or dues may
  /// have moved since.
  AiEngine({
    required this.model,
    List<AiTool> tools = const [],
    this.system,
    this.maxSteps = 8,
    this.maxTokens = 1024,
    List<AiMessage> history = const [],
    this.selectTools,
  }) : _tools = {for (final t in tools) t.name: t} {
    _history.addAll(history);
    _closeOpenCalls();
  }

  /// The result recorded for a change the user never decided on.
  static const expiredResult = {
    'status': 'expired',
    'reason':
        'The preview expired before the user decided. Nothing was '
        'changed; ask again for a fresh preview if it is still wanted.',
  };

  List<AiMessage> get history => List.unmodifiable(_history);
  List<AiProposal> get pending => List.unmodifiable(_pending);

  /// Sends what the user typed or said.
  Future<AiTurn> send(String text) {
    if (_pending.isNotEmpty) {
      throw StateError('Resolve the pending proposals before sending.');
    }
    _history.add(AiMessage.user(text));
    return _loop();
  }

  /// Applies the user's decision on the pending writes: those whose call
  /// id is in [approvedIds] run, the rest are cancelled. Each approved
  /// write is previewed again just before it runs and only runs if it
  /// still matches the card the user saw (see [changedResult]). Then the
  /// model continues with the results.
  Future<AiTurn> resolve(Set<String> approvedIds) async {
    final proposals = List.of(_pending);
    _pending.clear();
    for (final p in proposals) {
      final call = p.call;
      if (approvedIds.contains(call.id)) {
        _history.add(
          AiMessage.toolResult(
            toolCallId: call.id,
            toolName: call.name,
            result: await _runConfirmed(_tools[call.name]!, p),
          ),
        );
      } else {
        _history.add(
          AiMessage.toolResult(
            toolCallId: call.id,
            toolName: call.name,
            result: const {
              'status': 'cancelled',
              'reason': 'The user declined this action.',
            },
          ),
        );
      }
    }
    return _loop();
  }

  Future<AiTurn> approveAll() => resolve({for (final p in _pending) p.call.id});

  Future<AiTurn> declineAll() => resolve(const {});

  /// Runs the model again after a failed request (e.g. no network). Only
  /// valid when the last message still waits for an answer.
  Future<AiTurn> retry() {
    if (_pending.isNotEmpty || _history.isEmpty) {
      throw StateError('Nothing to retry.');
    }
    final last = _history.last;
    if (last.role == AiRole.assistant && !last.hasToolCalls) {
      throw StateError('Nothing to retry.');
    }
    return _loop();
  }

  /// Adds results for any tool calls in the last assistant message that
  /// never got one, so providers accept the conversation.
  void _closeOpenCalls() {
    final lastAssistant = _history.lastIndexWhere(
      (m) => m.role == AiRole.assistant,
    );
    if (lastAssistant < 0) return;
    final answered = {
      for (final m in _history.skip(lastAssistant + 1))
        if (m.role == AiRole.tool) m.toolCallId,
    };
    for (final call in _history[lastAssistant].toolCalls) {
      if (!answered.contains(call.id)) {
        _history.add(
          AiMessage.toolResult(
            toolCallId: call.id,
            toolName: call.name,
            result: expiredResult,
          ),
        );
      }
    }
  }

  /// Starts a new conversation.
  void reset() {
    _history.clear();
    _pending.clear();
  }

  Future<AiTurn> _loop() async {
    var lastText = '';
    for (var step = 0; step < maxSteps; step++) {
      final reply = await model.complete(
        AiChatRequest(
          system: system,
          messages: List.unmodifiable(_history),
          tools: _offered(),
          maxTokens: maxTokens,
        ),
      );
      _history.add(reply.toMessage());
      lastText = reply.text;
      if (reply.toolCalls.isEmpty) return AiTurn(text: reply.text);

      for (final call in reply.toolCalls) {
        final tool = _tools[call.name];
        if (tool == null) {
          _addResult(call, {'error': 'Unknown tool "${call.name}".'});
        } else if (tool.kind == AiToolKind.read) {
          _addResult(call, await _run(tool, call, confirmed: false));
        } else {
          try {
            _pending.add(
              AiProposal(
                call: call,
                preview: await tool.preview(call.arguments),
              ),
            );
          } on AiToolError catch (e) {
            _addResult(call, {'error': e.message});
          }
        }
      }
      if (_pending.isNotEmpty) {
        return AiTurn(text: reply.text, proposals: List.of(_pending));
      }
    }
    return AiTurn(text: lastText, stoppedEarly: true);
  }

  /// The specs sent on this step, in the order the tools were registered.
  /// If the selector fails, every tool is offered rather than none.
  List<AiToolSpec> _offered() {
    final all = _tools.values.toList(growable: false);
    final select = selectTools;
    if (select == null) return [for (final t in all) t.spec];
    Set<String> chosen;
    try {
      chosen = {
        for (final t in select(List.unmodifiable(_history), all)) t.name,
      };
    } catch (_) {
      return [for (final t in all) t.spec];
    }
    return [
      for (final t in all)
        if (chosen.contains(t.name)) t.spec,
    ];
  }

  void _addResult(AiToolCall call, Object? result) => _history.add(
    AiMessage.toolResult(
      toolCallId: call.id,
      toolName: call.name,
      result: result,
    ),
  );

  /// The result recorded when a confirmed write no longer matches the
  /// card the user saw, so it is not run.
  static const changedResult = {
    'error':
        'The details changed since the preview (an earlier change in this '
        'turn affected it). Show the user a fresh preview.',
  };

  /// Runs an approved write only if it still previews the same as the
  /// card the user confirmed. An earlier write in the same turn (a new
  /// product, a sale that moved stock) can change what this one would
  /// save, and the user never saw that.
  Future<Object?> _runConfirmed(AiTool tool, AiProposal proposal) async {
    final call = proposal.call;
    final AiPreview now;
    try {
      now = await tool.preview(call.arguments);
    } on AiToolError catch (e) {
      return {'error': e.message};
    } catch (_) {
      return {'error': 'The action failed.'};
    }
    if (now != proposal.preview) return changedResult;
    return _run(tool, call, confirmed: true);
  }

  Future<Object?> _run(
    AiTool tool,
    AiToolCall call, {
    required bool confirmed,
  }) async {
    try {
      final result = await tool.run(call.arguments);
      return confirmed ? {'status': 'done', 'result': result} : result;
    } on AiToolError catch (e) {
      return {'error': e.message};
    } catch (_) {
      return {'error': 'The action failed.'};
    }
  }
}
