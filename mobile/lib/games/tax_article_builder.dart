import 'package:flutter/material.dart';

class RaqtivaArticleBuilderPage extends StatefulWidget {
  const RaqtivaArticleBuilderPage({super.key});
  @override
  State<RaqtivaArticleBuilderPage> createState() => _RaqtivaArticleBuilderPageState();
}

class _RaqtivaArticleBuilderPageState extends State<RaqtivaArticleBuilderPage> {
  static const stages = <Map<String, dynamic>>[
    {
      'title': 'معافیت از صدور صورتحساب',
      'article': 'ماده ۱۴ مکرر قانون پایانه‌های فروشگاهی و سامانه مؤدیان',
      'source': 'قانون تسهیل تکالیف مؤدیان، ماده ۸ (الحاق ماده ۱۴ مکرر)، صفحه ۲',
      'note': 'معافیت در این حکم اختیاری و منوط به تصمیم سازمان است؛ معیار فروش سالانه نیز کمتر از ۲۵ برابر معافیت ماده ۸۴ است.',
      'parts': [
        'به منظور تسهیل تکالیف مؤدیان مشمول این قانون،',
        'سازمان می‌تواند مؤدیانی که میزان فروش سالانه آنها کمتر از بیست و پنج برابر معافیت موضوع ماده (۸۴) قانون مالیات‌های مستقیم باشد را',
        'از صدور صورتحساب الکترونیکی معاف نماید.'
      ],
      'shuffle': [2, 0, 1],
    },
    {
      'title': 'تخصیص کارپوشه اختصاصی',
      'article': 'ماده ۵ قانون تسهیل (اصلاح ماده ۲ قانون پایانه‌ها)',
      'source': 'قانون تسهیل تکالیف مؤدیان، ماده ۵؛ متن اصلاحی ماده ۲ قانون پایانه‌ها',
      'note': 'ماده ۵ قانون تسهیل، متن ماده ۲ قانون پایانه‌ها را اصلاح کرده است. در صورت انجام ندادن تکلیف سازمان، مؤدی ثبت‌نام‌شده در نظام مالیاتی مشمول جرائم عدم عضویت یا عدم ثبت‌نام نمی‌شود.',
      'parts': [
        'سازمان مکلف است ظرف یک هفته از تاریخ لازم‌الاجراء شدن این ماده،',
        'نسبت به ثبت‌نام و عضویت کلیه مؤدیان در سامانه مؤدیان و تخصیص کارپوشه اختصاصی به آنها اقدام نماید.',
        'همچنین سازمان موظف است حداکثر ظرف یک هفته پس از ثبت‌نام مؤدیان در نظام مالیاتی،',
        'نسبت به ثبت‌نام و عضویت و نیز تخصیص کارپوشه اختصاصی به آنها در سامانه مؤدیان اقدام نماید.'
      ],
      'shuffle': [2, 0, 3, 1],
    },
    {
      'title': 'تکلیف مؤدیان غیرعضو سامانه',
      'article': 'ماده ۳۵ قانون مالیات بر ارزش افزوده',
      'source': 'قانون مالیات بر ارزش افزوده مصوب ۱۴۰۰، ماده ۳۵',
      'note': 'حکم ماده ناظر به مؤدیانی است که از عضویت در سامانه مؤدیان امتناع ورزیده‌اند؛ این تکلیف را نباید به همه مؤدیان تعمیم داد.',
      'parts': [
        'مؤدیانی که از عضویت در سامانه مؤدیان امتناع ورزیده‌اند،',
        'علاوه بر پرداخت جریمه‌های موضوع بند «الف» ماده (۳۶) این قانون و بند «ب» ماده (۲۲) قانون پایانه‌های فروشگاهی و سامانه مؤدیان،',
        'مکلفند اظهارنامه هر دوره مالیاتی خود را حداکثر تا یک ماه پس از پایان هر دوره مالیاتی به سازمان تسلیم و مالیات و عوارض فروش خود را به حساب سازمان واریز نمایند.'
      ],
      'shuffle': [1, 2, 0],
    },
  ];

  int level = 0;
  int mistakes = 0;
  int? selectedPiece;
  Map<int, int> placed = {};
  bool completed = false;

  List<String> get parts => List<String>.from(stages[level]['parts'] as List);
  List<int> get shuffle => List<int>.from(stages[level]['shuffle'] as List);
  bool get allPlaced => placed.length == parts.length;

  void placePiece(int slot, int piece) {
    if (completed || placed.containsKey(slot) || placed.values.contains(piece)) return;
    if (slot != piece) {
      setState(() { mistakes++; selectedPiece = null; });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('این قطعه به این جایگاه نمی‌خورد؛ جای درستش را پیدا کن.')),
      );
      return;
    }
    setState(() {
      placed[slot] = piece;
      selectedPiece = null;
      if (allPlaced) completed = true;
    });
  }

  void selectPiece(int piece) {
    if (completed || placed.values.contains(piece)) return;
    setState(() => selectedPiece = selectedPiece == piece ? null : piece);
  }

  void nextLevel() {
    if (level == stages.length - 1) { Navigator.of(context).pop(); return; }
    setState(() { level++; mistakes = 0; selectedPiece = null; placed.clear(); completed = false; });
  }

  Widget _piece(int index) {
    final used = placed.values.contains(index);
    final selected = selectedPiece == index;
    return Opacity(
      opacity: used ? 0.28 : 1,
      child: Draggable<int>(
        data: index,
        maxSimultaneousDrags: used || completed ? 0 : 1,
        feedback: Material(
          color: Colors.transparent,
          child: SizedBox(width: 290, child: _pieceFace(index, elevated: true)),
        ),
        childWhenDragging: Opacity(opacity: 0.25, child: _pieceFace(index)),
        child: InkWell(
          key: ValueKey('article-piece-$index'),
          onTap: used || completed ? null : () => selectPiece(index),
          borderRadius: BorderRadius.circular(14),
          child: _pieceFace(index, selected: selected),
        ),
      ),
    );
  }

  Widget _pieceFace(int index, {bool selected = false, bool elevated = false}) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: selected ? const Color(0xFF344A63) : const Color(0xFF18283B),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: selected ? const Color(0xFFFFD98A) : const Color(0xFFB99A58),
          width: selected ? 2.2 : 1.2,
        ),
        boxShadow: elevated ? const [BoxShadow(color: Colors.black38, blurRadius: 12)] : null,
      ),
      child: Row(children: [
        const Icon(Icons.extension_rounded, color: Color(0xFFFFD98A), size: 23),
        const SizedBox(width: 9),
        Expanded(child: Text(parts[index],
          style: const TextStyle(color: Colors.white, height: 1.7, fontWeight: FontWeight.w600))),
      ]),
    );
  }

  Widget _slot(int index) {
    final piece = placed[index];
    return DragTarget<int>(
      onWillAcceptWithDetails: (details) => piece == null && !completed,
      onAcceptWithDetails: (details) => placePiece(index, details.data),
      builder: (context, candidates, rejected) {
        final hovering = candidates.isNotEmpty;
        return InkWell(
          key: ValueKey('article-slot-$index'),
          onTap: piece == null && selectedPiece != null
              ? () => placePiece(index, selectedPiece!)
              : null,
          borderRadius: BorderRadius.circular(14),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            constraints: const BoxConstraints(minHeight: 76),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: piece != null ? const Color(0xFF213D35)
                  : hovering ? const Color(0xFF344A63) : const Color(0x1818293B),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: piece != null ? const Color(0xFF65C99A)
                    : hovering ? const Color(0xFFFFD98A) : const Color(0xFF8A7549),
                width: piece != null || hovering ? 2 : 1.2,
                style: piece == null ? BorderStyle.solid : BorderStyle.solid,
              ),
            ),
            child: Row(children: [
              Container(
                width: 30, height: 30,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: Color(0x33D2B477), shape: BoxShape.circle),
                child: Text('${index + 1}',
                  style: const TextStyle(color: Color(0xFFFFD98A), fontWeight: FontWeight.bold)),
              ),
              const SizedBox(width: 9),
              Expanded(child: piece == null
                ? Text('قطعه شماره ${index + 1} را اینجا قرار بده',
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.62), height: 1.6))
                : Text(parts[piece],
                    style: const TextStyle(color: Colors.white, height: 1.7, fontWeight: FontWeight.w600))),
              Icon(piece != null ? Icons.lock_rounded : Icons.add_box_outlined,
                color: piece != null ? const Color(0xFF65C99A) : const Color(0xFFD2B477)),
            ]),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final stage = stages[level];
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('ماده را بساز')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Icon(Icons.extension_rounded, color: Color(0xFFD2B477)),
                  const SizedBox(width: 8),
                  Expanded(child: Text('مرحله ${level + 1} از ۳ • ${stage['title']}',
                    style: const TextStyle(fontWeight: FontWeight.w900))),
                ]),
                const SizedBox(height: 8),
                Text(stage['article'] as String,
                  style: const TextStyle(color: Color(0xFFD2B477), fontWeight: FontWeight.w800, height: 1.7)),
                const SizedBox(height: 8),
                const Text('قطعات پازل را بکش و در جای درست رها کن؛ یا قطعه را لمس کن و جایگاهش را انتخاب کن.',
                  style: TextStyle(height: 1.8)),
              ]),
            )),
            const SizedBox(height: 16),
            Row(children: [
              const Icon(Icons.grid_view_rounded, color: Color(0xFFD2B477)),
              const SizedBox(width: 8),
              const Expanded(child: Text('صفحه تکمیل ماده',
                style: TextStyle(fontWeight: FontWeight.w900))),
              Text('${placed.length} از ${parts.length}',
                style: const TextStyle(color: Color(0xFFD2B477), fontWeight: FontWeight.bold)),
            ]),
            const SizedBox(height: 9),
            for (var i = 0; i < parts.length; i++) ...[
              _slot(i),
              if (i != parts.length - 1) const SizedBox(height: 7),
            ],
            const SizedBox(height: 18),
            Row(children: const [
              Icon(Icons.extension_rounded, color: Color(0xFFD2B477)),
              SizedBox(width: 8),
              Text('قطعات به‌هم‌ریخته پازل',
                style: TextStyle(fontWeight: FontWeight.w900)),
            ]),
            const SizedBox(height: 9),
            for (final index in shuffle)
              if (!placed.values.contains(index)) ...[
                _piece(index),
                const SizedBox(height: 8),
              ],
            Text('تلاش ناموفق: $mistakes', textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFFD2B477))),
            if (completed) ...[
              const SizedBox(height: 14),
              const Icon(Icons.emoji_events_rounded, size: 54, color: Color(0xFFFFD98A)),
              const Text('پازل کامل شد! ماده را درست ساختی.',
                textAlign: TextAlign.center,
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
              Card(child: Padding(
                padding: const EdgeInsets.all(13),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('نکته آموزشی', style: TextStyle(fontWeight: FontWeight.w900)),
                  const SizedBox(height: 6),
                  Text(stage['note'] as String, style: const TextStyle(height: 1.8)),
                  const SizedBox(height: 8),
                  Text('مستند: ${stage['source']}',
                    style: const TextStyle(fontSize: 12, color: Color(0xFFD2B477), height: 1.7)),
                ]),
              )),
              FilledButton.icon(
                key: const ValueKey('article-next-stage'),
                onPressed: nextLevel,
                icon: const Icon(Icons.arrow_forward_rounded),
                label: Text(level == stages.length - 1 ? 'پایان بازی' : 'مرحله بعد')),
            ] else ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => setState(() {
                  selectedPiece = null;
                  placed.clear();
                  mistakes = 0;
                }),
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('شروع دوباره پازل'),
              ),
            ],
            const SizedBox(height: 12),
            const Text('این بازی آموزشی است؛ متن و ارجاع قانونی را برای استفاده حرفه‌ای با متن رسمی و اصلاحات بعدی تطبیق دهید. امتیاز بازی در رتبه رسمی لیگ محاسبه نمی‌شود.',
              textAlign: TextAlign.center, style: TextStyle(height: 1.8, fontSize: 12)),
          ],
        ),
      ),
    );
  }
}
