import 'package:salescheck_ai/salescheck_ai.dart';
import 'package:test/test.dart';

import 'support/fake_http.dart';

void main() {
  test('sends generateContent format and keeps thought signatures', () async {
    final http = FakeHttp.reply({
      'candidates': [
        {
          'finishReason': 'STOP',
          'content': {
            'role': 'model',
            'parts': [
              {'text': 'thinking…', 'thought': true},
              {
                'functionCall': {
                  'name': 'add_sale',
                  'args': {'qty': 2},
                },
                'thoughtSignature': 'sig-1',
              },
            ],
          },
        },
      ],
    });
    final model = GeminiModel(
      baseUrl: 'https://generativelanguage.googleapis.com/v1beta',
      model: 'gemini-test',
      apiKey: 'g-key',
      dio: http.dio,
    );

    final reply = await model.complete(
      const AiChatRequest(
        system: 'Be brief.',
        messages: [
          AiMessage.user('Sell 2 kurtas'),
          AiMessage.assistant(
            text: 'Checking',
            toolCalls: [
              AiToolCall(
                id: 'gemini_call_0',
                name: 'find_product',
                arguments: {'q': 'kurta'},
                providerData: {'thoughtSignature': 'sig-0'},
              ),
            ],
          ),
          AiMessage.toolResult(
            toolCallId: 'gemini_call_0',
            toolName: 'find_product',
            result: [
              {'id': 1},
            ],
          ),
        ],
        tools: [
          AiToolSpec(name: 'no_args', description: 'No arguments.'),
          AiToolSpec(
            name: 'find_product',
            description: 'Find a product.',
            parameters: {
              'type': 'object',
              'properties': {
                'q': {'type': 'string'},
              },
            },
          ),
        ],
      ),
    );

    expect(
      http.last.uri.toString(),
      'https://generativelanguage.googleapis.com/v1beta/models/gemini-test:generateContent',
    );
    expect(http.last.headers['x-goog-api-key'], 'g-key');

    final body = http.lastBody;
    expect(((body['systemInstruction'] as Map)['parts'] as List).single, {
      'text': 'Be brief.',
    });
    final contents = body['contents'] as List;
    expect(contents.map((c) => (c as Map)['role']), ['user', 'model', 'user']);
    final modelParts = (contents[1] as Map)['parts'] as List;
    expect(modelParts[0], {'text': 'Checking'});
    expect(modelParts[1], {
      'functionCall': {
        'name': 'find_product',
        'args': {'q': 'kurta'},
      },
      'thoughtSignature': 'sig-0',
    });
    final response = ((contents[2] as Map)['parts'] as List).single as Map;
    // A generated id is not echoed; a list result is wrapped in an object.
    expect(response['functionResponse'], {
      'name': 'find_product',
      'response': {
        'result': [
          {'id': 1},
        ],
      },
    });
    final declarations =
        ((body['tools'] as List).single as Map)['functionDeclarations'] as List;
    expect((declarations[0] as Map).containsKey('parameters'), isFalse);
    expect((declarations[1] as Map).containsKey('parameters'), isTrue);

    expect(reply.text, isEmpty); // the thought part is skipped
    expect(reply.finish, AiFinish.toolCalls);
    final call = reply.toolCalls.single;
    expect(call.id, startsWith(GeminiModel.generatedIdPrefix));
    expect(call.arguments, {'qty': 2});
    expect(call.providerData, {'thoughtSignature': 'sig-1'});
  });

  test('echoes Gemini call ids in function responses', () {
    final contents = GeminiModel.encodeContents(const [
      AiMessage.toolResult(toolCallId: 'abc', toolName: 't', result: {'ok': 1}),
    ]);
    final part = ((contents.single['parts'] as List).single as Map);
    expect(part['functionResponse'], {
      'id': 'abc',
      'name': 't',
      'response': {'ok': 1},
    });
  });

  test('a blocked prompt is a bad response with the reason', () async {
    final http = FakeHttp.reply({
      'promptFeedback': {'blockReason': 'SAFETY'},
    });
    expect(
      GeminiModel(
        baseUrl: 'https://g.test/v1beta',
        model: 'm',
        apiKey: 'k',
        dio: http.dio,
      ).complete(const AiChatRequest(messages: [AiMessage.user('hi')])),
      throwsA(
        isA<AiException>()
            .having((e) => e.kind, 'kind', AiErrorKind.badResponse)
            .having((e) => e.message, 'message', contains('SAFETY')),
      ),
    );
  });

  test('lists generateContent models without the models/ prefix', () async {
    final http = FakeHttp.reply({
      'models': [
        {
          'name': 'models/gemini-b',
          'supportedGenerationMethods': ['generateContent'],
        },
        {
          'name': 'models/embed',
          'supportedGenerationMethods': ['embedContent'],
        },
        {'name': 'models/gemini-a'},
      ],
    });
    final models = await GeminiModel(
      baseUrl: 'https://g.test/v1beta',
      model: 'm',
      apiKey: 'k',
      dio: http.dio,
    ).listModels();
    expect(models, ['gemini-a', 'gemini-b']);
  });
}
