import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tax_league/utils/showcase_slide_utils.dart';
import 'package:tax_league/widgets/raqtiva_showcase_carousel.dart';

Future<void> moveToSlide(WidgetTester tester, int index) async {
  for (var i = 0; i < index; i++) {
    await tester.drag(find.byType(PageView), const Offset(-500, 0));
    await tester.pumpAndSettle();
  }
}

Map<String, dynamic> countdownSlide({
  required DateTime now,
  required String title,
  required String examTitle,
  String body = '',
  bool ending = false,
}) {
  return <String, dynamic>{
    'kind': 'exam_countdown',
    'title': title,
    'body': body,
    'duration_seconds': 8,
    'target_at': now
        .add(ending ? const Duration(minutes: 13) : const Duration(minutes: 4))
        .toIso8601String(),
    'countdown_phase': ending ? 'ending' : 'starting',
    'exam_starts_at': (ending
            ? now.subtract(const Duration(minutes: 2))
            : now.add(const Duration(minutes: 4)))
        .toIso8601String(),
    'exam_ends_at': now
        .add(ending ? const Duration(minutes: 13) : const Duration(minutes: 40))
        .toIso8601String(),
    'exam_title': examTitle,
    'server_now': now.toIso8601String(),
    'received_at': now.toIso8601String(),
  };
}

void main() {
  test('there are no hard-coded fallback slides', () {
    expect(fallbackBrandSlides(), isEmpty);
  });

  testWidgets('renders founder identity as the first home slide',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: RaqtivaShowcaseCarousel(
            slides: [
              {
                'kind': 'founder',
                'title': 'بنیانگذار لیگ : وحید اسفندیاری نژاد',
                'body': 'حسابرس ارشد مالیاتی استان خوزستان',
              },
              {
                'kind': 'logo',
                'body': 'رقابت کن، رتبه بگیر، نخبه شو!',
              },
            ],
          ),
        ),
      ),
    );

    expect(find.text('بنیانگذار لیگ : وحید اسفندیاری نژاد'), findsOneWidget);
    expect(find.text('حسابرس ارشد مالیاتی استان خوزستان'), findsOneWidget);
    expect(find.text('رقابت کن، رتبه بگیر، نخبه شو!'), findsNothing);
    final founderImageFinder = find.byWidgetPredicate(
      (widget) => widget is Image && widget.image is AssetImage &&
          (widget.image as AssetImage).assetName ==
              'assets/brand/founder_vahid_esfandiary.jpg',
    );
    expect(founderImageFinder, findsOneWidget);
    final founderImage = tester.widget<Image>(founderImageFinder);
    expect(founderImage.width, 130);
    expect(founderImage.height, 168);
    expect(tester.takeException(), isNull);
  });

  testWidgets('uses the exact approved founder title when admin title is empty',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: RaqtivaShowcaseCarousel(
            slides: [
              {'kind': 'founder', 'title': '', 'body': ''},
            ],
          ),
        ),
      ),
    );

    expect(find.text('بنیانگذار لیگ : وحید اسفندیاری نژاد'), findsOneWidget);
    expect(find.text('حسابرس ارشد مالیاتی استان خوزستان'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('hides countdown entirely when server provides no active exam',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: RaqtivaShowcaseCarousel(
            slides: [
              {'kind': 'message', 'title': 'پیام مدیریت'},
              {'kind': 'logo', 'body': 'لوگوی لیگ'},
            ],
          ),
        ),
      ),
    );

    expect(find.text('شمارش معکوس آزمون شبانه'), findsNothing);
    expect(find.text('زمان آزمون رسمی بعدی هنوز در سامانه زمان‌بندی نشده است.'), findsNothing);
    await moveToSlide(tester, 1);
    expect(find.text('لوگوی لیگ'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('uses administrator-edited countdown title, body and exam title',
      (tester) async {
    final now = DateTime.now().toUtc();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RaqtivaShowcaseCarousel(
            slides: [
              {'kind': 'message', 'title': 'پیام مدیریت'},
              {'kind': 'logo', 'body': 'لوگوی لیگ'},
              countdownSlide(
                now: now,
                title: 'تا شروع رقابت رسمی',
                body: 'برای آزمون آماده شوید',
                examTitle: 'اولین آزمون رسمی',
              ),
            ],
          ),
        ),
      ),
    );

    await moveToSlide(tester, 2);
    expect(find.text('تا شروع رقابت رسمی'), findsOneWidget);
    expect(find.text('برای آزمون آماده شوید'), findsOneWidget);
    expect(find.text('اولین آزمون رسمی'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows remaining time for a currently running official exam',
      (tester) async {
    final now = DateTime.now().toUtc();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RaqtivaShowcaseCarousel(
            slides: [
              {'kind': 'message', 'title': 'پیام مدیریت'},
              {'kind': 'logo', 'body': 'لوگوی لیگ'},
              countdownSlide(
                now: now,
                title: 'زمان باقی‌مانده تا پایان آزمون',
                examTitle: 'آزمون آغازشده',
                ending: true,
              ),
            ],
          ),
        ),
      ),
    );

    await moveToSlide(tester, 2);
    expect(find.text('زمان باقی‌مانده تا پایان آزمون'), findsOneWidget);
    expect(find.text('آزمون آغازشده'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('hides the countdown immediately after the official exam ends',
      (tester) async {
    final now = DateTime.now().toUtc();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RaqtivaShowcaseCarousel(
            slides: [
              {'kind': 'message', 'title': 'پیام مدیریت'},
              {'kind': 'logo', 'body': 'لوگوی لیگ'},
              {
                'kind': 'exam_countdown',
                'title': 'شمارش معکوس',
                'exam_starts_at': now.subtract(const Duration(minutes: 40)).toIso8601String(),
                'exam_ends_at': now.subtract(const Duration(seconds: 1)).toIso8601String(),
                'server_now': now.toIso8601String(),
                'received_at': now.toIso8601String(),
              },
            ],
          ),
        ),
      ),
    );

    expect(find.text('شمارش معکوس'), findsNothing);
    expect(find.text('پیام مدیریت'), findsAtLeastNWidgets(1));
    expect(find.text('معرفی بنیان‌گذار'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('keeps the exact order supplied by the administrator API',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: RaqtivaShowcaseCarousel(
            slides: [
              {'kind': 'message', 'title': 'اسلاید اول'},
              {'kind': 'logo', 'body': 'اسلاید دوم'},
              {'kind': 'message', 'title': 'اسلاید سوم', 'body': 'متن سوم'},
            ],
          ),
        ),
      ),
    );

    expect(find.text('اسلاید اول'), findsOneWidget);
    await moveToSlide(tester, 1);
    expect(find.text('اسلاید دوم'), findsOneWidget);
    await moveToSlide(tester, 1);
    expect(find.text('اسلاید سوم'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('automatically advances after the administrator slide duration',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: RaqtivaShowcaseCarousel(
            slides: [
              {
                'kind': 'message',
                'title': 'اسلاید خودکار اول',
                'duration_seconds': 3,
              },
              {
                'kind': 'logo',
                'body': 'اسلاید خودکار دوم',
                'duration_seconds': 3,
              },
            ],
          ),
        ),
      ),
    );

    expect(find.text('اسلاید خودکار اول'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('اسلاید خودکار دوم'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('resets safely when administrator removes the current slide',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: RaqtivaShowcaseCarousel(
            slides: [
              {'kind': 'message', 'title': 'اسلاید باقی‌مانده'},
              {'kind': 'logo', 'body': 'اسلایدی که حذف می‌شود'},
            ],
          ),
        ),
      ),
    );

    await moveToSlide(tester, 1);
    expect(find.text('اسلایدی که حذف می‌شود'), findsOneWidget);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: RaqtivaShowcaseCarousel(
            slides: [
              {'kind': 'message', 'title': 'اسلاید باقی‌مانده'},
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('اسلاید باقی‌مانده'), findsOneWidget);
    expect(find.byType(PageView), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

}
