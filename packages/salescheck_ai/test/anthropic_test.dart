import 'package:salescheck_ai/salescheck_ai.dart';
import 'package:test/test.dart';

import 'support/fake_http.dart';

void main() {
  test('sends Messages API format; tool results go in a user turn', () async {
    final http = FakeHttp.reply({
      'stop_reason': 'tool_use',
      'content': [
        {'type': 'text', 'text': 'Let me check.'},
        {
          'type': 'tool_use',
          'id': 'toolu_1',
          'name': 'low_stock',
          'input': {'limit': 5},
        },
      ],
    });
    final model = AnthropicModel(
      baseUrl: 'https://api.anthropic.com',
      model: 'claude-test',
      apiKey: 'sk-ant',
      dio: http.dio,
    );

    final reply = await model.complete(
      const AiChatRequest(
        system: 'Be brief.',
        messages: [
          AiMessage.user('What is low?'),
          AiMessage.assistant(
            toolCalls: [
              AiToolCall(id: 'toolu_0', name: 'sales', arguments: {}),
              AiToolCall(id: 'toolu_9', name: 'dues', arguments: {}),
            ],
          ),
          AiMessage.toolResult(
            toolCallId: 'toolu_0',
            toolName: 'sales',
            result: [1],
          ),
          AiMessage.toolResult(
            toolCallId: 'toolu_9',
            toolName: 'dues',
            result: 'x',
          ),
          AiMessage.user('And stock?'),
        ],
        tools: [
          AiToolSpec(name: 'low_stock', description: 'Products low on stock.'),
        ],
      ),
    );

    expect(http.last.uri.toString(), 'https://api.anthropic.com/v1/messages');
    expect(http.last.headers['x-api-key'], 'sk-ant');
    expect(http.last.headers['anthropic-version'], AnthropicModel.apiVersion);

    final body = http.lastBody;
    expect(body['system'], 'Be brief.');
    expect(body['max_tokens'], 1024);
    final messages = body['messages'] as List;
    expect(messages.map((m) => (m as Map)['role']), [
      'user',
      'assistant',
      'user',
    ]);
    final toolTurn = (messages[2] as Map)['content'] as List;
    expect(toolTurn.map((b) => (b as Map)['type']), [
      'tool_result',
      'tool_result',
      'text',
    ]);
    expect((toolTurn.first as Map)['tool_use_id'], 'toolu_0');
    expect((toolTurn.first as Map)['content'], '[1]');
    final tool = (body['tools'] as List).single as Map;
    expect(tool['name'], 'low_stock');
    expect(tool['input_schema'], {'type': 'object', 'properties': {}});

    expect(reply.text, 'Let me check.');
    expect(reply.finish, AiFinish.toolCalls);
    expect(reply.toolCalls.single.id, 'toolu_1');
    expect(reply.toolCalls.single.arguments, {'limit': 5});
  });

  test('lists models', () async {
    final http = FakeHttp.reply({
      'data': [
        {'id': 'claude-a'},
      ],
    });
    final models = await AnthropicModel(
      baseUrl: 'https://api.anthropic.com/',
      model: 'm',
      apiKey: 'k',
      dio: http.dio,
    ).listModels();
    expect(models, ['claude-a']);
    expect(http.last.uri.path, '/v1/models');
  });
}
