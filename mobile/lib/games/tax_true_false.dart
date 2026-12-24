import 'package:flutter/material.dart';

class RaqtivaTaxTrueFalsePage extends StatefulWidget {
  const RaqtivaTaxTrueFalsePage({super.key});

  @override
  State<RaqtivaTaxTrueFalsePage> createState() => _RaqtivaTaxTrueFalsePageState();
}

class _RaqtivaTaxTrueFalsePageState extends State<RaqtivaTaxTrueFalsePage> {
  static const _items = <({String statement, bool answer, String explanation, String source})>[
    (statement: 'صرف ثبت یک هزینه در دفاتر، برای پذیرش مالیاتی آن کافی است.', answer: false, explanation: 'ثبت حسابداری به‌تنهایی کافی نیست؛ ارتباط با تحصیل درآمد، دوره، متعارف بودن و اسناد هزینه باید بررسی شود.', source: 'مواد ۱۴۷ و ۱۴۸ قانون مالیات‌های مستقیم'),
    (statement: 'رابطه وابستگی دو شرکت، به‌تنهایی دلیل صوری بودن معامله است.', answer: false, explanation: 'رابطه اشخاص وابسته یک قرینه برای بررسی دقیق‌تر است؛ انجام واقعی معامله و اسناد آن باید ارزیابی شود.', source: 'مواد ۱۴۷ و ۱۴۸ قانون مالیات‌های مستقیم'),
    (statement: 'خرید مواد اولیه در یک دوره، الزاماً برابر مصرف مواد همان دوره است.', answer: false, explanation: 'برای محاسبه مصرف باید موجودی اول و پایان دوره، برگشت خرید و حواله‌های مصرف بررسی شود.', source: 'اصول رسیدگی به بهای تمام‌شده و اسناد انبار'),
    (statement: 'مغایرت میان فروش دفاتر و سامانه صورتحساب، به‌تنهایی اثبات قطعی کتمان درآمد است.', answer: false, explanation: 'مغایرت باید با تاریخ شناسایی، برگشت، اصلاح یا ابطال صورتحساب، ارسال امانی و اسناد خروج کالا تطبیق داده شود.', source: 'قانون پایانه‌های فروشگاهی و سامانه مؤدیان'),
    (statement: 'برای پذیرش یک هزینه، مستندات و ارتباط آن با فعالیت و درآمد مؤدی اهمیت دارد.', answer: true, explanation: 'رسیدگی باید ماهیت، ارتباط، دوره و مدارک هزینه را بررسی کند؛ عنوان حساب به‌تنهایی تعیین‌کننده نیست.', source: 'ماده ۱۴۷ قانون مالیات‌های مستقیم'),
    (statement: 'هر اختلاف موجودی انبار، بدون شمارش و بررسی گردش کالا، قطعاً فروش کتمان‌شده است.', answer: false, explanation: 'کسری، ضایعات، مصرف، انتقال، ثبت با تأخیر و خطای شمارش نیز باید بررسی شود.', source: 'اسناد انبار، تولید و فروش'),
    (statement: 'در رسیدگی به اعتبار مالیات بر ارزش افزوده، صرف وجود یک عدد در دفاتر کافی است.', answer: false, explanation: 'صورتحساب، ماهیت معامله، تعلق اعتبار، اسناد پرداخت و شرایط قانونی دوره باید کنترل شود.', source: 'قانون مالیات بر ارزش افزوده'),
    (statement: 'گزارش رسیدگی باید مستند و متکی به دلایل قابل توضیح باشد.', answer: true, explanation: 'نتیجه رسیدگی باید به اسناد و دلایل روشن متصل باشد و امکان فهم مبانی تعدیل را فراهم کند.', source: 'ماده ۲۳۷ قانون مالیات‌های مستقیم'),
    (statement: 'ثبت پرداخت بانکی به‌تنهایی انجام واقعی تمام خدمات مندرج در قرارداد را ثابت می‌کند.', answer: false, explanation: 'قرارداد، گزارش کار، خروجی خدمت، ارتباط با فعالیت و پرداخت باید در کنار هم بررسی شوند.', source: 'مواد ۱۴۷ و ۱۴۸ قانون مالیات‌های مستقیم'),
    (statement: 'در بررسی اشخاص وابسته، تطبیق اسناد دو طرف معامله می‌تواند به کشف مغایرت کمک کند.', answer: true, explanation: 'دفاتر، صورتحساب‌ها، رسید انبار، اسناد حمل و جریان وجوه دو طرف باید با هم تطبیق داده شوند.', source: 'اسناد و مدارک معاملات اشخاص وابسته'),
  ];

  int _index = 0;
  int _score = 0;
  int _streak = 0;
  bool? _selected;
  bool _finished = false;

  void _answer(bool value) {
    if (_selected != null || _finished) return;
    final correct = value == _items[_index].answer;
    setState(() {
      _selected = value;
      if (correct) {
        _score += 10 + (_streak * 2);
        _streak++;
      } else {
        _streak = 0;
      }
    });
  }

  void _next() {
    if (_index == _items.length - 1) {
      setState(() => _finished = true);
      return;
    }
    setState(() {
      _index++;
      _selected = null;
    });
  }

  void _restart() => setState(() {
        _index = 0;
        _score = 0;
        _streak = 0;
        _selected = null;
        _finished = false;
      });

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(title: const Text('درست یا نادرست')),
          body: _finished ? _summary() : _play(),
        ),
      );

  Widget _play() {
    final item = _items[_index];
    final answered = _selected != null;
    final correct = answered && _selected == item.answer;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Expanded(child: Text('گزاره ${_index + 1} از ${_items.length}', style: const TextStyle(fontWeight: FontWeight.w900))),
            Text('امتیاز: $_score', style: const TextStyle(color: Color(0xFFFFD98A), fontWeight: FontWeight.w900)),
          ],
        ),
        const SizedBox(height: 8),
        LinearProgressIndicator(value: (_index + 1) / _items.length),
        const SizedBox(height: 18),
        Card(
          color: const Color(0xFF17263A),
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Text(item.statement, style: const TextStyle(fontSize: 17, height: 2, fontWeight: FontWeight.w800)),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(child: FilledButton(
              key: const ValueKey('true-false-true'),
              onPressed: answered ? null : () => _answer(true),
              child: const Text('درست'),
            )),
            const SizedBox(width: 10),
            Expanded(child: OutlinedButton(
              key: const ValueKey('true-false-false'),
              onPressed: answered ? null : () => _answer(false),
              child: const Text('نادرست'),
            )),
          ],
        ),
        if (answered) ...[
          Card(
            color: correct ? const Color(0xFF214A3B) : const Color(0xFF63352D),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(correct ? 'آفرین؛ پاسخ درست بود.' : 'این پاسخ درست نبود.', style: const TextStyle(fontWeight: FontWeight.w900)),
                const SizedBox(height: 8),
                Text(item.explanation, style: const TextStyle(height: 1.8)),
                const SizedBox(height: 6),
                Text('مستند: ${item.source}', style: const TextStyle(fontSize: 11, color: Color(0xFFFFD98A))),
              ]),
            ),
          ),
          FilledButton(onPressed: _next, child: Text(_index == _items.length - 1 ? 'مشاهده نتیجه' : 'گزاره بعدی')),
        ],
      ],
    );
  }

  Widget _summary() => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.fact_check_rounded, size: 52, color: Color(0xFFFFD98A)),
            const SizedBox(height: 12),
            const Text('چالش تمام شد!', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w900)),
            Text('امتیاز نهایی: $_score'),
            Text('تعداد گزاره‌ها: ${_items.length}'),
            const SizedBox(height: 12),
            FilledButton(onPressed: _restart, child: const Text('بازی دوباره')),
            TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('بازگشت به بازی‌ها')),
            const Text('امتیاز این بازی مستقل از XP و رتبه رسمی لیگ است.', textAlign: TextAlign.center),
          ]),
        ),
      );
}
