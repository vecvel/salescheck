import 'dart:convert';

import 'package:dio/dio.dart';

import '../chat_model.dart';
import '../errors.dart';
import '../messages.dart';
import 'http.dart';

/// Anthropic's Messages API (Claude).
class AnthropicModel implements AiChatModel {
  static const apiVersion = '2023-06-01';

  final Dio dio;

  /// Without the version path, e.g. `https://api.anthropic.com`.
  final String baseUrl;
  final String model;
  final String apiKey;

  AnthropicModel({
    required this.baseUrl,
    required this.model,
    required this.apiKey,
    Dio? dio,
  }) : dio = dio ?? createAiDio();

  Map<String, String> get _headers => {
    'x-api-key': apiKey,
    'anthropic-version': apiVersion,
  };

  @override
  Future<AiReply> complete(AiChatRequest request) async {
    final body = <String, Object?>{
      'model': model,
      'max_tokens': request.maxTokens,
      if (request.system != null && request.system!.isNotEmpty)
        'system': request.system,
      'messages': encodeMessages(request.messages),
      if (request.temperature != null) 'temperature': request.temperature,
      if (request.tools.isNotEmpty)
        'tools': [
          for (final t in request.tools)
            {
              'name': t.name,
              'description': t.description,
              'input_schema': t.parameters,
            },
        ],
    };
    final json = await postJson(
      dio,
      joinUrl(baseUrl, '/v1/messages'),
      body: body,
      headers: _headers,
    );
    return decodeReply(json);
  }

  @override
  Future<List<String>> listModels() async {
    final json = await getJson(
      dio,
      joinUrl(baseUrl, '/v1/models?limit=100'),
      headers: _headers,
    );
    final data = json['data'];
    if (data is! List) return const [];
    return [
      for (final m in data)
        if (m is Map && m['id'] is String) m['id'] as String,
    ];
  }

  /// Claude needs user/assistant turns to alternate, with tool results
  /// sent as `tool_result` blocks inside a user turn. Neighbouring messages
  /// of the same side are merged into one turn.
  static List<Map<String, Object?>> encodeMessages(List<AiMessage> messages) {
    final out = <Map<String, Object?>>[];
    void push(String role, List<Map<String, Object?>> blocks) {
      if (blocks.isEmpty) return;
      if (out.isNotEmpty && out.last['role'] == role) {
        (out.last['content'] as List<Map<String, Object?>>).addAll(blocks);
      } else {
        out.add({'role': role, 'content': blocks});
      }
    }

    for (final m in messages) {
      switch (m.role) {
        case AiRole.user:
          push('user', [
            {'type': 'text', 'text': m.text},
          ]);
        case AiRole.assistant:
          push('assistant', [
            if (m.text.isNotEmpty) {'type': 'text', 'text': m.text},
            for (final c in m.toolCalls)
              {
                'type': 'tool_use',
                'id': c.id,
                'name': c.name,
                'input': c.arguments,
              },
          ]);
        case AiRole.tool:
          push('user', [
            {
              'type': 'tool_result',
              'tool_use_id': m.toolCallId,
              'content': jsonEncode(m.result),
            },
          ]);
      }
    }
    return out;
  }

  static AiReply decodeReply(Map<String, Object?> json) {
    final content = json['content'];
    if (content is! List) {
      throw const AiException(
        AiErrorKind.badResponse,
        'The provider sent no answer.',
      );
    }
    final text = StringBuffer();
    final calls = <AiToolCall>[];
    for (final block in content) {
      if (block is! Map) continue;
      switch (block['type']) {
        case 'text':
          text.write(block['text'] ?? '');
        case 'tool_use':
          final name = block['name'];
          if (name is! String) continue;
          calls.add(
            AiToolCall(
              id: (block['id'] as String?) ?? 'toolu_${calls.length}',
              name: name,
              arguments: decodeArguments(block['input']),
            ),
          );
      }
    }
    return AiReply(
      text: text.toString(),
      toolCalls: calls,
      finish: switch (json['stop_reason']) {
        'end_turn' || 'stop_sequence' => AiFinish.stop,
        'tool_use' => AiFinish.toolCalls,
        'max_tokens' => AiFinish.length,
        _ => calls.isEmpty ? AiFinish.other : AiFinish.toolCalls,
      },
    );
  }
}
