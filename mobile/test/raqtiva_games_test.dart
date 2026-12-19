import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tax_league/games/raqtiva_games.dart';

void main() {
  testWidgets('games hub lists three playable and two planned challenges',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaGamesPage(loadQuestions: () async => <dynamic>[]),
    ));

    expect(find.text('سرگرمی و چالش'), findsOneWidget);
    expect(find.text('کارآگاه مالیاتی'), findsOneWidget);
    expect(find.text('نبرد سرعتی'), findsOneWidget);
    expect(find.text('فرار از تله مالیاتی'), findsOneWidget);
    expect(find.text('درست یا نادرست'), findsOneWidget);
    expect(find.text('حراج دانش'), findsOneWidget);
    expect(find.text('مرحله بعد'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('game hub handles an empty approved question batch safely',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaGamesPage(loadQuestions: () async => <dynamic>[]),
    ));

    await tester.tap(find.text('کارآگاه مالیاتی'));
    await tester.pumpAndSettle();

    expect(find.textContaining('سؤال منتشرشده معتبری'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
