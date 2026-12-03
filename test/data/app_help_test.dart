import 'package:flutter_test/flutter_test.dart';
import 'package:vecvel_daily_sales/data/ai/help/app_guide.dart';
import 'package:vecvel_daily_sales/data/ai/tools/help_tool.dart';

void main() {
  final index = AppHelpIndex(salescheckGuide);
  String? top(String q) {
    final found = index.search(q);
    return found.isEmpty ? null : found.first.id;
  }

  test('ids are unique and every article has steps', () {
    final ids = salescheckGuide.map((a) => a.id).toList();
    expect(ids.toSet(), hasLength(ids.length));
    for (final a in salescheckGuide) {
      expect(a.body.trim(), isNotEmpty, reason: a.id);
      expect(a.keywords, isNotEmpty, reason: a.id);
    }
  });

  test('every article is found by its own title', () {
    for (final a in salescheckGuide) {
      expect(index.search(a.title).map((x) => x.id), contains(a.id), reason: a.title);
    }
  });

  test('common questions find the right how-to', () {
    expect(top('how do I edit a sale'), 'sale-details');
    expect(top('delete sale'), 'sale-details');
    expect(top('receive payment'), 'receive-payment');
    expect(top('who owes me money'), 'dues');
    expect(top('change language to hindi'), 'language-currency');
    expect(top('backup to google drive'), 'backup');
    expect(top('low stock threshold'), 'stock-settings');
    expect(top('share invoice on whatsapp'), 'invoice');
    expect(top('udhaar'), 'pay-later');
    expect(top('record rent expense'), 'expenses');
    expect(top('add new customer'), 'add-customer');
    expect(top('scan barcode'), 'barcode');
  });

  test('questions outside the app find nothing', () {
    for (final q in ['cricket score', 'weather tomorrow', 'write a poem', 'python', '']) {
      expect(index.search(q), isEmpty, reason: q);
    }
  });

  test('the tool says when the guide has nothing', () async {
    final tool = AppHelpTool();
    expect(tool.name, 'app_help');
    final miss = await tool.run({'query': 'cricket score'}) as Map;
    expect(miss['found'], isFalse);
    final hit = await tool.run({'query': 'edit sale'}) as Map;
    expect(hit['found'], isTrue);
    expect((hit['articles'] as List).first['title'], 'See, edit or delete a sale');
  });
}
