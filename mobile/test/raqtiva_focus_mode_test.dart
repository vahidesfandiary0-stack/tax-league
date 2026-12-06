import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tax_league/main.dart' as app;

void main() {
  test('the four home tiles open their agreed destinations', () {
    final publishedExams = app.raqtivaHomeTileNavigation(0);
    expect(publishedExams.accountPage, 0);
    expect(publishedExams.selectedHomeSection, 0);
    expect(app.raqtivaHomeSectionCardIndex(0), 2);

    final resultHistory = app.raqtivaHomeTileNavigation(1);
    expect(resultHistory.accountPage, 0);
    expect(resultHistory.selectedHomeSection, 1);
    expect(app.raqtivaHomeSectionCardIndex(1), 4);

    final leaderboards = app.raqtivaHomeTileNavigation(2);
    expect(leaderboards.accountPage, 0);
    expect(leaderboards.selectedHomeSection, 2);
    expect(app.raqtivaHomeSectionCardIndex(2), 3);

    final performance = app.raqtivaHomeTileNavigation(3);
    expect(performance.accountPage, 10);
    expect(performance.selectedHomeSection, isNull);
  });

  test('home section mapping rejects unknown sections', () {
    expect(() => app.raqtivaHomeSectionCardIndex(3), throwsRangeError);
  });

  test('activating focus mode returns navigation to the home dashboard', () {
    final navigation = app.raqtivaFocusModeNavigation(
      active: true,
      currentAccountPage: 7,
      currentHomeSection: 2,
    );

    expect(navigation.accountPage, 0);
    expect(navigation.selectedHomeSection, isNull);
  });

  test('leaving focus mode preserves the current navigation selection', () {
    final navigation = app.raqtivaFocusModeNavigation(
      active: false,
      currentAccountPage: 4,
      currentHomeSection: 1,
    );

    expect(navigation.accountPage, 4);
    expect(navigation.selectedHomeSection, 1);
  });

  testWidgets(
    'focus mode keeps the real competition card and starts the selected exam',
    (tester) async {
      Map<String, dynamic>? startedExam;
      var openedAccount = false;
      final accountCard = Card(
        child: ListTile(
          title: const Text('حساب کاربری'),
          onTap: () => openedAccount = true,
        ),
      );
      final competitionCard = app.raqtivaCompetitionFieldCard(
        heading: const Text('میدان رقابت'),
        exams: const [
          {
            'id': 'night-exam-17',
            'title': 'آزمون شبانه رسمی',
            'duration_minutes': 45,
            'question_count': 15,
          },
        ],
        busy: false,
        onStartExam: (exam) => startedExam = exam,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(
              children: app.raqtivaFocusModeCards(
                accountCard: accountCard,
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
      expect(find.text('حساب کاربری'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('raqtiva-competition-field-card')),
        findsOneWidget,
      );
      expect(find.text('میدان رقابت'), findsOneWidget);
      expect(find.text('آزمون شبانه رسمی'), findsOneWidget);

      await tester.tap(find.text('حساب کاربری'));
      expect(openedAccount, isTrue);

      await tester.tap(find.text('آزمون شبانه رسمی'));
      await tester.pump();

      expect(startedExam?['id'], 'night-exam-17');
      expect(startedExam?['title'], 'آزمون شبانه رسمی');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('competition exam entry is disabled while dashboard is busy',
      (tester) async {
    var started = false;
    final competitionCard = app.raqtivaCompetitionFieldCard(
      heading: const Text('میدان رقابت'),
      exams: const [
        {
          'id': 'night-exam-busy',
          'title': 'آزمون در حال بارگذاری',
          'duration_minutes': 30,
          'question_count': 10,
        },
      ],
      busy: true,
      onStartExam: (_) => started = true,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: app.raqtivaFocusModeCards(
                accountCard: const Card(child: Text('حساب کاربری')),
              focusNotice: const Card(
                child: Text('حالت تمرکز آزمون فعال است'),
              ),
              competitionCard: competitionCard,
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('آزمون در حال بارگذاری'));
    await tester.pump();

    expect(started, isFalse);
    expect(tester.takeException(), isNull);
  });

  test('locked review chooses the purchase page for each distribution', () {
    const manualPurchasePage = SizedBox(key: ValueKey('manual-purchase'));
    const bazaarPurchasePage = SizedBox(key: ValueKey('bazaar-purchase'));

    expect(
      app.raqtivaSubscriptionPurchasePage(
        useBazaar: false,
        manualPage: manualPurchasePage,
        bazaarPage: bazaarPurchasePage,
      ),
      same(manualPurchasePage),
    );
    expect(
      app.raqtivaSubscriptionPurchasePage(
        useBazaar: true,
        manualPage: manualPurchasePage,
        bazaarPage: bazaarPurchasePage,
      ),
      same(bazaarPurchasePage),
    );
  });

  testWidgets('completed exam always shows a result and a home action',
      (tester) async {
    var returnedHome = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: app.raqtivaExamCompletionView(
            result: const {
              'score': 85,
              'correct_count': 12,
              'wrong_count': 2,
              'blank_count': 1,
            },
            onReturnHome: () => returnedHome = true,
          ),
        ),
      ),
    );

    expect(find.text('آزمون با موفقیت پایان یافت'), findsOneWidget);
    expect(find.text('امتیاز: 85'), findsOneWidget);
    expect(find.text('پاسخ صحیح: 12'), findsOneWidget);
    expect(find.text('بازگشت به صفحه خانه'), findsOneWidget);
    await tester.tap(find.text('بازگشت به صفحه خانه'));
    expect(returnedHome, isTrue);
    expect(tester.takeException(), isNull);
  });
}
