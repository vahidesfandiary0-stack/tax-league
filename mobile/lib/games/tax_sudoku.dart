import 'package:flutter/material.dart';

class RaqtivaTaxSudokuPage extends StatefulWidget {
  const RaqtivaTaxSudokuPage({super.key});
  @override
  State<RaqtivaTaxSudokuPage> createState() => _RaqtivaTaxSudokuPageState();
}

class _RaqtivaTaxSudokuPageState extends State<RaqtivaTaxSudokuPage> {
  static const terms = ['اظهارنامه', 'صورتحساب', 'برگ تشخیص', 'پرداخت مالیات'];
  static const puzzles = [
    [1,0,0,4,0,4,1,0,2,0,4,0,0,3,0,1],
    [1,0,0,4,0,4,0,0,2,0,4,0,0,3,0,1],
    [0,0,0,4,0,4,0,0,2,0,4,0,0,0,0,1],
  ];
  static const levels = ['آغازگر', 'حسابرس', 'نخبه'];
  int level = 0, selected = -1, mistakes = 0;
  late List<int> board;
  bool completed = false;

  @override
  void initState() { super.initState(); reset(); }

  bool get _canEditSelectedCell =>
      selected >= 0 && !completed && puzzles[level][selected] == 0;

  void reset() {
    board = List<int>.from(puzzles[level]);
    selected = -1;
    completed = false;
  }

  void choose(int term) {
    if (selected < 0 || completed || puzzles[level][selected] != 0) return;
    setState(() => board[selected] = term);
  }

  void check() {
    if (board.contains(0)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('هنوز همه خانه‌ها را تکمیل نکرده‌ای!')));
      return;
    }
    if (_isValidSolution()) {
      setState(() => completed = true);
    } else {
      setState(() => mistakes++);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('هنوز یک مغایرت وجود دارد؛ دوباره بررسی کن.')));
    }
  }

  bool _isValidSolution() {
    const required = {1, 2, 3, 4};
    bool containsAllTerms(List<int> values) {
      final termsInGroup = values.toSet();
      return termsInGroup.length == 4 && termsInGroup.containsAll(required);
    }

    for (var row = 0; row < 4; row++) {
      if (!containsAllTerms(
          List.generate(4, (col) => board[row * 4 + col]))) {
        return false;
      }
    }
    for (var col = 0; col < 4; col++) {
      if (!containsAllTerms(
          List.generate(4, (row) => board[row * 4 + col]))) {
        return false;
      }
    }
    for (var boxRow = 0; boxRow < 2; boxRow++) {
      for (var boxCol = 0; boxCol < 2; boxCol++) {
        final values = <int>[
          for (var row = 0; row < 2; row++)
            for (var col = 0; col < 2; col++)
              board[(boxRow * 2 + row) * 4 + boxCol * 2 + col],
        ];
        if (!containsAllTerms(values)) return false;
      }
    }
    return true;
  }

  void next() {
    if (level == 2) { Navigator.of(context).pop(); return; }
    setState(() { level++; mistakes = 0; reset(); });
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      appBar: AppBar(title: const Text('سودوکو مفاهیم مالیاتی')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(
            crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('مرحله ${level + 1} از ۳ • ${levels[level]}',
                style: const TextStyle(fontWeight: FontWeight.w900)),
              const SizedBox(height: 8),
              const Text('چهار مفهوم مالیاتی را طوری بچین که در هر سطر، ستون و مربع ۲×۲ هرکدام فقط یک‌بار بیایند.',
                style: TextStyle(height: 1.8)),
          ]))),
          const SizedBox(height: 12),
          AspectRatio(aspectRatio: 1, child: GridView.builder(
            physics: const NeverScrollableScrollPhysics(), itemCount: 16,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 4),
            itemBuilder: (context, i) {
              final fixed = puzzles[level][i] != 0, active = selected == i;
              return InkWell(
                key: ValueKey('sudoku-cell-$i'),
                onTap: completed ? null : () => setState(() => selected = fixed ? -1 : i),
                child: Container(
                  margin: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: active ? const Color(0xFF66512D) :
                      fixed ? const Color(0x223D5268) : Theme.of(context).cardColor,
                    border: Border.all(color: const Color(0xFFD2B477), width: 1.2),
                    borderRadius: BorderRadius.circular(6)),
                  child: Center(child: Padding(padding: const EdgeInsets.all(2),
                    child: FittedBox(fit: BoxFit.scaleDown, child: Text(
                      board[i] == 0 ? '' : terms[board[i]-1],
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 15, fontWeight: fixed ? FontWeight.w900 : FontWeight.w600,
                        color: active ? Colors.white : null))))),
                 ),
               );
            })),
          const SizedBox(height: 14),
          Wrap(alignment: WrapAlignment.center, spacing: 7, runSpacing: 8, children: [
            for (var n=1; n<=4; n++) SizedBox(width: 145, child: FilledButton.tonal(
              key: ValueKey('sudoku-term-$n'),
              onPressed: !_canEditSelectedCell ? null : () => choose(n),
              child: Text(terms[n-1], maxLines: 1, overflow: TextOverflow.ellipsis))),
            IconButton(tooltip: 'پاک کردن خانه',
              onPressed: !_canEditSelectedCell
                ? null : () => setState(() => board[selected] = 0),
              icon: const Icon(Icons.backspace_outlined)),
          ]),
          const SizedBox(height: 10),
          Text('خطاهای ثبت‌شده: $mistakes', textAlign: TextAlign.center),
          const SizedBox(height: 12),
          if (completed) ...[
            const Icon(Icons.emoji_events_rounded, size: 52, color: Color(0xFFFFD98A)),
            const Text('آفرین! جدول مفاهیم مالیاتی کامل شد.',
              textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w900)),
            FilledButton(key: const ValueKey('sudoku-next-stage'), onPressed: next, child: Text(level == 2 ? 'پایان بازی' : 'مرحله بعد')),
          ] else FilledButton.icon(onPressed: check,
            icon: const Icon(Icons.fact_check_outlined), label: const Text('بررسی جدول')),
          TextButton(onPressed: () => setState(() { mistakes=0; reset(); }),
            child: const Text('شروع دوباره مرحله')),
          const Text('این بازی برای سرگرمی و تمرین منطق است و امتیاز آن در رتبه رسمی لیگ محاسبه نمی‌شود.',
            textAlign: TextAlign.center, style: TextStyle(height: 1.8, fontSize: 12)),
        ]),
      ),
    ),
  );
}
