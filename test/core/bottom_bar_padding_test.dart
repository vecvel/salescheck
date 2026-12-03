import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vecvel_daily_sales/core/layout/adaptive.dart';

void main() {
  Future<double> paddingFor(
    WidgetTester tester, {
    required TargetPlatform platform,
    double inset = 0,
    double keyboard = 0,
    double min = 10,
  }) async {
    late double result;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: platform),
        home: MediaQuery(
          data: MediaQueryData(
            padding: EdgeInsets.only(bottom: inset),
            viewInsets: EdgeInsets.only(bottom: keyboard),
          ),
          child: Builder(
            builder: (context) {
              result = Adaptive.bottomBarPadding(context, min: min);
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    return result;
  }

  testWidgets('Android adds a gap above the navigation bar', (tester) async {
    // Gesture navigation, then three-button navigation.
    expect(await paddingFor(tester, platform: TargetPlatform.android, inset: 24), 32);
    expect(await paddingFor(tester, platform: TargetPlatform.android, inset: 48), 56);
  });

  testWidgets('iPhone sits on the home-indicator inset as before', (tester) async {
    expect(await paddingFor(tester, platform: TargetPlatform.iOS, inset: 34), 34);
  });

  testWidgets('no inset gets the minimum; the keyboard gets a small gap', (tester) async {
    expect(await paddingFor(tester, platform: TargetPlatform.android), 10);
    expect(await paddingFor(tester, platform: TargetPlatform.iOS, min: 12), 12);
    expect(
      await paddingFor(tester, platform: TargetPlatform.android, inset: 24, keyboard: 300),
      8,
    );
  });
}
