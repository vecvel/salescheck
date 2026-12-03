import 'dart:convert';

import 'package:dio/dio.dart';

import '../chat_model.dart';
import '../errors.dart';
import '../messages.dart';
import 'http.dart';

/// The OpenAI Chat Completions format, spoken by OpenAI, Grok (xAI),
/// OpenRouter and most custom endpoints.
class OpenAiCompatibleModel implements AiChatModel {
  final Dio dio;

  /// Up to and including the version, e.g. `https://api.openai.com/v1`.
  final String baseUrl;
  final String model;

  /// Sent as `Authorization: Bearer <apiKey>` when set.
  final String? apiKey;

  /// Extra headers some endpoints need.
  final Map<String, String> headers;

  /// OpenAI's own API wants `max_completion_tokens`; compatible providers
  /// take `max_tokens`.
  final bool useMaxCompletionTokens;

  OpenAiCompatibleModel({
    required this.baseUrl,
    required this.model,
    this.apiKey,
    this.headers = const {},
    this.useMaxCompletionTokens = false,
    Dio? dio,
  }) : dio = dio ?? createAiDio();

  Map<String, String> get _headers => {
    if (apiKey != null && apiKey!.isNotEmpty) 'Authorization': 'Bearer $apiKey',
    ...headers,
  };

  @override
  Future<AiReply> complete(AiChatRequest request) async {
    final body = <String, Object?>{
      'model': model,
      'messages': encodeMessages(request),
      useMaxCompletionTokens ? 'max_completion_tokens' : 'max_tokens':
          request.maxTokens,
      if (request.temperature != null) 'temperature': request.temperature,
      if (request.tools.isNotEmpty) ...{
        'tools': [
          for (final t in request.tools)
            {
              'type': 'function',
              'function': {
                'name': t.name,
                'description': t.description,
                'parameters': t.parameters,
              },
            },
        ],
        'tool_choice': 'auto',
      },
    };
    final json = await postJson(
      dio,
      joinUrl(baseUrl, '/chat/completions'),
      body: body,
      headers: _headers,
    );
    return decodeReply(json);
  }

  @override
  Future<List<String>> listModels() async {
    final json = await getJson(
      dio,
      joinUrl(baseUrl, '/models'),
      headers: _headers,
    );
    final data = json['data'];
    if (data is! List) return const [];
    return [
      for (final m in data)
        if (m is Map && m['id'] is String) m['id'] as String,
    ]..sort();
  }

  static List<Map<String, Object?>> encodeMessages(AiChatRequest request) => [
    if (request.system != null && request.system!.isNotEmpty)
      {'role': 'system', 'content': request.system},
    for (final m in request.messages)
      switch (m.role) {
        AiRole.user => {'role': 'user', 'content': m.text},
        AiRole.assistant => {
          'role': 'assistant',
          'content': m.text.isEmpty ? null : m.text,
          // OpenRouter asks for reasoning to be sent back as received.
          ...m.providerData,
          if (m.hasToolCalls)
            'tool_calls': [
              for (final c in m.toolCalls)
                {
                  'id': c.id,
                  'type': 'function',
                  'function': {
                    'name': c.name,
                    'arguments': jsonEncode(c.arguments),
                  },
                },
            ],
        },
        AiRole.tool => {
          'role': 'tool',
          'tool_call_id': m.toolCallId,
          'content': jsonEncode(m.result),
        },
      },
  ];

  static AiReply decodeReply(Map<String, Object?> json) {
    final choices = json['choices'];
    if (choices is! List || choices.isEmpty || choices.first is! Map) {
      throw const AiException(
        AiErrorKind.badResponse,
        'The provider sent no answer.',
      );
    }
    final choice = (choices.first as Map).cast<String, Object?>();
    final message = (choice['message'] as Map?)?.cast<String, Object?>() ?? {};
    final calls = <AiToolCall>[];
    final rawCalls = message['tool_calls'];
    if (rawCalls is List) {
      for (final (i, c) in rawCalls.indexed) {
        if (c is! Map) continue;
        final fn = (c['function'] as Map?)?.cast<String, Object?>() ?? {};
        final name = fn['name'];
        if (name is! String) continue;
        calls.add(
          AiToolCall(
            id: (c['id'] as String?) ?? 'call_$i',
            name: name,
            arguments: decodeArguments(fn['arguments']),
          ),
        );
      }
    }
    final reasoning = message['reasoning_details'];
    return AiReply(
      text: _text(message['content']),
      toolCalls: calls,
      providerData: {
        if (reasoning is List && reasoning.isNotEmpty)
          'reasoning_details': reasoning,
      },
      finish: switch (choice['finish_reason']) {
        'stop' => AiFinish.stop,
        'tool_calls' || 'function_call' => AiFinish.toolCalls,
        'length' => AiFinish.length,
        _ => calls.isEmpty ? AiFinish.other : AiFinish.toolCalls,
      },
    );
  }

  /// Content is a string, null, or (some providers) a list of text parts.
  static String _text(Object? content) {
    if (content is String) return content;
    if (content is List) {
      return [
        for (final p in content)
          if (p is Map && p['text'] is String) p['text'] as String,
      ].join();
    }
    return '';
  }
}
