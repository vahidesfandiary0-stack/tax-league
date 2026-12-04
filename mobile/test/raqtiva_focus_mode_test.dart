import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tax_league/main.dart' as app;

void main() {
  testWidgets(
    'focus mode keeps the competition field visible and interactive',
    (tester) async {
      var enteredCompetition = false;
      final competitionCard = Card(
        key: const ValueKey('raqtiva-competition-field-card'),
        child: InkWell(
          onTap: () => enteredCompetition = true,
          child: const Padding(
            padding: EdgeInsets.all(16),
            child: Text('میدان رقابت'),
          ),
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(
              children: app.raqtivaFocusModeCards(
                focusNotice: const Card(
                  child: Text('حالت تمرکز آزمون فعال است'),
                ),
                competitionCard: competitionCard,
              ),
            ),
          ),
        ),
      );

      expect(find.text('حالت تمرکز آزمون فعال است'), findsOneWidget);
      expect(find.byKey(const ValueKey('raqtiva-competition-field-card')),
          findsOneWidget);
      expect(find.text('میدان رقابت'), findsOneWidget);

      await tester.tap(find.text('میدان رقابت'));
      await tester.pump();

      expect(enteredCompetition, isTrue);
      expect(tester.takeException(), isNull);
    },
  );
}
