import 'package:salescheck_ai/salescheck_ai.dart';
import 'package:test/test.dart';

/// Answers with scripted replies and records every request.
class ScriptedModel implements AiChatModel {
  final List<AiReply> replies;
  final List<AiChatRequest> requests = [];
  ScriptedModel(this.replies);

  @override
  Future<AiReply> complete(AiChatRequest request) async {
    requests.add(request);
    if (replies.isEmpty) throw StateError('No more scripted replies');
    return replies.removeAt(0);
  }

  @override
  Future<List<String>> listModels() async => const [];
}

class DuesTool extends AiTool {
  int runs = 0;

  @override
  AiToolSpec get spec => const AiToolSpec(
    name: 'customer_dues',
    description: 'How much a customer owes.',
  );

  @override
  AiToolKind get kind => AiToolKind.read;

  @override
  Future<Object?> run(Map<String, Object?> args) async {
    runs++;
    if (args['name'] == 'Nobody') throw const AiToolError('No such customer.');
    return {'name': args['name'], 'due': 600};
  }
}

class AddSaleTool extends AiTool {
  final List<Map<String, Object?>> saved = [];

  @override
  AiToolSpec get spec =>
      const AiToolSpec(name: 'add_sale', description: 'Adds a sale.');

  @override
  AiToolKind get kind => AiToolKind.write;

  @override
  Future<AiPreview> preview(Map<String, Object?> args) async {
    if (args['total'] == null) throw const AiToolError('Total is missing.');
    return AiPreview(title: 'Add sale', rows: [('Total', '₹${args['total']}')]);
  }

  @override
  Future<Object?> run(Map<String, Object?> args) async {
    saved.add(args);
    return {'invoice': 'INV-0001'};
  }
}

/// A stock write whose preview shows the stock it will change, so an
/// earlier write in the same turn can change what it would do.
class StockTool extends AiTool {
  final Map<String, int> stock;
  final List<Map<String, Object?>> saved = [];
  StockTool(this.stock);

  @override
  AiToolSpec get spec =>
      const AiToolSpec(name: 'add_stock', description: 'Adds stock.');

  @override
  AiToolKind get kind => AiToolKind.write;

  @override
  Future<AiPreview> preview(Map<String, Object?> args) async {
    final name = args['name'] as String;
    final have = stock[name];
    if (have == null) throw AiToolError('No product $name.');
    final add = args['qty'] as int;
    return AiPreview(
      title: 'Add stock',
      rows: [(name, '$have → ${have + add}')],
    );
  }

  @override
  Future<Object?> run(Map<String, Object?> args) async {
    saved.add(args);
    final name = args['name'] as String;
    stock[name] = stock[name]! + (args['qty'] as int);
    return {'stock': stock[name]};
  }
}

AiReply calls(List<AiToolCall> c, {String text = ''}) =>
    AiReply(text: text, toolCalls: c, finish: AiFinish.toolCalls);

void main() {
  test('read tools run straight away and the answer comes back', () async {
    final dues = DuesTool();
    final model = ScriptedModel([
      calls([
        const AiToolCall(
          id: 'c1',
          name: 'customer_dues',
          arguments: {'name': 'Ritu'},
        ),
      ]),
      const AiReply(text: 'Ritu owes ₹600.'),
    ]);
    final engine = AiEngine(model: model, tools: [dues], system: 'sys');

    final turn = await engine.send('What does Ritu owe?');

    expect(turn.text, 'Ritu owes ₹600.');
    expect(turn.needsConfirmation, isFalse);
    expect(dues.runs, 1);
    expect(model.requests, hasLength(2));
    expect(model.requests.first.system, 'sys');
    expect(model.requests.first.tools.single.name, 'customer_dues');
    final toolMessage = model.requests.last.messages.last;
    expect(toolMessage.role, AiRole.tool);
    expect(toolMessage.toolCallId, 'c1');
    expect(toolMessage.result, {'name': 'Ritu', 'due': 600});
  });

  test('a write waits for confirmation and runs only when approved', () async {
    final add = AddSaleTool();
    final model = ScriptedModel([
      calls([
        const AiToolCall(
          id: 'w1',
          name: 'add_sale',
          arguments: {'total': 1350},
        ),
      ], text: 'Here is the sale.'),
      const AiReply(text: 'Saved as INV-0001.'),
    ]);
    final engine = AiEngine(model: model, tools: [add]);

    final turn = await engine.send('Sell 2 kurtas for 1350');
    expect(turn.needsConfirmation, isTrue);
    expect(turn.text, 'Here is the sale.');
    expect(turn.proposals.single.preview.title, 'Add sale');
    expect(turn.proposals.single.preview.rows.single, ('Total', '₹1350'));
    expect(add.saved, isEmpty);
    expect(() => engine.send('again'), throwsStateError);

    final done = await engine.approveAll();
    expect(add.saved, [
      {'total': 1350},
    ]);
    expect(done.text, 'Saved as INV-0001.');
    expect(model.requests.last.messages.last.result, {
      'status': 'done',
      'result': {'invoice': 'INV-0001'},
    });
    expect(engine.pending, isEmpty);
  });

  test('a declined write is reported as cancelled and never runs', () async {
    final add = AddSaleTool();
    final model = ScriptedModel([
      calls([
        const AiToolCall(id: 'w1', name: 'add_sale', arguments: {'total': 5}),
      ]),
      const AiReply(text: 'Okay, not saved.'),
    ]);
    final engine = AiEngine(model: model, tools: [add]);

    await engine.send('Sell');
    final turn = await engine.declineAll();

    expect(add.saved, isEmpty);
    expect(turn.text, 'Okay, not saved.');
    expect(
      (model.requests.last.messages.last.result as Map)['status'],
      'cancelled',
    );
  });

  test('only approved ids run when several writes are proposed', () async {
    final add = AddSaleTool();
    final model = ScriptedModel([
      calls([
        const AiToolCall(id: 'a', name: 'add_sale', arguments: {'total': 1}),
        const AiToolCall(id: 'b', name: 'add_sale', arguments: {'total': 2}),
      ]),
      const AiReply(text: 'Done.'),
    ]);
    final engine = AiEngine(model: model, tools: [add]);

    final turn = await engine.send('Two sales');
    expect(turn.proposals.map((p) => p.call.id), ['a', 'b']);
    await engine.resolve({'b'});

    expect(add.saved, [
      {'total': 2},
    ]);
  });

  group('confirmed writes match the preview', () {
    Map<String?, Object?> results(ScriptedModel model) => {
      for (final m in model.requests.last.messages)
        if (m.role == AiRole.tool) m.toolCallId: m.result,
    };

    test('a write whose preview changed before Confirm does not run', () async {
      final tool = StockTool({'Rice': 2});
      final model = ScriptedModel([
        calls([
          const AiToolCall(
            id: 'w',
            name: 'add_stock',
            arguments: {'name': 'Rice', 'qty': 10},
          ),
        ]),
        const AiReply(text: 'Let me check again.'),
      ]);
      final engine = AiEngine(model: model, tools: [tool]);

      final turn = await engine.send('Add 10 rice');
      expect(turn.proposals.single.preview.rows.single, ('Rice', '2 → 12'));
      tool.stock['Rice'] = 5; // Changed elsewhere while the card was open.
      await engine.approveAll();

      expect(tool.saved, isEmpty);
      expect(tool.stock['Rice'], 5);
      expect(results(model)['w'], AiEngine.changedResult);
    });

    test('an earlier write that changes a later one stops the later one, '
        'not the earlier', () async {
      final tool = StockTool({'Rice': 2});
      final model = ScriptedModel([
        calls([
          const AiToolCall(
            id: 'a',
            name: 'add_stock',
            arguments: {'name': 'Rice', 'qty': 10},
          ),
          const AiToolCall(
            id: 'b',
            name: 'add_stock',
            arguments: {'name': 'Rice', 'qty': 3},
          ),
        ]),
        const AiReply(text: 'One saved.'),
      ]);
      final engine = AiEngine(model: model, tools: [tool]);

      final turn = await engine.send('Add rice twice');
      expect(turn.proposals.map((p) => p.preview.rows.single.$2), [
        '2 → 12',
        '2 → 5',
      ]);
      await engine.approveAll();

      expect(tool.saved, [
        {'name': 'Rice', 'qty': 10},
      ]);
      expect(tool.stock['Rice'], 12);
      final r = results(model);
      expect(r['a'], {
        'status': 'done',
        'result': {'stock': 12},
      });
      expect(r['b'], AiEngine.changedResult);
    });

    test('writes that do not affect each other all run', () async {
      final tool = StockTool({'Rice': 2, 'Dal': 1});
      final model = ScriptedModel([
        calls([
          const AiToolCall(
            id: 'a',
            name: 'add_stock',
            arguments: {'name': 'Rice', 'qty': 10},
          ),
          const AiToolCall(
            id: 'b',
            name: 'add_stock',
            arguments: {'name': 'Dal', 'qty': 4},
          ),
        ]),
        const AiReply(text: 'Both saved.'),
      ]);
      final engine = AiEngine(model: model, tools: [tool]);

      await engine.send('Add rice and dal');
      await engine.approveAll();

      expect(tool.stock, {'Rice': 12, 'Dal': 5});
      final r = results(model);
      expect((r['a'] as Map)['status'], 'done');
      expect((r['b'] as Map)['status'], 'done');
    });

    test(
      'a preview that now fails is reported and the write does not run',
      () async {
        final tool = StockTool({'Rice': 2});
        final model = ScriptedModel([
          calls([
            const AiToolCall(
              id: 'w',
              name: 'add_stock',
              arguments: {'name': 'Rice', 'qty': 10},
            ),
          ]),
          const AiReply(text: 'Rice is gone.'),
        ]);
        final engine = AiEngine(model: model, tools: [tool]);

        await engine.send('Add 10 rice');
        tool.stock.remove('Rice');
        await engine.approveAll();

        expect(tool.saved, isEmpty);
        expect(results(model)['w'], {'error': 'No product Rice.'});
      },
    );

    test('AiPreview compares by title, rows and warning', () {
      const a = AiPreview(title: 'T', rows: [('A', '1')], warning: 'w');
      expect(a, const AiPreview(title: 'T', rows: [('A', '1')], warning: 'w'));
      expect(
        a.hashCode,
        const AiPreview(title: 'T', rows: [('A', '1')], warning: 'w').hashCode,
      );
      expect(
        a,
        isNot(const AiPreview(title: 'U', rows: [('A', '1')], warning: 'w')),
      );
      expect(
        a,
        isNot(const AiPreview(title: 'T', rows: [('A', '2')], warning: 'w')),
      );
      expect(a, isNot(const AiPreview(title: 'T', rows: [('A', '1')])));
      expect(a, isNot(const AiPreview(title: 'T', warning: 'w')));
      expect(AiPreview.fromJson(a.toJson()), a);
    });
  });

  test(
    'tool errors, bad previews and unknown tools go back to the model',
    () async {
      final dues = DuesTool();
      final add = AddSaleTool();
      final model = ScriptedModel([
        calls([
          const AiToolCall(
            id: 'r',
            name: 'customer_dues',
            arguments: {'name': 'Nobody'},
          ),
          const AiToolCall(id: 'w', name: 'add_sale', arguments: {}),
          const AiToolCall(id: 'u', name: 'drop_tables'),
        ]),
        const AiReply(text: 'I could not do that.'),
      ]);
      final engine = AiEngine(model: model, tools: [dues, add]);

      final turn = await engine.send('Do things');

      expect(turn.needsConfirmation, isFalse);
      expect(turn.text, 'I could not do that.');
      final results = {
        for (final m in model.requests.last.messages)
          if (m.role == AiRole.tool) m.toolCallId: m.result,
      };
      expect(results['r'], {'error': 'No such customer.'});
      expect(results['w'], {'error': 'Total is missing.'});
      expect((results['u'] as Map)['error'], contains('Unknown tool'));
      expect(add.saved, isEmpty);
    },
  );

  test('stops after maxSteps tool rounds', () async {
    final model = ScriptedModel([
      for (var i = 0; i < 5; i++)
        calls([
          AiToolCall(
            id: 'c$i',
            name: 'customer_dues',
            arguments: {'name': 'Ritu'},
          ),
        ]),
    ]);
    final engine = AiEngine(model: model, tools: [DuesTool()], maxSteps: 3);

    final turn = await engine.send('loop');
    expect(turn.stoppedEarly, isTrue);
    expect(model.requests, hasLength(3));
  });

  test('retry re-runs after a failed request', () async {
    var fail = true;
    final model = _FlakyModel(() {
      if (fail) {
        fail = false;
        throw const AiException(AiErrorKind.network, 'offline');
      }
      return const AiReply(text: 'Back online.');
    });
    final engine = AiEngine(model: model);

    await expectLater(engine.send('hi'), throwsA(isA<AiException>()));
    final turn = await engine.retry();
    expect(turn.text, 'Back online.');
    expect(() => engine.retry(), throwsStateError);

    engine.reset();
    expect(engine.history, isEmpty);
  });

  group('selectTools', () {
    test('only the chosen specs are sent, in registration order', () async {
      final dues = DuesTool();
      final sale = AddSaleTool();
      final model = ScriptedModel([const AiReply(text: 'Hi')]);
      final seen = <List<AiMessage>>[];
      final engine = AiEngine(
        model: model,
        tools: [dues, sale],
        selectTools: (history, tools) {
          seen.add(history);
          expect(tools.map((t) => t.name), ['customer_dues', 'add_sale']);
          // Returned out of order, with a duplicate and an unknown tool.
          return [sale, _Named('not_registered'), sale];
        },
      );
      await engine.send('hello');
      expect(model.requests.single.tools.map((t) => t.name), ['add_sale']);
      expect(seen.single.single.text, 'hello');
      expect(
        () => seen.single.add(const AiMessage.user('x')),
        throwsUnsupportedError,
      );
    });

    test('a tool that was not offered still runs when called', () async {
      final dues = DuesTool();
      final model = ScriptedModel([
        calls([
          const AiToolCall(
            id: 'c1',
            name: 'customer_dues',
            arguments: {'name': 'Ritu'},
          ),
        ]),
        const AiReply(text: 'Ritu owes ₹600.'),
      ]);
      final engine = AiEngine(
        model: model,
        tools: [dues],
        selectTools: (_, _) => const [],
      );
      final turn = await engine.send('Ritu?');
      expect(turn.text, 'Ritu owes ₹600.');
      expect(dues.runs, 1);
      expect(model.requests.first.tools, isEmpty);
    });

    test(
      'a write that was not offered is still previewed and confirmed',
      () async {
        final sale = AddSaleTool();
        final model = ScriptedModel([
          calls([
            const AiToolCall(
              id: 'w1',
              name: 'add_sale',
              arguments: {'total': 500},
            ),
          ]),
          const AiReply(text: 'Saved.'),
        ]);
        final engine = AiEngine(
          model: model,
          tools: [sale],
          selectTools: (_, _) => const [],
        );
        final turn = await engine.send('Sold for 500');
        expect(turn.proposals.single.preview.title, 'Add sale');
        await engine.approveAll();
        expect(sale.saved.single['total'], 500);
      },
    );

    test('runs on every step and sees the newest history', () async {
      final dues = DuesTool();
      final sale = AddSaleTool();
      final model = ScriptedModel([
        calls([
          const AiToolCall(
            id: 'c1',
            name: 'customer_dues',
            arguments: {'name': 'Ritu'},
          ),
        ]),
        const AiReply(text: 'Done.'),
      ]);
      final engine = AiEngine(
        model: model,
        tools: [dues, sale],
        // Offer add_sale once customer_dues has answered.
        selectTools: (history, tools) => [
          dues,
          if (history.any((m) => m.toolName == 'customer_dues')) sale,
        ],
      );
      await engine.send('Ritu?');
      expect(model.requests[0].tools.map((t) => t.name), ['customer_dues']);
      expect(model.requests[1].tools.map((t) => t.name), [
        'customer_dues',
        'add_sale',
      ]);
    });

    test('a failing selector offers every tool', () async {
      final model = ScriptedModel([const AiReply(text: 'Hi')]);
      final engine = AiEngine(
        model: model,
        tools: [DuesTool(), AddSaleTool()],
        selectTools: (_, _) => throw StateError('boom'),
      );
      await engine.send('hello');
      expect(model.requests.single.tools.map((t) => t.name), [
        'customer_dues',
        'add_sale',
      ]);
    });

    test('without a selector every tool is offered', () async {
      final model = ScriptedModel([const AiReply(text: 'Hi')]);
      final engine = AiEngine(model: model, tools: [DuesTool(), AddSaleTool()]);
      await engine.send('hello');
      expect(model.requests.single.tools, hasLength(2));
    });
  });
}

class _Named extends AiTool {
  final String id;
  _Named(this.id);

  @override
  AiToolSpec get spec => AiToolSpec(name: id, description: id);

  @override
  AiToolKind get kind => AiToolKind.read;

  @override
  Future<Object?> run(Map<String, Object?> args) async => null;
}

class _FlakyModel implements AiChatModel {
  final AiReply Function() answer;
  _FlakyModel(this.answer);

  @override
  Future<AiReply> complete(AiChatRequest request) async => answer();

  @override
  Future<List<String>> listModels() async => const [];
}
