import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vecvel_daily_sales/core/theme/app_icons.dart';
import 'package:vecvel_daily_sales/core/theme/colors.dart';
import 'package:vecvel_daily_sales/presentation/common/page_header.dart';
import 'package:vecvel_daily_sales/presentation/common/split_pane.dart';

void main() {
  Future<void> pump(WidgetTester tester, Size size, Widget child) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(extensions: const [AppPalette.light]),
        home: Scaffold(body: child),
      ),
    );
    await tester.pumpAndSettle();
  }

  const placeholder = PanePlaceholder(
    icon: AppIcons.users,
    text: 'Select a customer',
  );

  testWidgets('phones and narrow screens show only the list', (tester) async {
    await pump(
      tester,
      const Size(400, 800),
      const SplitPane(list: Text('list'), detail: placeholder),
    );
    expect(find.text('list'), findsOneWidget);
    expect(find.text('Select a customer'), findsNothing);
  });

  testWidgets('wide screens show the list and a prompt until a pick', (
    tester,
  ) async {
    await pump(
      tester,
      const Size(1200, 800),
      const SplitPane(list: Text('list'), detail: placeholder),
    );
    expect(find.text('list'), findsOneWidget);
    expect(find.text('Select a customer'), findsOneWidget);
  });

  testWidgets('the detail lays out as a phone-sized window', (tester) async {
    late Size seen;
    late EdgeInsets padding;
    await pump(
      tester,
      const Size(1200, 800),
      SplitPane(
        list: const SizedBox(),
        detail: Builder(
          builder: (context) {
            seen = MediaQuery.sizeOf(context);
            padding = MediaQuery.paddingOf(context);
            return const SizedBox();
          },
        ),
      ),
    );
    expect(seen.width, lessThan(600));
    expect(seen.width, greaterThanOrEqualTo(400));
    expect(padding, EdgeInsets.zero);
  });

  testWidgets('a pane page has no back button until one is opened in it', (
    tester,
  ) async {
    await pump(
      tester,
      const Size(1200, 800),
      SplitPane(
        list: const SizedBox(),
        detail: PaneNavigator(
          root: Builder(
            builder: (context) => Column(
              children: [
                const PageHeader(title: 'Business', backKey: Key('back')),
                TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const Scaffold(
                        body: PageHeader(
                          title: 'Purchases',
                          backKey: Key('back'),
                        ),
                      ),
                    ),
                  ),
                  child: const Text('open'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    expect(find.byKey(const Key('back')), findsNothing);

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Purchases'), findsOneWidget);
    expect(find.byKey(const Key('back')), findsOneWidget);

    await tester.tap(find.byKey(const Key('back')));
    await tester.pumpAndSettle();
    expect(find.text('Purchases'), findsNothing);
    expect(find.text('Business'), findsOneWidget);
  });
}
