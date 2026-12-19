import 'package:flutter/material.dart';

class RaqtivaGamesEntryCard extends StatelessWidget {
  const RaqtivaGamesEntryCard({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(17),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.centerRight,
                end: Alignment.centerLeft,
                colors: [Color(0xFF273E58), Color(0xFF101F34)],
              ),
              border: Border.all(color: const Color(0x77D2B477)),
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Row(
              children: [
                CircleAvatar(
                  radius: 25,
                  backgroundColor: Color(0x33D2B477),
                  child: Icon(Icons.sports_esports_rounded,
                      color: Color(0xFFFFD98A), size: 27),
                ),
                SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('سرگرمی و چالش',
                          style: TextStyle(
                              fontWeight: FontWeight.w900,
                              color: Color(0xFFFFE4A8),
                              fontSize: 15)),
                      SizedBox(height: 5),
                      Text('بازی‌های مهارتی مستقل از امتیاز و رتبه رسمی لیگ',
                          style: TextStyle(
                              color: Color(0xFFBCC9D9),
                              height: 1.6,
                              fontSize: 11)),
                    ],
                  ),
                ),
                Icon(Icons.chevron_left_rounded,
                    color: Color(0xFFE4C98F), size: 27),
              ],
            ),
          ),
        ),
      );
}

class RaqtivaGamesPage extends StatelessWidget {
  const RaqtivaGamesPage({super.key});

  static const _games = <_GameDefinition>[
    _GameDefinition(
      title: 'کارآگاه مالیاتی',
      description: 'کشف ایرادها و ریسک‌های یک پرونده مالیاتی',
      icon: Icons.manage_search_rounded,
    ),
    _GameDefinition(
      title: 'نبرد سرعتی',
      description: 'چالش پاسخ‌گویی سریع؛ نسخه دونفره پس از آماده‌شدن زیرساخت رقابت',
      icon: Icons.bolt_rounded,
    ),
    _GameDefinition(
      title: 'فرار از تله مالیاتی',
      description: 'عبور مرحله‌ای از سناریوها با انتخاب مسیر درست',
      icon: Icons.route_rounded,
    ),
    _GameDefinition(
      title: 'درست یا نادرست',
      description: 'ارزیابی سریع گزاره‌ها و تشخیص خطا',
      icon: Icons.rule_rounded,
    ),
    _GameDefinition(
      title: 'حراج دانش',
      description: 'پیش‌بینی میزان اطمینان پیش از ثبت پاسخ',
      icon: Icons.gavel_rounded,
    ),
  ];

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(title: const Text('سرگرمی و چالش')),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF172B46),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: const Color(0x66D2B477)),
                ),
                child: const Text(
                  'این بخش برای تمرین و سرگرمی طراحی شده است. امتیاز بازی‌ها مستقل است و به XP، رتبه رسمی لیگ یا نتیجه آزمون شبانه اضافه نمی‌شود.',
                  style: TextStyle(height: 1.9, color: Color(0xFFE4EAF2)),
                ),
              ),
              const SizedBox(height: 14),
              for (final game in _games)
                Card(
                  margin: const EdgeInsets.only(bottom: 11),
                  child: ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    leading: CircleAvatar(
                      backgroundColor: const Color(0x332D9CDB),
                      child: Icon(game.icon, color: const Color(0xFFFFD98A)),
                    ),
                    title: Text(game.title,
                        style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Text(game.description,
                          style: const TextStyle(height: 1.6)),
                    ),
                    trailing: const Chip(
                      label: Text('در حال آماده‌سازی'),
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                ),
              const SizedBox(height: 4),
              const Text(
                'فعال‌سازی بازی‌ها پس از اتصال به مسیر اختصاصی سؤال‌های منتشرشده و تأییدشده انجام می‌شود؛ تا آن زمان هیچ سؤال یا پاسخ حقوقی ساختگی نمایش داده نمی‌شود.',
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: Color(0xFF9EADC1), height: 1.8, fontSize: 12),
              ),
            ],
          ),
        ),
      );
}

class _GameDefinition {
  const _GameDefinition({
    required this.title,
    required this.description,
    required this.icon,
  });

  final String title;
  final String description;
  final IconData icon;
}
