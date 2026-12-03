import 'package:salescheck_ai/salescheck_ai.dart';
import 'package:test/test.dart';

import 'support/fake_http.dart';

const _tool = AiToolSpec(
  name: 'customer_dues',
  description: 'How much a customer owes.',
  parameters: {
    'type': 'object',
    'properties': {
      'name': {'type': 'string'},
    },
    'required': ['name'],
  },
);

void main() {
  test('sends OpenAI chat format with tools and tool results', () async {
    final http = FakeHttp.reply({
      'choices': [
        {
          'finish_reason': 'stop',
          'message': {'role': 'assistant', 'content': 'Ritu owes ₹600.'},
        },
      ],
    });
    final model = OpenAiCompatibleModel(
      baseUrl: 'https://openrouter.ai/api/v1/',
      model: 'some/model',
      apiKey: 'sk-test',
      dio: http.dio,
    );

    final reply = await model.complete(
      const AiChatRequest(
        system: 'Be brief.',
        messages: [
          AiMessage.user('How much does Ritu owe?'),
          AiMessage.assistant(
            toolCalls: [
              AiToolCall(
                id: 'c1',
                name: 'customer_dues',
                arguments: {'name': 'Ritu'},
              ),
            ],
          ),
          AiMessage.toolResult(
            toolCallId: 'c1',
            toolName: 'customer_dues',
            result: {'due': 600},
          ),
        ],
        tools: [_tool],
        maxTokens: 300,
      ),
    );

    expect(reply.text, 'Ritu owes ₹600.');
    expect(reply.finish, AiFinish.stop);
    expect(
      http.last.uri.toString(),
      'https://openrouter.ai/api/v1/chat/completions',
    );
    expect(http.last.headers['Authorization'], 'Bearer sk-test');

    final body = http.lastBody;
    expect(body['model'], 'some/model');
    expect(body['max_tokens'], 300);
    expect(body['tool_choice'], 'auto');
    final messages = body['messages'] as List;
    expect(messages[0], {'role': 'system', 'content': 'Be brief.'});
    expect(messages[1], {'role': 'user', 'content': 'How much does Ritu owe?'});
    final assistant = messages[2] as Map;
    expect(assistant['content'], isNull);
    expect((assistant['tool_calls'] as List).single, {
      'id': 'c1',
      'type': 'function',
      'function': {'name': 'customer_dues', 'arguments': '{"name":"Ritu"}'},
    });
    expect(messages[3], {
      'role': 'tool',
      'tool_call_id': 'c1',
      'content': '{"due":600}',
    });
    final tool = (body['tools'] as List).single as Map;
    expect(tool['type'], 'function');
    expect((tool['function'] as Map)['name'], 'customer_dues');
  });

  test('reads tool calls, including bad JSON arguments', () async {
    final http = FakeHttp.reply({
      'choices': [
        {
          'finish_reason': 'tool_calls',
          'message': {
            'content': null,
            'tool_calls': [
              {
                'id': 'call_a',
                'type': 'function',
                'function': {
                  'name': 'customer_dues',
                  'arguments': '{"name":"Ritu"}',
                },
              },
              {
                'id': 'call_b',
                'type': 'function',
                'function': {'name': 'customer_dues', 'arguments': '{oops'},
              },
            ],
          },
        },
      ],
    });
    final reply = await OpenAiCompatibleModel(
      baseUrl: 'https://api.x.ai/v1',
      model: 'grok',
      apiKey: 'k',
      dio: http.dio,
    ).complete(const AiChatRequest(messages: [AiMessage.user('hi')]));

    expect(reply.finish, AiFinish.toolCalls);
    expect(reply.toolCalls, hasLength(2));
    expect(reply.toolCalls.first.id, 'call_a');
    expect(reply.toolCalls.first.arguments, {'name': 'Ritu'});
    expect(reply.toolCalls.last.arguments, {'_invalidArguments': '{oops'});
    expect(http.lastBody.containsKey('tools'), isFalse);
  });

  test('OpenAI itself gets max_completion_tokens', () async {
    final http = FakeHttp.reply({
      'choices': [
        {
          'message': {'content': 'ok'},
          'finish_reason': 'stop',
        },
      ],
    });
    final model = buildChatModel(
      const AiProviderConfig(
        id: 'p1',
        kind: AiProviderKind.openai,
        name: 'OpenAI',
        baseUrl: 'https://api.openai.com/v1',
        model: 'm',
      ),
      apiKey: 'k',
      dio: http.dio,
    );
    await model.complete(
      const AiChatRequest(messages: [AiMessage.user('hi')], maxTokens: 50),
    );
    expect(http.lastBody['max_completion_tokens'], 50);
    expect(http.lastBody.containsKey('max_tokens'), isFalse);
  });

  test('maps HTTP errors to error kinds with the provider message', () async {
    Future<AiException> errorFor(int status) async {
      final http = FakeHttp.reply({
        'error': {'message': 'nope $status'},
      }, status: status);
      try {
        await OpenAiCompatibleModel(
          baseUrl: 'https://x.test/v1',
          model: 'm',
          apiKey: 'k',
          dio: http.dio,
        ).complete(const AiChatRequest(messages: [AiMessage.user('hi')]));
      } on AiException catch (e) {
        return e;
      }
      fail('expected an AiException');
    }

    final auth = await errorFor(401);
    expect(auth.kind, AiErrorKind.auth);
    expect(auth.message, 'nope 401');
    expect((await errorFor(429)).kind, AiErrorKind.rateLimit);
    expect((await errorFor(402)).kind, AiErrorKind.rateLimit);
    expect((await errorFor(404)).kind, AiErrorKind.model);
    expect((await errorFor(500)).kind, AiErrorKind.provider);
  });

  test(
    'keeps the error code and Retry-After from a rate limit',
    () async {
      final http = FakeHttp.reply(
        {
          'error': {
            'message': 'Rate limit reached',
            'code': 'rate_limit_exceeded',
          },
        },
        status: 429,
        headers: {'retry-after': '3600'},
      );
      try {
        await OpenAiCompatibleModel(
          baseUrl: 'https://x.test/v1',
          model: 'm',
          apiKey: 'k',
          dio: http.dio,
        ).complete(const AiChatRequest(messages: [AiMessage.user('hi')]));
        fail('expected an AiException');
      } on AiException catch (e) {
        expect(e.kind, AiErrorKind.rateLimit);
        expect(e.code, 'rate_limit_exceeded');
        expect(e.retryAfter, const Duration(hours: 1));
      }
    },
  );

  test('lists models sorted', () async {
    final http = FakeHttp.reply({
      'data': [
        {'id': 'b-model'},
        {'id': 'a-model'},
      ],
    });
    final models = await OpenAiCompatibleModel(
      baseUrl: 'https://x.test/v1',
      model: 'm',
      apiKey: 'k',
      dio: http.dio,
    ).listModels();
    expect(models, ['a-model', 'b-model']);
    expect(http.last.uri.toString(), 'https://x.test/v1/models');
  });

  test('a reply with no choices is a bad response', () async {
    final http = FakeHttp.reply({'choices': []});
    expect(
      OpenAiCompatibleModel(
        baseUrl: 'https://x.test/v1',
        model: 'm',
        dio: http.dio,
      ).complete(const AiChatRequest(messages: [AiMessage.user('hi')])),
      throwsA(
        isA<AiException>().having(
          (e) => e.kind,
          'kind',
          AiErrorKind.badResponse,
        ),
      ),
    );
  });

  test('keeps OpenRouter reasoning_details and sends them back', () async {
    final http = FakeHttp.reply({
      'choices': [
        {
          'finish_reason': 'tool_calls',
          'message': {
            'content': null,
            'reasoning_details': [
              {'type': 'reasoning.encrypted', 'data': 'abc'},
            ],
            'tool_calls': [
              {
                'id': 'c1',
                'type': 'function',
                'function': {'name': 'dues', 'arguments': '{}'},
              },
            ],
          },
        },
      ],
    });
    final model = OpenAiCompatibleModel(
      baseUrl: 'https://openrouter.ai/api/v1',
      model: 'm',
      apiKey: 'k',
      dio: http.dio,
    );
    final reply = await model.complete(
      const AiChatRequest(messages: [AiMessage.user('hi')]),
    );
    expect(reply.providerData['reasoning_details'], isA<List>());

    await model.complete(
      AiChatRequest(
        messages: [
          const AiMessage.user('hi'),
          reply.toMessage(),
          const AiMessage.toolResult(
            toolCallId: 'c1',
            toolName: 'dues',
            result: 1,
          ),
        ],
      ),
    );
    final assistant = (http.lastBody['messages'] as List)[1] as Map;
    expect(assistant['reasoning_details'], [
      {'type': 'reasoning.encrypted', 'data': 'abc'},
    ]);
  });
}
