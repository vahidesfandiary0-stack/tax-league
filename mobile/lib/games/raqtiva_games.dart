import 'package:flutter/material.dart';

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
  const RaqtivaGamesPage({super.key, required this.loadQuestions});
  final Future<dynamic> Function() loadQuestions;

  @override
  State<RaqtivaGamesPage> createState() => _RaqtivaGamesPageState();
}

class _RaqtivaGamesPageState extends State<RaqtivaGamesPage> {
  static const games = [
    ('کارآگاه مالیاتی', 'کشف پاسخ درست و بررسی مستندات', Icons.manage_search),
    ('نبرد سرعتی', 'چالش پاسخ‌گویی سریع؛ فعلاً تک‌نفره', Icons.bolt),
    ('فرار از تله مالیاتی', 'عبور از پنج مرحله با حداکثر دو خطا', Icons.route),
    ('درست یا نادرست', 'در مرحله بعد اضافه می‌شود', Icons.rule),
    ('حراج دانش', 'در مرحله بعد اضافه می‌شود', Icons.gavel),
  ];

  List<Map<String, dynamic>> questions = [];
  int index = 0;
  int score = 0;
  String? error;
  bool loading = false;
  bool answered = false;
  bool finished = false;
  int mistakes = 0;

  Future<void> startGame(int gameIndex) async {
    if (gameIndex > 2 || loading) return;
    setState(() {
      loading = true;
      error = null;
      questions = [];
      index = 0;
      score = 0;
      mistakes = 0;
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
              (item['options'] as List).isNotEmpty)
          .toList();
      if (loaded.isEmpty) {
        throw Exception('فعلاً سؤال منتشرشده معتبری برای بازی موجود نیست.');
      }
      if (!mounted) return;
      setState(() {
        questions = loaded;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        error = e.toString().replaceFirst('Exception: ', '');
        loading = false;
      });
    }
  }

  void choose(Map option) {
    if (answered) return;
    final correct = option['is_correct'] == true;
    setState(() {
      answered = true;
      if (correct) {
        score++;
      } else {
        mistakes++;
      }
      if (questions.isNotEmpty &&
          questions[index]['_game_index'] == 2 &&
          mistakes >= 2) {
        finished = true;
      }
    });
  }

  void next() {
    if (index + 1 >= questions.length ||
        (mistakes >= 2 && index >= 1)) {
      setState(() => finished = true);
      return;
    }
    setState(() {
      index++;
      answered = false;
    });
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
                trailing: i < 3
                    ? const Icon(Icons.play_circle_outline)
                    : const Chip(label: Text('مرحله بعد')),
                onTap: i < 3 ? () => startGame(i) : null,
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
        Text('سؤال ' + (index + 1).toString() + ' از ' +
            questions.length.toString()),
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
            color: answered && option['is_correct'] == true
                ? const Color(0xFF214A3B)
                : null,
            child: ListTile(
              title: Text(option['text']?.toString() ?? ''),
              trailing: answered && option['is_correct'] == true
                  ? const Icon(Icons.check_circle, color: Colors.greenAccent)
                  : null,
              onTap: answered ? null : () => choose(option),
            ),
          ),
        if (answered) ...[
          if ((question['explanation'] ?? '').toString().isNotEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text('توضیح: ' + question['explanation'].toString()),
              ),
            ),
          if ((question['source_reference'] ?? '').toString().isNotEmpty)
            Text('منبع: ' + question['source_reference'].toString()),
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
