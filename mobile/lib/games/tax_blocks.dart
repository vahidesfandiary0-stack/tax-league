import 'dart:math';

import 'package:flutter/material.dart';

/// Tax-themed block puzzle inspired by the familiar block-placement genre.
/// Scores are local to this mini-game and never affect league XP or ranking.
class RaqtivaTaxBlocksPage extends StatefulWidget {
  const RaqtivaTaxBlocksPage({super.key, this.initialBoard, this.initialPieces});

  @visibleForTesting
  final List<List<int>>? initialBoard;
  @visibleForTesting
  final List<int>? initialPieces;

  @override
  State<RaqtivaTaxBlocksPage> createState() => _RaqtivaTaxBlocksPageState();
}

class _RaqtivaTaxBlocksPageState extends State<RaqtivaTaxBlocksPage> {
  static const int size = 8;
  static const Color gold = Color(0xFFFFD98A);
  static const List<List<List<int>>> shapes = [
    [[0, 0]],
    [[0, 0], [0, 1]],
    [[0, 0], [1, 0]],
    [[0, 0], [0, 1], [0, 2]],
    [[0, 0], [1, 0], [2, 0]],
    [[0, 0], [0, 1], [1, 0]],
    [[0, 0], [1, 0], [1, 1]],
    [[0, 0], [0, 1], [1, 1]],
    [[0, 0], [1, 0], [2, 0], [2, 1]],
    [[0, 0], [0, 1], [1, 0], [1, 1]],
    [[0, 0], [0, 1], [0, 2], [1, 1]],
    [[0, 0], [1, 0], [1, 1], [2, 1]],
  ];
  static const labels = ['سند', 'فاکتور', 'اظهارنامه'];
  static const colors = [Color(0xFF287C91), Color(0xFF9A6530), Color(0xFF5C478D)];

  final Random random = Random();
  late List<List<int>> board;
  late List<int> pieces;
  int selected = -1;
  int score = 0;
  int clearedLines = 0;
  bool gameOver = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialBoard != null) {
      assert(widget.initialBoard!.length == size);
      assert(widget.initialBoard!.every((row) => row.length == size));
      assert(widget.initialBoard!.every((row) => row.every((cell) => cell >= -1 && cell < 3)));
      board = List.generate(size, (row) => List<int>.from(widget.initialBoard![row]));
      pieces = List<int>.from(widget.initialPieces ?? <int>[-1, -1, -1]);
      assert(pieces.length == 3);
      assert(pieces.every((piece) => piece >= -1 && piece < shapes.length));
      selected = -1;
      score = 0;
      clearedLines = 0;
      gameOver = false;
    } else {
      _newGame();
    }
  }

  void _newGame() {
    board = List.generate(size, (_) => List.filled(size, -1));
    pieces = List.generate(3, (_) => random.nextInt(shapes.length));
    selected = -1;
    score = 0;
    clearedLines = 0;
    gameOver = false;
  }

  bool _fits(int shapeIndex, int row, int col) {
    for (final cell in shapes[shapeIndex]) {
      final r = row + cell[0], c = col + cell[1];
      if (r < 0 || c < 0 || r >= size || c >= size || board[r][c] != -1) {
        return false;
      }
    }
    return true;
  }

  bool _hasMove() {
    for (final piece in pieces) {
      if (piece < 0) continue;
      for (var r = 0; r < size; r++) {
        for (var c = 0; c < size; c++) {
          if (_fits(piece, r, c)) return true;
        }
      }
    }
    return false;
  }

  void _place(int row, int col) {
    if (gameOver || selected < 0 || pieces[selected] < 0) return;
    final shapeIndex = pieces[selected];
    if (!_fits(shapeIndex, row, col)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('این قطعه در خانه انتخابی جا نمی‌شود.')),
      );
      return;
    }
    setState(() {
      for (final cell in shapes[shapeIndex]) {
        board[row + cell[0]][col + cell[1]] = selected;
      }
      score += shapes[shapeIndex].length;
      pieces[selected] = -1;
      selected = -1;
      _clearCompleted();
      if (pieces.every((piece) => piece < 0)) {
        pieces = List.generate(3, (_) => random.nextInt(shapes.length));
      }
      if (!_hasMove()) gameOver = true;
    });
  }

  void _clearCompleted() {
    final fullRows = <int>[];
    final fullCols = <int>[];
    for (var r = 0; r < size; r++) {
      if (board[r].every((cell) => cell >= 0)) fullRows.add(r);
    }
    for (var c = 0; c < size; c++) {
      if (List.generate(size, (r) => board[r][c]).every((cell) => cell >= 0)) {
        fullCols.add(c);
      }
    }
    for (final r in fullRows) {
      for (var c = 0; c < size; c++) {
        board[r][c] = -1;
      }
    }
    for (final c in fullCols) {
      for (var r = 0; r < size; r++) {
        board[r][c] = -1;
      }
    }
    final count = fullRows.length + fullCols.length;
    if (count > 0) {
      clearedLines += count;
      score += count * size * 2;
    }
  }

  Widget _piece(int index) {
    final pieceIndex = pieces[index];
    final active = selected == index;
    if (pieceIndex < 0) return const SizedBox(height: 76);
    final cells = shapes[pieceIndex];
    final maxRow = cells.map((cell) => cell[0]).reduce((a, b) => a > b ? a : b) + 1;
    final maxCol = cells.map((cell) => cell[1]).reduce(max) + 1;
    return InkWell(
      key: ValueKey('tax-block-piece-$index'),
      borderRadius: BorderRadius.circular(12),
      onTap: gameOver ? null : () => setState(() => selected = active ? -1 : index),
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: active ? const Color(0x334E9C9A) : Colors.transparent,
          border: Border.all(color: active ? gold : Colors.white24, width: active ? 2 : 1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(
            height: 48,
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var r = 0; r < maxRow; r++)
                Row(mainAxisSize: MainAxisSize.min, children: [
                  for (var c = 0; c < maxCol; c++)
                    Container(
                      width: 13,
                      height: 13,
                      margin: const EdgeInsets.all(1),
                      decoration: BoxDecoration(
                        color: cells.any((cell) => cell[0] == r && cell[1] == c)
                            ? colors[index]
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                ]),
            ]),
          ),
          Text(labels[index], style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      appBar: AppBar(title: const Text('بلوک‌چین مالیاتی')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(13),
                child: Column(children: [
                  const Text('قطعات اسناد را بچین؛ سطر یا ستون را کامل کن و امتیاز بگیر!',
                    textAlign: TextAlign.center, style: TextStyle(height: 1.8, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
                    Text('امتیاز: $score', key: const ValueKey('tax-block-score'),
                      style: const TextStyle(color: gold, fontWeight: FontWeight.w900)),
                    Text('ردیف/ستون پاک‌شده: $clearedLines'),
                  ]),
                ]),
              ),
            ),
            const SizedBox(height: 12),
            AspectRatio(
              aspectRatio: 1,
              child: GridView.builder(
                physics: const NeverScrollableScrollPhysics(),
                itemCount: size * size,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: size, crossAxisSpacing: 3, mainAxisSpacing: 3),
                itemBuilder: (context, index) {
                  final row = index ~/ size, col = index % size;
                  final value = board[row][col];
                  return InkWell(
                    key: ValueKey('tax-block-cell-$row-$col'),
                    onTap: selected < 0 || gameOver ? null : () => _place(row, col),
                    child: Container(
                      decoration: BoxDecoration(
                        color: value < 0 ? Theme.of(context).colorScheme.surfaceContainerHighest
                            : colors[value],
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
                      ),
                      child: value < 0 ? null : Center(
                        child: Icon(
                          value == 0 ? Icons.receipt_long : value == 1 ? Icons.description : Icons.account_balance,
                          size: 15, color: Colors.white),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 10),
            const Text('۱. یک قطعه را انتخاب کن  •  ۲. خانه شروع را لمس کن',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 12, height: 1.8)),
            Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              for (var i = 0; i < 3; i++) _piece(i),
            ]),
            if (gameOver) ...[
              const SizedBox(height: 8),
              const Text('دیگر قطعه‌ای در جدول جا نمی‌شود!',
                textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w900)),
              Text('امتیاز نهایی: $score', textAlign: TextAlign.center),
            ],
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => setState(_newGame),
              icon: const Icon(Icons.refresh),
              label: const Text('بازی جدید'),
            ),
            const Text('امتیاز این بازی مستقل از XP و رتبه رسمی لیگ است.',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 11, height: 1.8)),
          ]),
        ),
      ),
    ),
  );
}
