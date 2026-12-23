import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter/material.dart';

/// A repeatable, local-first city/economy strategy game.
/// Its score and resources are deliberately isolated from league XP and rank.
class RaqtivaTaxEconomyCityPage extends StatefulWidget {
  const RaqtivaTaxEconomyCityPage({super.key, this.preferences});

  final SharedPreferences? preferences;

  @override
  State<RaqtivaTaxEconomyCityPage> createState() =>
      _RaqtivaTaxEconomyCityPageState();
}

class _RaqtivaTaxEconomyCityPageState
    extends State<RaqtivaTaxEconomyCityPage> {
  static const gold = Color(0xFFFFD98A);
  static const navy = Color(0xFF17263A);

  static const _cases = <_CityCase>[
    _CityCase(
      title: 'فاکتورهای زنجیره‌ای',
      story: 'در بررسی معاملات یک بازار، بخشی از صورتحساب‌ها با اطلاعات طرف معامله هم‌خوانی ندارد. چه تصمیمی می‌گیری؟',
      choices: [
        _Choice('بررسی مستندات و دعوت به ارائه توضیح', 8, 5, 7, 4,
            'رسیدگی مستند، اعتماد را حفظ کرد و تمکین را بالا برد.'),
        _Choice('مسدودکردن فعالیت همه کسب‌وکارها', -5, -12, -8, 9,
            'تصمیم شتاب‌زده به اعتماد و رونق بازار آسیب زد.'),
        _Choice('نادیده‌گرفتن مغایرت‌ها', 0, 3, -12, -3,
            'درآمد کوتاه‌مدت حفظ شد، اما ریسک تخلف افزایش یافت.'),
      ],
    ),
    _CityCase(
      title: 'کارگاه تولیدی در آستانه تعطیلی',
      story: 'یک کارگاه تولیدی برای حفظ اشتغال، درخواست بررسی وضعیت مالیاتی و برنامه پرداخت دارد.',
      choices: [
        _Choice('بررسی شرایط و اجرای مقررات تقسیط در صورت احراز', -3, 9, 5, 3,
            'حمایت منطبق با مقررات به حفظ اشتغال کمک کرد.'),
        _Choice('چشم‌پوشی از همه بدهی‌ها بدون بررسی', -12, 4, -8, -4,
            'بخشش بدون مبنای قانونی، عدالت مالیاتی را تضعیف کرد.'),
        _Choice('رسیدگی فوری بدون شنیدن توضیحات', 5, -9, 0, 6,
            'درآمد کوتاه‌مدت افزایش یافت، اما اعتماد کاهش پیدا کرد.'),
      ],
    ),
    _CityCase(
      title: 'بودجه مدرسه محله',
      story: 'شورای شهر برای بازسازی مدرسه درخواست بودجه دارد؛ خزانه محدود است.',
      choices: [
        _Choice('تخصیص مرحله‌ای و شفاف بودجه', -8, 8, 3, 2,
            'سرمایه‌گذاری هدفمند، کیفیت زندگی را بالا برد.'),
        _Choice('توقف کامل خدمات عمومی', 7, -13, -2, 0,
            'خزانه بیشتر شد، اما رضایت شهروندان افت کرد.'),
        _Choice('تأمین هزینه با بدهی سنگین', 3, 2, -1, 5,
            'خدمت‌رسانی حفظ شد، ولی فشار مالی آینده بیشتر شد.'),
      ],
    ),
    _CityCase(
      title: 'بازار شفاف',
      story: 'بازاریان پیشنهاد داده‌اند با آموزش و راهنمایی، خطاهای ثبت صورتحساب را کاهش دهند.',
      choices: [
        _Choice('برگزاری کارگاه آموزشی و راهنمایی', -5, 7, 10, 3,
            'آموزش، خطاها را کم و تمکین داوطلبانه را تقویت کرد.'),
        _Choice('جریمه یکسان برای همه', 8, -8, -4, 4,
            'درآمد بالا رفت، اما خطاهای غیرعمد هم نادیده گرفته شدند.'),
        _Choice('واگذاری موضوع به آینده', 0, -2, -8, -1,
            'فرصت پیشگیری از خطاها از دست رفت.'),
      ],
    ),
    _CityCase(
      title: 'پروژه حمل‌ونقل عمومی',
      story: 'ترافیک شهر رو به افزایش است. سرمایه‌گذاری در حمل‌ونقل عمومی هزینه دارد اما بهره‌وری را بالا می‌برد.',
      choices: [
        _Choice('اجرای پروژه در چند مرحله', -9, 8, 2, 5,
            'هزینه کنترل شد و دسترسی شهروندان بهبود یافت.'),
        _Choice('صرف‌نظر از پروژه', 4, -4, 0, -2,
            'منابع حفظ شد، اما مشکل بهره‌وری باقی ماند.'),
        _Choice('اجرای فوری بدون ارزیابی هزینه', -15, 2, -1, 1,
            'پروژه آغاز شد، ولی فشار بر خزانه بالا رفت.'),
      ],
    ),
  ];


  static const _events = <_CityCase>[
    _CityCase(
      title: 'موج تازه سرمایه‌گذاری',
      story: 'چند سرمایه‌گذار برای ورود به شهر اعلام آمادگی کرده‌اند؛ شهر باید بین سرعت جذب سرمایه و آماده‌سازی زیرساخت تعادل برقرار کند.',
      choices: [
        _Choice('آماده‌سازی زیرساخت و شفاف‌سازی فرایندها', 12, 5, 6, 8,
            'سرمایه‌گذاری با زیرساخت و فرایند شفاف، پایدارتر شد.'),
        _Choice('اعطای امتیاز بدون ارزیابی', 18, -8, -5, 4,
            'جذب سریع سرمایه با کاهش اعتماد و تمکین همراه شد.'),
        _Choice('رد همه پیشنهادها', 0, 1, 0, -7,
            'ریسک کوتاه‌مدت کم شد، اما فرصت رشد از دست رفت.'),
      ],
    ),
    _CityCase(
      title: 'خشکسالی و فشار بر بودجه',
      story: 'کاهش منابع آب هزینه خدمات شهری را بالا برده است. شهروندان انتظار برنامه‌ای منصفانه و شفاف دارند.',
      choices: [
        _Choice('اولویت‌بندی خدمات ضروری و اطلاع‌رسانی', -8, 8, 2, 4,
            'مدیریت شفاف منابع، اعتماد شهروندان را تقویت کرد.'),
        _Choice('کاهش یکسان همه خدمات', 5, -9, -1, -6,
            'صرفه‌جویی انجام شد، اما فشار بر خدمات ضروری بالا رفت.'),
        _Choice('هزینه‌کرد بدون برنامه', -15, -3, 0, 2,
            'اقدام فوری بود، اما منابع بهینه مصرف نشد.'),
      ],
    ),
    _CityCase(
      title: 'هفته شفافیت اقتصادی',
      story: 'شهر می‌تواند با انتشار گزارش بودجه و آموزش مؤدیان، مشارکت عمومی را افزایش دهد.',
      choices: [
        _Choice('انتشار گزارش قابل فهم و آموزش عمومی', -6, 10, 8, 3,
            'شفافیت و آموزش، مشارکت و تمکین را افزایش داد.'),
        _Choice('گزارش محدود و غیرقابل فهم', 2, -5, -2, 0,
            'هزینه کمتر شد، اما اعتماد عمومی رشد نکرد.'),
        _Choice('تمرکز صرف بر وصول کوتاه‌مدت', 9, -7, -4, 2,
            'درآمد کوتاه‌مدت بالا رفت، اما شفافیت عقب ماند.'),
      ],
    ),
  ];

  int treasury = 100;
  int trust = 60;
  int compliance = 55;
  int prosperity = 50;
  int turn = 1;
  int resolvedCases = 0;
  int eventsResolved = 0;
  int buildings = 0;
  int selectedCase = 0;
  bool caseOpen = false;
  String? feedback;
  final Set<String> builtDistricts = <String>{};
  SharedPreferences? _preferences;
  bool _restoring = true;

  @override
  void initState() {
    super.initState();
    _restoreProgress();
  }

  Future<void> _restoreProgress() async {
    try {
      _preferences = widget.preferences ?? await SharedPreferences.getInstance();
      final raw = _preferences!.getString('raqtiva_city_progress_v1');
      if (raw != null) {
        final data = jsonDecode(raw) as Map<String, dynamic>;
        treasury = (data['treasury'] as num?)?.toInt() ?? treasury;
        trust = (data['trust'] as num?)?.toInt() ?? trust;
        compliance = (data['compliance'] as num?)?.toInt() ?? compliance;
        prosperity = (data['prosperity'] as num?)?.toInt() ?? prosperity;
        turn = max(1, (data['turn'] as num?)?.toInt() ?? turn);
        resolvedCases = (data['resolvedCases'] as num?)?.toInt() ?? 0;
        eventsResolved = (data['eventsResolved'] as num?)?.toInt() ?? 0;
        builtDistricts
          ..clear()
          ..addAll((data['builtDistricts'] as List? ?? const []).whereType<String>());
        buildings = builtDistricts.length;
        _clampStats();
      }
    } catch (_) {
      // A damaged or unavailable local save must never block the game.
    } finally {
      if (mounted) setState(() => _restoring = false);
    }
  }

  Future<void> _persistProgress() async {
    try {
      final prefs = _preferences ??= widget.preferences ??
          await SharedPreferences.getInstance();
      await prefs.setString('raqtiva_city_progress_v1', jsonEncode({
        'treasury': treasury,
        'trust': trust,
        'compliance': compliance,
        'prosperity': prosperity,
        'turn': turn,
        'resolvedCases': resolvedCases,
        'eventsResolved': eventsResolved,
        'builtDistricts': builtDistricts.toList(),
      }));
    } catch (_) {
      // Local storage is best-effort; play remains available offline.
    }
  }

  bool get eventPending => resolvedCases >= 3 && eventsResolved < resolvedCases ~/ 3;
  int get selectedEvent => eventsResolved % _events.length;


  List<MapEntry<String, int>> get rivalCities => [
    MapEntry('شهر دانایی', 70 + min(turn ~/ 3, 8)),
    MapEntry('شهر آفتاب', 62 + min(turn ~/ 2, 10)),
    MapEntry('شهر نوآور', 57 + min(turn ~/ 2, 12)),
  ];

  int get cityRank =>
      1 + rivalCities.where((rival) => rival.value > cityScore).length;

  Widget _cityCompetition() {
    final standings = [
      ...rivalCities,
      MapEntry('شهر من', cityScore),
    ]..sort((a, b) => b.value.compareTo(a.value));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('رقابت شهرها',
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
          const SizedBox(height: 4),
          const Text('حریفان شبیه‌سازی‌شده؛ این رتبه‌بندی آنلاین و سراسری نیست.',
              style: TextStyle(fontSize: 10, color: Colors.white70)),
          const SizedBox(height: 8),
          for (var i = 0; i < standings.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(children: [
                SizedBox(width: 28, child: Text('${i + 1}.',
                    style: const TextStyle(color: gold, fontWeight: FontWeight.w900))),
                Expanded(child: Text(standings[i].key,
                    style: TextStyle(
                      fontWeight: standings[i].key == 'شهر من'
                          ? FontWeight.w900 : FontWeight.normal,
                    ))),
                Text('${standings[i].value}',
                    style: const TextStyle(fontWeight: FontWeight.w900)),
              ]),
            ),
          const Divider(),
          Text('جایگاه فعلی شهر تو: رتبه $cityRank از ۴',
              key: const ValueKey('city-rank'),
              style: const TextStyle(color: gold, fontWeight: FontWeight.w900)),
        ]),
      ),
    );
  }

  int get cityScore => (trust + compliance + prosperity + min(treasury, 100)) ~/ 4;

  void _clampStats() {
    trust = trust.clamp(0, 100).toInt();
    compliance = compliance.clamp(0, 100).toInt();
    prosperity = prosperity.clamp(0, 100).toInt();
    treasury = max(0, treasury).toInt();
  }

  void _openCase() {
    setState(() {
      selectedCase = (turn - 1) % _cases.length;
      caseOpen = true;
      feedback = null;
    });
  }

  void _resolve(_Choice choice) {
    setState(() {
      treasury = max(0, treasury + choice.cash + 5).toInt();
      trust += choice.trust;
      compliance += choice.compliance;
      prosperity += choice.prosperity;
      _clampStats();
      resolvedCases++;
      turn++;
      caseOpen = false;
      feedback = choice.feedback;
    });
    _persistProgress();
  }

  void _resolveEvent(_Choice choice) {
    setState(() {
      treasury = max(0, treasury + choice.cash).toInt();
      trust += choice.trust;
      compliance += choice.compliance;
      prosperity += choice.prosperity;
      eventsResolved++;
      _clampStats();
      feedback = choice.feedback;
    });
    _persistProgress();
  }

  void _build(String name, int cost, int trustGain, int prosperityGain) {
    if (builtDistricts.contains(name)) return;
    if (treasury < cost) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('موجودی خزانه برای این پروژه کافی نیست.')),
      );
      return;
    }
    setState(() {
      treasury -= cost;
      trust += trustGain;
      prosperity += prosperityGain;
      buildings++;
      builtDistricts.add(name);
      _clampStats();
      feedback = 'پروژه «$name» با موفقیت به شهر اضافه شد.';
    });
    _persistProgress();
  }

  void _restart() {
    setState(() {
      treasury = 100;
      trust = 60;
      compliance = 55;
      prosperity = 50;
      turn = 1;
      resolvedCases = 0;
      eventsResolved = 0;
      buildings = 0;
      caseOpen = false;
      feedback = null;
      builtDistricts.clear();
    });
    _persistProgress();
  }

  Widget _metric(String label, int value, IconData icon, {bool currency = false}) {
    final shown = currency ? '$value' : '$value از ۱۰۰';
    return Expanded(
      child: Card(
        color: navy,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          child: Column(
            children: [
              Icon(icon, color: gold, size: 22),
              const SizedBox(height: 5),
              Text(shown, key: ValueKey('city-metric-$label'),
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
              const SizedBox(height: 3),
              Text(label, style: const TextStyle(fontSize: 10, color: Colors.white70)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _meter(String label, int value, IconData icon) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(children: [
      Icon(icon, color: gold, size: 18),
      const SizedBox(width: 8),
      SizedBox(width: 75, child: Text(label, style: const TextStyle(fontSize: 12))),
      Expanded(child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: LinearProgressIndicator(
          value: value / 100, minHeight: 9,
          backgroundColor: Colors.white12,
          color: value < 30 ? Colors.orangeAccent : const Color(0xFF55B89B),
        ),
      )),
      const SizedBox(width: 8),
      Text('$value', style: const TextStyle(fontWeight: FontWeight.w800)),
    ]),
  );

  Widget _casePanel() {
    final current = _cases[selectedCase];
    return Card(
      key: const ValueKey('city-case-panel'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const Icon(Icons.folder_special_rounded, color: gold),
            const SizedBox(width: 8),
            Expanded(child: Text(current.title,
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16))),
          ]),
          const SizedBox(height: 8),
          Text(current.story, style: const TextStyle(height: 1.9)),
          const SizedBox(height: 8),
          const Text('تصمیم تو چه اثری بر شهر می‌گذارد؟',
              style: TextStyle(color: gold, fontWeight: FontWeight.w800)),
          for (var i = 0; i < current.choices.length; i++)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: OutlinedButton(
                key: ValueKey('city-choice-$i'),
                onPressed: () => _resolve(current.choices[i]),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.all(12),
                  alignment: Alignment.centerRight,
                  side: const BorderSide(color: Color(0x66D2B477)),
                ),
                child: Text(current.choices[i].label,
                    textAlign: TextAlign.right,
                    style: const TextStyle(height: 1.6)),
              ),
            ),
        ]),
      ),
    );
  }


  Widget _eventPanel() {
    final current = _events[selectedEvent];
    return Card(
      key: const ValueKey('city-event-panel'),
      color: const Color(0xFF3B304A),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const Icon(Icons.bolt_rounded, color: gold),
            const SizedBox(width: 8),
            Expanded(child: Text('رویداد ویژه: ${current.title}',
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16))),
          ]),
          const SizedBox(height: 8),
          Text(current.story, style: const TextStyle(height: 1.9)),
          const SizedBox(height: 8),
          const Text('برای عبور از این رویداد تصمیم بگیر:',
              style: TextStyle(color: gold, fontWeight: FontWeight.w800)),
          for (var i = 0; i < current.choices.length; i++)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: OutlinedButton(
                key: ValueKey('city-event-choice-$i'),
                onPressed: () => _resolveEvent(current.choices[i]),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.all(12),
                  alignment: Alignment.centerRight,
                ),
                child: Text(current.choices[i].label,
                    textAlign: TextAlign.right,
                    style: const TextStyle(height: 1.6)),
              ),
            ),
        ]),
      ),
    );
  }

  Widget _district(String name, String description, IconData icon, int cost,
      int trustGain, int prosperityGain) {
    final built = builtDistricts.contains(name);
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: const Color(0x332D9A88),
          child: Icon(icon, color: gold),
        ),
        title: Text(name, style: const TextStyle(fontWeight: FontWeight.w900)),
        subtitle: Text(built ? 'ساخته شده • $description' : '$description • هزینه: $cost',
            style: const TextStyle(height: 1.6, fontSize: 11)),
        trailing: built
            ? const Icon(Icons.check_circle, color: Colors.green)
            : IconButton(
                tooltip: 'ساخت پروژه',
                onPressed: () => _build(name, cost, trustGain, prosperityGain),
                icon: const Icon(Icons.add_circle_outline, color: gold),
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('نبض اقتصاد؛ شهر من، تصمیم من'),
        actions: [IconButton(
          tooltip: 'شروع دوباره شهر',
          onPressed: _restart,
          icon: const Icon(Icons.restart_alt_rounded),
        )],
      ),
      body: _restoring
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF17263A), Color(0xFF245B61)],
                  begin: Alignment.topRight, end: Alignment.bottomLeft,
                ),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('شهردار اقتصاد شهر خودت باش',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                const SizedBox(height: 6),
                const Text('پرونده‌ها را بررسی کن، منابع را مدیریت کن و شهری شفاف و آباد بساز. هر دوره ۵ واحد درآمد پایه به خزانه اضافه می‌شود.',
                    style: TextStyle(height: 1.8, color: Colors.white70)),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(child: Text('دوره $turn',
                      key: const ValueKey('city-turn'),
                      style: const TextStyle(color: gold, fontWeight: FontWeight.w900))),
                  Text('شاخص سلامت شهر: $cityScore',
                      key: const ValueKey('city-score'),
                      style: const TextStyle(fontWeight: FontWeight.w900)),
                ]),
              ]),
            ),
            const SizedBox(height: 10),
            Row(children: [
              _metric('خزانه', treasury, Icons.account_balance_wallet_rounded, currency: true),
              _metric('اعتماد', trust, Icons.people_alt_rounded),
            ]),
            Row(children: [
              _metric('تمکین', compliance, Icons.fact_check_rounded),
              _metric('رونق', prosperity, Icons.trending_up_rounded),
            ]),
            _cityCompetition(),
            Card(child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('نبض شهر', style: TextStyle(fontWeight: FontWeight.w900)),
                const SizedBox(height: 8),
                _meter('اعتماد', trust, Icons.people),
                _meter('تمکین', compliance, Icons.fact_check),
                _meter('رونق', prosperity, Icons.storefront),
                Text('پرونده‌های رسیدگی‌شده: $resolvedCases  •  پروژه‌های ساخته‌شده: $buildings',
                    style: const TextStyle(fontSize: 11, color: Colors.white70)),
              ]),
            )),
            if (feedback != null)
              Card(color: const Color(0xFF214A3B), child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(feedback!, style: const TextStyle(height: 1.7)),
              )),
            if (eventPending)
              _eventPanel()
            else if (caseOpen) _casePanel()
            else FilledButton.icon(
              key: const ValueKey('city-open-case'),
              onPressed: _openCase,
              icon: const Icon(Icons.assignment_turned_in_rounded),
              label: const Text('دریافت پرونده جدید'),
            ),
            const SizedBox(height: 12),
            Text('رویدادهای ویژه حل‌شده: $eventsResolved',
                style: const TextStyle(fontSize: 11, color: Colors.white70)),
            const SizedBox(height: 8),
            const Text('توسعه شهر', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
            const Text('با درآمد خزانه، محله‌ها و خدمات شهر را ارتقا بده.',
                style: TextStyle(fontSize: 11, color: Colors.white70, height: 1.8)),
            _district('مرکز آموزش', 'افزایش آگاهی و اعتماد عمومی', Icons.school_rounded, 25, 8, 3),
            _district('بازار شفاف', 'تقویت کسب‌وکار و تمکین داوطلبانه', Icons.storefront_rounded, 30, 4, 8),
            _district('ناوگان شهری', 'بهبود رفت‌وآمد و بهره‌وری', Icons.directions_bus_rounded, 35, 5, 7),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _restart,
              icon: const Icon(Icons.restart_alt_rounded),
              label: const Text('شروع شهر تازه'),
            ),
            const Text(
              'این یک شبیه‌ساز آموزشی و سرگرمی است؛ تصمیم‌های بازی جایگزین مقررات و نظر کارشناسی مالیاتی نیستند. امتیاز بازی مستقل از XP و رتبه رسمی لیگ است.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, height: 1.9, color: Colors.white70),
            ),
          ],
        ),
      ),
    ),
  );
}

class _CityCase {
  const _CityCase({required this.title, required this.story, required this.choices});
  final String title;
  final String story;
  final List<_Choice> choices;
}

class _Choice {
  const _Choice(this.label, this.cash, this.trust, this.compliance,
      this.prosperity, this.feedback);
  final String label;
  final int cash;
  final int trust;
  final int compliance;
  final int prosperity;
  final String feedback;
}
