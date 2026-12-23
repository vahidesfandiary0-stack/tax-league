import 'package:flutter/material.dart';

class RaqtivaTaxSudokuPage extends StatefulWidget {
  const RaqtivaTaxSudokuPage({super.key});

  @override
  State<RaqtivaTaxSudokuPage> createState() => _RaqtivaTaxSudokuPageState();
}

class _RaqtivaTaxSudokuPageState extends State<RaqtivaTaxSudokuPage> {
  static const _solutions = <List<int>>[
    [1, 2, 3, 4, 3, 4, 1, 2, 2, 1, 4, 3, 4, 3, 2, 1],
    [1, 2, 3, 4, 3, 4, 1, 2, 2, 1, 4, 3, 4, 3, 2, 1],
    [1, 2, 3, 4, 3, 4, 1, 2, 2, 1, 4, 3, 4, 3, 2, 1],
  ];

  static const _puzzles = <List<int>>[
    [1, 0, 0, 4, 0, 4, 1, 0, 2, 0, 4, 0, 0, 3, 0, 1],
    [1, 0, 0, 4, 0, 4, 0, 0, 2, 0, 4, 0, 0, 3, 0, 1],
    [0, 0, 0, 4, 0, 4, 0, 0, 2, 0, 4, 0, 0, 0, 0, 1],
  ];

  static const _levelNames = ['آغازگر', 'حسابرس', 'نخبه'];

  int _level = 0;
  int _selectedCell = -1;
  int _mistakes = 0;
  late List<int> _board;
  bool _completed = false;

  @override
  void initState() {
    super.initState();
    _resetLevel();
  }

  void _resetLevel() {
    _board = List<int>.from(_puzzles[_level]);
    _selectedCell = -1;
    _completed = false;
  }

  void _chooseNumber(int number) {
    if (_selectedCell < 0 || _completed) return;
    if (_puzzles[_level][_selectedCell] != 0) return;
    setState(() => _board[_selectedCell] = number);
  }

  void _clearCell() {
    if (_selectedCell < 0 || _completed) return;
    if (_puzzles[_level][_selectedCell] != 0) return;
    setState(() => _board[_selectedCell] = 0);
  }

  void _checkBoard() {
    if (_board.contains(0)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('هنوز همه خانه‌ها را تکمیل نکرده‌ای!')),
      );
      return;
    }
    final correct = List.generate(16, (i) => _board[i] == _solutions[_level][i])
        .every((value) => value);
    if (!correct) {
      setState(() => _mistakes++);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('هنوز یک مغایرت وجود دارد؛ دوباره بررسی کن.')),
      );
      return;
    }
    setState(() => _completed = true);
  }

  void _nextLevel() {
    if (_level >= _puzzles.length - 1) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _level++;
      _resetLevel();
    });
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(title: const Text('سودوکو مالیاتی')),
          body: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('مرحله ${_level + 1} از ۳ • ${_levelNames[_level]}',
                          style: const TextStyle(fontWeight: FontWeight.w900)),
                      const SizedBox(height: 8),
                      const Text(
                        'اعداد ۱ تا ۴ را طوری بچین که در هر سطر، ستون و مربع ۲×۲ تکراری نباشند.',
                        style: TextStyle(height: 1.8),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              AspectRatio(
                aspectRatio: 1,
                child: GridView.builder(
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: 16,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 4,
                  ),
                  itemBuilder: (context, index) {
                    final fixed = _puzzles[_level][index] != 0;
                    final selected = _selectedCell == index;
                    return InkWell(
                      key: ValueKey('sudoku-cell-$index'),
                      onTap: fixed || _completed
                          ? null
                          : () => setState(() => _selectedCell = index),
                      child: Container(
                        margin: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: selected
                              ? const Color(0xFF66512D)
                              : fixed
                                  ? const Color(0x223D5268)
                                  : Theme.of(context).cardColor,
                          border: Border.all(
                            color: const Color(0xFFD2B477),
                            width: 1.2,
                          ),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Center(
                          child: Text(
                            _board[index] == 0 ? '' : _board[index].toString(),
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: fixed ? FontWeight.w900 : FontWeight.w600,
                              color: selected ? Colors.white : null,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  for (var n = 1; n <= 4; n++)
                    SizedBox(
                      width: 54,
                      height: 50,
                      child: FilledButton(
                        key: ValueKey('sudoku-number-$n'),
                        onPressed: _selectedCell < 0 || _completed
                            ? null
                            : () => _chooseNumber(n),
                        child: Text('$n', style: const TextStyle(fontSize: 20)),
                      ),
                    ),
                  IconButton(
                    tooltip: 'پاک کردن خانه',
                    onPressed: _selectedCell < 0 || _completed ? null : _clearCell,
                    icon: const Icon(Icons.backspace_outlined),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text('خطاهای ثبت‌شده: $_mistakes',
                  textAlign: TextAlign.center),
              const SizedBox(height: 12),
              if (_completed) ...[
                const Icon(Icons.emoji_events_rounded,
                    size: 52, color: Color(0xFFFFD98A)),
                const Text('آفرین! پرونده بدون مغایرت بسته شد.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontWeight: FontWeight.w900)),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: _nextLevel,
                  child: Text(_level == 2 ? 'پایان بازی' : 'مرحله بعد'),
                ),
              ] else
                FilledButton.icon(
                  onPressed: _checkBoard,
                  icon: const Icon(Icons.fact_check_outlined),
                  label: const Text('بررسی جدول'),
                ),
              TextButton(
                onPressed: () => setState(() {
                  _mistakes = 0;
                  _resetLevel();
                }),
                child: const Text('شروع دوباره مرحله'),
              ),
              const Text(
                'این بازی صرفاً برای سرگرمی و تمرین منطق است و امتیاز آن در رتبه رسمی لیگ محاسبه نمی‌شود.',
                textAlign: TextAlign.center,
                style: TextStyle(height: 1.8, fontSize: 12),
              ),
                ],
              ),
            ),
          ),
        ),
      );
}
