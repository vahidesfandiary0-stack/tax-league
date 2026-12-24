import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tax_league/games/raqtiva_games.dart';
import 'package:tax_league/games/tax_article_builder.dart';
import 'package:tax_league/games/tax_economy_city.dart';

Future<void> _ensureFinderVisible(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    // ListView children are lazy: scroll until an off-screen child is built.
    await tester.scrollUntilVisible(finder, 300);
  } else {
    await tester.ensureVisible(finder);
  }
  await tester.pump(const Duration(milliseconds: 250));
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await _ensureFinderVisible(tester, finder);
  await tester.tap(finder);
}


class _SimulatedApiConflict implements Exception {
  const _SimulatedApiConflict();
  int get statusCode => 409;
  @override
  String toString() => 'revision conflict';
}

void main() {
  Future<dynamic> submitAnswer(String questionId, int optionId) async =>
      <String, dynamic>{
        'is_correct': true,
        'correct_option_id': optionId,
        'explanation': 'توضیح آزمایشی',
        'source_reference': 'ماده آزمایشی',
      };

  testWidgets('games hub lists playable and planned challenges',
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
    expect(find.text('ماده را بساز'), findsOneWidget);
    expect(find.text('بلوک‌چین مالیاتی'), findsOneWidget);
    expect(find.text('مدیر مالیاتی'), findsOneWidget);
    expect(find.text('به‌زودی'), findsNWidgets(2));
    expect(find.byType(GridView), findsOneWidget);
    expect(find.text('قابل بازی'), findsNWidgets(8));
    expect(tester.takeException(), isNull);
  });

  testWidgets('tax sudoku opens from the games hub and shows its first level',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaGamesPage(
        loadQuestions: () async => <dynamic>[],
        submitAnswer: submitAnswer,
      ),
    ));

    final sudokuCard = find.ancestor(
      of: find.text('سودوکو مالیاتی'),
      matching: find.byType(InkWell),
    ).first;
    await tester.ensureVisible(sudokuCard);
    await tester.pumpAndSettle();
    await _tapVisible(tester, sudokuCard);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('بررسی جدول'));

    expect(find.text('سودوکو مفاهیم مالیاتی'), findsOneWidget);
    expect(find.textContaining('مرحله 1 از ۳'), findsOneWidget);
    expect(find.text('بررسی جدول'), findsOneWidget);
    expect(find.byKey(const ValueKey('sudoku-cell-1')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tax sudoku accepts a correct solution and unlocks next level',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaGamesPage(
        loadQuestions: () async => <dynamic>[],
        submitAnswer: submitAnswer,
      ),
    ));
    final sudokuCard = find.ancestor(
      of: find.text('سودوکو مالیاتی'),
      matching: find.byType(InkWell),
    ).first;
    await tester.ensureVisible(sudokuCard);
    await tester.pumpAndSettle();
    await _tapVisible(tester, sudokuCard);
    await tester.pumpAndSettle();

    const answers = <int, int>{
      1: 2,
      2: 3,
      4: 3,
      7: 2,
      9: 1,
      11: 3,
      12: 4,
      14: 2,
    };
    for (final entry in answers.entries) {
      final cell = find.byKey(ValueKey('sudoku-cell-${entry.key}'));
      final number = find.byKey(ValueKey('sudoku-term-${entry.value}'));
      await tester.ensureVisible(cell);
      await _tapVisible(tester, cell);
      await tester.pump();
      await tester.ensureVisible(number);
      await _tapVisible(tester, number);
      await tester.pump();
    }

    await tester.ensureVisible(find.text('بررسی جدول'));
    await _tapVisible(tester, find.text('بررسی جدول'));
    await tester.pumpAndSettle();

    expect(find.text('آفرین! جدول مفاهیم مالیاتی کامل شد.'), findsOneWidget);
    await _tapVisible(tester, find.text('مرحله بعد'));
    await tester.pumpAndSettle();
    expect(find.textContaining('مرحله 2 از ۳'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('matter challenge only loads questions with legal sources',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaGamesPage(
        loadQuestions: () async => <dynamic>[
          <String, dynamic>{
            'id': 'without-source',
            'prompt': 'سؤال بدون مستند',
            'options': <dynamic>[
              <String, dynamic>{'id': 1, 'text': 'گزینه الف'},
            ],
          },
          <String, dynamic>{
            'id': 'with-source',
            'prompt': 'سؤال مستند',
            'source_reference': 'ماده ۱ قانون نمونه',
            'options': <dynamic>[
              <String, dynamic>{'id': 2, 'text': 'گزینه ب'},
            ],
          },
        ],
        submitAnswer: submitAnswer,
      ),
    ));

    final matterCard = find.ancestor(
      of: find.text('چالش ماده‌محور مالیاتی'),
      matching: find.byType(InkWell),
    ).first;
    await tester.ensureVisible(matterCard);
    await tester.pumpAndSettle();
    await _tapVisible(tester, matterCard);
    await tester.pumpAndSettle();

    expect(find.text('سؤال مستند'), findsOneWidget);
    expect(find.text('سؤال بدون مستند'), findsNothing);
    await _tapVisible(tester, find.text('گزینه ب'));
    await tester.pumpAndSettle();
    expect(find.text('منبع: ماده آزمایشی'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });


  testWidgets('article builder puzzle locks correct pieces and shows legal source', (tester) async {
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MaterialApp(home: RaqtivaArticleBuilderPage()));
    expect(find.text('ماده را بساز'), findsOneWidget);

    for (final pair in <List<int>>[[2, 2], [0, 0], [1, 1]]) {
      final piece = find.byKey(ValueKey('article-piece-${pair[0]}'));
      final slot = find.byKey(ValueKey('article-slot-${pair[1]}'));

      await _tapVisible(tester, piece);
      await tester.pump();

      await _tapVisible(tester, slot);
      await tester.pumpAndSettle();
    }

    expect(find.text('پازل کامل شد! ماده را درست ساختی.'), findsOneWidget);
    expect(find.textContaining('مستند: قانون تسهیل تکالیف مؤدیان'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });


  testWidgets('tax block puzzle opens and displays an eight by eight board',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaGamesPage(
        loadQuestions: () async => <dynamic>[],
        submitAnswer: submitAnswer,
      ),
    ));
    final card = find.ancestor(
      of: find.text('بلوک‌چین مالیاتی'),
      matching: find.byType(InkWell),
    ).first;
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    await _tapVisible(tester, card);
    await tester.pumpAndSettle();
    expect(find.text('قطعات اسناد را بچین؛ سطر یا ستون را کامل کن و امتیاز بگیر!'), findsOneWidget);
    expect(find.byKey(const ValueKey('tax-block-cell-0-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('tax-block-piece-0')), findsOneWidget);
    expect(find.text('بازی جدید'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tax administration simulator opens and resolves a case', (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaGamesPage(
        loadQuestions: () async => <dynamic>[],
        submitAnswer: submitAnswer,
      ),
    ));
    final card = find.ancestor(
      of: find.text('مدیر مالیاتی'),
      matching: find.byType(InkWell),
    ).first;
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    await _tapVisible(tester, card);
    await tester.pumpAndSettle();

    expect(find.text('مدیر اداره امور مالیاتی باش'), findsOneWidget);
    expect(find.text('شاخص عملکرد اداره: 66'), findsOneWidget);
    expect(find.text('جایگاه اداره تو: رتبه 2 از ۴'), findsOneWidget);
    expect(find.textContaining('این رتبه‌بندی آنلاین و سراسری نیست'), findsOneWidget);
    expect(find.byKey(const ValueKey('city-open-case')), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('city-open-case')));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.byKey(const ValueKey('city-open-case')));
    await tester.pumpAndSettle();
    expect(find.text('مغایرت صورتحساب الکترونیکی'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('city-choice-0')));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.byKey(const ValueKey('city-choice-0')));
    await tester.pumpAndSettle();

    expect(find.text('دوره رسیدگی 2'), findsOneWidget);
    expect(find.text('پرونده‌های مختومه: 1  •  واحدهای فعال: 0'), findsOneWidget);
    expect(find.textContaining('رسیدگی مستند، احتمال خطا را از تخلف تفکیک کرد'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });


  testWidgets('tax administration simulator restores saved progress', (tester) async {
    SharedPreferences.setMockInitialValues({
      'raqtiva_city_progress_v1':
          '{"treasury":73,"trust":81,"compliance":64,"prosperity":58,"turn":4,"resolvedCases":3,"builtDistricts":["مرکز آموزش"]}',
    });
    final preferences = await SharedPreferences.getInstance();
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();

    expect(find.text('دوره رسیدگی 4'), findsOneWidget);
    expect(find.text('شاخص عملکرد اداره: 69'), findsOneWidget);
    expect(find.text('فعال • آموزش تکالیف و راهنمایی مؤدیان'), findsOneWidget);
    expect(find.text('پرونده‌های مختومه: 3  •  واحدهای فعال: 1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });


  testWidgets('city triggers a strategic event after three tax cases', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();

    for (var i = 0; i < 3; i++) {
      await tester.ensureVisible(find.byKey(const ValueKey('city-open-case')));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.byKey(const ValueKey('city-open-case')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('city-choice-0')));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.byKey(const ValueKey('city-choice-0')));
      await tester.pumpAndSettle();
    }

    expect(find.byKey(const ValueKey('city-event-panel')), findsOneWidget);
    expect(find.textContaining('رویداد ویژه:'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('city-event-choice-0')));
        await tester.pumpAndSettle();
        await _tapVisible(tester, find.byKey(const ValueKey('city-event-choice-0')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('city-event-panel')), findsNothing);
    expect(find.text('چالش‌های مدیریتی حل‌شده: 1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });


  testWidgets('corporate tax cases show legal source and teach filing deadline',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();

    for (var i = 0; i < 5; i++) {
      await tester.ensureVisible(find.byKey(const ValueKey('city-open-case')));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.byKey(const ValueKey('city-open-case')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('city-choice-0')));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.byKey(const ValueKey('city-choice-0')));
      await tester.pumpAndSettle();
      if (i == 2) {
        expect(find.byKey(const ValueKey('city-event-panel')), findsOneWidget);
        await tester.ensureVisible(find.byKey(const ValueKey('city-event-choice-0')));
        await tester.pumpAndSettle();
        await _tapVisible(tester, find.byKey(const ValueKey('city-event-choice-0')));
        await tester.pumpAndSettle();
      }
    }

    await tester.ensureVisible(find.byKey(const ValueKey('city-open-case')));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.byKey(const ValueKey('city-open-case')));
    await tester.pumpAndSettle();
    expect(find.text('مهلت اظهارنامه عملکرد شخص حقوقی'), findsOneWidget);
    expect(find.textContaining('مواد ۱۵۵ و ۱۱۰'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('city-choice-0')));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.byKey(const ValueKey('city-choice-0')));
    await tester.pumpAndSettle();
    expect(find.textContaining('نکته آموزشی:'), findsOneWidget);
    expect(find.textContaining('چهار ماه شمسی پس از پایان سال مالی'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });


  testWidgets('specialist cases expose concealed income, depreciation and e-invoice rules',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    Future<void> openAtTurn(int turn) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      SharedPreferences.setMockInitialValues({
        'raqtiva_city_progress_v1': jsonEncode({
          'turn': turn,
          'resolvedCases': turn - 1,
          'eventsResolved': 2,
        }),
      });
      final preferences = await SharedPreferences.getInstance();
      await tester.pumpWidget(MaterialApp(
        home: RaqtivaTaxEconomyCityPage(preferences: preferences),
      ));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('city-open-case')));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.byKey(const ValueKey('city-open-case')));
      await tester.pumpAndSettle();
    }

    await openAtTurn(9);
    expect(find.text('کتمان درآمد در رسیدگی تکمیلی'), findsOneWidget);
    expect(find.textContaining('مواد ۲۲۷ و ۱۵۷'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('city-choice-0')));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.byKey(const ValueKey('city-choice-0')));
    await tester.pumpAndSettle();
    expect(find.textContaining('نکته آموزشی:'), findsOneWidget);

    await openAtTurn(10);
    expect(find.text('استهلاک مازاد ناشی از تجدید ارزیابی'), findsOneWidget);
    expect(find.textContaining('ماده ۱۴۹، تبصره ۱'), findsOneWidget);

    await openAtTurn(11);
    expect(find.text('کتمان فروش در سامانه مؤدیان'), findsOneWidget);
    expect(find.textContaining('ماده ۹'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });


  testWidgets('records access and related-party fee cases explain evidence standards',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    Future<void> openAtTurn(int turn) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      SharedPreferences.setMockInitialValues({
        'raqtiva_city_progress_v1': jsonEncode({
          'turn': turn,
          'resolvedCases': turn - 1,
          'eventsResolved': 99,
        }),
      });
      final preferences = await SharedPreferences.getInstance();
      await tester.pumpWidget(MaterialApp(
        home: RaqtivaTaxEconomyCityPage(preferences: preferences),
      ));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('city-open-case')));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.byKey(const ValueKey('city-open-case')));
      await tester.pumpAndSettle();
    }

    await openAtTurn(13);
    expect(find.text('دسترسی به دفاتر و اسناد شرکت'), findsOneWidget);
    expect(find.textContaining('ماده ۲۲۹'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('city-choice-0')));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.byKey(const ValueKey('city-choice-0')));
    await tester.pumpAndSettle();
    expect(find.textContaining('رد خودکار تمام دفاتر'), findsNothing);
    expect(find.textContaining('نکته آموزشی:'), findsOneWidget);

    await openAtTurn(14);
    expect(find.text('حق‌الزحمه خدمات شرکت وابسته'), findsOneWidget);
    expect(find.textContaining('بند ۱۷ ماده ۱۴۸'), findsOneWidget);
    expect(find.textContaining('ماده ۱۴۷'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });


  testWidgets('audit workflow guides the user through four documented stages',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();

    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-audit-workflow')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('city-audit-workflow')), findsOneWidget);
    expect(find.text('مرحله اول: انتخاب پرونده'), findsOneWidget);
    expect(find.textContaining('ماده ۱۹'), findsOneWidget);

    for (var stage = 0; stage < 4; stage++) {
      final option = find.byKey(
        ValueKey('city-audit-stage-$stage-option-0'),
      );
      await tester.ensureVisible(option);
      await _tapVisible(tester, option);
      await tester.pumpAndSettle();
      const nextTitles = <String>[
        'مرحله دوم: ابلاغ مراجعه',
        'مرحله سوم: تطبیق اسناد',
        'مرحله چهارم: جمع‌بندی و گزارش',
      ];
      if (stage < 3) {
        expect(find.text(nextTitles[stage]), findsOneWidget);
      }
    }

    expect(find.byKey(const ValueKey('city-audit-workflow')), findsNothing);
    expect(find.textContaining('امتیاز آموزشی: 40 از ۴۰'), findsOneWidget);
    expect(find.textContaining('گزارش انطباق و تأیید اظهارنامه'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });


  testWidgets('audit working paper creates and restores a structured report',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();

    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-audit-worksheet')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const ValueKey('city-audit-finding')),
        'فروش ثبت‌شده با اطلاعات اظهارنامه اختلاف دارد.');
    await tester.enterText(find.byKey(const ValueKey('city-audit-evidence')),
        'صورتحساب‌های الکترونیکی و گردش حساب مرتبط');
    await tester.enterText(find.byKey(const ValueKey('city-audit-discrepancy')),
        'اختلاف مبلغ فروش در دوره بهمن');
    await tester.enterText(find.byKey(const ValueKey('city-audit-legal-basis')),
        'ماده ۱۹ قانون پایانه‌های فروشگاهی');
    await tester.enterText(find.byKey(const ValueKey('city-audit-proposed-action')),
        'اخذ توضیح و تطبیق اسناد پیش از جمع‌بندی');

    await tester.ensureVisible(find.byKey(const ValueKey('city-save-audit-report')));
    await _tapVisible(tester, find.byKey(const ValueKey('city-save-audit-report')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('city-audit-worksheet')), findsNothing);
    expect(find.byKey(const ValueKey('city-saved-audit-report')), findsOneWidget);
    expect(find.textContaining('فروش ثبت‌شده با اطلاعات اظهارنامه اختلاف دارد.'), findsOneWidget);
    expect(find.textContaining('ماده ۱۹ قانون پایانه‌های فروشگاهی'), findsOneWidget);
    expect(find.byKey(const ValueKey('city-copy-audit-report')), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('city-saved-audit-report')), findsOneWidget);
    expect(find.textContaining('اخذ توضیح و تطبیق اسناد پیش از جمع‌بندی'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });


  testWidgets('practical audit case reconciles sales and purchases and saves report',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();

    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-practical-audit-case')));
    await tester.pumpAndSettle();

    expect(find.text('پرونده عملیاتی ۱۴۰۵-۰۲۱ | شرکت نمونه آریا'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('city-practical-sales-difference')), '۱۷۰۰');
    await tester.enterText(
      find.byKey(const ValueKey('city-practical-purchase-difference')), '۷۰۰');
    await tester.ensureVisible(find.byKey(const ValueKey('city-check-practical-audit')));
    await _tapVisible(tester, find.byKey(const ValueKey('city-check-practical-audit')));
    await tester.pumpAndSettle();

    expect(find.textContaining('هر دو اختلاف را درست محاسبه کردی'), findsOneWidget);
    expect(find.byKey(const ValueKey('city-saved-audit-report')), findsOneWidget);
    expect(find.textContaining('اختلاف فروش محاسباتی: ۱٬۷۰۰'), findsOneWidget);
    expect(find.textContaining('اختلاف خرید محاسباتی: ۷۰۰'), findsOneWidget);
    expect(find.textContaining('به‌تنهایی درآمد مشمول مالیات'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });



  testWidgets('tax adjustment case calculates taxable income from accounting profit',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();

    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-tax-adjustment-case')));
    await tester.pumpAndSettle();

    expect(find.text('پرونده عملیاتی ۱۴۰۵-۰۲۲ | شرکت نمونه سپهر'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('city-tax-addbacks')), '۵۰۰');
    await tester.enterText(find.byKey(const ValueKey('city-tax-exempt-deduction')), '۱۰۰۰');
    await tester.enterText(find.byKey(const ValueKey('city-tax-taxable-income')), '۵۱۰۰');
    await tester.ensureVisible(find.byKey(const ValueKey('city-check-tax-adjustments')));
    await _tapVisible(tester, find.byKey(const ValueKey('city-check-tax-adjustments')));
    await tester.pumpAndSettle();

    expect(find.textContaining('درست است. ۵۰۰ تعدیل افزایشی'), findsOneWidget);
    expect(find.byKey(const ValueKey('city-saved-audit-report')), findsOneWidget);
    expect(find.textContaining('درآمد مشمول مالیات تمرینی: ۵٬۱۰۰'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });



  testWidgets('forensic audit case reconciles bank deposits and taxable profit',
      (tester) async {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();

    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-forensic-audit-case')));
    await tester.pumpAndSettle();

    expect(find.text('پرونده تحلیلی ۱۴۰۵-۰۲۳ | شرکت داده‌پرداز آفتاب'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('city-forensic-unexplained')), '۰');
    await tester.enterText(find.byKey(const ValueKey('city-forensic-receivable')), '۳۰۰');
    await tester.enterText(find.byKey(const ValueKey('city-forensic-personal-expense')), '۴۰۰');
    await tester.enterText(find.byKey(const ValueKey('city-forensic-taxable-income')), '۲۷۰۰');
    await tester.ensureVisible(find.byKey(const ValueKey('city-check-forensic-audit')));
    await _tapVisible(tester, find.byKey(const ValueKey('city-check-forensic-audit')));
    await tester.pumpAndSettle();

    expect(find.textContaining('تحلیل درست است. واریزی توضیح‌نداده‌شده صفر'), findsOneWidget);
    expect(find.byKey(const ValueKey('city-saved-audit-report')), findsOneWidget);
    expect(find.textContaining('درآمد مشمول مالیات تمرینی: ۲٬۷۰۰'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });



  testWidgets('complex audit case evaluates cross-source findings and legal actions',
      (tester) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();

    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-complex-audit-case')));
    await tester.pumpAndSettle();

    expect(find.text('پرونده تخصصی ۱۴۰۵-۰۲۴ | شرکت بازرگانی سپیدار'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('city-complex-sales-gap')), '۳۰۰');
    await tester.enterText(find.byKey(const ValueKey('city-complex-cogs-gap')), '۴۰۰');
    await tester.enterText(find.byKey(const ValueKey('city-complex-related-risk')), '۸۰');
    await tester.enterText(find.byKey(const ValueKey('city-complex-no-invoice-cost')), '۲۵۰');

    const invoice = 'بررسی صورتحساب‌های ابطالی و برگشتی؛ در صورت احراز تخلف، اقدام مستند طبق ماده ۹';
    const expense = 'رسیدگی به اعلام مؤدی از طریق کارپوشه تجاری طبق تبصره ۵ ماده ۵';
    const related = 'احراز واقعیت خدمت و متعارف بودن مبلغ؛ عدم رد صرفاً به علت وابستگی';

    await tester.ensureVisible(find.byKey(const ValueKey('city-complex-invoice-action')));
    await _tapVisible(tester, find.byKey(const ValueKey('city-complex-invoice-action')));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.text(invoice).last);
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const ValueKey('city-complex-related-action')));
    await _tapVisible(tester, find.byKey(const ValueKey('city-complex-related-action')));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.text(related).last);
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const ValueKey('city-complex-expense-action')));
    await _tapVisible(tester, find.byKey(const ValueKey('city-complex-expense-action')));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.text(expense).last);
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const ValueKey('city-check-complex-audit')));
    await _tapVisible(tester, find.byKey(const ValueKey('city-check-complex-audit')));
    await tester.pumpAndSettle();

    expect(find.textContaining('تصمیم‌های رسیدگی صحیح است'), findsOneWidget);
    expect(find.byKey(const ValueKey('city-saved-audit-report')), findsOneWidget);
    expect(find.textContaining('مغایرت خالص ۳۰۰'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });



  testWidgets('document audit dossier requires evidence review and creates reasoned report',
      (tester) async {
    tester.view.physicalSize = const Size(900, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();

    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-document-audit-case')));
    await tester.pumpAndSettle();

    expect(find.text('پرونده اسنادی ۱۴۰۵-۰۲۵ | شرکت پخش باران'), findsOneWidget);
    for (var i = 0; i < 5; i++) {
      final key = ValueKey('city-doc-$i');
      await tester.ensureVisible(find.byKey(key));
      await _tapVisible(tester, find.byKey(key));
      await tester.pumpAndSettle();
    }

    Future<void> choose(String key, String option) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await _tapVisible(tester, find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.text(option).last);
      await tester.pumpAndSettle();
    }

    await choose('city-document-finding',
      'عدم انطباق مقدار تحویل‌شده با صورتحساب؛ نیازمند تطبیق حواله انبار و صورتجلسه کسری');
    await choose('city-document-conclusion',
      'فعلاً فقط بخش فاقد تحویل مستند را در حد قرینه ثبت کن؛ از انتساب قطعی معامله صوری خودداری کن');
    await choose('city-document-report-basis',
      'در گزارش، فعالیت، مبلغ، اسناد مؤید و نحوه محاسبه را روشن و قابل پیگیری درج کن');

    await tester.ensureVisible(find.byKey(const ValueKey('city-check-document-audit')));
    await _tapVisible(tester, find.byKey(const ValueKey('city-check-document-audit')));
    await tester.pumpAndSettle();

    expect(find.textContaining('مدارک را کامل بررسی کردی'), findsOneWidget);
    expect(find.byKey(const ValueKey('city-saved-audit-report')), findsOneWidget);
    expect(find.textContaining('ماده ۲۳۷ قانون مالیات‌های مستقیم'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });



  testWidgets('taxpayer objection review applies Article 238 timeline and adjustment rules',
      (tester) async {
    tester.view.physicalSize = const Size(900, 2800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();

    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-objection-case')));
    await tester.pumpAndSettle();

    expect(find.text('جلسه رسیدگی به اعتراض | پرونده ۱۴۰۵-۰۲۶'), findsOneWidget);
    for (var i = 0; i < 5; i++) {
      final key = ValueKey('city-objection-doc-$i');
      await tester.ensureVisible(find.byKey(key));
      await _tapVisible(tester, find.byKey(key));
      await tester.pumpAndSettle();
    }

    Future<void> choose(String key, String option) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await _tapVisible(tester, find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.text(option).last);
      await tester.pumpAndSettle();
    }

    await choose('city-objection-deadline',
      'اعتراض کتبی در مهلت ۳۰ روز از تاریخ ابلاغ ثبت شده و باید رسیدگی مجدد شود');
    await choose('city-objection-evidence',
      'اسناد جدید، تحویل ۱۲۰ میلیون ریال را در همان سال مالی تأیید می‌کند؛ ۶۰ میلیون ریال همچنان فاقد دلیل کافی است');
    await choose('city-objection-adjustment',
      'در صورت پذیرش تعدیل ۱۲۰، درآمد تعدیل‌شده قطعی است؛ در صورت عدم پذیرش، فقط مابه‌التفاوت مورد اعتراض به هیأت ارجاع می‌شود');

    await tester.ensureVisible(find.byKey(const ValueKey('city-check-objection-case')));
    await _tapVisible(tester, find.byKey(const ValueKey('city-check-objection-case')));
    await tester.pumpAndSettle();

    expect(find.textContaining('اعتراض به‌موقع است'), findsOneWidget);
    expect(find.byKey(const ValueKey('city-saved-audit-report')), findsOneWidget);
    expect(find.textContaining('ماده ۲۳۸ قانون مالیات‌های مستقیم'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });



  testWidgets('tax dispute board hearing weighs both parties and records reasoned draft',
      (tester) async {
    tester.view.physicalSize = const Size(900, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();

    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-tax-board-case')));
    await tester.pumpAndSettle();

    expect(find.text('هیأت حل اختلاف مالیاتی | پرونده ۱۴۰۵-۰۲۷'), findsOneWidget);
    for (var i = 0; i < 5; i++) {
      final key = ValueKey('city-board-evidence-$i');
      await tester.ensureVisible(find.byKey(key));
      await _tapVisible(tester, find.byKey(key));
      await tester.pumpAndSettle();
    }

    Future<void> choose(String key, String option) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await _tapVisible(tester, find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.text(option).last);
      await tester.pumpAndSettle();
    }

    await choose('city-board-office-argument',
      'اداره: مبلغ ۶۰ میلیون ریال باقی‌مانده فاقد دلیل کافی تحویل است؛ نسبت به همین بخش از تشخیص دفاع می‌شود');
    await choose('city-board-taxpayer-argument',
      'مؤدی: تحویل ۱۲۰ میلیون ریال با رسید انبار، حواله حمل و تأییدیه فروشنده ثابت است؛ نسبت به ۶۰ باقی‌مانده ادعای اثبات‌نشده مطرح نمی‌شود');
    await choose('city-board-finding',
      'پذیرش دفاع مؤدی نسبت به ۱۲۰ میلیون ریال و تأیید مستدل بخش ۶۰ میلیون ریالی باقیمانده، صرفاً بر پایه مدارک همین پرونده');

    await tester.ensureVisible(find.byKey(const ValueKey('city-check-tax-board-case')));
    await _tapVisible(tester, find.byKey(const ValueKey('city-check-tax-board-case')));
    await tester.pumpAndSettle();

    expect(find.textContaining('تحلیل متوازن است'), findsOneWidget);
    expect(find.byKey(const ValueKey('city-saved-audit-report')), findsOneWidget);
    expect(find.textContaining('ماده ۲۴۴ قانون مالیات‌های مستقیم'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });



  testWidgets('Supreme Tax Council review distinguishes legal review from merits',
      (tester) async {
    tester.view.physicalSize = const Size(900, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();

    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-council-review')));
    await tester.pumpAndSettle();

    expect(find.text('شورای عالی مالیاتی | پرونده ۱۴۰۵-۰۲۸'), findsOneWidget);
    for (var i = 0; i < 5; i++) {
      final key = ValueKey('city-council-evidence-$i');
      await tester.ensureVisible(find.byKey(key));
      await _tapVisible(tester, find.byKey(key));
      await tester.pumpAndSettle();
    }

    Future<void> choose(String key, String option) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await _tapVisible(tester, find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.text(option).last);
      await tester.pumpAndSettle();
    }

    await choose('city-council-deadline',
      'اعتراض در مهلت دو ماه از تاریخ ابلاغ رأی قطعی ثبت شده است');
    await choose('city-council-ground',
      'عدم بررسی و پاسخ مستدل به سند مؤثر و دفاع مشخص مؤدی در رأی؛ ادعای نقص رسیدگی باید با ذکر سند و اثر آن مطرح شود');
    await choose('city-council-scope',
      'شورای عالی مالیاتی فقط رعایت قوانین، تشریفات و کامل بودن رسیدگی را بررسی می‌کند و وارد ماهیت و محاسبه مجدد مالیات نمی‌شود');

    await tester.ensureVisible(find.byKey(const ValueKey('city-check-council-review')));
    await _tapVisible(tester, find.byKey(const ValueKey('city-check-council-review')));
    await tester.pumpAndSettle();

    expect(find.textContaining('مهلت، جهت شکایت و حدود نظارت'), findsOneWidget);
    expect(find.byKey(const ValueKey('city-saved-audit-report')), findsOneWidget);
    expect(find.textContaining('ماده ۲۵۶'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });



  testWidgets('Article 251 bis review checks finality, evidence and ministerial referral',
      (tester) async {
    tester.view.physicalSize = const Size(900, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();

    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-exceptional-review')));
    await tester.pumpAndSettle();

    expect(find.text('ماده ۲۵۱ مکرر | پرونده ۱۴۰۵-۰۲۹'), findsOneWidget);
    for (var i = 0; i < 5; i++) {
      final key = ValueKey('city-exceptional-evidence-$i');
      await tester.ensureVisible(find.byKey(key));
      await _tapVisible(tester, find.byKey(key));
      await tester.pumpAndSettle();
    }

    Future<void> choose(String key, String option) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await _tapVisible(tester, find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.text(option).last);
      await tester.pumpAndSettle();
    }

    await choose('city-exceptional-finality',
      'مالیات قطعی شده و موضوع در مرجع دیگری قابل طرح نیست');
    await choose('city-exceptional-evidence',
      'صورتحساب اصلی و فایل تجمیعی، شناسه یکتای یکسان دارند؛ مبلغ ۱٬۲۰۰ میلیون ریال یک معامله است که دوبار در مأخذ تشخیص منظور شده است');
    await choose('city-exceptional-action',
      'با توجه به قطعیت مالیات، نبود مرجع دیگر و اسناد کافی، پرونده برای تصمیم وزیر درباره ارجاع به هیأت سه‌نفره پیشنهاد شود؛ ارجاع حق خودکار مؤدی نیست');

    await tester.ensureVisible(find.byKey(const ValueKey('city-check-exceptional-review')));
    await _tapVisible(tester, find.byKey(const ValueKey('city-check-exceptional-review')));
    await tester.pumpAndSettle();

    expect(find.textContaining('قطعیت، نبود مرجع دیگر'), findsOneWidget);
    expect(find.byKey(const ValueKey('city-saved-audit-report')), findsOneWidget);
    expect(find.textContaining('ماده ۲۵۱ مکرر'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  
  testWidgets('Tax crime case distinguishes evidence from criminal conviction',
      (tester) async {
    tester.view.physicalSize = const Size(900, 4200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();

    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-tax-crime-case')));
    await tester.pumpAndSettle();

    expect(find.text('تشخیص جرم مالیاتی | پرونده ۱۴۰۵-۰۳۰'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-crime-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await _tapVisible(tester, find.byKey(key));
      await tester.pumpAndSettle();
    }

    Future<void> choose(String key, String option) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await _tapVisible(tester, find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.text(option).last);
      await tester.pumpAndSettle();
    }

    await choose('city-crime-facts',
      'قرائن مستقل نشان می‌دهد مدیر مالی شرکت دستور ثبت هزینه‌های صوری و حذف بخشی از فروش واقعی را داده؛ اسناد خرید و تحویل با دفاتر ساختگی تطبیق ندارند.');
    await choose('city-crime-classification',
      'در صورت احراز اصالت اسناد و انتساب رفتار، تنظیم و استناد به اسناد خلاف واقع و اختفای فعالیت یا کتمان درآمد می‌تواند با بندهای ۱ و ۲ ماده ۲۷۴ منطبق باشد؛ مغایرت به‌تنهایی اثبات جرم نیست.');
    await choose('city-crime-action',
      'اصل اسناد و زنجیره نگهداری حفظ شود؛ موضوع از مسیر حقوقی و مراجع صالح بررسی و در صورت احراز قرائن کافی، گزارش جرم طبق تبصره ۲ ماده ۲۷۴ از طریق سازمان امور مالیاتی و مراجع قانونی پیگیری شود؛ احراز مجرمیت با مرجع قضایی است.');

    await tester.ensureVisible(find.byKey(const ValueKey('city-check-tax-crime-case')));
    await _tapVisible(tester, find.byKey(const ValueKey('city-check-tax-crime-case')));
    await tester.pumpAndSettle();

    expect(find.textContaining('تحلیل درست است'), findsOneWidget);
    expect(find.byKey(const ValueKey('city-saved-audit-report')), findsOneWidget);
    expect(find.textContaining('ماده ۲۷۵'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  

  testWidgets('Related party case reviews evidence and calculates supported adjustment',
      (tester) async {
    tester.view.physicalSize = const Size(900, 5200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-related-party-case')));
    await tester.pumpAndSettle();
    expect(find.text('رسیدگی به اشخاص وابسته | پرونده ۱۴۰۵-۰۳۱'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-related-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await _tapVisible(tester, find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, String option) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await _tapVisible(tester, find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.text(option).last);
      await tester.pumpAndSettle();
    }
    await choose('city-related-expense',
      'از مبلغ ۶۰۰ میلیون ریال خدمات مدیریت، فقط ۴۵۰ میلیون ریال با گزارش کار، خروجی قابل تحویل و ارتباط با فعالیت شرکت پشتیبانی شده است؛ ۱۵۰ میلیون ریال فاقد مستندات کافی است.');
    await choose('city-related-allocation',
      'از هزینه انبار مشترک ۳۰۰ میلیون ریالی، با توجه به استفاده مستند ۷۰ درصدی شرکت مادر، ۲۱۰ میلیون ریال به آن قابل انتساب است و ۹۰ میلیون ریال باید به شرکت استفاده‌کننده دیگر تخصیص یابد.');
    await choose('city-related-sales',
      'فروش بین‌شرکتی ۲٬۰۰۰ میلیون ریالی در دفاتر دو طرف ثبت شده، اما رسید انبار ۱٬۹۰۰ میلیون ریال را نشان می‌دهد؛ اختلاف ۱۰۰ میلیون ریالی نیازمند پیگیری تحویل، برگشت یا اصلاح صورتحساب است و به‌تنهایی اثبات فروش پنهان یا رد کل معامله نیست.');
    await choose('city-related-action',
      'رابطه وابستگی به‌تنهایی موجب رد هزینه یا اثبات تخلف نیست. قرارداد، انجام واقعی خدمت، اسناد پرداخت، تخصیص منصفانه هزینه مشترک، تحویل کالا و ثبت متقابل دو شرکت بررسی شود؛ تعدیل پیشنهادی شرکت مادر در این فرض ۲۴۰ میلیون ریال است (۱۵۰ + ۹۰)، مشروط به احراز داده‌ها و نبود اسناد تکمیلی.');
    await tester.ensureVisible(find.byKey(const ValueKey('city-check-related-party-case')));
    await _tapVisible(tester, find.byKey(const ValueKey('city-check-related-party-case')));
    await tester.pumpAndSettle();
    expect(find.textContaining('تحلیل صحیح است'), findsOneWidget);
    expect(find.textContaining('۲۴۰ میلیون ریال'), findsWidgets);
    expect(tester.takeException(), isNull);
  });


  testWidgets('Loss-making company case reconciles sales inventory and expenses',
      (tester) async {
    tester.view.physicalSize = const Size(900, 6000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-loss-company-case')));
    await tester.pumpAndSettle();
    expect(find.text('رسیدگی به شرکت زیان‌ده | پرونده ۱۴۰۵-۰۳۲'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-loss-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await _tapVisible(tester, find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, String option) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await _tapVisible(tester, find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.text(option).last);
      await tester.pumpAndSettle();
    }
    await choose('city-loss-sales',
      'فروش ثبت‌شده ۱۸٬۵۰۰ میلیون ریال است؛ صورتحساب‌های معتبر ۱۹٬۱۰۰ میلیون ریال را نشان می‌دهند. پس از کسر ابطال و برگشت مستند ۲۵۰ میلیون ریالی، اختلاف باقی‌مانده ۳۵۰ میلیون ریال است.');
    await choose('city-loss-cogs',
      'بهای تمام‌شده ثبت‌شده ۱۲٬۱۰۰ میلیون ریال است؛ با موجودی اول دوره ۲٬۴۰۰، خرید مستند ۱۲٬۰۰۰ و موجودی پایان دوره تأییدشده ۳٬۱۰۰، بهای تمام‌شده قابل پشتیبانی ۱۱٬۳۰۰ و اختلاف ۸۰۰ میلیون ریال است.');
    await choose('city-loss-expenses',
      'از هزینه‌های ثبت‌شده، ۲۵۰ میلیون ریال خرید شخصی مدیر فاقد ارتباط با فعالیت شرکت است؛ این مبلغ با سند پرداخت و فاکتور شخصی قابل تفکیک و پیشنهاد تعدیل است.');
    await choose('city-loss-depreciation',
      'هزینه استهلاک ثبت‌شده ۵۵۰ میلیون ریال است؛ جدول و بهای تمام‌شده دارایی‌ها فقط ۴۰۰ میلیون ریال استهلاک قابل قبول را پشتیبانی می‌کند؛ اختلاف ۱۵۰ میلیون ریال نیازمند تعدیل طبق مقررات استهلاک است.');
    await choose('city-loss-conclusion',
      'زیان دفتری ۱٬۲۰۰ میلیون ریالی با تعدیلات مستند ۱٬۵۵۰ میلیون ریالی به درآمد مشمول مالیات پیشنهادی ۳۵۰ میلیون ریال پیش از بررسی زیان سنواتی و سایر معافیت‌ها/اعتبارات می‌رسد. این نتیجه مشروط به صحت اسناد و عدم هم‌پوشانی اقلام است؛ زیان‌ده بودن یا مغایرت به‌تنهایی اثبات فرار مالیاتی نیست.');
    await tester.ensureVisible(find.byKey(const ValueKey('city-check-loss-company-case')));
    await _tapVisible(tester, find.byKey(const ValueKey('city-check-loss-company-case')));
    await tester.pumpAndSettle();
    expect(find.textContaining('درست است'), findsOneWidget);
    expect(find.textContaining('۳۵۰ میلیون ریال'), findsWidgets);
    expect(tester.takeException(), isNull);
  });


  testWidgets('tax audit library allows opening an advanced case without completing earlier cases',
      (tester) async {
    tester.view.physicalSize = const Size(900, 6000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('city-free-case-selection-note')), findsOneWidget);
    expect(find.textContaining('هیچ پرونده‌ای به تکمیل پرونده قبلی قفل نیست'), findsOneWidget);
    expect(find.byKey(const ValueKey('city-suggested-learning-path')), findsOneWidget);
    expect(find.byKey(const ValueKey('city-category-foundations')), findsOneWidget);
    expect(find.byKey(const ValueKey('city-category-tax-topics')), findsOneWidget);
    expect(find.byKey(const ValueKey('city-category-risk')), findsOneWidget);
    expect(find.byKey(const ValueKey('city-category-industry')), findsOneWidget);
    expect(find.byKey(const ValueKey('city-category-disputes')), findsOneWidget);
    expect(find.byKey(const ValueKey('city-difficulty-filter-همه')), findsOneWidget);
    expect(find.byKey(const ValueKey('city-difficulty-filter-مقدماتی')), findsOneWidget);
    expect(find.byKey(const ValueKey('city-difficulty-filter-متوسط')), findsOneWidget);
    expect(find.byKey(const ValueKey('city-difficulty-filter-پیشرفته')), findsOneWidget);
    expect(find.byKey(const ValueKey('city-difficulty-filter-نخبگانی')), findsOneWidget);
    expect(find.text('مقدماتی: ۳'), findsOneWidget);
    expect(find.text('متوسط: ۱۳'), findsOneWidget);
    expect(find.text('پیشرفته: ۱۵'), findsOneWidget);
    expect(find.text('نخبگانی: ۱۰'), findsOneWidget);

    await _tapVisible(tester, find.byKey(const ValueKey('city-difficulty-filter-نخبگانی')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('city-difficulty-open-petrochemical')), findsOneWidget);
    expect(find.byKey(const ValueKey('city-difficulty-open-vat')), findsNothing);
    expect(find.byKey(const ValueKey('city-open-petrochemical-audit-case')), findsOneWidget);
    expect(find.textContaining('پتروشیمی و پالایشگاهی  •  نخبگانی'), findsOneWidget);
    expect(find.byKey(const ValueKey('city-open-vat-audit-case')), findsNothing);
    expect(find.byKey(const ValueKey('city-open-document-audit-case')), findsNothing);

    await _tapVisible(tester, find.byKey(const ValueKey('city-difficulty-filter-همه')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('city-open-vat-audit-case')), findsOneWidget);
    expect(find.byKey(const ValueKey('city-open-document-audit-case')), findsOneWidget);

    final advancedCase = find.byKey(const ValueKey('city-open-petrochemical-audit-case'));
    await tester.ensureVisible(advancedCase);
    await tester.pumpAndSettle();
    await _tapVisible(tester, advancedCase);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('city-petrochemical-audit-case-panel')), findsOneWidget);
    expect(find.byKey(const ValueKey('city-open-audit-workflow')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Invoice network case traces documents payments and avoids premature guilt',
      (tester) async {
    tester.view.physicalSize = const Size(900, 6000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-invoice-network-case')));
    await tester.pumpAndSettle();
    expect(find.text('ردیابی زنجیره معاملات | پرونده ۱۴۰۵-۰۳۳'), findsOneWidget);
    for (var i = 0; i < 25; i++) {
      final key = ValueKey('city-network-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await _tapVisible(tester, find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, String option) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await _tapVisible(tester, find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.text(option).last);
      await tester.pumpAndSettle();
    }
    await choose('city-network-chain',
      'زنجیره ثبت‌شده: تولیدکننده آریا ← واسطه تجارت‌گستر ← خریدار پارس. شماره مالیاتی ۲۲ کاراکتری هر صورتحساب و شماره صورتحساب مرجع در اصلاحی/ابطالی را کنترل کن؛ صورتحساب ردشده خریدار را بدون سند ارجاعی، باطل فرض نکن.');
    await choose('city-network-payment',
      'از حساب پارس ۱٬۱۵۰ به تجارت‌گستر و از آنجا ۱٬۱۲۰ به آریا منتقل شده؛ اختلاف ۳۰ میلیون ریال باید از نظر کارمزد، بدهی، تهاتر یا گردش برگشتی مستند شود. پرداخت بانکی به‌تنهایی ماهیت معامله را ثابت نمی‌کند.');
    await choose('city-network-inventory',
      'تطبیق معاملات وابسته و بهای تمام‌شده (مبالغ میلیون ریال): آریا ۱٬۱۲۰ به تجارت‌گستر و تجارت‌گستر ۱٬۱۵۰ به پارس صورتحساب کرده است؛ در ثبت‌های متقابل، خرید تجارت‌گستر از آریا ۱٬۱۲۰ و فروش آن به پارس ۱٬۱۵۰ درج شده؛ تفاوت ۳۰ میلیون ریالی حاشیه ناخالص معامله است، نه هزینه جداگانه اثبات‌شده. در انبار پارس، رسید ۱٬۱۵۰ ثبت شده ولی خروج ۱٬۰۵۰ و مانده ۱۰۰ با شمارش فیزیکی تطبیق دارد. تجارت‌گستر باید نقش واقعی خود را با خرید و فروش، مالکیت کالا/ریسک، انبار یا حمل، قیمت‌گذاری و خدمت مستقل مستند کند؛ حاشیه ۳۰ را با قرارداد، قیمت‌گذاری، تخفیف و نقش واقعی واسطه بررسی کن؛ آن را هزینه حمل جداگانه فرض نکن. تطبیق دوطرفه مانده حساب‌ها، فاکتورهای هر دو شرکت، حواله‌های انبار، بارنامه، بهای خرید، موجودی اول و پایان دوره، برگشت و تعدیلات را انجام بده. اختلاف موجودی یا بهای تمام‌شده به‌تنهایی اثبات فروش پنهان یا معامله صوری نیست؛ اثر مالیاتی فقط پس از تعیین مالکیت، تحویل، دوره شناسایی و اسناد قابل قبول ارزیابی می‌شود. از یک فاکتور یا خرید در دو دفتر، هزینه یا اعتبار را دوباره‌پذیرش نکن.');
    await choose('city-network-settlement',
      'تطبیق تهاتر، برگشت و انتقال کالا (مبالغ میلیون ریال): پارس از فاکتور ۱٬۱۵۰ تجارت‌گستر، کالای ۱۰۰ را با حواله برگشت و صورتحساب اصلاحی ارجاعی معتبر به فروشنده بازگردانده است؛ فروش خالص این حلقه ۱٬۰۵۰ می‌شود، مشروط به انطباق ثبت دو طرف و دوره. تجارت‌گستر از بدهی ۱٬۱۲۰ خود به آریا، مبلغ ۸۰ طلب قطعی و سررسیدشده آریا بابت خدمت مستقل مستند را طبق توافق تهاتر امضا‌شده کسر کرده و ۱٬۰۴۰ از بانک پرداخته است؛ تهاتر را هم‌زمان دریافت و پرداخت نقدی یا هزینه خرید کالا ثبت نکن. انتقال ۲۰۰ کالای امانی بین انبارهای وابسته بدون انتقال مالکیت، فروش نیست؛ رسید و حواله امانی و مالکیت را جدا ثبت کن. کنترل کن برگشت کالا واقعاً دریافت و در انبار ثبت شده، صورتحساب اصلاحی به اصل ارجاع دارد، تهاتر دوطرفه و قانونی/قراردادی است و قیمت معامله با شرایط واقعی، تخفیف و خدمات قابل اثبات سازگار است. انتقال انبار، تهاتر و برگشت نباید در فروش، خرید، موجودی یا اعتبار مالیاتی دوباره‌شماری شود.');
    await choose('city-network-pricing',
      'بررسی قیمت‌گذاری و سود ناخالص (مبالغ میلیون ریال): بهای خرید تجارت‌گستر از آریا ۱٬۱۲۰ و فروش به پارس ۱٬۱۵۰ است؛ سود ناخالص پیش از هزینه‌های عملیاتی ۳۰، افزایش نسبت به بهای خرید حدود ۲٫۶۸٪ و حاشیه سود نسبت به فروش حدود ۲٫۶۱٪ است. این درصد به‌تنهایی نه متعارف بودن قیمت را ثابت می‌کند و نه غیرمتعارف بودن آن را. قراردادها، تاریخ و شرایط بازار، کیفیت و مقدار، تخفیف و برگشت، هزینه حمل و بیمه، مهلت پرداخت و اعتبار، خدمات واقعی واسطه، ریسک مالکیت و مقایسه معاملات همسان مستقل را بررسی کن. اگر تخفیف ۵٪ بر فروش ۱٬۱۵۰ اعمال شده باشد، مبلغ آن ۵۷٫۵ است و باید روشن شود آیا در قیمت نهایی/صورتحساب و ثبت هر دو طرف منعکس شده یا نه؛ آن را دوباره از مبلغ فروش کسر نکن. رابطه وابستگی به‌تنهایی موجب رد معامله یا هزینه نیست؛ تعدیل مالیاتی فقط با احراز شرایط قانونی، مستندات و روش قابل دفاع انجام می‌شود.');
    await choose('city-network-duplicates',
      'کنترل تکرار و ابطال صورتحساب (مبالغ میلیون ریال): در خروجی دریافت‌شده، یک صورتحساب فروش ۷۰۰ میلیون ریالی با شناسه مالیاتی یکسان دو بار در فایل تجمیعی ظاهر شده؛ مبلغ معامله ۷۰۰ است، نه ۱٬۴۰۰، مگر دو رویداد مستقل با شناسه و اسناد مستقل اثبات شود. یک صورتحساب ۲۵۰ میلیون ریالی نیز در دفاتر باطل ثبت شده، اما سند ارجاعی ابطال/اصلاح و وضعیت کارپوشه ارائه نشده؛ صرف ثبت داخلی برای حذف فروش کافی نیست. صورتحساب خرید ۴۰۰ میلیون ریالی در دفاتر خریدار ثبت شده ولی فروشنده آن را در گزارش خود ندارد؛ تأیید طرفین، شناسه، تاریخ، تحویل کالا، پرداخت و دوره را تطبیق کن. شناسه یکسان در دو نسخه استخراجی را دوباره‌شماری نکن؛ اما صورتحساب مستقل، اصلاحی، برگشت یا فروش واقعی را بدون بررسی وضعیت و مستندات حذف نکن. ثبت فروش و خرید متناظر در دفاتر دو طرف، دو معامله مستقل نیست؛ هر طرف را از منظر خودش و سپس تطبیق متقابل بررسی کن.');
    await choose('city-network-stock',
      'رسیدگی موجودی و برش زمانی (مبالغ میلیون ریال): موجودی اول دوره ۵۰۰، خرید قطعی تحویل‌شده ۱٬۲۰۰، برگشت خرید ۱۰۰، خروج فروش/مصرف ۱٬۰۰۰ و موجودی دفتری پایان دوره ۶۰۰ است؛ محاسبه ۵۰۰+۱٬۲۰۰−۱۰۰−۱٬۰۰۰=۶۰۰. شمارش فیزیکی ۵۵۰ است؛ کسری اولیه ۵۰ فقط پس از شمارش مجدد، بررسی واحد سنجش، ضایعات مجاز، حواله‌های ثبت‌نشده و کالای امانی/در راه تحلیل می‌شود. از خرید ۱٬۲۰۰، مبلغ ۱۵۰ کالای در راه است که تا تاریخ گزارش تحویل و انتقال کنترل/مالکیت آن احراز نشده؛ آن را بدون بررسی قرارداد و شرایط تحویل به موجودی تحویل‌شده اضافه نکن. کالای امانی ۸۰ متعلق به شرکت دیگر در انبار موجود است و موجودی شرکت محسوب نمی‌شود؛ کالای امانی شرکت نزد دیگران ۶۰ نیز با تأییدیه امین پیگیری می‌شود. یک حواله خروج ۴۰ ثبت انبار دارد ولی در دفتر فروش ثبت نشده؛ باید سفارش، تحویل، صورتحساب، برگشت، مصرف داخلی و زمان شناسایی بررسی شود و خودکار فروش پنهان تلقی نشود. اختلاف ۵۰، کالای در راه ۱۵۰، امانی ۸۰ و ۶۰ و حواله ۴۰ را با هم جمع یا تهاتر نکن؛ هرکدام ماهیت و اثر جداگانه دارد.');
    await choose('city-network-cost',
      'تطبیق بهای تمام‌شده تولید (مبالغ میلیون ریال): مواد اولیه اول دوره ۲۰۰، خرید خالص تحویل‌شده ۱٬۰۰۰، مواد قابل مصرف ۱٬۲۰۰ است. مصرف استاندارد برای تولید واقعی ۸۰۰ واحد، ۹۰۰ و مصرف واقعی ثبت‌شده ۹۶۰ است؛ انحراف مصرف ۶۰ نامساعد است، اما ابتدا ضایعات عادی، افت مجاز، دوباره‌کاری و حواله‌های بین خطوط را تفکیک کن. موجودی مواد پایان دوره طبق کارت ۲۴۰ است؛ معادله ۲۰۰+۱٬۰۰۰−۹۶۰=۲۴۰. تولید در جریان ساخت اول دوره ۱۰۰، هزینه تبدیل ۴۰۰ و انتقال به کالای ساخته‌شده ۴۲۰ است؛ مانده در جریان ساخت ۸۰ می‌شود. کالای ساخته‌شده اول دوره ۱۵۰، انتقال از تولید ۴۲۰، بهای کالای آماده فروش ۵۷۰ و خروج فروش ۴۵۰ است؛ مانده پایان دوره ۱۲۰. اختلاف مصرف استاندارد و واقعی ۶۰ را مستقیم هزینه مردود یا فروش پنهان تلقی نکن؛ رسید مواد، حواله مصرف، برگشت به انبار، گزارش تولید، ضایعات، محصول معیوب، ظرفیت بلااستفاده و ثبت انتقال بین مراحل را تطبیق بده. هزینه تبدیل شامل دستمزد مستقیم و سربار تولید قابل انتساب است؛ هزینه‌های اداری/فروش را بی‌دلیل وارد بهای ساخت نکن. ضایعات غیرعادی و هزینه‌های فاقد ارتباط با تولید را جداگانه بررسی کن؛ یک هزینه را هم‌زمان در مواد مصرفی و سربار دوباره منظور نکن.');
    await choose('city-network-capacity',
      'تحلیل ظرفیت و سربار تولید (مبالغ میلیون ریال): ظرفیت عادی ماهانه خط ۱٬۰۰۰ واحد و تولید واقعی ۷۰۰ واحد است؛ سربار ثابت واقعی ۵۰۰، نرخ سربار ثابت بر مبنای ظرفیت عادی ۰٫۵ میلیون ریال برای هر واحد و سهم تخصیص‌یافته به تولید ۳۵۰ میلیون ریال است؛ ۱۵۰ میلیون ریال سربار ثابت جذب‌نشده باید جداگانه با علت توقف و رویه حسابداری یکنواخت بررسی شود. سربار متغیر ۲۸۰ میلیون ریال برای ۷۰۰ واحد، معادل ۰٫۴ میلیون ریال برای هر واحد است؛ سربار تخصیص‌یافته ثابت و متغیر جمعاً ۶۳۰ میلیون ریال یا ۰٫۹ میلیون ریال به ازای هر واحد می‌شود. از توقف ۱۰۰ ساعته، ۴۰ ساعت تعمیرات برنامه‌ریزی‌شده، ۲۰ ساعت خرابی ناگهانی و ۴۰ ساعت نبود سفارش ثبت شده؛ علت، مسئولیت، بیمه و آثار هرکدام را جدا کن. مخارج تعمیر ۹۰ شامل ۵۵ تعمیر و نگهداری عادی و ۳۵ تعویض/ارتقای اساسی است؛ بند ۲۰ ماده ۱۴۸ صراحتاً تعمیر و نگهداری و قطعات یدکی غیر اساسی را نام می‌برد، پس ماهیت ۳۵ را بدون بررسی سرمایه‌ای/اساسی بودن، خودکار هزینه جاری تلقی نکن. سربار جذب‌نشده نیز صرفاً به دلیل توقف، خودکار مردود نیست؛ ارتباط با فعالیت، اسناد، دوره، استاندارد حسابداری مربوط و شرایط ماده ۱۴۷ را بررسی کن. این روش تخصیص یک محاسبه آموزشی بر مبنای ظرفیت عادی است و حکم صریح مستقل ماده ۱۴۷ یا ۱۴۸ درباره فرمول جذب سربار محسوب نمی‌شود.');
    await choose('city-network-conclusion',
      'مدارک فعلی برای احراز کامل نقش واسطه کافی نیست: تحویل مستقیم کالا از آریا به پارس ثبت شده، اما اسناد انبار/حمل تجارت‌گستر ارائه نشده و نشانی و مدیر تماس مشترک قرینه بررسی است. باید اصالت معامله، اختیار و نقش واقعی واسطه، تحویل، اصلاح/ابطال صورتحساب و جریان وجوه تکمیل شود؛ فعلاً نه معامله صوری و نه جرم قطعی اعلام نشود.');
    await tester.ensureVisible(find.byKey(const ValueKey('city-check-invoice-network-case')));
    await _tapVisible(tester, find.byKey(const ValueKey('city-check-invoice-network-case')));
    await tester.pumpAndSettle();
    expect(find.textContaining('تحلیل درست است'), findsOneWidget);
    expect(find.textContaining('قرینه تحقیق'), findsWidgets);
    expect(find.textContaining('تطبیق معاملات وابسته و موجودی'), findsWidgets);
    expect(find.textContaining('موجودی ۱۰۰'), findsWidgets);
    expect(find.textContaining('تهاتر و برگشت: برگشت مستند ۱۰۰'), findsWidgets);
    expect(find.textContaining('انتقال ۲۰۰ کالای امانی'), findsWidgets);
    expect(find.textContaining('قیمت‌گذاری: بهای خرید ۱٬۱۲۰ و فروش ۱٬۱۵۰'), findsWidgets);
    expect(find.textContaining('حاشیه سود نسبت به فروش حدود ۲٫۶۱٪'), findsWidgets);
    expect(find.textContaining('کنترل تکرار و ابطال: صورتحساب ۷۰۰'), findsWidgets);
    expect(find.textContaining('صورتحساب ۲۵۰'), findsWidgets);
    expect(find.textContaining('موجودی و برش زمانی: موجودی دفتری ۶۰۰'), findsWidgets);
    expect(find.textContaining('حواله خروج ۴۰'), findsWidgets);
    expect(find.textContaining('بهای تمام‌شده تولید: مواد قابل مصرف ۱٬۲۰۰'), findsWidgets);
    expect(find.textContaining('مانده پایان دوره ۸۰'), findsWidgets);
    expect(find.textContaining('ظرفیت و سربار: ظرفیت عادی ۱٬۰۰۰ واحد'), findsWidgets);
    expect(find.textContaining('۱۵۰ جذب‌نشده'), findsWidgets);
    expect(tester.takeException(), isNull);
  });


  testWidgets('VAT audit case reconciles sales returns and eligible input credits',
      (tester) async {
    tester.view.physicalSize = const Size(900, 6000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-vat-audit-case')));
    await tester.pumpAndSettle();
    expect(find.text('رسیدگی مالیات بر ارزش افزوده | پرونده ۱۴۰۵-۰۳۴'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-vat-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await _tapVisible(tester, find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, String option) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await _tapVisible(tester, find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.text(option).last);
      await tester.pumpAndSettle();
    }
    await choose('city-vat-sales',
      'فروش مشمول ثبت‌شده ۱۰٬۰۰۰ میلیون ریال و مالیات فروش ۹۰۰ میلیون ریال است؛ پس از برگشت معتبر ۱٬۰۰۰ میلیون ریالی با مالیات ۹۰ میلیون ریال، فروش خالص ۹٬۰۰۰ و مالیات فروش خالص ۸۱۰ میلیون ریال می‌شود.');
    await choose('city-vat-returns',
      'برگشت فروش ۱٬۰۰۰ میلیون ریالی با صورتحساب ارجاعی معتبر به صورتحساب اصلی و ثبت متناظر خریدار پشتیبانی شده است؛ مالیات فروش ۹۰ میلیون ریال از مالیات فروش دوره کسر می‌شود.');
    await choose('city-vat-purchases',
      'اعتبار قابل پذیرش ۵۴۰ میلیون ریال است: خرید مرتبط با فروش مشمول ۳۶۰ و ماشین‌آلات خط تولید ۱۸۰. مالیات خرید مختص فعالیت معاف ۹۰ و صورتحساب فاقد تطبیق/اعتبارسنجی ۶۰، فعلاً اعتبار قابل کسر نیست؛ خالص مالیات پرداختنی ۸۱۰ منهای ۵۴۰ برابر ۲۷۰ میلیون ریال است.');
    await choose('city-vat-conclusion',
      'اظهارنامه پیشنهادی: مالیات فروش پس از برگشت ۸۱۰؛ اعتبار خرید قابل پذیرش ۵۴۰؛ خالص بدهی دوره ۲۷۰ میلیون ریال. اعتبار مربوط به فعالیت معاف و صورتحساب فاقد احراز، تا زمان احراز شرایط ماده ۸ پذیرفته نمی‌شود؛ اعتبار ماشین‌آلات خط تولید طبق تبصره ۴ ماده ۸ حتی با فعالیت همزمان معاف و مشمول قابل کسر/تهاتر/استرداد است. این جمع‌بندی مشروط به صحت مدارک و عدم ثبت تکراری است.');
    await tester.ensureVisible(find.byKey(const ValueKey('city-check-vat-audit-case')));
    await _tapVisible(tester, find.byKey(const ValueKey('city-check-vat-audit-case')));
    await tester.pumpAndSettle();
    expect(find.textContaining('درست است'), findsOneWidget);
    expect(find.textContaining('۲۷۰ میلیون ریال'), findsWidgets);
    expect(tester.takeException(), isNull);
  });


  testWidgets('Payroll audit case calculates annual salary tax and third party withholding',
      (tester) async {
    tester.view.physicalSize = const Size(900, 6000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-payroll-audit-case')));
    await tester.pumpAndSettle();
    expect(find.text('رسیدگی مالیات حقوق | پرونده ۱۴۰۵-۰۳۵'), findsOneWidget);
    for (var i = 0; i < 18; i++) {
      final key = ValueKey('city-payroll-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await _tapVisible(tester, find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, String option) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await _tapVisible(tester, find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.text(option).last);
      await tester.pumpAndSettle();
    }
    await choose('city-payroll-base',
      'حقوق و مزایای نقدی سالانه ۶٬۳۰۰ + پاداش ۹۰۰ - معافیت عیدی بند ۱۰ ماده ۹۱ به مبلغ ۳۰۰ = ۶٬۹۰۰؛ ارزش سالانه مسکن مبله ۱٬۵۷۵ و خودروی اختصاصی بدون راننده ۳۱۵ طبق تبصره ماده ۸۳، جمعاً ۱٬۸۹۰؛ معافیت مزایای غیرنقدی بند ۱۳ ماده ۹۱ برابر دو دوازدهم سقف ماده ۸۴ یعنی ۶۰۰؛ پایه نهایی قبل از معافیت ماده ۸۴ برابر ۸٬۱۹۰ میلیون ریال.');
    await choose('city-payroll-tax',
      'فرض آموزشی معافیت سالانه ماده ۸۴ برابر ۳٬۶۰۰ میلیون ریال است؛ پس از کسر آن از پایه ۸٬۱۹۰، مبلغ مشمول ۴٬۵۹۰ میلیون ریال و در محدوده تا هفت برابر معافیت با نرخ ۱۰٪، مالیات ۴۵۹ میلیون ریال است. نرخ ۲۰٪ فقط نسبت به مازاد بر هفت برابر سقف معافیت اعمال می‌شود.');
    await choose('city-payroll-duty',
      'کارفرمای اصلی ۴۵۹ میلیون ریال را هنگام پرداخت/تخصیص کسر و تا پایان ماه بعد همراه فهرست حقوق ارسال می‌کند. پرداخت‌کننده مستقل بابت حق‌الزحمه ۱٬۰۰۰ میلیون ریالی، با رعایت معافیت‌های قانونی مربوط به حقوق به‌جز معافیت ماده ۸۴، ۱۰٪ یعنی ۱۰۰ میلیون ریال کسر و تا پایان ماه بعد فهرست و وجه را ایصال می‌کند.');
    await choose('city-payroll-conclusion',
      'مالیات صحیح سناریو ۵۵۹ میلیون ریال است: ۴۵۹ توسط کارفرمای اصلی پس از ارزش‌گذاری مزایای غیرنقدی طبق ماده ۸۳ و اعمال دو معافیت جداگانه بندهای ۱۰ و ۱۳ ماده ۹۱، و ۱۰۰ توسط پرداخت‌کننده مستقل طبق تبصره ۱ ماده ۸۶. با توجه به کسر واقعی ۳۳۰ توسط کارفرمای اصلی و ۱۰۰ توسط پرداخت‌کننده مستقل، جمع کسرشده ۴۳۰ و کسری مالیات حقوق ۱۲۹ میلیون ریال است. هزینه مأموریت مستند و مرتبط با شغل طبق بند ۶ ماده ۹۱ و مسکن کارگران با شرایط بند ۸، جداگانه معاف‌اند؛ کمک‌هزینه نقدی فاقد اسناد مأموریت صرفاً با تغییر عنوان معاف نمی‌شود. فهرست و پرداخت باید تا پایان ماه بعد انجام شود. معافیت ۳٬۶۰۰ صرفاً فرض آموزشی است و باید در پرونده واقعی با قانون بودجه همان سال جایگزین شود.');
    await choose('city-payroll-exemptions',
      'هزینه سفر و فوق‌العاده مأموریتِ مستند و مربوط به شغل طبق بند ۶ ماده ۹۱ معاف است؛ مسکن واگذاری در محل کارگاه یا کارخانه برای استفاده کارگران و خانه سازمانی ارزان‌قیمت خارج از محل کارگاه که مورد استفاده کارگران باشد طبق بند ۸ معاف است. کمک‌هزینه نقدی بدون احراز مأموریت و اسناد آن، صرفاً با عنوان مأموریت معاف نمی‌شود.');
    await choose('city-payroll-other-exemptions',
      'بند ۵ ماده ۹۱: حقوق بازنشستگی، وظیفه، مستمری، پایان خدمت، خسارت اخراج، بازخرید خدمت، حق سنوات و حقوق مرخصی استفاده‌نشده معاف‌اند؛ بند ۹: وجوه بیمه بابت جبران خسارت بدنی، معالجه و موارد مشابه معاف است؛ بند ۱۱: خانه سازمانی واگذارشده به مأموران کشوری با مجوز قانونی یا طبق آیین‌نامه خاص معاف است. این موارد را نباید به هر دریافتی بیمه‌ای یا هر خانه سازمانی تعمیم داد؛ معافیت دریافتی شخص و قابل‌قبول بودن هزینه کارفرما طبق ماده ۱۴۸ مستقل بررسی می‌شوند.');
    await choose('city-payroll-employer-costs',
      'ماده ۱۴۸ بند ۲: حقوق و مزد و مزایای مستمر و غیرمستمر متناسب با خدمت و مقررات استخدامی، هزینه‌های بهداشتی و درمانی و وجوه بیمه سلامت، عمر و حوادث ناشی از کار کارکنان، در چارچوب شرایط قانونی قابل بررسی‌اند. پرداخت‌های بازنشستگی، وظیفه، پایان خدمت، خسارت اخراج و بازخرید نیز طبق مقررات استخدامی/قوانین مربوط و فقط مازاد بر مانده ذخیره مربوط قابل قبول‌اند. ذخیره پایان خدمت نیز فقط در حدود فرمول و شرایط جزء «و» بند ۲ ماده ۱۴۸ (معادل یک ماه آخرین حقوق و مابه‌التفاوت تعدیل حقوق سنوات قبل) بررسی می‌شود؛ پرداخت واقعی و ذخیره‌گیری را دوباره‌کاری و دو بار کسر نکن. وجوه تأمین اجتماعی طبق مقررات و پس‌انداز کارکنان تا سقف ۳٪ حقوق سالانه با رعایت آیین‌نامه جزء «هـ» جداگانه بررسی می‌شوند.');
    await choose('city-payroll-reconciliation',
      'فهرست مالیات حقوق را با دفتر حقوق، حساب‌های پرداختنی کارکنان و گردش بانکی به تفکیک شخص و ماه تطبیق بده؛ تفاوت تاریخ ثبت، تخصیص و پرداخت را جداگانه بررسی کن. پرداخت یا تخصیص مشمولِ خارج از فهرست، مزایای غیرنقدی ثبت‌نشده و پرداخت شخص ثالث را شناسایی و اصلاح کن. لیست بیمه تأمین اجتماعی را صرفاً قرینه تطبیقی بدان: مأخذ و اقلام مشمول بیمه با مأخذ مالیات حقوق یکسان فرض نمی‌شوند؛ اقلام اختلافی را با مقررات بیمه و مالیات جداگانه تحلیل کن. مغایرت به‌تنهایی اثبات کتمان درآمد یا تخلف نیست و باید با اسناد و توضیح مسئول حقوق رفع شود.');
    await choose('city-payroll-payment-tracing',
      'هر پرداخت به حساب مدیر، سهامدار، شرکت وابسته، تنخواه‌گردان یا پیمانکار را با ذی‌نفع نهایی، علت پرداخت، قرارداد، صورت‌وضعیت، اسناد انجام کار، ثبت حسابداری و گردش برگشت وجه ردیابی کن. فقط در صورت احراز رابطه استخدامی و ماهیت مزد یا مزایا، پرداخت را درآمد حقوق و مشمول قواعد مواد ۸۳ تا ۸۶ بدان؛ پرداخت به شخص ثالث به‌تنهایی حقوق نیست و تبصره ۱ ماده ۸۶ فقط وقتی اعمال می‌شود که ماهیت پرداخت، درآمد حقوق باشد. مساعده یا وام واقعی، بازپرداخت هزینه مستند و بهای خدمت مستقل را با اسناد و واقعیت اقتصادی جدا کن؛ عنوان‌گذاری صوری یا عبور وجه از حساب وابسته ماهیت واقعی را تغییر نمی‌دهد. هزینه کارفرما نیز جداگانه با معیارهای ماده ۱۴۷ و ماده ۱۴۸ و مدارک مربوط سنجیده شود. مدیر یا صاحب سرمایه شخص حقوقی در صورت داشتن شغل موظف، طبق تبصره ۲ ماده ۱۴۸ کارمند محسوب می‌شود؛ این حکم را به صاحب مؤسسه غیرحقوقی و خانواده او تعمیم نده.');
    await choose('city-payroll-affiliate-gateway',
      'رسیدگی درگاه تجمیعی و اشخاص وابسته (مبالغ میلیون ریال): گزارش درگاه ۶٬۰۰۰ تراکنش ناخالص دارد: ۳٬۶۰۰ مربوط به فروش شرکت اصلی، ۱٬۲۰۰ متعلق به شرکت وابسته با قرارداد نمایندگی/وصول و انتقال بانکی مستند، ۷۰۰ پیش‌دریافت سفارش‌های تحویل‌نشده، ۳۰۰ برگشت وجه، ۱۰۰ تراکنش برگشتی/اعتراض مشتری و ۱۰۰ کارمزد درگاه است. بنابراین تسویه خالص بانکی ۵٬۵۰۰ است. از فروش ۳٬۶۰۰ شرکت اصلی، مبلغ ۲٬۸۰۰ در فاکتورها و دفاتر ثبت شده و ۸۰۰ فروش انجام‌شده اما ثبت‌نشده است که پس از احراز، در دوره مربوط اصلاح می‌شود. مبلغ ۱٬۲۰۰ شرکت وابسته فقط در صورت اثبات مالکیت وجه، قرارداد نمایندگی، صورتحساب صادرکننده واقعی و انتقال وجه، درآمد شرکت اصلی نیست؛ اگر شرکت اصلی اصیل معامله یا ذی‌نفع واقعی باشد، صرف قرارداد صوری نمایندگی کافی نیست. مبلغ ۷۰۰ پیش‌دریافت با سفارش، تعهد تحویل و مانده قرارداد تطبیق شود؛ زمان تحقق درآمد و مأخذ/زمان تعلق ارزش افزوده بر اساس قانون و ماهیت معامله همان دوره تعیین شود. برگشت و اعتراض فقط با شناسه تراکنش و تأیید نهایی پذیرنده کسر می‌شود؛ کارمزد نیز هزینه جداگانه با سند درگاه است و از فروش ناخالص پنهان یا دوباره‌کسر نشود. فروش ثبت‌شده، صورتحساب الکترونیکی، مأخذ و مالیات اظهارنامه ارزش افزوده و دفتر کل را به تفکیک شرکت و دوره تطبیق بده؛ تفاوت اظهارنامه به‌تنهایی اثبات فروش پنهان نیست. نرخ و معافیت VAT را از عنوان صنعت یا شرکت وابسته نتیجه نگیر و برای هر کالا/خدمت و دوره، حکم مربوط را کنترل کن. این سناریو آموزشی است و نتیجه به قرارداد، ذی‌نفع واقعی و اسناد تسویه وابسته است.');
    await choose('city-payroll-bank-reconciliation',
      'تطبیق کارت‌خوان و واریزی بانکی (مبالغ میلیون ریال): مجموع واریزی‌های کارت‌خوان به حساب شخصی مدیر ۳٬۶۰۰ است. از آن، ۲٬۱۰۰ با شناسه تراکنش و فاکتور به فروش ثبت‌شده شرکت وصل می‌شود و نباید دوباره فروش شناسایی شود؛ ۴۵۰ با سفارش، تحویل کالا و تأیید مشتری، فروش شرکت است که در دفاتر و فهرست فروش نیامده و باید در دوره درست بررسی و در صورت احراز، اصلاح شود؛ ۶۰۰ پیش‌دریافت مشتری برای سفارش‌های تحویل‌نشده با قرارداد و مانده تعهد مستند است و نباید بدون بررسی زمان تحقق معامله، خودکار فروش قطعی همین دوره تلقی شود؛ ۳۰۰ انتقال بین حساب‌های خود مدیر است که با گردش مبدأ و مقصد تطبیق می‌شود؛ ۱۵۰ برگشت وجه مشتری با سند برگشت و گردش بانکی تأیید شده است. جمع اجزا ۳٬۶۰۰ است. نتیجه: کل واریزی کارت‌خوان مساوی فروش مشمول مالیات نیست؛ اما وجوه مشتریِ مربوط به فروش انجام‌شده نیز با عبور از کارت شخصی از تکالیف شرکت خارج نمی‌شود. برای هر تراکنش شناسه پذیرنده، تسویه، کارمزد، فاکتور/شناسه مالیاتی، سفارش، تحویل، برگشت، حساب مقصد و ذی‌نفع نهایی را تطبیق بده. پیش‌دریافت را با تعهد قراردادی، زمان تحویل، شناسایی حسابداری و مقررات مالیات بر ارزش افزوده دوره مربوط جداگانه بررسی کن؛ نتیجه VAT را صرفاً از عنوان پیش‌دریافت استنتاج نکن. این سناریو آموزشی است و تشخیص نهایی نیازمند اسناد بانکی و فروش است.');
    await choose('city-payroll-related-accounts',
      'ردیابی حساب جاری مدیر و سهامدار (مبالغ میلیون ریال): طی سال ۲٬۴۰۰ به حساب شخصی مدیرعامل منتقل شده است. از این مبلغ، ۱٬۵۰۰ با مصوبه هیئت‌مدیره، قرارداد قرض، ثبت بدهکار در حساب دریافتنی مدیر و بازپرداخت بانکی ۱٬۲۰۰ مستند است؛ مانده ۳۰۰ باید تا تسویه و احراز شرایط، طلب شرکت باقی بماند و صرف انتقال وجه حقوق نیست. مبلغ ۳۶۰ بابت سفر کاری مدیر با برنامه مأموریت، بلیت و صورتحساب مستند شده و در صورت احراز شرایط بند ۶ ماده ۹۱، هزینه مأموریت معاف است. مبلغ ۲۴۰ بابت هزینه شخصی مدیر از حساب شرکت پرداخت شده؛ اگر رابطه استخدامی و انتفاع شخصی احراز شود، باید به‌عنوان مزیت/پرداخت حقوق طبق مواد ۸۳ تا ۸۶ بررسی و در صورت لزوم در فهرست اصلاحی منظور شود. بنابراین ۲٬۴۰۰ انتقال به حساب مدیر را یکجا حقوق یا هزینه قابل قبول تلقی نکن؛ اجزای آن را با اسناد، مانده حساب، برگشت وجه و ماهیت واقعی تفکیک کن. از انتقال ۲٬۴۰۰، مبلغ ۳۰۰ نیز در این سناریو هنوز فاقد توضیح قطعی است و باید تا ارائه سند در حساب مغایرت/مطالبات تحت رسیدگی بماند، نه اینکه خودکار حقوق یا هزینه شود. پرداخت به حساب سهامدار یا شرکت وابسته نیز به‌تنهایی نه درآمد حقوق است و نه هزینه قابل قبول؛ ذی‌نفع نهایی، قرارداد، تصویب، خدمت واقعی و گردش برگشت باید احراز شود. این سناریو آموزشی است و نتیجه حقوقی تابع واقعیت و مدارک پرونده است.');
    await choose('city-payroll-numeric-reconciliation',
      'تطبیق عددی (همه مبالغ میلیون ریال): دفتر و فهرست حقوق ناخالص ۶٬۳۰۰ است؛ پرداخت خالص بانکی ۵٬۸۵۰ به‌علاوه مالیات کسرشده ۴۵۰ دقیقاً ۶٬۳۰۰ می‌شود. حق بیمه سهم کارفرما ۱٬۲۰۰ جدا از حقوق ناخالص است. علاوه بر آن، پاداش ۲۴۰ به کارمند از تنخواه پرداخت و با مجوز و رسید دریافت تأیید شده اما در فهرست حقوق نیامده؛ این مبلغ با احراز ماهیت پاداش، به پرداخت‌های حقوق اضافه و آثار مالیاتی آن با معافیت‌ها و نرخ‌های سال مربوط محاسبه شود. بازپرداخت مأموریت ۹۰ دارای اسناد سفر و ارتباط شغلی است و با احراز شرایط بند ۶ ماده ۹۱ حقوق نیست. مساعده ۱۵۰ در حساب دریافتنی کارکنان ثبت و قابل تسویه است؛ تا وقتی ماهیت وام/مساعده واقعی مستند است، آن را حقوق تلقی نکن. حق‌الزحمه پیمانکار مستقل ۱۲۰ با قرارداد، خروجی و تحویل خدمت مستند شده و صرف پرداخت به شخص حقیقی، آن را حقوق نمی‌کند؛ ماهیت رابطه و تکالیف مستقل مالیاتی جداگانه بررسی شود. جمع خروجی‌های بانکی و تنخواه در این تطبیق ۸٬۱۰۰ = ۵٬۸۵۰ + ۴۵۰ + ۱٬۲۰۰ + ۲۴۰ + ۹۰ + ۱۵۰ + ۱۲۰ است؛ از جمع دوباره مالیات کسرشده یا بیمه کارفرما در پایه حقوق خودداری کن. این ارقام صرفاً سناریوی آموزشی‌اند و نرخ/معافیت سالانه باید جداگانه احراز شود.');
    await tester.ensureVisible(find.byKey(const ValueKey('city-check-payroll-audit-case')));
    await _tapVisible(tester, find.byKey(const ValueKey('city-check-payroll-audit-case')));
    await tester.pumpAndSettle();
    expect(find.textContaining('درست است'), findsOneWidget);
    expect(find.textContaining('۵۵۹ میلیون ریال'), findsWidgets);
    expect(find.textContaining('۱۲۹ میلیون ریال'), findsWidgets);
    expect(find.textContaining('۸٬۱۰۰ میلیون ریال'), findsWidgets);
    expect(find.textContaining('پاداش تأییدشده خارج از فهرست ۲۴۰'), findsWidgets);
    expect(find.textContaining('حساب جاری مدیر و سهامدار'), findsWidgets);
    expect(find.textContaining('مبلغ ۳۰۰ نیز در این سناریو هنوز فاقد توضیح قطعی است'), findsWidgets);
    expect(find.textContaining('تطبیق کارت‌خوان و بانک'), findsWidgets);
    expect(find.textContaining('۴۵۰ فروش احرازشده اما ثبت‌نشده'), findsWidgets);
    expect(find.textContaining('۸۰۰ فروش انجام‌شده اما ثبت‌نشده'), findsWidgets);
    expect(find.textContaining('درگاه تجمیعی و شرکت وابسته'), findsWidgets);
    expect(tester.takeException(), isNull);
  });


  testWidgets('Contractor tax case distinguishes repealed Article 104 and Article 86 withholding',
      (tester) async {
    tester.view.physicalSize = const Size(900, 6000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-contractor-tax-case')));
    await tester.pumpAndSettle();
    expect(find.text('رسیدگی مالیات تکلیفی و پیمانکاری | پرونده ۱۴۰۵-۰۳۶'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-contractor-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await _tapVisible(tester, find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, String option) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await _tapVisible(tester, find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.text(option).last);
      await tester.pumpAndSettle();
    }
    await choose('city-contractor-classification',
      'قرارداد ۱۲٬۰۰۰ میلیون ریالی با شرکت پیمانکار: ماده ۱۰۴ و تبصره‌های آن به موجب بند ۲۵ اصلاحیه ۱۳۹۴ حذف شده است؛ بنابراین صرف عنوان پیمانکاری، مجوز کسر علی‌الحساب عمومی ۵٪ طبق ماده ۱۰۴ سابق نیست. درآمد شرکت پیمانکار تابع مقررات مالیات اشخاص حقوقی از جمله ماده ۱۰۵ است.');
    await choose('city-contractor-withholding',
      'حق‌الزحمه ۱٬۰۰۰ میلیون ریالی شخص حقیقی، در این سناریو با احراز ماهیت درآمد حقوق و پرداخت از سوی شخصی غیر از پرداخت‌کننده اصلی حقوق، مشمول تبصره ۱ ماده ۸۶ است: با فرض نبود معافیت قابل اعمال به‌جز معافیت ماده ۸۴ که در این حکم قابل استفاده نیست، مالیات مقطوع ۱۰٪ برابر ۱۰۰ میلیون ریال است. این حکم را نباید به هر قرارداد با شخص حقیقی بدون احراز ماهیت پرداخت تعمیم داد.');
    await choose('city-contractor-compliance',
      'برای شرکت پیمانکار: قرارداد، صورت‌وضعیت تأییدشده، صورت‌حساب، تحویل کار، پرداخت‌ها و ثبت درآمد/هزینه را تطبیق بده و مالیات عملکرد را در چارچوب مواد ۱۰۵ و ۱۱۰ بررسی کن؛ کسر ۵٪ بر مبنای ماده ۱۰۴ سابق را مطالبه نکن. مالیات بر ارزش افزوده را مستقل از مالیات عملکرد بررسی کن: مأخذ و زمان تعلق را با ماده ۵ و نرخ را با ماده ۷ و مقررات دوره مربوط تطبیق بده؛ معافیت فقط با احراز انطباق خدمت با ماده ۹ اعمال می‌شود و صرف عنوان پیمانکاری معافیت ایجاد نمی‌کند. برای پرداخت شخص حقیقی در این سناریو، چون ماهیت پرداخت درآمد حقوق موضوع قانون مالیات‌های مستقیم فرض شده، خدمت مشمول جزء ۴ بند «ب» ماده ۹ قانون ارزش افزوده از مالیات و عوارض معاف است؛ این معافیت را به کل قرارداد شرکت تعمیم نده. در قرارداد شرکت تأمین نیروی انسانی نیز فقط بخش حقوق و دستمزد، با تأیید میزان آن توسط سازمان بیمه‌گر، طبق تبصره همان جزء معاف است. برای حق‌الزحمه شخص حقیقی: هنگام پرداخت کسر، فهرست مشخصات و مبلغ را تهیه و مالیات را حداکثر تا پایان ماه بعد پرداخت کن؛ در صورت عدم کسر/پرداخت، مسئولیت پرداخت و جرایم طبق تبصره ۱ ماده ۸۶ متوجه پرداخت‌کننده است.');
    await tester.ensureVisible(find.byKey(const ValueKey('city-check-contractor-tax-case')));
    await _tapVisible(tester, find.byKey(const ValueKey('city-check-contractor-tax-case')));
    await tester.pumpAndSettle();
    expect(find.textContaining('تحلیل درست است'), findsOneWidget);
    expect(find.textContaining('۱۰۰ میلیون ریال'), findsWidgets);
    expect(tester.takeException(), isNull);
  });


  testWidgets('Rental tax case calculates taxable rent and corporate tenant withholding',
      (tester) async {
    tester.view.physicalSize = const Size(900, 6000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-rental-tax-case')));
    await tester.pumpAndSettle();
    expect(find.text('رسیدگی مالیات اجاره املاک | پرونده ۱۴۰۵-۰۳۷'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-rental-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await _tapVisible(tester, find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, String option) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await _tapVisible(tester, find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.text(option).last);
      await tester.pumpAndSettle();
    }
    await choose('city-rental-base',
      'اجاره نقدی سالانه ۲۴٬۰۰۰ میلیون ریال است؛ با کسر ۲۵٪ موضوع ماده ۵۳، درآمد مشمول مالیات اجاره ۱۸٬۰۰۰ میلیون ریال خواهد بود. این کسر قانونی جایگزین رسیدگی به واقعی بودن قرارداد و مبلغ اجاره نیست.');
    await choose('city-rental-tax',
      'موجر شخص حقوقی ایرانی است؛ با فرض نبود معافیت یا نرخ خاص، مالیات عملکرد اجاره با نرخ ۲۵٪ ماده ۱۰۵ برابر ۴٬۵۰۰ میلیون ریال در سال است (۱۸٬۰۰۰ × ۲۵٪).');
    await choose('city-rental-duty',
      'مستأجر شخص حقوقی مشمول تبصره ۹ ماده ۵۳ است؛ باید مالیات موضوع فصل اجاره را از اجاره‌بهای پرداختی کسر کند، تا پایان ماه بعد به اداره امور مالیاتی محل وقوع ملک بپردازد و رسید را به موجر تحویل دهد. در فرض اجاره یکنواخت و موجر حقوقی، مبلغ محاسباتی ماهانه ۳۷۵ میلیون ریال است.');
    await choose('city-rental-conclusion',
      'اجاره ماهانه ۲٬۰۰۰ میلیون ریال؛ کسر قانونی ۲۵٪؛ درآمد مشمول ماهانه ۱٬۵۰۰ میلیون ریال؛ مالیات ماهانه با نرخ ۲۵٪ برای موجر حقوقی ۳۷۵ میلیون ریال. جمع سالانه ۴٬۵۰۰ میلیون ریال. پرداخت و ارائه رسید در مهلت تبصره ۹ ماده ۵۳ تا پایان ماه بعد کنترل شود.');
    await tester.ensureVisible(find.byKey(const ValueKey('city-check-rental-tax-case')));
    await _tapVisible(tester, find.byKey(const ValueKey('city-check-rental-tax-case')));
    await tester.pumpAndSettle();
    expect(find.textContaining('درست است'), findsOneWidget);
    expect(find.textContaining('۴٬۵۰۰ میلیون ریال'), findsWidgets);
    expect(tester.takeException(), isNull);
  });


  testWidgets('VAT chain audit verifies credit eligibility and referenced return/void invoices',
      (tester) async {
    tester.view.physicalSize = const Size(900, 6500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-vat-chain-case')));
    await tester.pumpAndSettle();
    expect(find.text('رسیدگی زنجیره معاملات و اعتبار VAT | پرونده ۱۴۰۵-۰۳۸'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-vat-chain-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await _tapVisible(tester, find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, String option) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await _tapVisible(tester, find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.text(option).last);
      await tester.pumpAndSettle();
    }
    await choose('city-vat-chain-credit',
      'اعتبار ۱٬۲۰۰ میلیون ریالی فقط برای صورتحساب الکترونیکی نوع اول صادرشده توسط فروشنده دارای شرایط لازم و با تأیید خریدار مؤدی قابل پذیرش است؛ نوع صورتحساب و وضعیت کارپوشه و تأیید خریدار باید احراز شود.');
    await choose('city-vat-chain-return',
      'برای کاهش بخشی از کالا، فروشنده باید صورتحساب برگشت از فروش با ارجاع به شماره منحصر‌به‌فرد مالیاتی صورتحساب مرجع صادر کند و مقدار کالا در آن از صورتحساب مرجع کمتر باشد. در برگشت تمام اقلام، صورتحساب ابطالی لازم است.');
    await choose('city-vat-chain-void',
      'ابطال صورتحساب در موارد مقرر از جمله تغییر اطلاعات خریدار، برگشت تمام اقلام یا احراز عدم تحقق معامله با اسناد مثبته توسط فروشنده انجام می‌شود؛ صورتحساب ابطالی قابل اصلاح نیست. رد خریدار به‌تنهایی جایگزین ابطال فروشنده نیست.');
    await choose('city-vat-chain-net',
      'مالیات و عوارض خروجی پس از برگشت مستند ۲۰۰ میلیون ریالی برابر ۲٬۲۰۰ میلیون ریال است. پس از کسر اعتبار خرید قابل قبول ۱٬۲۰۰ میلیون ریالی، مانده این محاسبه ۱٬۰۰۰ میلیون ریال خواهد بود؛ مشروط به احراز تمام شرایط اعتبار و نبود تعدیلات دیگر.');
    await tester.ensureVisible(find.byKey(const ValueKey('city-check-vat-chain-case')));
    await _tapVisible(tester, find.byKey(const ValueKey('city-check-vat-chain-case')));
    await tester.pumpAndSettle();
    expect(find.textContaining('درست است'), findsOneWidget);
    expect(find.textContaining('۱٬۰۰۰ میلیون ریال'), findsWidgets);
    expect(tester.takeException(), isNull);
  });


  testWidgets('Shell company investigation separates red flags from criminal proof',
      (tester) async {
    tester.view.physicalSize = const Size(900, 7000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-shell-company-case')));
    await tester.pumpAndSettle();
    expect(find.text('کشف معاملات غیرواقعی و شرکت صوری | پرونده ۱۴۰۵-۰۳۹'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-shell-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await _tapVisible(tester, find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, String option) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await _tapVisible(tester, find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.text(option).last);
      await tester.pumpAndSettle();
    }
    await choose('city-shell-reality',
      'صرف نشانی مشترک، مدیر مشترک، سرمایه اندک یا نبود انبار مستقل برای اثبات صوری بودن معامله کافی نیست. باید تحویل کالا/خدمت، توان و فعالیت واقعی طرفین، مکاتبات، حمل، موجودی و جریان وجوه با هم سنجیده شوند.');
    await choose('city-shell-evidence',
      'در این پرونده، فقدان تحویل کالا، نبود اسناد حمل و انبار، گردش وجه رفت‌وبرگشتی در همان روز، بازگشت وجه به حساب مرتبط با فروشنده و تأیید کتبی مدیر اسمی مبنی بر عدم اطلاع از معامله، قرائن هم‌افزا هستند؛ اصالت و انتساب هر مدرک باید مستقلاً احراز شود.');
    await choose('city-shell-tax',
      'تا پیش از احراز واقعیت معامله و انتساب اسناد، صرفاً مغایرت‌ها و هزینه/اعتبار مورد اختلاف ثبت می‌شود. در صورت احراز عدم تحقق معامله، آثار مالیاتی آن در رسیدگی عملکرد و ارزش افزوده جداگانه و با رعایت مقررات مربوط تعیین می‌شود؛ مطالبه مالیات جایگزین اثبات جرم نیست.');
    await choose('city-shell-referral',
      'ارجاع کیفری فقط در صورت انطباق رفتار احرازشده با یکی از عناوین ماده ۲۷۴ و وجود ادله کافی انجام می‌شود. گزارش باید رفتار، شخص منتسب‌الیه، اسناد اصیل، رابطه سببیت و مستند قانونی را روشن کند؛ مسئولیت شخص حقوقی مانع مسئولیت شخص حقیقی مرتکب نیست (ماده ۲۷۵).');
    await tester.ensureVisible(find.byKey(const ValueKey('city-check-shell-company-case')));
    await _tapVisible(tester, find.byKey(const ValueKey('city-check-shell-company-case')));
    await tester.pumpAndSettle();
    expect(find.textContaining('درست است'), findsOneWidget);
    expect(find.textContaining('۲۷۴'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Government contractor audit reconciles progress statements, VAT timing and public employer duties',
      (tester) async {
    tester.view.physicalSize = const Size(900, 7500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-government-contract-case')));
    await tester.pumpAndSettle();
    expect(find.text('رسیدگی جامع قرارداد پیمانکاری دولتی | پرونده ۱۴۰۵-۰۴۰'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-government-contract-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await _tapVisible(tester, find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, String option) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await _tapVisible(tester, find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.text(option).last);
      await tester.pumpAndSettle();
    }
    await choose('city-government-contract-timing',
      'در قرارداد پیمانکاری غیرنقدی، تاریخ تعلق مالیات و عوارض فروش اصولاً تاریخ صدور صورتحساب است؛ اما با رعایت تبصره ۱ ماده ۴، پرداخت مالیات فروش متناسب با ثمن دریافتی/مبلغ پرداختی کارفرما تا زمان پرداخت قابل تأخیر است. برای بخش پرداخت‌نشده، جریمه تأخیر تا زمان پرداخت مالیات فروش توسط خریدار/کارفرما اعمال نمی‌شود.');
    await choose('city-government-contract-employer',
      'کارفرمای دولتی مشمول ماده ۵ قانون مدیریت خدمات کشوری یا ماده ۲۹ قانون برنامه ششم باید اصل قرارداد پیمانکاری و همه پرداخت‌ها را در سامانه مؤدیان ثبت کند و همزمان با هر پرداخت، مالیات و عوارض متناسب را به پیمانکار بپردازد. اگر از پرداخت مالیات و عوارض خودداری کند، پس از مهلت قانونی اصل و جرایم از کارفرما وصول و اصل مالیات به حساب پیمانکار منظور می‌شود.');
    await choose('city-government-contract-reconcile',
      'صورت‌وضعیت تأییدشده، صورتحساب الکترونیکی، مبلغ ناخالص کارکرد، پیش‌پرداخت مستهلک‌شده، کسور قراردادی و مبلغ خالص پرداختی باید ردیف‌به‌ردیف تطبیق داده شوند. سپرده حسن انجام کار و کسور تضمینی را از مبلغ کارکرد و مالیات مندرج در صورتحساب جدا ثبت کن؛ صرف نگهداری سپرده به‌تنهایی صورتحساب یا مالیات متعلق را باطل نمی‌کند.');
    await choose('city-government-contract-credit',
      'اعتبار مالیاتی خرید کارفرما بابت معامله غیرنقدی تا زمان پرداخت مالیات و عوارض فروش به پیمانکار منظور نمی‌شود. مبلغ اعتبار باید با پرداخت واقعی مالیات و عوارض متناظر و اسناد صورتحساب/پرداخت تطبیق داده شود؛ از ثبت اعتبار زودهنگام برای بخش پرداخت‌نشده خودداری کن.');
    await choose('city-government-contract-tax',
      'مالیات عملکرد شرکت پیمانکار را جدا از مالیات و عوارض ارزش افزوده بررسی کن: درآمد و هزینه واقعی، صورت‌وضعیت‌های تأییدشده، درآمد تحقق‌یافته، پیش‌دریافت‌ها، کسور و دفاتر را تطبیق بده. صرف عنوان پیمانکاری مجوز کسر ۵٪ بر مبنای ماده ۱۰۴ سابق نیست؛ ماده ۱۰۴ حذف شده و هیچ نرخ یا کسور تکلیفی دیگری بدون احراز حکم خاص و ماهیت پرداخت اعمال نمی‌شود.');
    await tester.ensureVisible(find.byKey(const ValueKey('city-check-government-contract-case')));
    await _tapVisible(tester, find.byKey(const ValueKey('city-check-government-contract-case')));
    await tester.pumpAndSettle();
    expect(find.textContaining('تحلیل درست است'), findsOneWidget);
    expect(find.textContaining('تبصره ۳ ماده ۴'), findsWidgets);
    expect(tester.takeException(), isNull);
  });


  testWidgets('Import audit reconciles customs base, VAT credit, inventory and domestic sales',
      (tester) async {
    tester.view.physicalSize = const Size(900, 8500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-import-audit-case')));
    await tester.pumpAndSettle();
    expect(find.text('رسیدگی واردات، گمرک و اعتبار مالیاتی | پرونده ۱۴۰۵-۰۴۱'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-import-audit-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await _tapVisible(tester, find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, String option) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await _tapVisible(tester, find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.text(option).last);
      await tester.pumpAndSettle();
    }
    await choose('city-import-customs-base',
      'طبق ماده ۶ قانون مالیات بر ارزش افزوده، مأخذ مالیات و عوارض واردات کالا مجموع ارزش گمرکی موضوع ماده ۱۴ قانون امور گمرکی و حقوق ورودی (حقوق گمرکی و سود بازرگانی) است؛ خود مالیات و عوارض واردات جزء حقوق ورودی محسوب نمی‌شود. در پرونده: ۱۰٬۰۰۰ + ۲٬۰۰۰ = ۱۲٬۰۰۰ میلیون ریال.');
    await choose('city-import-credit',
      'مالیات و عوارض پرداخت‌شده در گمرک را فقط با پروانه/رسید قطعی پرداخت و اسناد واردات تطبیق بده؛ اعتبار آن در فعالیت مشمول و با رعایت شرایط قانونی و نسبت به فعالیت‌های معاف/مختلط قابل پذیرش است. صرف ثبت سفارش یا اظهارنامه بدون احراز پرداخت، دلیل کافی برای اعتبار پرداخت‌شده نیست.');
    await choose('city-import-inventory',
      'تعداد و بهای کالای واردشده را با قبض انبار، رسید انبار شرکت، حواله خروج و موجودی پایان دوره تطبیق بده. حقوق ورودی و مخارج مستقیم قابل انتساب به تحصیل کالا در بهای تمام‌شده/موجودی بررسی می‌شود؛ مالیات بر ارزش افزوده قابل اعتبار را با بهای تمام‌شده مخلوط نکن.');
    await choose('city-import-sales-match',
      'فروش داخلی را با صورتحساب‌های الکترونیکی، خروج انبار، برگشت از فروش، دریافت‌های بانکی و دفاتر تطبیق بده. اختلاف مقدار یا مبلغ ابتدا مغایرت رسیدگی است؛ فروش پنهان یا کتمان درآمد فقط پس از بررسی زمان شناسایی، برگشت، انتقال بین انبارها و اسناد مثبته قابل نتیجه‌گیری است.');
    await choose('city-import-tax-treatment',
      'سه موضوع مستقل است: حقوق ورودی و ارزش گمرکی برای مأخذ واردات؛ مالیات و عوارض پرداختی در گمرک برای اعتبار مالیاتی با رعایت شرایط؛ و درآمد/هزینه و بهای تمام‌شده در مالیات عملکرد. نرخ مالیات و عوارض را از سند معتبر همان تاریخ و نوع کالا استخراج کن و نرخ ثابت فرضی به همه کالاها تعمیم نده.');
    await tester.ensureVisible(find.byKey(const ValueKey('city-check-import-audit-case')));
    await _tapVisible(tester, find.byKey(const ValueKey('city-check-import-audit-case')));
    await tester.pumpAndSettle();
    expect(find.textContaining('درست است'), findsOneWidget);
    expect(find.textContaining('ماده ۶'), findsWidgets);
    expect(tester.takeException(), isNull);
  });


  testWidgets('Manufacturing audit rebuilds material consumption, production cost, inventory and sales reconciliation',
      (tester) async {
    tester.view.physicalSize = const Size(900, 9000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-manufacturing-audit-case')));
    await tester.pumpAndSettle();
    expect(find.text('رسیدگی جامع شرکت تولیدی و صنعتی | پرونده ۱۴۰۵-۰۴۲'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-manufacturing-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await _tapVisible(tester, find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, String option) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await _tapVisible(tester, find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.text(option).last);
      await tester.pumpAndSettle();
    }
    await choose('city-manufacturing-material',
      'مصرف مواد اولیه = موجودی اول دوره ۵۰۰ + خرید ۳٬۰۰۰ − موجودی پایان دوره ۷۰۰ = ۲٬۸۰۰ میلیون ریال. خرید به‌تنهایی مصرف تولید نیست؛ موجودی اول و پایان دوره و برگشت خرید نیز باید کنترل شود.');
    await choose('city-manufacturing-cost',
      'بهای ساخت کالای تکمیل‌شده = کالای در جریان ساخت اول دوره ۳۰۰ + هزینه تولید ۴٬۲۰۰ − کالای در جریان ساخت پایان دوره ۵۰۰ = ۴٬۰۰۰ میلیون ریال. هزینه تولید دوره از مواد مستقیم ۲٬۸۰۰، دستمزد مستقیم ۸۰۰ و سربار ۶۰۰ تشکیل شده است.');
    await choose('city-manufacturing-inventory',
      'بهای تمام‌شده کالای فروش‌رفته = موجودی کالای ساخته‌شده اول دوره ۹۰۰ + بهای ساخت کالای تکمیل‌شده ۴٬۰۰۰ − موجودی پایان دوره ۱٬۱۰۰ = ۳٬۸۰۰ میلیون ریال. تولید تکمیل‌شده را با گزارش تولید، رسید انبار محصول و شمارش موجودی تطبیق بده.');
    await choose('city-manufacturing-scrap',
      'ضایعات عادی و غیرعادی را از هم تفکیک کن؛ مقدار، علت، نرخ ضایعات استاندارد، فروش ضایعات و وصول وجه باید مستند باشد. ارزش ضایعات را بدون تعیین رویه حسابداری و جلوگیری از دوباره‌شماری، خودکار از بهای ساخت کسر یا به‌عنوان فروش مستقل اضافه نکن.');
    await choose('city-manufacturing-sales',
      'فروش خالص دفاتر ۵٬۰۰۰ میلیون ریال است. صورتحساب‌های الکترونیکی ۴٬۸۵۰ و برگشت مستند ۱۵۰، فروش خالص سامانه‌ای ۴٬۷۰۰ را نشان می‌دهد؛ اختلاف ۳۰۰ میلیون ریالی نیازمند تطبیق تاریخ شناسایی، صورتحساب اصلاحی/ابطالی، ارسال امانی، خروج انبار و ثبت دفاتر است و به‌تنهایی اثبات کتمان فروش نیست.');
    await tester.ensureVisible(find.byKey(const ValueKey('city-check-manufacturing-audit-case')));
    await _tapVisible(tester, find.byKey(const ValueKey('city-check-manufacturing-audit-case')));
    await tester.pumpAndSettle();
    expect(find.textContaining('تحلیل درست است'), findsOneWidget);
    expect(find.textContaining('۴٬۰۰۰ میلیون ریال'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Knowledge-based company audit separates eligible revenue, expenses and R&D tax credit',
      (tester) async {
    tester.view.physicalSize = const Size(900, 9000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-knowledge-based-audit-case')));
    await tester.pumpAndSettle();
    expect(find.text('رسیدگی مالیاتی شرکت‌های دانش‌بنیان | پرونده ۱۴۰۵-۰۴۳'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-knowledge-based-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await _tapVisible(tester, find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, String option) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await _tapVisible(tester, find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.text(option).last);
      await tester.pumpAndSettle();
    }
    await choose('city-kb-certificate',
      'گواهی دانش‌بنیان به‌تنهایی تمام درآمد شرکت را معاف نمی‌کند. اعتبار گواهی، نوع شرکت و محصول/خدمت تأییدشده، تاریخ شروع و پایان تأیید و فهرست ابلاغی برای سال عملکرد را جداگانه احراز کن؛ فروش پیش از تاریخ تأیید یا محصول خارج از فهرست را خودکار مشمول حمایت فرض نکن.');
    await choose('city-kb-revenue-split',
      'درآمدها را تفکیک کن: محصول الفِ تأییدشده پس از تاریخ تأیید ۶٬۰۰۰؛ همان محصول پیش از تأیید ۱٬۰۰۰؛ محصول بِ تأییدنشده ۳٬۰۰۰؛ خدمات مشاوره عادی ۲٬۰۰۰؛ فروش مجدد تجهیزات ۱٬۰۰۰ و قرارداد تحقیق‌وتوسعه ۲٬۰۰۰ میلیون ریال. فقط درآمدهای واجد شرایط و تأییدشده در چارچوب مقررات مربوط بررسی می‌شوند؛ کل فروش شرکت معاف نیست.');
    await choose('city-kb-expenses',
      'هزینه‌های مستقیم هر فعالیت را به همان فعالیت منتسب کن و سربار مشترک را با مبنای منطقی، مستند و یکنواخت تخصیص بده. هزینه‌های مربوط به درآمد معاف و مشمول را مخلوط نکن؛ حقوق، مواد، پیمانکار، استهلاک و هزینه‌های مشترک باید با دفاتر و اسناد پشتیبان تطبیق داده شوند.');
    await choose('city-kb-r-and-d',
      'قرارداد تحقیق‌وتوسعه ۲٬۰۰۰ و هزینه‌های مستند ۱٬۲۰۰ میلیون ریالی را جداگانه بررسی کن: موضوع، خروجی فنی، طرف قرارداد، پرداخت، ثبت حسابداری و تأیید مرجع ذی‌صلاح لازم است. معافیت درآمد ناشی از فعالیت واجد شرایط و اعتبار مالیاتی تحقیق‌وتوسعه موضوع بند «ب» ماده ۱۱ قانون جهش تولید دانش‌بنیان دو سازوکار متفاوت‌اند؛ اعتبار را خودکار و بدون تأیید و شرایط قانونی منظور نکن.');
    await choose('city-kb-tax-benefit',
      'مبنای بررسی، بند «الف» ماده ۳ قانون حمایت از شرکت‌ها و مؤسسات دانش‌بنیان، مقررات اجرایی و مصوبات معتبر شورای راهبری در سال عملکرد است. مدت پانزده‌ساله، نوع محصول، سطح/نوع تأیید، حدود و شرایط مصوبه و تاریخ اعتبار را احراز کن؛ برای محصولات نوع ۲ یا پرونده‌های دارای نصاب و سقف ویژه، محدودیت‌های مصوبه و هزینه تحقیق‌وتوسعه تأییدشده را کنترل کن و حکم یک سال را به سال دیگر تعمیم نده.');
    await tester.ensureVisible(find.byKey(const ValueKey('city-check-knowledge-based-audit-case')));
    await _tapVisible(tester, find.byKey(const ValueKey('city-check-knowledge-based-audit-case')));
    await tester.pumpAndSettle();
    expect(find.textContaining('درست است'), findsOneWidget);
    expect(find.textContaining('۱۵٬۰۰۰ میلیون ریال'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Contractor progress audit reconciles contract, progress, advance, retention and VAT timing',
      (tester) async {
    tester.view.physicalSize = const Size(900, 9000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-contractor-progress-audit-case')));
    await tester.pumpAndSettle();
    expect(find.text('رسیدگی مالیاتی شرکت‌های پیمانکاری و صورت‌وضعیت‌ها | پرونده ۱۴۰۵-۰۴۴'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-contractor-progress-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await _tapVisible(tester, find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, String option) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await _tapVisible(tester, find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.text(option).last);
      await tester.pumpAndSettle();
    }
    await choose('city-cp-contract',
      'قرارداد ۳۰٬۰۰۰ میلیون ریالی و الحاقیه‌ها را با موضوع، مبلغ، مدت، تعدیل، دامنه کار و کارفرما تطبیق بده. مبلغ قرارداد به‌تنهایی درآمد تحقق‌یافته یا فروش قطعی دوره نیست؛ کار انجام‌شده، تأییدشده و تعهدات باقیمانده را جدا کن.');
    await choose('city-cp-progress',
      'صورت‌وضعیت ناخالص تأییدشده ۱۸٬۰۰۰ میلیون ریال است. آن را با گزارش پیشرفت، صورت‌جلسه تحویل، مقادیر کارکرد و ثبت حسابداری تطبیق بده؛ صورت‌وضعیت تأییدنشده ۲٬۰۰۰ را بدون بررسی شرایط شناسایی درآمد، قطعی تلقی نکن.');
    await choose('city-cp-vat',
      'برای دوره ارزش افزوده، صورتحساب الکترونیکی و تاریخ تعلق مالیات را با ماهیت نقدی/غیرنقدی قرارداد تطبیق بده. در قرارداد غیرنقدی، تاریخ صدور صورتحساب مبنای تعلق است؛ امکان پرداخت متناسب با دریافت مابه‌ازا فقط در حدود تبصره ۱ ماده ۴ قانون و شرایط آن بررسی می‌شود. در قرارداد با دستگاه عمومی، تکالیف ثبت قرارداد و پرداخت‌های موضوع تبصره ۳ ماده ۴ جداگانه کنترل شود. نرخ را برای سال و نوع عرضه احراز کن و از فرض نرخ ثابت خودداری کن.');
    await choose('city-cp-advance',
      'از صورت‌وضعیت ناخالص ۱۸٬۰۰۰، استهلاک پیش‌پرداخت ۱٬۸۰۰، سپرده حسن انجام کار ۹۰۰ و کسور قراردادی مستند ۳۰۰ کسر شده و خالص پرداخت ۱۵٬۰۰۰ میلیون ریال است. پیش‌پرداخت قبلی ۶٬۰۰۰ را دوباره درآمد یا فروش این دوره نشمار؛ استهلاک آن را از دریافت/پرداخت جدید تفکیک کن. سپرده حسن انجام کار و سایر کسور تا زمان تحقق شرایط آزادسازی، با درآمد یا هزینه قطعی یکی نیستند.');
    await choose('city-cp-income',
      'درآمد پیمان را با مبنای تحقق و اسناد کارکرد، نه صرفاً وصول نقدی یا کل مبلغ قرارداد، بررسی کن. هزینه‌های مستقیم و سربار قابل انتساب، صورت‌وضعیت‌ها، تعدیلات، کار در جریان و تعهدات را مستند کن. هزینه قابل قبول باید شرایط مواد ۱۴۷ و ۱۴۸ را داشته باشد؛ درآمد مشمول مالیات شخص حقوقی طبق ماده ۱۰۵ و پس از تعدیلات قانونی تعیین می‌شود. کسور بیمه/قراردادی یا سپرده‌ها را بدون بررسی ماهیت و اسناد، مالیات تکلیفی فرض نکن.');
    await tester.ensureVisible(find.byKey(const ValueKey('city-check-contractor-progress-audit-case')));
    await _tapVisible(tester, find.byKey(const ValueKey('city-check-contractor-progress-audit-case')));
    await tester.pumpAndSettle();
    expect(find.textContaining('تحلیل درست است'), findsOneWidget);
    expect(find.textContaining('۱۸٬۰۰۰ - ۱٬۸۰۰ - ۹۰۰ - ۳۰۰ = ۱۵٬۰۰۰'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Leasing audit separates principal, finance income, early settlement and repossessed assets',
      (tester) async {
    tester.view.physicalSize = const Size(900, 10000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-leasing-audit-case')));
    await tester.pumpAndSettle();
    expect(find.text('رسیدگی مالیاتی شرکت‌های لیزینگ و تأمین مالی | پرونده ۱۴۰۵-۰۶۰'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-leasing-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await _tapVisible(tester, find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, String option) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await _tapVisible(tester, find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.text(option).last);
      await tester.pumpAndSettle();
    }
    await choose('city-leasing-principal', 'مانده اصل قراردادهای اجاره ۲۴٬۰۰۰ میلیون ریال است. قرارداد، بهای نقدی دارایی، مبلغ تأمین مالی، پیش‌پرداخت، جدول اقساط و دریافت‌های بانکی را تطبیق بده. بازپرداخت اصل را از درآمد سود و کارمزد جدا کن؛ کل قسط وصولی را بدون تفکیک، درآمد شرکت تلقی نکن.');
    await choose('city-leasing-interest', 'درآمد سود و اجاره‌بهای تأمین مالی شناسایی‌شده ۳٬۶۰۰ و وصول‌شده ۳٬۱۰۰ میلیون ریال است. نرخ مؤثر، سررسید، دوره قرارداد، جدول اقساط، کارمزدهای مستقل و تعدیلات را بررسی کن. مانده وصول‌نشده را با وضعیت مطالبات، امهال و مبنای شناسایی درآمد تطبیق بده؛ عدم وصول به‌تنهایی حذف خودکار درآمد یا اثبات وصول نیست.');
    await choose('city-leasing-settlement', 'در تسویه زودهنگام، مانده اصل ۸٬۰۰۰، سود تحقق‌یافته تا تاریخ تسویه ۴۵۰ و تخفیف/وجه تسویه ۱۵۰ میلیون ریال است. تاریخ درخواست و پرداخت، فرمول قرارداد، مانده اصل، سود تا روز تسویه، تخفیف و اصلاح/ابطال صورتحساب را بررسی کن؛ سود آتی تحقق‌نیافته را بدون مبنای قراردادی و حسابداری درآمد قطعی دوره ندان.');
    await choose('city-leasing-asset', 'دارایی تملک‌شده بابت عدم ایفای تعهد به ارزش دفتری ۲٬۰۰۰ و فروش بعدی ۲٬۳۵۰ میلیون ریال است. اسناد انتقال مالکیت، ارزیابی، هزینه‌های تملک، استهلاک، قیمت فروش، صورتحساب و وصول وجه را بررسی کن. عایدی فروش را از تسویه اصل بدهی و درآمد اجاره تفکیک کن.');
    await choose('city-leasing-vat', 'نوع قرارداد و مجوز شرکت را احراز کن. طبق جزء ۱۲ بند «ب» ماده ۹ قانون مالیات بر ارزش افزوده، صرفاً سود تسهیلات اعطایی شرکت واسپاری (لیزینگ) دارای مجوز فعالیت از بانک مرکزی به مشتریان (مصرف‌کنندگان) معاف است؛ تبصره همان جزء نیز مقرر می‌کند دارایی‌ها و اموال مورد واگذاری موضوع قرارداد لیزینگ با مشتریان، مشمول این فعالیت نیستند. بنابراین سود تسهیلات، اصل دارایی، کارمزد مستقل، خدمات جانبی و فروش دارایی تملک‌شده را با ماهیت واقعی قرارداد تفکیک کن و معافیت را به شرکت فاقد مجوز یا هر خدمت جانبی تعمیم نده. صورتحساب‌های الکترونیکی، شناسه قرارداد، اقساط و اصلاحیه/ابطال را نیز کنترل کن.');
    await tester.ensureVisible(find.byKey(const ValueKey('city-check-leasing-audit-case')));
    await _tapVisible(tester, find.byKey(const ValueKey('city-check-leasing-audit-case')));
    await tester.pumpAndSettle();
    expect(find.textContaining('رسیدگی درست انجام شد'), findsOneWidget);
    expect(find.textContaining('اصل اقساط، سود و کارمزد'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Bank audit reviews loan income, fees, doubtful debt reserve and related parties',
      (tester) async {
    tester.view.physicalSize = const Size(900, 9000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-bank-audit-case')));
    await tester.pumpAndSettle();
    expect(find.text('رسیدگی مالیاتی بانک‌ها و مؤسسات اعتباری | پرونده ۱۴۰۵-۰۴۵'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-bank-audit-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await _tapVisible(tester, find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, String option) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await _tapVisible(tester, find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.text(option).last);
      await tester.pumpAndSettle();
    }
    await choose('city-bank-income',
      'مانده تسهیلات ۵۰٬۰۰۰ میلیون ریال است. سود قراردادی شناسایی‌شده ۵٬۰۰۰، وصول‌شده ۳٬۸۰۰ و مانده ۱٬۲۰۰ میلیون ریال است. قرارداد، برنامه اقساط، وضعیت سررسید، امهال، وثایق، وصول بعدی و رویه شناسایی درآمد را بررسی کن؛ صرف عدم وصول، به‌تنهایی مجوز حذف خودکار درآمد یا اثبات وصول آن نیست. تفاوت سود تحقق‌یافته، سود معوق و سود مشکوک‌الوصول را با مستندات و ضوابط قابل اعمال دوره تطبیق بده.');
    await choose('city-bank-fees',
      'درآمد کارمزدی ثبت‌شده ۷۰۰ میلیون ریال است. کارمزد افتتاح، تعهد، ضمانت‌نامه، خدمات پرداخت و سایر خدمات را بر اساس قرارداد، تعرفه و زمان ارائه خدمت تفکیک کن؛ کارمزد دریافت‌شده بابت خدمت آتی را بدون بررسی تعهدات و مبنای شناسایی، تماماً درآمد قطعی دوره فرض نکن. وجه التزام مطالبه‌شده ۳۰۰ و وصول‌شده ۱۰۰ میلیون ریال است؛ مانده ۲۰۰ را با قرارداد، تحقق شرط، محاسبه و قابلیت مطالبه مستند کن.');
    await choose('city-bank-reserve',
      'ذخیره حسابداری مطالبات مشکوک‌الوصول ۱٬۵۰۰ میلیون ریال است؛ مانده ذخیره قبلی ۹۰۰ و مطالبات غیرقابل وصول اثبات‌شده در دوره ۱٬۲۰۰ میلیون ریال است. صرف ثبت ذخیره حسابداری یا مدل زیان اعتباری مورد انتظار، به‌تنهایی پذیرش مالیاتی کل ۱٬۵۰۰ را ثابت نمی‌کند. بند ۲۳ ماده ۱۴۸ را با اثبات مطالبات لاوصول و مازاد بر مانده ذخیره تطبیق بده؛ در فرض ارقام پرونده، مازاد قابل بررسی ۳۰۰ میلیون ریال است، نه کل ذخیره ثبت‌شده. شرایط و مدارک هر مطالبه باید جداگانه احراز شود.');
    await choose('city-bank-related',
      'تسهیلات اشخاص مرتبط ۸٬۰۰۰ میلیون ریال است. مالکیت، مدیریت مشترک، مصوبات اعتباری، وثایق، نرخ و شرایط تسهیلات، جریان وجوه و بازپرداخت را با تسهیلات مشتریان مستقل مقایسه کن. رابطه به‌تنهایی اثبات تخلف نیست؛ اما شرایط غیرمتعارف، تضاد منافع یا نبود مستندات می‌تواند ریسک رسیدگی باشد. تسهیلات اعطایی را با درآمد سود، مانده اصل و دریافت‌های بانکی خلط نکن.');
    await choose('city-bank-tax',
      'دفاتر کل و معین، گزارش سامانه تسهیلات، قراردادها، صورتحساب‌ها، گردش حساب، صورت‌های مالی و اظهارنامه عملکرد را تطبیق بده. هزینه سود و کارمزد پرداختی برای عملیات مؤسسه را با بند ۱۸ ماده ۱۴۸ و سایر هزینه‌ها را با شرایط مواد ۱۴۷ و ۱۴۸ بررسی کن. مطالبات لاوصول فقط در چارچوب بند ۲۳ ماده ۱۴۸ و با اثبات و مازاد بر مانده ذخیره بررسی می‌شود. درآمد مشمول مالیات شخص حقوقی پس از تعدیلات قانونی و با رعایت ماده ۱۰۵ تعیین می‌شود؛ هیچ ذخیره یا هزینه‌ای صرفاً به دلیل ثبت حسابداری خودکار پذیرفته نیست.');
    await tester.ensureVisible(find.byKey(const ValueKey('city-check-bank-audit-case')));
    await _tapVisible(tester, find.byKey(const ValueKey('city-check-bank-audit-case')));
    await tester.pumpAndSettle();
    expect(find.textContaining('رسیدگی درست انجام شد'), findsOneWidget);
    expect(find.textContaining('مازاد قابل بررسی طبق بند ۲۳ ماده ۱۴۸: ۳۰۰'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Insurance audit reconstructs taxable income under Article 109',
      (tester) async {
    tester.view.physicalSize = const Size(900, 9000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-insurance-audit-case')));
    await tester.pumpAndSettle();
    expect(find.text('رسیدگی مالیاتی شرکت‌های بیمه | پرونده ۱۴۰۵-۰۴۶'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-insurance-audit-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await _tapVisible(tester, find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, String option) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await _tapVisible(tester, find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.text(option).last);
      await tester.pumpAndSettle();
    }
    await choose('city-insurance-premium',
      'حق بیمه مستقیم دریافتی ۲۰٬۰۰۰ میلیون ریال است؛ برگشتی و تخفیف ۱٬۰۰۰، بنابراین مبلغ خالص ۱۹٬۰۰۰ است. آن را با بیمه‌نامه‌ها، الحاقیه‌ها، وصول بانکی، ابطال و برگشت حق بیمه و تفکیک رشته‌ها تطبیق بده. حق بیمه به‌تنهایی با وجه نقد بانک یا ذخیره فنی یکی نیست؛ اقلام و زمان شناسایی را مطابق ماده ۱۰۹ و مقررات شورای عالی بیمه احراز کن.');
    await choose('city-insurance-reinsurance',
      'حق بیمه اتکایی قبولی وصولی ۲٬۰۰۰ پس از کسر برگشتی ۱۰۰، خالص ۱٬۹۰۰ است. حق بیمه اتکایی واگذاری ۳٬۰۰۰، کارمزد و مشارکت سود اتکایی واگذاری ۳۰۰، بهره سپرده اتکایی نزد بیمه‌گر واگذارکننده ۱۰۰ و بهره سپرده‌های اتکایی واگذاری ۵۰ میلیون ریال است. قراردادهای اتکایی، سهم هر طرف، دوره پوشش، تسویه و اسناد بانکی را تطبیق بده؛ قبولی و واگذاری را با هم تهاتر یا دوباره‌شماری نکن.');
    await choose('city-insurance-claims',
      'خسارت پرداختی بیمه‌های غیرزندگی و بازخرید/سرمایه/مستمری بیمه‌های زندگی ۵٬۰۰۰ میلیون ریال است؛ سهم بیمه‌گران اتکایی از خسارت پرداختی ۸۰۰ میلیون ریال. سهم صندوق تأمین خسارت‌های بدنی از حق بیمه اجباری شخص ثالث ۴۰۰ و سهم مشارکت بیمه‌گذاران در منافع ۳۰۰ میلیون ریال است. پرونده خسارت، رأی/گزارش ارزیابی، رسید پرداخت، قرارداد اتکایی و محاسبه سهم را بررسی کن؛ خسارت برآوردی را با خسارت پرداختی موضوع ماده ۱۰۹ یکی نگیر.');
    await choose('city-insurance-reserve',
      'ذخایر فنی ابتدای سال ۴٬۰۰۰ و پایان سال ۵٬۰۰۰ میلیون ریال است. در الگوی ماده ۱۰۹، ذخایر فنی پایان سال در اقلام کاهنده و ذخایر فنی ابتدای سال در اقلام افزاینده محاسبه می‌شود؛ نوع ذخیره، رشته بیمه و روش محاسبه باید طبق تبصره ۱ ماده ۱۰۹ و آیین‌نامه مصوب مربوط احراز شود. مانده دفتر کل یا ذخیره محاسباتی حسابرس را بدون تطبیق با مبنای قانونی و محاسبات اکچوئری به‌طور خودکار نپذیر.');
    await choose('city-insurance-tax',
      'ماده ۱۰۹ را با تفکیک دقیق اقلام قانونی بازسازی کن. اقلام افزاینده عبارت‌اند از: ذخایر فنی پایان سال مالی قبل؛ حق بیمه مستقیم پس از کسر برگشتی‌ها و تخفیف‌ها؛ حق بیمه اتکایی قبولی پس از کسر برگشتی‌ها؛ کارمزد و مشارکت در سود معاملات اتکایی واگذاری؛ بهره سپرده‌های بیمه اتکایی نزد بیمه‌گر واگذارکننده؛ سهم بیمه‌گران اتکایی بابت خسارت‌های پرداختی مقرر در ماده؛ و سایر درآمدها. اقلام کاهنده عبارت‌اند از: هزینه تمبر قراردادهای بیمه؛ هزینه پزشکی بیمه‌های زندگی؛ کارمزد پرداختی معاملات بیمه مستقیم؛ حق بیمه اتکایی واگذاری؛ سهم صندوق تأمین خسارت‌های بدنی؛ مبالغ پرداختی بابت بازخرید، سرمایه و مستمری بیمه زندگی و خسارت بیمه‌های غیرزندگی؛ سهم مشارکت بیمه‌گذاران در منافع؛ کارمزدها و سهم مشارکت بیمه‌گران در سود معاملات اتکایی قبولی؛ بهره سپرده‌های بیمه اتکایی واگذاری؛ ذخایر فنی پایان سال مالی؛ و سایر هزینه‌ها و استهلاک قابل قبول. در این سناریو، با فرض صحت و عدم هم‌پوشانی اقلام، مجموع افزاینده‌ها ۲۶٬۶۰۰ و مجموع کاهنده‌ها ۱۷٬۰۵۰ و مانده محاسباتی ۹٬۵۵۰ میلیون ریال است. مبلغ ۲٬۰۰۰ میلیون ریال سایر هزینه‌ها و استهلاک در جمع کاهنده‌ها منظور شده است؛ آن را دوباره کسر نکن. مالیات نهایی را بدون کنترل اسناد، ذخایر و مقررات دوره اعلام نکن.');
    await tester.ensureVisible(find.byKey(const ValueKey('city-check-insurance-audit-case')));
    await _tapVisible(tester, find.byKey(const ValueKey('city-check-insurance-audit-case')));
    await tester.pumpAndSettle();
    expect(find.textContaining('تحلیل درست است'), findsOneWidget);
    expect(find.textContaining('مانده ۹٬۵۵۰ میلیون ریال'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Listed company audit separates Article 143 and 143 bis taxes',
      (tester) async {
    tester.view.physicalSize = const Size(900, 10000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-listed-company-audit-case')));
    await tester.pumpAndSettle();
    expect(find.text('رسیدگی مالیاتی شرکت‌های بورسی و فرابورسی | پرونده ۱۴۰۵-۰۴۷'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-listed-company-audit-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await _tapVisible(tester, find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, String option) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await _tapVisible(tester, find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.text(option).last);
      await tester.pumpAndSettle();
    }
    await choose('city-listed-acceptance',
      'شرکت سهامی پذیرفته‌شده در بورس داخلی، در فرض پرونده، مشمول بخشودگی معادل ۱۰٪ از مالیات بر درآمد مربوط از سال پذیرش تا زمان حذف از فهرست است؛ اگر در پایان دوره مالی حداقل ۲۵٪ سهام شناور آزاد با تأیید سازمان داشته باشد، بخشودگی دو برابر می‌شود. برای بازار خارج از بورس، مبنا ۵٪ و با شرط شناوری ۲۵٪، دو برابر آن است. این حکم «کسر از مبلغ مالیات» است، نه کاهش نرخ مالیاتی شرکت؛ پذیرش، استمرار حضور و تأیید سهام شناور را مستند کن.');
    await choose('city-listed-transfer',
      'ارزش فروش سهام و حق تقدم منتقل‌شده در بورس/بازار خارج از بورس دارای مجوز ۱۰٬۰۰۰٬۰۰۰ میلیون ریال است. مالیات مقطوع ماده ۱۴۳ مکرر با نرخ نیم درصد ارزش فروش برابر ۵۰٬۰۰۰ میلیون ریال است. این مالیات از انتقال‌دهنده وصول می‌شود؛ کارگزار آن را هنگام انتقال وصول و واریز کرده و ظرف ده روز رسید و فهرست تعداد و مبلغ فروش را برای اداره مالیاتی ارسال می‌کند. آن را با مالیات بر درآمد شرکت ناشر یا مالیات نقل‌وانتقال سهام در شرکت‌های غیر بورسی خلط نکن.');
    await choose('city-listed-capital',
      'اندوخته صرف سهام شرکت پذیرفته‌شده در بورس ۲٬۰۰۰٬۰۰۰ میلیون ریال است. طبق تبصره ۲ ماده ۱۴۳، اندوخته صرف سهام در شرکت سهامی پذیرفته‌شده در بورس مشمول مالیات مقطوع نیم درصد است؛ مبلغ فرضی ۱۰٬۰۰۰ میلیون ریال بوده و شرکت باید تا پایان ماه بعد از تاریخ ثبت افزایش سرمایه آن را پرداخت کند. افزایش سرمایه از محل آورده نقدی، مطالبات حال‌شده یا سود انباشته را با «اندوخته صرف سهام» یکی نگیر؛ مبنا و آثار هرکدام باید جداگانه مستند شود.');
    await choose('city-listed-dividend',
      'سود سهام مصوب ۱٬۵۰۰٬۰۰۰ میلیون ریال است. صورتجلسه مجمع، سود قابل تقسیم، ثبت بدهی، پرداخت از مسیر شرکت سپرده‌گذاری مرکزی/سامانه مربوط و تطبیق فهرست سهامداران و گردش بانکی را بررسی کن. سود سهام، هزینه قابل قبول برای محاسبه درآمد مشمول مالیات شرکت توزیع‌کننده نیست؛ آن را از هزینه‌های عملیاتی و سود انباشته تفکیک کن. تکلیف صدور صورتحساب الکترونیکی هم‌زمان با تقسیم سود و پرداخت سامانه‌ای ناشر ثبت‌شده را با ماده ۱۶ مکرر قانون پایانه‌های فروشگاهی تطبیق بده.');
    await choose('city-listed-reconcile',
      'برای شرکت پذیرفته‌شده، درآمد مشمول مالیات عملیاتی را مستقل از مالیات مقطوع نقل‌وانتقال سهام سهامداران محاسبه کن. فرض پرونده: درآمد مشمول مالیات پیش از بخشودگی ۲۰٬۰۰۰٬۰۰۰ میلیون ریال و مالیات محاسبه‌شده با نرخ فرضی ۲۵٪ برابر ۵٬۰۰۰٬۰۰۰ میلیون ریال است. در صورت احراز پذیرش در بورس و شرایط ماده ۱۴۳، بخشودگی پایه ۱۰٪ مالیات یعنی ۵۰۰٬۰۰۰ و مالیات پس از بخشودگی ۴٬۵۰۰٬۰۰۰ میلیون ریال می‌شود؛ با احراز حداقل ۲۵٪ سهام شناور آزاد و تأیید سازمان، بخشودگی دو برابر یعنی ۱٬۰۰۰٬۰۰۰ و مالیات پس از بخشودگی ۴٬۰۰۰٬۰۰۰ میلیون ریال است. این ارقام صرفاً مثال آموزشی‌اند؛ برای فرابورس، شرکت‌های حذف‌شده، دوره‌های خاص و نرخ واقعی، حکم و وضعیت همان سال را جداگانه بررسی کن.');
    await tester.ensureVisible(find.byKey(const ValueKey('city-check-listed-company-audit-case')));
    await _tapVisible(tester, find.byKey(const ValueKey('city-check-listed-company-audit-case')));
    await tester.pumpAndSettle();
    expect(find.textContaining('تحلیل درست است'), findsOneWidget);
    expect(find.textContaining('۵۰٬۰۰۰'), findsWidgets);
    expect(find.textContaining('۵۰۰٬۰۰۰'), findsWidgets);
    expect(find.textContaining('۴٬۵۰۰٬۰۰۰'), findsWidgets);
    expect(find.textContaining('۱٬۰۰۰٬۰۰۰'), findsWidgets);
    expect(find.textContaining('۴٬۰۰۰٬۰۰۰'), findsWidgets);
    expect(find.textContaining('حداقل ۲۵٪ سهام شناور آزاد'), findsWidgets);
    expect(tester.takeException(), isNull);
  });


  testWidgets('Logistics audit reconciles freight records, VAT exemption and fleet costs',
      (tester) async {
    tester.view.physicalSize = const Size(900, 11000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-logistics-audit-case')));
    await tester.pumpAndSettle();
    expect(find.text('رسیدگی مالیاتی شرکت‌های حمل‌ونقل و لجستیک | پرونده ۱۴۰۵-۰۵۰'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-logistics-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await _tapVisible(tester, find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, String optionPart) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await _tapVisible(tester, find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.textContaining(optionPart).last);
      await tester.pumpAndSettle();
    }
    await choose('city-logistics-revenue', 'درآمد حمل داخلی و بین‌المللی');
    await choose('city-logistics-vat', 'جزء ۱۳ بند');
    await choose('city-logistics-costs', 'هزینه سوخت ۲٬۴۰۰');
    await choose('city-logistics-subcontract', 'پرداخت به رانندگان');
    await choose('city-logistics-reconcile', 'اطلاعات بارنامه و صورت‌وضعیت');
    await tester.ensureVisible(find.byKey(const ValueKey('city-check-logistics-audit-case')));
    await _tapVisible(tester, find.byKey(const ValueKey('city-check-logistics-audit-case')));
    await tester.pumpAndSettle();
    expect(find.textContaining('رسیدگی درست انجام شد'), findsOneWidget);
    expect(find.textContaining('گزارش آموزشی در بخش آخرین گزارش ذخیره شد'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });


  testWidgets('Pharmaceutical audit checks medicine VAT and expiry records',
      (tester) async {
    tester.view.physicalSize = const Size(900, 11000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-pharma-audit-case')));
    await tester.pumpAndSettle();
    expect(find.text('رسیدگی مالیاتی شرکت‌های دارویی و پخش تجهیزات پزشکی | پرونده ۱۴۰۵-۰۵۱'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-pharma-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await _tapVisible(tester, find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, String optionPart) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await _tapVisible(tester, find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.textContaining(optionPart).last);
      await tester.pumpAndSettle();
    }
    await choose('city-pharma-sales', 'فروش ناخالص دارو');
    await choose('city-pharma-vat', 'بند ۱۵ ماده ۹');
    await choose('city-pharma-inventory', 'موجودی اول دوره');
    await choose('city-pharma-marketing', 'هزینه تبلیغات و بازاریابی');
    await choose('city-pharma-distribution', 'فروش به شرکت‌های پخش');
    await tester.ensureVisible(find.byKey(const ValueKey('city-check-pharma-audit-case')));
    await _tapVisible(tester, find.byKey(const ValueKey('city-check-pharma-audit-case')));
    await tester.pumpAndSettle();
    expect(find.textContaining('رسیدگی درست انجام شد'), findsOneWidget);
    expect(find.textContaining('گزارش آموزشی در بخش آخرین گزارش ذخیره شد'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });


  testWidgets('Construction audit separates Article 59 and 77 liabilities',
      (tester) async {
    tester.view.physicalSize = const Size(900, 11000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-construction-audit-case')));
    await tester.pumpAndSettle();
    expect(find.text('رسیدگی مالیاتی شرکت‌های ساختمانی و انبوه‌سازان | پرونده ۱۴۰۵-۰۵۲'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-construction-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await _tapVisible(tester, find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, String optionPart) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await _tapVisible(tester, find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.textContaining(optionPart).last);
      await tester.pumpAndSettle();
    }
    await choose('city-construction-sales', 'پیش‌فروش و فروش قطعی');
    await choose('city-construction-cost', 'بهای تمام‌شده هر پروژه');
    await choose('city-construction-partner', 'در مشارکت در ساخت');
    await choose('city-construction-vat', 'انتقال قطعی اموال غیرمنقول');
    await choose('city-construction-transfer', 'ماده ۷۷ قانون مالیات‌های مستقیم');
    await tester.ensureVisible(find.byKey(const ValueKey('city-check-construction-audit-case')));
    await _tapVisible(tester, find.byKey(const ValueKey('city-check-construction-audit-case')));
    await tester.pumpAndSettle();
    expect(find.textContaining('رسیدگی درست انجام شد'), findsOneWidget);
    expect(find.textContaining('گزارش آموزشی در بخش آخرین گزارش ذخیره شد'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });


  testWidgets('Export audit checks Article 141 and VAT refund restrictions',
      (tester) async {
    tester.view.physicalSize = const Size(900, 11000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-export-audit-case')));
    await tester.pumpAndSettle();
    expect(find.text('رسیدگی مالیاتی شرکت‌های صادراتی و وارداتی | پرونده ۱۴۰۵-۰۵۳'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-export-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await _tapVisible(tester, find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, String optionPart) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await _tapVisible(tester, find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.textContaining(optionPart).last);
      await tester.pumpAndSettle();
    }
    await choose('city-export-goods', 'صادرات را با پروانه سبز گمرکی');
    await choose('city-export-rate', 'ماده ۱۴۱ قانون مالیات‌های مستقیم');
    await choose('city-export-vat', 'طبق ماده ۱۰ قانون مالیات بر ارزش افزوده');
    await choose('city-export-currency', 'درآمد صادرات و سود تسعیر ارز');
    await choose('city-export-import', 'برای واردات، پروفرما');
    await tester.ensureVisible(find.byKey(const ValueKey('city-check-export-audit-case')));
    await _tapVisible(tester, find.byKey(const ValueKey('city-check-export-audit-case')));
    await tester.pumpAndSettle();
    expect(find.textContaining('رسیدگی درست انجام شد'), findsOneWidget);
    expect(find.textContaining('گزارش آموزشی در بخش آخرین گزارش ذخیره شد'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });


  testWidgets('Digital audit separates platform funds and software VAT',
      (tester) async {
    tester.view.physicalSize = const Size(900, 11000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-digital-audit-case')));
    await tester.pumpAndSettle();
    expect(find.text('رسیدگی مالیاتی شرکت فناوری و کسب‌وکار دیجیتال | پرونده ۱۴۰۵-۰۵۴'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-digital-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await _tapVisible(tester, find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, String optionPart) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await _tapVisible(tester, find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.textContaining(optionPart).last);
      await tester.pumpAndSettle();
    }
    await choose('city-digital-revenue', 'درآمد را به تفکیک اشتراک');
    await choose('city-digital-gateway', 'گزارش درگاه و پرداخت‌یار');
    await choose('city-digital-vat', 'نرم‌افزار، اشتراک، میزبانی');
    await choose('city-digital-costs', 'هزینه تبلیغات، زیرساخت ابری');
    await choose('city-digital-invoices', 'صورتحساب‌های اشتراک و فروش خدمت');
    await tester.ensureVisible(find.byKey(const ValueKey('city-check-digital-audit-case')));
    await _tapVisible(tester, find.byKey(const ValueKey('city-check-digital-audit-case')));
    await tester.pumpAndSettle();
    expect(find.textContaining('رسیدگی درست انجام شد'), findsOneWidget);
    expect(find.textContaining('گزارش آموزشی در بخش آخرین گزارش ذخیره شد'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });


  testWidgets('Telecom audit separates interconnect and taxable service streams',
      (tester) async {
    tester.view.physicalSize = const Size(900, 11000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-telecom-audit-case')));
    await tester.pumpAndSettle();
    expect(find.text('رسیدگی مالیاتی اپراتور ارتباطات و اینترنت | پرونده ۱۴۰۵-۰۵۵'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-telecom-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await _tapVisible(tester, find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, String optionPart) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await _tapVisible(tester, find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.textContaining(optionPart).last);
      await tester.pumpAndSettle();
    }
    await choose('city-telecom-revenue', 'درآمد اشتراک اینترنت و تلفن');
    await choose('city-telecom-interconnect', 'درآمد و هزینه اتصال متقابل');
    await choose('city-telecom-vat', 'برای هر جریان، ماهیت واقعی خدمت');
    await choose('city-telecom-costs', 'هزینه پهنای باند، اجاره دکل');
    await choose('city-telecom-invoices', 'صورتحساب‌های اشتراک و فروش خدمت');
    await tester.ensureVisible(find.byKey(const ValueKey('city-check-telecom-audit-case')));
    await _tapVisible(tester, find.byKey(const ValueKey('city-check-telecom-audit-case')));
    await tester.pumpAndSettle();
    expect(find.textContaining('رسیدگی درست انجام شد'), findsOneWidget);
    expect(find.textContaining('گزارش آموزشی در بخش آخرین گزارش ذخیره شد'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });


  testWidgets('Healthcare audit separates exempt care and ancillary services',
      (tester) async {
    tester.view.physicalSize = const Size(900, 11000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-healthcare-audit-case')));
    await tester.pumpAndSettle();
    expect(find.text('رسیدگی مالیاتی بیمارستان و مراکز تشخیصی | پرونده ۱۴۰۵-۰۵۶'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-healthcare-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await _tapVisible(tester, find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, String optionPart) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await _tapVisible(tester, find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.textContaining(optionPart).last);
      await tester.pumpAndSettle();
    }
    await choose('city-healthcare-revenue', 'درآمد بستری، ویزیت، جراحی');
    await choose('city-healthcare-vat', 'خدمات درمانی، تشخیصی و پیشگیری');
    await choose('city-healthcare-doctors', 'قرارداد پزشک را از نظر رابطه استخدامی');
    await choose('city-healthcare-costs', 'هزینه دارو و ملزومات، تجهیزات مصرفی');
    await choose('city-healthcare-invoices', 'صورتحساب بیمار، بیمه‌گر');
    await tester.ensureVisible(find.byKey(const ValueKey('city-check-healthcare-audit-case')));
    await _tapVisible(tester, find.byKey(const ValueKey('city-check-healthcare-audit-case')));
    await tester.pumpAndSettle();
    expect(find.textContaining('رسیدگی درست انجام شد'), findsOneWidget);
    expect(find.textContaining('گزارش آموزشی در بخش آخرین گزارش ذخیره شد'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });


  testWidgets('Holding audit distinguishes dividend income from other streams',
      (tester) async {
    tester.view.physicalSize = const Size(900, 11000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-holding-audit-case')));
    await tester.pumpAndSettle();
    expect(find.text('رسیدگی مالیاتی هلدینگ سرمایه‌گذاری | پرونده ۱۴۰۵-۰۵۷'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-holding-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await _tapVisible(tester, find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, String optionPart) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await _tapVisible(tester, find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.textContaining(optionPart).last);
      await tester.pumpAndSettle();
    }
    await choose('city-holding-dividend', 'سود سهام و سهم‌الشرکه دریافتی را با مصوبه مجمع');
    await choose('city-holding-loans', 'قرارداد تسهیلات، اصل و مانده بدهی');
    await choose('city-holding-balances', 'حساب‌های دریافتنی و پرداختنی فی‌مابین');
    await choose('city-holding-income', 'درآمد خدمات مدیریت، اجاره، کارمزد ضمانت');
    await choose('city-holding-compliance', 'اطلاعات هویتی، مالی، معاملاتی و سرمایه‌ای');
    await tester.ensureVisible(find.byKey(const ValueKey('city-check-holding-audit-case')));
    await _tapVisible(tester, find.byKey(const ValueKey('city-check-holding-audit-case')));
    await tester.pumpAndSettle();
    expect(find.textContaining('رسیدگی درست انجام شد'), findsOneWidget);
    expect(find.textContaining('گزارش آموزشی در بخش آخرین گزارش ذخیره شد'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });


  testWidgets('International audit checks FX losses and export reporting',
      (tester) async {
    tester.view.physicalSize = const Size(900, 11000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-international-audit-case')));
    await tester.pumpAndSettle();
    expect(find.text('رسیدگی مالیاتی شرکت‌های بین‌المللی و درآمد ارزی | پرونده ۱۴۰۵-۰۵۸'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-international-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await _tapVisible(tester, find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, String optionPart) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await _tapVisible(tester, find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.textContaining(optionPart).last);
      await tester.pumpAndSettle();
    }
    await choose('city-international-fx', 'مانده اول دوره و پایان دوره حساب‌های ارزی');
    await choose('city-international-revenue', 'درآمد صادرات کالا و خدمات را با قرارداد');
    await choose('city-international-expenses', 'هزینه‌های ارزی خدمات خارجی، حمل، بیمه');
    await choose('city-international-imports', 'ثبت سفارش، پروفرما، اظهارنامه و پروانه گمرکی');
    await choose('city-international-system', 'درآمد صادرات، سود تسعیر ارز و سایر درآمدها');
    await tester.ensureVisible(find.byKey(const ValueKey('city-check-international-audit-case')));
    await _tapVisible(tester, find.byKey(const ValueKey('city-check-international-audit-case')));
    await tester.pumpAndSettle();
    expect(find.textContaining('رسیدگی درست انجام شد'), findsOneWidget);
    expect(find.textContaining('گزارش آموزشی در بخش آخرین گزارش ذخیره شد'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });


  testWidgets('Long-term contract audit separates progress certificates and retention',
      (tester) async {
    tester.view.physicalSize = const Size(900, 11000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-long-term-contract-audit-case')));
    await tester.pumpAndSettle();
    expect(find.text('رسیدگی مالیاتی پیمان‌های چندساله و پروژه‌های عمرانی | پرونده ۱۴۰۵-۰۵۹'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-long-term-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await _tapVisible(tester, find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, String optionPart) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await _tapVisible(tester, find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.textContaining(optionPart).last);
      await tester.pumpAndSettle();
    }
    await choose('city-long-term-progress', 'صورت‌وضعیت‌های موقت و قطعی را با کارکرد واقعی');
    await choose('city-long-term-advance', 'پیش‌پرداخت را با شرط قرارداد');
    await choose('city-long-term-retention', 'سپرده حسن انجام کار، کسور بیمه و مالیات');
    await choose('city-long-term-adjustment', 'تعدیل، تغییر مقادیر، دستورکار جدید');
    await choose('city-long-term-vat', 'صورتحساب الکترونیکی قرارداد پیمانکاری را با شناسه قرارداد');
    await tester.ensureVisible(find.byKey(const ValueKey('city-check-long-term-contract-audit-case')));
    await _tapVisible(tester, find.byKey(const ValueKey('city-check-long-term-contract-audit-case')));
    await tester.pumpAndSettle();
    expect(find.textContaining('رسیدگی درست انجام شد'), findsOneWidget);
    expect(find.textContaining('گزارش آموزشی در بخش آخرین گزارش ذخیره شد'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });


  testWidgets('Petrochemical audit checks feedstock yield export FX and repairs',(tester) async {
    tester.view.physicalSize = const Size(900, 11000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MaterialApp(home: RaqtivaTaxEconomyCityPage(preferences: preferences)));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-petrochemical-audit-case')));
    await tester.pumpAndSettle();
    expect(find.text('رسیدگی مالیاتی شرکت‌های پتروشیمی و پالایشگاهی | پرونده ۱۴۰۵-۰۶۱'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-petrochemical-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await _tapVisible(tester, find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key,String part) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await _tapVisible(tester, find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.textContaining(part).last);
      await tester.pumpAndSettle();
    }
    await choose('city-petrochemical-decision-0','خوراک دریافتی، بهای خرید');
    await choose('city-petrochemical-decision-1','نسبت تولید محصول اصلی');
    await choose('city-petrochemical-decision-2','برای هر محصول صادراتی');
    await choose('city-petrochemical-decision-3','فروش ارزی، تاریخ شناسایی درآمد');
    await choose('city-petrochemical-decision-4','هزینه تعمیرات اساسی، تعویض قطعات عمده');
    await tester.ensureVisible(find.byKey(const ValueKey('city-check-petrochemical-audit-case')));
    await _tapVisible(tester, find.byKey(const ValueKey('city-check-petrochemical-audit-case')));
    await tester.pumpAndSettle();
    expect(find.textContaining('رسیدگی درست انجام شد'), findsOneWidget);
    expect(find.textContaining('گزارش آموزشی در بخش آخرین گزارش ذخیره شد'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Petrochemical audit replaces a previously opened specialist case',
      (tester) async {
    tester.view.physicalSize = const Size(900, 11000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-leasing-audit-case')));
    await tester.pumpAndSettle();
    expect(find.textContaining('شرکت‌های لیزینگ'), findsOneWidget);
    await _tapVisible(tester, find.text('بازگشت به اداره'));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-petrochemical-audit-case')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('city-petrochemical-audit-case-panel')), findsOneWidget);
    expect(find.byKey(const ValueKey('city-leasing-audit-case-panel')), findsNothing);
    expect(tester.takeException(), isNull);
  });


  testWidgets('tax audit case start progress persists independently by case',
      (tester) async {
    tester.view.physicalSize = const Size(900, 11000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();

    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('شروع‌شده: 0 از ۴۱'), findsOneWidget);

    await _tapVisible(tester, find.byKey(const ValueKey('city-open-petrochemical-audit-case')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('city-petrochemical-audit-case-panel')), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();

    expect(find.textContaining('شروع‌شده: 1 از ۴۱'), findsOneWidget);
    expect(find.textContaining('تکمیل‌شده: 0 از ۴۱'), findsOneWidget);
    expect(find.textContaining('در حال انجام'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reviewed tax audit documents persist when resuming a case',
      (tester) async {
    tester.view.physicalSize = const Size(900, 11000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();

    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-petrochemical-audit-case')));
    await tester.pumpAndSettle();

    final document = find.byKey(const ValueKey('city-petrochemical-document-0'));
    expect(tester.widget<CheckboxListTile>(document).value, isFalse);
    await _tapVisible(tester, document);
    await tester.pumpAndSettle();
    expect(tester.widget<CheckboxListTile>(document).value, isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-petrochemical-audit-case')));
    await tester.pumpAndSettle();

    final resumedDocument =
        find.byKey(const ValueKey('city-petrochemical-document-0'));
    expect(tester.widget<CheckboxListTile>(resumedDocument).value, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tax audit decision answers persist independently when resuming',
      (tester) async {
    tester.view.physicalSize = const Size(900, 11000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();

    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-petrochemical-audit-case')));
    await tester.pumpAndSettle();

    final decision = find.byKey(const ValueKey('city-petrochemical-decision-0'));
    await tester.ensureVisible(decision);
    await _tapVisible(tester, decision);
    await tester.pumpAndSettle();
    final correctChoice = find.textContaining('خوراک دریافتی، بهای خرید');
    expect(correctChoice, findsOneWidget);
    await _tapVisible(tester, correctChoice);
    await tester.pumpAndSettle();
    expect(tester.widget<DropdownButtonFormField<String>>(decision).initialValue,
        contains('خوراک دریافتی'));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const ValueKey('city-open-petrochemical-audit-case')));
    await tester.pumpAndSettle();

    final resumedDecision =
        find.byKey(const ValueKey('city-petrochemical-decision-0'));
    expect(
      tester.widget<DropdownButtonFormField<String>>(resumedDecision).initialValue,
      contains('خوراک دریافتی'),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('tax audit report archive restores reports independently per case',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'raqtiva_city_progress_v1': jsonEncode({
        'caseProgress': {
          'city-open-petrochemical-audit-case': {
            'started': true,
            'completed': true,
            'report': 'گزارش آزمون پرونده پتروشیمی؛ نتیجه رسیدگی مستقل.',
          },
          'city-open-payroll-audit-case': {
            'started': true,
            'completed': true,
            'report': 'گزارش آزمون پرونده حقوق؛ نتیجه رسیدگی مستقل.',
          },
        },
      }),
    });
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();

    await _ensureFinderVisible(tester, find.byKey(const ValueKey('city-case-report-archive')));
    expect(find.byKey(const ValueKey('city-case-report-archive')), findsOneWidget);
    expect(find.text('آرشیو گزارش‌های پرونده‌ها'), findsOneWidget);
    await _ensureFinderVisible(tester, find.textContaining('گزارش مستقل 2 پرونده'));
    expect(find.textContaining('گزارش مستقل 2 پرونده'), findsOneWidget);
    await _tapVisible(tester, find.byKey(const ValueKey(
        'city-case-report-city-open-petrochemical-audit-case')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey(
        'city-case-report-content-city-open-petrochemical-audit-case')),
        findsOneWidget);
    expect(find.textContaining('گزارش آزمون پرونده پتروشیمی'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tax audit progress is isolated by authenticated account',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'raqtiva_city_progress_v1_user_42': jsonEncode({
        'caseProgress': {
          'city-open-petrochemical-audit-case': {
            'started': true,
            'completed': true,
            'report': 'گزارش محرمانه حساب ۴۲',
          },
        },
      }),
      'raqtiva_city_progress_v1_user_77': jsonEncode({
        'caseProgress': {
          'city-open-payroll-audit-case': {
            'started': true,
            'completed': true,
            'report': 'گزارش حساب ۷۷',
          },
        },
      }),
      'raqtiva_city_progress_v1': jsonEncode({
        'caseProgress': {
          'city-open-international-audit-case': {
            'started': true,
            'completed': true,
            'report': 'گزارش مهمان',
          },
        },
      }),
    });
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(
        preferences: preferences,
        accountId: '42',
      ),
    ));
    await tester.pumpAndSettle();

    await _ensureFinderVisible(tester, find.textContaining('گزارش مستقل 1 پرونده'));
    expect(find.textContaining('گزارش مستقل 1 پرونده'), findsOneWidget);
    expect(find.text('گزارش محرمانه حساب ۴۲'), findsNothing);
    expect(find.text('گزارش حساب ۷۷'), findsNothing);
    expect(find.text('گزارش مهمان'), findsNothing);
    await _tapVisible(tester, find.byKey(const ValueKey(
        'city-case-report-city-open-petrochemical-audit-case')));
    await tester.pumpAndSettle();
    expect(find.textContaining('گزارش محرمانه حساب ۴۲'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });


  testWidgets('tax audit cloud progress restores onto an empty device',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(
        preferences: preferences,
        accountId: '42',
        fetchCloudProgress: () async => <String, dynamic>{
          'revision': 4,
          'payload': <String, dynamic>{
            'turn': 3,
            'resolvedCases': 2,
            'caseProgress': {
              'city-open-petrochemical-audit-case': {
                'started': true,
                'completed': true,
                'report': 'گزارش بازیابی‌شده از ابر',
              },
            },
          },
        },
        saveCloudProgress: (revision, payload) async =>
            <String, dynamic>{'revision': revision + 1, 'payload': payload},
      ),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byTooltip('همگام‌سازی پیشرفت با حساب'));
    await tester.pumpAndSettle();
    await _ensureFinderVisible(tester, find.textContaining('گزارش مستقل 1 پرونده'));

    await _ensureFinderVisible(tester, find.textContaining('گزارش مستقل 1 پرونده'));
    expect(find.textContaining('گزارش مستقل 1 پرونده'), findsOneWidget);
    await _tapVisible(tester, find.byKey(const ValueKey(
        'city-case-report-city-open-petrochemical-audit-case')));
    await tester.pumpAndSettle();
    expect(find.textContaining('گزارش بازیابی‌شده از ابر'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tax audit cloud sync uploads local progress when cloud is empty',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'raqtiva_city_progress_v1_user_42': jsonEncode({
        'turn': 2,
        'resolvedCases': 1,
        'caseProgress': {
          'city-open-petrochemical-audit-case': {
            'started': true,
            'completed': true,
            'report': 'گزارش محلی برای ارسال',
          },
        },
      }),
    });
    final preferences = await SharedPreferences.getInstance();
    var uploadedRevision = 0;
    Map<String, dynamic>? uploadedPayload;
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(
        preferences: preferences,
        accountId: '42',
        fetchCloudProgress: () async => <String, dynamic>{
          'revision': 7,
          'payload': <String, dynamic>{},
        },
        saveCloudProgress: (revision, payload) async {
          uploadedRevision = revision;
          uploadedPayload = Map<String, dynamic>.from(payload);
          return <String, dynamic>{'revision': revision + 1};
        },
      ),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byTooltip('همگام‌سازی پیشرفت با حساب'));
    await tester.pumpAndSettle();

    expect(uploadedRevision, 7);
    expect(uploadedPayload?['caseProgress'], isA<Map>());
    expect(find.text('پیشرفت این دستگاه در حساب ابری ذخیره شد.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tax audit cloud conflict lets user explicitly restore cloud copy',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'raqtiva_city_progress_v1_user_42': jsonEncode({
        'turn': 2,
        'resolvedCases': 1,
        'caseProgress': {
          'city-open-petrochemical-audit-case': {
            'started': true,
            'completed': true,
            'report': 'گزارش نسخه محلی',
          },
        },
      }),
    });
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(
        preferences: preferences,
        accountId: '42',
        fetchCloudProgress: () async => <String, dynamic>{
          'revision': 9,
          'payload': <String, dynamic>{
            'turn': 4,
            'resolvedCases': 3,
            'caseProgress': {
              'city-open-payroll-audit-case': {
                'started': true,
                'completed': true,
                'report': 'گزارش نسخه ابری',
              },
            },
          },
        },
        saveCloudProgress: (revision, payload) async =>
            <String, dynamic>{'revision': revision + 1},
      ),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byTooltip('همگام‌سازی پیشرفت با حساب'));
    // The app-bar sync indicator remains indeterminate while the choice dialog is open.
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('تعارض پیشرفت بازی'), findsOneWidget);
    await _tapVisible(tester, find.text('نسخه ابری'));
    await tester.pumpAndSettle();

    await _ensureFinderVisible(tester, find.textContaining('گزارش مستقل 1 پرونده'));
    await _ensureFinderVisible(tester, find.textContaining('گزارش مستقل 1 پرونده'));
    expect(find.textContaining('گزارش مستقل 1 پرونده'), findsOneWidget);
    await _tapVisible(tester, find.byKey(const ValueKey(
        'city-case-report-city-open-payroll-audit-case')));
    await tester.pumpAndSettle();
    expect(find.textContaining('گزارش نسخه ابری'), findsOneWidget);
    expect(find.textContaining('گزارش نسخه محلی'), findsNothing);
    expect(tester.takeException(), isNull);
  });



  testWidgets('tax audit cloud sync recovers from server revision conflict',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'raqtiva_city_progress_v1_user_42': jsonEncode({
        'turn': 2,
        'resolvedCases': 1,
        'caseProgress': {
          'city-open-petrochemical-audit-case': {
            'started': true,
            'completed': true,
            'report': 'گزارش نسخه دستگاه',
          },
        },
      }),
    });
    final preferences = await SharedPreferences.getInstance();
    var fetchCount = 0;
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(
        preferences: preferences,
        accountId: '42',
        fetchCloudProgress: () async {
          fetchCount++;
          if (fetchCount == 1) {
            return <String, dynamic>{'revision': 7, 'payload': <String, dynamic>{}};
          }
          return <String, dynamic>{
            'revision': 8,
            'payload': <String, dynamic>{
              'turn': 4,
              'resolvedCases': 3,
              'caseProgress': {
                'city-open-payroll-audit-case': {
                  'started': true,
                  'completed': true,
                  'report': 'گزارش نسخه تازه سرور',
                },
              },
            },
          };
        },
        saveCloudProgress: (revision, payload) async =>
            throw const _SimulatedApiConflict(),
      ),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byTooltip('همگام‌سازی پیشرفت با حساب'));
    // Do not settle an indeterminate app-bar spinner while the conflict dialog awaits input.
    await tester.pump(const Duration(milliseconds: 300));

    expect(fetchCount, 2);
    expect(find.text('تعارض نسخه ابری'), findsOneWidget);
    await _tapVisible(tester, find.text('نسخه تازه ابری'));
    await tester.pumpAndSettle();
    expect(find.textContaining('گزارش مستقل 1 پرونده'), findsOneWidget);
    await _tapVisible(tester, find.byKey(const ValueKey(
        'city-case-report-city-open-payroll-audit-case')));
    await tester.pumpAndSettle();
    expect(find.textContaining('گزارش نسخه تازه سرور'), findsOneWidget);
    expect(find.textContaining('گزارش نسخه دستگاه'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tax audit cloud outage leaves local progress available offline',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'raqtiva_city_progress_v1_user_42': jsonEncode({
        'turn': 2,
        'resolvedCases': 1,
        'caseProgress': {
          'city-open-petrochemical-audit-case': {
            'started': true,
            'completed': true,
            'report': 'گزارش محفوظ آفلاین',
          },
        },
      }),
    });
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(
        preferences: preferences,
        accountId: '42',
        fetchCloudProgress: () async => throw Exception('offline'),
        saveCloudProgress: (revision, payload) async =>
            <String, dynamic>{'revision': revision + 1},
      ),
    ));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byTooltip('همگام‌سازی پیشرفت با حساب'));
    await tester.pumpAndSettle();

    await _ensureFinderVisible(tester, find.textContaining('گزارش مستقل 1 پرونده'));
    expect(find.textContaining('گزارش مستقل 1 پرونده'), findsOneWidget);
    expect(find.textContaining('گزارش محفوظ آفلاین'), findsOneWidget);
    expect(find.textContaining('همگام‌سازی انجام نشد'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });


  testWidgets('tax audit archive keeps valid reports when another saved case is malformed',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'raqtiva_city_progress_v1': jsonEncode({
        'caseProgress': {
          'city-open-petrochemical-audit-case': {
            'started': true,
            'completed': true,
            'report': 'گزارش سالمی که باید حفظ شود',
            'decisionAnswers': ['داده نامعتبر'],
            'reviewedDocuments': 'نوع نامعتبر',
          },
          'city-open-payroll-audit-case': 'داده خراب پرونده دوم',
        },
      }),
    });
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();

    expect(find.textContaining('گزارش مستقل 1 پرونده'), findsOneWidget);
    await _tapVisible(tester, find.byKey(const ValueKey(
        'city-case-report-city-open-petrochemical-audit-case')));
    await tester.pumpAndSettle();
    expect(find.textContaining('گزارش سالمی که باید حفظ شود'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });


}
