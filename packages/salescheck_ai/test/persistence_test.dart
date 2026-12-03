import 'dart:convert';

import 'package:salescheck_ai/salescheck_ai.dart';
import 'package:test/test.dart';

import 'engine_test.dart' show ScriptedModel, AddSaleTool;

void main() {
  test('messages survive a JSON round trip', () {
    const history = [
      AiMessage.user('रितु को 2 कुर्ता, ₹1350'),
      AiMessage.assistant(
        text: 'Checking',
        toolCalls: [
          AiToolCall(
            id: 'c1',
            name: 'find_customer',
            arguments: {'query': 'Ritu'},
            providerData: {'thoughtSignature': 'sig'},
          ),
        ],
        providerData: {
          'reasoning_details': [
            {'type': 'reasoning.encrypted', 'data': 'x'},
          ],
        },
      ),
      AiMessage.toolResult(
        toolCallId: 'c1',
        toolName: 'find_customer',
        result: [
          {'id': 3, 'name': 'Ritu'},
        ],
      ),
      AiMessage.assistant(text: 'Found Ritu.'),
    ];
    final json = jsonDecode(jsonEncode([for (final m in history) m.toJson()]));
    final back = [for (final m in json as List) AiMessage.fromJson(m)!];

    expect(back, hasLength(4));
    expect(back[0].role, AiRole.user);
    expect(back[0].text, 'रितु को 2 कुर्ता, ₹1350');
    final call = back[1].toolCalls.single;
    expect(call.id, 'c1');
    expect(call.arguments, {'query': 'Ritu'});
    expect(call.providerData, {'thoughtSignature': 'sig'});
    expect(back[1].providerData['reasoning_details'], isA<List>());
    expect(back[2].role, AiRole.tool);
    expect(back[2].toolCallId, 'c1');
    expect(back[2].result, [
      {'id': 3, 'name': 'Ritu'},
    ]);
    expect(AiMessage.fromJson({'role': 'future'}), isNull);
    expect(AiMessage.fromJson('junk'), isNull);
  });

  test('previews survive a JSON round trip', () {
    const preview = AiPreview(
      title: 'Add sale',
      rows: [('Total', '₹1,350'), ('Customer', 'Ritu')],
      warning: 'Kurta set: only 2 left',
    );
    final back = AiPreview.fromJson(
      (jsonDecode(jsonEncode(preview.toJson())) as Map).cast(),
    );
    expect(back.title, 'Add sale');
    expect(back.rows, [('Total', '₹1,350'), ('Customer', 'Ritu')]);
    expect(back.warning, 'Kurta set: only 2 left');
  });

  test('a restored conversation expires undecided changes', () async {
    final add = AddSaleTool();
    final first = AiEngine(
      model: ScriptedModel([
        const AiReply(
          toolCalls: [
            AiToolCall(id: 'w1', name: 'add_sale', arguments: {'total': 9}),
          ],
          finish: AiFinish.toolCalls,
        ),
      ]),
      tools: [add],
    );
    final turn = await first.send('Sell it');
    expect(turn.needsConfirmation, isTrue);

    // The app closes; the saved history ends on the unanswered call.
    final saved = [for (final m in first.history) m.toJson()];
    final model = ScriptedModel([const AiReply(text: 'Okay.')]);
    final resumed = AiEngine(
      model: model,
      tools: [add],
      history: [for (final j in saved) AiMessage.fromJson(j)!],
    );

    expect(resumed.pending, isEmpty);
    final last = resumed.history.last;
    expect(last.role, AiRole.tool);
    expect(last.toolCallId, 'w1');
    expect(last.result, AiEngine.expiredResult);

    // The conversation continues and nothing was written.
    await resumed.send('Never mind');
    expect(add.saved, isEmpty);
    expect(model.requests.single.messages, hasLength(saved.length + 2));
  });

  test('a finished conversation is restored as is', () {
    final engine = AiEngine(
      model: ScriptedModel([]),
      history: const [
        AiMessage.user('hi'),
        AiMessage.assistant(text: 'hello'),
      ],
    );
    expect(engine.history, hasLength(2));
  });
}
