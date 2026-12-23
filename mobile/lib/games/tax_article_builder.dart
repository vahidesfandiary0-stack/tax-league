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
      'order': [1, 0, 2],
    },
    {
      'title': 'تخصیص کارپوشه اختصاصی',
      'article': 'ماده ۵ قانون تسهیل تکالیف مؤدیان',
      'source': 'قانون تسهیل تکالیف مؤدیان، ماده ۵، صفحه ۱',
      'note': 'حکم متناظر دو مهلت یک‌هفته‌ای برای سازمان مقرر می‌کند: از لازم‌الاجرا شدن ماده و پس از ثبت‌نام مؤدی در نظام مالیاتی.',
      'parts': [
        'سازمان مکلف است ظرف یک هفته از تاریخ لازم‌الاجراء شدن این ماده',
        'نسبت به ثبت‌نام و عضویت کلیه مؤدیان در سامانه مؤدیان و تخصیص کارپوشه اختصاصی به آنها اقدام نماید.',
        'همچنین سازمان موظف است حداکثر ظرف یک هفته پس از ثبت‌نام مؤدیان در نظام مالیاتی،',
        'نسبت به ثبت‌نام و عضویت و نیز تخصیص کارپوشه اختصاصی به آنها در سامانه مؤدیان اقدام نماید.'
      ],
      'order': [2, 0, 3, 1],
    },
    {
      'title': 'مهلت پرداخت مالیات و عوارض',
      'article': 'ماده ۴ قانون مالیات بر ارزش افزوده',
      'source': 'قانون مالیات بر ارزش افزوده، ماده ۴، صفحه ۱',
      'note': 'قاعده عمومی متن ماده، پرداخت تا پایان ماه پس از انقضای هر دوره مالیاتی است؛ تبصره‌های ماده احکام تکمیلی دارند.',
      'parts': [
        'مؤدی مکلف است حداکثر تا پایان ماه پس از انقضای هر دوره مالیاتی،',
        'کل مالیات و عوارضی را که طی آن دوره به عرضه کالا و یا ارائه خدمات توسط وی تعلق گرفته است،',
        'با رعایت تبصره (۲) این ماده و پس از کسر اعتبار مالیاتی خود،',
        'به ترتیبی که سازمان مقرر می‌کند، پرداخت نماید.'
      ],
      'order': [1, 3, 0, 2],
    },
  ];

  int level = 0;
  int mistakes = 0;
  List<int> chosen = [];
  bool completed = false;

  List<int> get shuffled => List<int>.generate(stages[level]['parts'].length, (i) => i)
    ..sort((a, b) => ((a * 7 + level * 3) % 11).compareTo((b * 7 + level * 3) % 11));

  List<int> get target => List<int>.from(stages[level]['order'] as List);
  List<String> get parts => List<String>.from(stages[level]['parts'] as List);

  void addPart(int index) {
    if (completed || chosen.contains(index)) return;
    setState(() => chosen.add(index));
  }

  void checkOrder() {
    if (chosen.length != parts.length) return;
    if (List.generate(chosen.length, (i) => chosen[i] == target[i]).every((v) => v)) {
      setState(() => completed = true);
    } else {
      setState(() { mistakes++; chosen.clear(); });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ترتیب دقیق نیست؛ دوباره تلاش کن.')));
    }
  }

  void nextLevel() {
    if (level == stages.length - 1) { Navigator.of(context).pop(); return; }
    setState(() { level++; chosen.clear(); completed = false; });
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      appBar: AppBar(title: const Text('ماده را بساز')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(
          crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('مرحله \${level + 1} از ۳ • \${stages[level]['title']}',
              style: const TextStyle(fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            Text(stages[level]['article'] as String,
              style: const TextStyle(color: Color(0xFFD2B477), fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            const Text('تکه‌های متن را به ترتیب قانونی انتخاب کن تا ماده کامل شود.',
              style: TextStyle(height: 1.8)),
        ]))),
        const SizedBox(height: 12),
        const Text('ترتیب انتخاب‌شده', style: TextStyle(fontWeight: FontWeight.w900)),
        const SizedBox(height: 8),
        if (chosen.isEmpty)
          const Card(child: Padding(padding: EdgeInsets.all(16),
            child: Text('هنوز بخشی انتخاب نشده است.', textAlign: TextAlign.center)))
        else
          for (var i = 0; i < chosen.length; i++)
            Card(child: ListTile(
              leading: CircleAvatar(child: Text('\${i + 1}')),
              title: Text(parts[chosen[i]], style: const TextStyle(height: 1.7)),
              trailing: completed ? const Icon(Icons.check_circle, color: Colors.green) :
                IconButton(icon: const Icon(Icons.undo), tooltip: 'حذف آخرین انتخاب',
                  onPressed: () => setState(() => chosen.removeAt(i))),
            )),
        const SizedBox(height: 12),
        const Text('تکه‌های متن', style: TextStyle(fontWeight: FontWeight.w900)),
        const SizedBox(height: 8),
        for (final index in shuffled)
          if (!chosen.contains(index))
            Card(child: ListTile(
              leading: const Icon(Icons.drag_indicator_rounded),
              title: Text(parts[index], style: const TextStyle(height: 1.8)),
              trailing: const Icon(Icons.add_circle_outline),
              onTap: completed ? null : () => addPart(index),
            )),
        const SizedBox(height: 12),
        Text('تلاش ناموفق: $mistakes', textAlign: TextAlign.center),
        if (completed) ...[
          const Icon(Icons.workspace_premium_rounded, size: 52, color: Color(0xFFFFD98A)),
          const Text('آفرین! متن ماده را درست ساختی.',
            textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w900)),
          Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(
            crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('نکته آموزشی', style: TextStyle(fontWeight: FontWeight.w900)),
              Text(stages[level]['note'] as String, style: const TextStyle(height: 1.8)),
              const SizedBox(height: 8),
              Text('مستند: \${stages[level]['source']}',
                style: const TextStyle(fontSize: 12, color: Color(0xFFD2B477))),
          ]))),
          FilledButton(onPressed: nextLevel,
            child: Text(level == stages.length - 1 ? 'پایان بازی' : 'مرحله بعد')),
        ] else ...[
          FilledButton.icon(
            onPressed: chosen.length == parts.length ? checkOrder : null,
            icon: const Icon(Icons.fact_check_outlined),
            label: const Text('بررسی ترتیب'),
          ),
          TextButton(onPressed: () => setState(() => chosen.clear()),
            child: const Text('شروع دوباره این ماده')),
        ],
        const Text('این بازی آموزشی است؛ متن و ارجاع قانونی را برای استفاده حرفه‌ای با متن رسمی و اصلاحات بعدی تطبیق دهید. امتیاز بازی در رتبه رسمی لیگ محاسبه نمی‌شود.',
          textAlign: TextAlign.center, style: TextStyle(height: 1.8, fontSize: 12)),
      ]),
    ),
  );
}
