import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vecvel_daily_sales/core/theme/app_theme.dart';
import 'package:vecvel_daily_sales/presentation/common/bottom_dock.dart';

void main() {
  Future<ScrollController> pumpDock(WidgetTester tester, int rows) async {
    final scroll = ScrollController();
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.lightTheme,
      home: Scaffold(
        body: DockScope(
          child: Column(
            children: [
              Expanded(
                child: DockScrollArea(
                  child: ListView(
                    controller: scroll,
                    children: [
                      for (var i = 0; i < rows; i++)
                        SizedBox(height: 60, child: Text('Row $i')),
                    ],
                  ),
                ),
              ),
              const BottomDock(child: SizedBox(height: 48)),
            ],
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    return scroll;
  }

  double lineOpacity(WidgetTester tester) =>
      tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity;

  testWidgets('the line shows while there is more below, not at the end',
      (tester) async {
    final scroll = await pumpDock(tester, 40);
    expect(lineOpacity(tester), 1);

    scroll.jumpTo(scroll.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(lineOpacity(tester), 0);

    scroll.jumpTo(0);
    await tester.pumpAndSettle();
    expect(lineOpacity(tester), 1);
  });

  testWidgets('no line when everything fits', (tester) async {
    await pumpDock(tester, 2);
    expect(lineOpacity(tester), 0);
  });
}
