import 'dart:async';

import 'package:flutter/material.dart';

import 'tax_sudoku.dart';

class RaqtivaGamesEntryCard extends StatelessWidget {
  const RaqtivaGamesEntryCard({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          onTap: onTap,
          contentPadding: const EdgeInsets.all(14),
          leading: const CircleAvatar(
            backgroundColor: Color(0x33D2B477),
            child: Icon(Icons.sports_esports_rounded,
                color: Color(0xFFFFD98A)),
          ),
          title: const Text('سرگرمی و چالش',
              style: TextStyle(fontWeight: FontWeight.w900)),
          subtitle: const Text('بازی‌های مهارتی مستقل از رتبه رسمی لیگ'),
          trailing: const Icon(Icons.chevron_left_rounded),
        ),
      );
}

class RaqtivaGamesPage extends StatefulWidget {
  const RaqtivaGamesPage({
    super.key,
    required this.loadQuestions,
    required this.submitAnswer,
  });
  final Future<dynamic> Function() loadQuestions;
  final Future<dynamic> Function(String questionId, int optionId) submitAnswer;

  @override
  State<RaqtivaGamesPage> createState() => _RaqtivaGamesPageState();
}

class _RaqtivaGamesPageState extends State<RaqtivaGamesPage> {
  @override
  void dispose() {
    gameTimer?.cancel();
    super.dispose();
  }

  static const games = [
    ('کارآگاه مالیاتی', 'کشف پاسخ درست و بررسی مستندات', Icons.manage_search),
    ('نبرد سرعتی', 'چالش پاسخ‌گویی سریع؛ فعلاً تک‌نفره', Icons.bolt),
    ('فرار از تله مالیاتی', 'عبور از پنج مرحله با حداکثر دو خطا', Icons.route),
    ('درست یا نادرست', 'در مرحله بعد اضافه می‌شود', Icons.rule),
    ('حراج دانش', 'در مرحله بعد اضافه می‌شود', Icons.gavel),
    ('سودوکو مالیاتی', 'حل جدول منطقی در سه سطح دشواری', Icons.grid_4x4),
    ('چالش ماده‌محور مالیاتی', 'پاسخ به سؤال‌های دارای مستند قانونی', Icons.menu_book_rounded),
  ];

  List<Map<String, dynamic>> questions = [];
  int index = 0;
  int score = 0;
  String? error;
  bool loading = false;
  bool answered = false;
  bool submittingAnswer = false;
  bool? lastAnswerCorrect;
  int? correctOptionId;
  String? answerExplanation;
  String? answerSource;
  bool finished = false;
  int mistakes = 0;
  int gameIndex = 0;
  int secondsLeft = 12;
  Timer? gameTimer;

  Future<void> startGame(int selectedGameIndex) async {
    if (selectedGameIndex > 3 || loading) return;
    setState(() {
      loading = true;
      error = null;
      questions = [];
      index = 0;
      score = 0;
      mistakes = 0;
      gameIndex = selectedGameIndex;
      answered = false;
      finished = false;
    });
    try {
      final raw = await widget.loadQuestions();
      if (raw is! List) throw Exception('پاسخ بانک سؤال معتبر نیست.');
      final loaded = raw
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .where((item) => item['options'] is List &&
              (item['options'] as List).isNotEmpty &&
              (selectedGameIndex != 3 ||
                  (item['source_reference']?.toString().trim().isNotEmpty ?? false)))
          .toList();
      if (loaded.isEmpty) {
        throw Exception(selectedGameIndex == 3
            ? 'فعلاً سؤال منتشرشده‌ای با مستند قانونی ثبت‌شده برای این چالش موجود نیست.'
            : 'فعلاً سؤال منتشرشده معتبری برای بازی موجود نیست.');
      }
      if (!mounted) return;
      setState(() {
        questions = loaded;
        loading = false;
      });
      if (gameIndex == 1) _startSpeedTimer();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        error = e.toString().replaceFirst('Exception: ', '');
        loading = false;
      });
    }
  }

  void _startSpeedTimer() {
    gameTimer?.cancel();
    setState(() => secondsLeft = 12);
    gameTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || answered || gameIndex != 1) {
        timer.cancel();
        return;
      }
      if (secondsLeft <= 1) {
        timer.cancel();
        setState(() {
          secondsLeft = 0;
          answered = true;
          mistakes++;
        });
      } else {
        setState(() => secondsLeft--);
      }
    });
  }

  Future<void> choose(Map option) async {
    if (answered || submittingAnswer) return;
    gameTimer?.cancel();
    setState(() => submittingAnswer = true);
    try {
      final result = await widget.submitAnswer(
        questions[index]['id'].toString(),
        int.parse(option['id'].toString()),
      );
      if (!mounted) return;
      if (result is! Map || result['is_correct'] is! bool) {
        throw Exception('نتیجه بررسی پاسخ از سرور معتبر نیست.');
      }
      final correct = result['is_correct'] == true;
      setState(() {
        submittingAnswer = false;
        answered = true;
        lastAnswerCorrect = correct;
        correctOptionId = int.tryParse(result['correct_option_id'].toString());
        answerExplanation = result['explanation']?.toString();
        answerSource = result['source_reference']?.toString();
        if (correct) {
          score++;
        } else {
          mistakes++;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        submittingAnswer = false;
        error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  void next() {
    if (index + 1 >= questions.length ||
        (gameIndex == 2 && mistakes >= 2) ||
        (gameIndex == 2 && index >= 4)) {
      setState(() => finished = true);
      return;
    }
    setState(() {
      index++;
      answered = false;
    });
    if (gameIndex == 1) _startSpeedTimer();
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(title: const Text('سرگرمی و چالش')),
          body: loading
              ? const Center(child: CircularProgressIndicator())
              : questions.isNotEmpty
                  ? finished
                      ? _summary()
                      : _question()
                  : _list(),
        ),
      );

  Widget _list() => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Card(
            child: Padding(
              padding: EdgeInsets.all(15),
              child: Text(
                'امتیاز بازی‌ها مستقل است و به XP، رتبه رسمی لیگ یا نتیجه آزمون شبانه اضافه نمی‌شود.',
                style: TextStyle(height: 1.9),
              ),
            ),
          ),
          for (var i = 0; i < games.length; i++)
            Card(
              child: ListTile(
                leading: Icon(games[i].$3, color: const Color(0xFFE4C98F)),
                title: Text(games[i].$1),
                subtitle: Text(games[i].$2),
                trailing: i < 3 || i == 5 || i == 6
                    ? const Icon(Icons.play_circle_outline)
                    : const Chip(label: Text('مرحله بعد')),
                onTap: i < 3
                    ? () => startGame(i)
                    : i == 5
                        ? () => Navigator.of(context).push(MaterialPageRoute<void>(
                              builder: (_) => const RaqtivaTaxSudokuPage(),
                            ))
                        : i == 6
                            ? () => startGame(3)
                            : null,
              ),
            ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(error!,
                  style: const TextStyle(color: Colors.orangeAccent)),
            ),
        ],
      );

  Widget _question() {
    final question = questions[index];
    final options = (question['options'] as List).whereType<Map>().toList();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('سؤال ' + (index + 1).toString() + ' از ' + questions.length.toString()),
            if (gameIndex == 1) Text('زمان: ' + secondsLeft.toString() + ' ثانیه'),
            if (gameIndex == 2) Text('خطا: ' + mistakes.toString() + ' از ۲'),
          ],
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(15),
            child: Text(question['prompt']?.toString() ?? '',
                style: const TextStyle(height: 2, fontWeight: FontWeight.w800)),
          ),
        ),
        for (final option in options)
          Card(
            color: answered && int.tryParse(option['id'].toString()) == correctOptionId
                ? const Color(0xFF214A3B)
                : null,
            child: ListTile(
              title: Text(option['text']?.toString() ?? ''),
              trailing: answered && int.tryParse(option['id'].toString()) == correctOptionId
                  ? const Icon(Icons.check_circle, color: Colors.greenAccent)
                  : null,
              onTap: answered ? null : () => choose(option),
            ),
          ),
        if (submittingAnswer)
          const Center(child: CircularProgressIndicator()),
        if (answered) ...[
          Text(lastAnswerCorrect == true ? 'پاسخ صحیح' : 'پاسخ نادرست',
              style: TextStyle(
                  color: lastAnswerCorrect == true ? Colors.greenAccent : Colors.orangeAccent,
                  fontWeight: FontWeight.w900)),
          if ((answerExplanation ?? '').isNotEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text('توضیح: ' + answerExplanation!),
              ),
            ),
          if ((answerSource ?? '').isNotEmpty)
            Text('منبع: ' + answerSource!),
          FilledButton(onPressed: next, child: const Text('ادامه')),
        ],
      ],
    );
  }

  Widget _summary() => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.emoji_events_outlined,
                  size: 48, color: Color(0xFFFFD98A)),
              const SizedBox(height: 12),
              const Text('پایان بازی',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
              Text('پاسخ صحیح: ' + score.toString()),
              Text('تعداد خطا: ' + mistakes.toString()),
              const SizedBox(height: 12),
              const Text(
                'این نتیجه فقط برای همین نوبت بازی است و به XP یا رتبه رسمی منتقل نمی‌شود.',
                textAlign: TextAlign.center,
                style: TextStyle(height: 1.8),
              ),
              FilledButton(
                onPressed: () => setState(() {
                  questions = [];
                  finished = false;
                }),
                child: const Text('بازگشت به بازی‌ها'),
              ),
            ],
          ),
        ),
      );
}
