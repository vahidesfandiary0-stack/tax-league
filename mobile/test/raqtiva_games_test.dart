import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tax_league/games/raqtiva_games.dart';
import 'package:tax_league/games/tax_article_builder.dart';
import 'package:tax_league/games/tax_economy_city.dart';
import 'package:tax_league/games/tax_blocks.dart';
import 'package:tax_league/games/tax_sudoku.dart';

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
    expect(find.text('به‌زودی'), findsNothing);
    expect(find.byType(GridView), findsOneWidget);
    expect(find.text('قابل بازی'), findsNWidgets(10));
    expect(tester.takeException(), isNull);
  });

  testWidgets('speed timeout clears previous answer feedback', (tester) async {
    final questions = <dynamic>[
      <String, dynamic>{
        'id': 'speed-1',
        'prompt': 'سؤال اول سرعتی',
        'options': <dynamic>[
          <String, dynamic>{'id': 1, 'text': 'گزینه اول'},
        ],
      },
      <String, dynamic>{
        'id': 'speed-2',
        'prompt': 'سؤال دوم سرعتی',
        'options': <dynamic>[
          <String, dynamic>{'id': 2, 'text': 'گزینه دوم'},
        ],
      },
    ];
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaGamesPage(
        loadQuestions: () async => questions,
        submitAnswer: (questionId, optionId) async => <String, dynamic>{
          'is_correct': true,
          'correct_option_id': optionId,
          'explanation': 'توضیح پاسخ قبلی',
          'source_reference': 'ماده آزمایشی قبلی',
        },
      ),
    ));
    final card = find.ancestor(
      of: find.text('نبرد سرعتی'),
      matching: find.byType(InkWell),
    ).first;
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    await tester.tap(card);
    await tester.pumpAndSettle();

    await tester.tap(find.text('گزینه اول'));
    await tester.pumpAndSettle();
    expect(find.textContaining('توضیح پاسخ قبلی'), findsOneWidget);
    await tester.tap(find.text('ادامه'));
    await tester.pump();

    for (var second = 0; second < 12; second++) {
      await tester.pump(const Duration(seconds: 1));
    }

    expect(find.text('سؤال دوم سرعتی'), findsOneWidget);
    expect(find.text('پاسخ نادرست'), findsOneWidget);
    expect(find.textContaining('توضیح پاسخ قبلی'), findsNothing);
    expect(find.textContaining('ماده آزمایشی قبلی'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('speed challenge restarts countdown after answer submission fails',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaGamesPage(
        loadQuestions: () async => <dynamic>[
          <String, dynamic>{
            'id': 'speed-network-error',
            'prompt': 'پرسش با خطای ارتباط',
            'options': <dynamic>[
              <String, dynamic>{'id': 1, 'text': 'پاسخ آزمایشی'},
            ],
          },
        ],
        submitAnswer: (questionId, optionId) async {
          throw Exception('خطای موقت ارتباط');
        },
      ),
    ));

    final card = find.ancestor(
      of: find.text('نبرد سرعتی'),
      matching: find.byType(InkWell),
    ).first;
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    await tester.tap(card);
    await tester.pumpAndSettle();

    await tester.tap(find.text('پاسخ آزمایشی'));
    await tester.pump();
    await tester.pump();

    expect(find.text('خطای موقت ارتباط'), findsOneWidget);
    expect(find.text('زمان: 12 ثانیه'), findsOneWidget);

    await tester.pump(const Duration(seconds: 12));
    expect(find.text('زمان: 0 ثانیه'), findsOneWidget);
    expect(find.text('پاسخ نادرست'), findsOneWidget);
    expect(find.text('خطای موقت ارتباط'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('true false challenge opens and explains a legal statement', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaGamesPage(
        loadQuestions: () async => <dynamic>[],
        submitAnswer: submitAnswer,
      ),
    ));
    final card = find.ancestor(
      of: find.text('درست یا نادرست'),
      matching: find.byType(InkWell),
    ).first;
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(find.text('گزاره 1 از 10'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('true-false-false')));
    await tester.pumpAndSettle();
    expect(find.text('آفرین؛ پاسخ درست بود.'), findsOneWidget);
    expect(find.textContaining('مواد ۱۴۷ و ۱۴۸'), findsOneWidget);
    expect(find.text('گزاره بعدی'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('true false challenge scores streaks, prevents double answers and restarts', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaGamesPage(
        loadQuestions: () async => <dynamic>[],
        submitAnswer: submitAnswer,
      ),
    ));
    final card = find.ancestor(
      of: find.text('درست یا نادرست'),
      matching: find.byType(InkWell),
    ).first;
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    await tester.tap(card);
    await tester.pumpAndSettle();

    // The first four statements are false; repeated taps must not score twice.
    for (var index = 0; index < 10; index++) {
      final answer = index == 4 || index == 7 || index == 9;
      final button = find.byKey(ValueKey(answer ? 'true-false-true' : 'true-false-false'));
      await tester.tap(button);
      await tester.pump();
      if (index == 0) {
        await tester.tap(button);
        await tester.pump();
        expect(find.text('امتیاز: 10'), findsOneWidget);
      }
      expect(find.textContaining('مستند:'), findsOneWidget);
      await tester.ensureVisible(find.text(index == 9 ? 'مشاهده نتیجه' : 'گزاره بعدی'));
      await tester.tap(find.text(index == 9 ? 'مشاهده نتیجه' : 'گزاره بعدی'));
      await tester.pumpAndSettle();
    }

    expect(find.text('چالش تمام شد!'), findsOneWidget);
    expect(find.text('امتیاز نهایی: 190'), findsOneWidget);
    await tester.tap(find.text('بازی دوباره'));
    await tester.pumpAndSettle();
    expect(find.text('گزاره 1 از 10'), findsOneWidget);
    expect(find.text('امتیاز: 0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('knowledge auction requires a bid and awards virtual credits', (tester) async {
    final question = <String, dynamic>{
      'id': 'auction-question',
      'prompt': 'کدام گزینه درست است؟',
      'options': <dynamic>[
        <String, dynamic>{'id': 1, 'text': 'گزینه درست'},
        <String, dynamic>{'id': 2, 'text': 'گزینه نادرست'},
      ],
    };
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaGamesPage(
        loadQuestions: () async => <dynamic>[question, question],
        submitAnswer: submitAnswer,
      ),
    ));
    final card = find.ancestor(
      of: find.text('حراج دانش'),
      matching: find.byType(InkWell),
    ).first;
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(find.text('اعتبار: 1000'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('auction-place-bid')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('گزینه درست'));
    await tester.pumpAndSettle();
    expect(find.text('اعتبار: 1100'), findsOneWidget);
    expect(find.text('ادامه'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('knowledge auction enforces bid affordability and prevents repeated bids',
      (tester) async {
    final question = <String, dynamic>{
      'id': 'auction-bid-guard',
      'prompt': 'آزمون اعتبار پیشنهاد',
      'options': <dynamic>[
        <String, dynamic>{'id': 1, 'text': 'پاسخ درست'},
        <String, dynamic>{'id': 2, 'text': 'پاسخ نادرست'},
      ],
    };
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaGamesPage(
        loadQuestions: () async => <dynamic>[question, question],
        submitAnswer: submitAnswer,
      ),
    ));

    final card = find.ancestor(
      of: find.text('حراج دانش'),
      matching: find.byType(InkWell),
    ).first;
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    await tester.tap(card);
    await tester.pumpAndSettle();

    // The highest available bid is affordable and debited exactly once.
    await tester.tap(find.text('300').last);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('auction-place-bid')));
    await tester.pump();
    expect(find.text('اعتبار: 700'), findsOneWidget);
    expect(tester.widget<FilledButton>(
      find.byKey(const ValueKey('auction-place-bid')),
    ).onPressed, isNull);

    await tester.tap(find.text('پاسخ درست'));
    await tester.pumpAndSettle();
    expect(find.text('اعتبار: 1300'), findsOneWidget);
    await tester.tap(find.text('ادامه'));
    await tester.pumpAndSettle();
    expect(find.text('مبلغ پیشنهادی برای این سؤال'), findsOneWidget);
    expect(find.text('اعتبار: 1300'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('knowledge auction can end when the wallet cannot cover the minimum bid', (tester) async {
    final question = <String, dynamic>{
      'id': 'auction-loss',
      'prompt': 'کدام گزینه درست است؟',
      'options': <dynamic>[
        <String, dynamic>{'id': 1, 'text': 'گزینه درست'},
        <String, dynamic>{'id': 2, 'text': 'گزینه نادرست'},
      ],
    };
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaGamesPage(
        loadQuestions: () async => List<dynamic>.filled(5, question),
        submitAnswer: (questionId, optionId) async => <String, dynamic>{
          'is_correct': false,
          'correct_option_id': 1,
          'explanation': 'پاسخ آزمایشی نادرست',
          'source_reference': 'ماده آزمایشی',
        },
      ),
    ));

    final card = find.ancestor(
      of: find.text('حراج دانش'),
      matching: find.byType(InkWell),
    ).first;
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    await tester.tap(card);
    await tester.pumpAndSettle();

    for (final bid in <int>[300, 300, 300, 100]) {
      await tester.tap(find.text('$bid').last);
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('auction-place-bid')));
      await tester.pump();
      await tester.tap(find.text('گزینه نادرست'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ادامه'));
      await tester.pumpAndSettle();
    }

    expect(find.text('اعتبار: 0'), findsOneWidget);
    expect(find.byKey(const ValueKey('auction-finish')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('auction-finish')));
    await tester.pumpAndSettle();
    expect(find.text('پایان بازی'), findsOneWidget);
    expect(find.text('اعتبار باقی‌مانده: 0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('knowledge auction disables bids above the remaining wallet', (tester) async {
    final question = <String, dynamic>{
      'id': 'auction-low-wallet',
      'prompt': 'آزمون محدودیت اعتبار',
      'options': <dynamic>[
        <String, dynamic>{'id': 1, 'text': 'پاسخ درست'},
        <String, dynamic>{'id': 2, 'text': 'پاسخ نادرست'},
      ],
    };
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaGamesPage(
        loadQuestions: () async => List<dynamic>.filled(5, question),
        submitAnswer: (questionId, optionId) async => <String, dynamic>{
          'is_correct': false,
          'correct_option_id': 1,
          'explanation': 'پاسخ آزمایشی نادرست',
          'source_reference': 'ماده آزمایشی',
        },
      ),
    ));

    final card = find.ancestor(
      of: find.text('حراج دانش'),
      matching: find.byType(InkWell),
    ).first;
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    await tester.tap(card);
    await tester.pumpAndSettle();

    for (final bid in <int>[300, 300, 200]) {
      await tester.tap(find.text('$bid').last);
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('auction-place-bid')));
      await tester.pump();
      await tester.tap(find.text('پاسخ نادرست'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ادامه'));
      await tester.pumpAndSettle();
    }

    expect(find.text('اعتبار: 200'), findsOneWidget);
    final unaffordableBid = tester.widget<ChoiceChip>(
      find.ancestor(
        of: find.text('300').last,
        matching: find.byType(ChoiceChip),
      ).first,
    );
    final affordableBid = tester.widget<ChoiceChip>(
      find.ancestor(
        of: find.text('200').last,
        matching: find.byType(ChoiceChip),
      ).first,
    );
    expect(unaffordableBid.onSelected, isNull);
    expect(affordableBid.onSelected, isNotNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tax detective shows empty-bank and load-error states', (tester) async {
    var failLoad = false;
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaGamesPage(
        loadQuestions: () async {
          if (failLoad) throw Exception('خطای دریافت پرونده‌ها');
          return <dynamic>[];
        },
        submitAnswer: submitAnswer,
      ),
    ));

    final card = find.ancestor(
      of: find.text('کارآگاه مالیاتی'),
      matching: find.byType(InkWell),
    ).first;
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(find.text('فعلاً سؤال منتشرشده معتبری برای بازی موجود نیست.'),
        findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    failLoad = true;
    final retryCard = find.ancestor(
      of: find.text('کارآگاه مالیاتی'),
      matching: find.byType(InkWell),
    ).first;
    await tester.ensureVisible(retryCard);
    await tester.tap(retryCard);
    await tester.pumpAndSettle();
    expect(find.text('خطای دریافت پرونده‌ها'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tax detective loads a case, checks the answer and shows legal feedback',
      (tester) async {
    final questions = <dynamic>[
      <String, dynamic>{
        'id': 'detective-case-1',
        'prompt': 'کدام سند برای احراز خرید واقعی اهمیت بیشتری دارد؟',
        'options': <dynamic>[
          <String, dynamic>{'id': 1, 'text': 'فاکتور به‌تنهایی'},
          <String, dynamic>{'id': 2, 'text': 'فاکتور همراه با اسناد پرداخت و تحویل'},
        ],
      },
    ];
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaGamesPage(
        loadQuestions: () async => questions,
        submitAnswer: (questionId, optionId) async => <String, dynamic>{
          'is_correct': optionId == 2,
          'correct_option_id': 2,
          'explanation': 'قرائن مستقل باید در کنار فاکتور بررسی شوند.',
          'source_reference': 'مواد ۱۴۷ و ۱۴۸ قانون مالیات‌های مستقیم',
        },
      ),
    ));

    final card = find.ancestor(
      of: find.text('کارآگاه مالیاتی'),
      matching: find.byType(InkWell),
    ).first;
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    await tester.tap(card);
    await tester.pumpAndSettle();

    expect(find.text('کدام سند برای احراز خرید واقعی اهمیت بیشتری دارد؟'),
        findsOneWidget);
    await tester.tap(find.text('فاکتور همراه با اسناد پرداخت و تحویل'));
    await tester.pumpAndSettle();

    expect(find.text('پاسخ صحیح'), findsOneWidget);
    expect(find.textContaining('قرائن مستقل'), findsOneWidget);
    expect(find.textContaining('مواد ۱۴۷ و ۱۴۸'), findsOneWidget);
    expect(find.text('ادامه'), findsOneWidget);
    await tester.tap(find.text('ادامه'));
    await tester.pumpAndSettle();

    expect(find.text('پایان بازی'), findsOneWidget);
    expect(find.text('پاسخ صحیح: 1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tax detective prevents duplicate submissions while the server is pending',
      (tester) async {
    final response = Completer<dynamic>();
    var submissions = 0;
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaGamesPage(
        loadQuestions: () async => <dynamic>[
          <String, dynamic>{
            'id': 'detective-duplicate',
            'prompt': 'پرونده آزمایشی',
            'options': <dynamic>[
              <String, dynamic>{'id': 1, 'text': 'پاسخ پرونده'},
            ],
          },
        ],
        submitAnswer: (questionId, optionId) {
          submissions++;
          return response.future;
        },
      ),
    ));

    final card = find.ancestor(
      of: find.text('کارآگاه مالیاتی'),
      matching: find.byType(InkWell),
    ).first;
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    await tester.tap(card);
    await tester.pumpAndSettle();

    await tester.tap(find.text('پاسخ پرونده'));
    await tester.pump();
    await tester.tap(find.text('پاسخ پرونده'));
    await tester.pump();

    expect(submissions, 1);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    response.complete(<String, dynamic>{
      'is_correct': true,
      'correct_option_id': 1,
      'explanation': 'پاسخ ثبت شد.',
      'source_reference': 'مستند آزمایشی',
    });
    await tester.pumpAndSettle();

    expect(submissions, 1);
    expect(find.text('پاسخ صحیح'), findsOneWidget);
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
    await tester.tap(sudokuCard);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('بررسی جدول'));

    expect(find.text('سودوکو مفاهیم مالیاتی'), findsOneWidget);
    expect(find.textContaining('مرحله 1 از ۳'), findsOneWidget);
    expect(find.text('بررسی جدول'), findsOneWidget);
    expect(find.byKey(const ValueKey('sudoku-cell-1')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tax sudoku disables editing controls for fixed clues', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: RaqtivaTaxSudokuPage()));

    final editableCell = find.byKey(const ValueKey('sudoku-cell-1'));
    final fixedCell = find.byKey(const ValueKey('sudoku-cell-0'));
    await tester.tap(editableCell);
    await tester.pump();
    expect(
      tester.widget<FilledButton>(
        find.byKey(const ValueKey('sudoku-term-1')),
      ).onPressed,
      isNotNull,
    );

    await tester.tap(fixedCell);
    await tester.pump();

    for (var term = 1; term <= 4; term++) {
      final button = tester.widget<FilledButton>(
        find.byKey(ValueKey('sudoku-term-$term')),
      );
      expect(button.onPressed, isNull);
    }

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
    await tester.tap(sudokuCard);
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
      final selectedTerm = entry.value;
      final number = find.byKey(ValueKey('sudoku-term-$selectedTerm'));
      await tester.ensureVisible(cell);
      await tester.tap(cell);
      await tester.pump();
      await tester.ensureVisible(number);
      await tester.tap(number);
      await tester.pump();
    }

    await tester.ensureVisible(find.text('بررسی جدول'));
    await tester.tap(find.text('بررسی جدول'));
    await tester.pumpAndSettle();

    expect(find.text('آفرین! جدول مفاهیم مالیاتی کامل شد.'), findsOneWidget);
    final nextStage = find.byKey(const ValueKey('sudoku-next-stage'));
    await tester.ensureVisible(nextStage);
    await tester.tap(nextStage);
    await tester.pumpAndSettle();
    expect(find.textContaining('مرحله 2 از ۳'), findsOneWidget);
    expect(find.text('خطاهای ثبت‌شده: 0'), findsOneWidget);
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
    await tester.tap(matterCard);
    await tester.pumpAndSettle();

    expect(find.text('سؤال مستند'), findsOneWidget);
    expect(find.text('سؤال بدون مستند'), findsNothing);
    await tester.tap(find.text('گزینه ب'));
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

      await tester.tap(piece);
      await tester.pump();

      await tester.tap(slot);
      await tester.pumpAndSettle();
    }

    expect(find.text('پازل کامل شد! ماده را درست ساختی.'), findsOneWidget);
    expect(find.textContaining('مستند: قانون تسهیل تکالیف مؤدیان'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });


  testWidgets('article builder restart resets progress and mistake count', (tester) async {
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MaterialApp(home: RaqtivaArticleBuilderPage()));
    await tester.tap(find.byKey(const ValueKey('article-piece-0')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('article-slot-1')));
    await tester.pumpAndSettle();

    expect(find.text('تلاش ناموفق: 1'), findsOneWidget);
    expect(find.text('0 از 3'), findsOneWidget);

    // A correct placement creates real progress before testing the restart.
    await tester.tap(find.byKey(const ValueKey('article-piece-0')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('article-slot-0')));
    await tester.pumpAndSettle();
    expect(find.text('1 از 3'), findsOneWidget);

    await tester.tap(find.text('شروع دوباره پازل'));
    await tester.pumpAndSettle();

    expect(find.text('تلاش ناموفق: 0'), findsOneWidget);
    expect(find.text('0 از 3'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('article builder advances through verified legal stages', (tester) async {
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MaterialApp(home: RaqtivaArticleBuilderPage()));

    Future<void> completeStage(List<int> order) async {
      for (final index in order) {
        final piece = find.byKey(ValueKey('article-piece-$index'));
        final slot = find.byKey(ValueKey('article-slot-$index'));
        await tester.ensureVisible(piece);
        await tester.tap(piece);
        await tester.pump();
        await tester.ensureVisible(slot);
        await tester.tap(slot);
        await tester.pumpAndSettle();
      }
      expect(find.text('پازل کامل شد! ماده را درست ساختی.'), findsOneWidget);
    }

    await completeStage(<int>[0, 1, 2]);
    final nextStage = find.byKey(const ValueKey('article-next-stage'));
    await tester.ensureVisible(nextStage);
    await tester.tap(nextStage);
    await tester.pumpAndSettle();
    expect(find.textContaining('ماده ۵ قانون تسهیل'), findsOneWidget);
    await completeStage(<int>[0, 1, 2, 3]);
    final secondNextStage = find.byKey(const ValueKey('article-next-stage'));
    await tester.scrollUntilVisible(
      secondNextStage,
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(secondNextStage);
    await tester.pumpAndSettle();
    expect(find.text('ماده ۳۵ قانون مالیات بر ارزش افزوده'), findsOneWidget);
    await completeStage(<int>[0, 1, 2]);
    expect(find.textContaining('مستند: قانون مالیات بر ارزش افزوده'), findsOneWidget);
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
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(find.text('قطعات اسناد را بچین؛ سطر یا ستون را کامل کن و امتیاز بگیر!'), findsOneWidget);
    expect(find.byKey(const ValueKey('tax-block-cell-0-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('tax-block-piece-0')), findsOneWidget);
    expect(find.text('بازی جدید'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tax blocks clears a completed row and column together', (tester) async {
    final board = List.generate(8, (_) => List<int>.filled(8, -1));
    for (var index = 1; index < 8; index++) {
      board[0][index] = 1;
      board[index][0] = 1;
    }

    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxBlocksPage(
        initialBoard: board,
        initialPieces: const <int>[0, -1, -1],
      ),
    ));
    final piece = find.byKey(const ValueKey('tax-block-piece-0'));
    await tester.ensureVisible(piece);
    await tester.tap(piece);
    await tester.pump();
    final target = find.byKey(const ValueKey('tax-block-cell-0-0'));
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();

    expect(find.text('ردیف/ستون پاک‌شده: 2'), findsOneWidget);
    expect(find.text('امتیاز: 33'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tax blocks detects no available move and restarts cleanly', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final board = List.generate(8, (row) {
      final cells = List<int>.filled(8, 0);
      // A diagonal gap in every row and column prevents accidental
      // line clears and keeps all remaining placements isolated.
      cells[row] = -1;
      return cells;
    });
    // The target domino occupies columns 5 and 6; cells 0 and 7
    // remain isolated, so the three-cell piece cannot fit.
    board[7][5] = -1;
    board[7][6] = -1;

    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxBlocksPage(
        initialBoard: board,
        initialPieces: const <int>[1, 3, -1],
      ),
    ));
    final piece = find.byKey(const ValueKey('tax-block-piece-0'));
    await tester.ensureVisible(piece);
    await tester.tap(piece);
    await tester.pump();
    final target = find.byKey(const ValueKey('tax-block-cell-7-5'));
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();

    expect(find.text('دیگر قطعه‌ای در جدول جا نمی‌شود!'), findsOneWidget);
    expect(find.text('امتیاز نهایی: 2'), findsOneWidget);

    await tester.tap(find.text('بازی جدید'));
    await tester.pumpAndSettle();
    expect(find.text('دیگر قطعه‌ای در جدول جا نمی‌شود!'), findsNothing);
    expect(find.text('امتیاز: 0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tax blocks ignores board and piece taps after game over', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final board = List.generate(8, (row) {
      final cells = List<int>.filled(8, 0);
      cells[row] = -1;
      return cells;
    });
    board[7][5] = -1;
    board[7][6] = -1;

    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxBlocksPage(
        initialBoard: board,
        initialPieces: const <int>[1, 3, -1],
      ),
    ));

    final firstPiece = find.byKey(const ValueKey('tax-block-piece-0'));
    await tester.ensureVisible(firstPiece);
    await tester.tap(firstPiece);
    await tester.pump();
    final target = find.byKey(const ValueKey('tax-block-cell-7-5'));
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();

    expect(find.text('دیگر قطعه‌ای در جدول جا نمی‌شود!'), findsOneWidget);
    expect(find.text('امتیاز نهایی: 2'), findsOneWidget);

    final remainingPiece = find.byKey(const ValueKey('tax-block-piece-1'));
    await tester.ensureVisible(remainingPiece);
    await tester.tap(remainingPiece);
    await tester.pump();
    final otherCell = find.byKey(const ValueKey('tax-block-cell-0-0'));
    await tester.ensureVisible(otherCell);
    await tester.tap(otherCell);
    await tester.pumpAndSettle();

    expect(find.text('امتیاز نهایی: 2'), findsOneWidget);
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
    await tester.tap(card);
    await tester.pumpAndSettle();

    expect(find.text('مدیر اداره امور مالیاتی باش'), findsOneWidget);
    expect(find.text('شاخص عملکرد اداره: 66'), findsOneWidget);
    expect(find.text('جایگاه اداره تو: رتبه 2 از ۴'), findsOneWidget);
    expect(find.textContaining('این رتبه‌بندی آنلاین و سراسری نیست'), findsOneWidget);
    expect(find.byKey(const ValueKey('city-open-case')), findsOneWidget);

    final openTarget = find.byKey(const ValueKey('city-open-case'));

    await tester.ensureVisible(openTarget);

    await tester.pumpAndSettle();

    await tester.tap(openTarget);
    await tester.pumpAndSettle();
    expect(find.text('مغایرت صورتحساب الکترونیکی'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('city-choice-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('city-choice-0')));
    await tester.pumpAndSettle();

    expect(find.text('پرونده‌های مختومه: 1  •  واحدهای فعال: 0'), findsOneWidget);
    expect(find.textContaining('رسیدگی مستند، احتمال خطا را از تخلف تفکیک کرد'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });


  testWidgets('tax administration simulator distinguishes Article 148 reserves and prior-year expenses', (tester) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({
      'raqtiva_city_progress_v1': jsonEncode({'turn': 3}),
    });
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    final openTarget = find.byKey(const ValueKey('city-open-case'));
    await tester.ensureVisible(openTarget);
    await tester.tap(openTarget);
    await tester.pumpAndSettle();
    expect(find.text('ذخایر هزینه و هزینه‌های سنوات قبل'), findsOneWidget);
    expect(find.byKey(const ValueKey('city-case-source')), findsOneWidget);
    expect(find.textContaining('بندهای ۲۶، ۲۷ و ۲۹ ماده ۱۴۸'), findsWidgets);
    await tester.ensureVisible(find.byKey(const ValueKey('city-choice-0')));
    await tester.tap(find.byKey(const ValueKey('city-choice-0')));
    await tester.pumpAndSettle();
    expect(find.textContaining('بند ۲۶ ماده ۱۴۸ ناظر به ذخیره هزینه‌های پرداختنی قابل قبول مرتبط با سال مورد رسیدگی است'), findsOneWidget);
    expect(find.textContaining('عدم کسر مضاعف'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tax administration simulator restores saved progress', (tester) async {
    SharedPreferences.setMockInitialValues({
      'raqtiva_city_progress_v1':
          '{"treasury":73,"trust":81,"compliance":64,"prosperity":58,"turn":4,"resolvedCases":3,"builtDistricts":["واحد آموزش و پاسخگویی"]}',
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
    expect(find.text('پرونده‌های مختومه: 3  •  واحدهای فعال: 1'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.textContaining('آموزش تکالیف و راهنمایی مؤدیان'),
      260,
    );
    await tester.pumpAndSettle();
    expect(find.text('واحد آموزش و پاسخگویی'), findsOneWidget);
    expect(find.textContaining('فعال • آموزش تکالیف و راهنمایی مؤدیان'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });


  testWidgets('restarting the tax administration simulator closes active workflows', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    final openWorkflow = find.byKey(const ValueKey('city-open-audit-workflow'));
    await tester.scrollUntilVisible(
      openWorkflow,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(openWorkflow);
    await tester.pumpAndSettle();
    expect(find.text('مرحله اول: انتخاب پرونده'), findsOneWidget);

    await tester.tap(find.byTooltip('شروع دوباره اداره'));
    await tester.pumpAndSettle();

    expect(find.text('مرحله اول: انتخاب پرونده'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('restarting the tax administration simulator persists a clean new season', (tester) async {
    SharedPreferences.setMockInitialValues({
      'raqtiva_city_progress_v1': jsonEncode({
        'collection': 17,
        'serviceQuality': 91,
        'compliance': 88,
        'accuracy': 77,
        'turn': 9,
        'resolvedCases': 8,
        'eventsResolved': 2,
        'units': <String>['واحد آموزش و پاسخگویی'],
        'lastAuditReport': 'گزارش دوره قبلی',
      }),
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

    expect(find.text('دوره رسیدگی 9'), findsOneWidget);
    expect(find.byKey(const ValueKey('city-saved-audit-report')), findsOneWidget);

    await tester.tap(find.byTooltip('شروع دوباره اداره'));
    await tester.pumpAndSettle();

    expect(find.text('دوره رسیدگی 1'), findsOneWidget);
    expect(find.text('پرونده‌های مختومه: 0  •  واحدهای فعال: 0'), findsOneWidget);
    expect(find.byKey(const ValueKey('city-saved-audit-report')), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();

    expect(find.text('دوره رسیدگی 1'), findsOneWidget);
    expect(find.text('شاخص عملکرد اداره: 66'), findsOneWidget);
    expect(find.text('پرونده‌های مختومه: 0  •  واحدهای فعال: 0'), findsOneWidget);
    expect(find.byKey(const ValueKey('city-saved-audit-report')), findsNothing);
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
      final openTarget = find.byKey(const ValueKey('city-open-case'));
      await tester.ensureVisible(openTarget);
      await tester.pumpAndSettle();
      await tester.tap(openTarget);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('city-choice-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('city-choice-0')));
      await tester.pumpAndSettle();
    }

    expect(find.byKey(const ValueKey('city-event-panel')), findsOneWidget);
    expect(find.textContaining('رویداد ویژه:'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('city-event-choice-0')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('city-event-choice-0')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('city-event-panel')), findsNothing);
    await tester.scrollUntilVisible(
      find.text('چالش‌های مدیریتی حل‌شده: 1'),
      350,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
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

    for (var i = 0; i < 6; i++) {
      final openTarget = find.byKey(const ValueKey('city-open-case'));
      await tester.ensureVisible(openTarget);
      await tester.pumpAndSettle();
      await tester.tap(openTarget);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('city-choice-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('city-choice-0')));
      await tester.pumpAndSettle();
      if (find.byKey(const ValueKey('city-event-panel')).evaluate().isNotEmpty) {
        await tester.ensureVisible(find.byKey(const ValueKey('city-event-choice-0')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('city-event-choice-0')));
        await tester.pumpAndSettle();
      }
    }

    final openTarget = find.byKey(const ValueKey('city-open-case'));

    await tester.ensureVisible(openTarget);

    await tester.pumpAndSettle();

    await tester.tap(openTarget);
    await tester.pumpAndSettle();
    expect(find.text('مهلت اظهارنامه عملکرد شخص حقوقی'), findsOneWidget);
    expect(find.textContaining('مواد ۱۵۵ و ۱۱۰'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('city-choice-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('city-choice-0')));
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
      final openTarget = find.byKey(const ValueKey('city-open-case'));
      await tester.ensureVisible(openTarget);
      await tester.pumpAndSettle();
      await tester.tap(openTarget);
      await tester.pumpAndSettle();
    }

    await openAtTurn(10);
    expect(find.text('کتمان درآمد در رسیدگی تکمیلی'), findsOneWidget);
    expect(find.textContaining('مواد ۲۲۷ و ۱۵۷'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('city-choice-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('city-choice-0')));
    await tester.pumpAndSettle();
    expect(find.textContaining('نکته آموزشی:'), findsOneWidget);
    expect(find.textContaining('حداکثر ظرف سه ماه'), findsOneWidget);
    expect(find.textContaining('ابلاغ به‌موقع نیز شرط قانونی است'), findsOneWidget);

    await openAtTurn(11);
    expect(find.text('استهلاک مازاد ناشی از تجدید ارزیابی'), findsOneWidget);
    expect(find.textContaining('ماده ۱۴۹، تبصره ۱'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('city-choice-0')));
    await tester.tap(find.byKey(const ValueKey('city-choice-0')));
    await tester.pumpAndSettle();
    expect(find.textContaining('هزینه قابل قبول مالیاتی نیست'), findsOneWidget);
    expect(find.textContaining('تبصره ۱ ماده ۱۴۹'), findsOneWidget);

    await openAtTurn(12);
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
      final openTarget = find.byKey(const ValueKey('city-open-case'));
      await tester.ensureVisible(openTarget);
      await tester.pumpAndSettle();
      await tester.tap(openTarget);
      await tester.pumpAndSettle();
    }

    await openAtTurn(13);
    expect(find.text('دسترسی به دفاتر و اسناد شرکت'), findsOneWidget);
    expect(find.textContaining('ماده ۲۲۹'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('city-choice-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('city-choice-0')));
    await tester.pumpAndSettle();
    expect(find.textContaining('نمی‌توان قاعده «رد خودکار تمام دفاتر» استخراج کرد'), findsOneWidget);
    expect(find.textContaining('نکته آموزشی:'), findsOneWidget);

    await openAtTurn(14);
    expect(find.text('حق‌الزحمه خدمات شرکت وابسته'), findsOneWidget);
    expect(find.textContaining('بند ۱۷ ماده ۱۴۸'), findsOneWidget);
    expect(find.textContaining('ماده ۱۴۷'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });


  testWidgets('fixed asset depreciation commencement and disposal cases apply Article 149 rules',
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
      await tester.tap(find.byKey(const ValueKey('city-open-case')));
      await tester.pumpAndSettle();
    }

    await openAtTurn(15);
    expect(find.text('تعیین مبدأ و مأخذ استهلاک دارایی'), findsOneWidget);
    expect(find.textContaining('مواد ۱، ۶ و ۲۱'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('city-choice-0')));
    await tester.tap(find.byKey(const ValueKey('city-choice-0')));
    await tester.pumpAndSettle();
    expect(find.textContaining('۱ تیر ۱۴۰۵'), findsOneWidget);
    expect(find.textContaining('نرخ حدسی'), findsOneWidget);

    await openAtTurn(16);
    expect(find.text('زیان واگذاری یا اسقاط ماشین‌آلات'), findsOneWidget);
    expect(find.textContaining('ماده ۱۴'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('city-choice-0')));
    await tester.tap(find.byKey(const ValueKey('city-choice-0')));
    await tester.pumpAndSettle();
    expect(find.textContaining('۱۲۰ میلیون ریال'), findsOneWidget);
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
    final openTarget = find.byKey(const ValueKey('city-open-audit-workflow'));
    await tester.ensureVisible(openTarget);
    await tester.pumpAndSettle();
    await tester.tap(openTarget);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('city-audit-workflow')), findsOneWidget);
    expect(find.text('مرحله اول: انتخاب پرونده'), findsOneWidget);
    expect(find.textContaining('ماده ۱۹'), findsOneWidget);

    for (var stage = 0; stage < 4; stage++) {
      final option = find.byKey(
        ValueKey('city-audit-stage-$stage-option-0'),
      );
      await tester.ensureVisible(option);
      await tester.tap(option);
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
    final openTarget = find.byKey(const ValueKey('city-open-audit-worksheet'));
    await tester.ensureVisible(openTarget);
    await tester.pumpAndSettle();
    await tester.tap(openTarget);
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
    await tester.tap(find.byKey(const ValueKey('city-save-audit-report')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('city-audit-worksheet')), findsNothing);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('city-saved-audit-report')),
      350,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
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
    final openTarget = find.byKey(const ValueKey('city-open-practical-audit-case'));
    await tester.ensureVisible(openTarget);
    await tester.pumpAndSettle();
    await tester.tap(openTarget);
    await tester.pumpAndSettle();

    expect(find.text('پرونده عملیاتی ۱۴۰۵-۰۲۱ | شرکت نمونه آریا'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('city-practical-sales-difference')), '۱۷۰۰');
    await tester.enterText(
      find.byKey(const ValueKey('city-practical-purchase-difference')), '۷۰۰');
    await tester.ensureVisible(find.byKey(const ValueKey('city-check-practical-audit')));
    await tester.tap(find.byKey(const ValueKey('city-check-practical-audit')));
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
    final openTarget = find.byKey(const ValueKey('city-open-tax-adjustment-case'));
    await tester.ensureVisible(openTarget);
    await tester.pumpAndSettle();
    await tester.tap(openTarget);
    await tester.pumpAndSettle();

    expect(find.text('پرونده عملیاتی ۱۴۰۵-۰۲۲ | شرکت نمونه سپهر'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('city-tax-addbacks')), '۵۰۰');
    await tester.enterText(find.byKey(const ValueKey('city-tax-exempt-deduction')), '۱۰۰۰');
    await tester.enterText(find.byKey(const ValueKey('city-tax-taxable-income')), '۵۱۰۰');
    await tester.ensureVisible(find.byKey(const ValueKey('city-check-tax-adjustments')));
    await tester.tap(find.byKey(const ValueKey('city-check-tax-adjustments')));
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
    final openTarget = find.byKey(const ValueKey('city-open-forensic-audit-case'));
    await tester.ensureVisible(openTarget);
    await tester.pumpAndSettle();
    await tester.tap(openTarget);
    await tester.pumpAndSettle();

    expect(find.text('پرونده تحلیلی ۱۴۰۵-۰۲۳ | شرکت داده‌پرداز آفتاب'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('city-forensic-unexplained')), '۰');
    await tester.enterText(find.byKey(const ValueKey('city-forensic-receivable')), '۳۰۰');
    await tester.enterText(find.byKey(const ValueKey('city-forensic-personal-expense')), '۴۰۰');
    await tester.enterText(find.byKey(const ValueKey('city-forensic-taxable-income')), '۲۷۰۰');
    await tester.ensureVisible(find.byKey(const ValueKey('city-check-forensic-audit')));
    await tester.tap(find.byKey(const ValueKey('city-check-forensic-audit')));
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
    final openTarget = find.byKey(const ValueKey('city-open-complex-audit-case'));
    await tester.ensureVisible(openTarget);
    await tester.pumpAndSettle();
    await tester.tap(openTarget);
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
    await tester.tap(find.byKey(const ValueKey('city-complex-invoice-action')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(invoice).last);
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const ValueKey('city-complex-related-action')));
    await tester.tap(find.byKey(const ValueKey('city-complex-related-action')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(related).last);
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const ValueKey('city-complex-expense-action')));
    await tester.tap(find.byKey(const ValueKey('city-complex-expense-action')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(expense).last);
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const ValueKey('city-check-complex-audit')));
    await tester.tap(find.byKey(const ValueKey('city-check-complex-audit')));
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
    final openTarget = find.byKey(const ValueKey('city-open-document-audit-case'));
    await tester.ensureVisible(openTarget);
    await tester.pumpAndSettle();
    await tester.tap(openTarget);
    await tester.pumpAndSettle();

    expect(find.text('پرونده اسنادی ۱۴۰۵-۰۲۵ | شرکت پخش باران'), findsOneWidget);
    for (var i = 0; i < 5; i++) {
      final key = ValueKey('city-doc-$i');
      await tester.ensureVisible(find.byKey(key));
      await tester.tap(find.byKey(key));
      await tester.pumpAndSettle();
    }

    Future<void> choose(String key, String option) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.text(option).last);
      await tester.pumpAndSettle();
    }

    await choose('city-document-finding',
      'عدم انطباق مقدار تحویل‌شده با صورتحساب؛ نیازمند تطبیق حواله انبار و صورتجلسه کسری');
    await choose('city-document-conclusion',
      'فعلاً فقط بخش فاقد تحویل مستند را در حد قرینه ثبت کن؛ از انتساب قطعی معامله صوری خودداری کن');
    await choose('city-document-report-basis',
      'در گزارش، فعالیت، مبلغ، اسناد مؤید و نحوه محاسبه را روشن و قابل پیگیری درج کن');

    await tester.ensureVisible(find.byKey(const ValueKey('city-check-document-audit')));
    await tester.tap(find.byKey(const ValueKey('city-check-document-audit')));
    await tester.pumpAndSettle();

    expect(find.textContaining('مدارک را کامل بررسی کردی'), findsOneWidget);
    expect(find.byKey(const ValueKey('city-saved-audit-report')), findsOneWidget);
    expect(find.descendant(
      of: find.byKey(const ValueKey('city-saved-audit-report')),
      matching: find.textContaining('ماده ۲۳۷ قانون مالیات‌های مستقیم'),
    ), findsOneWidget);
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
    final openTarget = find.byKey(const ValueKey('city-open-objection-case'));
    await tester.ensureVisible(openTarget);
    await tester.pumpAndSettle();
    await tester.tap(openTarget);
    await tester.pumpAndSettle();

    expect(find.text('جلسه رسیدگی به اعتراض | پرونده ۱۴۰۵-۰۲۶'), findsOneWidget);
    for (var i = 0; i < 5; i++) {
      final key = ValueKey('city-objection-doc-$i');
      await tester.ensureVisible(find.byKey(key));
      await tester.tap(find.byKey(key));
      await tester.pumpAndSettle();
    }

    Future<void> choose(String key, String option) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.text(option).last);
      await tester.pumpAndSettle();
    }

    await choose('city-objection-deadline',
      'اعتراض کتبی در مهلت ۳۰ روز از تاریخ ابلاغ ثبت شده و باید رسیدگی مجدد شود');
    await choose('city-objection-evidence',
      'اسناد جدید، تحویل ۱۲۰ میلیون ریال را در همان سال مالی تأیید می‌کند؛ ۶۰ میلیون ریال همچنان فاقد دلیل کافی است');
    await choose('city-objection-adjustment',
      'در صورت پذیرش تعدیل ۱۲۰، درآمد تعدیل‌شده قطعی است؛ در صورت عدم پذیرش، فقط مابه‌التفاوت مورد اعتراض به هیأت ارجاع می‌شود');

    await tester.ensureVisible(find.byKey(const ValueKey('city-check-objection-case')));
    await tester.tap(find.byKey(const ValueKey('city-check-objection-case')));
    await tester.pumpAndSettle();

    expect(find.textContaining('اعتراض به‌موقع است'), findsOneWidget);
    expect(find.byKey(const ValueKey('city-saved-audit-report')), findsOneWidget);
    expect(find.descendant(
      of: find.byKey(const ValueKey('city-saved-audit-report')),
      matching: find.textContaining('ماده ۲۳۸ قانون مالیات‌های مستقیم'),
    ), findsOneWidget);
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
    final openTarget = find.byKey(const ValueKey('city-open-tax-board-case'));
    await tester.ensureVisible(openTarget);
    await tester.pumpAndSettle();
    await tester.tap(openTarget);
    await tester.pumpAndSettle();

    expect(find.text('هیأت حل اختلاف مالیاتی | پرونده ۱۴۰۵-۰۲۷'), findsOneWidget);
    for (var i = 0; i < 5; i++) {
      final key = ValueKey('city-board-evidence-$i');
      await tester.ensureVisible(find.byKey(key));
      await tester.tap(find.byKey(key));
      await tester.pumpAndSettle();
    }

    Future<void> choose(String key, String option) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.text(option).last);
      await tester.pumpAndSettle();
    }

    await choose('city-board-office-argument',
      'اداره: مبلغ ۶۰ میلیون ریال باقی‌مانده فاقد دلیل کافی تحویل است؛ نسبت به همین بخش از تشخیص دفاع می‌شود');
    await choose('city-board-taxpayer-argument',
      'مؤدی: تحویل ۱۲۰ میلیون ریال با رسید انبار، حواله حمل و تأییدیه فروشنده ثابت است؛ نسبت به ۶۰ باقی‌مانده ادعای اثبات‌نشده مطرح نمی‌شود');
    await choose('city-board-finding',
      'پذیرش دفاع مؤدی نسبت به ۱۲۰ میلیون ریال و تأیید مستدل بخش ۶۰ میلیون ریالی باقیمانده، صرفاً بر پایه مدارک همین پرونده');

    await tester.ensureVisible(find.byKey(const ValueKey('city-check-tax-board-case')));
    await tester.tap(find.byKey(const ValueKey('city-check-tax-board-case')));
    await tester.pumpAndSettle();

    expect(find.textContaining('تحلیل متوازن است'), findsOneWidget);
    expect(find.byKey(const ValueKey('city-saved-audit-report')), findsOneWidget);
    expect(find.descendant(
      of: find.byKey(const ValueKey('city-saved-audit-report')),
      matching: find.textContaining('ماده ۲۴۴ قانون مالیات‌های مستقیم'),
    ), findsOneWidget);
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
    final openTarget = find.byKey(const ValueKey('city-open-council-review'));
    await tester.ensureVisible(openTarget);
    await tester.pumpAndSettle();
    await tester.tap(openTarget);
    await tester.pumpAndSettle();

    expect(find.text('شورای عالی مالیاتی | پرونده ۱۴۰۵-۰۲۸'), findsOneWidget);
    for (var i = 0; i < 5; i++) {
      final key = ValueKey('city-council-evidence-$i');
      await tester.ensureVisible(find.byKey(key));
      await tester.tap(find.byKey(key));
      await tester.pumpAndSettle();
    }

    Future<void> choose(String key, String option) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.text(option).last);
      await tester.pumpAndSettle();
    }

    await choose('city-council-deadline',
      'اعتراض در مهلت دو ماه از تاریخ ابلاغ رأی قطعی ثبت شده است');
    await choose('city-council-ground',
      'عدم بررسی و پاسخ مستدل به سند مؤثر و دفاع مشخص مؤدی در رأی؛ ادعای نقص رسیدگی باید با ذکر سند و اثر آن مطرح شود');
    await choose('city-council-scope',
      'شورای عالی مالیاتی فقط رعایت قوانین، تشریفات و کامل بودن رسیدگی را بررسی می‌کند و وارد ماهیت و محاسبه مجدد مالیات نمی‌شود');

    await tester.ensureVisible(find.byKey(const ValueKey('city-check-council-review')));
    await tester.tap(find.byKey(const ValueKey('city-check-council-review')));
    await tester.pumpAndSettle();

    expect(find.textContaining('مهلت، جهت شکایت و حدود نظارت'), findsOneWidget);
    expect(find.byKey(const ValueKey('city-saved-audit-report')), findsOneWidget);
    expect(find.descendant(
      of: find.byKey(const ValueKey('city-saved-audit-report')),
      matching: find.textContaining('ماده ۲۵۶'),
    ), findsOneWidget);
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
    final openTarget = find.byKey(const ValueKey('city-open-exceptional-review'));
    await tester.ensureVisible(openTarget);
    await tester.pumpAndSettle();
    await tester.tap(openTarget);
    await tester.pumpAndSettle();

    expect(find.text('ماده ۲۵۱ مکرر | پرونده ۱۴۰۵-۰۲۹'), findsOneWidget);
    for (var i = 0; i < 5; i++) {
      final key = ValueKey('city-exceptional-evidence-$i');
      await tester.ensureVisible(find.byKey(key));
      await tester.tap(find.byKey(key));
      await tester.pumpAndSettle();
    }

    Future<void> choose(String key, String option) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.text(option).last);
      await tester.pumpAndSettle();
    }

    await choose('city-exceptional-finality',
      'مالیات قطعی شده و موضوع در مرجع دیگری قابل طرح نیست');
    await choose('city-exceptional-evidence',
      'صورتحساب اصلی و فایل تجمیعی، شناسه یکتای یکسان دارند؛ مبلغ ۱٬۲۰۰ میلیون ریال یک معامله است که دوبار در مأخذ تشخیص منظور شده است');
    await choose('city-exceptional-action',
      'با توجه به قطعیت مالیات، نبود مرجع دیگر و اسناد کافی، پرونده برای تصمیم وزیر درباره ارجاع به هیأت سه‌نفره پیشنهاد شود؛ ارجاع حق خودکار مؤدی نیست');

    await tester.ensureVisible(find.byKey(const ValueKey('city-check-exceptional-review')));
    await tester.tap(find.byKey(const ValueKey('city-check-exceptional-review')));
    await tester.pumpAndSettle();

    expect(find.textContaining('قطعیت، نبود مرجع دیگر'), findsOneWidget);
    expect(find.byKey(const ValueKey('city-saved-audit-report')), findsOneWidget);
    expect(find.descendant(
      of: find.byKey(const ValueKey('city-saved-audit-report')),
      matching: find.textContaining('ماده ۲۵۱ مکرر'),
    ), findsOneWidget);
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
    final openTarget = find.byKey(const ValueKey('city-open-tax-crime-case'));
    await tester.ensureVisible(openTarget);
    await tester.pumpAndSettle();
    await tester.tap(openTarget);
    await tester.pumpAndSettle();

    expect(find.text('تشخیص جرم مالیاتی | پرونده ۱۴۰۵-۰۳۰'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-crime-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await tester.tap(find.byKey(key));
      await tester.pumpAndSettle();
    }

    Future<void> choose(String key, String option) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.text(option).last);
      await tester.pumpAndSettle();
    }

    await choose('city-crime-facts',
      'قرائن مستقل نشان می‌دهد مدیر مالی شرکت دستور ثبت هزینه‌های صوری و حذف بخشی از فروش واقعی را داده؛ اسناد خرید و تحویل با دفاتر ساختگی تطبیق ندارند.');
    await choose('city-crime-classification',
      'در صورت احراز اصالت اسناد و انتساب رفتار، تنظیم و استناد به اسناد خلاف واقع و اختفای فعالیت یا کتمان درآمد می‌تواند با بندهای ۱ و ۲ ماده ۲۷۴ منطبق باشد؛ مغایرت به‌تنهایی اثبات جرم نیست.');
    await choose('city-crime-action',
      'اصل اسناد و زنجیره نگهداری حفظ شود؛ موضوع از مسیر حقوقی و مراجع صالح بررسی و در صورت احراز قرائن کافی، گزارش جرم طبق تبصره ۲ ماده ۲۷۴ از طریق سازمان امور مالیاتی و مراجع قانونی پیگیری شود؛ احراز مجرمیت با مرجع قضایی است.');

    await tester.ensureVisible(find.byKey(const ValueKey('city-check-tax-crime-case')));
    await tester.tap(find.byKey(const ValueKey('city-check-tax-crime-case')));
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
    final openTarget = find.byKey(const ValueKey('city-open-related-party-case'));
    await tester.ensureVisible(openTarget);
    await tester.pumpAndSettle();
    await tester.tap(openTarget);
    await tester.pumpAndSettle();
    expect(find.text('رسیدگی به اشخاص وابسته | پرونده ۱۴۰۵-۰۳۱'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-related-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await tester.tap(find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, String option) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.text(option).last);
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
    await tester.tap(find.byKey(const ValueKey('city-check-related-party-case')));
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
    final openTarget = find.byKey(const ValueKey('city-open-loss-company-case'));
    await tester.ensureVisible(openTarget);
    await tester.pumpAndSettle();
    await tester.tap(openTarget);
    await tester.pumpAndSettle();
    expect(find.text('رسیدگی به شرکت زیان‌ده | پرونده ۱۴۰۵-۰۳۲'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-loss-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await tester.tap(find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, String option) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.text(option).last);
      await tester.pumpAndSettle();
    }
    await choose('city-loss-sales',
      'فروش ثبت‌شده ۱۸٬۵۰۰ میلیون ریال است؛ صورتحساب‌های معتبر ۱۹٬۱۰۰ میلیون ریال را نشان می‌دهند. پس از کسر ابطال و برگشت مستند ۲۵۰ میلیون ریالی، اختلاف باقی‌مانده ۳۵۰ میلیون ریال است.');
    await choose('city-loss-cogs',
      'بهای تمام‌شده ثبت‌شده ۱۲٬۱۰۰ میلیون ریال است؛ با موجودی اول دوره ۲٬۴۰۰، خرید مستند ۱۲٬۰۰۰ و موجودی پایان دوره تأییدشده ۳٬۱۰۰، بهای تمام‌شده قابل پشتیبانی ۱۱٬۳۰۰ و اختلاف ۸۰۰ میلیون ریال است.');
    await choose('city-loss-expenses',
      'از هزینه‌های ثبت‌شده، ۲۵۰ میلیون ریال خرید شخصی مدیر فاقد ارتباط با تحصیل درآمد شرکت است؛ حتی اگر پرداخت آن از مسیر بانکی انجام شده باشد، شرط پرداخت بانکی به‌تنهایی جایگزین شرایط ماده ۱۴۷ نیست. هزینه باید متعارف، مستند و منحصراً مربوط به تحصیل درآمد مؤسسه باشد. همچنین هزینه پرداختی غیرتهاتری از ۲۰۰ میلیون ریال به بالا، برای پذیرش نیازمند پرداخت یا تسویه از طریق سامانه بانکی است؛ این شرط شکلی، هزینه شخصی را قابل قبول نمی‌کند.');
    await choose('city-loss-depreciation',
      'هزینه استهلاک ثبت‌شده ۵۵۰ میلیون ریال است؛ جدول و بهای تمام‌شده دارایی‌ها فقط ۴۰۰ میلیون ریال استهلاک قابل قبول را پشتیبانی می‌کند؛ اختلاف ۱۵۰ میلیون ریال نیازمند تعدیل طبق مقررات استهلاک است.');
    await choose('city-loss-conclusion',
      'زیان دفتری ۱٬۲۰۰ میلیون ریالی با تعدیلات مستند ۱٬۵۵۰ میلیون ریالی به درآمد مشمول مالیات پیشنهادی ۳۵۰ میلیون ریال پیش از بررسی زیان سنواتی و سایر معافیت‌ها/اعتبارات می‌رسد. این نتیجه مشروط به صحت اسناد و عدم هم‌پوشانی اقلام است؛ زیان‌ده بودن یا مغایرت به‌تنهایی اثبات فرار مالیاتی نیست.');
    await choose('city-loss-depreciation', 'هیچ‌گونه استهلاکی در مالیات قابل قبول نیست.');
    await tester.ensureVisible(find.byKey(const ValueKey('city-check-loss-company-case')));
    await tester.tap(find.byKey(const ValueKey('city-check-loss-company-case')));
    await tester.pumpAndSettle();
    expect(find.textContaining('دوباره تطبیق کن'), findsOneWidget);
    await choose('city-loss-depreciation',
      'هزینه استهلاک ثبت‌شده ۵۵۰ میلیون ریال است؛ جدول و بهای تمام‌شده دارایی‌ها فقط ۴۰۰ میلیون ریال استهلاک قابل قبول را پشتیبانی می‌کند؛ اختلاف ۱۵۰ میلیون ریال نیازمند تعدیل طبق مقررات استهلاک است.');
    await tester.ensureVisible(find.byKey(const ValueKey('city-check-loss-company-case')));
    await tester.tap(find.byKey(const ValueKey('city-check-loss-company-case')));
    await tester.pumpAndSettle();
    expect(find.textContaining('درست است'), findsOneWidget);
    expect(find.textContaining('۳۵۰ میلیون ریال'), findsWidgets);
    expect(find.textContaining('پرداخت بانکی به‌تنهایی جایگزین شرایط ماده ۱۴۷ نیست'), findsOneWidget);
    expect(find.textContaining('از ۲۰۰ میلیون ریال به بالا'), findsWidgets);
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
    final openTarget = find.byKey(const ValueKey('city-open-invoice-network-case'));
    await tester.ensureVisible(openTarget);
    await tester.pumpAndSettle();
    await tester.tap(openTarget);
    await tester.pumpAndSettle();
    expect(find.text('ردیابی زنجیره معاملات | پرونده ۱۴۰۵-۰۳۳'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-network-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await tester.tap(find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, String option) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.text(option).last);
      await tester.pumpAndSettle();
    }
    await choose('city-network-chain',
      'زنجیره ثبت‌شده: تولیدکننده آریا ← واسطه تجارت‌گستر ← خریدار پارس. شماره مالیاتی ۲۲ کاراکتری هر صورتحساب و شماره صورتحساب مرجع در اصلاحی/ابطالی را کنترل کن؛ صورتحساب ردشده خریدار را بدون سند ارجاعی، باطل فرض نکن.');
    await choose('city-network-payment',
      'از حساب پارس ۱٬۱۵۰ به تجارت‌گستر و از آنجا ۱٬۱۲۰ به آریا منتقل شده؛ اختلاف ۳۰ میلیون ریال باید از نظر کارمزد، بدهی، تهاتر یا گردش برگشتی مستند شود. پرداخت بانکی به‌تنهایی ماهیت معامله را ثابت نمی‌کند.');
    await choose('city-network-conclusion',
      'مدارک فعلی برای احراز کامل نقش واسطه کافی نیست: تحویل مستقیم کالا از آریا به پارس ثبت شده، اما اسناد انبار/حمل تجارت‌گستر ارائه نشده و نشانی و مدیر تماس مشترک قرینه بررسی است. باید اصالت معامله، اختیار و نقش واقعی واسطه، تحویل، اصلاح/ابطال صورتحساب و جریان وجوه تکمیل شود؛ فعلاً نه معامله صوری و نه جرم قطعی اعلام نشود.');
    await tester.ensureVisible(find.byKey(const ValueKey('city-check-invoice-network-case')));
    await tester.tap(find.byKey(const ValueKey('city-check-invoice-network-case')));
    await tester.pumpAndSettle();
    expect(find.textContaining('تحلیل درست است'), findsOneWidget);
    expect(find.textContaining('قرینه تحقیق'), findsWidgets);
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
    final openTarget = find.byKey(const ValueKey('city-open-vat-audit-case'));
    await tester.ensureVisible(openTarget);
    await tester.pumpAndSettle();
    await tester.tap(openTarget);
    await tester.pumpAndSettle();
    expect(find.text('رسیدگی مالیات بر ارزش افزوده | پرونده ۱۴۰۵-۰۳۴'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-vat-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await tester.tap(find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, String option) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.text(option).last);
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
    await tester.tap(find.byKey(const ValueKey('city-check-vat-audit-case')));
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
    final openTarget = find.byKey(const ValueKey('city-open-payroll-audit-case'));
    await tester.ensureVisible(openTarget);
    await tester.pumpAndSettle();
    await tester.tap(openTarget);
    await tester.pumpAndSettle();
    expect(find.text('رسیدگی مالیات حقوق | پرونده ۱۴۰۵-۰۳۵'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-payroll-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await tester.tap(find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, String option) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.text(option).last);
      await tester.pumpAndSettle();
    }
    await choose('city-payroll-base',
      'حقوق نقدی ۶٬۰۰۰ + پاداش شغلی ۹۰۰ + مزایای نقدی شغل ۳۰۰ = درآمد مشمول قبل از معافیت ۷٬۲۰۰ میلیون ریال؛ اقلام مرتبط با شغل در پایه منظور می‌شوند و کسور بیمه/بازنشستگی بدون حکم قانونی از پایه کسر نمی‌شوند.');
    await choose('city-payroll-tax',
      'فرض آموزشی معافیت سالانه ماده ۸۴ برابر ۳٬۶۰۰ میلیون ریال است؛ مازاد ۳٬۶۰۰ تا سقف هفت برابر معافیت با نرخ ۱۰٪ محاسبه می‌شود: ۳۶۰ میلیون ریال. نرخ ۲۰٪ فقط نسبت به مازاد بر هفت برابر سقف معافیت اعمال می‌شود.');
    await choose('city-payroll-duty',
      'کارفرمای اصلی ۳۶۰ میلیون ریال را هنگام پرداخت/تخصیص کسر و تا پایان ماه بعد همراه فهرست حقوق ارسال می‌کند. پرداخت‌کننده مستقل بابت حق‌الزحمه ۱٬۰۰۰ میلیون ریالی، با رعایت معافیت‌های قانونی مربوط به حقوق به‌جز معافیت ماده ۸۴، ۱۰٪ یعنی ۱۰۰ میلیون ریال کسر و تا پایان ماه بعد فهرست و وجه را ایصال می‌کند.');
    await choose('city-payroll-conclusion',
      'جمع مالیات کسرشده در سناریو ۴۶۰ میلیون ریال است: ۳۶۰ توسط کارفرمای اصلی طبق ماده ۸۵ و ۱۰۰ توسط پرداخت‌کننده مستقل طبق تبصره ۱ ماده ۸۶. فهرست و پرداخت هر دو باید تا پایان ماه بعد انجام شود. معافیت ۳٬۶۰۰ صرفاً فرض آموزشی است و باید در پرونده واقعی با قانون بودجه همان سال جایگزین شود.');
    await tester.ensureVisible(find.byKey(const ValueKey('city-check-payroll-audit-case')));
    await tester.tap(find.byKey(const ValueKey('city-check-payroll-audit-case')));
    await tester.pumpAndSettle();
    expect(find.textContaining('درست است'), findsOneWidget);
    expect(find.textContaining('۴۶۰ میلیون ریال'), findsWidgets);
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
    final openTarget = find.byKey(const ValueKey('city-open-contractor-tax-case'));
    await tester.ensureVisible(openTarget);
    await tester.pumpAndSettle();
    await tester.tap(openTarget);
    await tester.pumpAndSettle();
    expect(find.text('رسیدگی مالیات تکلیفی و پیمانکاری | پرونده ۱۴۰۵-۰۳۶'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-contractor-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await tester.tap(find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, String option) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.text(option).last);
      await tester.pumpAndSettle();
    }
    await choose('city-contractor-classification',
      'قرارداد ۱۲٬۰۰۰ میلیون ریالی با شرکت پیمانکار: ماده ۱۰۴ و تبصره‌های آن به موجب بند ۲۵ اصلاحیه ۱۳۹۴ حذف شده است؛ بنابراین صرف عنوان پیمانکاری، مجوز کسر علی‌الحساب عمومی ۵٪ طبق ماده ۱۰۴ سابق نیست. درآمد شرکت پیمانکار تابع مقررات مالیات اشخاص حقوقی از جمله ماده ۱۰۵ است.');
    await choose('city-contractor-withholding',
      'حق‌الزحمه ۱٬۰۰۰ میلیون ریالی شخص حقیقی، در این سناریو با احراز ماهیت درآمد حقوق و پرداخت از سوی شخصی غیر از پرداخت‌کننده اصلی حقوق، مشمول تبصره ۱ ماده ۸۶ است: با فرض نبود معافیت قابل اعمال به‌جز معافیت ماده ۸۴ که در این حکم قابل استفاده نیست، مالیات مقطوع ۱۰٪ برابر ۱۰۰ میلیون ریال است. این حکم را نباید به هر قرارداد با شخص حقیقی بدون احراز ماهیت پرداخت تعمیم داد.');
    await choose('city-contractor-compliance',
      'برای شرکت پیمانکار: قرارداد، صورت‌وضعیت تأییدشده، صورت‌حساب، تحویل کار، پرداخت‌ها و ثبت درآمد/هزینه را تطبیق بده و مالیات عملکرد را در چارچوب مواد ۱۰۵ و ۱۱۰ بررسی کن؛ کسر ۵٪ بر مبنای ماده ۱۰۴ سابق را مطالبه نکن. برای حق‌الزحمه شخص حقیقی: هنگام پرداخت کسر، فهرست مشخصات و مبلغ را تهیه و مالیات را حداکثر تا پایان ماه بعد پرداخت کن؛ در صورت عدم کسر/پرداخت، مسئولیت پرداخت و جرایم طبق تبصره ۱ ماده ۸۶ متوجه پرداخت‌کننده است.');
    await tester.ensureVisible(find.byKey(const ValueKey('city-check-contractor-tax-case')));
    await tester.tap(find.byKey(const ValueKey('city-check-contractor-tax-case')));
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
    final openTarget = find.byKey(const ValueKey('city-open-rental-tax-case'));
    await tester.ensureVisible(openTarget);
    await tester.pumpAndSettle();
    await tester.tap(openTarget);
    await tester.pumpAndSettle();
    expect(find.text('رسیدگی مالیات اجاره املاک | پرونده ۱۴۰۵-۰۳۷'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-rental-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await tester.tap(find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, String option) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.text(option).last);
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
    await tester.tap(find.byKey(const ValueKey('city-check-rental-tax-case')));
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
    final openTarget = find.byKey(const ValueKey('city-open-vat-chain-case'));
    await tester.ensureVisible(openTarget);
    await tester.pumpAndSettle();
    await tester.tap(openTarget);
    await tester.pumpAndSettle();
    expect(find.text('رسیدگی زنجیره معاملات و اعتبار VAT | پرونده ۱۴۰۵-۰۳۸'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-vat-chain-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await tester.tap(find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, String option) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.text(option).last);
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
    await tester.tap(find.byKey(const ValueKey('city-check-vat-chain-case')));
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
    final openTarget = find.byKey(const ValueKey('city-open-shell-company-case'));
    await tester.ensureVisible(openTarget);
    await tester.pumpAndSettle();
    await tester.tap(openTarget);
    await tester.pumpAndSettle();
    expect(find.text('کشف معاملات غیرواقعی و شرکت صوری | پرونده ۱۴۰۵-۰۳۹'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-shell-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await tester.tap(find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, String option) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.text(option).last);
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
    await tester.tap(find.byKey(const ValueKey('city-check-shell-company-case')));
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
    final openTarget = find.byKey(const ValueKey('city-open-government-contract-case'));
    await tester.ensureVisible(openTarget);
    await tester.pumpAndSettle();
    await tester.tap(openTarget);
    await tester.pumpAndSettle();
    expect(find.text('رسیدگی جامع قرارداد پیمانکاری دولتی | پرونده ۱۴۰۵-۰۴۰'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-government-contract-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await tester.tap(find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, String option) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.text(option).last);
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
    await tester.tap(find.byKey(const ValueKey('city-check-government-contract-case')));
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
    final openTarget = find.byKey(const ValueKey('city-open-import-audit-case'));
    await tester.ensureVisible(openTarget);
    await tester.pumpAndSettle();
    await tester.tap(openTarget);
    await tester.pumpAndSettle();
    expect(find.text('رسیدگی واردات، گمرک و اعتبار مالیاتی | پرونده ۱۴۰۵-۰۴۱'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-import-audit-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await tester.tap(find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, String option) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.text(option).last);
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
    await tester.tap(find.byKey(const ValueKey('city-check-import-audit-case')));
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
    final openTarget = find.byKey(const ValueKey('city-open-manufacturing-audit-case'));
    await tester.ensureVisible(openTarget);
    await tester.pumpAndSettle();
    await tester.tap(openTarget);
    await tester.pumpAndSettle();
    expect(find.text('رسیدگی جامع شرکت تولیدی و صنعتی | پرونده ۱۴۰۵-۰۴۲'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-manufacturing-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await tester.tap(find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, int optionIndex) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      final dropdown = find.descendant(
        of: find.byKey(ValueKey(key)),
        matching: find.byType(DropdownButton<String>),
      );
      await tester.tap(dropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('$key-option-$optionIndex')));
      await tester.pumpAndSettle();
    }
    await choose('city-manufacturing-material', 0);
    await choose('city-manufacturing-cost', 0);
    await choose('city-manufacturing-inventory', 0);
    await choose('city-manufacturing-scrap', 0);
    await choose('city-manufacturing-sales', 0);
    await tester.ensureVisible(find.byKey(const ValueKey('city-check-manufacturing-audit-case')));
    await tester.tap(find.byKey(const ValueKey('city-check-manufacturing-audit-case')));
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
    final openTarget = find.byKey(const ValueKey('city-open-knowledge-based-audit-case'));
    await tester.ensureVisible(openTarget);
    await tester.pumpAndSettle();
    await tester.tap(openTarget);
    await tester.pumpAndSettle();
    expect(find.text('رسیدگی مالیاتی شرکت‌های دانش‌بنیان | پرونده ۱۴۰۵-۰۴۳'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-knowledge-based-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await tester.tap(find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, String option) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.text(option).last);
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
    await tester.tap(find.byKey(const ValueKey('city-check-knowledge-based-audit-case')));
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
    final openTarget = find.byKey(const ValueKey('city-open-contractor-progress-audit-case'));
    await tester.ensureVisible(openTarget);
    await tester.pumpAndSettle();
    await tester.tap(openTarget);
    await tester.pumpAndSettle();
    expect(find.text('رسیدگی مالیاتی شرکت‌های پیمانکاری و صورت‌وضعیت‌ها | پرونده ۱۴۰۵-۰۴۴'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-contractor-progress-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await tester.tap(find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, String option) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.text(option).last);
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
    await tester.tap(find.byKey(const ValueKey('city-check-contractor-progress-audit-case')));
    await tester.pumpAndSettle();
    expect(find.textContaining('تحلیل درست است'), findsOneWidget);
    expect(find.textContaining('۱۸٬۰۰۰ - ۱٬۸۰۰ - ۹۰۰ - ۳۰۰ = ۱۵٬۰۰۰'), findsWidgets);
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
    final openTarget = find.byKey(const ValueKey('city-open-bank-audit-case'));
    await tester.ensureVisible(openTarget);
    await tester.pumpAndSettle();
    await tester.tap(openTarget);
    await tester.pumpAndSettle();
    expect(find.text('رسیدگی مالیاتی بانک‌ها و مؤسسات اعتباری | پرونده ۱۴۰۵-۰۴۵'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-bank-audit-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await tester.tap(find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, String option) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.text(option).last);
      await tester.pumpAndSettle();
    }
    await choose('city-bank-income',
      'مانده تسهیلات ۵۰٬۰۰۰ میلیون ریال است. سود قراردادی شناسایی‌شده ۵٬۰۰۰، وصول‌شده ۳٬۸۰۰ و مانده ۱٬۲۰۰ میلیون ریال است. قرارداد، برنامه اقساط، وضعیت سررسید، امهال، وثایق، وصول بعدی و رویه شناسایی درآمد را بررسی کن؛ صرف عدم وصول، به‌تنهایی مجوز حذف خودکار درآمد یا اثبات وصول آن نیست. تفاوت سود تحقق‌یافته، سود معوق و سود مشکوک‌الوصول را با مستندات و ضوابط قابل اعمال دوره تطبیق بده.');
    await choose('city-bank-fees',
      'درآمد کارمزدی ثبت‌شده ۷۰۰ میلیون ریال است. کارمزد افتتاح، تعهد، ضمانت‌نامه، خدمات پرداخت و سایر خدمات را بر اساس قرارداد، تعرفه و زمان ارائه خدمت تفکیک کن؛ کارمزد دریافت‌شده بابت خدمت آتی را بدون بررسی تعهدات و مبنای شناسایی، تماماً درآمد قطعی دوره فرض نکن. وجه التزام مطالبه‌شده ۳۰۰ و وصول‌شده ۱۰۰ میلیون ریال است؛ مانده ۲۰۰ را با قرارداد، تحقق شرط، محاسبه و قابلیت مطالبه مستند کن.');
    await choose('city-bank-reserve',
      'ذخیره حسابداری مطالبات مشکوک‌الوصول ۱٬۵۰۰ میلیون ریال است؛ مانده ذخیره قبلی ۹۰۰ و مطالبات غیرقابل وصول اثبات‌شده در دوره ۱٬۲۰۰ میلیون ریال است. صرف ثبت ذخیره حسابداری یا مدل زیان اعتباری مورد انتظار، به‌تنهایی پذیرش مالیاتی کل ۱٬۵۰۰ را ثابت نمی‌کند. بند ۲۳ ماده ۱۴۸ را با اثبات مطالبات لاوصول و مازاد بر مانده ذخیره تطبیق بده؛ در فرض ارقام پرونده، حداکثر مازاد قابل بررسی ۳۰۰ میلیون ریال است؛ این مبلغ نیز فقط پس از احراز شرایط و مدارک هر مطالبه قابل پذیرش است، نه صرفاً به دلیل محاسبه عددی. شرایط و مدارک هر مطالبه باید جداگانه احراز شود.');
    await choose('city-bank-related',
      'تسهیلات اشخاص مرتبط ۸٬۰۰۰ میلیون ریال است. مالکیت، مدیریت مشترک، مصوبات اعتباری، وثایق، نرخ و شرایط تسهیلات، جریان وجوه و بازپرداخت را با تسهیلات مشتریان مستقل مقایسه کن. رابطه به‌تنهایی اثبات تخلف نیست؛ اما شرایط غیرمتعارف، تضاد منافع یا نبود مستندات می‌تواند ریسک رسیدگی باشد. تسهیلات اعطایی را با درآمد سود، مانده اصل و دریافت‌های بانکی خلط نکن.');
    await choose('city-bank-tax',
      'دفاتر کل و معین، گزارش سامانه تسهیلات، قراردادها، صورتحساب‌ها، گردش حساب، صورت‌های مالی و اظهارنامه عملکرد را تطبیق بده. هزینه سود و کارمزد پرداختی برای عملیات مؤسسه را با بند ۱۸ ماده ۱۴۸ و سایر هزینه‌ها را با شرایط مواد ۱۴۷ و ۱۴۸ بررسی کن. مطالبات لاوصول فقط در چارچوب بند ۲۳ ماده ۱۴۸ و با اثبات و مازاد بر مانده ذخیره بررسی می‌شود. درآمد مشمول مالیات شخص حقوقی پس از تعدیلات قانونی و با رعایت ماده ۱۰۵ تعیین می‌شود؛ هیچ ذخیره یا هزینه‌ای صرفاً به دلیل ثبت حسابداری خودکار پذیرفته نیست.');
    await tester.ensureVisible(find.byKey(const ValueKey('city-check-bank-audit-case')));
    await tester.tap(find.byKey(const ValueKey('city-check-bank-audit-case')));
    await tester.pumpAndSettle();
    expect(find.textContaining('رسیدگی درست انجام شد'), findsOneWidget);
    expect(find.textContaining('حداکثر مازاد قابل بررسی طبق بند ۲۳ ماده ۱۴۸: ۳۰۰؛ پذیرش منوط به احراز شرایط و مدارک هر مطالبه است.'), findsWidgets);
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
    final openTarget = find.byKey(const ValueKey('city-open-insurance-audit-case'));
    await tester.ensureVisible(openTarget);
    await tester.pumpAndSettle();
    await tester.tap(openTarget);
    await tester.pumpAndSettle();
    expect(find.text('رسیدگی مالیاتی شرکت‌های بیمه | پرونده ۱۴۰۵-۰۴۶'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-insurance-audit-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await tester.tap(find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, String option) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.text(option).last);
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
      'ماده ۱۰۹ را به‌صورت جدول اقلام افزاینده و کاهنده بازسازی کن: ذخایر فنی ابتدای سال، حق بیمه مستقیم خالص، اتکایی قبولی خالص، درآمدهای اتکایی و سایر درآمدها؛ سپس هزینه‌های مقرر از جمله تمبر، پزشکی بیمه زندگی، کارمزد مستقیم، حق بیمه اتکایی واگذاری، سهم صندوق، خسارت‌های پرداختی، مشارکت منافع و ذخایر فنی پایان سال را کسر کن. در این مثال، مجموع اقلام افزاینده ۲۶٬۶۰۰ و کسورات احصاشده در ماده ۱۰۹، با احتساب ذخایر فنی پایان سال، ۱۵٬۰۰۰ میلیون ریال است. بهره سپرده‌های اتکایی واگذاری ۵۰ و سایر هزینه‌ها و استهلاک فرضی ۲٬۰۰۰ میلیون ریال، جدا از فهرست ماده ۱۰۹ و مشروط به احراز شرایط مواد ۱۴۷ و ۱۴۸ بررسی می‌شوند؛ با فرض پذیرش این ۲٬۰۵۰ میلیون ریال و نبود هم‌پوشانی، مجموع کسورات ۱۷٬۰۵۰ و مانده محاسباتی ۹٬۵۵۰ میلیون ریال خواهد بود. مالیات نهایی را بدون کنترل تمام اقلام و مقررات دوره اعلام نکن.');
    await choose('city-insurance-vat',
      'بند ۸ بخش «ب» ماده ۹ قانون مالیات بر ارزش افزوده، خدمات بیمه‌های زندگی، بیمه محصولات کشاورزی، بیمه اجتماعی و درمان تکمیلی را معاف می‌کند؛ این معافیت به همه رشته‌های بیمه تسری ندارد. خدمات بیمه‌ای خارج از این فهرست، در نبود معافیت خاص دیگر، تابع حکم عمومی عرضه خدمت و نرخ ماده ۷ است. طبق تبصره ۲ ماده ۸، مؤدی که صرفاً عرضه معاف دارد، حق کسر یا استرداد مالیات خرید مرتبط را ندارد؛ در فعالیت مختلط، طبق تبصره ۳ فقط مالیات خرید نهاده‌های مورد نیاز برای تولید خدمات مشمول قابل کسر، تهاتر یا استرداد است. برای هزینه مشترک، بدون احراز مبنای قانونی و دستورالعمل قابل اعمال، اعتبار کامل را مفروض نگیر.');
    await tester.ensureVisible(find.byKey(const ValueKey('city-check-insurance-audit-case')));
    await tester.tap(find.byKey(const ValueKey('city-check-insurance-audit-case')));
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
    final openTarget = find.byKey(const ValueKey('city-open-listed-company-audit-case'));
    await tester.ensureVisible(openTarget);
    await tester.pumpAndSettle();
    await tester.tap(openTarget);
    await tester.pumpAndSettle();
    expect(find.text('رسیدگی مالیاتی شرکت‌های بورسی و فرابورسی | پرونده ۱۴۰۵-۰۴۷'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-listed-company-audit-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await tester.tap(find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, String option) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.text(option).last);
      await tester.pumpAndSettle();
    }
    await choose('city-listed-acceptance',
      'شرکت سهامی پذیرفته‌شده در بورس داخلی، در فرض پرونده، مشمول بخشودگی معادل ۱۰٪ از مالیات بر درآمد مربوط از سال پذیرش تا زمان حذف از فهرست است؛ اگر در پایان دوره مالی حداقل ۲۵٪ سهام شناور آزاد با تأیید سازمان داشته باشد، بخشودگی دو برابر می‌شود. برای بازار خارج از بورس، مبنا ۵٪ و با شرط شناوری ۲۵٪، دو برابر آن است. این حکم «کسر از مبلغ مالیات» است، نه کاهش نرخ مالیاتی شرکت؛ پذیرش، استمرار حضور و تأیید سهام شناور را مستند کن.');
    await choose('city-listed-transfer',
      'ارزش فروش سهام و حق تقدم منتقل‌شده در بورس/بازار خارج از بورس دارای مجوز ۱۰٬۰۰۰٬۰۰۰ میلیون ریال است. مالیات مقطوع ماده ۱۴۳ مکرر با نرخ نیم درصد ارزش فروش برابر ۵۰٬۰۰۰ میلیون ریال است. این مالیات از انتقال‌دهنده وصول می‌شود؛ کارگزار آن را هنگام انتقال وصول و واریز کرده و ظرف ده روز رسید و فهرست تعداد و مبلغ فروش را برای اداره مالیاتی ارسال می‌کند. آن را با مالیات بر درآمد شرکت ناشر یا مالیات نقل‌وانتقال سهام در شرکت‌های غیر بورسی خلط نکن.');
    await choose('city-listed-capital',
      'اندوخته صرف سهام شرکت پذیرفته‌شده در بورس ۲٬۰۰۰٬۰۰۰ میلیون ریال است. طبق تبصره ۲ ماده ۱۴۳، اندوخته صرف سهام در شرکت سهامی پذیرفته‌شده در بورس مشمول مالیات مقطوع نیم درصد است؛ مبلغ فرضی ۱۰٬۰۰۰ میلیون ریال بوده و شرکت باید تا پایان ماه بعد از تاریخ ثبت افزایش سرمایه آن را پرداخت کند. افزایش سرمایه از محل آورده نقدی، مطالبات حال‌شده یا سود انباشته را با «اندوخته صرف سهام» یکی نگیر؛ مبنا و آثار هرکدام باید جداگانه مستند شود.');
    await choose('city-listed-dividend',
      'سود سهام مصوب ۱٬۵۰۰٬۰۰۰ میلیون ریال است. صورتجلسه مجمع، سود قابل تقسیم، ثبت بدهی، توزیع و پرداخت سود ناشر ثبت‌شده نزد سازمان بورس را صرفاً به‌صورت سامانه‌ای از طریق شرکت سپرده‌گذاری مرکزی اوراق بهادار و تسویه وجوه یا با تأیید آن انجام‌شده احراز کن؛ سپس فهرست سهامداران، مصوبه مجمع و گردش بانکی را تطبیق بده. سود سهام، هزینه قابل قبول برای محاسبه درآمد مشمول مالیات شرکت توزیع‌کننده نیست؛ آن را از هزینه‌های عملیاتی و سود انباشته تفکیک کن. تکلیف صدور صورتحساب الکترونیکی هم‌زمان با تقسیم سود و پرداخت سامانه‌ای ناشر ثبت‌شده را با ماده ۱۶ مکرر قانون پایانه‌های فروشگاهی تطبیق بده.');
    await choose('city-listed-reconcile',
      'برای شرکت پذیرفته‌شده، درآمد مشمول مالیات عملیاتی را مستقل از مالیات مقطوع نقل‌وانتقال سهام سهامداران محاسبه کن. فرض پرونده: درآمد مشمول مالیات پیش از بخشودگی ۲۰٬۰۰۰٬۰۰۰ میلیون ریال و مالیات محاسبه‌شده با نرخ فرضی ۲۵٪ برابر ۵٬۰۰۰٬۰۰۰ میلیون ریال است. در صورت احراز پذیرش در بورس و شرایط ماده ۱۴۳، بخشودگی پایه ۱۰٪ مالیات یعنی ۵۰۰٬۰۰۰ و مالیات پس از بخشودگی ۴٬۵۰۰٬۰۰۰ میلیون ریال می‌شود؛ با احراز حداقل ۲۵٪ سهام شناور آزاد و تأیید سازمان، بخشودگی دو برابر یعنی ۱٬۰۰۰٬۰۰۰ و مالیات پس از بخشودگی ۴٬۰۰۰٬۰۰۰ میلیون ریال است. این ارقام صرفاً مثال آموزشی‌اند؛ برای فرابورس، شرکت‌های حذف‌شده، دوره‌های خاص و نرخ واقعی، حکم و وضعیت همان سال را جداگانه بررسی کن.');
    await tester.ensureVisible(find.byKey(const ValueKey('city-check-listed-company-audit-case')));
    await tester.tap(find.byKey(const ValueKey('city-check-listed-company-audit-case')));
    await tester.pumpAndSettle();
    expect(find.textContaining('تحلیل درست است'), findsOneWidget);
    expect(find.textContaining('۵۰٬۰۰۰'), findsWidgets);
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
    final openTarget = find.byKey(const ValueKey('city-open-logistics-audit-case'));
    await tester.ensureVisible(openTarget);
    await tester.pumpAndSettle();
    await tester.tap(openTarget);
    await tester.pumpAndSettle();
    expect(find.text('رسیدگی مالیاتی شرکت‌های حمل‌ونقل و لجستیک | پرونده ۱۴۰۵-۰۵۰'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-logistics-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await tester.tap(find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, String optionPart) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining(optionPart).first);
      await tester.pumpAndSettle();
    }
    await choose('city-logistics-revenue', 'درآمد حمل داخلی و بین‌المللی');
    await choose('city-logistics-vat', 'جزء ۱۳ بند');
    await choose('city-logistics-costs', 'هزینه سوخت ۲٬۴۰۰');
    await choose('city-logistics-subcontract', 'پرداخت به رانندگان');
    await choose('city-logistics-reconcile', 'اطلاعات بارنامه و صورت‌وضعیت');
    await tester.ensureVisible(find.byKey(const ValueKey('city-check-logistics-audit-case')));
    await tester.tap(find.byKey(const ValueKey('city-check-logistics-audit-case')));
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
    final openTarget = find.byKey(const ValueKey('city-open-pharma-audit-case'));
    await tester.ensureVisible(openTarget);
    await tester.pumpAndSettle();
    await tester.tap(openTarget);
    await tester.pumpAndSettle();
    expect(find.text('رسیدگی مالیاتی شرکت‌های دارویی و پخش تجهیزات پزشکی | پرونده ۱۴۰۵-۰۵۱'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      final key = ValueKey('city-pharma-document-$i');
      await tester.ensureVisible(find.byKey(key));
      await tester.tap(find.byKey(key));
      await tester.pumpAndSettle();
    }
    Future<void> choose(String key, String optionPart) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining(optionPart).last);
      await tester.pumpAndSettle();
    }
    await choose('city-pharma-sales', 'فروش ناخالص دارو');
    await choose('city-pharma-vat', 'بند ۱۵ ماده ۹');
    await choose('city-pharma-inventory', 'موجودی اول دوره');
    await choose('city-pharma-marketing', 'هزینه تبلیغات و بازاریابی');
    await choose('city-pharma-distribution', 'فروش به شرکت‌های پخش');
    await tester.ensureVisible(find.byKey(const ValueKey('city-check-pharma-audit-case')));
    await tester.tap(find.byKey(const ValueKey('city-check-pharma-audit-case')));
    await tester.pumpAndSettle();
    expect(find.textContaining('رسیدگی درست انجام شد'), findsOneWidget);
    expect(find.textContaining('گزارش آموزشی در بخش آخرین گزارش ذخیره شد'), findsOneWidget);
    expect(find.byKey(const ValueKey('city-saved-audit-report')), findsOneWidget);
    final savedReport = tester
        .widget<SelectableText>(
          find.descendant(
            of: find.byKey(const ValueKey('city-saved-audit-report')),
            matching: find.byType(SelectableText),
          ),
        )
        .data!;
    expect(savedReport, contains('ارزش افزوده و اعتبار خرید:'));
    expect(
      savedReport,
      contains('معافیت عرضه به معنی اعتبار خودکار مالیات خرید مرتبط نیست'),
    );
    expect(savedReport, contains('طبق مواد ۸ و ۹ تفکیک کن'));
    expect(tester.takeException(), isNull);
  });


  testWidgets('speed challenge times out, advances and finishes cleanly',
      (tester) async {
    final question = <String, dynamic>{
      'id': 'speed-timeout',
      'prompt': 'پرسش زمان‌دار',
      'options': <dynamic>[
        <String, dynamic>{'id': 1, 'text': 'گزینه یک'},
        <String, dynamic>{'id': 2, 'text': 'گزینه دو'},
      ],
    };
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaGamesPage(
        loadQuestions: () async => <dynamic>[question],
        submitAnswer: submitAnswer,
      ),
    ));
    final card = find.ancestor(
      of: find.text('نبرد سرعتی'),
      matching: find.byType(InkWell),
    ).first;
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    await tester.tap(card);
    await tester.pump();
    expect(find.text('زمان: 12 ثانیه'), findsOneWidget);

    await tester.pump(const Duration(seconds: 12));
    expect(find.text('زمان: 0 ثانیه'), findsOneWidget);
    expect(find.text('ادامه'), findsOneWidget);
    await tester.tap(find.text('ادامه'));
    await tester.pumpAndSettle();

    expect(find.text('پایان بازی'), findsOneWidget);
    expect(find.text('تعداد خطا: 1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('escape challenge prevents duplicate answer submission while pending',
      (tester) async {
    final response = Completer<dynamic>();
    var submissions = 0;
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaGamesPage(
        loadQuestions: () async => <dynamic>[
          <String, dynamic>{
            'id': 'escape-pending',
            'prompt': 'پرونده در انتظار بررسی',
            'options': <dynamic>[
              <String, dynamic>{'id': 1, 'text': 'پاسخ یکتا'},
            ],
          },
        ],
        submitAnswer: (questionId, optionId) {
          submissions++;
          return response.future;
        },
      ),
    ));

    final card = find.ancestor(
      of: find.text('فرار از تله مالیاتی'),
      matching: find.byType(InkWell),
    ).first;
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    await tester.tap(card);
    await tester.pumpAndSettle();

    await tester.tap(find.text('پاسخ یکتا'));
    await tester.pump();
    await tester.tap(find.text('پاسخ یکتا'));
    await tester.pump();

    expect(submissions, 1);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    response.complete(<String, dynamic>{
      'is_correct': false,
      'correct_option_id': 2,
      'explanation': 'قرائن پرونده را کامل بررسی کن.',
      'source_reference': 'مواد ۱۴۷ و ۱۴۸',
    });
    await tester.pumpAndSettle();

    expect(submissions, 1);
    expect(find.text('پاسخ نادرست'), findsOneWidget);
    expect(find.textContaining('قرائن پرونده'), findsOneWidget);
    expect(find.textContaining('مواد ۱۴۷ و ۱۴۸'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('escape challenge ends after two incorrect answers',
      (tester) async {
    final questions = <dynamic>[
      <String, dynamic>{
        'id': 'escape-one',
        'prompt': 'مرحله اول',
        'options': <dynamic>[
          <String, dynamic>{'id': 1, 'text': 'پاسخ اول'},
        ],
      },
      <String, dynamic>{
        'id': 'escape-two',
        'prompt': 'مرحله دوم',
        'options': <dynamic>[
          <String, dynamic>{'id': 2, 'text': 'پاسخ دوم'},
        ],
      },
      <String, dynamic>{
        'id': 'escape-three',
        'prompt': 'مرحله سوم نباید نمایش داده شود',
        'options': <dynamic>[
          <String, dynamic>{'id': 3, 'text': 'پاسخ سوم'},
        ],
      },
    ];
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaGamesPage(
        loadQuestions: () async => questions,
        submitAnswer: (questionId, optionId) async => <String, dynamic>{
          'is_correct': false,
          'correct_option_id': 99,
          'explanation': 'پاسخ صحیح را بررسی کن',
          'source_reference': 'ماده آزمایشی',
        },
      ),
    ));
    final card = find.ancestor(
      of: find.text('فرار از تله مالیاتی'),
      matching: find.byType(InkWell),
    ).first;
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    await tester.tap(card);
    await tester.pumpAndSettle();

    await tester.tap(find.text('پاسخ اول'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ادامه'));
    await tester.pumpAndSettle();
    expect(find.text('مرحله دوم'), findsOneWidget);

    await tester.tap(find.text('پاسخ دوم'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ادامه'));
    await tester.pumpAndSettle();

    expect(find.text('پایان بازی'), findsOneWidget);
    expect(find.text('تعداد خطا: 2'), findsOneWidget);
    expect(find.text('مرحله سوم نباید نمایش داده شود'), findsNothing);
    expect(tester.takeException(), isNull);
  });


  testWidgets('escape challenge finishes safely when fewer than five stages exist',
      (tester) async {
    final question = <String, dynamic>{
      'id': 'escape-short',
      'prompt': 'تنها مرحله موجود',
      'options': <dynamic>[
        <String, dynamic>{'id': 1, 'text': 'پاسخ درست'},
      ],
    };
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaGamesPage(
        loadQuestions: () async => <dynamic>[question],
        submitAnswer: submitAnswer,
      ),
    ));
    final card = find.ancestor(
      of: find.text('فرار از تله مالیاتی'),
      matching: find.byType(InkWell),
    ).first;
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    await tester.tap(card);
    await tester.pumpAndSettle();

    expect(find.text('سؤال 1 از 1'), findsOneWidget);
    await tester.tap(find.text('پاسخ درست'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ادامه'));
    await tester.pumpAndSettle();

    expect(find.text('پایان بازی'), findsOneWidget);
    expect(find.text('پاسخ صحیح: 1'), findsOneWidget);
    expect(find.text('تعداد خطا: 0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });


  testWidgets('tax block puzzle places a selected piece, scores it and resets cleanly',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MaterialApp(home: RaqtivaTaxBlocksPage()));
    final piece = find.byKey(const ValueKey('tax-block-piece-0'));
    await tester.ensureVisible(piece);
    await tester.tap(piece);
    await tester.pump();

    final firstCell = find.byKey(const ValueKey('tax-block-cell-0-0'));
    await tester.ensureVisible(firstCell);
    await tester.tap(firstCell);
    await tester.pumpAndSettle();

    final score = tester.widget<Text>(
      find.byKey(const ValueKey('tax-block-score')),
    ).data!;
    expect(int.parse(score.replaceAll(RegExp(r'[^0-9]'), '')), greaterThan(0));
    expect(find.byIcon(Icons.receipt_long), findsWidgets);

    final newGame = find.text('بازی جدید');
    await tester.ensureVisible(newGame);
    await tester.tap(newGame);
    await tester.pumpAndSettle();

    expect(tester.widget<Text>(
      find.byKey(const ValueKey('tax-block-score')),
    ).data, 'امتیاز: 0');
    expect(find.byIcon(Icons.receipt_long), findsNothing);
    expect(tester.takeException(), isNull);
  });


  testWidgets('tax sudoku rejects a completed grid with duplicate terms and can restart', (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MaterialApp(home: RaqtivaTaxSudokuPage()));

    const answer = <int>[
      1, 2, 3, 4,
      3, 4, 1, 2,
      2, 1, 4, 3,
      4, 3, 2, 1,
    ];
    const puzzle = <int>[
      1, 0, 0, 4,
      0, 4, 1, 0,
      2, 0, 4, 0,
      0, 3, 0, 1,
    ];

    for (var i = 0; i < 16; i++) {
      if (puzzle[i] != 0) continue;
      final cell = find.byKey(ValueKey('sudoku-cell-$i'));
      await tester.ensureVisible(cell);
      await tester.tap(cell);
      await tester.pump();
      final wrongTerm = i == 1 ? 1 : answer[i];
      final term = find.byKey(ValueKey('sudoku-term-$wrongTerm'));
      await tester.ensureVisible(term);
      await tester.tap(term);
      await tester.pump();
    }

    await tester.ensureVisible(find.text('بررسی جدول'));
    await tester.tap(find.text('بررسی جدول'));
    await tester.pumpAndSettle();

    expect(find.text('آفرین! جدول مفاهیم مالیاتی کامل شد.'), findsNothing);
    expect(find.text('خطاهای ثبت‌شده: 1'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.text('شروع دوباره مرحله'));
    await tester.tap(find.text('شروع دوباره مرحله'));
    await tester.pumpAndSettle();

    expect(find.text('خطاهای ثبت‌شده: 0'), findsOneWidget);
    expect(find.text('بررسی جدول'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tax sudoku accepts a different valid solution for level three',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MaterialApp(home: RaqtivaTaxSudokuPage()));

    const canonical = <int>[
      1, 2, 3, 4,
      3, 4, 1, 2,
      2, 1, 4, 3,
      4, 3, 2, 1,
    ];
    const alternate = <int>[
      3, 2, 1, 4,
      1, 4, 3, 2,
      2, 1, 4, 3,
      4, 3, 2, 1,
    ];
    const puzzles = <List<int>>[
      [1, 0, 0, 4, 0, 4, 1, 0, 2, 0, 4, 0, 0, 3, 0, 1],
      [1, 0, 0, 4, 0, 4, 0, 0, 2, 0, 4, 0, 0, 3, 0, 1],
      [0, 0, 0, 4, 0, 4, 0, 0, 2, 0, 4, 0, 0, 0, 0, 1],
    ];

    Future<void> fillStage(List<int> answer, List<int> puzzle) async {
      for (var i = 0; i < 16; i++) {
        if (puzzle[i] != 0) continue;
        final cell = find.byKey(ValueKey('sudoku-cell-$i'));
        await tester.ensureVisible(cell);
        await tester.tap(cell);
        await tester.pump();
        final term = find.byKey(ValueKey('sudoku-term-${answer[i]}'));
        await tester.ensureVisible(term);
        await tester.tap(term);
        await tester.pump();
      }
      final check = find.text('بررسی جدول');
      await tester.ensureVisible(check);
      await tester.tap(check);
      await tester.pumpAndSettle();
    }

    await fillStage(canonical, puzzles[0]);
    expect(find.text('آفرین! جدول مفاهیم مالیاتی کامل شد.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('sudoku-next-stage')));
    await tester.pumpAndSettle();

    await fillStage(canonical, puzzles[1]);
    expect(find.text('آفرین! جدول مفاهیم مالیاتی کامل شد.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('sudoku-next-stage')));
    await tester.pumpAndSettle();

    await fillStage(alternate, puzzles[2]);
    expect(find.text('آفرین! جدول مفاهیم مالیاتی کامل شد.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });



  testWidgets('restarting the tax administration simulator persists a clean new season',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues({
      'raqtiva_city_progress_v1':
          '{"collection":73,"serviceQuality":81,"compliance":64,"accuracy":58,"turn":4,"resolvedCases":3,"eventsResolved":1,"units":["واحد آموزش و پاسخگویی"],"lastAuditReport":"گزارش دوره قبلی"}',
    });
    final preferences = await SharedPreferences.getInstance();

    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();
    expect(find.text('دوره رسیدگی 4'), findsOneWidget);
    expect(find.textContaining('گزارش دوره قبلی'), findsOneWidget);

    await tester.tap(find.byTooltip('شروع دوباره اداره'));
    await tester.pumpAndSettle();
    expect(find.text('دوره رسیدگی 1'), findsOneWidget);
    expect(find.text('پرونده‌های مختومه: 0  •  واحدهای فعال: 0'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester.pumpWidget(MaterialApp(
      home: RaqtivaTaxEconomyCityPage(preferences: preferences),
    ));
    await tester.pumpAndSettle();

    expect(find.text('دوره رسیدگی 1'), findsOneWidget);
    expect(find.text('پرونده‌های مختومه: 0  •  واحدهای فعال: 0'), findsOneWidget);
    expect(find.textContaining('گزارش دوره قبلی'), findsNothing);
    expect(find.text('شاخص عملکرد اداره: 66'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

}
