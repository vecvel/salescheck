import 'chat_model.dart';
import 'errors.dart';
import 'messages.dart';

/// Outcome of the settings screen's "Test" button.
enum AiConnectionStatus {
  /// The key works and the model called the test tool.
  ready,

  /// The key works but the model answered in text instead of calling the
  /// tool; the assistant's actions won't work reliably with it.
  noToolCalling,

  /// The request failed; see [AiConnectionResult.error].
  failed,
}

class AiConnectionResult {
  final AiConnectionStatus status;
  final AiException? error;

  const AiConnectionResult(this.status, [this.error]);

  bool get isReady => status == AiConnectionStatus.ready;
}

const _pingTool = AiToolSpec(
  name: 'ping',
  description: 'Confirms the connection works. Call it when asked to.',
  parameters: {
    'type': 'object',
    'properties': {
      'ok': {'type': 'boolean', 'description': 'Always true.'},
    },
    'required': ['ok'],
  },
);

/// Checks the key, the model and tool calling with one small request.
Future<AiConnectionResult> testConnection(AiChatModel model) async {
  try {
    final reply = await model.complete(
      const AiChatRequest(
        system:
            'You are checking a connection. Call the ping tool with '
            'ok set to true. Do not reply with text.',
        messages: [AiMessage.user('Call ping now.')],
        tools: [_pingTool],
        // Thinking models spend part of the budget reasoning before the
        // call; too small a budget makes a capable model look tool-less.
        maxTokens: 512,
      ),
    );
    final pinged = reply.toolCalls.any((c) => c.name == _pingTool.name);
    return AiConnectionResult(
      pinged ? AiConnectionStatus.ready : AiConnectionStatus.noToolCalling,
    );
  } on AiException catch (e) {
    return AiConnectionResult(AiConnectionStatus.failed, e);
  }
}
