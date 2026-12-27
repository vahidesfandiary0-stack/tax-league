import 'dart:async';

import 'package:flutter/material.dart';

import 'tax_sudoku.dart';
import 'tax_article_builder.dart';
import 'tax_blocks.dart';
import 'tax_economy_city.dart';
import 'tax_true_false.dart';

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
    ('فرار از تله مالیاتی', 'عبور از حداکثر پنج مرحله با حداکثر دو خطا', Icons.route),
    ('درست یا نادرست', 'ده گزاره مستند؛ امتیاز زنجیره‌ای بگیر', Icons.rule),
    ('حراج دانش', 'برای پاسخ‌ها اعتبار مجازی پیشنهاد بده', Icons.gavel),
    ('سودوکو مالیاتی', 'حل جدول منطقی در سه سطح دشواری', Icons.grid_4x4),
    ('چالش ماده‌محور مالیاتی', 'پاسخ به سؤال‌های دارای مستند قانونی', Icons.menu_book_rounded),
    ('ماده را بساز', 'تکه‌های یک حکم قانونی را مرتب کن', Icons.extension_rounded),
    ('بلوک‌چین مالیاتی', 'قطعات اسناد را بچین و سطرها را پاک کن', Icons.view_module_rounded),
    ('مدیر مالیاتی', 'پرونده رسیدگی کن، تمکین را بالا ببر و اداره‌ات را توسعه بده', Icons.account_balance_rounded),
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
  int auctionWallet = 1000;
  int auctionBid = 100;
  bool auctionBidPlaced = false;
  Timer? gameTimer;

  Future<void> startGame(int selectedGameIndex) async {
    if (selectedGameIndex > 4 || loading) return;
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
      auctionWallet = 1000;
      auctionBid = 100;
      auctionBidPlaced = false;
      lastAnswerCorrect = null;
      correctOptionId = null;
      answerExplanation = null;
      answerSource = null;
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
          lastAnswerCorrect = false;
          correctOptionId = null;
          answerExplanation = null;
          answerSource = null;
          error = null;
          mistakes++;
        });
      } else {
        setState(() => secondsLeft--);
      }
    });
  }

  Future<void> choose(Map option) async {
    if (answered || submittingAnswer || (gameIndex == 4 && !auctionBidPlaced)) return;
    gameTimer?.cancel();
    setState(() {
      submittingAnswer = true;
      error = null;
    });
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
          if (gameIndex == 4) {
            auctionWallet += auctionBid * 2;
          }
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
      if (gameIndex == 1) _startSpeedTimer();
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
      lastAnswerCorrect = null;
      correctOptionId = null;
      answerExplanation = null;
      answerSource = null;
      error = null;
      if (gameIndex == 4) {
        auctionBidPlaced = false;
        auctionBid = 100;
      }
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

  static const gameGradients = [
    [Color(0xFF173B63), Color(0xFF247BA0)],
    [Color(0xFF7A321E), Color(0xFFE58B35)],
    [Color(0xFF45236F), Color(0xFF9B59B6)],
    [Color(0xFF145B55), Color(0xFF36A58C)],
    [Color(0xFF6A4B18), Color(0xFFD6A83D)],
    [Color(0xFF174B57), Color(0xFF2C9B9B)],
    [Color(0xFF4A285F), Color(0xFFB05A91)],
    [Color(0xFF24513B), Color(0xFF59A66A)],
    [Color(0xFF17445B), Color(0xFF2C9B91)],
    [Color(0xFF203A43), Color(0xFF2C7873)],
  ];

  bool _isPlayable(int game) => game <= 9;

  void _openGame(int game) {
    if (game < 3 || game == 4) {
      startGame(game);
    } else if (game == 3) {
      Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => const RaqtivaTaxTrueFalsePage(),
      ));
    } else if (game == 5) {
      Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => const RaqtivaTaxSudokuPage(),
      ));
    } else if (game == 6) {
      startGame(3);
    } else if (game == 7) {
      Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => const RaqtivaArticleBuilderPage(),
      ));
    } else if (game == 8) {
      Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => const RaqtivaTaxBlocksPage(),
      ));
    } else if (game == 9) {
      Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => const RaqtivaTaxEconomyCityPage(),
      ));
    }
  }

  Widget _gameCard(int game) {
    final playable = _isPlayable(game);
    final colors = gameGradients[game];
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: playable ? () => _openGame(game) : null,
        child: Ink(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: colors,
            ),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: Colors.white.withValues(alpha: 0.13)),
            boxShadow: [
              BoxShadow(
                color: colors.last.withValues(alpha: 0.20),
                blurRadius: 13,
                offset: const Offset(0, 7),
              ),
            ],
          ),
          child: Stack(
            children: [
              Positioned(
                left: -18,
                bottom: -24,
                child: Icon(
                  games[game].$3,
                  size: 112,
                  color: Colors.white.withValues(alpha: 0.075),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(13, 14, 13, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.17),
                            borderRadius: BorderRadius.circular(17),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.22),
                            ),
                          ),
                          child: Icon(
                            games[game].$3,
                            size: 29,
                            color: const Color(0xFFFFE6A6),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.17),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            playable ? 'قابل بازی' : 'به‌زودی',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Spacer(),
                    Text(
                      games[game].$1,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        height: 1.45,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      games[game].$2,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.82),
                        fontSize: 10,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 9),
                    Row(
                      children: [
                        Text(
                          playable ? 'شروع چالش' : 'در دست توسعه',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.95),
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const Spacer(),
                        Icon(
                          playable
                              ? Icons.arrow_back_rounded
                              : Icons.lock_outline_rounded,
                          size: 16,
                          color: Colors.white.withValues(alpha: 0.9),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _list() => ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF17263A),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0x33D2B477)),
            ),
            child: const Row(
              children: [
                Icon(Icons.emoji_events_rounded,
                    color: Color(0xFFFFD98A), size: 28),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'بازی کن، مهارتت را بسنج و از چالش‌های مالیاتی لذت ببر. امتیاز این بازی‌ها مستقل از XP و رتبه رسمی لیگ است.',
                    style: TextStyle(height: 1.8, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Text(
              'ماجراجویی‌های تو',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
            ),
          ),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: games.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 0.82,
            ),
            itemBuilder: (context, index) => _gameCard(index),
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
            if (gameIndex == 4) Text('اعتبار: $auctionWallet'),
          ],
        ),
        if (gameIndex == 4 && auctionWallet < 100 && !answered)
          FilledButton(
            key: const ValueKey('auction-finish'),
            onPressed: () => setState(() => finished = true),
            child: const Text('اعتبار کافی نیست؛ پایان حراج'),
          ),
        if (gameIndex == 4 && !answered && auctionWallet >= 100) ...[
          const SizedBox(height: 10),
          const Text('مبلغ پیشنهادی برای این سؤال', style: TextStyle(fontWeight: FontWeight.w900)),
          Wrap(spacing: 8, children: [100, 200, 300].map((amount) => ChoiceChip(
            label: Text('$amount'),
            selected: auctionBid == amount,
            onSelected: auctionBidPlaced || auctionWallet < amount ? null : (_) => setState(() => auctionBid = amount),
          )).toList()),
          FilledButton.tonal(
            key: const ValueKey('auction-place-bid'),
            onPressed: auctionBidPlaced || auctionWallet < auctionBid ? null : () => setState(() {
              auctionWallet -= auctionBid;
              auctionBidPlaced = true;
            }),
            child: Text(auctionBidPlaced ? 'پیشنهاد ثبت شد' : 'ثبت پیشنهاد $auctionBid امتیاز'),
          ),
        ],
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
              onTap: answered || (gameIndex == 4 && !auctionBidPlaced) ? null : () => choose(option),
            ),
          ),
        if (submittingAnswer)
          const Center(child: CircularProgressIndicator()),
        if (error != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(error!,
                style: const TextStyle(color: Colors.orangeAccent)),
          ),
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
              if (gameIndex == 4) Text('اعتبار باقی‌مانده: $auctionWallet'),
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
