import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tax_league/games/raqtiva_games.dart';

void main() {
  Future<dynamic> submitAnswer(String questionId, int optionId) async =>
      <String, dynamic>{
        'is_correct': true,
        'correct_option_id': optionId,
        'explanation': 'توضیح آزمایشی',
        'source_reference': 'ماده آزمایشی',
      };

  testWidgets('games hub lists three playable and two planned challenges',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaGamesPage(
        loadQuestions: () async => <dynamic>[],
        submitAnswer: submitAnswer,
      ),
    ));

    expect(find.text('سرگرمی و چالش'), findsOneWidget);
    expect(find.text('کارآگاه مالیاتی'), findsOneWidget);
    expect(find.text('نبرد سرعتی'), findsOneWidget);
    expect(find.text('فرار از تله مالیاتی'), findsOneWidget);
    expect(find.text('درست یا نادرست'), findsOneWidget);
    expect(find.text('حراج دانش'), findsOneWidget);
    expect(find.text('سودوکو مالیاتی'), findsOneWidget);
    expect(find.text('مرحله بعد'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('game hub handles an empty approved question batch safely',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaGamesPage(
        loadQuestions: () async => <dynamic>[],
        submitAnswer: submitAnswer,
      ),
    ));

    await tester.tap(find.text('کارآگاه مالیاتی'));
    await tester.pumpAndSettle();

    expect(find.textContaining('سؤال منتشرشده معتبری'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}


  testWidgets('tax sudoku opens from the games hub and shows its first level',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaGamesPage(
        loadQuestions: () async => <dynamic>[],
        submitAnswer: submitAnswer,
      ),
    ));

    await tester.tap(find.text('سودوکو مالیاتی'));
    await tester.pumpAndSettle();

    expect(find.text('سودوکو مالیاتی'), findsOneWidget);
    expect(find.textContaining('مرحله 1 از ۳'), findsOneWidget);
    expect(find.text('بررسی جدول'), findsOneWidget);
    expect(find.byKey(const ValueKey('sudoku-cell-1')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
