import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tax_league/main.dart';

void main() {
  testWidgets(
    'academy content composes inside the dashboard scroll view without a nested viewport',
    (tester) async {
      await tester.view.setPhysicalSize(const Size(390, 844));
      await tester.view.setDevicePixelRatio(1);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(
              children: [
                raqtivaAcademyContentLayout(
                  children: const [
                    Card(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('آزمایشگاه تحلیل اختصاصی'),
                      ),
                    ),
                    SizedBox(height: 900),
                  ],
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.text('آزمایشگاه تحلیل اختصاصی'), findsOneWidget);
      expect(find.byType(Column), findsOneWidget);
      expect(find.byType(Scrollable), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
