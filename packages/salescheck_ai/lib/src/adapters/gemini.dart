import 'package:dio/dio.dart';

import '../chat_model.dart';
import '../errors.dart';
import '../messages.dart';
import 'http.dart';

/// Google's Gemini API (`generateContent`).
class GeminiModel implements AiChatModel {
  /// Ids made up for function calls that Gemini sent without one.
  static const generatedIdPrefix = 'gemini_call_';

  final Dio dio;

  /// Up to and including the version, e.g.
  /// `https://generativelanguage.googleapis.com/v1beta`.
  final String baseUrl;
  final String model;
  final String apiKey;

  GeminiModel({
    required this.baseUrl,
    required this.model,
    required this.apiKey,
    Dio? dio,
  }) : dio = dio ?? createAiDio();

  Map<String, String> get _headers => {'x-goog-api-key': apiKey};

  String get _modelPath =>
      model.startsWith('models/') ? model : 'models/$model';

  @override
  Future<AiReply> complete(AiChatRequest request) async {
    final declarations = [
      for (final t in request.tools)
        {
          'name': t.name,
          'description': t.description,
          // Gemini rejects an object schema with no properties.
          if (_hasProperties(t.parameters)) 'parameters': t.parameters,
        },
    ];
    final body = <String, Object?>{
      if (request.system != null && request.system!.isNotEmpty)
        'systemInstruction': {
          'parts': [
            {'text': request.system},
          ],
        },
      'contents': encodeContents(request.messages),
      if (declarations.isNotEmpty)
        'tools': [
          {'functionDeclarations': declarations},
        ],
      'generationConfig': {
        'maxOutputTokens': request.maxTokens,
        if (request.temperature != null) 'temperature': request.temperature,
      },
    };
    final json = await postJson(
      dio,
      joinUrl(baseUrl, '/$_modelPath:generateContent'),
      body: body,
      headers: _headers,
    );
    return decodeReply(json);
  }

  @override
  Future<List<String>> listModels() async {
    final json = await getJson(
      dio,
      joinUrl(baseUrl, '/models?pageSize=200'),
      headers: _headers,
    );
    final models = json['models'];
    if (models is! List) return const [];
    return [
      for (final m in models)
        if (m is Map &&
            m['name'] is String &&
            (m['supportedGenerationMethods'] as List?)?.contains(
                  'generateContent',
                ) !=
                false)
          (m['name'] as String).replaceFirst('models/', ''),
    ]..sort();
  }

  static bool _hasProperties(Map<String, Object?> schema) {
    final props = schema['properties'];
    return props is Map && props.isNotEmpty;
  }

  /// Gemini turns are `user` and `model`; function results go back in a
  /// user turn as `functionResponse` parts. Neighbouring messages of the
  /// same side are merged.
  static List<Map<String, Object?>> encodeContents(List<AiMessage> messages) {
    final out = <Map<String, Object?>>[];
    void push(String role, List<Map<String, Object?>> parts) {
      if (parts.isEmpty) return;
      if (out.isNotEmpty && out.last['role'] == role) {
        (out.last['parts'] as List<Map<String, Object?>>).addAll(parts);
      } else {
        out.add({'role': role, 'parts': parts});
      }
    }

    for (final m in messages) {
      switch (m.role) {
        case AiRole.user:
          push('user', [
            {'text': m.text},
          ]);
        case AiRole.assistant:
          push('model', [
            if (m.text.isNotEmpty) {'text': m.text},
            for (final c in m.toolCalls)
              {
                'functionCall': {'name': c.name, 'args': c.arguments},
                // Thinking models need their signature sent back.
                ...c.providerData,
              },
          ]);
        case AiRole.tool:
          final result = m.result;
          push('user', [
            {
              'functionResponse': {
                // Echo Gemini's own call id; ours (generated) stay local.
                if (m.toolCallId != null &&
                    !m.toolCallId!.startsWith(generatedIdPrefix))
                  'id': m.toolCallId,
                'name': m.toolName,
                // The response must be an object.
                'response': result is Map ? result : {'result': result},
              },
            },
          ]);
      }
    }
    return out;
  }

  static AiReply decodeReply(Map<String, Object?> json) {
    final candidates = json['candidates'];
    if (candidates is! List || candidates.isEmpty || candidates.first is! Map) {
      final blocked = (json['promptFeedback'] as Map?)?['blockReason'];
      throw AiException(
        AiErrorKind.badResponse,
        blocked != null
            ? 'The provider blocked this request ($blocked).'
            : 'The provider sent no answer.',
      );
    }
    final candidate = (candidates.first as Map).cast<String, Object?>();
    final parts = (candidate['content'] as Map?)?['parts'];
    final text = StringBuffer();
    final calls = <AiToolCall>[];
    if (parts is List) {
      for (final part in parts) {
        if (part is! Map) continue;
        if (part['thought'] == true) continue;
        if (part['text'] is String) text.write(part['text']);
        final fn = part['functionCall'];
        if (fn is Map && fn['name'] is String) {
          calls.add(
            AiToolCall(
              id: (fn['id'] as String?) ?? '$generatedIdPrefix${calls.length}',
              name: fn['name'] as String,
              arguments: decodeArguments(fn['args']),
              providerData: {
                if (part['thoughtSignature'] != null)
                  'thoughtSignature': part['thoughtSignature'],
              },
            ),
          );
        }
      }
    }
    return AiReply(
      text: text.toString(),
      toolCalls: calls,
      finish: calls.isNotEmpty
          ? AiFinish.toolCalls
          : switch (candidate['finishReason']) {
              'STOP' => AiFinish.stop,
              'MAX_TOKENS' => AiFinish.length,
              _ => AiFinish.other,
            },
    );
  }
}
