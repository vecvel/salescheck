import 'package:salescheck_ai/salescheck_ai.dart';
import 'package:test/test.dart';

import 'support/fake_http.dart';

void main() {
  test('every kind has a preset', () {
    for (final kind in AiProviderKind.values) {
      expect(AiProviderPreset.of(kind).kind, kind);
    }
    expect(AiProviderPreset.of(AiProviderKind.claude).wire, AiWire.anthropic);
    expect(AiProviderPreset.of(AiProviderKind.gemini).wire, AiWire.gemini);
    expect(
      AiProviderPreset.of(AiProviderKind.grok).wire,
      AiWire.openAiCompatible,
    );
  });

  test('config round-trips through JSON without the key', () {
    const config = AiProviderConfig(
      id: 'abc',
      kind: AiProviderKind.custom,
      name: 'My server',
      baseUrl: 'https://llm.example.com/v1',
      model: 'local-model',
    );
    final json = config.toJson();
    expect(json.keys, isNot(contains('apiKey')));
    final back = AiProviderConfig.fromJson(json)!;
    expect(back.id, 'abc');
    expect(back.kind, AiProviderKind.custom);
    expect(back.name, 'My server');
    expect(back.baseUrl, 'https://llm.example.com/v1');
    expect(back.model, 'local-model');

    expect(
      AiProviderConfig.fromJson({'id': 'x', 'kind': 'future_kind'}),
      isNull,
    );
    expect(AiProviderConfig.fromJson('junk'), isNull);
  });

  test('builds the right adapter per kind', () {
    AiChatModel build(AiProviderKind kind) => buildChatModel(
      AiProviderConfig(
        id: kind.name,
        kind: kind,
        name: kind.name,
        baseUrl: 'https://x.test',
        model: 'm',
      ),
      apiKey: 'k',
    );
    expect(build(AiProviderKind.claude), isA<AnthropicModel>());
    expect(build(AiProviderKind.gemini), isA<GeminiModel>());
    for (final kind in [
      AiProviderKind.openai,
      AiProviderKind.grok,
      AiProviderKind.openrouter,
      AiProviderKind.custom,
    ]) {
      expect(build(kind), isA<OpenAiCompatibleModel>(), reason: kind.name);
    }
  });

  test('missing key or endpoint is an argument error', () {
    const claude = AiProviderConfig(
      id: 'c',
      kind: AiProviderKind.claude,
      name: 'Claude',
      baseUrl: 'https://api.anthropic.com',
      model: 'm',
    );
    expect(() => buildChatModel(claude), throwsArgumentError);
    expect(() => buildChatModel(claude, apiKey: '  '), throwsArgumentError);
    expect(
      () => buildChatModel(claude.copyWith(baseUrl: ''), apiKey: 'k'),
      throwsArgumentError,
    );
  });

  test('connection test: ready, no tool calling, failed', () async {
    Future<AiConnectionResult> run(FakeHttp http) => testConnection(
      OpenAiCompatibleModel(
        baseUrl: 'https://x.test/v1',
        model: 'm',
        apiKey: 'k',
        dio: http.dio,
      ),
    );

    final ready = await run(
      FakeHttp.reply({
        'choices': [
          {
            'finish_reason': 'tool_calls',
            'message': {
              'tool_calls': [
                {
                  'id': 'p',
                  'function': {'name': 'ping', 'arguments': '{"ok":true}'},
                },
              ],
            },
          },
        ],
      }),
    );
    expect(ready.status, AiConnectionStatus.ready);
    expect(ready.isReady, isTrue);

    final textOnly = await run(
      FakeHttp.reply({
        'choices': [
          {
            'message': {'content': 'pong'},
            'finish_reason': 'stop',
          },
        ],
      }),
    );
    expect(textOnly.status, AiConnectionStatus.noToolCalling);

    final failed = await run(
      FakeHttp.reply({
        'error': {'message': 'Invalid key'},
      }, status: 401),
    );
    expect(failed.status, AiConnectionStatus.failed);
    expect(failed.error!.kind, AiErrorKind.auth);
  });
}
