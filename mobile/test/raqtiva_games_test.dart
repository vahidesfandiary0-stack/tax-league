import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tax_league/games/raqtiva_games.dart';

void main() {
  testWidgets('games hub lists the five planned standalone challenges',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(home: RaqtivaGamesPage()));

    expect(find.text('سرگرمی و چالش'), findsOneWidget);
    expect(find.text('کارآگاه مالیاتی'), findsOneWidget);
    expect(find.text('نبرد سرعتی'), findsOneWidget);
    expect(find.text('فرار از تله مالیاتی'), findsOneWidget);
    expect(find.text('درست یا نادرست'), findsOneWidget);
    expect(find.text('حراج دانش'), findsOneWidget);
    expect(find.text('در حال آماده‌سازی'), findsNWidgets(5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('games hub clearly separates game points from official league',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(home: RaqtivaGamesPage()));

    expect(
      find.textContaining('به XP، رتبه رسمی لیگ یا نتیجه آزمون شبانه'),
      findsOneWidget,
    );
    expect(
      find.textContaining('هیچ سؤال یا پاسخ حقوقی ساختگی نمایش داده نمی‌شود'),
      findsOneWidget,
    );
  });
}
