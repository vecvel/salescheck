import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vecvel_daily_sales/core/theme/app_icons.dart';
import 'package:vecvel_daily_sales/presentation/common/update_prompt.dart';

void main() {
  Future<Future<bool?>> open(WidgetTester tester) async {
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      ),
    );
    final result = showUpdateSheet(
      context,
      icon: AppIcons.download,
      title: 'Update available',
      message: 'A new version of Salescheck is ready.',
      detail: 'Version 1.5.0',
      actionLabel: 'Update',
      laterLabel: 'Later',
    );
    await tester.pumpAndSettle();
    return result;
  }

  testWidgets('shows the title, message and version', (tester) async {
    await open(tester);
    expect(find.text('Update available'), findsOneWidget);
    expect(find.text('A new version of Salescheck is ready.'), findsOneWidget);
    expect(find.text('Version 1.5.0'), findsOneWidget);
  });

  testWidgets('Update answers true', (tester) async {
    final result = await open(tester);
    await tester.tap(find.byKey(const Key('update-sheet-action')));
    await tester.pumpAndSettle();
    expect(await result, isTrue);
  });

  testWidgets('Later answers false', (tester) async {
    final result = await open(tester);
    await tester.tap(find.byKey(const Key('update-sheet-later')));
    await tester.pumpAndSettle();
    expect(await result, isFalse);
  });
}
