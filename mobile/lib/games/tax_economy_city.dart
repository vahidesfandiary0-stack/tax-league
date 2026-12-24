import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A repeatable, local-first tax administration strategy game.
/// Its score and resources are deliberately isolated from league XP and rank.
class RaqtivaTaxEconomyCityPage extends StatefulWidget {
  const RaqtivaTaxEconomyCityPage({
    super.key,
    this.preferences,
    this.accountId,
    this.fetchCloudProgress,
    this.saveCloudProgress,
  });

  final SharedPreferences? preferences;
  final String? accountId;
  final Future<dynamic> Function()? fetchCloudProgress;
  final Future<dynamic> Function(int revision, Map<String, dynamic> payload)?
      saveCloudProgress;

  @override
  State<RaqtivaTaxEconomyCityPage> createState() =>
      _RaqtivaTaxEconomyCityPageState();
}

class _RaqtivaTaxEconomyCityPageState
    extends State<RaqtivaTaxEconomyCityPage> {
  static const gold = Color(0xFFFFD98A);
  static const navy = Color(0xFF17263A);
  String _selectedCaseDifficulty = 'همه';
  String? _activeCaseKey;
  int _cloudRevision = 1;
  bool _syncingCloud = false;
  final Map<String, Map<String, dynamic>> _caseProgress =
      <String, Map<String, dynamic>>{};

  String get _progressStorageKey {
    final id = widget.accountId?.trim();
    if (id != null && RegExp(r'^\d+$').hasMatch(id)) {
      return 'raqtiva_city_progress_v1_user_$id';
    }
    return 'raqtiva_city_progress_v1';
  }

  Map<String, Map<String, dynamic>> _decodeCaseProgress(Object? raw) {
    final restored = <String, Map<String, dynamic>>{};
    if (raw is! Map) return restored;
    for (final entry in raw.entries) {
      final value = entry.value;
      if (value is! Map) continue;
      try {
        final item = Map<String, dynamic>.from(value);
        final answers = item['decisionAnswers'];
        if (answers is Map) {
          item['decisionAnswers'] = Map<String, dynamic>.from(answers);
        } else {
          item.remove('decisionAnswers');
        }
        final reviewed = item['reviewedDocuments'];
        if (reviewed is List) {
          item['reviewedDocuments'] = reviewed.whereType<String>().toList();
        } else {
          item.remove('reviewedDocuments');
        }
        if (item['report'] is! String) item.remove('report');
        restored[entry.key.toString()] = item;
      } catch (_) {
        // Skip only the malformed case; preserve other saved case reports.
      }
    }
    return restored;
  }

  int get _startedCaseCount =>
      _caseProgress.values.where((item) => item['started'] == true).length;

  int get _completedCaseCount =>
      _caseProgress.values.where((item) => item['completed'] == true).length;

  String _caseStatusLabel(String key) {
    final progress = _caseProgress[key];
    if (progress?['completed'] == true) return 'تکمیل‌شده';
    if (progress?['started'] == true) return 'در حال انجام';
    return 'شروع‌نشده';
  }

  void _markCaseStarted(String key) {
    _activeCaseKey = key;
    final current = _caseProgress[key] ?? <String, dynamic>{};
    _caseProgress[key] = <String, dynamic>{
      ...current,
      'started': true,
      'completed': current['completed'] == true,
    };
    _persistProgress();
  }

  String? _restoredDecisionValue(String decisionKey, String? current) {
    final caseKey = _activeCaseKey;
    if (caseKey == null) return current;
    final answers = _caseProgress[caseKey]?['decisionAnswers'];
    if (answers is Map && answers[decisionKey] is String) {
      return answers[decisionKey] as String;
    }
    return current;
  }

  void _saveDecisionAnswer(String decisionKey, String? answer) {
    final caseKey = _activeCaseKey;
    if (caseKey == null || answer == null) return;
    final current = _caseProgress[caseKey] ?? <String, dynamic>{};
    final answers = <String, dynamic>{
      if (current['decisionAnswers'] is Map)
        ...Map<String, dynamic>.from(current['decisionAnswers'] as Map),
      decisionKey: answer,
    };
    _caseProgress[caseKey] = <String, dynamic>{
      ...current,
      'started': true,
      'completed': current['completed'] == true,
      'decisionAnswers': answers,
    };
    _persistProgress();
  }

  bool _isCaseDocumentReviewed(Set<String> localSet, String documentId) {
    final saved = _activeCaseKey == null
        ? null
        : _caseProgress[_activeCaseKey!]?['reviewedDocuments'];
    return localSet.contains(documentId) ||
        (saved is List && saved.contains(documentId));
  }

  void _setCaseDocumentReviewed(
      Set<String> localSet, String documentId, bool? checked) {
    setState(() {
      if (checked == true) {
        localSet.add(documentId);
      } else {
        localSet.remove(documentId);
      }
      final key = _activeCaseKey;
      if (key != null) {
        final current = _caseProgress[key] ?? <String, dynamic>{};
        final saved = <String>{
          if (current['reviewedDocuments'] is List)
            ...(current['reviewedDocuments'] as List).whereType<String>(),
        };
        if (checked == true) {
          saved.add(documentId);
        } else {
          saved.remove(documentId);
        }
        _caseProgress[key] = <String, dynamic>{
          ...current,
          'started': true,
          'completed': current['completed'] == true,
          'reviewedDocuments': saved.toList()..sort(),
        };
      }
    });
    _persistProgress();
  }

  void _recordActiveCaseCompletion(String report) {
    final key = _activeCaseKey;
    if (key == null) return;
    final current = _caseProgress[key] ?? <String, dynamic>{};
    _caseProgress[key] = <String, dynamic>{
      ...current,
      'started': true,
      'completed': true,
      'report': report,
    };
  }
  String _difficultyForCase(String key) {
    const elite = {
      'city-open-petrochemical-audit-case',
      'city-open-international-audit-case',
      'city-open-listed-company-audit-case',
      'city-open-insurance-audit-case',
      'city-open-bank-audit-case',
      'city-open-holding-audit-case',
      'city-open-leasing-audit-case',
      'city-open-exceptional-review',
      'city-open-council-review',
      'city-open-tax-crime-case',
    };
    const advanced = {
      'city-open-logistics-audit-case',
      'city-open-construction-audit-case',
      'city-open-export-audit-case',
      'city-open-telecom-audit-case',
      'city-open-long-term-contract-audit-case',
      'city-open-healthcare-audit-case',
      'city-open-shell-company-case',
      'city-open-vat-chain-case',
      'city-open-invoice-network-case',
      'city-open-loss-company-case',
      'city-open-related-party-case',
      'city-open-complex-audit-case',
      'city-open-forensic-audit-case',
      'city-open-import-audit-case',
      'city-open-manufacturing-audit-case',
    };
    const intermediate = {
      'city-open-tax-board-case',
      'city-open-pharma-audit-case',
      'city-open-digital-audit-case',
      'city-open-knowledge-based-audit-case',
      'city-open-contractor-progress-audit-case',
      'city-open-government-contract-case',
      'city-open-rental-tax-case',
      'city-open-contractor-tax-case',
      'city-open-payroll-audit-case',
      'city-open-vat-audit-case',
      'city-open-objection-case',
      'city-open-tax-adjustment-case',
      'city-open-practical-audit-case',
    };
    const foundational = {
      'city-open-document-audit-case',
      'city-open-audit-worksheet',
      'city-open-audit-workflow',
    };
    if (elite.contains(key)) return 'نخبگانی';
    if (advanced.contains(key)) return 'پیشرفته';
    if (intermediate.contains(key)) return 'متوسط';
    if (foundational.contains(key)) return 'مقدماتی';
    return 'مقدماتی';
  }

  bool _caseIsVisible(String key) =>
      _selectedCaseDifficulty == 'همه' ||
      _difficultyForCase(key) == _selectedCaseDifficulty;


  static const _cases = <_CityCase>[
    _CityCase(
      title: 'مغایرت صورتحساب الکترونیکی',
      story: 'در کارپوشه مؤدی، چند صورتحساب با اطلاعات ثبت‌شده طرف معامله مغایرت دارد. پیش از هر اقدام چه می‌کنی؟',
      choices: [
        _Choice('تطبیق اسناد و سوابق و درخواست توضیح مستند', 8, 6, 8, 4,
            'رسیدگی مستند، احتمال خطا را از تخلف تفکیک کرد و تمکین را بالا برد.'),
        _Choice('تعیین مالیات بدون بررسی اسناد', 4, -10, -8, 7,
            'تشخیص شتاب‌زده، ریسک اعتراض و نقض دادرسی را افزایش داد.'),
        _Choice('نادیده‌گرفتن مغایرت‌ها', -5, 2, -12, -3,
            'فرصت شناسایی ریسک مالیاتی از دست رفت.'),
      ],
    ),
    _CityCase(
      title: 'هزینه‌های قابل قبول مالیاتی',
      story: 'شخص حقوقی بخشی از هزینه‌های ثبت‌شده را در محاسبه درآمد مشمول مالیات منظور کرده است؛ مدارک برخی اقلام ناقص است.',
      choices: [
        _Choice('بررسی ارتباط هزینه با فعالیت و مدارک مثبته', 7, 6, 7, 3,
            'بررسی موردی، هزینه قابل قبول را از اقلام فاقد مستند تفکیک کرد.'),
        _Choice('رد تمام هزینه‌ها بدون بررسی', 9, -12, -7, 5,
            'رد کلی هزینه‌ها رسیدگی را آسیب‌پذیر و اعتماد را کمتر کرد.'),
        _Choice('پذیرش همه اقلام بدون رسیدگی', -7, 3, -10, -2,
            'کنترل کافی انجام نشد و احتمال کتمان درآمد یا هزینه‌سازی بالا رفت.'),
      ],
    ),
    _CityCase(
      title: 'درخواست تقسیط بدهی',
      story: 'یک مؤدی حقوقی برای پرداخت بدهی قطعی‌شده درخواست تقسیط داده است. پرونده باید مطابق ضوابط بررسی شود.',
      choices: [
        _Choice('بررسی وضعیت و احراز شرایط قانونی تقسیط', -3, 8, 5, 3,
            'تصمیم مستند و منطبق با مقررات، وصول و همکاری مؤدی را متوازن کرد.'),
        _Choice('موافقت بدون بررسی شرایط', -8, 2, -5, 1,
            'تصمیم بدون احراز شرایط، عدالت و انضباط وصول را تضعیف کرد.'),
        _Choice('رد درخواست بدون بررسی مدارک', 3, -9, -2, 2,
            'درخواست مؤدی بدون بررسی کافی رد شد و احتمال اختلاف افزایش یافت.'),
      ],
    ),
    _CityCase(
      title: 'تکالیف سامانه مؤدیان',
      story: 'یک کسب‌وکار درباره ثبت و ارسال صورتحساب الکترونیکی و تکالیف قانونی خود ابهام دارد.',
      choices: [
        _Choice('راهنمایی دقیق بر اساس قانون و مهلت‌های معتبر', -4, 8, 10, 3,
            'آموزش درست، خطاهای قابل پیشگیری را کاهش داد.'),
        _Choice('اعمال برخورد یکسان بدون بررسی وضعیت', 7, -8, -5, 4,
            'تفاوت شرایط و مقررات انتقالی نادیده گرفته شد.'),
        _Choice('ارجاع شفاهی و بدون ثبت راهنمایی', 0, -3, -7, -1,
            'ابهام مؤدی باقی ماند و امکان پیگیری پاسخ کاهش یافت.'),
      ],
    ),
    _CityCase(
      title: 'اعتراض به برگ تشخیص',
      story: 'مؤدی نسبت به برگ تشخیص اعتراض کرده و اسناد تازه‌ای ارائه داده است. نحوه رسیدگی چه باشد؟',
      choices: [
        _Choice('بررسی مستند اعتراض و رعایت تشریفات قانونی', 2, 9, 6, 4,
            'رسیدگی بی‌طرفانه، کیفیت تصمیم و اعتماد را تقویت کرد.'),
        _Choice('رد اعتراض بدون مطالعه مستندات', 5, -12, -6, 3,
            'بی‌توجهی به مستندات، احتمال نقض تصمیم را بالا برد.'),
        _Choice('تغییر مبلغ بدون ثبت مستندات', -4, -5, -3, 1,
            'تصمیم فاقد ردپای مستند، قابلیت دفاع را کاهش داد.'),
      ],
    ),

    _CityCase(
      title: 'مهلت اظهارنامه عملکرد شخص حقوقی',
      story: 'شرکت «پارس‌گستر» سال مالی منطبق با سال شمسی ندارد. مدیر مالی می‌پرسد مهلت تسلیم اظهارنامه و صورت‌های مالی از چه زمانی محاسبه می‌شود؟',
      choices: [
        _Choice('چهار ماه شمسی پس از پایان سال مالی شرکت', 8, 5, 8, 5,
            'در فرض سؤال، مبنا پایان سال مالی شرکت است؛ نه الزاماً پایان اسفند.'),
        _Choice('چهار ماه پس از پایان سال شمسی', 3, -2, -3, 0,
            'این پاسخ تفاوت سال مالی خاص شخص حقوقی با سال شمسی را نادیده گرفت.'),
        _Choice('سه ماه پس از پایان سال مالی', 2, -3, -4, 0,
            'مهلت مقرر ماده ۱۱۰ چهار ماه شمسی پس از سال مالی است.'),
      ],
      sourceReference: 'قانون مالیات‌های مستقیم، مواد ۱۵۵ و ۱۱۰',
      lesson: 'برای شخص حقوقی که سال مالی آن با سال شمسی منطبق نیست، سال مالی مبنای تشخیص است و موعد تسلیم و پرداخت چهار ماه شمسی پس از پایان سال مالی خواهد بود.',
    ),
    _CityCase(
      title: 'هزینه فاقد صورتحساب الکترونیکی',
      story: 'شرکت هزینه‌ای مرتبط با فعالیت خود را اعلام کرده اما صورتحساب الکترونیکی ندارد. شرکت آن را از طریق کارپوشه تجاری اعلام و نسبت به مالیات متعلق اعتراض کرده است. رویکرد رسیدگی چیست؟',
      choices: [
        _Choice('رسیدگی به اعلام مؤدی طبق حکم خاص قانون', 8, 5, 7, 5,
            'حکم خاص تبصره ۵ ماده ۵ باید در کنار شرایط و مدارک هزینه بررسی شود.'),
        _Choice('رد خودکار هزینه در هر شرایطی', 4, -7, -6, 2,
            'قانون برای اعلام هزینه فاقد صورتحساب از مسیر کارپوشه، سازوکار رسیدگی پیش‌بینی کرده است.'),
        _Choice('پذیرش خودکار هر هزینه اعلام‌شده', -5, 2, -5, -2,
            'اعلام هزینه به‌تنهایی به معنای پذیرش بی‌قیدوشرط آن نیست؛ باید حکم خاص و مدارک بررسی شود.'),
      ],
      sourceReference: 'قانون پایانه‌های فروشگاهی و سامانه مؤدیان، تبصره ۵ ماده ۵؛ قانون مالیات‌های مستقیم، ماده ۱۴۷',
      lesson: 'اصل ماده ۱۴۷، متعارف‌بودن، اتکا به مدارک و ارتباط انحصاری هزینه با تحصیل درآمد را می‌خواهد. تبصره ۵ ماده ۵ قانون پایانه‌ها برای هزینه فاقد صورتحساب الکترونیکی که از مسیر مقرر در کارپوشه اعلام شود، حکم رسیدگی ویژه دارد.',
    ),
    _CityCase(
      title: 'اعتراض به برگ تشخیص در مهلت قانونی',
      story: 'برگ تشخیص به شرکت ابلاغ شده و شرکت در روز بیست‌وپنجم پس از ابلاغ، با اسناد و دلایل کتبی درخواست رسیدگی مجدد می‌کند. اقدام درست چیست؟',
      choices: [
        _Choice('ثبت اعتراض و رسیدگی مجدد در چارچوب ماده ۲۳۸', 8, 8, 6, 5,
            'اعتراض در مهلت سی‌روزه ثبت شده و باید با رعایت تشریفات ماده ۲۳۸ بررسی شود.'),
        _Choice('رد درخواست چون مهلت اعتراض ده روز است', 2, -8, -5, 1,
            'مهلت مقرر در ماده ۲۳۸ سی روز از تاریخ ابلاغ است.'),
        _Choice('ارجاع فوری بدون بررسی اولیه به هیأت', 4, -2, -2, 1,
            'ماده ۲۳۸ ابتدا سازوکار رسیدگی مجدد در اداره امور مالیاتی را مقرر کرده است.'),
      ],
      sourceReference: 'قانون مالیات‌های مستقیم، مواد ۲۳۸ و ۲۳۹',
      lesson: 'مؤدی ظرف سی روز از تاریخ ابلاغ می‌تواند با ارائه دلایل و مدارک کتبی درخواست رسیدگی مجدد کند. مسئول مربوط باید حداکثر ظرف چهل‌وپنج روز از ثبت درخواست رسیدگی کند؛ نتیجه و مسیر بعدی تابع مفاد ماده ۲۳۸ است.',
    ),

    _CityCase(
      title: 'کتمان درآمد در رسیدگی تکمیلی',
      story: 'پس از بررسی اظهارنامه و صدور برگ تشخیص، اسناد جدیدی از فعالیت درآمدزای اعلام‌نشده شرکت به دست می‌آید. اقدام قانونی چیست؟',
      choices: [
        _Choice('محاسبه درآمد کتمان‌شده با رعایت مهلت ماده ۱۵۷', 8, 5, 8, 6,
            'درآمد فعالیت کشف‌شده باید با رعایت مهلت قانونی مطالبه شود.'),
        _Choice('نادیده‌گرفتن درآمد چون برگ تشخیص صادر شده', -8, 1, -10, -3,
            'ماده ۲۲۷ امکان مطالبه مالیات درآمد کتمان‌شده را با رعایت مهلت ماده ۱۵۷ پیش‌بینی کرده است.'),
        _Choice('مطالبه بدون بررسی مهلت قانونی', 5, -8, -4, 2,
            'کشف درآمد به‌تنهایی مجوز نادیده‌گرفتن مرور زمان نیست.'),
      ],
      sourceReference: 'قانون مالیات‌های مستقیم، مواد ۲۲۷ و ۱۵۷',
      lesson: 'طبق ماده ۲۲۷، اگر پس از قبول اظهارنامه یا صدور برگ تشخیص معلوم شود مؤدی فعالیت‌هایی داشته که درآمد آن را کتمان کرده یا اداره هنگام صدور برگ از آن مطلع نبوده است، مالیات درآمد مربوط با رعایت مهلت ماده ۱۵۷ مطالبه می‌شود. ماده ۱۵۷ در متن قانون بارگذاری‌شده، برای موارد عدم تسلیم اظهارنامه یا عدم تکلیف به تسلیم در سررسید، مرور زمان پنج‌ساله را مقرر کرده است.',
    ),
    _CityCase(
      title: 'استهلاک مازاد ناشی از تجدید ارزیابی',
      story: 'شرکت در دفاتر، استهلاک دارایی تجدید ارزیابی‌شده را بر مبنای مبلغ افزایش‌یافته ثبت و تمام آن را هزینه مالیاتی منظور کرده است. کدام بررسی درست است؟',
      choices: [
        _Choice('تفکیک استهلاک ناشی از افزایش تجدید ارزیابی', 7, 6, 8, 7,
            'بخش استهلاک ناشی از افزایش تجدید ارزیابی، هزینه قابل قبول مالیاتی نیست.'),
        _Choice('پذیرش تمام استهلاک چون در دفاتر ثبت شده', -6, 3, -8, -2,
            'ثبت حسابداری به‌تنهایی برای پذیرش مالیاتی کافی نیست.'),
        _Choice('رد تمام استهلاک دارایی بدون تفکیک', 4, -5, -4, 1,
            'باید اثر افزایش ناشی از تجدید ارزیابی از سایر مبانی استهلاک تفکیک شود.'),
      ],
      sourceReference: 'قانون مالیات‌های مستقیم، ماده ۱۴۹، تبصره ۱',
      lesson: 'تبصره ۱ ماده ۱۴۹ تصریح می‌کند هزینه استهلاک ناشی از افزایش تجدید ارزیابی دارایی اشخاص حقوقی، هزینه قابل قبول مالیاتی نیست. هنگام فروش یا معاوضه نیز مابه‌التفاوت طبق مبنای مقرر در همان تبصره محاسبه می‌شود.',
    ),
    _CityCase(
      title: 'کتمان فروش در سامانه مؤدیان',
      story: 'در رسیدگی به اطلاعات شرکت، شواهدی از ثبت‌نکردن بخشی از فروش در سامانه مؤدیان مشاهده می‌شود. شرکت تخلف اعلام‌شده را نمی‌پذیرد و از اصلاح کارپوشه خودداری می‌کند. مسیر قانونی چیست؟',
      choices: [
        _Choice('ارجاع مستند موضوع به هیأت حل اختلاف مالیاتی', 8, 6, 8, 6,
            'در صورت عدم پذیرش و اصلاح‌نکردن، قانون ارجاع تخلف با اسناد مثبته به هیأت را مقرر کرده است.'),
        _Choice('حسابرسی فوری همه دوره‌ها بدون طی فرایند مقرر', 5, -8, -4, 1,
            'حسابرسی دوره‌های سال تخلف پس از تأیید تخلف توسط هیأت پیش‌بینی شده است.'),
        _Choice('بستن پرونده به دلیل انکار مؤدی', -8, 2, -9, -2,
            'انکار مؤدی مانع طی فرایند قانونی رسیدگی به تخلف نیست.'),
      ],
      sourceReference: 'قانون پایانه‌های فروشگاهی و سامانه مؤدیان، ماده ۹',
      lesson: 'طبق ماده ۹، در صورت عدم پذیرش تخلف و خودداری از ثبت یا اصلاح، سازمان موضوع را همراه اسناد و مدارک مثبته به هیأت حل اختلاف مالیاتی ارجاع می‌دهد. اگر هیأت تخلف را تأیید کند، سازمان می‌تواند با مراجعه به مؤدی یا مطالبه دفاتر و اسناد، دوره‌های مالیاتی سال تخلف را حسابرسی کند.',
    ),

    _CityCase(
      title: 'دسترسی به دفاتر و اسناد شرکت',
      story: 'در جریان رسیدگی، شرکت از ارائه بخشی از دفاتر و اسناد مرتبط با درآمد مورد بررسی خودداری می‌کند. اقدام مأمور رسیدگی چیست؟',
      choices: [
        _Choice('درخواست رسمی اسناد مرتبط و ثبت دقیق عدم ارائه', 7, 5, 6, 8,
            'درخواست مستند و ثبت واکنش مؤدی، مسیر رسیدگی را قابل دفاع نگه می‌دارد.'),
        _Choice('رد خودکار تمام دفاتر و هزینه‌ها', 5, -8, -5, 2,
            'عدم ارائه یک دسته سند، بدون بررسی مبنا و آثار قانونی، مجوز رد کلی تمام دفاتر و هزینه‌ها نیست.'),
        _Choice('ادامه رسیدگی بدون ثبت موضوع', -4, 1, -6, -3,
            'عدم ثبت درخواست و پاسخ مؤدی، مستندسازی و قابلیت دفاع از نتیجه را تضعیف می‌کند.'),
      ],
      sourceReference: 'قانون مالیات‌های مستقیم، ماده ۲۲۹؛ در تشخیص هزینه‌ها مواد ۱۴۷ و ۱۴۸',
      lesson: 'ماده ۲۲۹ اختیار مراجعه و رسیدگی به دفاتر و اسناد مربوط را برای اداره امور مالیاتی پیش‌بینی می‌کند. در پرونده واقعی باید نوع سند، ارتباط آن با موضوع رسیدگی، درخواست و نحوه ابلاغ و پاسخ مؤدی مستند شود. از این ماده به‌تنهایی نمی‌توان قاعده «رد خودکار تمام دفاتر» استخراج کرد.',
    ),
    _CityCase(
      title: 'حق‌الزحمه خدمات شرکت وابسته',
      story: 'شرکت، مبلغ قابل توجهی بابت خدمات مدیریتی به شرکت وابسته پرداخت کرده است. قرارداد وجود دارد، اما شرح خدمات، خروجی قابل سنجش و مدارک انجام کار ناقص است. تصمیم رسیدگی چیست؟',
      choices: [
        _Choice('احراز واقعی‌بودن خدمت، تناسب مبلغ و مدارک انجام کار', 8, 6, 8, 7,
            'بررسی ماهیت خدمت، مستندات و تناسب حق‌الزحمه از پذیرش یا رد شتاب‌زده جلوگیری می‌کند.'),
        _Choice('پذیرش کامل صرفاً به دلیل وجود قرارداد', -6, 3, -7, -2,
            'وجود قرارداد به‌تنهایی انجام واقعی خدمت و شرایط پذیرش مالیاتی هزینه را اثبات نمی‌کند.'),
        _Choice('رد کامل فقط به دلیل وابسته‌بودن طرفین', 4, -7, -5, 1,
            'وابستگی طرفین به‌تنهایی جایگزین بررسی شرایط ماده ۱۴۷ و مستندات هزینه نیست.'),
      ],
      sourceReference: 'قانون مالیات‌های مستقیم، ماده ۱۴۷ و بند ۱۷ ماده ۱۴۸',
      lesson: 'هزینه باید متعارف، متکی به مدارک و منحصراً مربوط به تحصیل درآمد مؤسسه در دوره مالی باشد. بند ۱۷ ماده ۱۴۸ حق‌الزحمه خدمات متناسب با کار انجام‌شده را در شمار هزینه‌ها آورده است. بنابراین در معامله با شخص وابسته، قرارداد به‌تنهایی کافی نیست و باید اصل خدمت، انجام آن، ارتباط با فعالیت و تناسب مبلغ با کار مستند شود؛ صرف وابستگی نیز به‌تنهایی دلیل رد هزینه نیست.',
    ),
  ];

  static const _events = <_CityCase>[
    _CityCase(
      title: 'موج اظهارنامه‌های ناقص',
      story: 'در پایان مهلت تسلیم، تعداد زیادی اظهارنامه دارای نقص یا مغایرت هستند. ظرفیت کارشناسی محدود است.',
      choices: [
        _Choice('اولویت‌بندی ریسک و اطلاع‌رسانی هدفمند', 8, 7, 8, 5,
            'مدیریت ریسک‌محور، منابع رسیدگی را به پرونده‌های مهم اختصاص داد.'),
        _Choice('رسیدگی تصادفی و بدون اولویت', -3, -3, -2, 1,
            'منابع محدود بدون اولویت‌بندی مصرف شد.'),
        _Choice('نادیده‌گرفتن همه موارد ناقص', -8, 1, -9, -2,
            'ریسک‌های مهم نیز بدون بررسی باقی ماندند.'),
      ],
    ),
    _CityCase(
      title: 'تراکم پرونده‌های رسیدگی',
      story: 'تعداد پرونده‌های در انتظار رسیدگی افزایش یافته و احتمال تأخیر در انجام وظایف وجود دارد.',
      choices: [
        _Choice('تقسیم کار بر اساس تخصص و ریسک پرونده', 5, 6, 7, 6,
            'تخصیص تخصصی کار، کیفیت و سرعت رسیدگی را بهبود داد.'),
        _Choice('بستن سریع پرونده‌ها بدون کنترل کیفیت', 7, -9, -6, 4,
            'سرعت ظاهری افزایش یافت اما خطای رسیدگی بیشتر شد.'),
        _Choice('ارجاع همه پرونده‌ها به یک گروه', -4, -2, -3, 0,
            'گلوگاه جدیدی در فرایند رسیدگی ایجاد شد.'),
      ],
    ),
    _CityCase(
      title: 'افزایش تمکین داوطلبانه',
      story: 'بررسی‌ها نشان می‌دهد بخشی از خطاهای مؤدیان ناشی از ناآگاهی از تکالیف و فرایندهای مالیاتی است.',
      choices: [
        _Choice('آموزش هدفمند و انتشار راهنمای روشن', -4, 9, 10, 4,
            'آموزش مستمر، تمکین داوطلبانه را تقویت کرد.'),
        _Choice('تمرکز صرف بر جرایم و برخورد', 8, -8, -4, 3,
            'وصول کوتاه‌مدت افزایش یافت اما پیشگیری از خطا تضعیف شد.'),
        _Choice('عدم اقدام تا زمان بروز تخلف', 0, -3, -8, -2,
            'فرصت پیشگیری و اصلاح رفتار مؤدی از دست رفت.'),
      ],
    ),
  ];

  int treasury = 100; // Operational collection capacity points.
  int trust = 60;
  int compliance = 55;
  int prosperity = 50;
  int turn = 1;
  int resolvedCases = 0;
  int eventsResolved = 0;
  int buildings = 0;
  int selectedCase = 0;
  bool caseOpen = false;
  bool auditWorkflowOpen = false;
  int auditWorkflowStage = 0;
  int auditWorkflowScore = 0;
  bool auditWorksheetOpen = false;
  bool practicalCaseOpen = false;
  final _salesDifferenceController = TextEditingController();
  final _purchaseDifferenceController = TextEditingController();
  String? practicalCaseFeedback;
  bool practicalCaseSolved = false;
  bool taxAdjustmentCaseOpen = false;
  bool taxAdjustmentCaseSolved = false;
  final _addBackController = TextEditingController();
  final _exemptIncomeController = TextEditingController();
  final _taxableIncomeController = TextEditingController();
  String? taxAdjustmentFeedback;
  bool forensicAuditCaseOpen = false;
  bool forensicAuditCaseSolved = false;
  final _unexplainedDepositController = TextEditingController();
  final _closingReceivableController = TextEditingController();
  final _personalExpenseController = TextEditingController();
  final _forensicTaxableIncomeController = TextEditingController();
  String? forensicAuditFeedback;
  bool complexAuditCaseOpen = false;
  bool complexAuditCaseSolved = false;
  final _complexSalesGapController = TextEditingController();
  final _complexCogsGapController = TextEditingController();
  final _complexRelatedPartyRiskController = TextEditingController();
  final _complexNoEInvoiceCostController = TextEditingController();
  String? _complexInvoiceAction;
  String? _complexExpenseAction;
  String? _complexRelatedAction;
  String? complexAuditFeedback;
  bool documentAuditOpen = false;
  bool documentAuditSolved = false;
  final Set<String> _reviewedAuditDocuments = <String>{};
  String? _documentFinding;
  String? _documentConclusion;
  String? _documentReportBasis;
  String? documentAuditFeedback;
  bool objectionCaseOpen = false;
  bool objectionCaseSolved = false;
  final Set<String> _reviewedObjectionDocuments = <String>{};
  String? _objectionDeadlineDecision;
  String? _objectionEvidenceDecision;
  String? _objectionAdjustmentDecision;
  String? objectionFeedback;
  bool taxBoardCaseOpen = false;
  bool taxBoardCaseSolved = false;
  final Set<String> _reviewedBoardEvidence = <String>{};
  String? _boardTaxOfficeArgument;
  String? _boardTaxpayerArgument;
  String? _boardFinding;
  String? taxBoardFeedback;
  bool councilReviewOpen = false;
  bool councilReviewSolved = false;
  final Set<String> _reviewedCouncilDocuments = <String>{};
  String? _councilDeadline;
  String? _councilGround;
  String? _councilScope;
  String? councilReviewFeedback;
  bool exceptionalReviewOpen = false;
  bool taxCrimeCaseOpen = false;
  bool relatedPartyCaseOpen = false;
  bool lossCompanyCaseOpen = false;
  bool lossCompanyCaseSolved = false;
  final Set<String> _reviewedLossCompanyDocuments = <String>{};
  String? _lossCompanySales, _lossCompanyCogs, _lossCompanyExpenses, _lossCompanyDepreciation, _lossCompanyConclusion;
  String? lossCompanyFeedback;
  bool invoiceNetworkCaseOpen = false;
  bool invoiceNetworkCaseSolved = false;
  final Set<String> _reviewedInvoiceNetworkDocuments = <String>{};
  String? _invoiceNetworkChain, _invoiceNetworkPayment, _invoiceNetworkConclusion, _invoiceNetworkInventory, _invoiceNetworkSettlement, _invoiceNetworkPricing, _invoiceNetworkDuplicates, _invoiceNetworkStock, _invoiceNetworkCost, _invoiceNetworkCapacity;
  String? invoiceNetworkFeedback;
  bool vatAuditCaseOpen = false;
  bool vatAuditCaseSolved = false;
  final Set<String> _reviewedVatDocuments = <String>{};
  String? _vatSales, _vatReturns, _vatPurchases, _vatConclusion;
  String? vatAuditFeedback;
  bool payrollAuditCaseOpen = false;
  bool payrollAuditCaseSolved = false;
  final Set<String> _reviewedPayrollDocuments = <String>{};
  String? _payrollBase, _payrollTax, _payrollDuty, _payrollConclusion, _payrollExemptions, _payrollOtherExemptions, _payrollEmployerCosts, _payrollReconciliation, _payrollPaymentTracing, _payrollNumericReconciliation, _payrollRelatedAccounts, _payrollBankReconciliation, _payrollAffiliateGateway;
  String? payrollAuditFeedback;
  bool contractorTaxCaseOpen = false;
  bool contractorTaxCaseSolved = false;
  final Set<String> _reviewedContractorDocuments = <String>{};
  String? _contractorClassification, _contractorWithholding, _contractorCompliance;
  String? contractorTaxFeedback;
  bool rentalTaxCaseOpen = false;
  bool rentalTaxCaseSolved = false;
  final Set<String> _reviewedRentalDocuments = <String>{};
  String? _rentalBase, _rentalTax, _rentalDuty, _rentalConclusion;
  String? rentalTaxFeedback;
  bool vatChainCaseOpen = false;
  bool vatChainCaseSolved = false;
  final Set<String> _reviewedVatChainDocs = <String>{};
  String? _vatCreditDecision, _vatReturnDecision, _vatVoidDecision, _vatNetDecision;
  String? vatChainFeedback;
  bool longTermContractAuditOpen = false;
  bool longTermContractAuditSolved = false;
  final Set<String> _reviewedLongTermDocs = <String>{};
  String? _ltProgress, _ltAdvance, _ltRetention, _ltAdjustment, _ltVat;
  String? longTermContractFeedback;
  bool internationalAuditOpen = false;
  bool internationalAuditSolved = false;
  final Set<String> _reviewedInternationalDocs = <String>{};
  String? _internationalFx, _internationalRevenue, _internationalExpenses, _internationalImports, _internationalSystem;
  String? internationalAuditFeedback;
  bool holdingAuditOpen = false;
  bool holdingAuditSolved = false;
  final Set<String> _reviewedHoldingDocs = <String>{};
  String? _holdingDividend, _holdingLoans, _holdingBalances, _holdingIncome, _holdingCompliance;
  String? holdingAuditFeedback;
  bool healthcareAuditOpen = false;
  bool healthcareAuditSolved = false;
  final Set<String> _reviewedHealthcareDocs = <String>{};
  String? _healthcareRevenue, _healthcareVat, _healthcareDoctors, _healthcareCosts, _healthcareInvoices;
  String? healthcareAuditFeedback;
  bool telecomAuditOpen = false;
  bool telecomAuditSolved = false;
  final Set<String> _reviewedTelecomDocs = <String>{};
  String? _telecomRevenue, _telecomInterconnect, _telecomVat, _telecomCosts, _telecomInvoices;
  String? telecomAuditFeedback;
  bool digitalAuditOpen = false;
  bool digitalAuditSolved = false;
  final Set<String> _reviewedDigitalDocs = <String>{};
  String? _digitalRevenue, _digitalGateway, _digitalVat, _digitalCosts, _digitalInvoices;
  String? digitalAuditFeedback;
  bool exportAuditOpen = false;
  bool exportAuditSolved = false;
  final Set<String> _reviewedExportDocs = <String>{};
  String? _exportGoods, _exportRate, _exportVat, _exportCurrency, _exportImport;
  String? exportAuditFeedback;
  bool constructionAuditOpen = false;
  bool constructionAuditSolved = false;
  final Set<String> _reviewedConstructionDocs = <String>{};
  String? _constructionSales, _constructionCost, _constructionPartner, _constructionVat, _constructionTransfer;
  String? constructionAuditFeedback;
  bool pharmaAuditOpen = false;
  bool pharmaAuditSolved = false;
  final Set<String> _reviewedPharmaDocs = <String>{};
  String? _pharmaSales, _pharmaVat, _pharmaInventory, _pharmaMarketing, _pharmaDistribution;
  String? pharmaAuditFeedback;
  bool logisticsAuditOpen = false;
  bool logisticsAuditSolved = false;
  final Set<String> _reviewedLogisticsDocs = <String>{};
  String? _logisticsRevenue, _logisticsVat, _logisticsCosts, _logisticsSubcontract, _logisticsReconcile;
  String? logisticsAuditFeedback;
  bool listedCompanyAuditOpen = false;
  bool listedCompanyAuditSolved = false;
  final Set<String> _reviewedListedCompanyDocs = <String>{};
  String? _listedAcceptance, _listedTransfer, _listedCapital, _listedDividend, _listedReconcile;
  String? listedCompanyAuditFeedback;
  bool insuranceAuditCaseOpen = false;
  bool insuranceAuditSolved = false;
  final Set<String> _reviewedInsuranceAuditDocs = <String>{};
  String? _insPremium, _insReinsurance, _insClaims, _insReserve, _insTax;
  String? insuranceAuditFeedback;
  bool bankAuditCaseOpen = false;
  bool bankAuditSolved = false;
  final Set<String> _reviewedBankAuditDocs = <String>{};
  String? _bankIncome, _bankFees, _bankReserve, _bankRelated, _bankTax;
  String? bankAuditFeedback;
  bool leasingAuditCaseOpen = false, leasingAuditSolved = false;
  bool petrochemicalAuditOpen = false, petrochemicalAuditSolved = false;
  final Set<String> _reviewedPetrochemicalDocs = <String>{};
  String? _petroFeedstock, _petroYield, _petroExport, _petroFx, _petroRepairs;
  String? petrochemicalAuditFeedback;
  final Set<String> _reviewedLeasingDocs = <String>{};
  String? _leasingPrincipal, _leasingInterest, _leasingSettlement, _leasingAsset, _leasingVat;
  String? leasingAuditFeedback;
  bool contractorProgressAuditOpen = false;
  bool contractorProgressAuditSolved = false;
  final Set<String> _reviewedContractorProgressDocs = <String>{};
  String? _cpContract, _cpProgress, _cpVat, _cpAdvance, _cpIncome;
  String? contractorProgressFeedback;
  bool knowledgeBasedAuditCaseOpen = false;
  bool knowledgeBasedAuditCaseSolved = false;
  final Set<String> _reviewedKnowledgeBasedDocs = <String>{};
  String? _kbCertificate, _kbRevenueSplit, _kbExpenses, _kbRAndD, _kbTaxBenefit;
  String? knowledgeBasedAuditFeedback;
  bool manufacturingAuditCaseOpen = false;
  bool manufacturingAuditCaseSolved = false;
  final Set<String> _reviewedManufacturingDocs = <String>{};
  String? _manufacturingMaterial, _manufacturingCost, _manufacturingInventory, _manufacturingScrap, _manufacturingSales;
  String? manufacturingAuditFeedback;
  bool importAuditCaseOpen = false;
  bool importAuditCaseSolved = false;
  final Set<String> _reviewedImportAuditDocs = <String>{};
  String? _importCustomsBase, _importVatCredit, _importInventory, _importSalesMatch, _importTaxTreatment;
  String? importAuditFeedback;
  bool governmentContractCaseOpen = false;
  bool governmentContractCaseSolved = false;
  final Set<String> _reviewedGovernmentContractDocs = <String>{};
  String? _governmentVatTiming, _governmentEmployerDuty, _governmentPaymentReconcile, _governmentCredit, _governmentTaxTreatment;
  String? governmentContractFeedback;
  bool shellCompanyCaseOpen = false;
  bool shellCompanyCaseSolved = false;
  final Set<String> _reviewedShellDocs = <String>{};
  String? _shellReality, _shellEvidence, _shellTax, _shellReferral;
  String? shellCompanyFeedback;
  bool relatedPartyCaseSolved = false;
  final Set<String> _reviewedRelatedPartyDocuments = <String>{};
  String? _relatedPartyExpense, _relatedPartyAllocation, _relatedPartySales, _relatedPartyAction;
  String? relatedPartyFeedback;
  bool taxCrimeCaseSolved = false;
  final Set<String> _reviewedCrimeDocuments = <String>{};
  String? _crimeFacts, _crimeClassification, _crimeAction;
  String? taxCrimeFeedback;
  bool exceptionalReviewSolved = false;
  final Set<String> _reviewedExceptionalDocuments = <String>{};
  String? _exceptionalFinality, _exceptionalEvidence, _exceptionalAction;
  String? exceptionalReviewFeedback;
  String? lastAuditReport;
  final _findingController = TextEditingController();
  final _evidenceController = TextEditingController();
  final _discrepancyController = TextEditingController();
  final _legalBasisController = TextEditingController();
  final _proposedActionController = TextEditingController();
  String? feedback;
  final Set<String> builtDistricts = <String>{};
  SharedPreferences? _preferences;
  bool _restoring = true;

  @override
  void dispose() {
    _findingController.dispose();
    _evidenceController.dispose();
    _discrepancyController.dispose();
    _legalBasisController.dispose();
    _proposedActionController.dispose();
    _salesDifferenceController.dispose();
    _purchaseDifferenceController.dispose();
    _addBackController.dispose();
    _exemptIncomeController.dispose();
    _taxableIncomeController.dispose();
    _unexplainedDepositController.dispose();
    _closingReceivableController.dispose();
    _personalExpenseController.dispose();
    _forensicTaxableIncomeController.dispose();
    _complexSalesGapController.dispose();
    _complexCogsGapController.dispose();
    _complexRelatedPartyRiskController.dispose();
    _complexNoEInvoiceCostController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _restoreProgress();
  }

  Future<void> _restoreProgress() async {
    try {
      _preferences = widget.preferences ?? await SharedPreferences.getInstance();
      final raw = _preferences!.getString(_progressStorageKey);
      if (raw != null) {
        final data = jsonDecode(raw) as Map<String, dynamic>;
        treasury = ((data['collection'] ?? data['treasury']) as num?)?.toInt() ?? treasury;
        trust = ((data['serviceQuality'] ?? data['trust']) as num?)?.toInt() ?? trust;
        compliance = (data['compliance'] as num?)?.toInt() ?? compliance;
        prosperity = ((data['accuracy'] ?? data['prosperity']) as num?)?.toInt() ?? prosperity;
        turn = max(1, (data['turn'] as num?)?.toInt() ?? turn);
        resolvedCases = (data['resolvedCases'] as num?)?.toInt() ?? 0;
        eventsResolved = (data['eventsResolved'] as num?)?.toInt() ?? 0;
        lastAuditReport = data['lastAuditReport'] as String?;
        _caseProgress
          ..clear()
          ..addAll(_decodeCaseProgress(data['caseProgress']));
        builtDistricts
          ..clear()
          ..addAll(((data['units'] ?? data['builtDistricts']) as List? ?? const [])
              .whereType<String>()
              .map((name) => switch (name) {
                    'مرکز آموزش' => 'واحد آموزش و پاسخگویی',
                    'بازار شفاف' => 'واحد پایش صورتحساب‌ها',
                    'ناوگان شهری' => 'گروه رسیدگی تخصصی',
                    _ => name,
                  }));
        buildings = builtDistricts.length;
        _clampStats();
      }
    } catch (error) {
      // Keep the game playable and leave a diagnostic without logging user data.
      debugPrint('Tax audit progress restore failed: ${error.runtimeType}');
    } finally {
      if (mounted) setState(() => _restoring = false);
    }
  }

  Future<void> _persistProgress() async {
    try {
      final prefs = _preferences ??= widget.preferences ??
          await SharedPreferences.getInstance();
      await prefs.setString(_progressStorageKey, jsonEncode(_progressPayload()));
    } catch (_) {
      // Local storage is best-effort; play remains available offline.
    }
  }

  Map<String, dynamic> _progressPayload() => {
        'collection': treasury,
        'serviceQuality': trust,
        'compliance': compliance,
        'accuracy': prosperity,
        'turn': turn,
        'resolvedCases': resolvedCases,
        'eventsResolved': eventsResolved,
        'units': builtDistricts.toList(),
        'lastAuditReport': lastAuditReport,
        'caseProgress': _caseProgress,
      };

  bool _hasMeaningfulProgress(Map<String, dynamic> data) {
    final cases = data['caseProgress'];
    return (cases is Map && cases.isNotEmpty) ||
        ((data['turn'] as num?)?.toInt() ?? 1) > 1 ||
        ((data['resolvedCases'] as num?)?.toInt() ?? 0) > 0 ||
        (data['lastAuditReport'] is String &&
            (data['lastAuditReport'] as String).isNotEmpty);
  }

  Future<void> _applyCloudProgress(Map<String, dynamic> data) async {
    treasury = ((data['collection'] ?? data['treasury']) as num?)?.toInt() ?? treasury;
    trust = ((data['serviceQuality'] ?? data['trust']) as num?)?.toInt() ?? trust;
    compliance = (data['compliance'] as num?)?.toInt() ?? compliance;
    prosperity = ((data['accuracy'] ?? data['prosperity']) as num?)?.toInt() ?? prosperity;
    turn = max(1, (data['turn'] as num?)?.toInt() ?? turn);
    resolvedCases = (data['resolvedCases'] as num?)?.toInt() ?? 0;
    eventsResolved = (data['eventsResolved'] as num?)?.toInt() ?? 0;
    lastAuditReport = data['lastAuditReport'] as String?;
    _caseProgress
      ..clear()
      ..addAll(_decodeCaseProgress(data['caseProgress']));
    builtDistricts
      ..clear()
      ..addAll(((data['units'] ?? data['builtDistricts']) as List? ?? const [])
          .whereType<String>()
          .map((name) => switch (name) {
            'مرکز آموزش' => 'واحد آموزش و پاسخگویی',
            'بازار شفاف' => 'واحد پایش صورتحساب‌ها',
            'ناوگان شهری' => 'گروه رسیدگی تخصصی',
            _ => name,
          }));
    buildings = builtDistricts.length;
    _clampStats();
    await _persistProgress();
    if (mounted) setState(() {});
  }

  Future<void> _syncCloudProgress() async {
    final fetch = widget.fetchCloudProgress;
    final save = widget.saveCloudProgress;
    if (fetch == null || save == null || _syncingCloud) return;
    setState(() => _syncingCloud = true);
    // Keep the immutable snapshot in scope for both the main request and
    // revision-conflict recovery in the catch block.
    final localSnapshot = jsonDecode(jsonEncode(_progressPayload()))
        as Map<String, dynamic>;
    try {
      final response = await fetch();
      if (!mounted) return;
      if (response is! Map || response['payload'] is! Map) {
        throw const FormatException('پاسخ پیشرفت ابری معتبر نیست.');
      }
      final cloud = Map<String, dynamic>.from(response['payload'] as Map);
      final revision = (response['revision'] as num?)?.toInt();
      if (revision == null || revision < 1) {
        throw const FormatException('نسخه پیشرفت ابری معتبر نیست.');
      }
      _cloudRevision = revision;
      final hasLocal = _hasMeaningfulProgress(localSnapshot);
      final hasCloud = _hasMeaningfulProgress(cloud);
      if (!hasCloud && hasLocal) {
        if (jsonEncode(_progressPayload()) != jsonEncode(localSnapshot)) {
          throw StateError('پیشرفت دستگاه هنگام همگام‌سازی تغییر کرد؛ دوباره تلاش کن.');
        }
        final saved = await save(_cloudRevision, localSnapshot);
        _cloudRevision = (saved['revision'] as num).toInt();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('پیشرفت این دستگاه در حساب ابری ذخیره شد.')),
          );
        }
      } else if (hasCloud && !hasLocal) {
        if (jsonEncode(_progressPayload()) != jsonEncode(localSnapshot)) {
          throw StateError('پیشرفت دستگاه هنگام دریافت نسخه ابری تغییر کرد؛ دوباره تلاش کن.');
        }
        await _applyCloudProgress(cloud);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('پیشرفت حساب ابری روی این دستگاه بازیابی شد.')),
          );
        }
      } else if (hasCloud && hasLocal) {
        if (jsonEncode(localSnapshot) == jsonEncode(cloud)) {
          if (mounted) ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('پیشرفت دستگاه و حساب ابری یکسان است.')),
          );
        } else {
          final choice = await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('تعارض پیشرفت بازی'),
              content: const Text(
                'هم روی این دستگاه و هم در حساب ابری پیشرفت وجود دارد. کدام نسخه حفظ شود؟ نسخه دیگر بازنویسی خواهد شد.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('نسخه ابری'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('نسخه این دستگاه'),
                ),
              ],
            ),
          );
          if (!mounted) return;
          if (jsonEncode(_progressPayload()) != jsonEncode(localSnapshot)) {
            throw StateError('پیشرفت دستگاه هنگام انتخاب نسخه تغییر کرد؛ دوباره همگام‌سازی کن.');
          }
          if (choice == true) {
            final saved = await save(_cloudRevision, localSnapshot);
            _cloudRevision = (saved['revision'] as num).toInt();
          } else if (choice == false) {
            await _applyCloudProgress(cloud);
          }
        }
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('هنوز پیشرفتی برای همگام‌سازی وجود ندارد.')),
        );
      }
    } catch (error) {
      if (_cloudHttpStatus(error) == 409) {
        try {
          await _resolveCloudRevisionConflict(
            fetch: fetch,
            save: save,
            localSnapshot: localSnapshot,
          );
        } catch (conflictError) {
          if (mounted) ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('حل تعارض همگام‌سازی انجام نشد: $conflictError')),
          );
        }
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('همگام‌سازی انجام نشد: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _syncingCloud = false);
    }
  }

  int? _cloudHttpStatus(Object error) {
    try {
      return (error as dynamic).statusCode as int?;
    } catch (_) {
      return null;
    }
  }

  Future<void> _resolveCloudRevisionConflict({
    required Future<dynamic> Function() fetch,
    required Future<dynamic> Function(int revision, Map<String, dynamic> payload) save,
    required Map<String, dynamic> localSnapshot,
  }) async {
    final response = await fetch();
    if (!mounted) return;
    if (response is! Map || response['payload'] is! Map) {
      throw const FormatException('پاسخ تازه سرور معتبر نیست.');
    }
    final cloud = Map<String, dynamic>.from(response['payload'] as Map);
    final revision = (response['revision'] as num?)?.toInt();
    if (revision == null || revision < 1) {
      throw const FormatException('نسخه تازه سرور معتبر نیست.');
    }
    if (jsonEncode(_progressPayload()) != jsonEncode(localSnapshot)) {
      throw StateError('پیشرفت دستگاه تغییر کرده است؛ برای جلوگیری از حذف اطلاعات، دوباره همگام‌سازی کن.');
    }
    final choice = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تعارض نسخه ابری'),
        content: const Text(
          'پیشرفت حساب در دستگاه دیگری تغییر کرده است. نسخه تازه سرور را بازیابی می‌کنی یا نسخه همین دستگاه را جایگزین می‌کنی؟',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('نسخه تازه ابری'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('نسخه این دستگاه'),
          ),
        ],
      ),
    );
    if (!mounted || choice == null) return;
    if (jsonEncode(_progressPayload()) != jsonEncode(localSnapshot)) {
      throw StateError('پیشرفت دستگاه هنگام انتخاب تغییر کرد؛ دوباره تلاش کن.');
    }
    _cloudRevision = revision;
    if (choice) {
      final saved = await save(revision, localSnapshot);
      _cloudRevision = (saved['revision'] as num).toInt();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('نسخه این دستگاه پس از تأیید تعارض در ابر ذخیره شد.')),
      );
    } else {
      await _applyCloudProgress(cloud);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('آخرین نسخه ابری بازیابی شد.')),
      );
    }
  }

  bool get eventPending => resolvedCases >= 3 && eventsResolved < resolvedCases ~/ 3;
  int get selectedEvent => eventsResolved % _events.length;


  List<MapEntry<String, int>> get rivalCities => [
    MapEntry('اداره شمال', 70 + min(turn ~/ 3, 8)),
    MapEntry('اداره مرکزی', 62 + min(turn ~/ 2, 10)),
    MapEntry('اداره جنوب', 57 + min(turn ~/ 2, 12)),
  ];

  int get cityRank =>
      1 + rivalCities.where((rival) => rival.value > cityScore).length;

  Widget _cityCompetition() {
    final standings = [
      ...rivalCities,
      MapEntry('اداره من', cityScore),
    ]..sort((a, b) => b.value.compareTo(a.value));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('رقابت ادارات مالیاتی',
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
          const SizedBox(height: 4),
          const Text('ادارات رقیب شبیه‌سازی‌شده‌اند؛ این رتبه‌بندی آنلاین و سراسری نیست.',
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
                      fontWeight: standings[i].key == 'اداره من'
                          ? FontWeight.w900 : FontWeight.normal,
                    ))),
                Text('${standings[i].value}',
                    style: const TextStyle(fontWeight: FontWeight.w900)),
              ]),
            ),
          const Divider(),
          Text('جایگاه اداره تو: رتبه $cityRank از ۴',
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
      if (_cases[selectedCase].lesson != null) {
        feedback = '${choice.feedback}\n\nنکته آموزشی: ${_cases[selectedCase].lesson}';
      }
    });
    _persistProgress();
  }


  static const _auditStages = <_AuditStage>[
    _AuditStage(
      title: 'مرحله اول: انتخاب پرونده',
      question: 'برای کنترل صحت اسناد اظهارشده در سامانه مؤدیان، کدام مؤدیان در دامنه انتخاب مقرر قرار می‌گیرند؟',
      options: [
        'انتخاب تصادفی حداکثر ۲/۵ درصد از مؤدیان عضو سامانه که اظهارنامه عملکرد را در موعد تسلیم کرده‌اند',
        'انتخاب همه مؤدیان عضو سامانه بدون محدودیت',
        'انتخاب صرفاً مؤدیانی که اظهارنامه نداده‌اند',
      ],
      correct: 0,
      source: 'قانون پایانه‌های فروشگاهی و سامانه مؤدیان، ماده ۱۹ و تبصره ۱',
      lesson: 'حکم ماده ۱۹ درباره قبول اظهارنامه‌های واجد شرایط پس از راستی‌آزمایی اطلاعات است؛ تبصره ۱ امکان انتخاب تصادفی حداکثر ۲/۵ درصد مؤدیان عضو سامانه را برای حصول اطمینان از صحت اسناد پیش‌بینی می‌کند.',
    ),
    _AuditStage(
      title: 'مرحله دوم: ابلاغ مراجعه',
      question: 'پس از انتخاب مؤدی، تاریخ مراجعه برای بررسی دفاتر و اسناد درخواستی چگونه باید تعیین و اعلام شود؟',
      options: [
        'تاریخ مراجعه حسب مورد با رعایت آیین‌نامه ماده ۲۱۹ به مؤدی ابلاغ شود',
        'بدون ابلاغ قبلی به محل مراجعه شود',
        'صرفاً تلفنی و بدون ثبت، زمان مراجعه اعلام شود',
      ],
      correct: 0,
      source: 'دستورالعمل اجرایی قانون پایانه‌های فروشگاهی، ماده ۳',
      lesson: 'ماده ۳ دستورالعمل، ابلاغ تاریخ مراجعه برای بررسی دفاتر و اسناد و مدارک درخواستی را با رعایت آیین‌نامه اجرایی ماده ۲۱۹ قانون مالیات‌های مستقیم مقرر کرده است.',
    ),
    _AuditStage(
      title: 'مرحله سوم: تطبیق اسناد',
      question: 'در رسیدگی موضوع این دستورالعمل، کدام تطبیق باید انجام شود؟',
      options: [
        'انطباق دفاتر و اسناد سال مراجعه با سال مورد رسیدگی و اطلاعات کارپوشه',
        'بررسی فقط مانده حساب بانکی روز مراجعه',
        'مقایسه اسناد سال جاری با یک سال انتخابی بدون ارتباط با پرونده',
      ],
      correct: 0,
      source: 'دستورالعمل اجرایی قانون پایانه‌های فروشگاهی، ماده ۴',
      lesson: 'ماده ۴ انطباق و رسیدگی دفاتر و اسناد سال مراجعه و سال مورد رسیدگی را مقرر کرده است. تبصره آن، در صورت نبود مغایرت میان دفاتر، اسناد و کارپوشه و تنظیم قانونی اظهارنامه، تنظیم گزارش انطباق و تأیید اظهارنامه را پیش‌بینی می‌کند.',
    ),
    _AuditStage(
      title: 'مرحله چهارم: جمع‌بندی و گزارش',
      question: 'اگر مغایرتی وجود نداشته باشد و اظهارنامه نیز در چارچوب قانون تنظیم شده باشد، اقدام مناسب چیست؟',
      options: [
        'تنظیم گزارش انطباق و تأیید اظهارنامه؛ در غیر این صورت اقدام طبق مقررات',
        'صدور برگ تشخیص افزایشی در همه پرونده‌ها',
        'مختومه‌کردن بدون گزارش و ثبت نتیجه',
      ],
      correct: 0,
      source: 'دستورالعمل اجرایی قانون پایانه‌های فروشگاهی، ماده ۴ و تبصره آن',
      lesson: 'نتیجه رسیدگی باید مستند شود. در فرض احراز انطباق و رعایت مقررات، گزارش انطباق و تأیید اظهارنامه تنظیم می‌شود؛ در غیر این صورت، اقدام بعدی باید مطابق مقررات مربوط باشد.',
    ),
  ];

  void _openAuditWorkflow() {
    _markCaseStarted('city-open-audit-workflow');
    setState(() {
      auditWorkflowOpen = true;
      auditWorkflowStage = 0;
      auditWorkflowScore = 0;
      caseOpen = false;
      feedback = null;
    });
  }

  void _answerAuditStage(int option) {
    final stage = _auditStages[auditWorkflowStage];
    final correct = option == stage.correct;
    setState(() {
      if (correct) auditWorkflowScore += 10;
      feedback = correct
          ? 'پاسخ درست بود. نکته آموزشی: ${stage.lesson}'
          : 'این انتخاب با مستند این مرحله منطبق نیست. نکته آموزشی: ${stage.lesson}';
      if (auditWorkflowStage == _auditStages.length - 1) {
        auditWorkflowOpen = false;
        treasury = max(0, treasury + auditWorkflowScore).toInt();
        prosperity += auditWorkflowScore ~/ 2;
        _clampStats();
        resolvedCases++;
        turn++;
        feedback = 'مسیر رسیدگی تکمیل شد؛ امتیاز آموزشی: $auditWorkflowScore از ۴۰.\n\n$feedback';
      } else {
        auditWorkflowStage++;
      }
    });
    _persistProgress();
  }

  Widget _auditWorkflowPanel() {
    final stage = _auditStages[auditWorkflowStage];
    return Card(
      key: const ValueKey('city-audit-workflow'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const Icon(Icons.fact_check_rounded, color: gold),
            const SizedBox(width: 8),
            Expanded(child: Text('شبیه‌ساز مسیر رسیدگی | مرحله ${auditWorkflowStage + 1} از ${_auditStages.length}',
              style: const TextStyle(fontWeight: FontWeight.w900))),
          ]),
          const SizedBox(height: 8),
          LinearProgressIndicator(value: (auditWorkflowStage + 1) / _auditStages.length),
          const SizedBox(height: 10),
          Text(stage.title, style: const TextStyle(color: gold, fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          Text(stage.question, style: const TextStyle(height: 1.8)),
          const SizedBox(height: 8),
          for (var i = 0; i < stage.options.length; i++)
            Padding(
              padding: const EdgeInsets.only(top: 7),
              child: OutlinedButton(
                key: ValueKey('city-audit-stage-$auditWorkflowStage-option-$i'),
                onPressed: () => _answerAuditStage(i),
                style: OutlinedButton.styleFrom(alignment: Alignment.centerRight, padding: const EdgeInsets.all(12)),
                child: Text(stage.options[i], textAlign: TextAlign.right),
              ),
            ),
          const SizedBox(height: 8),
          Text('مستند این مرحله: ${stage.source}', style: const TextStyle(color: gold, fontSize: 11, height: 1.7)),
        ]),
      ),
    );
  }







  void _openTaxCrimeCase() {
    _markCaseStarted('city-open-tax-crime-case');
    setState(() {
      taxCrimeCaseOpen = true;
      taxCrimeCaseSolved = false;
      exceptionalReviewOpen = false; councilReviewOpen = false;
      taxBoardCaseOpen = false; objectionCaseOpen = false;
      documentAuditOpen = false; complexAuditCaseOpen = false;
      forensicAuditCaseOpen = false; taxAdjustmentCaseOpen = false;
      practicalCaseOpen = false; auditWorksheetOpen = false;
      auditWorkflowOpen = false; caseOpen = false;
      _reviewedCrimeDocuments.clear();
      _crimeFacts = null; _crimeClassification = null; _crimeAction = null;
      taxCrimeFeedback = null; feedback = null;
    });
  }

  Future<void> _checkTaxCrimeCase() async {
    const facts = 'قرائن مستقل نشان می‌دهد مدیر مالی شرکت دستور ثبت هزینه‌های صوری و حذف بخشی از فروش واقعی را داده؛ اسناد خرید و تحویل با دفاتر ساختگی تطبیق ندارند.';
    const classification = 'در صورت احراز اصالت اسناد و انتساب رفتار، تنظیم و استناد به اسناد خلاف واقع و اختفای فعالیت یا کتمان درآمد می‌تواند با بندهای ۱ و ۲ ماده ۲۷۴ منطبق باشد؛ مغایرت به‌تنهایی اثبات جرم نیست.';
    const action = 'اصل اسناد و زنجیره نگهداری حفظ شود؛ موضوع از مسیر حقوقی و مراجع صالح بررسی و در صورت احراز قرائن کافی، گزارش جرم طبق تبصره ۲ ماده ۲۷۴ از طریق سازمان امور مالیاتی و مراجع قانونی پیگیری شود؛ احراز مجرمیت با مرجع قضایی است.';
    final all = _reviewedCrimeDocuments.length == 6;
    final correct = all && _crimeFacts == facts &&
        _crimeClassification == classification && _crimeAction == action;
    final report = [
      'گزارش آموزشی بررسی ظن جرم مالیاتی | پرونده ۱۴۰۵-۰۳۰ | شرکت داده‌گستر آریا',
      'موضوع: قرائن ثبت هزینه‌های صوری، حذف بخشی از فروش و استفاده از اسناد خلاف واقع.',
      'مدارک بررسی‌شده: دفتر رسمی، دفتر موازی، صورتحساب‌های خرید، رسید انبار، مکاتبات داخلی و تطبیق فروش با گردش بانکی.',
      'تحلیل: در صورت احراز اصالت و انتساب، رفتار می‌تواند مشمول بندهای ۱ و ۲ ماده ۲۷۴ قانون مالیات‌های مستقیم باشد. هر مغایرت یا اشتباه حسابداری به‌تنهایی جرم مالیاتی نیست.',
      'اقدام: حفظ اصل اسناد و مستندات دیجیتال، ثبت منبع و زمان تحصیل، اخذ توضیح، تفکیک مسئولیت اشخاص و ارجاع برای بررسی حقوقی و قضایی در صورت کفایت قرائن.',
      'ماده ۲۷۵: در صورت ارتکاب جرم مالیاتی توسط شخص حقوقی، محرومیت‌های مقرر برای شخص حقوقی قابل اعمال است؛ این امر مانع مسئولیت کیفری شخص حقیقی مرتکب نیست.',
      'ماده ۲۷۶: مسئولیت اشخاص حرفه‌ای مذکور در ماده در صورت معاونت یا عدم گزارش تخلفات طبق حکم ماده بررسی می‌شود.',
      'ماده ۲۷۷: مسئولیت مالیاتی و ضرر و زیان با شرایط مقرر و حکم مرجع صالح قضایی قابل مطالبه است.',
      'تبصره ۲ ماده ۲۷۴: اعلام جرم و اقامه دعوی از طریق سازمان امور مالیاتی کشور و سایر مراجع قانونی انجام می‌شود.',
      'این گزارش صرفاً آموزشی است؛ احراز جرم و مجرمیت در صلاحیت مرجع قضایی است و تشخیص مالیات باید مستقل و مستند انجام شود.',
    ].join('\n');
    setState(() {
      taxCrimeCaseSolved = correct;
      taxCrimeFeedback = correct
        ? 'تحلیل درست است. بین قرائن جرم، تشخیص مالیات و احراز مجرمیت قضایی تفکیک قائل شدی. گزارش ذخیره شد.'
        : 'به سه نکته توجه کن: قرائن باید مستند و قابل انتساب باشند؛ عنوان قانونی باید دقیق انتخاب شود؛ احراز مجرمیت با مرجع قضایی است.';
      if (correct) {
        lastAuditReport = report;
        _recordActiveCaseCompletion(report);
      }
    });
    if (correct) await _persistProgress();
  }

  Widget _taxCrimeCasePanel() {
    const docs = [
      ('دفاتر رسمی شرکت', 'در دفاتر رسمی، بخشی از فروش و هزینه‌ها با اطلاعات بیرونی اختلاف دارد؛ اختلاف به‌تنهایی نتیجه کیفری ندارد.'),
      ('دفتر موازی کشف‌شده', 'در فایل داخلی، فروش نقدی ثبت‌نشده و هزینه‌هایی با شرح مشابه اما طرف معامله متفاوت دیده می‌شود.'),
      ('صورتحساب‌های خرید', 'برخی صورتحساب‌ها از فروشنده‌ای صادر شده‌اند که تحویل کالا را تأیید نمی‌کند؛ اصالت باید مستقلاً بررسی شود.'),
      ('رسیدهای انبار و حمل', 'برای بخشی از خریدهای ثبت‌شده، رسید ورود کالا و مدارک حمل وجود ندارد.'),
      ('مکاتبات داخلی', 'در یک مکاتبه منتسب به مدیر مالی، درباره حذف فروش نقدی و ثبت هزینه فاقد معامله واقعی دستور داده شده؛ انتساب و اصالت باید احراز شود.'),
      ('تطبیق فروش و گردش بانکی', 'واریزهای مرتبط با مشتریان با فروش ثبت‌شده تطبیق کامل ندارد؛ ماهیت هر واریز باید جداگانه بررسی شود.'),
    ];
    const factOptions = [
      'قرائن مستقل نشان می‌دهد مدیر مالی شرکت دستور ثبت هزینه‌های صوری و حذف بخشی از فروش واقعی را داده؛ اسناد خرید و تحویل با دفاتر ساختگی تطبیق ندارند.',
      'فقط یک اختلاف عددی بین اظهارنامه و گردش بانکی وجود دارد و هیچ سند دیگری ارائه نشده است.',
      'اشتباه انتقال یک رقم در ثبت حسابداری شناسایی و با سند اصلاحی همان دوره اصلاح شده است.',
    ];
    const classifications = [
      'در صورت احراز اصالت اسناد و انتساب رفتار، تنظیم و استناد به اسناد خلاف واقع و اختفای فعالیت یا کتمان درآمد می‌تواند با بندهای ۱ و ۲ ماده ۲۷۴ منطبق باشد؛ مغایرت به‌تنهایی اثبات جرم نیست.',
      'هرگونه اختلاف در دفاتر، بدون بررسی علت و انتساب، قطعاً جرم مالیاتی است.',
      'این موضوع صرفاً اختلاف در محاسبه مالیات است و هیچ‌گاه امکان بررسی کیفری ندارد.',
    ];
    const actions = [
      'اصل اسناد و زنجیره نگهداری حفظ شود؛ موضوع از مسیر حقوقی و مراجع صالح بررسی و در صورت احراز قرائن کافی، گزارش جرم طبق تبصره ۲ ماده ۲۷۴ از طریق سازمان امور مالیاتی و مراجع قانونی پیگیری شود؛ احراز مجرمیت با مرجع قضایی است.',
      'ممیز شخصاً مجرمیت مدیرعامل و شرکت را اعلام و مجازات را تعیین کند.',
      'بدون ثبت مستندات، فوراً تمام واریزهای بانکی درآمد مشمول مالیات و دلیل قطعی جرم تلقی شود.',
    ];
    return Card(
      key: const ValueKey('city-tax-crime-case'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('تشخیص جرم مالیاتی | پرونده ۱۴۰۵-۰۳۰',
            style: TextStyle(color: gold, fontWeight: FontWeight.w900, fontSize: 15)),
          const Text('شرکت داده‌گستر آریا؛ نقش تو ارزیابی قرائن، تفکیک اشتباه و تخلف از ظن جرم و تهیه گزارش مستند است. تو مرجع صدور حکم کیفری نیستی.',
            style: TextStyle(fontSize: 11, height: 1.8)),
          const Divider(),
          const Text('شش مدرک را بررسی کن', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          ...docs.asMap().entries.map((e) => CheckboxListTile(
            key: ValueKey('city-crime-document-${e.key}'),
            value: _isCaseDocumentReviewed(_reviewedCrimeDocuments, e.value.$1),
            onChanged: (v) => _setCaseDocumentReviewed(_reviewedCrimeDocuments, e.value.$1, v),
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(e.value.$1, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
            subtitle: Text(e.value.$2, style: const TextStyle(fontSize: 11, height: 1.5)),
          )),
          const Divider(),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-crime-facts'), value: _restoredDecisionValue('city-crime-facts', _crimeFacts), isExpanded: true,
            decoration: const InputDecoration(labelText: '۱) ارزیابی واقعیت‌های پرونده', border: OutlineInputBorder()),
            items: factOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _crimeFacts = v); _saveDecisionAnswer('city-crime-facts', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-crime-classification'), value: _restoredDecisionValue('city-crime-classification', _crimeClassification), isExpanded: true,
            decoration: const InputDecoration(labelText: '۲) عنوان قانونی احتمالی', border: OutlineInputBorder()),
            items: classifications.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _crimeClassification = v); _saveDecisionAnswer('city-crime-classification', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-crime-action'), value: _restoredDecisionValue('city-crime-action', _crimeAction), isExpanded: true,
            decoration: const InputDecoration(labelText: '۳) اقدام حرفه‌ای و قانونی', border: OutlineInputBorder()),
            items: actions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _crimeAction = v); _saveDecisionAnswer('city-crime-action', v); },
            ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const ValueKey('city-check-tax-crime-case'),
            onPressed: _checkTaxCrimeCase,
            icon: const Icon(Icons.gavel_rounded),
            label: const Text('ارزیابی پرونده و تنظیم گزارش'),
          ),
          if (taxCrimeFeedback != null) ...[
            const SizedBox(height: 8),
            Text(taxCrimeFeedback!, style: const TextStyle(height: 1.8, fontWeight: FontWeight.w700)),
          ],
          if (taxCrimeCaseSolved)
            const Text('گزارش آموزشی در بخش آخرین گزارش ذخیره شد.',
              style: TextStyle(color: gold, fontSize: 11)),
          TextButton(
            onPressed: () => setState(() => taxCrimeCaseOpen = false),
            child: const Text('بازگشت به اداره'),
          ),
        ]),
      ),
    );
  }

  void _openRelatedPartyCase() {
    _markCaseStarted('city-open-related-party-case');
    setState(() {
      relatedPartyCaseOpen = true; relatedPartyCaseSolved = false;
      taxCrimeCaseOpen = false; exceptionalReviewOpen = false;
      councilReviewOpen = false; taxBoardCaseOpen = false;
      objectionCaseOpen = false; documentAuditOpen = false;
      complexAuditCaseOpen = false; forensicAuditCaseOpen = false;
      taxAdjustmentCaseOpen = false; practicalCaseOpen = false;
      auditWorksheetOpen = false; auditWorkflowOpen = false; caseOpen = false;
      _reviewedRelatedPartyDocuments.clear();
      _relatedPartyExpense = null; _relatedPartyAllocation = null;
      _relatedPartySales = null; _relatedPartyAction = null;
      relatedPartyFeedback = null; feedback = null;
    });
  }

  Future<void> _checkRelatedPartyCase() async {
    const expense = 'از مبلغ ۶۰۰ میلیون ریال خدمات مدیریت، فقط ۴۵۰ میلیون ریال با گزارش کار، خروجی قابل تحویل و ارتباط با فعالیت شرکت پشتیبانی شده است؛ ۱۵۰ میلیون ریال فاقد مستندات کافی است.';
    const allocation = 'از هزینه انبار مشترک ۳۰۰ میلیون ریالی، با توجه به استفاده مستند ۷۰ درصدی شرکت مادر، ۲۱۰ میلیون ریال به آن قابل انتساب است و ۹۰ میلیون ریال باید به شرکت استفاده‌کننده دیگر تخصیص یابد.';
    const sales = 'فروش بین‌شرکتی ۲٬۰۰۰ میلیون ریالی در دفاتر دو طرف ثبت شده، اما رسید انبار ۱٬۹۰۰ میلیون ریال را نشان می‌دهد؛ اختلاف ۱۰۰ میلیون ریالی نیازمند پیگیری تحویل، برگشت یا اصلاح صورتحساب است و به‌تنهایی اثبات فروش پنهان یا رد کل معامله نیست.';
    const action = 'رابطه وابستگی به‌تنهایی موجب رد هزینه یا اثبات تخلف نیست. قرارداد، انجام واقعی خدمت، اسناد پرداخت، تخصیص منصفانه هزینه مشترک، تحویل کالا و ثبت متقابل دو شرکت بررسی شود؛ تعدیل پیشنهادی شرکت مادر در این فرض ۲۴۰ میلیون ریال است (۱۵۰ + ۹۰)، مشروط به احراز داده‌ها و نبود اسناد تکمیلی.';
    final correct = _reviewedRelatedPartyDocuments.length == 6 &&
      _relatedPartyExpense == expense && _relatedPartyAllocation == allocation &&
      _relatedPartySales == sales && _relatedPartyAction == action;
    final report = [
      'گزارش آموزشی رسیدگی به اشخاص وابسته | پرونده ۱۴۰۵-۰۳۱ | گروه بازرگانی سپهر',
      'خدمات مدیریت: از ۶۰۰ میلیون ریال، مبلغ ۴۵۰ میلیون ریال مستند و مرتبط با فعالیت است؛ ۱۵۰ میلیون ریال فعلاً فاقد پشتوانه کافی است.',
      'انبار مشترک: از ۳۰۰ میلیون ریال، سهم مستند شرکت مادر ۷۰ درصد و معادل ۲۱۰ میلیون ریال است؛ ۹۰ میلیون ریال باید به استفاده‌کننده دیگر تخصیص یابد.',
      'فروش بین‌شرکتی: مبلغ ۲٬۰۰۰ میلیون ریال در دفاتر دو طرف ثبت شده؛ رسید انبار ۱٬۹۰۰ میلیون ریال را نشان می‌دهد. اختلاف ۱۰۰ میلیون ریالی نیازمند بررسی تکمیلی است.',
      'تعدیل پیشنهادی هزینه شرکت مادر در سناریوی حاضر: ۲۴۰ میلیون ریال، متشکل از ۱۵۰ میلیون ریال خدمت فاقد مستند کافی و ۹۰ میلیون ریال هزینه مشترک منتسب به شرکت دیگر.',
      'مبنای حقوقی: ماده ۱۴۷ قانون مالیات‌های مستقیم؛ هزینه باید متعارف، مستند، مربوط به تحصیل درآمد و متعلق به دوره مالی باشد. موارد ماده ۱۴۸ نیز حسب ماهیت هزینه بررسی می‌شود.',
      'ماده ۲۲۹: امکان مراجعه و رسیدگی به دفاتر و اسناد مرتبط. رابطه اشخاص به‌تنهایی دلیل رد هزینه یا اثبات قیمت‌گذاری غیرواقعی نیست.',
      'نتیجه مشروط به اصالت اسناد، پرداخت‌ها، قراردادها، انجام واقعی خدمت، تخصیص مصرف و دریافت اسناد تکمیلی است. گزارش آموزشی است و جایگزین تشخیص مستند پرونده واقعی نیست.',
    ].join('\n');
    setState(() {
      relatedPartyCaseSolved = correct;
      relatedPartyFeedback = correct
        ? 'تحلیل صحیح است. رابطه وابستگی را از معیار پذیرش هزینه و اثبات معامله جدا کردی؛ تعدیل ۲۴۰ میلیون ریالی نیز مستند و مشروط محاسبه شد.'
        : 'اسناد را جداگانه بسنج: انجام خدمت، تخصیص هزینه مشترک، تطبیق معامله دوطرفه و اثر هر مغایرت. صرف وابستگی برای رد هزینه کافی نیست.';
      if (correct) {
        lastAuditReport = report;
        _recordActiveCaseCompletion(report);
      }
    });
    if (correct) await _persistProgress();
  }

  Widget _relatedPartyCasePanel() {
    const docs = [
      ('ساختار مالکیت و مدیران گروه', 'شرکت مادر ۸۰ درصد سهام شرکت خدماتی و ۶۰ درصد شرکت بازرگانی را در اختیار دارد؛ این سند رابطه را نشان می‌دهد، نه صوری بودن معامله را.'),
      ('قرارداد خدمات مدیریت و گزارش کار', 'قرارداد ۶۰۰ میلیون ریالی است؛ گزارش‌های ماهانه و خروجی قابل تحویل فقط ۴۵۰ میلیون ریال را پشتیبانی می‌کنند.'),
      ('صورتحساب و اسناد پرداخت خدمات', 'صورتحساب ۶۰۰ میلیون ریالی و پرداخت بانکی ثبت شده؛ پرداخت به‌تنهایی انجام واقعی تمام خدمات را ثابت نمی‌کند.'),
      ('قرارداد و صورت‌حساب انبار مشترک', 'هزینه انبار ۳۰۰ میلیون ریال است؛ صورت‌جلسه و گزارش متراژ، استفاده ۷۰ درصدی شرکت مادر و ۳۰ درصدی شرکت تابعه را نشان می‌دهد.'),
      ('دفاتر و صورتحساب فروش بین‌شرکتی', 'فروش ۲٬۰۰۰ میلیون ریال در دفاتر فروشنده و خریدار ثبت شده و صورتحساب دو طرف هم‌خوان است.'),
      ('رسید انبار و اسناد حمل', 'رسید انبار ۱٬۹۰۰ میلیون ریال را تأیید می‌کند؛ ۱۰۰ میلیون ریال باید از نظر تحویل بعدی، کسری، برگشت یا اصلاح سند پیگیری شود.'),
    ];
    const expenses = [
      'از مبلغ ۶۰۰ میلیون ریال خدمات مدیریت، فقط ۴۵۰ میلیون ریال با گزارش کار، خروجی قابل تحویل و ارتباط با فعالیت شرکت پشتیبانی شده است؛ ۱۵۰ میلیون ریال فاقد مستندات کافی است.',
      'تمام ۶۰۰ میلیون ریال باید رد شود، چون طرف قرارداد شرکت وابسته است.',
      'تمام ۶۰۰ میلیون ریال بدون بررسی پذیرفته شود، چون وجه پرداخت شده است.',
    ];
    const allocations = [
      'از هزینه انبار مشترک ۳۰۰ میلیون ریالی، با توجه به استفاده مستند ۷۰ درصدی شرکت مادر، ۲۱۰ میلیون ریال به آن قابل انتساب است و ۹۰ میلیون ریال باید به شرکت استفاده‌کننده دیگر تخصیص یابد.',
      'تمام ۳۰۰ میلیون ریال به شرکت مادر تعلق دارد، چون قرارداد به نام اوست؛ میزان استفاده اهمیتی ندارد.',
      'کل ۳۰۰ میلیون ریال غیرقابل قبول است، چون انبار میان دو شرکت مشترک است.',
    ];
    const sales = [
      'فروش بین‌شرکتی ۲٬۰۰۰ میلیون ریالی در دفاتر دو طرف ثبت شده، اما رسید انبار ۱٬۹۰۰ میلیون ریال را نشان می‌دهد؛ اختلاف ۱۰۰ میلیون ریالی نیازمند پیگیری تحویل، برگشت یا اصلاح صورتحساب است و به‌تنهایی اثبات فروش پنهان یا رد کل معامله نیست.',
      'کل معامله ۲٬۰۰۰ میلیون ریالی صوری است و باید بدون بررسی بیشتر رد شود.',
      'اختلاف ۱۰۰ میلیون ریالی حتماً درآمد پنهان فروشنده است و دیگر نیازی به سند نیست.',
    ];
    const actions = [
      'رابطه وابستگی به‌تنهایی موجب رد هزینه یا اثبات تخلف نیست. قرارداد، انجام واقعی خدمت، اسناد پرداخت، تخصیص منصفانه هزینه مشترک، تحویل کالا و ثبت متقابل دو شرکت بررسی شود؛ تعدیل پیشنهادی شرکت مادر در این فرض ۲۴۰ میلیون ریال است (۱۵۰ + ۹۰)، مشروط به احراز داده‌ها و نبود اسناد تکمیلی.',
      'صرف وابستگی شرکت‌ها برای رد همه هزینه‌ها و تلقی کل معاملات به‌عنوان درآمد پنهان کافی است.',
      'بدون تطبیق اسناد دو طرف، کل هزینه‌ها پذیرفته و اختلاف تحویل نادیده گرفته شود.',
    ];
    return Card(
      key: const ValueKey('city-related-party-case'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('رسیدگی به اشخاص وابسته | پرونده ۱۴۰۵-۰۳۱',
            style: TextStyle(color: gold, fontWeight: FontWeight.w900, fontSize: 15)),
          const Text('گروه بازرگانی سپهر؛ ساختار مالکیت، خدمات درون‌گروهی، هزینه انبار مشترک و فروش بین‌شرکتی را بررسی کن. رابطه وابستگی به‌تنهایی دلیل رد هزینه نیست.',
            style: TextStyle(fontSize: 11, height: 1.8)),
          const Divider(),
          const Text('شش مدرک پرونده', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          ...docs.asMap().entries.map((e) => CheckboxListTile(
            key: ValueKey('city-related-document-${e.key}'),
            value: _isCaseDocumentReviewed(_reviewedRelatedPartyDocuments, e.value.$1),
            onChanged: (v) => _setCaseDocumentReviewed(_reviewedRelatedPartyDocuments, e.value.$1, v),
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(e.value.$1, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
            subtitle: Text(e.value.$2, style: const TextStyle(fontSize: 11, height: 1.5)),
          )),
          const Divider(),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-related-expense'), value: _restoredDecisionValue('city-related-expense', _relatedPartyExpense), isExpanded: true,
            decoration: const InputDecoration(labelText: '۱) خدمات مدیریت ۶۰۰ میلیون ریالی', border: OutlineInputBorder()),
            items: expenses.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _relatedPartyExpense = v); _saveDecisionAnswer('city-related-expense', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-related-allocation'), value: _restoredDecisionValue('city-related-allocation', _relatedPartyAllocation), isExpanded: true,
            decoration: const InputDecoration(labelText: '۲) تخصیص هزینه انبار مشترک', border: OutlineInputBorder()),
            items: allocations.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _relatedPartyAllocation = v); _saveDecisionAnswer('city-related-allocation', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-related-sales'), value: _restoredDecisionValue('city-related-sales', _relatedPartySales), isExpanded: true,
            decoration: const InputDecoration(labelText: '۳) اختلاف تحویل فروش بین‌شرکتی', border: OutlineInputBorder()),
            items: sales.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _relatedPartySales = v); _saveDecisionAnswer('city-related-sales', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-related-action'), value: _restoredDecisionValue('city-related-action', _relatedPartyAction), isExpanded: true,
            decoration: const InputDecoration(labelText: '۴) جمع‌بندی و اقدام ممیزی', border: OutlineInputBorder()),
            items: actions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _relatedPartyAction = v); _saveDecisionAnswer('city-related-action', v); },
            ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const ValueKey('city-check-related-party-case'),
            onPressed: _checkRelatedPartyCase,
            icon: const Icon(Icons.account_tree_rounded),
            label: const Text('تطبیق گروه و تنظیم گزارش رسیدگی')),
          if (relatedPartyFeedback != null) ...[
            const SizedBox(height: 8),
            Text(relatedPartyFeedback!, style: const TextStyle(height: 1.8, fontWeight: FontWeight.w700)),
          ],
          if (relatedPartyCaseSolved)
            const Text('گزارش آموزشی در بخش آخرین گزارش ذخیره شد.',
              style: TextStyle(color: gold, fontSize: 11)),
          TextButton(
            onPressed: () => setState(() => relatedPartyCaseOpen = false),
            child: const Text('بازگشت به اداره'),
          ),
        ]),
      ),
    );
  }








  void _openShellCompanyCase() {
    _markCaseStarted('city-open-shell-company-case');
    setState(() {
      shellCompanyCaseOpen = true; shellCompanyCaseSolved = false;
      vatChainCaseOpen = false; rentalTaxCaseOpen = false;
      contractorTaxCaseOpen = false; payrollAuditCaseOpen = false;
      vatAuditCaseOpen = false; invoiceNetworkCaseOpen = false;
      lossCompanyCaseOpen = false; relatedPartyCaseOpen = false;
      taxCrimeCaseOpen = false; exceptionalReviewOpen = false;
      councilReviewOpen = false; taxBoardCaseOpen = false;
      objectionCaseOpen = false; documentAuditOpen = false;
      complexAuditCaseOpen = false; forensicAuditCaseOpen = false;
      taxAdjustmentCaseOpen = false; practicalCaseOpen = false;
      auditWorksheetOpen = false; auditWorkflowOpen = false; caseOpen = false;
      _reviewedShellDocs.clear();
      _shellReality = null; _shellEvidence = null;
      _shellTax = null; _shellReferral = null;
      shellCompanyFeedback = null; feedback = null;
    });
  }

  Future<void> _checkShellCompanyCase() async {
    const reality = 'صرف نشانی مشترک، مدیر مشترک، سرمایه اندک یا نبود انبار مستقل برای اثبات صوری بودن معامله کافی نیست. باید تحویل کالا/خدمت، توان و فعالیت واقعی طرفین، مکاتبات، حمل، موجودی و جریان وجوه با هم سنجیده شوند.';
    const evidence = 'در این پرونده، فقدان تحویل کالا، نبود اسناد حمل و انبار، گردش وجه رفت‌وبرگشتی در همان روز، بازگشت وجه به حساب مرتبط با فروشنده و تأیید کتبی مدیر اسمی مبنی بر عدم اطلاع از معامله، قرائن هم‌افزا هستند؛ اصالت و انتساب هر مدرک باید مستقلاً احراز شود.';
    const tax = 'تا پیش از احراز واقعیت معامله و انتساب اسناد، صرفاً مغایرت‌ها و هزینه/اعتبار مورد اختلاف ثبت می‌شود. در صورت احراز عدم تحقق معامله، آثار مالیاتی آن در رسیدگی عملکرد و ارزش افزوده جداگانه و با رعایت مقررات مربوط تعیین می‌شود؛ مطالبه مالیات جایگزین اثبات جرم نیست.';
    const referral = 'ارجاع کیفری فقط در صورت انطباق رفتار احرازشده با یکی از عناوین ماده ۲۷۴ و وجود ادله کافی انجام می‌شود. گزارش باید رفتار، شخص منتسب‌الیه، اسناد اصیل، رابطه سببیت و مستند قانونی را روشن کند؛ مسئولیت شخص حقوقی مانع مسئولیت شخص حقیقی مرتکب نیست (ماده ۲۷۵).';
    final correct = _reviewedShellDocs.length == 6 &&
      _shellReality == reality && _shellEvidence == evidence &&
      _shellTax == tax && _shellReferral == referral;
    final report = [
      'گزارش آموزشی کشف معاملات غیرواقعی و شرکت صوری | پرونده ۱۴۰۵-۰۳۹',
      'زنجیره فرضی: شرکت بازرگانی سپهر، شرکت واسط راهکار نو و شرکت خریدار پارس.',
      'فاکتورهای ادعایی: ۳٬۰۰۰ میلیون ریال؛ پرداخت بانکی ۳٬۰۰۰ میلیون ریال با گردش برگشتی ۲٬۹۰۰ میلیون ریال در همان روز؛ تحویل کالا و اسناد حمل احراز نشده است.',
      'قرائن: نبود انبار و حمل، گردش وجوه برگشتی، اظهارات مدیر اسمی و فقدان اسناد تحویل. هیچ قرینه منفردی به تنهایی دلیل قطعی صوری بودن نیست.',
      'اقدامات: استعلام اصالت فاکتور و شناسه مالیاتی، ردیابی بانکی با مجوز و از مسیر قانونی، بررسی دفاتر دو طرف، موجودی و حمل، احراز ذی‌نفع واقعی و اخذ توضیح اشخاص مرتبط.',
      'آثار مالیاتی: تعیین جداگانه آثار در مالیات عملکرد و ارزش افزوده پس از احراز واقعیت معامله و مقررات مربوط؛ جلوگیری از پذیرش خودکار هزینه یا اعتبار مورد اختلاف.',
      'ارجاع کیفری: فقط پس از احراز رفتار منطبق با ماده ۲۷۴ و ادله کافی؛ مسئولیت شخص حقوقی و شخص حقیقی مطابق ماده ۲۷۵ بررسی می‌شود.',
      'مبنای آموزشی: مواد ۲۷۴ و ۲۷۵ قانون مالیات‌های مستقیم؛ مواد مربوط به صورتحساب الکترونیکی و سامانه مؤدیان؛ مستندات و اطلاعات قانونی قابل دسترسی.',
      'تذکر: این گزارش تمرینی و غیرقطعی است؛ وجود شرکت واسط، نشانی مشترک یا نقص مدرک به تنهایی جرم یا معامله صوری را اثبات نمی‌کند.',
    ].join('\n');
    setState(() {
      shellCompanyCaseSolved = correct;
      shellCompanyFeedback = correct
        ? 'درست است. قرائن را از دلیل قطعی تفکیک کردی و آثار مالیاتی را از مسئولیت کیفری جدا نگه داشتی. گزارش ذخیره شد.'
        : 'پرونده را با رویکرد مبتنی بر شواهد بررسی کن؛ نشانه خطر را با اثبات معامله صوری یا جرم یکی ندان.';
      if (correct) {
        lastAuditReport = report;
        _recordActiveCaseCompletion(report);
      }
    });
    if (correct) await _persistProgress();
  }

  Widget _shellCompanyCasePanel() {
    const docs = [
      ('صورتحساب‌های الکترونیکی زنجیره', 'دو صورتحساب با شماره مالیاتی و مبلغ مجموع ۳٬۰۰۰ میلیون ریال؛ شناسه مرجع، فروشنده و خریدار را تطبیق بده.'),
      ('گردش وجوه بانکی', 'پرداخت ۳٬۰۰۰ میلیون ریال و برگشت ۲٬۹۰۰ میلیون ریال در همان روز به حساب مرتبط؛ منشأ و ذی‌نفع واقعی را پیگیری کن.'),
      ('اسناد حمل و انبار', 'رسید انبار، بارنامه، حواله خروج و تأیید تحویل برای معامله ادعایی ارائه نشده است.'),
      ('مکاتبات و سفارش خرید', 'سفارش، مذاکره، مکاتبات تحویل و تأیید دریافت کالا را از طرفین مطالبه و اصالت‌سنجی کن.'),
      ('اطلاعات ثبتی و مدیریتی', 'نشانی مشترک، مدیر اسمی مشترک و سرمایه اندک مشاهده شده؛ این موارد به تنهایی اثبات‌کننده صوری بودن نیستند.'),
      ('دفاتر و اظهارات مدیر اسمی', 'هزینه و اعتبار در دفاتر ثبت شده؛ مدیر اسمی کتبی اظهار کرده از معامله اطلاع نداشته است. انتساب و صحت اظهارات بررسی شود.'),
    ];
    const realityOptions = [
      'صرف نشانی مشترک، مدیر مشترک، سرمایه اندک یا نبود انبار مستقل برای اثبات صوری بودن معامله کافی نیست. باید تحویل کالا/خدمت، توان و فعالیت واقعی طرفین، مکاتبات، حمل، موجودی و جریان وجوه با هم سنجیده شوند.',
      'وجود نشانی مشترک یا سرمایه اندک به تنهایی برای قطعی دانستن معامله صوری کافی است.',
      'صدور صورتحساب الکترونیکی به تنهایی تحقق واقعی معامله و تحویل کالا را در همه حالات قطعی می‌کند.',
    ];
    const evidenceOptions = [
      'در این پرونده، فقدان تحویل کالا، نبود اسناد حمل و انبار، گردش وجه رفت‌وبرگشتی در همان روز، بازگشت وجه به حساب مرتبط با فروشنده و تأیید کتبی مدیر اسمی مبنی بر عدم اطلاع از معامله، قرائن هم‌افزا هستند؛ اصالت و انتساب هر مدرک باید مستقلاً احراز شود.',
      'فقط برگشت بخشی از وجه برای اثبات قطعی جرم کافی است و نیازی به بررسی سایر مدارک نیست.',
      'نبود بارنامه به تنهایی ثابت می‌کند که معامله در تمام شرایط غیرواقعی بوده است.',
    ];
    final taxOptions = [
      'تا پیش از احراز واقعیت معامله و انتساب اسناد، صرفاً مغایرت‌ها و هزینه/اعتبار مورد اختلاف ثبت می‌شود. در صورت احراز عدم تحقق معامله، آثار مالیاتی آن در رسیدگی عملکرد و ارزش افزوده جداگانه و با رعایت مقررات مربوط تعیین می‌شود؛ مطالبه مالیات جایگزین اثبات جرم نیست.',
      'بدون رسیدگی به اسناد، تمام هزینه و اعتبار فوراً رد و جرم قطعی اعلام می‌شود.',
      'اگر مالیات عملکرد مطالبه شود، دیگر بررسی ارزش افزوده یا اسناد معامله ضرورتی ندارد.',
    ];
    const referralOptions = [
      'ارجاع کیفری فقط در صورت انطباق رفتار احرازشده با یکی از عناوین ماده ۲۷۴ و وجود ادله کافی انجام می‌شود. گزارش باید رفتار، شخص منتسب‌الیه، اسناد اصیل، رابطه سببیت و مستند قانونی را روشن کند؛ مسئولیت شخص حقوقی مانع مسئولیت شخص حقیقی مرتکب نیست (ماده ۲۷۵).',
      'هر مغایرت مالیاتی باید بدون بررسی ارکان جرم به عنوان جرم ماده ۲۷۴ معرفی شود.',
      'با مسئول شناختن شرکت، مسئولیت احتمالی شخص حقیقی مرتکب منتفی می‌شود.',
    ];
    return Card(
      key: const ValueKey('city-shell-company-case'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('کشف معاملات غیرواقعی و شرکت صوری | پرونده ۱۴۰۵-۰۳۹',
            style: TextStyle(color: gold, fontWeight: FontWeight.w900, fontSize: 15)),
          const Text('زنجیره سه‌شرکتی را بررسی کن؛ قرائن خطر، آثار مالیاتی و مسئولیت کیفری را از هم تفکیک کن.',
            style: TextStyle(fontSize: 11, height: 1.8)),
          const Divider(),
          const Text('سیزده مدرک پرونده را بررسی کن', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          ...docs.asMap().entries.map((e) => CheckboxListTile(
            key: ValueKey('city-shell-document-${e.key}'),
            value: _isCaseDocumentReviewed(_reviewedShellDocs, e.value.$1),
            onChanged: (v) => _setCaseDocumentReviewed(_reviewedShellDocs, e.value.$1, v),
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(e.value.$1, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
            subtitle: Text(e.value.$2, style: const TextStyle(fontSize: 11, height: 1.5)),
          )),
          const Divider(),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-shell-reality'), value: _restoredDecisionValue('city-shell-reality', _shellReality), isExpanded: true,
            decoration: const InputDecoration(labelText: '۱) آیا معامله صوری احراز شده است؟', border: OutlineInputBorder()),
            items: realityOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 6, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _shellReality = v); _saveDecisionAnswer('city-shell-reality', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-shell-evidence'), value: _restoredDecisionValue('city-shell-evidence', _shellEvidence), isExpanded: true,
            decoration: const InputDecoration(labelText: '۲) ارزیابی مجموعه قرائن', border: OutlineInputBorder()),
            items: evidenceOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 6, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _shellEvidence = v); _saveDecisionAnswer('city-shell-evidence', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-shell-tax'), value: _restoredDecisionValue('city-shell-tax', _shellTax), isExpanded: true,
            decoration: const InputDecoration(labelText: '۳) اقدام در رسیدگی مالیاتی', border: OutlineInputBorder()),
            items: taxOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 6, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _shellTax = v); _saveDecisionAnswer('city-shell-tax', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-shell-referral'), value: _restoredDecisionValue('city-shell-referral', _shellReferral), isExpanded: true,
            decoration: const InputDecoration(labelText: '۴) ارجاع احتمالی به مرجع کیفری', border: OutlineInputBorder()),
            items: referralOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 6, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _shellReferral = v); _saveDecisionAnswer('city-shell-referral', v); },
            ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const ValueKey('city-check-shell-company-case'),
            onPressed: _checkShellCompanyCase,
            icon: const Icon(Icons.manage_search_rounded),
            label: const Text('تحلیل زنجیره و تنظیم گزارش مستند')),
          if (shellCompanyFeedback != null) ...[
            const SizedBox(height: 8),
            Text(shellCompanyFeedback!, style: const TextStyle(height: 1.8, fontWeight: FontWeight.w700)),
          ],
          if (shellCompanyCaseSolved)
            const Text('گزارش آموزشی در بخش آخرین گزارش ذخیره شد.',
              style: TextStyle(color: gold, fontSize: 11)),
          TextButton(
            onPressed: () => setState(() => shellCompanyCaseOpen = false),
            child: const Text('بازگشت به اداره'),
          ),
        ]),
      ),
    );
  }



  void _openListedCompanyAuditCase() {
    _markCaseStarted('city-open-listed-company-audit-case');
    setState(() {
      listedCompanyAuditOpen = true; listedCompanyAuditSolved = false;
      insuranceAuditCaseOpen = false; bankAuditCaseOpen = false;
      _reviewedListedCompanyDocs.clear();
      _listedAcceptance = null; _listedTransfer = null; _listedCapital = null;
      _listedDividend = null; _listedReconcile = null;
      listedCompanyAuditFeedback = null; feedback = null;
    });
  }

  Future<void> _checkListedCompanyAuditCase() async {
    const acceptance = 'شرکت سهامی پذیرفته‌شده در بورس داخلی، در فرض پرونده، مشمول بخشودگی معادل ۱۰٪ از مالیات بر درآمد مربوط از سال پذیرش تا زمان حذف از فهرست است؛ اگر در پایان دوره مالی حداقل ۲۵٪ سهام شناور آزاد با تأیید سازمان داشته باشد، بخشودگی دو برابر می‌شود. برای بازار خارج از بورس، مبنا ۵٪ و با شرط شناوری ۲۵٪، دو برابر آن است. این حکم «کسر از مبلغ مالیات» است، نه کاهش نرخ مالیاتی شرکت؛ پذیرش، استمرار حضور و تأیید سهام شناور را مستند کن.';
    const transfer = 'ارزش فروش سهام و حق تقدم منتقل‌شده در بورس/بازار خارج از بورس دارای مجوز ۱۰٬۰۰۰٬۰۰۰ میلیون ریال است. مالیات مقطوع ماده ۱۴۳ مکرر با نرخ نیم درصد ارزش فروش برابر ۵۰٬۰۰۰ میلیون ریال است. این مالیات از انتقال‌دهنده وصول می‌شود؛ کارگزار آن را هنگام انتقال وصول و واریز کرده و ظرف ده روز رسید و فهرست تعداد و مبلغ فروش را برای اداره مالیاتی ارسال می‌کند. آن را با مالیات بر درآمد شرکت ناشر یا مالیات نقل‌وانتقال سهام در شرکت‌های غیر بورسی خلط نکن.';
    const capital = 'اندوخته صرف سهام شرکت پذیرفته‌شده در بورس ۲٬۰۰۰٬۰۰۰ میلیون ریال است. طبق تبصره ۲ ماده ۱۴۳، اندوخته صرف سهام در شرکت سهامی پذیرفته‌شده در بورس مشمول مالیات مقطوع نیم درصد است؛ مبلغ فرضی ۱۰٬۰۰۰ میلیون ریال بوده و شرکت باید تا پایان ماه بعد از تاریخ ثبت افزایش سرمایه آن را پرداخت کند. افزایش سرمایه از محل آورده نقدی، مطالبات حال‌شده یا سود انباشته را با «اندوخته صرف سهام» یکی نگیر؛ مبنا و آثار هرکدام باید جداگانه مستند شود.';
    const dividend = 'سود سهام مصوب ۱٬۵۰۰٬۰۰۰ میلیون ریال است. صورتجلسه مجمع، سود قابل تقسیم، ثبت بدهی، پرداخت از مسیر شرکت سپرده‌گذاری مرکزی/سامانه مربوط و تطبیق فهرست سهامداران و گردش بانکی را بررسی کن. سود سهام، هزینه قابل قبول برای محاسبه درآمد مشمول مالیات شرکت توزیع‌کننده نیست؛ آن را از هزینه‌های عملیاتی و سود انباشته تفکیک کن. تکلیف صدور صورتحساب الکترونیکی هم‌زمان با تقسیم سود و پرداخت سامانه‌ای ناشر ثبت‌شده را با ماده ۱۶ مکرر قانون پایانه‌های فروشگاهی تطبیق بده.';
    const reconcile = 'برای شرکت پذیرفته‌شده، درآمد مشمول مالیات عملیاتی را مستقل از مالیات مقطوع نقل‌وانتقال سهام سهامداران محاسبه کن. فرض پرونده: درآمد مشمول مالیات پیش از بخشودگی ۲۰٬۰۰۰٬۰۰۰ میلیون ریال و مالیات محاسبه‌شده با نرخ فرضی ۲۵٪ برابر ۵٬۰۰۰٬۰۰۰ میلیون ریال است. در صورت احراز پذیرش در بورس و شرایط ماده ۱۴۳، بخشودگی پایه ۱۰٪ مالیات یعنی ۵۰۰٬۰۰۰ و مالیات پس از بخشودگی ۴٬۵۰۰٬۰۰۰ میلیون ریال می‌شود؛ با احراز حداقل ۲۵٪ سهام شناور آزاد و تأیید سازمان، بخشودگی دو برابر یعنی ۱٬۰۰۰٬۰۰۰ و مالیات پس از بخشودگی ۴٬۰۰۰٬۰۰۰ میلیون ریال است. این ارقام صرفاً مثال آموزشی‌اند؛ برای فرابورس، شرکت‌های حذف‌شده، دوره‌های خاص و نرخ واقعی، حکم و وضعیت همان سال را جداگانه بررسی کن.';
    final correct = _reviewedListedCompanyDocs.length == 6 &&
      _listedAcceptance == acceptance && _listedTransfer == transfer &&
      _listedCapital == capital && _listedDividend == dividend && _listedReconcile == reconcile;
    final report = [
      'گزارش آموزشی رسیدگی مالیاتی شرکت پذیرفته‌شده در بورس | پرونده ۱۴۰۵-۰۴۷',
      'مؤدی: شرکت سرمایه‌گذاری و تولیدی آتیه؛ دوره فرضی ۱۴۰۵؛ مبالغ میلیون ریال.',
      'مبنای پذیرش: ماده ۱۴۳؛ بورس داخلی ۱۰٪ از مالیات بر درآمد و بازار خارج از بورس ۵٪؛ با حداقل ۲۵٪ سهام شناور آزاد مورد تأیید سازمان، دو برابر بخشودگی.',
      'نقل‌وانتقال سهام و حق تقدم در بازار مجاز: ارزش فروش ۱۰٬۰۰۰٬۰۰۰؛ مالیات مقطوع نیم درصد ماده ۱۴۳ مکرر: ۵۰٬۰۰۰؛ وصول از انتقال‌دهنده توسط کارگزار.',
      'اندوخته صرف سهام: ۲٬۰۰۰٬۰۰۰؛ مالیات مقطوع نیم درصد تبصره ۲ ماده ۱۴۳: ۱۰٬۰۰۰؛ سررسید تا پایان ماه بعد از ثبت افزایش سرمایه.',
      'سود سهام مصوب: ۱٬۵۰۰٬۰۰۰؛ بررسی صورتجلسه، سود قابل تقسیم، پرداخت سامانه‌ای و صدور صورتحساب الکترونیکی.',
      'نمونه بخشودگی: مالیات قبل از بخشودگی ۵٬۰۰۰٬۰۰۰؛ بخشودگی پایه بورس ۵۰۰٬۰۰۰؛ پس از بخشودگی ۴٬۵۰۰٬۰۰۰؛ در فرض احراز شناوری ۲۵٪، بخشودگی ۱٬۰۰۰٬۰۰۰ و مالیات پس از بخشودگی ۴٬۰۰۰٬۰۰۰.',
      'تذکر: مالیات مقطوع نقل‌وانتقال متعلق به فروشنده سهام است، نه شرکت ناشر؛ مالیات اندوخته صرف سهام نیز موضوعی جداگانه است. ارقام و نرخ مالیات بر درآمد صرفاً فرض آموزشی‌اند.',
      'مبنای قانونی: مواد ۱۰۵، ۱۴۳ و ۱۴۳ مکرر قانون مالیات‌های مستقیم؛ تبصره ۲ ماده ۱۴۳؛ ماده ۱۶ مکرر قانون پایانه‌های فروشگاهی و سامانه مؤدیان.',
    ].join('\\n');
    setState(() {
      listedCompanyAuditSolved = correct;
      listedCompanyAuditFeedback = correct
        ? 'تحلیل درست است. بخشودگی ناشر، مالیات مقطوع فروش سهام، اندوخته صرف سهام و سود سهام را از هم تفکیک کردی. گزارش ذخیره شد.'
        : 'در تصمیم‌ها دقت کن: مالیات ناشر، مالیات فروشنده سهام و مالیات اندوخته صرف سهام سه موضوع جداگانه‌اند.';
      if (correct) {
        lastAuditReport = report;
        _recordActiveCaseCompletion(report);
      }
    });
    if (correct) await _persistProgress();
  }

  Widget _listedCompanyAuditCasePanel() {
    const docs = [
      ('گواهی پذیرش و سوابق حضور در بورس/فرابورس', 'تاریخ پذیرش، استمرار پذیرش، وضعیت حذف احتمالی و تأیید سازمان.'),
      ('گزارش سهام شناور آزاد', 'درصد سهام شناور آزاد در پایان دوره مالی و تأیید رسمی حداقل ۲۵٪.'),
      ('گزارش معاملات و تسویه کارگزاری', 'ارزش فروش سهام و حق تقدم، مالیات نیم درصد، رسید و فهرست ارسالی ظرف ده روز.'),
      ('پرونده افزایش سرمایه و اندوخته صرف سهام', 'مصوبه مجمع، گزارش توجیهی، ثبت افزایش سرمایه، مبلغ صرف سهام و پرداخت مالیات.'),
      ('صورتجلسه تقسیم سود و گزارش سپرده‌گذاری مرکزی', 'سود مصوب، سهامداران مشمول، پرداخت سامانه‌ای و صورتحساب الکترونیکی.'),
      ('دفاتر، صورت‌های مالی و اظهارنامه عملکرد', 'درآمد مشمول مالیات، مالیات محاسبه‌شده، محاسبه بخشودگی ماده ۱۴۳ و تطبیق یادداشت‌ها.'),
    ];
    const acceptanceOptions = [
      'شرکت سهامی پذیرفته‌شده در بورس داخلی، در فرض پرونده، مشمول بخشودگی معادل ۱۰٪ از مالیات بر درآمد مربوط از سال پذیرش تا زمان حذف از فهرست است؛ اگر در پایان دوره مالی حداقل ۲۵٪ سهام شناور آزاد با تأیید سازمان داشته باشد، بخشودگی دو برابر می‌شود. برای بازار خارج از بورس، مبنا ۵٪ و با شرط شناوری ۲۵٪، دو برابر آن است. این حکم «کسر از مبلغ مالیات» است، نه کاهش نرخ مالیاتی شرکت؛ پذیرش، استمرار حضور و تأیید سهام شناور را مستند کن.',
      'شرکت پذیرفته‌شده در بورس از کل مالیات عملکرد معاف است و نیازی به احراز شناوری ندارد.',
      'درصد بخشودگی ماده ۱۴۳ از درآمد فروش سهام سهامداران محاسبه می‌شود.',
    ];
    const transferOptions = [
      'ارزش فروش سهام و حق تقدم منتقل‌شده در بورس/بازار خارج از بورس دارای مجوز ۱۰٬۰۰۰٬۰۰۰ میلیون ریال است. مالیات مقطوع ماده ۱۴۳ مکرر با نرخ نیم درصد ارزش فروش برابر ۵۰٬۰۰۰ میلیون ریال است. این مالیات از انتقال‌دهنده وصول می‌شود؛ کارگزار آن را هنگام انتقال وصول و واریز کرده و ظرف ده روز رسید و فهرست تعداد و مبلغ فروش را برای اداره مالیاتی ارسال می‌کند. آن را با مالیات بر درآمد شرکت ناشر یا مالیات نقل‌وانتقال سهام در شرکت‌های غیر بورسی خلط نکن.',
      'مالیات نیم درصد از سود خالص شرکت ناشر محاسبه می‌شود و شرکت آن را می‌پردازد.',
      'مبنای مالیات نقل‌وانتقال سهام در بورس، ارزش اسمی سهام است و کارگزار تکلیفی ندارد.',
    ];
    const capitalOptions = [
      'اندوخته صرف سهام شرکت پذیرفته‌شده در بورس ۲٬۰۰۰٬۰۰۰ میلیون ریال است. طبق تبصره ۲ ماده ۱۴۳، اندوخته صرف سهام در شرکت سهامی پذیرفته‌شده در بورس مشمول مالیات مقطوع نیم درصد است؛ مبلغ فرضی ۱۰٬۰۰۰ میلیون ریال بوده و شرکت باید تا پایان ماه بعد از تاریخ ثبت افزایش سرمایه آن را پرداخت کند. افزایش سرمایه از محل آورده نقدی، مطالبات حال‌شده یا سود انباشته را با «اندوخته صرف سهام» یکی نگیر؛ مبنا و آثار هرکدام باید جداگانه مستند شود.',
      'تمام افزایش سرمایه از محل سود انباشته مشمول نیم درصد اندوخته صرف سهام است.',
      'اندوخته صرف سهام هیچ‌گاه مشمول مالیات نیست.',
    ];
    const dividendOptions = [
      'سود سهام مصوب ۱٬۵۰۰٬۰۰۰ میلیون ریال است. صورتجلسه مجمع، سود قابل تقسیم، ثبت بدهی، پرداخت از مسیر شرکت سپرده‌گذاری مرکزی/سامانه مربوط و تطبیق فهرست سهامداران و گردش بانکی را بررسی کن. سود سهام، هزینه قابل قبول برای محاسبه درآمد مشمول مالیات شرکت توزیع‌کننده نیست؛ آن را از هزینه‌های عملیاتی و سود انباشته تفکیک کن. تکلیف صدور صورتحساب الکترونیکی هم‌زمان با تقسیم سود و پرداخت سامانه‌ای ناشر ثبت‌شده را با ماده ۱۶ مکرر قانون پایانه‌های فروشگاهی تطبیق بده.',
      'سود سهام پرداختی به سهامداران هزینه قابل قبول شرکت و قابل کسر از درآمد مشمول مالیات است.',
      'شرکت می‌تواند سود سهام ناشر ثبت‌شده را خارج از مسیر سامانه‌ای پرداخت کند و تکلیف دیگری ندارد.',
    ];
    const reconcileOptions = [
      'برای شرکت پذیرفته‌شده، درآمد مشمول مالیات عملیاتی را مستقل از مالیات مقطوع نقل‌وانتقال سهام سهامداران محاسبه کن. فرض پرونده: درآمد مشمول مالیات پیش از بخشودگی ۲۰٬۰۰۰٬۰۰۰ میلیون ریال و مالیات محاسبه‌شده با نرخ فرضی ۲۵٪ برابر ۵٬۰۰۰٬۰۰۰ میلیون ریال است. در صورت احراز پذیرش در بورس و شرایط ماده ۱۴۳، بخشودگی پایه ۱۰٪ مالیات یعنی ۵۰۰٬۰۰۰ و مالیات پس از بخشودگی ۴٬۵۰۰٬۰۰۰ میلیون ریال می‌شود؛ با احراز حداقل ۲۵٪ سهام شناور آزاد و تأیید سازمان، بخشودگی دو برابر یعنی ۱٬۰۰۰٬۰۰۰ و مالیات پس از بخشودگی ۴٬۰۰۰٬۰۰۰ میلیون ریال است. این ارقام صرفاً مثال آموزشی‌اند؛ برای فرابورس، شرکت‌های حذف‌شده، دوره‌های خاص و نرخ واقعی، حکم و وضعیت همان سال را جداگانه بررسی کن.',
      'بخشودگی ماده ۱۴۳ همان مالیات مقطوع نیم درصد فروش سهام است.',
      'بخشودگی ماده ۱۴۳ نرخ مالیات عملکرد را به صفر می‌رساند.',
    ];
    return Card(
      key: const ValueKey('city-listed-company-audit-case-panel'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('رسیدگی مالیاتی شرکت‌های بورسی و فرابورسی | پرونده ۱۴۰۵-۰۴۷',
            style: TextStyle(color: gold, fontWeight: FontWeight.w900, fontSize: 15)),
          const Text('بخشودگی ناشر، مالیات مقطوع انتقال سهام، اندوخته صرف سهام و تقسیم سود را از هم تفکیک کن.',
            style: TextStyle(fontSize: 11, height: 1.8)),
          const Divider(),
          const Text('شش مدرک پرونده را بررسی کن', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          ...docs.asMap().entries.map((e) => CheckboxListTile(
            key: ValueKey('city-listed-company-audit-document-' + e.key.toString()),
            value: _isCaseDocumentReviewed(_reviewedListedCompanyDocs, e.value.$1),
            onChanged: (v) => _setCaseDocumentReviewed(_reviewedListedCompanyDocs, e.value.$1, v),
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(e.value.$1, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
            subtitle: Text(e.value.$2, style: const TextStyle(fontSize: 11, height: 1.5)),
          )),
          const Divider(),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-listed-acceptance'), value: _restoredDecisionValue('city-listed-acceptance', _listedAcceptance), isExpanded: true,
            decoration: const InputDecoration(labelText: '۱) احراز پذیرش و بخشودگی ماده ۱۴۳', border: OutlineInputBorder()),
            items: acceptanceOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 8, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _listedAcceptance = v); _saveDecisionAnswer('city-listed-acceptance', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-listed-transfer'), value: _restoredDecisionValue('city-listed-transfer', _listedTransfer), isExpanded: true,
            decoration: const InputDecoration(labelText: '۲) مالیات مقطوع نقل‌وانتقال سهام', border: OutlineInputBorder()),
            items: transferOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 8, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _listedTransfer = v); _saveDecisionAnswer('city-listed-transfer', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-listed-capital'), value: _restoredDecisionValue('city-listed-capital', _listedCapital), isExpanded: true,
            decoration: const InputDecoration(labelText: '۳) افزایش سرمایه و اندوخته صرف سهام', border: OutlineInputBorder()),
            items: capitalOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 8, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _listedCapital = v); _saveDecisionAnswer('city-listed-capital', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-listed-dividend'), value: _restoredDecisionValue('city-listed-dividend', _listedDividend), isExpanded: true,
            decoration: const InputDecoration(labelText: '۴) تقسیم سود و تکالیف سامانه‌ای', border: OutlineInputBorder()),
            items: dividendOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 8, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _listedDividend = v); _saveDecisionAnswer('city-listed-dividend', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-listed-reconcile'), value: _restoredDecisionValue('city-listed-reconcile', _listedReconcile), isExpanded: true,
            decoration: const InputDecoration(labelText: '۵) محاسبه بخشودگی و تطبیق اظهارنامه', border: OutlineInputBorder()),
            items: reconcileOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 9, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _listedReconcile = v); _saveDecisionAnswer('city-listed-reconcile', v); },
            ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const ValueKey('city-check-listed-company-audit-case'),
            onPressed: _checkListedCompanyAuditCase,
            icon: const Icon(Icons.account_balance_rounded),
            label: const Text('تحلیل پرونده شرکت بورسی و تنظیم گزارش')),
          if (listedCompanyAuditFeedback != null) ...[
            const SizedBox(height: 8),
            Text(listedCompanyAuditFeedback!, style: const TextStyle(height: 1.8, fontWeight: FontWeight.w700)),
          ],
          if (listedCompanyAuditSolved)
            const Text('گزارش آموزشی در بخش آخرین گزارش ذخیره شد.',
              style: TextStyle(color: gold, fontSize: 11)),
          TextButton(
            onPressed: () => setState(() => listedCompanyAuditOpen = false),
            child: const Text('بازگشت به اداره'),
          ),
        ]),
      ),
    );
  }











  void _openLongTermContractAuditCase() {
    _markCaseStarted('city-open-long-term-contract-audit-case');
    setState(() {
      longTermContractAuditOpen = true; longTermContractAuditSolved = false;
      internationalAuditOpen = false; internationalAuditSolved = false;
      holdingAuditOpen = false; holdingAuditSolved = false;
      healthcareAuditOpen = false; healthcareAuditSolved = false;
      telecomAuditOpen = false; telecomAuditSolved = false;
      digitalAuditOpen = false; digitalAuditSolved = false;
      exportAuditOpen = false; exportAuditSolved = false;
      constructionAuditOpen = false; constructionAuditSolved = false;
      pharmaAuditOpen = false; pharmaAuditSolved = false;
      logisticsAuditOpen = false; logisticsAuditSolved = false;
      contractorProgressAuditOpen = false; contractorProgressAuditSolved = false;
      listedCompanyAuditOpen = false; insuranceAuditCaseOpen = false;
      bankAuditCaseOpen = false; knowledgeBasedAuditCaseOpen = false;
      manufacturingAuditCaseOpen = false; importAuditCaseOpen = false;
      governmentContractCaseOpen = false; shellCompanyCaseOpen = false;
      vatChainCaseOpen = false; rentalTaxCaseOpen = false; contractorTaxCaseOpen = false;
      payrollAuditCaseOpen = false; vatAuditCaseOpen = false;
      invoiceNetworkCaseOpen = false; lossCompanyCaseOpen = false;
      relatedPartyCaseOpen = false; taxCrimeCaseOpen = false;
      exceptionalReviewOpen = false; councilReviewOpen = false;
      taxBoardCaseOpen = false; objectionCaseOpen = false;
      documentAuditOpen = false; complexAuditCaseOpen = false;
      forensicAuditCaseOpen = false; taxAdjustmentCaseOpen = false;
      practicalCaseOpen = false; auditWorksheetOpen = false;
      auditWorkflowOpen = false; caseOpen = false;
      _reviewedLongTermDocs.clear();
      _ltProgress = null; _ltAdvance = null; _ltRetention = null;
      _ltAdjustment = null; _ltVat = null;
      longTermContractFeedback = null; feedback = null;
    });
  }

  Future<void> _checkLongTermContractAuditCase() async {
    const progress = 'صورت‌وضعیت‌های موقت و قطعی را با کارکرد واقعی، تأیید دستگاه نظارت و کارفرما، تاریخ تأیید، اصلاحات، کسورات، مبلغ قابل پرداخت و ثبت حسابداری تطبیق بده. صدور یا تأیید صورت‌وضعیت، دریافت وجه و شناسایی درآمد سه رویداد یکسان نیستند؛ مبنای شناسایی درآمد و آثار مالیاتی را با قرارداد، استاندارد حسابداری مربوط و مقررات دوره احراز کن.';
    const advance = 'پیش‌پرداخت را با شرط قرارداد، ضمانت‌نامه، تاریخ پرداخت، نحوه استهلاک در صورت‌وضعیت‌ها و مانده پایان دوره بررسی کن. دریافت پیش‌پرداخت را بدون بررسی ماهیت و ضوابط، خودکار درآمد قطعی یا فروش نهایی تلقی نکن؛ استهلاک پیش‌پرداخت در صورت‌وضعیت و ثبت بدهکار/بستانکار را در هر دو طرف تطبیق بده.';
    const retention = 'سپرده حسن انجام کار، کسور بیمه و مالیات، تضمین‌ها و وجوه آزادشده را جداگانه بررسی کن. مبلغ کسرشده از صورت‌وضعیت لزوماً به معنی حذف درآمد یا هزینه نیست؛ حق مطالبه، شرایط آزادسازی، زمان تعلق و اسناد تسویه را با قرارداد و تأییدیه کارفرما بررسی کن. کسور بیمه موضوع ماده ۳۸ قانون تأمین اجتماعی را از مالیات تکلیفی و مالیات بر ارزش افزوده تفکیک کن.';
    const adjustment = 'تعدیل، تغییر مقادیر، دستورکار جدید، تمدید مدت، ادعاهای پیمانکار و خسارت تأخیر را با صورت‌جلسه، شاخص و مصوبه مرجع صالح بررسی کن. تعدیل و مابه‌التفاوت باید به دوره و کارکرد مربوط منتسب و با صورت‌وضعیت اصلاحی و صورتحساب پیمانکاری تطبیق داده شود؛ ادعای تأییدنشده یا برآورد یک‌طرفه را درآمد قطعی یا هزینه قابل قبول فرض نکن.';
    const vat = 'صورتحساب الکترونیکی قرارداد پیمانکاری را با شناسه قرارداد، شماره و تاریخ صورت‌وضعیت، کارکرد، تعدیلات، پیش‌پرداخت مستهلک‌شده و مبالغ مشمول/معاف تطبیق بده. زمان تعلق و نرخ مالیات و عوارض را بر اساس تاریخ ارائه خدمت/کارکرد و مقررات لازم‌الاجرا در همان دوره تعیین کن؛ پیش‌پرداخت، صورت‌وضعیت و پرداخت کارفرما را بدون بررسی حکم مربوط، مبنای یکسان قرار نده.';
    final correct = _reviewedLongTermDocs.length == 6 &&
      _ltProgress == progress && _ltAdvance == advance &&
      _ltRetention == retention && _ltAdjustment == adjustment && _ltVat == vat;
    final report = [
      'گزارش آموزشی رسیدگی مالیاتی پیمان چندساله | پرونده ۱۴۰۵-۰۵۹',
      'مؤدی: شرکت سازه‌گستر ایرانیان؛ پروژه فرضی احداث آزادراه؛ دوره ۱۴۰۵؛ مبالغ میلیون ریال.',
      'مبلغ اولیه پیمان ۱۲۰٬۰۰۰؛ کارکرد تأییدشده سال ۱۴۰۵ برابر ۳۸٬۰۰۰؛ صورت‌وضعیت تأییدشده پرداخت‌نشده ۶٬۵۰۰.',
      'پیش‌پرداخت دریافتی ۱۵٬۰۰۰؛ استهلاک پیش‌پرداخت ۵٬۰۰۰؛ سپرده حسن انجام کار ۲٬۲۰۰؛ کسور بیمه ۱٬۱۰۰.',
      'تعدیل تأییدشده ۴٬۸۰۰؛ ادعای تعدیل تأییدنشده ۲٬۰۰۰؛ پیمانکاران جزء ۱۲٬۰۰۰؛ مالیات و عوارض صورتحساب‌ها تابع دوره و ماهیت کارکرد.',
      'مبنای بررسی: مواد ۱۰۵، ۱۴۷ و ۱۴۸ قانون مالیات‌های مستقیم؛ قانون مالیات بر ارزش افزوده؛ قانون پایانه‌های فروشگاهی و سامانه مؤدیان؛ ماده ۳۸ قانون تأمین اجتماعی حسب مورد.',
      'درآمد، زمان تعلق مالیات بر ارزش افزوده، هزینه قابل قبول و کسور بیمه باید جداگانه و بر اساس قرارداد، کارکرد، تأییدیه‌ها و مقررات دوره تعیین شود.',
      'ارقام فرضی‌اند و گزارش آموزشی جایگزین محاسبه مالیات یا رسیدگی به پرونده واقعی نیست.',
    ].join('\\n');
    setState(() {
      longTermContractAuditSolved = correct;
      longTermContractFeedback = correct
        ? 'رسیدگی درست انجام شد؛ کارکرد، پیش‌پرداخت، سپرده و تعدیل را از هم تفکیک کردی.'
        : 'شش مدرک و پنج محور تصمیم‌گیری را کامل بررسی کن؛ صورت‌وضعیت تأییدشده، وجه وصولی و سپرده را یکی فرض نکن.';
      if (correct) {
        lastAuditReport = report;
        _recordActiveCaseCompletion(report);
      }
    });
    if (correct) await _persistProgress();
  }

  Widget _longTermContractAuditCasePanel() {
    const docs = [
      ('پیمان اصلی و موافقت‌نامه‌ها', 'مبلغ اولیه، مدت، نحوه پرداخت، تغییر مقادیر و شرایط تعدیل.'),
      ('صورت‌وضعیت‌های موقت و قطعی', 'کارکرد، تأیید دستگاه نظارت، اصلاحات و مبلغ پرداخت‌نشده.'),
      ('اسناد پیش‌پرداخت و ضمانت‌نامه', 'پرداخت اولیه، ضمانت‌نامه، استهلاک و مانده پیش‌پرداخت.'),
      ('سپرده‌ها و کسورات قرارداد', 'حسن انجام کار، کسور بیمه، مالیات، آزادسازی و مفاصاحساب.'),
      ('دستورکارها و صورت‌جلسات تعدیل', 'تغییر مقادیر، شاخص‌ها، تمدید، ادعاها و تأیید کارفرما.'),
      ('صورتحساب‌ها و اسناد پیمانکاران جزء', 'صورتحساب پیمانکاری، قرارداد جزء، پرداخت و اسناد سامانه مؤدیان.'),
    ];
    const progressOptions = [
      'صورت‌وضعیت‌های موقت و قطعی را با کارکرد واقعی، تأیید دستگاه نظارت و کارفرما، تاریخ تأیید، اصلاحات، کسورات، مبلغ قابل پرداخت و ثبت حسابداری تطبیق بده. صدور یا تأیید صورت‌وضعیت، دریافت وجه و شناسایی درآمد سه رویداد یکسان نیستند؛ مبنای شناسایی درآمد و آثار مالیاتی را با قرارداد، استاندارد حسابداری مربوط و مقررات دوره احراز کن.',
      'فقط وجهی که به حساب بانکی پیمانکار واریز شده، درآمد قابل بررسی است.',
      'تمام صورت‌وضعیت‌های تأییدنشده نیز بدون مدرک، درآمد قطعی و نهایی محسوب می‌شوند.',
    ];
    const advanceOptions = [
      'پیش‌پرداخت را با شرط قرارداد، ضمانت‌نامه، تاریخ پرداخت، نحوه استهلاک در صورت‌وضعیت‌ها و مانده پایان دوره بررسی کن. دریافت پیش‌پرداخت را بدون بررسی ماهیت و ضوابط، خودکار درآمد قطعی یا فروش نهایی تلقی نکن؛ استهلاک پیش‌پرداخت در صورت‌وضعیت و ثبت بدهکار/بستانکار را در هر دو طرف تطبیق بده.',
      'تمام پیش‌پرداخت‌های دریافتی، بدون توجه به مفاد پیمان، درآمد قطعی همان روز هستند.',
      'پیش‌پرداخت هیچ‌گاه در صورتحساب یا رسیدگی مالیاتی قابل ردیابی نیست.',
    ];
    const retentionOptions = [
      'سپرده حسن انجام کار، کسور بیمه و مالیات، تضمین‌ها و وجوه آزادشده را جداگانه بررسی کن. مبلغ کسرشده از صورت‌وضعیت لزوماً به معنی حذف درآمد یا هزینه نیست؛ حق مطالبه، شرایط آزادسازی، زمان تعلق و اسناد تسویه را با قرارداد و تأییدیه کارفرما بررسی کن. کسور بیمه موضوع ماده ۳۸ قانون تأمین اجتماعی را از مالیات تکلیفی و مالیات بر ارزش افزوده تفکیک کن.',
      'سپرده حسن انجام کار و کسور بیمه، در همه شرایط هزینه قطعی پیمانکار محسوب می‌شوند.',
      'کسور بیمه ماده ۳۸ همان مالیات بر ارزش افزوده قرارداد است.',
    ];
    const adjustmentOptions = [
      'تعدیل، تغییر مقادیر، دستورکار جدید، تمدید مدت، ادعاهای پیمانکار و خسارت تأخیر را با صورت‌جلسه، شاخص و مصوبه مرجع صالح بررسی کن. تعدیل و مابه‌التفاوت باید به دوره و کارکرد مربوط منتسب و با صورت‌وضعیت اصلاحی و صورتحساب پیمانکاری تطبیق داده شود؛ ادعای تأییدنشده یا برآورد یک‌طرفه را درآمد قطعی یا هزینه قابل قبول فرض نکن.',
      'هر ادعای تعدیل اعلام‌شده از سوی پیمانکار، بدون تأیید کارفرما درآمد قطعی است.',
      'تعدیل قرارداد هیچ اثری بر مبلغ صورتحساب و درآمد پروژه ندارد.',
    ];
    const vatOptions = [
      'صورتحساب الکترونیکی قرارداد پیمانکاری را با شناسه قرارداد، شماره و تاریخ صورت‌وضعیت، کارکرد، تعدیلات، پیش‌پرداخت مستهلک‌شده و مبالغ مشمول/معاف تطبیق بده. زمان تعلق و نرخ مالیات و عوارض را بر اساس تاریخ ارائه خدمت/کارکرد و مقررات لازم‌الاجرا در همان دوره تعیین کن؛ پیش‌پرداخت، صورت‌وضعیت و پرداخت کارفرما را بدون بررسی حکم مربوط، مبنای یکسان قرار نده.',
      'نرخ و زمان تعلق مالیات بر ارزش افزوده تمام قراردادهای پیمانکاری در همه سال‌ها ثابت و یکسان است.',
      'با تأیید صورت‌وضعیت، صدور صورتحساب الکترونیکی و تکالیف سامانه مؤدیان منتفی می‌شود.',
    ];
    return Card(
      key: const ValueKey('city-long-term-contract-audit-case-panel'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('رسیدگی مالیاتی پیمان‌های چندساله و پروژه‌های عمرانی | پرونده ۱۴۰۵-۰۵۹',
            style: TextStyle(color: gold, fontWeight: FontWeight.w900, fontSize: 15)),
          const Text('شرکت سازه‌گستر ایرانیان؛ پروژه احداث آزادراه و صورت‌وضعیت‌های چنددوره‌ای.',
            style: TextStyle(fontSize: 11, height: 1.8)),
          const Divider(),
          const Text('شش مدرک پرونده را بررسی کن', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          ...docs.asMap().entries.map((e) => CheckboxListTile(
            key: ValueKey('city-long-term-document-' + e.key.toString()),
            value: _isCaseDocumentReviewed(_reviewedLongTermDocs, e.value.$1),
            onChanged: (v) => _setCaseDocumentReviewed(_reviewedLongTermDocs, e.value.$1, v),
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(e.value.$1, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
            subtitle: Text(e.value.$2, style: const TextStyle(fontSize: 11, height: 1.5)),
          )),
          const Divider(),
          const Text('پنج تصمیم تخصصی ممیز', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-long-term-progress'), value: _restoredDecisionValue('city-long-term-progress', _ltProgress), isExpanded: true,
            decoration: const InputDecoration(labelText: '۱. صورت‌وضعیت و شناسایی درآمد'),
            items: progressOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _ltProgress = v); _saveDecisionAnswer('city-long-term-progress', v); },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-long-term-advance'), value: _restoredDecisionValue('city-long-term-advance', _ltAdvance), isExpanded: true,
            decoration: const InputDecoration(labelText: '۲. پیش‌پرداخت و استهلاک آن'),
            items: advanceOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _ltAdvance = v); _saveDecisionAnswer('city-long-term-advance', v); },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-long-term-retention'), value: _restoredDecisionValue('city-long-term-retention', _ltRetention), isExpanded: true,
            decoration: const InputDecoration(labelText: '۳. سپرده حسن انجام کار و کسورات بیمه'),
            items: retentionOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _ltRetention = v); _saveDecisionAnswer('city-long-term-retention', v); },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-long-term-adjustment'), value: _restoredDecisionValue('city-long-term-adjustment', _ltAdjustment), isExpanded: true,
            decoration: const InputDecoration(labelText: '۴. تعدیل و تغییر مقادیر پیمان'),
            items: adjustmentOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _ltAdjustment = v); _saveDecisionAnswer('city-long-term-adjustment', v); },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-long-term-vat'), value: _restoredDecisionValue('city-long-term-vat', _ltVat), isExpanded: true,
            decoration: const InputDecoration(labelText: '۵. صورتحساب پیمانکاری و ارزش افزوده'),
            items: vatOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _ltVat = v); _saveDecisionAnswer('city-long-term-vat', v); },
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const ValueKey('city-check-long-term-contract-audit-case'),
            onPressed: _checkLongTermContractAuditCase,
            icon: const Icon(Icons.fact_check_rounded),
            label: const Text('ارزیابی رسیدگی و ذخیره گزارش'),
          ),
          if (longTermContractFeedback != null)
            Padding(padding: const EdgeInsets.only(top: 8),
              child: Text(longTermContractFeedback!, key: const ValueKey('city-long-term-feedback'),
                style: const TextStyle(color: gold, fontWeight: FontWeight.w800))),
          if (longTermContractAuditSolved)
            const Text('گزارش آموزشی در بخش آخرین گزارش ذخیره شد.',
              style: TextStyle(color: gold, fontSize: 11)),
          TextButton(
            onPressed: () => setState(() => longTermContractAuditOpen = false),
            child: const Text('بازگشت به اداره'),
          ),
        ]),
      ),
    );
  }

  void _openInternationalAuditCase() {
    _markCaseStarted('city-open-international-audit-case');
    setState(() {
      internationalAuditOpen = true; internationalAuditSolved = false;
      holdingAuditOpen = false; holdingAuditSolved = false;
      healthcareAuditOpen = false; healthcareAuditSolved = false;
      telecomAuditOpen = false; telecomAuditSolved = false;
      digitalAuditOpen = false; digitalAuditSolved = false;
      exportAuditOpen = false; exportAuditSolved = false;
      constructionAuditOpen = false; constructionAuditSolved = false;
      pharmaAuditOpen = false; pharmaAuditSolved = false;
      logisticsAuditOpen = false; logisticsAuditSolved = false;
      listedCompanyAuditOpen = false; insuranceAuditCaseOpen = false;
      bankAuditCaseOpen = false; contractorProgressAuditOpen = false;
      knowledgeBasedAuditCaseOpen = false; manufacturingAuditCaseOpen = false;
      importAuditCaseOpen = false; governmentContractCaseOpen = false;
      shellCompanyCaseOpen = false; vatChainCaseOpen = false;
      rentalTaxCaseOpen = false; contractorTaxCaseOpen = false;
      payrollAuditCaseOpen = false; vatAuditCaseOpen = false;
      invoiceNetworkCaseOpen = false; lossCompanyCaseOpen = false;
      relatedPartyCaseOpen = false; taxCrimeCaseOpen = false;
      exceptionalReviewOpen = false; councilReviewOpen = false;
      taxBoardCaseOpen = false; objectionCaseOpen = false;
      documentAuditOpen = false; complexAuditCaseOpen = false;
      forensicAuditCaseOpen = false; taxAdjustmentCaseOpen = false;
      practicalCaseOpen = false; auditWorksheetOpen = false;
      auditWorkflowOpen = false; caseOpen = false;
      _reviewedInternationalDocs.clear();
      _internationalFx = null; _internationalRevenue = null; _internationalExpenses = null;
      _internationalImports = null; _internationalSystem = null;
      internationalAuditFeedback = null; feedback = null;
    });
  }

  Future<void> _checkInternationalAuditCase() async {
    const fx = 'مانده اول دوره و پایان دوره حساب‌های ارزی، نرخ ثبت اولیه، نرخ تسعیر پایان دوره، نرخ تسویه واقعی، اسناد بانکی و روش یکنواخت حسابداری را تطبیق بده. زیان تسعیر ارز طبق بند ۲۴ ماده ۱۴۸ در صورت رعایت اصول متداول حسابداری و اتخاذ روش یکنواخت طی سال‌ها می‌تواند هزینه قابل قبول باشد؛ سود تسعیر نیز باید جداگانه از اصل وجوه و جریان نقدی تحلیل شود.';
    const revenue = 'درآمد صادرات کالا و خدمات را با قرارداد، اظهارنامه گمرکی، پروانه صادراتی، بارنامه، صورتحساب، وصول ارز و ثبت سامانه مؤدیان تطبیق بده. درآمد صادراتی که امکان صدور صورتحساب الکترونیکی مطابق ماده ۵ ندارد، طبق تبصره ۷ ماده ۱ قانون پایانه‌های فروشگاهی باید در سامانه مؤدیان ثبت شود؛ عدم امکان صدور صورتحساب، مجوز حذف درآمد از دفاتر نیست.';
    const expenses = 'هزینه‌های ارزی خدمات خارجی، حمل، بیمه، حق‌الامتیاز و خرید خارجی را با قرارداد، اسناد ورود خدمت یا کالا، پرداخت، ذی‌نفع واقعی و ارتباط با فعالیت تطبیق بده. هزینه فاقد صورتحساب الکترونیکی از جمله زیان تسعیر و واردات کالا و خدمات باید طبق تبصره ۷ ماده ۱ قانون پایانه‌های فروشگاهی از طریق کارپوشه تجاری اعلام شود؛ قابلیت پذیرش نهایی تابع شرایط قانونی و رسیدگی است.';
    const imports = 'ثبت سفارش، پروفرما، اظهارنامه و پروانه گمرکی، قبض انبار، ارزش گمرکی، حقوق ورودی، مالیات و عوارض پرداختی، حمل و پرداخت ارزی را تطبیق بده. اصل بهای واردات، حقوق ورودی، مالیات بر ارزش افزوده واردات و هزینه‌های جانبی را تفکیک کن؛ اعتبار مالیات بر ارزش افزوده واردات را فقط با اسناد پرداخت و شرایط قانونی مربوط بررسی کن.';
    const system = 'درآمد صادرات، سود تسعیر ارز و سایر درآمدهایی را که امکان صدور صورتحساب الکترونیکی ندارند در سامانه مؤدیان و کارپوشه تجاری طبق حکم مربوط ثبت کن. الگوی صورتحساب ارزی را با الگوی فروش ارز صرافی‌ها اشتباه نگیر؛ طبق راهنمای قانون، فروش ارزی غیرصرافی باید با الگوی متناسب صورتحساب نوع اول و شناسه کالا یا خدمت انجام شود.';
    final correct = _reviewedInternationalDocs.length == 6 &&
      _internationalFx == fx && _internationalRevenue == revenue &&
      _internationalExpenses == expenses && _internationalImports == imports &&
      _internationalSystem == system;
    final report = [
      'گزارش آموزشی رسیدگی مالیاتی شرکت بین‌المللی | پرونده ۱۴۰۵-۰۵۸',
      'مؤدی: شرکت تجارت جهانی پارس؛ دوره فرضی ۱۴۰۵؛ مبالغ میلیون ریال.',
      'صادرات کالا و خدمات ۳۲٬۰۰۰؛ واردات مواد اولیه و خدمات ۱۸٬۰۰۰؛ مانده مطالبات ارزی ۷٬۵۰۰.',
      'مانده بدهی ارزی ۵٬۲۰۰؛ سود تسعیر شناسایی‌شده ۱٬۴۰۰؛ زیان تسعیر شناسایی‌شده ۹۰۰.',
      'هزینه حمل و بیمه بین‌المللی ۲٬۲۰۰؛ خدمات فنی خارجی ۱٬۶۰۰؛ حقوق ورودی ۳٬۰۰۰؛ مالیات بر ارزش افزوده واردات ۱٬۸۰۰.',
      'مبنای حقوقی: مواد ۱۰۵، ۱۴۷ و ۱۴۸ قانون مالیات‌های مستقیم؛ تبصره ۷ ماده ۱ قانون پایانه‌های فروشگاهی و سامانه مؤدیان؛ قانون مالیات بر ارزش افزوده و مقررات گمرکی حسب مورد.',
      'زیان تسعیر صرفاً با رعایت بند ۲۴ ماده ۱۴۸ و روش یکنواخت قابل بررسی است؛ درآمد صادراتی و سود تسعیر فاقد امکان صدور صورتحساب متعارف نیز باید در سامانه مؤدیان ثبت شوند.',
      'ارقام فرضی‌اند؛ نرخ تسعیر، شمول مالیات، اعتبار مالیات واردات و تکالیف ارزی تابع تاریخ معامله، مقررات لازم‌الاجرا و اسناد پرونده است.',
    ].join('\\n');
    setState(() {
      internationalAuditSolved = correct;
      internationalAuditFeedback = correct
        ? 'رسیدگی درست انجام شد؛ تسعیر، درآمد صادراتی و واردات را از یکدیگر تفکیک کردی و تکالیف سامانه‌ای را بررسی کردی.'
        : 'شش مدرک و پنج محور تصمیم‌گیری را کامل بررسی کن؛ ثبت درآمد ارزی و پذیرش زیان تسعیر دو موضوع مستقل‌اند.';
      if (correct) {
        lastAuditReport = report;
        _recordActiveCaseCompletion(report);
      }
    });
    if (correct) await _persistProgress();
  }

  Widget _internationalAuditCasePanel() {
    const docs = [
      ('قراردادهای خارجی و اسناد فروش', 'قرارداد صادرات، سفارش، فاکتور، شرایط تحویل و مشخصات طرف خارجی.'),
      ('اظهارنامه و اسناد حمل صادرات', 'اظهارنامه گمرکی، پروانه صادراتی، بارنامه، بیمه و رسید تحویل.'),
      ('دفاتر و صورت‌حساب‌های ارزی', 'مانده اول و پایان دوره، نرخ ثبت، نرخ تسعیر و روش حسابداری یکنواخت.'),
      ('اسناد بانکی و تعهدات ارزی', 'وصول ارز، حواله‌ها، پرداخت خارجی، مانده مطالبات و بدهی‌ها.'),
      ('ثبت سفارش و اسناد واردات', 'پروفرما، اظهارنامه واردات، قبض انبار، حقوق ورودی و مالیات پرداختی.'),
      ('کارپوشه تجاری و صورتحساب‌ها', 'ثبت درآمد صادرات و سود تسعیر، اعلام هزینه فاقد صورتحساب و الگوی صورتحساب.'),
    ];
    const fxOptions = [
      'مانده اول دوره و پایان دوره حساب‌های ارزی، نرخ ثبت اولیه، نرخ تسعیر پایان دوره، نرخ تسویه واقعی، اسناد بانکی و روش یکنواخت حسابداری را تطبیق بده. زیان تسعیر ارز طبق بند ۲۴ ماده ۱۴۸ در صورت رعایت اصول متداول حسابداری و اتخاذ روش یکنواخت طی سال‌ها می‌تواند هزینه قابل قبول باشد؛ سود تسعیر نیز باید جداگانه از اصل وجوه و جریان نقدی تحلیل شود.',
      'تمام زیان‌های تسعیر بدون توجه به روش حسابداری و مدارک، هزینه قابل قبول قطعی هستند.',
      'تسعیر ارز فقط در زمان وصول وجه قابل بررسی است و مانده پایان دوره اهمیتی ندارد.',
    ];
    const revenueOptions = [
      'درآمد صادرات کالا و خدمات را با قرارداد، اظهارنامه گمرکی، پروانه صادراتی، بارنامه، صورتحساب، وصول ارز و ثبت سامانه مؤدیان تطبیق بده. درآمد صادراتی که امکان صدور صورتحساب الکترونیکی مطابق ماده ۵ ندارد، طبق تبصره ۷ ماده ۱ قانون پایانه‌های فروشگاهی باید در سامانه مؤدیان ثبت شود؛ عدم امکان صدور صورتحساب، مجوز حذف درآمد از دفاتر نیست.',
      'درآمد صادراتی تا زمان ورود ارز به کشور، اصولاً درآمد محسوب نمی‌شود و نیازی به ثبت ندارد.',
      'اگر برای صادرات صورتحساب الکترونیکی صادر نشود، درآمد صادراتی از تکالیف سامانه مؤدیان خارج است.',
    ];
    const expenseOptions = [
      'هزینه‌های ارزی خدمات خارجی، حمل، بیمه، حق‌الامتیاز و خرید خارجی را با قرارداد، اسناد ورود خدمت یا کالا، پرداخت، ذی‌نفع واقعی و ارتباط با فعالیت تطبیق بده. هزینه فاقد صورتحساب الکترونیکی از جمله زیان تسعیر و واردات کالا و خدمات باید طبق تبصره ۷ ماده ۱ قانون پایانه‌های فروشگاهی از طریق کارپوشه تجاری اعلام شود؛ قابلیت پذیرش نهایی تابع شرایط قانونی و رسیدگی است.',
      'هر پرداخت ارزی ثبت‌شده در دفاتر بدون قرارداد یا مدرک، هزینه قابل قبول است.',
      'هزینه واردات و خدمات خارجی از رسیدگی مالیاتی و ضوابط صورتحساب معاف است.',
    ];
    const importOptions = [
      'ثبت سفارش، پروفرما، اظهارنامه و پروانه گمرکی، قبض انبار، ارزش گمرکی، حقوق ورودی، مالیات و عوارض پرداختی، حمل و پرداخت ارزی را تطبیق بده. اصل بهای واردات، حقوق ورودی، مالیات بر ارزش افزوده واردات و هزینه‌های جانبی را تفکیک کن؛ اعتبار مالیات بر ارزش افزوده واردات را فقط با اسناد پرداخت و شرایط قانونی مربوط بررسی کن.',
      'حقوق ورودی و مالیات بر ارزش افزوده واردات یک قلم هستند و باید در دفاتر ادغام شوند.',
      'هر مبلغ پرداختی به گمرک بدون توجه به نوع سند، اعتبار مالیات بر ارزش افزوده محسوب می‌شود.',
    ];
    const systemOptions = [
      'درآمد صادرات، سود تسعیر ارز و سایر درآمدهایی را که امکان صدور صورتحساب الکترونیکی ندارند در سامانه مؤدیان و کارپوشه تجاری طبق حکم مربوط ثبت کن. الگوی صورتحساب ارزی را با الگوی فروش ارز صرافی‌ها اشتباه نگیر؛ طبق راهنمای قانون، فروش ارزی غیرصرافی باید با الگوی متناسب صورتحساب نوع اول و شناسه کالا یا خدمت انجام شود.',
      'الگوی فروش ارز صرافی‌ها برای تمام فروش‌های ارزی شرکت‌های بازرگانی قابل استفاده است.',
      'سود تسعیر ارز چون صورتحساب ندارد، نیازی به ثبت در سامانه مؤدیان ندارد.',
    ];
    return Card(
      key: const ValueKey('city-international-audit-case-panel'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('رسیدگی مالیاتی شرکت‌های بین‌المللی و درآمد ارزی | پرونده ۱۴۰۵-۰۵۸',
            style: TextStyle(color: gold, fontWeight: FontWeight.w900, fontSize: 15)),
          const Text('شرکت تجارت جهانی پارس؛ صادرات، واردات، تسعیر ارز و اسناد پرداخت خارجی را بررسی کن.',
            style: TextStyle(fontSize: 11, height: 1.8)),
          const Divider(),
          const Text('شش مدرک پرونده را بررسی کن', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          ...docs.asMap().entries.map((e) => CheckboxListTile(
            key: ValueKey('city-international-document-' + e.key.toString()),
            value: _isCaseDocumentReviewed(_reviewedInternationalDocs, e.value.$1),
            onChanged: (v) => _setCaseDocumentReviewed(_reviewedInternationalDocs, e.value.$1, v),
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(e.value.$1, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
            subtitle: Text(e.value.$2, style: const TextStyle(fontSize: 11, height: 1.5)),
          )),
          const Divider(),
          const Text('پنج تصمیم تخصصی ممیز', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-international-fx'), value: _restoredDecisionValue('city-international-fx', _internationalFx), isExpanded: true,
            decoration: const InputDecoration(labelText: '۱. سود و زیان تسعیر ارز'),
            items: fxOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _internationalFx = v); _saveDecisionAnswer('city-international-fx', v); },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-international-revenue'), value: _restoredDecisionValue('city-international-revenue', _internationalRevenue), isExpanded: true,
            decoration: const InputDecoration(labelText: '۲. درآمد صادراتی و وصول ارز'),
            items: revenueOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _internationalRevenue = v); _saveDecisionAnswer('city-international-revenue', v); },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-international-expenses'), value: _restoredDecisionValue('city-international-expenses', _internationalExpenses), isExpanded: true,
            decoration: const InputDecoration(labelText: '۳. هزینه‌های ارزی و اسناد قابل قبول'),
            items: expenseOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _internationalExpenses = v); _saveDecisionAnswer('city-international-expenses', v); },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-international-imports'), value: _restoredDecisionValue('city-international-imports', _internationalImports), isExpanded: true,
            decoration: const InputDecoration(labelText: '۴. واردات و اعتبار مالیات بر ارزش افزوده'),
            items: importOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _internationalImports = v); _saveDecisionAnswer('city-international-imports', v); },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-international-system'), value: _restoredDecisionValue('city-international-system', _internationalSystem), isExpanded: true,
            decoration: const InputDecoration(labelText: '۵. تکالیف سامانه مؤدیان و صورتحساب ارزی'),
            items: systemOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _internationalSystem = v); _saveDecisionAnswer('city-international-system', v); },
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const ValueKey('city-check-international-audit-case'),
            onPressed: _checkInternationalAuditCase,
            icon: const Icon(Icons.fact_check_rounded),
            label: const Text('ارزیابی رسیدگی و ذخیره گزارش'),
          ),
          if (internationalAuditFeedback != null)
            Padding(padding: const EdgeInsets.only(top: 8),
              child: Text(internationalAuditFeedback!, key: const ValueKey('city-international-feedback'),
                style: const TextStyle(color: gold, fontWeight: FontWeight.w800))),
          if (internationalAuditSolved)
            const Text('گزارش آموزشی در بخش آخرین گزارش ذخیره شد.',
              style: TextStyle(color: gold, fontSize: 11)),
          TextButton(
            onPressed: () => setState(() => internationalAuditOpen = false),
            child: const Text('بازگشت به اداره'),
          ),
        ]),
      ),
    );
  }

  void _openHoldingAuditCase() {
    _markCaseStarted('city-open-holding-audit-case');
    setState(() {
      holdingAuditOpen = true; holdingAuditSolved = false;
      healthcareAuditOpen = false; healthcareAuditSolved = false;
      telecomAuditOpen = false; telecomAuditSolved = false;
      digitalAuditOpen = false; digitalAuditSolved = false;
      exportAuditOpen = false; exportAuditSolved = false;
      constructionAuditOpen = false; constructionAuditSolved = false;
      pharmaAuditOpen = false; pharmaAuditSolved = false;
      logisticsAuditOpen = false; logisticsAuditSolved = false;
      listedCompanyAuditOpen = false; insuranceAuditCaseOpen = false;
      bankAuditCaseOpen = false; contractorProgressAuditOpen = false;
      knowledgeBasedAuditCaseOpen = false; manufacturingAuditCaseOpen = false;
      importAuditCaseOpen = false; governmentContractCaseOpen = false;
      shellCompanyCaseOpen = false; vatChainCaseOpen = false;
      rentalTaxCaseOpen = false; contractorTaxCaseOpen = false;
      payrollAuditCaseOpen = false; vatAuditCaseOpen = false;
      invoiceNetworkCaseOpen = false; lossCompanyCaseOpen = false;
      relatedPartyCaseOpen = false; taxCrimeCaseOpen = false;
      exceptionalReviewOpen = false; councilReviewOpen = false;
      taxBoardCaseOpen = false; objectionCaseOpen = false;
      documentAuditOpen = false; complexAuditCaseOpen = false;
      forensicAuditCaseOpen = false; taxAdjustmentCaseOpen = false;
      practicalCaseOpen = false; auditWorksheetOpen = false;
      auditWorkflowOpen = false; caseOpen = false;
      _reviewedHoldingDocs.clear();
      _holdingDividend = null; _holdingLoans = null; _holdingBalances = null;
      _holdingIncome = null; _holdingCompliance = null;
      holdingAuditFeedback = null; feedback = null;
    });
  }

  Future<void> _checkHoldingAuditCase() async {
    const dividend = 'سود سهام و سهم‌الشرکه دریافتی را با مصوبه مجمع، صورت‌جلسه تقسیم سود، دفاتر شرکت سرمایه‌پذیر، تاریخ تصویب و پرداخت و گردش بانکی تطبیق بده. طبق تبصره ۴ ماده ۱۰۵ قانون مالیات‌های مستقیم، سود سهام یا سهم‌الشرکه دریافتی از شرکت‌های سرمایه‌پذیر مشمول مالیات دیگری نیست؛ ماهیت دریافتی را از سود سپرده، کارمزد، درآمد خدمات و سایر عناوین جدا کن.';
    const loans = 'قرارداد تسهیلات، اصل و مانده بدهی، نرخ و مبنای محاسبه سود، سررسید، پرداخت و دریافت واقعی، تضمین‌ها و توان بازپرداخت را بررسی کن. دریافت وام را درآمد عملیاتی تلقی نکن؛ سود و کارمزد را با ماهیت واقعی و اسناد دو طرف تحلیل کن. صرف رابطه گروهی یا نبود بهره، به‌تنهایی نتیجه مالیاتی قطعی ایجاد نمی‌کند و باید حکم قانونی و واقعیت معامله احراز شود.';
    const balances = 'حساب‌های دریافتنی و پرداختنی فی‌مابین را در دفاتر هر دو شرکت، تأییدیه طرف حساب، صورت‌جلسه تهاتر، اسناد پرداخت و گردش بانک تطبیق بده. اختلاف زمانی ثبت، پرداخت به نمایندگی، تهاتر و مانده‌های سنواتی را جداگانه بررسی کن؛ مانده متقابل به‌تنهایی فروش پنهان یا هزینه غیرواقعی را اثبات نمی‌کند.';
    const income = 'درآمد خدمات مدیریت، اجاره، کارمزد ضمانت، سود سپرده، فروش دارایی و سود سهام را به تفکیک ماهیت و منبع شناسایی کن. درآمد مشمول مالیات اشخاص حقوقی را با ماده ۱۰۵ و معافیت‌ها یا نرخ‌های خاص قانونی تطبیق بده؛ سود سهام دریافتی موضوع تبصره ۴ ماده ۱۰۵ را با سایر درآمدهای هلدینگ مخلوط نکن.';
    const compliance = 'اطلاعات هویتی، مالی، معاملاتی و سرمایه‌ای شرکت مادر و تابعه را با دفاتر، صورت‌های مالی، قراردادها و اطلاعات طرف معامله تطبیق بده. ماده ۱۶۹ مکرر قانون مالیات‌های مستقیم مبنای پایگاه اطلاعات و تکالیف ارائه اطلاعات اشخاص و مراجع مقرر است؛ دامنه تکلیف هر شخص و داده مورد مطالبه را طبق متن قانون و مقررات مربوط بررسی کن.';
    final correct = _reviewedHoldingDocs.length == 6 &&
      _holdingDividend == dividend && _holdingLoans == loans &&
      _holdingBalances == balances && _holdingIncome == income &&
      _holdingCompliance == compliance;
    final report = [
      'گزارش آموزشی رسیدگی مالیاتی هلدینگ سرمایه‌گذاری | پرونده ۱۴۰۵-۰۵۷',
      'مؤدی: شرکت مادر سرمایه‌گذاری آریا؛ دوره فرضی ۱۴۰۵؛ مبالغ میلیون ریال.',
      'سود سهام مصوب دریافتی از شرکت‌های سرمایه‌پذیر ۱۸٬۰۰۰؛ سود سپرده بانکی ۲٬۴۰۰؛ درآمد خدمات مدیریت ۳٬۶۰۰.',
      'تسهیلات پرداختی به شرکت‌های گروه ۲۵٬۰۰۰؛ اصل تسهیلات دریافتی ۸٬۰۰۰؛ سود و کارمزد دریافتنی ثبت‌شده ۱٬۲۰۰.',
      'مانده دریافتنی از شرکت‌های تابعه ۷٬۵۰۰؛ مانده پرداختنی ۵٬۹۰۰؛ تهاتر ثبت‌شده ۱٬۰۰۰.',
      'فروش دارایی سرمایه‌ای ۴٬۰۰۰؛ هزینه ستاد و مدیریت گروه ۲٬۸۰۰.',
      'مبنای حقوقی: ماده ۱۰۵ و تبصره ۴ آن، ماده ۱۴۷ و ۱۴۸ و ماده ۱۶۹ مکرر قانون مالیات‌های مستقیم حسب مورد.',
      'سود سهام دریافتی از شرکت سرمایه‌پذیر طبق تبصره ۴ ماده ۱۰۵ مشمول مالیات دیگری نیست؛ سایر درآمدها باید مستقل بررسی شوند. ارقام فرضی و نتیجه منوط به اسناد و مقررات دوره است.',
    ].join('\\n');
    setState(() {
      holdingAuditSolved = correct;
      holdingAuditFeedback = correct
        ? 'رسیدگی درست انجام شد؛ سود سهام را از سایر درآمدها جدا کردی و حساب‌های گروه را با اسناد دو طرف سنجیدی.'
        : 'شش مدرک و پنج محور تصمیم‌گیری را کامل بررسی کن؛ سود سهام را با سود سپرده و خدمات مدیریت اشتباه نگیر.';
      if (correct) {
        lastAuditReport = report;
        _recordActiveCaseCompletion(report);
      }
    });
    if (correct) await _persistProgress();
  }

  void _openHealthcareAuditCase() {
    _markCaseStarted('city-open-healthcare-audit-case');
    setState(() {
      healthcareAuditOpen = true; healthcareAuditSolved = false;
      telecomAuditOpen = false; telecomAuditSolved = false;
      digitalAuditOpen = false; digitalAuditSolved = false;
      exportAuditOpen = false; exportAuditSolved = false;
      constructionAuditOpen = false; constructionAuditSolved = false;
      pharmaAuditOpen = false; pharmaAuditSolved = false;
      logisticsAuditOpen = false; logisticsAuditSolved = false;
      listedCompanyAuditOpen = false; insuranceAuditCaseOpen = false;
      bankAuditCaseOpen = false; contractorProgressAuditOpen = false;
      knowledgeBasedAuditCaseOpen = false; manufacturingAuditCaseOpen = false;
      importAuditCaseOpen = false; governmentContractCaseOpen = false;
      shellCompanyCaseOpen = false; vatChainCaseOpen = false;
      rentalTaxCaseOpen = false; contractorTaxCaseOpen = false;
      payrollAuditCaseOpen = false; vatAuditCaseOpen = false;
      invoiceNetworkCaseOpen = false; lossCompanyCaseOpen = false;
      relatedPartyCaseOpen = false; taxCrimeCaseOpen = false;
      exceptionalReviewOpen = false; councilReviewOpen = false;
      taxBoardCaseOpen = false; objectionCaseOpen = false;
      documentAuditOpen = false; complexAuditCaseOpen = false;
      forensicAuditCaseOpen = false; taxAdjustmentCaseOpen = false;
      practicalCaseOpen = false; auditWorksheetOpen = false;
      auditWorkflowOpen = false; caseOpen = false;
      _reviewedHealthcareDocs.clear();
      _healthcareRevenue = null; _healthcareVat = null;
      _healthcareDoctors = null; _healthcareCosts = null; _healthcareInvoices = null;
      healthcareAuditFeedback = null; feedback = null;
    });
  }

  Future<void> _checkHealthcareAuditCase() async {
    const revenue = 'درآمد بستری، ویزیت، جراحی، آزمایشگاه، تصویربرداری، توانبخشی، خدمات پرستاری و خدمات حمایتی را به تفکیک مرکز و نوع خدمت استخراج کن. سهم بیمه پایه و تکمیلی، پرداخت بیمار، فرانشیز، کسورات، برگشت و مطالبات معوق را جداگانه با اسناد پذیرش و قرارداد تطبیق بده؛ مبلغ صورتحساب با وجه وصول‌شده یکسان فرض نشود.';
    const vat = 'خدمات درمانی، تشخیصی و پیشگیری، توانبخشی و حمایتی موضوع جزء ۱ بند ب ماده ۹ قانون مالیات بر ارزش افزوده معاف‌اند. معافیت را به خدمت واجد شرایط محدود کن؛ فروش کالا، دارو و تجهیزات، اجاره، پارکینگ، اقامت یا خدمات جانبی را بدون بررسی حکم مستقل، خودکار معاف یا مشمول اعلام نکن. تفکیک درآمد و اسناد هر جریان ضروری است.';
    const doctors = 'قرارداد پزشک را از نظر رابطه استخدامی یا مستقل، تعهد حضور، شیفت، مسئولیت حرفه‌ای، نحوه پرداخت، سهم از تعرفه و کسورات بررسی کن. پرداخت حقوق و دستمزد مشمول فصل مالیات حقوق را از حق‌الزحمه خدمات مستقل تفکیک کن؛ صرف عنوان قرارداد یا صدور فاکتور، ماهیت رابطه را تعیین نمی‌کند. تکالیف کسر و پرداخت مالیات حقوق حسب مورد اعمال شود.';
    const costs = 'هزینه دارو و ملزومات، تجهیزات مصرفی، تعمیر و نگهداری، استهلاک دستگاه‌ها، خدمات آزمایشگاهی برون‌سپاری‌شده و پیمانکاران را با مصرف واقعی، موجودی، قرارداد، صورتحساب، پرداخت و ارتباط با فعالیت تطبیق بده. هزینه‌های مشترک بین خدمات معاف و مشمول را با مبنای مستند و قابل دفاع تخصیص بده؛ هزینه شخصی، فاقد سند یا غیرمرتبط را خودکار نپذیر.';
    const invoices = 'صورتحساب بیمار، بیمه‌گر و قرارداد سازمانی را با پرونده پذیرش، کد خدمت، تعرفه، کسورات، صورتحساب اصلاحی و ابطالی تطبیق بده. تکالیف سامانه مؤدیان را بر اساس شخصیت مؤدی، نوع فعالیت، مقررات و تسهیلات معتبر در دوره رسیدگی کنترل کن؛ رسید کارتخوان یا سند داخلی را بدون بررسی، جایگزین همه صورتحساب‌های لازم ندان.';
    final correct = _reviewedHealthcareDocs.length == 6 &&
      _healthcareRevenue == revenue && _healthcareVat == vat &&
      _healthcareDoctors == doctors && _healthcareCosts == costs &&
      _healthcareInvoices == invoices;
    final report = [
      'گزارش آموزشی رسیدگی مالیاتی بیمارستان و مرکز تشخیصی | پرونده ۱۴۰۵-۰۵۶',
      'مؤدی: گروه درمانی مهرآسا؛ دوره فرضی ۱۴۰۵؛ مبالغ میلیون ریال.',
      'بستری و جراحی ۳۸٬۰۰۰؛ تشخیص و آزمایشگاه ۱۶٬۰۰۰؛ توانبخشی و خدمات حمایتی ۷٬۰۰۰.',
      'مطالبات بیمه‌ای وصول‌نشده ۹٬۰۰۰؛ کسورات بیمه ۲٬۲۰۰؛ استرداد و اصلاح صورتحساب ۶۰۰.',
      'فروش دارو و ملزومات ۴٬۵۰۰؛ اجاره و خدمات جانبی ۱٬۸۰۰؛ سهم پزشکان و کادر درمان ۱۸٬۰۰۰.',
      'هزینه دارو و ملزومات ۸٬۰۰۰؛ تجهیزات و استهلاک ۵٬۰۰۰؛ خدمات برون‌سپاری ۲٬۵۰۰؛ حقوق و دستمزد ۹٬۰۰۰.',
      'مبنای قانونی: جزء ۱ بند ب ماده ۹ قانون مالیات بر ارزش افزوده؛ مواد ۸۲ تا ۸۶ و ۱۰۵ و مواد ۱۴۷ و ۱۴۸ قانون مالیات‌های مستقیم حسب مورد؛ قانون پایانه‌های فروشگاهی و سامانه مؤدیان.',
      'ارقام فرضی‌اند؛ تشخیص معافیت، مالیات حقوق، هزینه قابل قبول و تکالیف صورتحساب منوط به ماهیت رابطه و مستندات دوره است.',
    ].join('\\n');
    setState(() {
      healthcareAuditSolved = correct;
      healthcareAuditFeedback = correct
        ? 'رسیدگی درست انجام شد؛ گزارش آموزشی پرونده ذخیره شد.'
        : 'شش مدرک و پنج محور تصمیم‌گیری را کامل بررسی کن.';
      if (correct) {
        lastAuditReport = report;
        _recordActiveCaseCompletion(report);
      }
    });
    if (correct) await _persistProgress();
  }

  void _openTelecomAuditCase() {
    _markCaseStarted('city-open-telecom-audit-case');
    setState(() {
      telecomAuditOpen = true; telecomAuditSolved = false;
      digitalAuditOpen = false; digitalAuditSolved = false;
      exportAuditOpen = false; exportAuditSolved = false;
      constructionAuditOpen = false; constructionAuditSolved = false;
      pharmaAuditOpen = false; pharmaAuditSolved = false;
      logisticsAuditOpen = false; logisticsAuditSolved = false;
      listedCompanyAuditOpen = false; insuranceAuditCaseOpen = false;
      bankAuditCaseOpen = false; contractorProgressAuditOpen = false;
      knowledgeBasedAuditCaseOpen = false; manufacturingAuditCaseOpen = false;
      importAuditCaseOpen = false; governmentContractCaseOpen = false;
      shellCompanyCaseOpen = false; vatChainCaseOpen = false;
      rentalTaxCaseOpen = false; contractorTaxCaseOpen = false;
      payrollAuditCaseOpen = false; vatAuditCaseOpen = false;
      invoiceNetworkCaseOpen = false; lossCompanyCaseOpen = false;
      relatedPartyCaseOpen = false; taxCrimeCaseOpen = false;
      exceptionalReviewOpen = false; councilReviewOpen = false;
      taxBoardCaseOpen = false; objectionCaseOpen = false;
      documentAuditOpen = false; complexAuditCaseOpen = false;
      forensicAuditCaseOpen = false; taxAdjustmentCaseOpen = false;
      practicalCaseOpen = false; auditWorksheetOpen = false;
      auditWorkflowOpen = false; caseOpen = false;
      _reviewedTelecomDocs.clear();
      _telecomRevenue = null; _telecomInterconnect = null; _telecomVat = null;
      _telecomCosts = null; _telecomInvoices = null;
      telecomAuditFeedback = null; feedback = null;
    });
  }

  Future<void> _checkTelecomAuditCase() async {
    const revenue = 'درآمد اشتراک اینترنت و تلفن، بسته‌های مصرفی، فروش تجهیزات، نصب و راه‌اندازی، خدمات سازمانی و خدمات ارزش‌افزوده را جداگانه طبقه‌بندی کن. دوره ارائه خدمت، تمدید، مصرف واقعی، تخفیف، قطع سرویس، استرداد و قرارداد را با صورتحساب و دفتر کل تطبیق بده؛ پیش‌دریافت را بدون بررسی زمان تحقق، خودکار درآمد قطعی تلقی نکن.';
    const interconnect = 'درآمد و هزینه اتصال متقابل، رومینگ، پهنای باند عمده‌فروشی و تسهیم درآمد را با قرارداد اپراتورها، گزارش ترافیک، CDR، صورت‌حساب طرف مقابل، نرخ توافقی و تسویه ارزی/ریالی تطبیق بده. تهاتر دوطرفه را با درآمد و هزینه ناخالص اشتباه نگیر و اختلاف دوره ثبت را بررسی کن.';
    const vat = 'برای هر جریان، ماهیت واقعی خدمت یا کالا و حکم معافیت صریح ماده ۹ قانون مالیات بر ارزش افزوده را بررسی کن. عنوان مخابراتی یا اینترنتی به‌تنهایی دلیل معافیت نیست؛ فروش تجهیزات، نصب، خدمات جانبی و اشتراک را یکسان فرض نکن. نرخ و وضعیت فراخوان و تکالیف دوره معامله را کنترل کن و اعتبار خرید را به صورتحساب معتبر و فعالیت مشمول پیوند بده.';
    const costs = 'هزینه پهنای باند، اجاره دکل و فیبر، برق سایت، نگهداری شبکه، تجهیزات، پیمانکار نصب و حق‌السهم شرکای تجاری را با قرارداد، صورت‌کار فنی، صورت‌وضعیت، صورتحساب الکترونیکی، پرداخت و ارتباط با فعالیت تطبیق بده. استهلاک تجهیزات ملکی را از اجاره و خدمات جاری جدا کن؛ هزینه فاقد صورتحساب را طبق تبصره‌های مربوط ماده ۲ قانون پایانه‌ها و مستندات کارپوشه بررسی کن.';
    const invoices = 'صورتحساب‌های اشتراک و فروش خدمت را با شناسه یکتای مالیاتی، شناسه کالا/خدمت، شماره مشترک، دوره مصرف، صورتحساب تجمیعی مجاز، اصلاحی و ابطالی تطبیق بده. رسید پرداخت یا گزارش مصرف به‌تنهایی جایگزین صورتحساب در همه موارد نیست؛ تکالیف سامانه مؤدیان و استثناهای قانونی را برای دوره مورد رسیدگی احراز کن.';
    final correct = _reviewedTelecomDocs.length == 6 &&
      _telecomRevenue == revenue && _telecomInterconnect == interconnect &&
      _telecomVat == vat && _telecomCosts == costs && _telecomInvoices == invoices;
    final report = [
      'گزارش آموزشی رسیدگی مالیاتی اپراتور ارتباطات و اینترنت | پرونده ۱۴۰۵-۰۵۵',
      'مؤدی: شرکت ارتباطات فراگیر؛ دوره فرضی ۱۴۰۵؛ مبالغ میلیون ریال.',
      'اشتراک و بسته‌های مصرفی ۲۸٬۰۰۰؛ خدمات سازمانی و پهنای باند ۱۲٬۰۰۰؛ فروش تجهیزات ۵٬۰۰۰؛ نصب و پشتیبانی ۳٬۰۰۰.',
      'درآمد اتصال متقابل و رومینگ ۴٬۵۰۰؛ هزینه اتصال متقابل ۳٬۲۰۰؛ تخفیف و استرداد ۱٬۱۰۰.',
      'هزینه اجاره دکل و فیبر ۴٬۰۰۰؛ برق و نگهداری ۲٬۲۰۰؛ تجهیزات شبکه ۶٬۰۰۰؛ پیمانکار نصب ۱٬۸۰۰.',
      'محورهای قانونی: مواد ۱۰۵، ۱۴۷ و ۱۴۸ قانون مالیات‌های مستقیم؛ مواد ۹ و ۱۷ قانون مالیات بر ارزش افزوده؛ مواد ۴ و ۵ قانون پایانه‌های فروشگاهی و تبصره‌های مرتبط ماده ۲ اصلاحی.',
      'معافیت ارزش افزوده صرفاً با احراز انطباق دقیق خدمت با حکم قانونی اعمال می‌شود؛ ارقام فرضی و گزارش آموزشی است.',
    ].join('\\n');
    setState(() {
      telecomAuditSolved = correct;
      telecomAuditFeedback = correct
        ? 'رسیدگی درست انجام شد؛ گزارش آموزشی پرونده ذخیره شد.'
        : 'شش مدرک و پنج محور تصمیم‌گیری را کامل بررسی کن.';
      if (correct) {
        lastAuditReport = report;
        _recordActiveCaseCompletion(report);
      }
    });
    if (correct) await _persistProgress();
  }

  void _openDigitalAuditCase() {
    _markCaseStarted('city-open-digital-audit-case');
    setState(() {
      digitalAuditOpen = true; digitalAuditSolved = false;
      exportAuditOpen = false; exportAuditSolved = false;
      constructionAuditOpen = false; constructionAuditSolved = false;
      pharmaAuditOpen = false; pharmaAuditSolved = false;
      logisticsAuditOpen = false; logisticsAuditSolved = false;
      listedCompanyAuditOpen = false; insuranceAuditCaseOpen = false;
      bankAuditCaseOpen = false; contractorProgressAuditOpen = false;
      knowledgeBasedAuditCaseOpen = false; manufacturingAuditCaseOpen = false;
      importAuditCaseOpen = false; governmentContractCaseOpen = false;
      shellCompanyCaseOpen = false; vatChainCaseOpen = false;
      rentalTaxCaseOpen = false; contractorTaxCaseOpen = false;
      payrollAuditCaseOpen = false; vatAuditCaseOpen = false;
      invoiceNetworkCaseOpen = false; lossCompanyCaseOpen = false;
      relatedPartyCaseOpen = false; taxCrimeCaseOpen = false;
      exceptionalReviewOpen = false; councilReviewOpen = false;
      taxBoardCaseOpen = false; objectionCaseOpen = false;
      documentAuditOpen = false; complexAuditCaseOpen = false;
      forensicAuditCaseOpen = false; taxAdjustmentCaseOpen = false;
      practicalCaseOpen = false; auditWorksheetOpen = false;
      auditWorkflowOpen = false; caseOpen = false;
      _reviewedDigitalDocs.clear();
      _digitalRevenue = null; _digitalGateway = null; _digitalVat = null;
      _digitalCosts = null; _digitalInvoices = null;
      digitalAuditFeedback = null; feedback = null;
    });
  }

  Future<void> _checkDigitalAuditCase() async {
    const revenue = 'درآمد را به تفکیک اشتراک و تمدید، فروش نرم‌افزار و مجوز استفاده، خدمات ابری و میزبانی، پشتیبانی و پیاده‌سازی، تبلیغات و کارمزد واسطه‌گری طبقه‌بندی کن. تاریخ تحقق، دوره ارائه خدمت، قرارداد، صورتحساب، لغو و استرداد را تطبیق بده؛ کل گردش وجوه پلتفرم را بدون تفکیک وجوه متعلق به فروشندگان ثالث، درآمد خود شرکت فرض نکن.';
    const gateway = 'گزارش درگاه و پرداخت‌یار را با شناسه تراکنش، سفارش، صورتحساب، برگشت وجه، کارمزد، تسویه بانکی و دفتر کل تطبیق بده. وجوه وصولی به نمایندگی از فروشندگان یا وجوه قابل استرداد مشتریان را از درآمد و بدهی‌های خود شرکت تفکیک کن؛ اختلاف تاریخ تسویه یا کارمزد به‌تنهایی فروش پنهان نیست.';
    const vat = 'نرم‌افزار، اشتراک، میزبانی، پشتیبانی، تبلیغات و خدمات دیجیتال را بر اساس ماهیت واقعی و شناسه کالا/خدمت و مقررات دوره بررسی کن؛ صرف عنوان فناوری یا نرم‌افزار موجب معافیت نیست. فقط مواردی که صریحاً در ماده ۹ یا قانون خاص معاف شده‌اند معاف‌اند. اعتبار مالیات خرید نیز به صورتحساب معتبر، فعالیت مشمول و شرایط قانونی وابسته است؛ نرخ را برای تاریخ معامله کنترل کن و ثابت فرض نکن.';
    const costs = 'هزینه تبلیغات، زیرساخت ابری، سرور، توسعه نرم‌افزار، پیمانکار، حقوق و دستمزد و خرید ارزی را با قرارداد، خروجی خدمت، صورتحساب الکترونیکی، پرداخت و ارتباط با فعالیت تطبیق بده. طبق تبصره ۵ ماده ۲ قانون پایانه‌های فروشگاهی، اصل بر پذیرش هزینه دارای صورتحساب الکترونیکی است؛ هزینه‌های فاقد امکان صدور صورتحساب مانند برخی هزینه‌های ارزی یا واردات، باید طبق تبصره ۷ و از مسیر کارپوشه تجاری اعلام و بررسی شوند.';
    const invoices = 'صورتحساب‌های اشتراک و فروش خدمت را با شناسه یکتای مالیاتی، شناسه کالا/خدمت، خریدار، دوره خدمت، اصلاحی، ابطالی و برگشت از فروش تطبیق بده. درآمدهایی که امکان صدور صورتحساب الکترونیکی ندارند نیز در موارد مقرر باید در سامانه مؤدیان ثبت شوند. داده‌های سامانه اصل بر صحت دارند مگر خلاف آن اثبات شود؛ مغایرت سیستمی را پیش از احراز، تخلف قطعی تلقی نکن.';
    final correct = _reviewedDigitalDocs.length == 6 &&
      _digitalRevenue == revenue && _digitalGateway == gateway &&
      _digitalVat == vat && _digitalCosts == costs && _digitalInvoices == invoices;
    final report = [
      'گزارش آموزشی رسیدگی مالیاتی شرکت فناوری و کسب‌وکار دیجیتال | پرونده ۱۴۰۵-۰۵۴',
      'مؤدی: شرکت راهکارهای دیجیتال نوآور؛ دوره فرضی ۱۴۰۵؛ مبالغ میلیون ریال.',
      'اشتراک و تمدید ۹٬۰۰۰؛ مجوز نرم‌افزار و خدمات ابری ۶٬۰۰۰؛ پشتیبانی و پیاده‌سازی ۳٬۰۰۰.',
      'تبلیغات ۲٬۰۰۰؛ کارمزد واسطه‌گری ۱٬۵۰۰؛ وجوه وصول‌شده برای فروشندگان ثالث ۴٬۰۰۰.',
      'تسویه درگاه ۲۰٬۰۰۰؛ برگشت وجه مشتریان ۵۰۰؛ کارمزد پرداخت‌یار ۳۰۰.',
      'هزینه سرور و زیرساخت ۲٬۰۰۰؛ توسعه و پیمانکار ۳٬۰۰۰؛ تبلیغات ۱٬۵۰۰؛ حقوق و دستمزد ۲٬۵۰۰.',
      'ماده ۵ قانون پایانه‌های فروشگاهی، تبصره‌های ۵ و ۷ ماده ۲ اصلاحی، مواد ۹ و ۱۷ قانون ارزش افزوده و مواد ۱۰۵، ۱۴۷ و ۱۴۸ قانون مالیات‌های مستقیم حسب مورد بررسی شوند.',
      'ارقام فرضی‌اند؛ تعیین مالیات و اعتبار خرید منوط به طبقه‌بندی خدمت، صورتحساب، دوره و مقررات لازم‌الاجراست.',
    ].join('\\n');
    setState(() {
      digitalAuditSolved = correct;
      digitalAuditFeedback = correct
        ? 'رسیدگی درست انجام شد؛ گزارش آموزشی پرونده ذخیره شد.'
        : 'شش مدرک و پنج محور تصمیم‌گیری را کامل بررسی کن.';
      if (correct) {
        lastAuditReport = report;
        _recordActiveCaseCompletion(report);
      }
    });
    if (correct) await _persistProgress();
  }

  void _openExportAuditCase() {
    _markCaseStarted('city-open-export-audit-case');
    setState(() {
      exportAuditOpen = true; exportAuditSolved = false;
      constructionAuditOpen = false; constructionAuditSolved = false;
      pharmaAuditOpen = false; pharmaAuditSolved = false;
      logisticsAuditOpen = false; logisticsAuditSolved = false;
      listedCompanyAuditOpen = false; insuranceAuditCaseOpen = false;
      bankAuditCaseOpen = false; contractorProgressAuditOpen = false;
      knowledgeBasedAuditCaseOpen = false; manufacturingAuditCaseOpen = false;
      importAuditCaseOpen = false; governmentContractCaseOpen = false;
      shellCompanyCaseOpen = false; vatChainCaseOpen = false;
      rentalTaxCaseOpen = false; contractorTaxCaseOpen = false;
      payrollAuditCaseOpen = false; vatAuditCaseOpen = false;
      invoiceNetworkCaseOpen = false; lossCompanyCaseOpen = false;
      relatedPartyCaseOpen = false; taxCrimeCaseOpen = false;
      exceptionalReviewOpen = false; councilReviewOpen = false;
      taxBoardCaseOpen = false; objectionCaseOpen = false;
      documentAuditOpen = false; complexAuditCaseOpen = false;
      forensicAuditCaseOpen = false; taxAdjustmentCaseOpen = false;
      practicalCaseOpen = false; auditWorksheetOpen = false;
      auditWorkflowOpen = false; caseOpen = false;
      _reviewedExportDocs.clear();
      _exportGoods = null; _exportRate = null; _exportVat = null;
      _exportCurrency = null; _exportImport = null;
      exportAuditFeedback = null; feedback = null;
    });
  }

  Future<void> _checkExportAuditCase() async {
    const goods = 'صادرات را با پروانه سبز گمرکی/گواهی خروج، اظهارنامه، بارنامه، اسناد حمل، قرارداد، صورتحساب الکترونیکی صادرات و وصول وجه تطبیق بده. صادرات عبوری، صادرات قطعی و برگشت کالا را از هم جدا کن و شماره کوتاژ و مقدار و ارزش کالا را بین اسناد تطبیق بده.';
    const rate = 'ماده ۱۴۱ قانون مالیات‌های مستقیم، ۱۰۰ درصد درآمد صادرات خدمات، کالاهای غیرنفتی و محصولات بخش کشاورزی را با نرخ صفر مشمول می‌کند؛ برای صادرات مواد خام و کالاهای واسطه‌ای نیمه‌خام، حکم ۲۰ درصد درآمد با نرخ صفر است. ماهیت کالا و قرار گرفتن آن در فهرست مصوب را احراز کن؛ نرخ صفر به معنی معافیت از تکالیف اظهار و ارائه اسناد نیست و درآمد کتمان‌شده را پوشش نمی‌دهد.';
    const vat = 'طبق ماده ۱۰ قانون مالیات بر ارزش افزوده، صادرات کالا با پروانه سبز گمرکی یا برگ خروج و صادرات خدمات با مدارک مقرر قانونی از مالیات و عوارض معاف است و مالیات و عوارض خرید نهاده‌های مربوط مسترد می‌شود. با این حال تبصره ۲ ماده ۱۰ استرداد مالیات و عوارض خرید برای صادرات مواد خام و مواد اولیه تولیدِ مذکور در فهرست ماده ۱۴۱ را ممنوع کرده است؛ بنابراین نوع کالا و فهرست قانونی را کنترل کن.';
    const currency = 'درآمد صادرات و سود تسعیر ارز که امکان صدور صورتحساب الکترونیکی موضوع ماده ۵ قانون پایانه‌های فروشگاهی را ندارند نیز باید در سامانه مؤدیان ثبت شوند. رفع تعهد ارزی، بازگشت ارز و مهلت‌ها را بر اساس مقررات ارزی و بخشنامه‌های لازم‌الاجرا در تاریخ معامله و اسناد بانک مرکزی بررسی کن؛ صرف اختلاف زمان یا نرخ تسعیر، بدون بررسی مبنا و دوره، دلیل کتمان فروش نیست.';
    const imports = 'برای واردات، پروفرما، ثبت سفارش، اظهارنامه و پروانه ترخیص، قبض انبار، اسناد پرداخت حقوق ورودی و مالیات ارزش افزوده، حمل و انتقال به انبار و ثبت خرید را تطبیق بده. مالیات ارزش افزوده واردات فقط با احراز پرداخت واقعی، هویت واردکننده، فعالیت مشمول و شرایط قانونی اعتبار مالیاتی قابل بررسی است؛ حقوق ورودی و هزینه‌های مستقیم خرید را از مالیات قابل استرداد تفکیک کن.';
    final correct = _reviewedExportDocs.length == 6 &&
      _exportGoods == goods && _exportRate == rate && _exportVat == vat &&
      _exportCurrency == currency && _exportImport == imports;
    final report = [
      'گزارش آموزشی رسیدگی مالیاتی شرکت صادراتی و وارداتی | پرونده ۱۴۰۵-۰۵۳',
      'مؤدی: شرکت بازرگانی بین‌الملل سپهر؛ دوره فرضی ۱۴۰۵؛ مبالغ میلیون ریال.',
      'صادرات کالای غیرنفتی ۲۴٬۰۰۰؛ صادرات مواد خام و واسطه‌ای نیمه‌خام ۶٬۰۰۰؛ خدمات صادراتی ۳٬۰۰۰.',
      'واردات مواد اولیه ۱۲٬۰۰۰؛ حقوق ورودی ۲٬۴۰۰؛ مالیات ارزش افزوده پرداخت‌شده گمرکی ۱٬۴۴۰.',
      'وصول ارزی ثبت‌شده ۲۸٬۰۰۰؛ مانده مطالبات ارزی و تسویه‌نشده ۵٬۰۰۰؛ اختلاف تسعیر ثبت‌شده ۷۰۰.',
      'مواد ۱۴۱ قانون مالیات‌های مستقیم و ۱۰ قانون مالیات بر ارزش افزوده با احراز فهرست کالا، اسناد خروج، شرایط صادرات خدمات و ممنوعیت استرداد نهاده‌های مشمول تبصره ۲ بررسی شوند.',
      'ارقام فرضی‌اند؛ تعیین نرخ صفر، استرداد اعتبار و وضعیت تعهد ارزی منوط به اسناد و مقررات لازم‌الاجرا در دوره مربوط است.',
    ].join('\\n');
    setState(() {
      exportAuditSolved = correct;
      exportAuditFeedback = correct
        ? 'رسیدگی درست انجام شد؛ گزارش آموزشی پرونده ذخیره شد.'
        : 'شش مدرک و پنج محور تصمیم‌گیری را کامل بررسی کن.';
      if (correct) {
        lastAuditReport = report;
        _recordActiveCaseCompletion(report);
      }
    });
    if (correct) await _persistProgress();
  }

  void _openConstructionAuditCase() {
    _markCaseStarted('city-open-construction-audit-case');
    setState(() {
      constructionAuditOpen = true; constructionAuditSolved = false;
      pharmaAuditOpen = false; pharmaAuditSolved = false;
      logisticsAuditOpen = false; logisticsAuditSolved = false;
      listedCompanyAuditOpen = false; insuranceAuditCaseOpen = false;
      bankAuditCaseOpen = false; contractorProgressAuditOpen = false;
      knowledgeBasedAuditCaseOpen = false; manufacturingAuditCaseOpen = false;
      importAuditCaseOpen = false; governmentContractCaseOpen = false;
      shellCompanyCaseOpen = false; vatChainCaseOpen = false;
      rentalTaxCaseOpen = false; contractorTaxCaseOpen = false;
      payrollAuditCaseOpen = false; vatAuditCaseOpen = false;
      invoiceNetworkCaseOpen = false; lossCompanyCaseOpen = false;
      relatedPartyCaseOpen = false; taxCrimeCaseOpen = false;
      exceptionalReviewOpen = false; councilReviewOpen = false;
      taxBoardCaseOpen = false; objectionCaseOpen = false;
      documentAuditOpen = false; complexAuditCaseOpen = false;
      forensicAuditCaseOpen = false; taxAdjustmentCaseOpen = false;
      practicalCaseOpen = false; auditWorksheetOpen = false;
      auditWorkflowOpen = false; caseOpen = false;
      _reviewedConstructionDocs.clear();
      _constructionSales = null; _constructionCost = null;
      _constructionPartner = null; _constructionVat = null;
      _constructionTransfer = null; constructionAuditFeedback = null;
      feedback = null;
    });
  }

  Future<void> _checkConstructionAuditCase() async {
    const sales = 'پیش‌فروش و فروش قطعی را بر اساس قرارداد، الحاقیه، تاریخ تحقق، صورت‌حساب‌ها، دریافت‌ها و تحویل واحد تطبیق بده. پیش‌دریافت به‌تنهایی و بدون بررسی شرایط قرارداد و مقررات، معادل درآمد قطعی یا فروش پنهان نیست؛ واحدهای فروخته‌شده، فسخ‌شده و مانده تعهدات جداگانه ردیابی شوند.';
    const cost = 'بهای تمام‌شده هر پروژه را با زمین، مصالح، دستمزد، پیمانکاران، هزینه‌های مستقیم و سهم مستند سربار تطبیق بده. هزینه‌های مشترک بین پروژه‌ها بر مبنای منطقی و ثابت تخصیص یابد؛ هزینه فاقد سند، شخصی یا مربوط به پروژه دیگر خودکار قابل قبول نیست. موجودی کار در جریان ساخت و واحدهای تکمیل‌شده با صورت‌وضعیت و گزارش پیشرفت تطبیق داده شوند.';
    const partner = 'در مشارکت در ساخت، سهم مالک زمین و سازنده، آورده هر طرف، تعهدات ساخت، واحدهای تخصیصی، قدرالسهم و زمان انتقال را از قرارداد و الحاقیه‌ها استخراج کن. صرف عنوان مشارکت یا تقسیم واحدها، ماهیت مالیاتی و زمان شناسایی درآمد را تعیین نمی‌کند؛ واقعیت اقتصادی، مالکیت، تعهدات و اسناد انتقال ملاک بررسی است.';
    const vat = 'انتقال قطعی اموال غیرمنقول در چارچوب بند مربوط ماده ۹ قانون مالیات بر ارزش افزوده از معافیت برخوردار است؛ اما خدمات مستقل ساختمانی، پیمانکاری، مدیریت پروژه و مصالح فروخته‌شده جداگانه و با توجه به ماهیت معامله بررسی می‌شوند. معافیت انتقال ملک را به تمام اجزای قرارداد تعمیم نده و اعتبار مالیات خرید را نیز خودکار فرض نکن.';
    const transfer = 'ماده ۷۷ قانون مالیات‌های مستقیم درآمد اشخاص حقیقی و حقوقی ناشی از ساخت و فروش ساختمان را حسب مورد تابع مقررات مالیات بر درآمد می‌داند. تبصره ۱ آن برای اولین نقل‌وانتقال ساختمان‌های مشمول، مالیات علی‌الحساب ۱۰ درصد ارزش معاملاتی مقرر کرده که مالیات قطعی پس از رسیدگی تعیین می‌شود؛ شمول تبصره‌ها، استثناها، پایان‌کار و شهر محل پروژه را احراز کن. مالیات نقل‌وانتقال قطعی ماده ۵۹ را با مالیات عملکرد ماده ۷۷ یکی نگیر.';
    final correct = _reviewedConstructionDocs.length == 6 &&
      _constructionSales == sales && _constructionCost == cost &&
      _constructionPartner == partner && _constructionVat == vat &&
      _constructionTransfer == transfer;
    final report = [
      'گزارش آموزشی رسیدگی مالیاتی شرکت ساختمانی و انبوه‌ساز | پرونده ۱۴۰۵-۰۵۲',
      'مؤدی: شرکت عمران و انبوه‌سازی آفتاب؛ دوره فرضی ۱۴۰۵؛ مبالغ میلیون ریال.',
      'فروش و پیش‌فروش ثبت‌شده ۴۸٬۰۰۰؛ پیش‌دریافت‌های مرتبط ۱۲٬۰۰۰؛ برگشت و فسخ قرارداد ۲٬۰۰۰.',
      'هزینه زمین و آماده‌سازی ۸٬۰۰۰؛ مصالح ۱۵٬۰۰۰؛ پیمانکاران ۹٬۰۰۰؛ دستمزد و سربار مستند ۵٬۰۰۰.',
      'قرارداد مشارکت در ساخت: سهم مالک ۴۰٪ و سازنده ۶۰٪؛ تخصیص واحدها و تعهدات باید از قرارداد و اسناد انتقال احراز شود.',
      'ماده ۷۷ و تبصره ۱، ماده ۵۹ قانون مالیات‌های مستقیم و بند مربوط ماده ۹ قانون مالیات بر ارزش افزوده با تفکیک موضوع و شرایط اعمال بررسی شوند.',
      'ارقام آموزشی‌اند؛ مالیات قطعی بدون بررسی قرارداد، وضعیت پایان‌کار، ارزش معاملاتی و مقررات دوره قابل محاسبه نیست.',
    ].join('\\n');
    setState(() {
      constructionAuditSolved = correct;
      constructionAuditFeedback = correct
        ? 'رسیدگی درست انجام شد؛ گزارش آموزشی پرونده ذخیره شد.'
        : 'شش مدرک و پنج محور تصمیم‌گیری را کامل بررسی کن.';
      if (correct) {
        lastAuditReport = report;
        _recordActiveCaseCompletion(report);
      }
    });
    if (correct) await _persistProgress();
  }

  void _openPharmaAuditCase() {
    _markCaseStarted('city-open-pharma-audit-case');
    setState(() {
      pharmaAuditOpen = true; pharmaAuditSolved = false;
      logisticsAuditOpen = false; logisticsAuditSolved = false;
      listedCompanyAuditOpen = false; insuranceAuditCaseOpen = false;
      bankAuditCaseOpen = false; contractorProgressAuditOpen = false;
      knowledgeBasedAuditCaseOpen = false; manufacturingAuditCaseOpen = false;
      importAuditCaseOpen = false; governmentContractCaseOpen = false;
      shellCompanyCaseOpen = false; vatChainCaseOpen = false;
      rentalTaxCaseOpen = false; contractorTaxCaseOpen = false;
      payrollAuditCaseOpen = false; vatAuditCaseOpen = false;
      invoiceNetworkCaseOpen = false; lossCompanyCaseOpen = false;
      relatedPartyCaseOpen = false; taxCrimeCaseOpen = false;
      exceptionalReviewOpen = false; councilReviewOpen = false;
      taxBoardCaseOpen = false; objectionCaseOpen = false;
      documentAuditOpen = false; complexAuditCaseOpen = false;
      forensicAuditCaseOpen = false; taxAdjustmentCaseOpen = false;
      practicalCaseOpen = false; auditWorksheetOpen = false;
      auditWorkflowOpen = false; caseOpen = false;
      _reviewedPharmaDocs.clear();
      _pharmaSales = null; _pharmaVat = null; _pharmaInventory = null;
      _pharmaMarketing = null; _pharmaDistribution = null;
      pharmaAuditFeedback = null; feedback = null;
    });
  }

  Future<void> _checkPharmaAuditCase() async {
    const sales = 'فروش ناخالص دارو و اقلام درمانی ۱۸٬۰۰۰، برگشت از فروش ۸۰۰ و تخفیفات مستند ۴۰۰ میلیون ریال است؛ فروش خالص محاسباتی ۱۶٬۸۰۰ میلیون ریال می‌شود. برگشت و تخفیف را با صورتحساب ارجاعی/اصلاحی، شناسه صورتحساب اصلی، رسید انبار و تسویه مشتری تطبیق بده.';
    const vat = 'بند ۱۵ ماده ۹ قانون مالیات بر ارزش افزوده، انواع دارو و واکسن انسانی و دامی، لوازم مصرفی درمانی و لوازم توانبخشی را معاف می‌کند. انطباق دقیق کالا با عنوان قانونی و شناسه کالا/خدمت را احراز کن؛ تجهیزات پزشکی را صرفاً به دلیل نام یا مصرف درمانی خودکار مشمول این بند ندان. معافیت عرضه به معنی اعتبار خودکار مالیات خرید مرتبط نیست؛ اعتبار خرید و هزینه‌های مشترک را طبق مواد ۸ و ۹ تفکیک کن.';
    const inventory = 'موجودی اول دوره ۲٬۰۰۰، خرید ۹٬۰۰۰، موجودی پایان دوره سالم ۲٬۵۰۰ و کالای منقضی/امحاءشده ۵۰۰ میلیون ریال است. گردش مقداری و ریالی، بچ/سری ساخت، تاریخ انقضا، صورتجلسه امحاء، مجوزهای لازم، برگشت به تأمین‌کننده و پوشش بیمه را بررسی کن. کالای منقضی‌شده صرف ثبت حسابداری خودکار هزینه قابل قبول نیست و نباید در بهای تمام‌شده و ضایعات دوباره منظور شود.';
    const marketing = 'هزینه تبلیغات و بازاریابی ۶۰۰ میلیون ریال است. قرارداد رسانه/نماینده، محتوای تبلیغ، مجوزهای لازم، گزارش انتشار، صورتحساب الکترونیکی، پرداخت و ارتباط با فعالیت مؤسسه را کنترل کن. تبلیغات محصول دارویی یا پزشکی علاوه بر مواد ۱۴۷ و ۱۴۸ قانون مالیات‌های مستقیم باید با محدودیت‌ها و مجوزهای تخصصی تبلیغات سلامت سنجیده شود؛ صرف پرداخت وجه دلیل پذیرش هزینه نیست.';
    const distribution = 'فروش به شرکت‌های پخش ۱۲٬۰۰۰ میلیون ریال و مانده مطالبات پایان دوره ۱٬۵۰۰ میلیون ریال است. فاکتور، حواله خروج، رسید انبار پخش، سری ساخت، برگشت از پخش، تخفیف حجمی، پورسانت و وصول بانکی را تطبیق بده. اختلاف سامانه‌ای به‌تنهایی اثبات فروش پنهان یا معامله صوری نیست.';
    final correct = _reviewedPharmaDocs.length == 6 &&
      _pharmaSales == sales && _pharmaVat == vat &&
      _pharmaInventory == inventory && _pharmaMarketing == marketing &&
      _pharmaDistribution == distribution;
    final report = [
      'گزارش آموزشی رسیدگی مالیاتی شرکت دارویی و پخش تجهیزات پزشکی | پرونده ۱۴۰۵-۰۵۱',
      'مؤدی: شرکت دارویی و پخش درمان‌گستر؛ دوره فرضی ۱۴۰۵؛ مبالغ میلیون ریال.',
      'فروش ناخالص ۱۸٬۰۰۰؛ برگشت ۸۰۰؛ تخفیف ۴۰۰؛ فروش خالص محاسباتی ۱۶٬۸۰۰.',
      'خرید ۹٬۰۰۰؛ موجودی اول دوره ۲٬۰۰۰؛ موجودی پایان دوره سالم ۲٬۵۰۰؛ کالای منقضی/امحاءشده ۵۰۰.',
      'تبلیغات و بازاریابی ۶۰۰؛ فروش به شرکت‌های پخش ۱۲٬۰۰۰؛ مطالبات پایان دوره ۱٬۵۰۰.',
      'بند ۱۵ ماده ۹ قانون مالیات بر ارزش افزوده شامل انواع دارو و واکسن، لوازم مصرفی درمانی و لوازم توانبخشی است؛ تشخیص دامنه معافیت بر اساس ماهیت و شناسه دقیق کالا انجام شود.',
      'هزینه‌ها و امحاء کالا با مواد ۱۴۷ و ۱۴۸ قانون مالیات‌های مستقیم، اسناد مثبته و جلوگیری از دوباره‌شماری بررسی شود.',
      'این گزارش آموزشی است و جایگزین بررسی اسناد واقعی و مقررات تخصصی سلامت و مالیات نیست.',
    ].join('\\n');
    setState(() {
      pharmaAuditSolved = correct;
      pharmaAuditFeedback = correct ? 'رسیدگی درست انجام شد؛ گزارش آموزشی پرونده ذخیره شد.' : 'شش مدرک و پنج محور تصمیم‌گیری را با دقت بررسی کن.';
      if (correct) {
        lastAuditReport = report;
        _recordActiveCaseCompletion(report);
      }
    });
    if (correct) await _persistProgress();
  }

  void _openLogisticsAuditCase() {
    _markCaseStarted('city-open-logistics-audit-case');
    setState(() {
      logisticsAuditOpen = true; logisticsAuditSolved = false;
      listedCompanyAuditOpen = false; insuranceAuditCaseOpen = false;
      bankAuditCaseOpen = false; contractorProgressAuditOpen = false;
      knowledgeBasedAuditCaseOpen = false; manufacturingAuditCaseOpen = false;
      importAuditCaseOpen = false; governmentContractCaseOpen = false;
      shellCompanyCaseOpen = false; vatChainCaseOpen = false;
      rentalTaxCaseOpen = false; contractorTaxCaseOpen = false;
      payrollAuditCaseOpen = false; vatAuditCaseOpen = false;
      invoiceNetworkCaseOpen = false; lossCompanyCaseOpen = false;
      relatedPartyCaseOpen = false; taxCrimeCaseOpen = false;
      exceptionalReviewOpen = false; councilReviewOpen = false;
      taxBoardCaseOpen = false; objectionCaseOpen = false;
      documentAuditOpen = false; complexAuditCaseOpen = false;
      forensicAuditCaseOpen = false; taxAdjustmentCaseOpen = false;
      practicalCaseOpen = false; auditWorksheetOpen = false;
      auditWorkflowOpen = false; caseOpen = false;
      _reviewedLogisticsDocs.clear();
      _logisticsRevenue = null; _logisticsVat = null; _logisticsCosts = null;
      _logisticsSubcontract = null; _logisticsReconcile = null;
      logisticsAuditFeedback = null; feedback = null;
    });
  }

  Future<void> _checkLogisticsAuditCase() async {
    const revenue = 'درآمد حمل داخلی و بین‌المللی را از روی بارنامه، قرارداد، مسیر، وزن/تناژ، نرخ حمل، صورت‌وضعیت و وصول بانکی تفکیک کن. جمع درآمد ثبت‌شده ۱۵٬۰۰۰ میلیون ریال است؛ اختلاف ۴۵۰ میلیون ریالی بارنامه‌ها با دفتر فروش را موردی ردیابی کن و تا تعیین علت، آن را درآمد قطعی کتمان‌شده یا خطای قطعی فرض نکن.';
    const vat = 'جزء ۱۳ بند «ب» ماده ۹ قانون مالیات بر ارزش افزوده، خدمات حمل‌ونقل بار و مسافر درون‌شهری و برون‌شهری و بین‌المللی جاده‌ای، ریلی و دریایی را معاف می‌کند. قانون تفسیر مصوب ۱۴۰۴/۰۲/۰۳ تصریح کرده صدور بارنامه توسط شرکت‌ها و مؤسسات حمل‌ونقل نیز مشمول همین معافیت است. نوع خدمت و ماهیت واقعی دریافتی را احراز کن؛ خدمات مستقل جانبی را خودکار حمل‌ونقل معاف تلقی نکن.';
    const costs = 'هزینه سوخت ۲٬۴۰۰، تعمیر و نگهداری ۹۰۰ و اجاره ناوگان ۱٬۲۰۰ میلیون ریال است. ارتباط هزینه با فعالیت، دوره وقوع، اسناد پرداخت، پیمایش و مصرف، مالکیت/اجاره وسیله نقلیه و مدارک مثبته را بررسی کن. مواد ۱۴۷ و ۱۴۸ قانون مالیات‌های مستقیم ملاک هزینه قابل قبول‌اند؛ ثبت حسابداری یا پرداخت بانکی به‌تنهایی کافی نیست. استهلاک ناوگان ملکی را از اجاره ناوگان تفکیک کن.';
    const subcontract = 'پرداخت به رانندگان و شرکت‌های حمل فرعی ۳٬۶۰۰ میلیون ریال است. قرارداد، بارنامه، هویت حمل‌کننده، مسیر و تحویل کالا، صورتحساب الکترونیکی یا مستند قانونی جایگزین، تسویه بانکی و ثبت درآمد/هزینه طرفین را تطبیق بده. صرف پرداخت وجه یا وجود قرارداد، انجام واقعی حمل و پذیرش هزینه را ثابت نمی‌کند؛ همچنین از عنوان پیمانکاری به‌تنهایی مالیات تکلیفی پنج‌درصدی نتیجه نگیر.';
    const reconcile = 'اطلاعات بارنامه و صورت‌وضعیت حمل‌ونقل از جمله داده‌های معاملاتی قابل تبادل بین دستگاه‌ها و سازمان مالیاتی است. بارنامه‌ها را با صورتحساب‌های الکترونیکی، کارپوشه، قرارداد، باسکول، GPS/گزارش ناوگان، رسید تحویل، برگشت بار و گردش بانکی تطبیق بده. در صورت مغایرت، علت‌هایی مانند ابطال، اصلاح، حمل برگشتی، حمل چندمرحله‌ای یا ثبت در دوره متفاوت را بررسی و نتیجه را مستند کن.';
    final correct = _reviewedLogisticsDocs.length == 6 &&
      _logisticsRevenue == revenue && _logisticsVat == vat &&
      _logisticsCosts == costs && _logisticsSubcontract == subcontract &&
      _logisticsReconcile == reconcile;
    final report = [
      'گزارش آموزشی رسیدگی مالیاتی حمل‌ونقل و لجستیک | پرونده ۱۴۰۵-۰۵۰',
      'مؤدی: شرکت حمل‌ونقل و لجستیک راه‌گستر؛ دوره فرضی ۱۴۰۵؛ تمام مبالغ میلیون ریال.',
      'درآمد حمل داخلی و بین‌المللی: ۱۵٬۰۰۰؛ مغایرت اولیه بارنامه با دفتر فروش: ۴۵۰.',
      'هزینه سوخت: ۲٬۴۰۰؛ تعمیر و نگهداری: ۹۰۰؛ اجاره ناوگان: ۱٬۲۰۰؛ پرداخت به حمل‌کنندگان فرعی: ۳٬۶۰۰.',
      'خدمات حمل‌ونقل موضوع جزء ۱۳ بند «ب» ماده ۹ قانون مالیات بر ارزش افزوده معاف است؛ تفسیر مصوب ۱۴۰۴/۰۲/۰۳ صدور بارنامه شرکت‌ها و مؤسسات حمل‌ونقل را نیز مشمول معافیت دانسته است.',
      'هزینه‌ها باید با مواد ۱۴۷ و ۱۴۸ قانون مالیات‌های مستقیم، اسناد مثبته، ارتباط با فعالیت و دوره مالی تطبیق داده شوند.',
      'مبنای تطبیق: بارنامه، صورتحساب الکترونیکی، قرارداد، صورت‌وضعیت، اسناد تحویل، گردش بانکی و اطلاعات ناوگان.',
      'نتیجه: مغایرت ۴۵۰ میلیون ریالی صرفاً نشانه نیاز به رسیدگی است و تا تکمیل ردیابی، درآمد کتمان‌شده یا تخلف قطعی محسوب نمی‌شود.',
      'این گزارش آموزشی است و جایگزین بررسی پرونده واقعی، مقررات جاری و مستندات مؤدی نیست.',
    ].join('\\n');
    setState(() {
      logisticsAuditSolved = correct;
      logisticsAuditFeedback = correct
        ? 'رسیدگی درست انجام شد؛ گزارش آموزشی پرونده ذخیره شد.'
        : 'مدارک و پنج محور تصمیم‌گیری را کامل و مستند بررسی کن.';
      if (correct) {
        lastAuditReport = report;
        _recordActiveCaseCompletion(report);
      }
    });
    if (correct) await _persistProgress();
  }

  void _openInsuranceAuditCase() {
    _markCaseStarted('city-open-insurance-audit-case');
    setState(() {
      insuranceAuditCaseOpen = true; insuranceAuditSolved = false;
      bankAuditCaseOpen = false; contractorProgressAuditOpen = false;
      knowledgeBasedAuditCaseOpen = false; manufacturingAuditCaseOpen = false;
      importAuditCaseOpen = false; governmentContractCaseOpen = false;
      shellCompanyCaseOpen = false; vatChainCaseOpen = false;
      rentalTaxCaseOpen = false; contractorTaxCaseOpen = false;
      payrollAuditCaseOpen = false; vatAuditCaseOpen = false;
      invoiceNetworkCaseOpen = false; lossCompanyCaseOpen = false;
      relatedPartyCaseOpen = false; taxCrimeCaseOpen = false;
      exceptionalReviewOpen = false; councilReviewOpen = false;
      taxBoardCaseOpen = false; objectionCaseOpen = false;
      documentAuditOpen = false; complexAuditCaseOpen = false;
      forensicAuditCaseOpen = false; taxAdjustmentCaseOpen = false;
      practicalCaseOpen = false; auditWorksheetOpen = false;
      auditWorkflowOpen = false; caseOpen = false;
      _reviewedInsuranceAuditDocs.clear();
      _insPremium = null; _insReinsurance = null; _insClaims = null;
      _insReserve = null; _insTax = null;
      insuranceAuditFeedback = null; feedback = null;
    });
  }

  Future<void> _checkInsuranceAuditCase() async {
    const premium = 'حق بیمه مستقیم دریافتی ۲۰٬۰۰۰ میلیون ریال است؛ برگشتی و تخفیف ۱٬۰۰۰، بنابراین مبلغ خالص ۱۹٬۰۰۰ است. آن را با بیمه‌نامه‌ها، الحاقیه‌ها، وصول بانکی، ابطال و برگشت حق بیمه و تفکیک رشته‌ها تطبیق بده. حق بیمه به‌تنهایی با وجه نقد بانک یا ذخیره فنی یکی نیست؛ اقلام و زمان شناسایی را مطابق ماده ۱۰۹ و مقررات شورای عالی بیمه احراز کن.';
    const reinsurance = 'حق بیمه اتکایی قبولی وصولی ۲٬۰۰۰ پس از کسر برگشتی ۱۰۰، خالص ۱٬۹۰۰ است. حق بیمه اتکایی واگذاری ۳٬۰۰۰، کارمزد و مشارکت سود اتکایی واگذاری ۳۰۰، بهره سپرده اتکایی نزد بیمه‌گر واگذارکننده ۱۰۰ و بهره سپرده‌های اتکایی واگذاری ۵۰ میلیون ریال است. قراردادهای اتکایی، سهم هر طرف، دوره پوشش، تسویه و اسناد بانکی را تطبیق بده؛ قبولی و واگذاری را با هم تهاتر یا دوباره‌شماری نکن.';
    const claims = 'خسارت پرداختی بیمه‌های غیرزندگی و بازخرید/سرمایه/مستمری بیمه‌های زندگی ۵٬۰۰۰ میلیون ریال است؛ سهم بیمه‌گران اتکایی از خسارت پرداختی ۸۰۰ میلیون ریال. سهم صندوق تأمین خسارت‌های بدنی از حق بیمه اجباری شخص ثالث ۴۰۰ و سهم مشارکت بیمه‌گذاران در منافع ۳۰۰ میلیون ریال است. پرونده خسارت، رأی/گزارش ارزیابی، رسید پرداخت، قرارداد اتکایی و محاسبه سهم را بررسی کن؛ خسارت برآوردی را با خسارت پرداختی موضوع ماده ۱۰۹ یکی نگیر.';
    const reserve = 'ذخایر فنی ابتدای سال ۴٬۰۰۰ و پایان سال ۵٬۰۰۰ میلیون ریال است. در الگوی ماده ۱۰۹، ذخایر فنی پایان سال در اقلام کاهنده و ذخایر فنی ابتدای سال در اقلام افزاینده محاسبه می‌شود؛ نوع ذخیره، رشته بیمه و روش محاسبه باید طبق تبصره ۱ ماده ۱۰۹ و آیین‌نامه مصوب مربوط احراز شود. مانده دفتر کل یا ذخیره محاسباتی حسابرس را بدون تطبیق با مبنای قانونی و محاسبات اکچوئری به‌طور خودکار نپذیر.';
    const tax = 'ماده ۱۰۹ را با تفکیک دقیق اقلام قانونی بازسازی کن. اقلام افزاینده عبارت‌اند از: ذخایر فنی پایان سال مالی قبل؛ حق بیمه مستقیم پس از کسر برگشتی‌ها و تخفیف‌ها؛ حق بیمه اتکایی قبولی پس از کسر برگشتی‌ها؛ کارمزد و مشارکت در سود معاملات اتکایی واگذاری؛ بهره سپرده‌های بیمه اتکایی نزد بیمه‌گر واگذارکننده؛ سهم بیمه‌گران اتکایی بابت خسارت‌های پرداختی مقرر در ماده؛ و سایر درآمدها. اقلام کاهنده عبارت‌اند از: هزینه تمبر قراردادهای بیمه؛ هزینه پزشکی بیمه‌های زندگی؛ کارمزد پرداختی معاملات بیمه مستقیم؛ حق بیمه اتکایی واگذاری؛ سهم صندوق تأمین خسارت‌های بدنی؛ مبالغ پرداختی بابت بازخرید، سرمایه و مستمری بیمه زندگی و خسارت بیمه‌های غیرزندگی؛ سهم مشارکت بیمه‌گذاران در منافع؛ کارمزدها و سهم مشارکت بیمه‌گران در سود معاملات اتکایی قبولی؛ بهره سپرده‌های بیمه اتکایی واگذاری؛ ذخایر فنی پایان سال مالی؛ و سایر هزینه‌ها و استهلاک قابل قبول. در این سناریو، با فرض صحت و عدم هم‌پوشانی اقلام، مجموع افزاینده‌ها ۲۶٬۶۰۰ و مجموع کاهنده‌ها ۱۷٬۰۵۰ و مانده محاسباتی ۹٬۵۵۰ میلیون ریال است. مبلغ ۲٬۰۰۰ میلیون ریال سایر هزینه‌ها و استهلاک در جمع کاهنده‌ها منظور شده است؛ آن را دوباره کسر نکن. مالیات نهایی را بدون کنترل اسناد، ذخایر و مقررات دوره اعلام نکن.';
    final correct = _reviewedInsuranceAuditDocs.length == 6 &&
      _insPremium == premium && _insReinsurance == reinsurance &&
      _insClaims == claims && _insReserve == reserve && _insTax == tax;
    final report = [
      'گزارش آموزشی رسیدگی مالیاتی شرکت بیمه | پرونده ۱۴۰۵-۰۴۶',
      'مؤدی: بیمه نمونه ایرانی؛ عملکرد فرضی ۱۴۰۵؛ تمام مبالغ میلیون ریال.',
      'حق بیمه مستقیم: ۲۰٬۰۰۰؛ برگشتی و تخفیف: ۱٬۰۰۰؛ خالص: ۱۹٬۰۰۰.',
      'حق بیمه اتکایی قبولی: ۲٬۰۰۰؛ برگشتی: ۱۰۰؛ خالص: ۱٬۹۰۰؛ حق بیمه اتکایی واگذاری: ۳٬۰۰۰.',
      'ذخایر فنی ابتدای سال: ۴٬۰۰۰؛ پایان سال: ۵٬۰۰۰؛ نوع و محاسبه ذخایر تابع تبصره ۱ ماده ۱۰۹ و آیین‌نامه مربوط است.',
      'خسارت‌های پرداختی: ۵٬۰۰۰؛ سهم بیمه‌گران اتکایی از خسارت: ۸۰۰؛ سهم صندوق شخص ثالث: ۴۰۰؛ مشارکت بیمه‌گذاران در منافع: ۳۰۰.',
      'سایر درآمدها: ۵۰۰؛ هزینه تمبر: ۱۰۰؛ هزینه پزشکی بیمه زندگی: ۲۰۰؛ کارمزد بیمه مستقیم: ۱٬۰۰۰؛ حق بیمه اتکایی واگذاری: ۳٬۰۰۰؛ بهره سپرده اتکایی واگذاری: ۵۰؛ سایر هزینه‌ها و استهلاک قابل قبول فرضی: ۲٬۰۰۰؛ کارمزد و سهم مشارکت بیمه‌گران اتکایی قبولی در این مثال: صفر.',
      'محاسبه آموزشی اقلام اصلی ماده ۱۰۹: مجموع افزاینده‌ها ۲۶٬۶۰۰؛ مجموع کاهنده‌ها ۱۷٬۰۵۰؛ مانده ۹٬۵۵۰ میلیون ریال؛ مبلغ ۲٬۰۰۰ سایر هزینه‌ها و استهلاک در جمع کاهنده‌ها منظور شده؛ فقط اقلام اضافی خارج از این مبلغ جداگانه بررسی شوند.',
      'مبنای قانونی: ماده ۱۰۹ و تبصره‌های آن قانون مالیات‌های مستقیم؛ ماده ۶۱ قانون تأسیس بیمه مرکزی ایران و بیمه‌گری؛ مقررات شورای عالی بیمه.',
      'تذکر: این محاسبه آموزشی و مشروط به عدم هم‌پوشانی اقلام است؛ مالیات قطعی یا تأیید ذخایر فنی نیست.',
    ].join('\\n');
    setState(() {
      insuranceAuditSolved = correct;
      insuranceAuditFeedback = correct
        ? 'تحلیل درست است. ساختار ویژه ماده ۱۰۹، حق بیمه، اتکایی، خسارت و ذخایر را به‌درستی تفکیک کردی. گزارش ذخیره شد.'
        : 'پرونده را دوباره بررسی کن؛ در ماده ۱۰۹، اقلام افزاینده و کاهنده و ذخایر ابتدای و پایان سال نقش متفاوتی دارند.';
      if (correct) {
        lastAuditReport = report;
        _recordActiveCaseCompletion(report);
      }
    });
    if (correct) await _persistProgress();
  }









  Widget _holdingAuditCasePanel() {
    const docs = [
      ('ساختار مالکیت و صورت‌های مالی گروه', 'سهامداری شرکت مادر، درصد مالکیت، شرکت‌های تابعه و صورت‌های مالی مستقل.'),
      ('مصوبات مجامع و اسناد سود سهام', 'مصوبه تقسیم سود، سود مصوب، تاریخ پرداخت و دفاتر شرکت سرمایه‌پذیر.'),
      ('قراردادها و گردش تسهیلات گروه', 'اصل تسهیلات، سود و کارمزد، سررسید، تضمین و پرداخت‌های بانکی.'),
      ('تأییدیه حساب‌های فی‌مابین', 'مانده دوطرفه، تهاتر، پرداخت به نمایندگی و اختلاف سنواتی.'),
      ('قراردادهای خدمات و درآمد سرمایه‌گذاری', 'خدمات مدیریت، اجاره، کارمزد ضمانت، سپرده و فروش دارایی.'),
      ('دفاتر، اظهارنامه و اطلاعات معاملاتی', 'دفاتر کل، اظهارنامه عملکرد، اسناد سامانه و داده‌های ماده ۱۶۹ مکرر.'),
    ];
    const dividendOptions = [
      'سود سهام و سهم‌الشرکه دریافتی را با مصوبه مجمع، صورت‌جلسه تقسیم سود، دفاتر شرکت سرمایه‌پذیر، تاریخ تصویب و پرداخت و گردش بانکی تطبیق بده. طبق تبصره ۴ ماده ۱۰۵ قانون مالیات‌های مستقیم، سود سهام یا سهم‌الشرکه دریافتی از شرکت‌های سرمایه‌پذیر مشمول مالیات دیگری نیست؛ ماهیت دریافتی را از سود سپرده، کارمزد، درآمد خدمات و سایر عناوین جدا کن.',
      'تمام وجوه دریافتی از شرکت‌های تابعه، صرف‌نظر از عنوان و مستندات، سود سهام معاف است.',
      'سود سهام دریافتی هلدینگ در همه حالات دوباره با نرخ ماده ۱۰۵ مشمول مالیات می‌شود.',
    ];
    const loanOptions = [
      'قرارداد تسهیلات، اصل و مانده بدهی، نرخ و مبنای محاسبه سود، سررسید، پرداخت و دریافت واقعی، تضمین‌ها و توان بازپرداخت را بررسی کن. دریافت وام را درآمد عملیاتی تلقی نکن؛ سود و کارمزد را با ماهیت واقعی و اسناد دو طرف تحلیل کن. صرف رابطه گروهی یا نبود بهره، به‌تنهایی نتیجه مالیاتی قطعی ایجاد نمی‌کند و باید حکم قانونی و واقعیت معامله احراز شود.',
      'اصل هر وام دریافتی شرکت مادر، درآمد مشمول مالیات همان سال است.',
      'تسهیلات بین شرکت‌های گروه در تمام شرایط از بررسی مالیاتی معاف است.',
    ];
    const balanceOptions = [
      'حساب‌های دریافتنی و پرداختنی فی‌مابین را در دفاتر هر دو شرکت، تأییدیه طرف حساب، صورت‌جلسه تهاتر، اسناد پرداخت و گردش بانک تطبیق بده. اختلاف زمانی ثبت، پرداخت به نمایندگی، تهاتر و مانده‌های سنواتی را جداگانه بررسی کن؛ مانده متقابل به‌تنهایی فروش پنهان یا هزینه غیرواقعی را اثبات نمی‌کند.',
      'هر اختلاف در مانده دو شرکت، بدون رسیدگی تکمیلی، فروش کتمان‌شده قطعی است.',
      'مانده‌های فی‌مابین را می‌توان بدون تأییدیه و سند، حذف یا تهاتر کرد.',
    ];
    const incomeOptions = [
      'درآمد خدمات مدیریت، اجاره، کارمزد ضمانت، سود سپرده، فروش دارایی و سود سهام را به تفکیک ماهیت و منبع شناسایی کن. درآمد مشمول مالیات اشخاص حقوقی را با ماده ۱۰۵ و معافیت‌ها یا نرخ‌های خاص قانونی تطبیق بده؛ سود سهام دریافتی موضوع تبصره ۴ ماده ۱۰۵ را با سایر درآمدهای هلدینگ مخلوط نکن.',
      'تمام درآمدهای هلدینگ به دلیل ماهیت سرمایه‌گذاری، از مالیات عملکرد معاف است.',
      'فقط درآمد حاصل از فروش کالا در شرکت مادر باید در اظهارنامه عملکرد درج شود.',
    ];
    const complianceOptions = [
      'اطلاعات هویتی، مالی، معاملاتی و سرمایه‌ای شرکت مادر و تابعه را با دفاتر، صورت‌های مالی، قراردادها و اطلاعات طرف معامله تطبیق بده. ماده ۱۶۹ مکرر قانون مالیات‌های مستقیم مبنای پایگاه اطلاعات و تکالیف ارائه اطلاعات اشخاص و مراجع مقرر است؛ دامنه تکلیف هر شخص و داده مورد مطالبه را طبق متن قانون و مقررات مربوط بررسی کن.',
      'ماده ۱۶۹ مکرر فقط ناظر به اطلاعات اشخاص حقیقی است و شرکت‌ها را شامل نمی‌شود.',
      'صورت‌های مالی تلفیقی، بدون نیاز به اسناد شرکت‌های تابعه، تمام تکالیف مالیاتی را انجام‌شده تلقی می‌کند.',
    ];
    return Card(
      key: const ValueKey('city-holding-audit-case-panel'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('رسیدگی مالیاتی هلدینگ سرمایه‌گذاری | پرونده ۱۴۰۵-۰۵۷',
            style: TextStyle(color: gold, fontWeight: FontWeight.w900, fontSize: 15)),
          const Text('شرکت مادر سرمایه‌گذاری آریا؛ سود سهام، تسهیلات، حساب‌های فی‌مابین و درآمدهای سرمایه‌گذاری را بررسی کن.',
            style: TextStyle(fontSize: 11, height: 1.8)),
          const Divider(),
          const Text('شش مدرک پرونده را بررسی کن', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          ...docs.asMap().entries.map((e) => CheckboxListTile(
            key: ValueKey('city-holding-document-' + e.key.toString()),
            value: _isCaseDocumentReviewed(_reviewedHoldingDocs, e.value.$1),
            onChanged: (v) => _setCaseDocumentReviewed(_reviewedHoldingDocs, e.value.$1, v),
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(e.value.$1, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
            subtitle: Text(e.value.$2, style: const TextStyle(fontSize: 11, height: 1.5)),
          )),
          const Divider(),
          const Text('پنج تصمیم تخصصی ممیز', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-holding-dividend'), value: _restoredDecisionValue('city-holding-dividend', _holdingDividend), isExpanded: true,
            decoration: const InputDecoration(labelText: '۱. سود سهام و سهم‌الشرکه دریافتی'),
            items: dividendOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _holdingDividend = v); _saveDecisionAnswer('city-holding-dividend', v); },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-holding-loans'), value: _restoredDecisionValue('city-holding-loans', _holdingLoans), isExpanded: true,
            decoration: const InputDecoration(labelText: '۲. تسهیلات و سود بین‌شرکتی'),
            items: loanOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _holdingLoans = v); _saveDecisionAnswer('city-holding-loans', v); },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-holding-balances'), value: _restoredDecisionValue('city-holding-balances', _holdingBalances), isExpanded: true,
            decoration: const InputDecoration(labelText: '۳. حساب‌های فی‌مابین و تهاتر'),
            items: balanceOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _holdingBalances = v); _saveDecisionAnswer('city-holding-balances', v); },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-holding-income'), value: _restoredDecisionValue('city-holding-income', _holdingIncome), isExpanded: true,
            decoration: const InputDecoration(labelText: '۴. طبقه‌بندی سایر درآمدها'),
            items: incomeOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _holdingIncome = v); _saveDecisionAnswer('city-holding-income', v); },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-holding-compliance'), value: _restoredDecisionValue('city-holding-compliance', _holdingCompliance), isExpanded: true,
            decoration: const InputDecoration(labelText: '۵. اطلاعات و تکالیف ماده ۱۶۹ مکرر'),
            items: complianceOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _holdingCompliance = v); _saveDecisionAnswer('city-holding-compliance', v); },
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const ValueKey('city-check-holding-audit-case'),
            onPressed: _checkHoldingAuditCase,
            icon: const Icon(Icons.fact_check_rounded),
            label: const Text('ارزیابی رسیدگی و ذخیره گزارش'),
          ),
          if (holdingAuditFeedback != null)
            Padding(padding: const EdgeInsets.only(top: 8),
              child: Text(holdingAuditFeedback!, key: const ValueKey('city-holding-feedback'),
                style: const TextStyle(color: gold, fontWeight: FontWeight.w800))),
          if (holdingAuditSolved)
            const Text('گزارش آموزشی در بخش آخرین گزارش ذخیره شد.',
              style: TextStyle(color: gold, fontSize: 11)),
          TextButton(
            onPressed: () => setState(() => holdingAuditOpen = false),
            child: const Text('بازگشت به اداره'),
          ),
        ]),
      ),
    );
  }

  Widget _healthcareAuditCasePanel() {
    const docs = [
      ('پرونده پذیرش و صورتحساب بیماران', 'نوع خدمت، کد خدمت، تعرفه، تاریخ، اصلاح و ابطال.'),
      ('قراردادها و صورت‌حساب بیمه‌گران', 'سهم بیمه پایه و تکمیلی، کسورات، فرانشیز و مطالبات.'),
      ('مجوزها و تفکیک مراکز و خدمات', 'بیمارستان، درمانگاه، آزمایشگاه، تصویربرداری و توانبخشی.'),
      ('قرارداد و پرداخت پزشکان', 'استخدام، همکاری مستقل، شیفت، حق‌الزحمه و سهم تعرفه.'),
      ('اسناد خرید، انبار و تجهیزات', 'دارو، ملزومات، مصرف، موجودی، دستگاه و استهلاک.'),
      ('دفاتر، صورتحساب‌ها و گردش بانکی', 'درآمدهای تفکیکی، پرداخت‌ها، حقوق و هزینه‌های مشترک.'),
    ];
    const revenueOptions = [
      'درآمد بستری، ویزیت، جراحی، آزمایشگاه، تصویربرداری، توانبخشی، خدمات پرستاری و خدمات حمایتی را به تفکیک مرکز و نوع خدمت استخراج کن. سهم بیمه پایه و تکمیلی، پرداخت بیمار، فرانشیز، کسورات، برگشت و مطالبات معوق را جداگانه با اسناد پذیرش و قرارداد تطبیق بده؛ مبلغ صورتحساب با وجه وصول‌شده یکسان فرض نشود.',
      'کل مبلغ واریزی بیمه‌ها و بیماران بدون توجه به دوره خدمت یا کسورات، درآمد همان روز است.',
      'مطالبات بیمه‌ای تا زمان وصول وجه هیچ‌گاه در رسیدگی مالیاتی قابل بررسی نیست.',
    ];
    const vatOptions = [
      'خدمات درمانی، تشخیصی و پیشگیری، توانبخشی و حمایتی موضوع جزء ۱ بند ب ماده ۹ قانون مالیات بر ارزش افزوده معاف‌اند. معافیت را به خدمت واجد شرایط محدود کن؛ فروش کالا، دارو و تجهیزات، اجاره، پارکینگ، اقامت یا خدمات جانبی را بدون بررسی حکم مستقل، خودکار معاف یا مشمول اعلام نکن. تفکیک درآمد و اسناد هر جریان ضروری است.',
      'تمام درآمدهای بیمارستان اعم از درمان، فروش کالا و اجاره، به دلیل داشتن مجوز درمانی معاف است.',
      'هیچ خدمت تشخیصی یا توانبخشی از معافیت ارزش افزوده برخوردار نیست.',
    ];
    const doctorOptions = [
      'قرارداد پزشک را از نظر رابطه استخدامی یا مستقل، تعهد حضور، شیفت، مسئولیت حرفه‌ای، نحوه پرداخت، سهم از تعرفه و کسورات بررسی کن. پرداخت حقوق و دستمزد مشمول فصل مالیات حقوق را از حق‌الزحمه خدمات مستقل تفکیک کن؛ صرف عنوان قرارداد یا صدور فاکتور، ماهیت رابطه را تعیین نمی‌کند. تکالیف کسر و پرداخت مالیات حقوق حسب مورد اعمال شود.',
      'تمام پرداختی به پزشکان بدون توجه به رابطه کاری، مشمول مالیات حقوق است.',
      'هر پرداخت به پزشک با قرارداد مستقل، به‌طور قطعی از تکالیف مالیاتی حقوق خارج است.',
    ];
    const costsOptions = [
      'هزینه دارو و ملزومات، تجهیزات مصرفی، تعمیر و نگهداری، استهلاک دستگاه‌ها، خدمات آزمایشگاهی برون‌سپاری‌شده و پیمانکاران را با مصرف واقعی، موجودی، قرارداد، صورتحساب، پرداخت و ارتباط با فعالیت تطبیق بده. هزینه‌های مشترک بین خدمات معاف و مشمول را با مبنای مستند و قابل دفاع تخصیص بده؛ هزینه شخصی، فاقد سند یا غیرمرتبط را خودکار نپذیر.',
      'تمام هزینه‌های ثبت‌شده در دفاتر حتی بدون ارتباط با فعالیت و سند، قابل قبول است.',
      'هزینه‌های مربوط به خدمات معاف، بدون توجه به ضوابط قانونی، همیشه قابل کسر از درآمد مشمول است.',
    ];
    const invoiceOptions = [
      'صورتحساب بیمار، بیمه‌گر و قرارداد سازمانی را با پرونده پذیرش، کد خدمت، تعرفه، کسورات، صورتحساب اصلاحی و ابطالی تطبیق بده. تکالیف سامانه مؤدیان را بر اساس شخصیت مؤدی، نوع فعالیت، مقررات و تسهیلات معتبر در دوره رسیدگی کنترل کن؛ رسید کارتخوان یا سند داخلی را بدون بررسی، جایگزین همه صورتحساب‌های لازم ندان.',
      'ثبت اطلاعات در پرونده پزشکی به‌تنهایی در تمام موارد جایگزین صورتحساب مالیاتی است.',
      'تمام مراکز درمانی صرفاً به دلیل ارائه خدمات معاف، از تکالیف سامانه مؤدیان معاف هستند.',
    ];
    return Card(
      key: const ValueKey('city-healthcare-audit-case-panel'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('رسیدگی مالیاتی بیمارستان و مراکز تشخیصی | پرونده ۱۴۰۵-۰۵۶',
            style: TextStyle(color: gold, fontWeight: FontWeight.w900, fontSize: 15)),
          const Text('خدمات درمانی، بیمه‌ها، پزشکان، دارو، تجهیزات و هزینه‌های مشترک را بررسی کن.',
            style: TextStyle(fontSize: 11, height: 1.8)),
          const Divider(),
          const Text('شش مدرک پرونده را بررسی کن', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          ...docs.asMap().entries.map((e) => CheckboxListTile(
            key: ValueKey('city-healthcare-document-' + e.key.toString()),
            value: _isCaseDocumentReviewed(_reviewedHealthcareDocs, e.value.$1),
            onChanged: (v) => _setCaseDocumentReviewed(_reviewedHealthcareDocs, e.value.$1, v),
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(e.value.$1, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
            subtitle: Text(e.value.$2, style: const TextStyle(fontSize: 11, height: 1.5)),
          )),
          const Divider(),
          const Text('پنج تصمیم تخصصی ممیز', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-healthcare-revenue'), value: _restoredDecisionValue('city-healthcare-revenue', _healthcareRevenue), isExpanded: true,
            decoration: const InputDecoration(labelText: '۱. تفکیک درآمد و مطالبات بیمه‌ای'),
            items: revenueOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _healthcareRevenue = v); _saveDecisionAnswer('city-healthcare-revenue', v); },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-healthcare-vat'), value: _restoredDecisionValue('city-healthcare-vat', _healthcareVat), isExpanded: true,
            decoration: const InputDecoration(labelText: '۲. معافیت ارزش افزوده خدمات درمانی'),
            items: vatOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _healthcareVat = v); _saveDecisionAnswer('city-healthcare-vat', v); },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-healthcare-doctors'), value: _restoredDecisionValue('city-healthcare-doctors', _healthcareDoctors), isExpanded: true,
            decoration: const InputDecoration(labelText: '۳. قرارداد پزشکان و مالیات حقوق'),
            items: doctorOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _healthcareDoctors = v); _saveDecisionAnswer('city-healthcare-doctors', v); },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-healthcare-costs'), value: _restoredDecisionValue('city-healthcare-costs', _healthcareCosts), isExpanded: true,
            decoration: const InputDecoration(labelText: '۴. هزینه‌ها و استهلاک تجهیزات'),
            items: costsOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _healthcareCosts = v); _saveDecisionAnswer('city-healthcare-costs', v); },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-healthcare-invoices'), value: _restoredDecisionValue('city-healthcare-invoices', _healthcareInvoices), isExpanded: true,
            decoration: const InputDecoration(labelText: '۵. صورتحساب و سامانه مؤدیان'),
            items: invoiceOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _healthcareInvoices = v); _saveDecisionAnswer('city-healthcare-invoices', v); },
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const ValueKey('city-check-healthcare-audit-case'),
            onPressed: _checkHealthcareAuditCase,
            icon: const Icon(Icons.fact_check_rounded),
            label: const Text('ارزیابی رسیدگی و ذخیره گزارش'),
          ),
          if (healthcareAuditFeedback != null)
            Padding(padding: const EdgeInsets.only(top: 8),
              child: Text(healthcareAuditFeedback!, key: const ValueKey('city-healthcare-feedback'),
                style: const TextStyle(color: gold, fontWeight: FontWeight.w800))),
          if (healthcareAuditSolved)
            const Text('گزارش آموزشی در بخش آخرین گزارش ذخیره شد.',
              style: TextStyle(color: gold, fontSize: 11)),
          TextButton(
            onPressed: () => setState(() => healthcareAuditOpen = false),
            child: const Text('بازگشت به اداره'),
          ),
        ]),
      ),
    );
  }

  Widget _telecomAuditCasePanel() {
    const docs = [
      ('قراردادهای مشترکان و سازمان‌ها', 'اشتراک، بسته، دوره خدمت، تمدید، قطع، تخفیف و استرداد.'),
      ('گزارش مصرف و سامانه‌های عملیاتی', 'گزارش مصرف، CDR، شماره مشترک، ترافیک و دوره صورتحساب.'),
      ('صورتحساب‌های الکترونیکی', 'شناسه یکتا، شناسه کالا/خدمت، اصلاحی، ابطالی و کارپوشه.'),
      ('قراردادهای اتصال متقابل و رومینگ', 'ترافیک، نرخ، تسهیم درآمد، تهاتر و تسویه طرفین.'),
      ('اسناد تجهیزات و عملیات شبکه', 'خرید تجهیزات، اجاره دکل، فیبر، برق، تعمیرات و استهلاک.'),
      ('قرارداد پیمانکاران و گردش بانکی', 'نصب، پشتیبانی، صورت‌وضعیت، پرداخت و اسناد هزینه.'),
    ];
    const revenueOptions = [
      'درآمد اشتراک اینترنت و تلفن، بسته‌های مصرفی، فروش تجهیزات، نصب و راه‌اندازی، خدمات سازمانی و خدمات ارزش‌افزوده را جداگانه طبقه‌بندی کن. دوره ارائه خدمت، تمدید، مصرف واقعی، تخفیف، قطع سرویس، استرداد و قرارداد را با صورتحساب و دفتر کل تطبیق بده؛ پیش‌دریافت را بدون بررسی زمان تحقق، خودکار درآمد قطعی تلقی نکن.',
      'تمام واریزی مشترکان بدون توجه به استرداد، تخفیف یا دوره ارائه خدمت، درآمد قطعی همان روز است.',
      'تنها مبلغی که در پایان سال به بانک واریز شده درآمد محسوب می‌شود.',
    ];
    const interconnectOptions = [
      'درآمد و هزینه اتصال متقابل، رومینگ، پهنای باند عمده‌فروشی و تسهیم درآمد را با قرارداد اپراتورها، گزارش ترافیک، CDR، صورت‌حساب طرف مقابل، نرخ توافقی و تسویه ارزی/ریالی تطبیق بده. تهاتر دوطرفه را با درآمد و هزینه ناخالص اشتباه نگیر و اختلاف دوره ثبت را بررسی کن.',
      'تهاتر میان اپراتورها موجب حذف کامل درآمد و هزینه از دفاتر هر دو طرف است.',
      'صورت‌حساب طرف مقابل بدون بررسی ترافیک و قرارداد برای اثبات هزینه کافی است.',
    ];
    const vatOptions = [
      'برای هر جریان، ماهیت واقعی خدمت یا کالا و حکم معافیت صریح ماده ۹ قانون مالیات بر ارزش افزوده را بررسی کن. عنوان مخابراتی یا اینترنتی به‌تنهایی دلیل معافیت نیست؛ فروش تجهیزات، نصب، خدمات جانبی و اشتراک را یکسان فرض نکن. نرخ و وضعیت فراخوان و تکالیف دوره معامله را کنترل کن و اعتبار خرید را به صورتحساب معتبر و فعالیت مشمول پیوند بده.',
      'تمام خدمات و کالاهای اپراتور صرفاً به دلیل فعالیت مخابراتی از ارزش افزوده معاف هستند.',
      'هیچ‌یک از خدمات ارتباطی در هیچ شرایطی مشمول معافیت قانونی نمی‌شود.',
    ];
    const costsOptions = [
      'هزینه پهنای باند، اجاره دکل و فیبر، برق سایت، نگهداری شبکه، تجهیزات، پیمانکار نصب و حق‌السهم شرکای تجاری را با قرارداد، صورت‌کار فنی، صورت‌وضعیت، صورتحساب الکترونیکی، پرداخت و ارتباط با فعالیت تطبیق بده. استهلاک تجهیزات ملکی را از اجاره و خدمات جاری جدا کن؛ هزینه فاقد صورتحساب را طبق تبصره‌های مربوط ماده ۲ قانون پایانه‌ها و مستندات کارپوشه بررسی کن.',
      'تمام مخارج شبکه با ثبت در دفتر کل بدون سند دیگر قابل قبول است.',
      'هزینه تجهیزات شبکه باید تماماً در همان سال خرید به‌عنوان هزینه جاری منظور شود.',
    ];
    const invoiceOptions = [
      'صورتحساب‌های اشتراک و فروش خدمت را با شناسه یکتای مالیاتی، شناسه کالا/خدمت، شماره مشترک، دوره مصرف، صورتحساب تجمیعی مجاز، اصلاحی و ابطالی تطبیق بده. رسید پرداخت یا گزارش مصرف به‌تنهایی جایگزین صورتحساب در همه موارد نیست؛ تکالیف سامانه مؤدیان و استثناهای قانونی را برای دوره مورد رسیدگی احراز کن.',
      'گزارش مصرف داخلی شبکه در همه موارد جایگزین صورتحساب الکترونیکی است.',
      'به دلیل تعداد زیاد مشترکان، اپراتور از تکالیف سامانه مؤدیان معاف است.',
    ];
    return Card(
      key: const ValueKey('city-telecom-audit-case-panel'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('رسیدگی مالیاتی اپراتور ارتباطات و اینترنت | پرونده ۱۴۰۵-۰۵۵',
            style: TextStyle(color: gold, fontWeight: FontWeight.w900, fontSize: 15)),
          const Text('درآمد مشترکان، فروش تجهیزات، اتصال متقابل، رومینگ و هزینه‌های شبکه را بررسی کن.',
            style: TextStyle(fontSize: 11, height: 1.8)),
          const Divider(),
          const Text('شش مدرک پرونده را بررسی کن', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          ...docs.asMap().entries.map((e) => CheckboxListTile(
            key: ValueKey('city-telecom-document-' + e.key.toString()),
            value: _isCaseDocumentReviewed(_reviewedTelecomDocs, e.value.$1),
            onChanged: (v) => _setCaseDocumentReviewed(_reviewedTelecomDocs, e.value.$1, v),
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(e.value.$1, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
            subtitle: Text(e.value.$2, style: const TextStyle(fontSize: 11, height: 1.5)),
          )),
          const Divider(),
          const Text('پنج تصمیم تخصصی ممیز', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-telecom-revenue'), value: _restoredDecisionValue('city-telecom-revenue', _telecomRevenue), isExpanded: true,
            decoration: const InputDecoration(labelText: '۱. تفکیک درآمدهای اپراتور'),
            items: revenueOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _telecomRevenue = v); _saveDecisionAnswer('city-telecom-revenue', v); },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-telecom-interconnect'), value: _restoredDecisionValue('city-telecom-interconnect', _telecomInterconnect), isExpanded: true,
            decoration: const InputDecoration(labelText: '۲. اتصال متقابل و رومینگ'),
            items: interconnectOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _telecomInterconnect = v); _saveDecisionAnswer('city-telecom-interconnect', v); },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-telecom-vat'), value: _restoredDecisionValue('city-telecom-vat', _telecomVat), isExpanded: true,
            decoration: const InputDecoration(labelText: '۳. ارزش افزوده خدمات ارتباطی'),
            items: vatOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _telecomVat = v); _saveDecisionAnswer('city-telecom-vat', v); },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-telecom-costs'), value: _restoredDecisionValue('city-telecom-costs', _telecomCosts), isExpanded: true,
            decoration: const InputDecoration(labelText: '۴. هزینه‌ها و استهلاک شبکه'),
            items: costsOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _telecomCosts = v); _saveDecisionAnswer('city-telecom-costs', v); },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-telecom-invoices'), value: _restoredDecisionValue('city-telecom-invoices', _telecomInvoices), isExpanded: true,
            decoration: const InputDecoration(labelText: '۵. صورتحساب و سامانه مؤدیان'),
            items: invoiceOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _telecomInvoices = v); _saveDecisionAnswer('city-telecom-invoices', v); },
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const ValueKey('city-check-telecom-audit-case'),
            onPressed: _checkTelecomAuditCase,
            icon: const Icon(Icons.fact_check_rounded),
            label: const Text('ارزیابی رسیدگی و ذخیره گزارش'),
          ),
          if (telecomAuditFeedback != null)
            Padding(padding: const EdgeInsets.only(top: 8),
              child: Text(telecomAuditFeedback!, key: const ValueKey('city-telecom-feedback'),
                style: const TextStyle(color: gold, fontWeight: FontWeight.w800))),
          if (telecomAuditSolved)
            const Text('گزارش آموزشی در بخش آخرین گزارش ذخیره شد.',
              style: TextStyle(color: gold, fontSize: 11)),
          TextButton(
            onPressed: () => setState(() => telecomAuditOpen = false),
            child: const Text('بازگشت به اداره'),
          ),
        ]),
      ),
    );
  }

  Widget _digitalAuditCasePanel() {
    const docs = [
      ('قراردادها و سفارش‌های مشتریان', 'اشتراک، تمدید، مجوز نرم‌افزار، سطح خدمت، لغو و استرداد.'),
      ('گزارش سامانه مؤدیان و صورتحساب‌ها', 'شناسه یکتا، شناسه کالا/خدمت، صورتحساب اصلاحی، ابطالی و برگشت.'),
      ('گزارش درگاه‌ها و پرداخت‌یارها', 'تراکنش ناخالص، برگشت، کارمزد، تسویه و وجوه متعلق به فروشندگان ثالث.'),
      ('دفاتر و تفکیک جریان‌های درآمدی', 'اشتراک، فروش مجوز، میزبانی، پشتیبانی، تبلیغات و کارمزد.'),
      ('قراردادهای تبلیغات و پیمانکاران', 'قرارداد، گزارش نمایش/کلیک، خروجی کار، صورتحساب و پرداخت.'),
      ('اسناد زیرساخت، نیروی انسانی و خرید ارزی', 'سرور، خدمات ابری، توسعه، حقوق، واردات و هزینه‌های فاقد صورتحساب.'),
    ];
    const revenueOptions = [
      'درآمد را به تفکیک اشتراک و تمدید، فروش نرم‌افزار و مجوز استفاده، خدمات ابری و میزبانی، پشتیبانی و پیاده‌سازی، تبلیغات و کارمزد واسطه‌گری طبقه‌بندی کن. تاریخ تحقق، دوره ارائه خدمت، قرارداد، صورتحساب، لغو و استرداد را تطبیق بده؛ کل گردش وجوه پلتفرم را بدون تفکیک وجوه متعلق به فروشندگان ثالث، درآمد خود شرکت فرض نکن.',
      'تمام وجوهی که وارد حساب بانکی پلتفرم می‌شود، بدون توجه به مالک وجوه درآمد قطعی شرکت است.',
      'درآمد اشتراک فقط هنگام برداشت وجه از حساب بانکی و نه در زمان ارائه خدمت قابل بررسی است.',
    ];
    const gatewayOptions = [
      'گزارش درگاه و پرداخت‌یار را با شناسه تراکنش، سفارش، صورتحساب، برگشت وجه، کارمزد، تسویه بانکی و دفتر کل تطبیق بده. وجوه وصولی به نمایندگی از فروشندگان یا وجوه قابل استرداد مشتریان را از درآمد و بدهی‌های خود شرکت تفکیک کن؛ اختلاف تاریخ تسویه یا کارمزد به‌تنهایی فروش پنهان نیست.',
      'مبلغ خالص واریزی پرداخت‌یار را بدون تطبیق با گردش ناخالص و کارمزد، فروش اظهارشده تلقی کن.',
      'تمام واریزی‌های تجمیعی درگاه، حتی مبالغ فروشندگان ثالث، متعلق به شرکت پلتفرم است.',
    ];
    const vatOptions = [
      'نرم‌افزار، اشتراک، میزبانی، پشتیبانی، تبلیغات و خدمات دیجیتال را بر اساس ماهیت واقعی و شناسه کالا/خدمت و مقررات دوره بررسی کن؛ صرف عنوان فناوری یا نرم‌افزار موجب معافیت نیست. فقط مواردی که صریحاً در ماده ۹ یا قانون خاص معاف شده‌اند معاف‌اند. اعتبار مالیات خرید نیز به صورتحساب معتبر، فعالیت مشمول و شرایط قانونی وابسته است؛ نرخ را برای تاریخ معامله کنترل کن و ثابت فرض نکن.',
      'تمام خدمات نرم‌افزاری و دیجیتال صرفاً به دلیل ماهیت فناورانه از ارزش افزوده معاف هستند.',
      'هیچ‌یک از خدمات دیجیتال تحت هیچ شرایطی نمی‌تواند مشمول معافیت قانونی باشد.',
    ];
    const costOptions = [
      'هزینه تبلیغات، زیرساخت ابری، سرور، توسعه نرم‌افزار، پیمانکار، حقوق و دستمزد و خرید ارزی را با قرارداد، خروجی خدمت، صورتحساب الکترونیکی، پرداخت و ارتباط با فعالیت تطبیق بده. طبق تبصره ۵ ماده ۲ قانون پایانه‌های فروشگاهی، اصل بر پذیرش هزینه دارای صورتحساب الکترونیکی است؛ هزینه‌های فاقد امکان صدور صورتحساب مانند برخی هزینه‌های ارزی یا واردات، باید طبق تبصره ۷ و از مسیر کارپوشه تجاری اعلام و بررسی شوند.',
      'هزینه‌های ثبت‌شده در دفاتر حتی بدون سند، صورتحساب یا ارتباط با فعالیت، همگی قابل قبول‌اند.',
      'هزینه‌های فاقد صورتحساب الکترونیکی در هیچ شرایطی قابل رسیدگی و پذیرش نیستند.',
    ];
    const invoiceOptions = [
      'صورتحساب‌های اشتراک و فروش خدمت را با شناسه یکتای مالیاتی، شناسه کالا/خدمت، خریدار، دوره خدمت، اصلاحی، ابطالی و برگشت از فروش تطبیق بده. درآمدهایی که امکان صدور صورتحساب الکترونیکی ندارند نیز در موارد مقرر باید در سامانه مؤدیان ثبت شوند. داده‌های سامانه اصل بر صحت دارند مگر خلاف آن اثبات شود؛ مغایرت سیستمی را پیش از احراز، تخلف قطعی تلقی نکن.',
      'ثبت فروش در نرم‌افزار حسابداری داخلی، در همه موارد جایگزین تکالیف سامانه مؤدیان است.',
      'درآمد خدمات دیجیتال به دلیل غیرحضوری بودن از ثبت در سامانه مؤدیان خارج است.',
    ];
    return Card(
      key: const ValueKey('city-digital-audit-case-panel'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('رسیدگی مالیاتی شرکت فناوری و کسب‌وکار دیجیتال | پرونده ۱۴۰۵-۰۵۴',
            style: TextStyle(color: gold, fontWeight: FontWeight.w900, fontSize: 15)),
          const Text('اشتراک، فروش نرم‌افزار، خدمات ابری، تبلیغات، پرداخت‌یار و هزینه‌های دیجیتال را بررسی کن.',
            style: TextStyle(fontSize: 11, height: 1.8)),
          const Divider(),
          const Text('شش مدرک پرونده را بررسی کن', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          ...docs.asMap().entries.map((e) => CheckboxListTile(
            key: ValueKey('city-digital-document-' + e.key.toString()),
            value: _isCaseDocumentReviewed(_reviewedDigitalDocs, e.value.$1),
            onChanged: (v) => _setCaseDocumentReviewed(_reviewedDigitalDocs, e.value.$1, v),
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(e.value.$1, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
            subtitle: Text(e.value.$2, style: const TextStyle(fontSize: 11, height: 1.5)),
          )),
          const Divider(),
          const Text('پنج تصمیم تخصصی ممیز', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-digital-revenue'), value: _restoredDecisionValue('city-digital-revenue', _digitalRevenue), isExpanded: true,
            decoration: const InputDecoration(labelText: '۱. تفکیک درآمدهای دیجیتال'),
            items: revenueOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _digitalRevenue = v); _saveDecisionAnswer('city-digital-revenue', v); },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-digital-gateway'), value: _restoredDecisionValue('city-digital-gateway', _digitalGateway), isExpanded: true,
            decoration: const InputDecoration(labelText: '۲. تطبیق درگاه و پرداخت‌یار'),
            items: gatewayOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _digitalGateway = v); _saveDecisionAnswer('city-digital-gateway', v); },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-digital-vat'), value: _restoredDecisionValue('city-digital-vat', _digitalVat), isExpanded: true,
            decoration: const InputDecoration(labelText: '۳. ارزش افزوده خدمات دیجیتال'),
            items: vatOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _digitalVat = v); _saveDecisionAnswer('city-digital-vat', v); },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-digital-costs'), value: _restoredDecisionValue('city-digital-costs', _digitalCosts), isExpanded: true,
            decoration: const InputDecoration(labelText: '۴. هزینه‌های قابل قبول و صورتحساب'),
            items: costOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _digitalCosts = v); _saveDecisionAnswer('city-digital-costs', v); },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-digital-invoices'), value: _restoredDecisionValue('city-digital-invoices', _digitalInvoices), isExpanded: true,
            decoration: const InputDecoration(labelText: '۵. تکالیف سامانه مؤدیان'),
            items: invoiceOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _digitalInvoices = v); _saveDecisionAnswer('city-digital-invoices', v); },
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const ValueKey('city-check-digital-audit-case'),
            onPressed: _checkDigitalAuditCase,
            icon: const Icon(Icons.fact_check_rounded),
            label: const Text('ارزیابی رسیدگی و ذخیره گزارش'),
          ),
          if (digitalAuditFeedback != null)
            Padding(padding: const EdgeInsets.only(top: 8),
              child: Text(digitalAuditFeedback!, key: const ValueKey('city-digital-feedback'),
                style: const TextStyle(color: gold, fontWeight: FontWeight.w800))),
          if (digitalAuditSolved)
            const Text('گزارش آموزشی در بخش آخرین گزارش ذخیره شد.',
              style: TextStyle(color: gold, fontSize: 11)),
          TextButton(
            onPressed: () => setState(() => digitalAuditOpen = false),
            child: const Text('بازگشت به اداره'),
          ),
        ]),
      ),
    );
  }

  Widget _exportAuditCasePanel() {
    const docs = [
      ('قرارداد فروش خارجی و سفارش خریدار', 'قرارداد، اینکوترمز، مشخصات خریدار، مقدار، قیمت و شرایط تحویل.'),
      ('اظهارنامه و پروانه سبز گمرکی', 'کوتاژ، پروانه صادراتی، برگ خروج، وزن و ارزش اظهارشده.'),
      ('بارنامه و اسناد حمل و بیمه', 'بارنامه، قبض باسکول، گواهی مبدأ، بیمه و رسید تحویل.'),
      ('صورتحساب الکترونیکی صادرات', 'الگوی صادرات، شناسه کالا/خدمت، شماره کوتاژ و اطلاعات صورتحساب.'),
      ('اسناد ارزی و بانکی', 'وصول ارز، حواله، تعهد ارزی، تسویه و مبنای تسعیر.'),
      ('اسناد واردات و ترخیص', 'ثبت سفارش، پروفرما، اظهارنامه واردات، ترخیص، حقوق ورودی و VAT پرداختی.'),
    ];
    const goodsOptions = [
      'صادرات را با پروانه سبز گمرکی/گواهی خروج، اظهارنامه، بارنامه، اسناد حمل، قرارداد، صورتحساب الکترونیکی صادرات و وصول وجه تطبیق بده. صادرات عبوری، صادرات قطعی و برگشت کالا را از هم جدا کن و شماره کوتاژ و مقدار و ارزش کالا را بین اسناد تطبیق بده.',
      'صرف صدور فاکتور خارجی برای احراز صادرات قطعی و برخورداری از آثار مالیاتی کافی است.',
      'هرگونه خروج کالا از انبار، بدون پروانه یا گواهی خروج گمرکی، صادرات قطعی محسوب می‌شود.',
    ];
    const rateOptions = [
      'ماده ۱۴۱ قانون مالیات‌های مستقیم، ۱۰۰ درصد درآمد صادرات خدمات، کالاهای غیرنفتی و محصولات بخش کشاورزی را با نرخ صفر مشمول می‌کند؛ برای صادرات مواد خام و کالاهای واسطه‌ای نیمه‌خام، حکم ۲۰ درصد درآمد با نرخ صفر است. ماهیت کالا و قرار گرفتن آن در فهرست مصوب را احراز کن؛ نرخ صفر به معنی معافیت از تکالیف اظهار و ارائه اسناد نیست و درآمد کتمان‌شده را پوشش نمی‌دهد.',
      'تمام صادرات کالا و خدمات بدون توجه به ماهیت کالا و فهرست مصوب، صددرصد نرخ صفر دارد.',
      'نرخ صفر ماده ۱۴۱ فقط به مبلغ ارز وصول‌شده تعلق می‌گیرد و اسناد اظهارنامه اهمیتی ندارد.',
    ];
    const vatOptions = [
      'طبق ماده ۱۰ قانون مالیات بر ارزش افزوده، صادرات کالا با پروانه سبز گمرکی یا برگ خروج و صادرات خدمات با مدارک مقرر قانونی از مالیات و عوارض معاف است و مالیات و عوارض خرید نهاده‌های مربوط مسترد می‌شود. با این حال تبصره ۲ ماده ۱۰ استرداد مالیات و عوارض خرید برای صادرات مواد خام و مواد اولیه تولیدِ مذکور در فهرست ماده ۱۴۱ را ممنوع کرده است؛ بنابراین نوع کالا و فهرست قانونی را کنترل کن.',
      'مالیات خرید تمام مواد خام صادراتی بدون استثنا قابل استرداد است.',
      'صادرات کالا و خدمات هیچ‌گاه امکان استرداد مالیات خرید را ندارد.',
    ];
    const currencyOptions = [
      'درآمد صادرات و سود تسعیر ارز که امکان صدور صورتحساب الکترونیکی موضوع ماده ۵ قانون پایانه‌های فروشگاهی را ندارند نیز باید در سامانه مؤدیان ثبت شوند. رفع تعهد ارزی، بازگشت ارز و مهلت‌ها را بر اساس مقررات ارزی و بخشنامه‌های لازم‌الاجرا در تاریخ معامله و اسناد بانک مرکزی بررسی کن؛ صرف اختلاف زمان یا نرخ تسعیر، بدون بررسی مبنا و دوره، دلیل کتمان فروش نیست.',
      'درآمد صادرات و سود تسعیر ارز از ثبت در سامانه مؤدیان معاف است.',
      'هر اختلاف نرخ ارز، بدون بررسی اسناد و دوره، درآمد کتمان‌شده محسوب می‌شود.',
    ];
    const importOptions = [
      'برای واردات، پروفرما، ثبت سفارش، اظهارنامه و پروانه ترخیص، قبض انبار، اسناد پرداخت حقوق ورودی و مالیات ارزش افزوده، حمل و انتقال به انبار و ثبت خرید را تطبیق بده. مالیات ارزش افزوده واردات فقط با احراز پرداخت واقعی، هویت واردکننده، فعالیت مشمول و شرایط قانونی اعتبار مالیاتی قابل بررسی است؛ حقوق ورودی و هزینه‌های مستقیم خرید را از مالیات قابل استرداد تفکیک کن.',
      'ثبت سفارش یا پروفرما به‌تنهایی اثبات پرداخت مالیات ارزش افزوده واردات و ایجاد اعتبار قطعی است.',
      'حقوق ورودی گمرکی و مالیات ارزش افزوده واردات یک قلم هستند و باید در دفاتر ادغام شوند.',
    ];
    return Card(
      key: const ValueKey('city-export-audit-case-panel'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('رسیدگی مالیاتی شرکت‌های صادراتی و وارداتی | پرونده ۱۴۰۵-۰۵۳',
            style: TextStyle(color: gold, fontWeight: FontWeight.w900, fontSize: 15)),
          const Text('صادرات قطعی، نرخ صفر، استرداد VAT، تعهد ارزی و اعتبار واردات را بررسی کن.',
            style: TextStyle(fontSize: 11, height: 1.8)),
          const Divider(),
          const Text('شش مدرک پرونده را بررسی کن', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          ...docs.asMap().entries.map((e) => CheckboxListTile(
            key: ValueKey('city-export-document-' + e.key.toString()),
            value: _isCaseDocumentReviewed(_reviewedExportDocs, e.value.$1),
            onChanged: (v) => _setCaseDocumentReviewed(_reviewedExportDocs, e.value.$1, v),
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(e.value.$1, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
            subtitle: Text(e.value.$2, style: const TextStyle(fontSize: 11, height: 1.5)),
          )),
          const Divider(),
          const Text('پنج تصمیم تخصصی ممیز', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-export-goods'), value: _restoredDecisionValue('city-export-goods', _exportGoods), isExpanded: true,
            decoration: const InputDecoration(labelText: '۱. احراز صادرات کالا'),
            items: goodsOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _exportGoods = v); _saveDecisionAnswer('city-export-goods', v); },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-export-rate'), value: _restoredDecisionValue('city-export-rate', _exportRate), isExpanded: true,
            decoration: const InputDecoration(labelText: '۲. نرخ صفر ماده ۱۴۱'),
            items: rateOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _exportRate = v); _saveDecisionAnswer('city-export-rate', v); },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-export-vat'), value: _restoredDecisionValue('city-export-vat', _exportVat), isExpanded: true,
            decoration: const InputDecoration(labelText: '۳. استرداد مالیات ارزش افزوده'),
            items: vatOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _exportVat = v); _saveDecisionAnswer('city-export-vat', v); },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-export-currency'), value: _restoredDecisionValue('city-export-currency', _exportCurrency), isExpanded: true,
            decoration: const InputDecoration(labelText: '۴. تعهد ارزی و ثبت درآمد صادرات'),
            items: currencyOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _exportCurrency = v); _saveDecisionAnswer('city-export-currency', v); },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-export-import'), value: _restoredDecisionValue('city-export-import', _exportImport), isExpanded: true,
            decoration: const InputDecoration(labelText: '۵. اعتبار مالیاتی واردات'),
            items: importOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _exportImport = v); _saveDecisionAnswer('city-export-import', v); },
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const ValueKey('city-check-export-audit-case'),
            onPressed: _checkExportAuditCase,
            icon: const Icon(Icons.fact_check_rounded),
            label: const Text('ارزیابی رسیدگی و ذخیره گزارش'),
          ),
          if (exportAuditFeedback != null)
            Padding(padding: const EdgeInsets.only(top: 8),
              child: Text(exportAuditFeedback!, key: const ValueKey('city-export-feedback'),
                style: const TextStyle(color: gold, fontWeight: FontWeight.w800))),
          if (exportAuditSolved)
            const Text('گزارش آموزشی در بخش آخرین گزارش ذخیره شد.',
              style: TextStyle(color: gold, fontSize: 11)),
          TextButton(
            onPressed: () => setState(() => exportAuditOpen = false),
            child: const Text('بازگشت به اداره'),
          ),
        ]),
      ),
    );
  }

  Widget _constructionAuditCasePanel() {
    const docs = [
      ('پروانه ساخت، پایان‌کار و پرونده شهرداری', 'پروانه، اصلاحیه‌ها، گزارش پیشرفت، پایان‌کار و مشخصات شهر محل پروژه.'),
      ('قراردادهای پیش‌فروش و اسناد دریافت', 'قرارداد، الحاقیه، فسخ، صورت‌حساب، دریافت بانکی و تحویل واحد.'),
      ('دفتر پروژه و بهای تمام‌شده', 'زمین، مصالح، دستمزد، سربار، کار در جریان ساخت و واحد تکمیل‌شده.'),
      ('قراردادهای پیمانکاری و صورت‌وضعیت', 'متره، صورت‌وضعیت تأییدشده، تعدیل، کسورات و پرداخت پیمانکار.'),
      ('قرارداد مشارکت در ساخت و تخصیص واحد', 'آورده طرفین، سهم مالک و سازنده، تعهدات و اسناد انتقال.'),
      ('اسناد نقل‌وانتقال و اظهارنامه‌ها', 'ارزش معاملاتی، دفترخانه، مالیات ماده ۵۹، ماده ۷۷ و اظهارنامه عملکرد.'),
    ];
    const salesOptions = [
      'پیش‌فروش و فروش قطعی را بر اساس قرارداد، الحاقیه، تاریخ تحقق، صورت‌حساب‌ها، دریافت‌ها و تحویل واحد تطبیق بده. پیش‌دریافت به‌تنهایی و بدون بررسی شرایط قرارداد و مقررات، معادل درآمد قطعی یا فروش پنهان نیست؛ واحدهای فروخته‌شده، فسخ‌شده و مانده تعهدات جداگانه ردیابی شوند.',
      'تمام مبالغ پیش‌دریافت‌شده بدون بررسی قرارداد، در همان روز الزاماً درآمد قطعی است.',
      'فقط وجوه واریزی بانکی فروش محسوب می‌شود و قراردادهای قطعی و مطالبات اهمیتی ندارند.',
    ];
    const costOptions = [
      'بهای تمام‌شده هر پروژه را با زمین، مصالح، دستمزد، پیمانکاران، هزینه‌های مستقیم و سهم مستند سربار تطبیق بده. هزینه‌های مشترک بین پروژه‌ها بر مبنای منطقی و ثابت تخصیص یابد؛ هزینه فاقد سند، شخصی یا مربوط به پروژه دیگر خودکار قابل قبول نیست. موجودی کار در جریان ساخت و واحدهای تکمیل‌شده با صورت‌وضعیت و گزارش پیشرفت تطبیق داده شوند.',
      'تمام هزینه‌های ثبت‌شده در حساب پروژه بدون سند و ارتباط با پروژه قابل قبول است.',
      'کل هزینه‌های چند پروژه را می‌توان بدون مبنای تخصیص به پروژه پرفروش منتقل کرد.',
    ];
    const partnerOptions = [
      'در مشارکت در ساخت، سهم مالک زمین و سازنده، آورده هر طرف، تعهدات ساخت، واحدهای تخصیصی، قدرالسهم و زمان انتقال را از قرارداد و الحاقیه‌ها استخراج کن. صرف عنوان مشارکت یا تقسیم واحدها، ماهیت مالیاتی و زمان شناسایی درآمد را تعیین نمی‌کند؛ واقعیت اقتصادی، مالکیت، تعهدات و اسناد انتقال ملاک بررسی است.',
      'در هر مشارکت، تمام درآمد ساخت متعلق به سازنده است و سهم مالک زمین نادیده گرفته می‌شود.',
      'تقسیم واحدها به‌تنهایی برای تعیین قطعی درآمد و مالیات هر طرف کافی است.',
    ];
    const vatOptions = [
      'انتقال قطعی اموال غیرمنقول در چارچوب بند مربوط ماده ۹ قانون مالیات بر ارزش افزوده از معافیت برخوردار است؛ اما خدمات مستقل ساختمانی، پیمانکاری، مدیریت پروژه و مصالح فروخته‌شده جداگانه و با توجه به ماهیت معامله بررسی می‌شوند. معافیت انتقال ملک را به تمام اجزای قرارداد تعمیم نده و اعتبار مالیات خرید را نیز خودکار فرض نکن.',
      'تمام خدمات پیمانکاری، مدیریت پروژه و فروش مصالح صرفاً به دلیل ارتباط با ساختمان معاف است.',
      'انتقال قطعی ملک در همه حالات مشمول نرخ عمومی ارزش افزوده است.',
    ];
    const transferOptions = [
      'ماده ۷۷ قانون مالیات‌های مستقیم درآمد اشخاص حقیقی و حقوقی ناشی از ساخت و فروش ساختمان را حسب مورد تابع مقررات مالیات بر درآمد می‌داند. تبصره ۱ آن برای اولین نقل‌وانتقال ساختمان‌های مشمول، مالیات علی‌الحساب ۱۰ درصد ارزش معاملاتی مقرر کرده که مالیات قطعی پس از رسیدگی تعیین می‌شود؛ شمول تبصره‌ها، استثناها، پایان‌کار و شهر محل پروژه را احراز کن. مالیات نقل‌وانتقال قطعی ماده ۵۹ را با مالیات عملکرد ماده ۷۷ یکی نگیر.',
      'نرخ ۱۰ درصد تبصره ۱ ماده ۷۷، مالیات قطعی عملکرد تمام شرکت‌ها و همه نقل‌وانتقال‌هاست.',
      'با پرداخت مالیات ماده ۵۹، مالیات عملکرد ناشی از ساخت و فروش همیشه منتفی می‌شود.',
    ];
    return Card(
      key: const ValueKey('city-construction-audit-case-panel'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('رسیدگی مالیاتی شرکت‌های ساختمانی و انبوه‌سازان | پرونده ۱۴۰۵-۰۵۲',
            style: TextStyle(color: gold, fontWeight: FontWeight.w900, fontSize: 15)),
          const Text('پیش‌فروش، مشارکت در ساخت، بهای تمام‌شده، پیمانکاران و نقل‌وانتقال را بررسی کن.',
            style: TextStyle(fontSize: 11, height: 1.8)),
          const Divider(),
          const Text('شش مدرک پرونده را بررسی کن', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          ...docs.asMap().entries.map((e) => CheckboxListTile(
            key: ValueKey('city-construction-document-' + e.key.toString()),
            value: _isCaseDocumentReviewed(_reviewedConstructionDocs, e.value.$1),
            onChanged: (v) => _setCaseDocumentReviewed(_reviewedConstructionDocs, e.value.$1, v),
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(e.value.$1, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
            subtitle: Text(e.value.$2, style: const TextStyle(fontSize: 11, height: 1.5)),
          )),
          const Divider(),
          const Text('پنج تصمیم تخصصی ممیز', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-construction-sales'), value: _restoredDecisionValue('city-construction-sales', _constructionSales), isExpanded: true,
            decoration: const InputDecoration(labelText: '۱. پیش‌فروش و تحقق درآمد'),
            items: salesOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _constructionSales = v); _saveDecisionAnswer('city-construction-sales', v); },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-construction-cost'), value: _restoredDecisionValue('city-construction-cost', _constructionCost), isExpanded: true,
            decoration: const InputDecoration(labelText: '۲. بهای تمام‌شده پروژه'),
            items: costOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _constructionCost = v); _saveDecisionAnswer('city-construction-cost', v); },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-construction-partner'), value: _restoredDecisionValue('city-construction-partner', _constructionPartner), isExpanded: true,
            decoration: const InputDecoration(labelText: '۳. مشارکت در ساخت'),
            items: partnerOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _constructionPartner = v); _saveDecisionAnswer('city-construction-partner', v); },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-construction-vat'), value: _restoredDecisionValue('city-construction-vat', _constructionVat), isExpanded: true,
            decoration: const InputDecoration(labelText: '۴. ارزش افزوده معاملات ملکی'),
            items: vatOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _constructionVat = v); _saveDecisionAnswer('city-construction-vat', v); },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-construction-transfer'), value: _restoredDecisionValue('city-construction-transfer', _constructionTransfer), isExpanded: true,
            decoration: const InputDecoration(labelText: '۵. مواد ۵۹ و ۷۷'),
            items: transferOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _constructionTransfer = v); _saveDecisionAnswer('city-construction-transfer', v); },
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const ValueKey('city-check-construction-audit-case'),
            onPressed: _checkConstructionAuditCase,
            icon: const Icon(Icons.fact_check_rounded),
            label: const Text('ارزیابی رسیدگی و ذخیره گزارش'),
          ),
          if (constructionAuditFeedback != null)
            Padding(padding: const EdgeInsets.only(top: 8),
              child: Text(constructionAuditFeedback!, key: const ValueKey('city-construction-feedback'),
                style: const TextStyle(color: gold, fontWeight: FontWeight.w800))),
          if (constructionAuditSolved)
            const Text('گزارش آموزشی در بخش آخرین گزارش ذخیره شد.',
              style: TextStyle(color: gold, fontSize: 11)),
          TextButton(
            onPressed: () => setState(() => constructionAuditOpen = false),
            child: const Text('بازگشت به اداره'),
          ),
        ]),
      ),
    );
  }

  Widget _pharmaAuditCasePanel() {
    const docs = [
      ('مجوزها و فهرست شناسه کالا/خدمت', 'مجوز تولید/واردات، شناسه دقیق دارو، واکسن و اقلام درمانی.'),
      ('صورتحساب فروش و اسناد برگشت', 'صورتحساب اصلی، اصلاحی/برگشت، تخفیف و تسویه مشتری.'),
      ('کاردکس و اسناد انقضا و امحاء', 'بچ و سری ساخت، تاریخ انقضا، صورتجلسه و مجوز امحاء.'),
      ('قراردادها و اسناد تبلیغات', 'قرارداد رسانه، مجوز تبلیغ، محتوای منتشرشده و پرداخت.'),
      ('قرارداد و اسناد شرکت‌های پخش', 'حواله خروج، رسید انبار، برگشت از پخش و مطالبات.'),
      ('دفاتر، بانک و اظهارنامه ارزش افزوده', 'ثبت درآمد و هزینه، پرداخت‌ها و تفکیک فعالیت‌های معاف/مشمول.'),
    ];
    const salesOptions = [
      'فروش ناخالص دارو و اقلام درمانی ۱۸٬۰۰۰، برگشت از فروش ۸۰۰ و تخفیفات مستند ۴۰۰ میلیون ریال است؛ فروش خالص محاسباتی ۱۶٬۸۰۰ میلیون ریال می‌شود. برگشت و تخفیف را با صورتحساب ارجاعی/اصلاحی، شناسه صورتحساب اصلی، رسید انبار و تسویه مشتری تطبیق بده.',
      'تمام تخفیفات و برگشت‌ها بدون صورتحساب یا رسید انبار از فروش کسر می‌شوند.',
      'فقط مبلغ وصول‌شده بانکی فروش محسوب می‌شود و مطالبات ثبت‌شده نادیده گرفته می‌شود.',
    ];
    const vatOptions = [
      'بند ۱۵ ماده ۹ قانون مالیات بر ارزش افزوده، انواع دارو و واکسن انسانی و دامی، لوازم مصرفی درمانی و لوازم توانبخشی را معاف می‌کند. انطباق دقیق کالا با عنوان قانونی و شناسه کالا/خدمت را احراز کن؛ تجهیزات پزشکی را صرفاً به دلیل نام یا مصرف درمانی خودکار مشمول این بند ندان. معافیت عرضه به معنی اعتبار خودکار مالیات خرید مرتبط نیست؛ اعتبار خرید و هزینه‌های مشترک را طبق مواد ۸ و ۹ تفکیک کن.',
      'تمام تجهیزات پزشکی، خدمات تبلیغاتی و هر کالای فروخته‌شده توسط شرکت دارویی معاف است.',
      'دارو و واکسن انسانی و دامی همواره مشمول نرخ عمومی ارزش افزوده هستند.',
    ];
    const inventoryOptions = [
      'موجودی اول دوره ۲٬۰۰۰، خرید ۹٬۰۰۰، موجودی پایان دوره سالم ۲٬۵۰۰ و کالای منقضی/امحاءشده ۵۰۰ میلیون ریال است. گردش مقداری و ریالی، بچ/سری ساخت، تاریخ انقضا، صورتجلسه امحاء، مجوزهای لازم، برگشت به تأمین‌کننده و پوشش بیمه را بررسی کن. کالای منقضی‌شده صرف ثبت حسابداری خودکار هزینه قابل قبول نیست و نباید در بهای تمام‌شده و ضایعات دوباره منظور شود.',
      'تمام کالای منقضی‌شده بدون صورتجلسه یا مدرک خودکار هزینه قابل قبول است.',
      'کالای منقضی‌شده باید هم در بهای تمام‌شده و هم جداگانه به‌عنوان هزینه امحاء ثبت شود.',
    ];
    const marketingOptions = [
      'هزینه تبلیغات و بازاریابی ۶۰۰ میلیون ریال است. قرارداد رسانه/نماینده، محتوای تبلیغ، مجوزهای لازم، گزارش انتشار، صورتحساب الکترونیکی، پرداخت و ارتباط با فعالیت مؤسسه را کنترل کن. تبلیغات محصول دارویی یا پزشکی علاوه بر مواد ۱۴۷ و ۱۴۸ قانون مالیات‌های مستقیم باید با محدودیت‌ها و مجوزهای تخصصی تبلیغات سلامت سنجیده شود؛ صرف پرداخت وجه دلیل پذیرش هزینه نیست.',
      'تمام هزینه تبلیغات، حتی بدون قرارداد، مجوز، مدرک انتشار یا صورتحساب، قابل قبول است.',
      'هزینه تبلیغات دارویی در هیچ شرایطی قابل قبول مالیاتی نیست.',
    ];
    const distributionOptions = [
      'فروش به شرکت‌های پخش ۱۲٬۰۰۰ میلیون ریال و مانده مطالبات پایان دوره ۱٬۵۰۰ میلیون ریال است. فاکتور، حواله خروج، رسید انبار پخش، سری ساخت، برگشت از پخش، تخفیف حجمی، پورسانت و وصول بانکی را تطبیق بده. اختلاف سامانه‌ای به‌تنهایی اثبات فروش پنهان یا معامله صوری نیست.',
      'ثبت فروش در دفتر شرکت تولیدکننده برای اثبات تحویل به پخش و وصول وجه کافی است.',
      'هر اختلاف در موجودی شرکت پخش به‌طور قطعی درآمد کتمان‌شده تولیدکننده است.',
    ];
    return Card(
      key: const ValueKey('city-pharma-audit-case-panel'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('رسیدگی مالیاتی شرکت‌های دارویی و پخش تجهیزات پزشکی | پرونده ۱۴۰۵-۰۵۱',
            style: TextStyle(color: gold, fontWeight: FontWeight.w900, fontSize: 15)),
          const Text('فروش و برگشت، معافیت اقلام درمانی، انقضای موجودی، تبلیغات و زنجیره پخش را بررسی کن.',
            style: TextStyle(fontSize: 11, height: 1.8)),
          const Divider(),
          const Text('شش مدرک پرونده را بررسی کن', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          ...docs.asMap().entries.map((e) => CheckboxListTile(
            key: ValueKey('city-pharma-document-' + e.key.toString()),
            value: _isCaseDocumentReviewed(_reviewedPharmaDocs, e.value.$1),
            onChanged: (v) => _setCaseDocumentReviewed(_reviewedPharmaDocs, e.value.$1, v),
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(e.value.$1, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
            subtitle: Text(e.value.$2, style: const TextStyle(fontSize: 11, height: 1.5)),
          )),
          const Divider(),
          const Text('پنج تصمیم تخصصی ممیز', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-pharma-sales'), value: _restoredDecisionValue('city-pharma-sales', _pharmaSales), isExpanded: true,
            decoration: const InputDecoration(labelText: '۱. فروش، برگشت و تخفیف'),
            items: salesOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _pharmaSales = v); _saveDecisionAnswer('city-pharma-sales', v); },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-pharma-vat'), value: _restoredDecisionValue('city-pharma-vat', _pharmaVat), isExpanded: true,
            decoration: const InputDecoration(labelText: '۲. دامنه معافیت ارزش افزوده'),
            items: vatOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _pharmaVat = v); _saveDecisionAnswer('city-pharma-vat', v); },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-pharma-inventory'), value: _restoredDecisionValue('city-pharma-inventory', _pharmaInventory), isExpanded: true,
            decoration: const InputDecoration(labelText: '۳. کالای منقضی و امحاءشده'),
            items: inventoryOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _pharmaInventory = v); _saveDecisionAnswer('city-pharma-inventory', v); },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-pharma-marketing'), value: _restoredDecisionValue('city-pharma-marketing', _pharmaMarketing), isExpanded: true,
            decoration: const InputDecoration(labelText: '۴. تبلیغات و بازاریابی'),
            items: marketingOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _pharmaMarketing = v); _saveDecisionAnswer('city-pharma-marketing', v); },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-pharma-distribution'), value: _restoredDecisionValue('city-pharma-distribution', _pharmaDistribution), isExpanded: true,
            decoration: const InputDecoration(labelText: '۵. زنجیره پخش و مطالبات'),
            items: distributionOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _pharmaDistribution = v); _saveDecisionAnswer('city-pharma-distribution', v); },
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const ValueKey('city-check-pharma-audit-case'),
            onPressed: _checkPharmaAuditCase,
            icon: const Icon(Icons.fact_check_rounded),
            label: const Text('ارزیابی رسیدگی و ذخیره گزارش'),
          ),
          if (pharmaAuditFeedback != null)
            Padding(padding: const EdgeInsets.only(top: 8),
              child: Text(pharmaAuditFeedback!, key: const ValueKey('city-pharma-feedback'),
                style: const TextStyle(color: gold, fontWeight: FontWeight.w800))),
          if (pharmaAuditSolved)
            const Text('گزارش آموزشی در بخش آخرین گزارش ذخیره شد.',
              style: TextStyle(color: gold, fontSize: 11)),
          TextButton(
            onPressed: () => setState(() => pharmaAuditOpen = false),
            child: const Text('بازگشت به اداره'),
          ),
        ]),
      ),
    );
  }

  Widget _logisticsAuditCasePanel() {
    const docs = [
      ('قراردادهای حمل و الحاقیه‌ها', 'نرخ حمل، مسیر، مسئولیت طرفین، شرایط تحویل و تعدیلات.'),
      ('بارنامه‌ها و صورت‌وضعیت‌های حمل', 'شماره بارنامه، مبدأ و مقصد، وزن، کرایه و ابطال/اصلاح.'),
      ('صورتحساب‌های الکترونیکی و کارپوشه', 'تطبیق فروش خدمات، شناسه مالیاتی و دوره ثبت.'),
      ('اسناد ناوگان، سوخت و تعمیرات', 'مالکیت یا اجاره، کارت سوخت، پیمایش، تعمیرگاه و قطعات.'),
      ('قرارداد و اسناد حمل‌کنندگان فرعی', 'هویت پیمانکار، بارنامه، تحویل کالا و تسویه بانکی.'),
      ('دفاتر، بانک و گزارش تحویل کالا', 'درآمد، هزینه، گردش بانکی، باسکول و رسید تحویل.'),
    ];
    const revenueOptions = [
      'درآمد حمل داخلی و بین‌المللی را از روی بارنامه، قرارداد، مسیر، وزن/تناژ، نرخ حمل، صورت‌وضعیت و وصول بانکی تفکیک کن. جمع درآمد ثبت‌شده ۱۵٬۰۰۰ میلیون ریال است؛ اختلاف ۴۵۰ میلیون ریالی بارنامه‌ها با دفتر فروش را موردی ردیابی کن و تا تعیین علت، آن را درآمد قطعی کتمان‌شده یا خطای قطعی فرض نکن.',
      'تمام مبلغ بارنامه‌ها بدون بررسی ابطال، برگشت یا دوره شناسایی، درآمد قطعی همان دوره است.',
      'فقط وجوه واریزی بانک درآمد محسوب می‌شود و بارنامه‌ها ارزش رسیدگی ندارند.',
    ];
    const vatOptions = [
      'جزء ۱۳ بند «ب» ماده ۹ قانون مالیات بر ارزش افزوده، خدمات حمل‌ونقل بار و مسافر درون‌شهری و برون‌شهری و بین‌المللی جاده‌ای، ریلی و دریایی را معاف می‌کند. قانون تفسیر مصوب ۱۴۰۴/۰۲/۰۳ تصریح کرده صدور بارنامه توسط شرکت‌ها و مؤسسات حمل‌ونقل نیز مشمول همین معافیت است. نوع خدمت و ماهیت واقعی دریافتی را احراز کن؛ خدمات مستقل جانبی را خودکار حمل‌ونقل معاف تلقی نکن.',
      'تمام خدمات شرکت لجستیکی، از انبارداری تا مشاوره، بدون توجه به ماهیت از معافیت حمل‌ونقل برخوردارند.',
      'صدور بارنامه همیشه مشمول نرخ عمومی مالیات بر ارزش افزوده است.',
    ];
    const costOptions = [
      'هزینه سوخت ۲٬۴۰۰، تعمیر و نگهداری ۹۰۰ و اجاره ناوگان ۱٬۲۰۰ میلیون ریال است. ارتباط هزینه با فعالیت، دوره وقوع، اسناد پرداخت، پیمایش و مصرف، مالکیت/اجاره وسیله نقلیه و مدارک مثبته را بررسی کن. مواد ۱۴۷ و ۱۴۸ قانون مالیات‌های مستقیم ملاک هزینه قابل قبول‌اند؛ ثبت حسابداری یا پرداخت بانکی به‌تنهایی کافی نیست. استهلاک ناوگان ملکی را از اجاره ناوگان تفکیک کن.',
      'تمام هزینه‌های ثبت‌شده ناوگان بدون سند و بدون بررسی ارتباط با درآمد قابل قبول‌اند.',
      'هزینه سوخت و تعمیرات هیچ‌گاه برای شرکت حمل‌ونقل قابل قبول نیست.',
    ];
    const subcontractOptions = [
      'پرداخت به رانندگان و شرکت‌های حمل فرعی ۳٬۶۰۰ میلیون ریال است. قرارداد، بارنامه، هویت حمل‌کننده، مسیر و تحویل کالا، صورتحساب الکترونیکی یا مستند قانونی جایگزین، تسویه بانکی و ثبت درآمد/هزینه طرفین را تطبیق بده. صرف پرداخت وجه یا وجود قرارداد، انجام واقعی حمل و پذیرش هزینه را ثابت نمی‌کند؛ همچنین از عنوان پیمانکاری به‌تنهایی مالیات تکلیفی پنج‌درصدی نتیجه نگیر.',
      'هر پرداخت به راننده یا پیمانکار فرعی مشمول کسر قطعی پنج درصد مالیات تکلیفی است.',
      'فقط قرارداد کتبی کافی است و نیازی به بارنامه یا اثبات تحویل نیست.',
    ];
    const reconcileOptions = [
      'اطلاعات بارنامه و صورت‌وضعیت حمل‌ونقل از جمله داده‌های معاملاتی قابل تبادل بین دستگاه‌ها و سازمان مالیاتی است. بارنامه‌ها را با صورتحساب‌های الکترونیکی، کارپوشه، قرارداد، باسکول، GPS/گزارش ناوگان، رسید تحویل، برگشت بار و گردش بانکی تطبیق بده. در صورت مغایرت، علت‌هایی مانند ابطال، اصلاح، حمل برگشتی، حمل چندمرحله‌ای یا ثبت در دوره متفاوت را بررسی و نتیجه را مستند کن.',
      'هر مغایرت بارنامه با صورتحساب، بدون بررسی اسناد، اثبات کتمان درآمد است.',
      'اطلاعات بارنامه و صورت‌وضعیت حمل در رسیدگی مالیاتی قابل استفاده نیست.',
    ];
    return Card(
      key: const ValueKey('city-logistics-audit-case-panel'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('رسیدگی مالیاتی شرکت‌های حمل‌ونقل و لجستیک | پرونده ۱۴۰۵-۰۵۰',
            style: TextStyle(color: gold, fontWeight: FontWeight.w900, fontSize: 15)),
          const Text('بارنامه، درآمد حمل، معافیت ارزش افزوده، ناوگان ملکی و استیجاری و پیمانکاران فرعی را تطبیق بده.',
            style: TextStyle(fontSize: 11, height: 1.8)),
          const Divider(),
          const Text('شش مدرک پرونده را بررسی کن', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          ...docs.asMap().entries.map((e) => CheckboxListTile(
            key: ValueKey('city-logistics-document-' + e.key.toString()),
            value: _isCaseDocumentReviewed(_reviewedLogisticsDocs, e.value.$1),
            onChanged: (v) => _setCaseDocumentReviewed(_reviewedLogisticsDocs, e.value.$1, v),
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(e.value.$1, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
            subtitle: Text(e.value.$2, style: const TextStyle(fontSize: 11, height: 1.5)),
          )),
          const Divider(),
          const Text('پنج تصمیم تخصصی ممیز', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-logistics-revenue'), value: _restoredDecisionValue('city-logistics-revenue', _logisticsRevenue),
            isExpanded: true, decoration: const InputDecoration(labelText: '۱. تشخیص و تطبیق درآمد حمل'),
            items: revenueOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _logisticsRevenue = v); _saveDecisionAnswer('city-logistics-revenue', v); },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-logistics-vat'), value: _restoredDecisionValue('city-logistics-vat', _logisticsVat),
            isExpanded: true, decoration: const InputDecoration(labelText: '۲. معافیت خدمات حمل‌ونقل'),
            items: vatOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _logisticsVat = v); _saveDecisionAnswer('city-logistics-vat', v); },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-logistics-costs'), value: _restoredDecisionValue('city-logistics-costs', _logisticsCosts),
            isExpanded: true, decoration: const InputDecoration(labelText: '۳. هزینه‌های ناوگان'),
            items: costOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _logisticsCosts = v); _saveDecisionAnswer('city-logistics-costs', v); },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-logistics-subcontract'), value: _restoredDecisionValue('city-logistics-subcontract', _logisticsSubcontract),
            isExpanded: true, decoration: const InputDecoration(labelText: '۴. حمل‌کنندگان فرعی'),
            items: subcontractOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _logisticsSubcontract = v); _saveDecisionAnswer('city-logistics-subcontract', v); },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-logistics-reconcile'), value: _restoredDecisionValue('city-logistics-reconcile', _logisticsReconcile),
            isExpanded: true, decoration: const InputDecoration(labelText: '۵. تطبیق داده‌ها و مغایرت‌ها'),
            items: reconcileOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _logisticsReconcile = v); _saveDecisionAnswer('city-logistics-reconcile', v); },
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const ValueKey('city-check-logistics-audit-case'),
            onPressed: _checkLogisticsAuditCase,
            icon: const Icon(Icons.fact_check_rounded),
            label: const Text('ارزیابی رسیدگی و ذخیره گزارش'),
          ),
          if (logisticsAuditFeedback != null)
            Padding(padding: const EdgeInsets.only(top: 8),
              child: Text(logisticsAuditFeedback!, key: const ValueKey('city-logistics-feedback'),
                style: const TextStyle(color: gold, fontWeight: FontWeight.w800))),
          if (logisticsAuditSolved)
            const Text('گزارش آموزشی در بخش آخرین گزارش ذخیره شد.',
              style: TextStyle(color: gold, fontSize: 11)),
          TextButton(
            onPressed: () => setState(() => logisticsAuditOpen = false),
            child: const Text('بازگشت به اداره'),
          ),
        ]),
      ),
    );
  }

  Widget _insuranceAuditCasePanel() {
    const docs = [
      ('بیمه‌نامه‌ها و دفتر حق بیمه مستقیم', 'حق بیمه دریافتی ۲۰٬۰۰۰؛ برگشتی و تخفیف ۱٬۰۰۰؛ تفکیک رشته و بیمه‌نامه.'),
      ('قراردادهای اتکایی قبولی و واگذاری', 'قبولی ۲٬۰۰۰؛ برگشتی ۱۰۰؛ واگذاری ۳٬۰۰۰؛ کارمزد و مشارکت سود ۳۰۰ میلیون ریال.'),
      ('پرونده خسارت و اسناد پرداخت', 'خسارت پرداختی ۵٬۰۰۰؛ سهم اتکایی ۸۰۰؛ مستندات ارزیابی، پرداخت و بازیافت.'),
      ('محاسبات اکچوئری و ذخایر فنی', 'ذخیره ابتدای سال ۴٬۰۰۰؛ پایان سال ۵٬۰۰۰؛ روش محاسبه هر رشته و تأییدات.'),
      ('دفتر درآمدهای سرمایه‌گذاری و کارمزد', 'بهره سپرده‌ها، کارمزدها، سایر درآمدها و درآمدهای اتکایی.'),
      ('دفاتر کل، صورت‌های مالی و اظهارنامه', 'هزینه تمبر، پزشکی بیمه زندگی، کارمزد مستقیم، سهم صندوق، مشارکت منافع و سایر هزینه‌ها.'),
    ];
    const premiumOptions = [
      'حق بیمه مستقیم دریافتی ۲۰٬۰۰۰ میلیون ریال است؛ برگشتی و تخفیف ۱٬۰۰۰، بنابراین مبلغ خالص ۱۹٬۰۰۰ است. آن را با بیمه‌نامه‌ها، الحاقیه‌ها، وصول بانکی، ابطال و برگشت حق بیمه و تفکیک رشته‌ها تطبیق بده. حق بیمه به‌تنهایی با وجه نقد بانک یا ذخیره فنی یکی نیست؛ اقلام و زمان شناسایی را مطابق ماده ۱۰۹ و مقررات شورای عالی بیمه احراز کن.',
      'تمام حق بیمه صادره بدون کسر برگشتی و تخفیف و بدون توجه به وصول، یک قلم یکسان است.',
      'حق بیمه فقط در زمان پرداخت خسارت درآمد محسوب می‌شود.',
    ];
    const reOptions = [
      'حق بیمه اتکایی قبولی وصولی ۲٬۰۰۰ پس از کسر برگشتی ۱۰۰، خالص ۱٬۹۰۰ است. حق بیمه اتکایی واگذاری ۳٬۰۰۰، کارمزد و مشارکت سود اتکایی واگذاری ۳۰۰، بهره سپرده اتکایی نزد بیمه‌گر واگذارکننده ۱۰۰ و بهره سپرده‌های اتکایی واگذاری ۵۰ میلیون ریال است. قراردادهای اتکایی، سهم هر طرف، دوره پوشش، تسویه و اسناد بانکی را تطبیق بده؛ قبولی و واگذاری را با هم تهاتر یا دوباره‌شماری نکن.',
      'حق بیمه اتکایی قبولی و واگذاری همیشه باید با هم جمع شوند و هیچ‌یک برگشت یا کسر ندارد.',
      'تمام اقلام اتکایی فقط هزینه‌اند و هیچ درآمدی از اتکایی ایجاد نمی‌شود.',
    ];
    const claimsOptions = [
      'خسارت پرداختی بیمه‌های غیرزندگی و بازخرید/سرمایه/مستمری بیمه‌های زندگی ۵٬۰۰۰ میلیون ریال است؛ سهم بیمه‌گران اتکایی از خسارت پرداختی ۸۰۰ میلیون ریال. سهم صندوق تأمین خسارت‌های بدنی از حق بیمه اجباری شخص ثالث ۴۰۰ و سهم مشارکت بیمه‌گذاران در منافع ۳۰۰ میلیون ریال است. پرونده خسارت، رأی/گزارش ارزیابی، رسید پرداخت، قرارداد اتکایی و محاسبه سهم را بررسی کن؛ خسارت برآوردی را با خسارت پرداختی موضوع ماده ۱۰۹ یکی نگیر.',
      'هر خسارت اعلامی حتی بدون ارزیابی یا پرداخت، در تمام موارد معادل خسارت پرداختی است.',
      'سهم بیمه‌گر اتکایی از خسارت، درآمد بیمه‌گذار محسوب می‌شود.',
    ];
    const reserveOptions = [
      'ذخایر فنی ابتدای سال ۴٬۰۰۰ و پایان سال ۵٬۰۰۰ میلیون ریال است. در الگوی ماده ۱۰۹، ذخایر فنی پایان سال در اقلام کاهنده و ذخایر فنی ابتدای سال در اقلام افزاینده محاسبه می‌شود؛ نوع ذخیره، رشته بیمه و روش محاسبه باید طبق تبصره ۱ ماده ۱۰۹ و آیین‌نامه مصوب مربوط احراز شود. مانده دفتر کل یا ذخیره محاسباتی حسابرس را بدون تطبیق با مبنای قانونی و محاسبات اکچوئری به‌طور خودکار نپذیر.',
      'ذخایر فنی ابتدا و پایان سال هر دو در هر شرایطی به درآمد اضافه می‌شوند.',
      'هر ذخیره‌ای که در صورت مالی ثبت شود، بدون بررسی آیین‌نامه قابل قبول است.',
    ];
    const taxOptions = [
      'ماده ۱۰۹ را با تفکیک دقیق اقلام قانونی بازسازی کن. اقلام افزاینده عبارت‌اند از: ذخایر فنی پایان سال مالی قبل؛ حق بیمه مستقیم پس از کسر برگشتی‌ها و تخفیف‌ها؛ حق بیمه اتکایی قبولی پس از کسر برگشتی‌ها؛ کارمزد و مشارکت در سود معاملات اتکایی واگذاری؛ بهره سپرده‌های بیمه اتکایی نزد بیمه‌گر واگذارکننده؛ سهم بیمه‌گران اتکایی بابت خسارت‌های پرداختی مقرر در ماده؛ و سایر درآمدها. اقلام کاهنده عبارت‌اند از: هزینه تمبر قراردادهای بیمه؛ هزینه پزشکی بیمه‌های زندگی؛ کارمزد پرداختی معاملات بیمه مستقیم؛ حق بیمه اتکایی واگذاری؛ سهم صندوق تأمین خسارت‌های بدنی؛ مبالغ پرداختی بابت بازخرید، سرمایه و مستمری بیمه زندگی و خسارت بیمه‌های غیرزندگی؛ سهم مشارکت بیمه‌گذاران در منافع؛ کارمزدها و سهم مشارکت بیمه‌گران در سود معاملات اتکایی قبولی؛ بهره سپرده‌های بیمه اتکایی واگذاری؛ ذخایر فنی پایان سال مالی؛ و سایر هزینه‌ها و استهلاک قابل قبول. در این سناریو، با فرض صحت و عدم هم‌پوشانی اقلام، مجموع افزاینده‌ها ۲۶٬۶۰۰ و مجموع کاهنده‌ها ۱۷٬۰۵۰ و مانده محاسباتی ۹٬۵۵۰ میلیون ریال است. مبلغ ۲٬۰۰۰ میلیون ریال سایر هزینه‌ها و استهلاک در جمع کاهنده‌ها منظور شده است؛ آن را دوباره کسر نکن. مالیات نهایی را بدون کنترل اسناد، ذخایر و مقررات دوره اعلام نکن.',
      'مالیات شرکت بیمه را فقط با اعمال نرخ عمومی روی کل حق بیمه ناخالص محاسبه کن.',
      'هر هزینه یا ذخیره‌ای که مدیریت بیمه اعلام کند، بدون سند از درآمد کسر می‌شود.',
    ];
    return Card(
      key: const ValueKey('city-insurance-audit-case-panel'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('رسیدگی مالیاتی شرکت‌های بیمه | پرونده ۱۴۰۵-۰۴۶',
            style: TextStyle(color: gold, fontWeight: FontWeight.w900, fontSize: 15)),
          const Text('ساختار اختصاصی ماده ۱۰۹ را با بیمه‌نامه، خسارت، اتکایی و ذخایر فنی تطبیق بده.',
            style: TextStyle(fontSize: 11, height: 1.8)),
          const Divider(),
          const Text('شش مدرک پرونده را بررسی کن', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          ...docs.asMap().entries.map((e) => CheckboxListTile(
            key: ValueKey('city-insurance-audit-document-' + e.key.toString()),
            value: _isCaseDocumentReviewed(_reviewedInsuranceAuditDocs, e.value.$1),
            onChanged: (v) => _setCaseDocumentReviewed(_reviewedInsuranceAuditDocs, e.value.$1, v),
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(e.value.$1, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
            subtitle: Text(e.value.$2, style: const TextStyle(fontSize: 11, height: 1.5)),
          )),
          const Divider(),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-insurance-premium'), value: _restoredDecisionValue('city-insurance-premium', _insPremium), isExpanded: true,
            decoration: const InputDecoration(labelText: '۱) حق بیمه مستقیم و برگشتی‌ها', border: OutlineInputBorder()),
            items: premiumOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 7, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _insPremium = v); _saveDecisionAnswer('city-insurance-premium', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-insurance-reinsurance'), value: _restoredDecisionValue('city-insurance-reinsurance', _insReinsurance), isExpanded: true,
            decoration: const InputDecoration(labelText: '۲) بیمه اتکایی قبولی و واگذاری', border: OutlineInputBorder()),
            items: reOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 7, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _insReinsurance = v); _saveDecisionAnswer('city-insurance-reinsurance', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-insurance-claims'), value: _restoredDecisionValue('city-insurance-claims', _insClaims), isExpanded: true,
            decoration: const InputDecoration(labelText: '۳) خسارت پرداختی و سهم اتکایی', border: OutlineInputBorder()),
            items: claimsOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 7, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _insClaims = v); _saveDecisionAnswer('city-insurance-claims', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-insurance-reserve'), value: _restoredDecisionValue('city-insurance-reserve', _insReserve), isExpanded: true,
            decoration: const InputDecoration(labelText: '۴) ذخایر فنی ابتدای و پایان سال', border: OutlineInputBorder()),
            items: reserveOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 7, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _insReserve = v); _saveDecisionAnswer('city-insurance-reserve', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-insurance-tax'), value: _restoredDecisionValue('city-insurance-tax', _insTax), isExpanded: true,
            decoration: const InputDecoration(labelText: '۵) بازسازی درآمد مشمول مالیات طبق ماده ۱۰۹', border: OutlineInputBorder()),
            items: taxOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 8, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _insTax = v); _saveDecisionAnswer('city-insurance-tax', v); },
            ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const ValueKey('city-check-insurance-audit-case'),
            onPressed: _checkInsuranceAuditCase,
            icon: const Icon(Icons.health_and_safety_rounded),
            label: const Text('تحلیل پرونده بیمه و تنظیم گزارش رسیدگی')),
          if (insuranceAuditFeedback != null) ...[
            const SizedBox(height: 8),
            Text(insuranceAuditFeedback!, style: const TextStyle(height: 1.8, fontWeight: FontWeight.w700)),
          ],
          if (insuranceAuditSolved)
            const Text('گزارش آموزشی در بخش آخرین گزارش ذخیره شد.',
              style: TextStyle(color: gold, fontSize: 11)),
          TextButton(
            onPressed: () => setState(() => insuranceAuditCaseOpen = false),
            child: const Text('بازگشت به اداره'),
          ),
        ]),
      ),
    );
  }

  void _openBankAuditCase() {
    _markCaseStarted('city-open-bank-audit-case');
    setState(() {
      bankAuditCaseOpen = true; bankAuditSolved = false;
      contractorProgressAuditOpen = false; knowledgeBasedAuditCaseOpen = false;
      manufacturingAuditCaseOpen = false; importAuditCaseOpen = false;
      governmentContractCaseOpen = false; shellCompanyCaseOpen = false;
      vatChainCaseOpen = false; rentalTaxCaseOpen = false;
      contractorTaxCaseOpen = false; payrollAuditCaseOpen = false;
      vatAuditCaseOpen = false; invoiceNetworkCaseOpen = false;
      lossCompanyCaseOpen = false; relatedPartyCaseOpen = false;
      taxCrimeCaseOpen = false; exceptionalReviewOpen = false;
      councilReviewOpen = false; taxBoardCaseOpen = false;
      objectionCaseOpen = false; documentAuditOpen = false;
      complexAuditCaseOpen = false; forensicAuditCaseOpen = false;
      taxAdjustmentCaseOpen = false; practicalCaseOpen = false;
      auditWorksheetOpen = false; auditWorkflowOpen = false; caseOpen = false;
      _reviewedBankAuditDocs.clear();
      _bankIncome = null; _bankFees = null; _bankReserve = null;
      _bankRelated = null; _bankTax = null;
      bankAuditFeedback = null; feedback = null;
    });
  }

  Future<void> _checkBankAuditCase() async {
    const income = 'مانده تسهیلات ۵۰٬۰۰۰ میلیون ریال است. سود قراردادی شناسایی‌شده ۵٬۰۰۰، وصول‌شده ۳٬۸۰۰ و مانده ۱٬۲۰۰ میلیون ریال است. قرارداد، برنامه اقساط، وضعیت سررسید، امهال، وثایق، وصول بعدی و رویه شناسایی درآمد را بررسی کن؛ صرف عدم وصول، به‌تنهایی مجوز حذف خودکار درآمد یا اثبات وصول آن نیست. تفاوت سود تحقق‌یافته، سود معوق و سود مشکوک‌الوصول را با مستندات و ضوابط قابل اعمال دوره تطبیق بده.';
    const fees = 'درآمد کارمزدی ثبت‌شده ۷۰۰ میلیون ریال است. کارمزد افتتاح، تعهد، ضمانت‌نامه، خدمات پرداخت و سایر خدمات را بر اساس قرارداد، تعرفه و زمان ارائه خدمت تفکیک کن؛ کارمزد دریافت‌شده بابت خدمت آتی را بدون بررسی تعهدات و مبنای شناسایی، تماماً درآمد قطعی دوره فرض نکن. وجه التزام مطالبه‌شده ۳۰۰ و وصول‌شده ۱۰۰ میلیون ریال است؛ مانده ۲۰۰ را با قرارداد، تحقق شرط، محاسبه و قابلیت مطالبه مستند کن.';
    const reserve = 'ذخیره حسابداری مطالبات مشکوک‌الوصول ۱٬۵۰۰ میلیون ریال است؛ مانده ذخیره قبلی ۹۰۰ و مطالبات غیرقابل وصول اثبات‌شده در دوره ۱٬۲۰۰ میلیون ریال است. صرف ثبت ذخیره حسابداری یا مدل زیان اعتباری مورد انتظار، به‌تنهایی پذیرش مالیاتی کل ۱٬۵۰۰ را ثابت نمی‌کند. بند ۲۳ ماده ۱۴۸ را با اثبات مطالبات لاوصول و مازاد بر مانده ذخیره تطبیق بده؛ در فرض ارقام پرونده، مازاد قابل بررسی ۳۰۰ میلیون ریال است، نه کل ذخیره ثبت‌شده. شرایط و مدارک هر مطالبه باید جداگانه احراز شود.';
    const related = 'تسهیلات اشخاص مرتبط ۸٬۰۰۰ میلیون ریال است. مالکیت، مدیریت مشترک، مصوبات اعتباری، وثایق، نرخ و شرایط تسهیلات، جریان وجوه و بازپرداخت را با تسهیلات مشتریان مستقل مقایسه کن. رابطه به‌تنهایی اثبات تخلف نیست؛ اما شرایط غیرمتعارف، تضاد منافع یا نبود مستندات می‌تواند ریسک رسیدگی باشد. تسهیلات اعطایی را با درآمد سود، مانده اصل و دریافت‌های بانکی خلط نکن.';
    const tax = 'دفاتر کل و معین، گزارش سامانه تسهیلات، قراردادها، صورتحساب‌ها، گردش حساب، صورت‌های مالی و اظهارنامه عملکرد را تطبیق بده. هزینه سود و کارمزد پرداختی برای عملیات مؤسسه را با بند ۱۸ ماده ۱۴۸ و سایر هزینه‌ها را با شرایط مواد ۱۴۷ و ۱۴۸ بررسی کن. مطالبات لاوصول فقط در چارچوب بند ۲۳ ماده ۱۴۸ و با اثبات و مازاد بر مانده ذخیره بررسی می‌شود. درآمد مشمول مالیات شخص حقوقی پس از تعدیلات قانونی و با رعایت ماده ۱۰۵ تعیین می‌شود؛ هیچ ذخیره یا هزینه‌ای صرفاً به دلیل ثبت حسابداری خودکار پذیرفته نیست.';
    final correct = _reviewedBankAuditDocs.length == 6 &&
      _bankIncome == income && _bankFees == fees && _bankReserve == reserve &&
      _bankRelated == related && _bankTax == tax;
    final report = [
      'گزارش آموزشی رسیدگی بانک و مؤسسه اعتباری | پرونده ۱۴۰۵-۰۴۵',
      'مؤدی: بانک نمونه آریا؛ دوره فرضی: عملکرد ۱۴۰۵؛ مبالغ میلیون ریال.',
      'مانده تسهیلات: ۵۰٬۰۰۰؛ سود شناسایی‌شده: ۵٬۰۰۰؛ وصول سود: ۳٬۸۰۰؛ مانده سود: ۱٬۲۰۰.',
      'درآمد کارمزدی: ۷۰۰؛ وجه التزام مطالبه‌شده: ۳۰۰؛ وصول وجه التزام: ۱۰۰؛ مانده مطالبه‌شده: ۲۰۰.',
      'ذخیره حسابداری مطالبات مشکوک‌الوصول: ۱٬۵۰۰؛ مانده ذخیره قبلی: ۹۰۰؛ مطالبات لاوصول اثبات‌شده: ۱٬۲۰۰؛ مازاد قابل بررسی طبق بند ۲۳ ماده ۱۴۸: ۳۰۰.',
      'تسهیلات اشخاص مرتبط: ۸٬۰۰۰؛ بررسی شرایط اعتباری، نرخ، وثایق، مصوبات، تضاد منافع و جریان وجوه لازم است.',
      'مبنای قانونی: مواد ۱۰۵، ۱۴۷ و ۱۴۸ قانون مالیات‌های مستقیم؛ بند ۱۸ و بند ۲۳ ماده ۱۴۸.',
      'تذکر: این ارقام فرض آموزشی‌اند. شناسایی سود تسهیلات، وجه التزام، درآمد کارمزد و ذخایر باید با قرارداد، رویه حسابداری معتبر، ضوابط ناظر و مقررات مالیاتی لازم‌الاجرا در دوره رسیدگی تطبیق داده شود.',
      'نتیجه پرونده، محاسبه قطعی مالیات یا تأیید خودکار ذخایر بانکی نیست.',
    ].join('\\n');
    setState(() {
      bankAuditSolved = correct;
      bankAuditFeedback = correct
        ? 'رسیدگی درست انجام شد. درآمد، کارمزد، مطالبات، ذخیره و تسهیلات مرتبط را از هم تفکیک کردی. گزارش ذخیره شد.'
        : 'هنوز همه ابعاد پرونده درست تحلیل نشده‌اند؛ به‌ویژه ذخیره حسابداری را با هزینه قابل قبول مالیاتی یکسان نگیر.';
      if (correct) {
        lastAuditReport = report;
        _recordActiveCaseCompletion(report);
      }
    });
    if (correct) await _persistProgress();
  }

  Widget _bankAuditCasePanel() {
    const docs = [
      ('قراردادهای تسهیلات و برنامه اقساط', 'مانده اصل ۵۰٬۰۰۰؛ سود شناسایی‌شده ۵٬۰۰۰؛ وصول ۳٬۸۰۰؛ مانده ۱٬۲۰۰ میلیون ریال.'),
      ('گزارش مطالبات غیرجاری و امهال', 'طبقه‌بندی سررسیدگذشته، معوق و مشکوک‌الوصول؛ تاریخ سررسید، تمدید، امهال، وثایق و وصول بعدی.'),
      ('دفتر درآمد کارمزد و وجه التزام', 'کارمزد ۷۰۰؛ وجه التزام مطالبه‌شده ۳۰۰ و وصول‌شده ۱۰۰ میلیون ریال؛ قرارداد و مبنای مطالبه.'),
      ('محاسبات ذخیره و پرونده مطالبات لاوصول', 'ذخیره حسابداری ۱٬۵۰۰؛ مانده ذخیره قبلی ۹۰۰؛ مطالبات اثبات‌شده ۱٬۲۰۰ میلیون ریال.'),
      ('پرونده تسهیلات اشخاص مرتبط', 'مانده ۸٬۰۰۰ میلیون ریال؛ مصوبات، ذی‌نفع واحد، وثایق، نرخ، جریان وجوه و بازپرداخت.'),
      ('دفاتر، صورت‌های مالی و اظهارنامه', 'دفاتر کل و معین، گردش بانکی، هزینه سود پرداختی، صورت‌های مالی و اظهارنامه عملکرد.'),
    ];
    const incomeOptions = [
      'مانده تسهیلات ۵۰٬۰۰۰ میلیون ریال است. سود قراردادی شناسایی‌شده ۵٬۰۰۰، وصول‌شده ۳٬۸۰۰ و مانده ۱٬۲۰۰ میلیون ریال است. قرارداد، برنامه اقساط، وضعیت سررسید، امهال، وثایق، وصول بعدی و رویه شناسایی درآمد را بررسی کن؛ صرف عدم وصول، به‌تنهایی مجوز حذف خودکار درآمد یا اثبات وصول آن نیست. تفاوت سود تحقق‌یافته، سود معوق و سود مشکوک‌الوصول را با مستندات و ضوابط قابل اعمال دوره تطبیق بده.',
      'هر سود وصول‌نشده را بدون توجه به قرارداد و ضوابط حسابداری از درآمد حذف کن.',
      'کل مانده اصل تسهیلات را درآمد همان سال در نظر بگیر.',
    ];
    const feeOptions = [
      'درآمد کارمزدی ثبت‌شده ۷۰۰ میلیون ریال است. کارمزد افتتاح، تعهد، ضمانت‌نامه، خدمات پرداخت و سایر خدمات را بر اساس قرارداد، تعرفه و زمان ارائه خدمت تفکیک کن؛ کارمزد دریافت‌شده بابت خدمت آتی را بدون بررسی تعهدات و مبنای شناسایی، تماماً درآمد قطعی دوره فرض نکن. وجه التزام مطالبه‌شده ۳۰۰ و وصول‌شده ۱۰۰ میلیون ریال است؛ مانده ۲۰۰ را با قرارداد، تحقق شرط، محاسبه و قابلیت مطالبه مستند کن.',
      'تمام مبالغ کارمزد و وجه التزام بدون بررسی قرارداد و زمان ارائه خدمت، درآمد قطعی و وصول‌شده محسوب می‌شوند.',
      'وجه التزام و کارمزد در هیچ شرایطی درآمد بانک نیستند.',
    ];
    const reserveOptions = [
      'ذخیره حسابداری مطالبات مشکوک‌الوصول ۱٬۵۰۰ میلیون ریال است؛ مانده ذخیره قبلی ۹۰۰ و مطالبات غیرقابل وصول اثبات‌شده در دوره ۱٬۲۰۰ میلیون ریال است. صرف ثبت ذخیره حسابداری یا مدل زیان اعتباری مورد انتظار، به‌تنهایی پذیرش مالیاتی کل ۱٬۵۰۰ را ثابت نمی‌کند. بند ۲۳ ماده ۱۴۸ را با اثبات مطالبات لاوصول و مازاد بر مانده ذخیره تطبیق بده؛ در فرض ارقام پرونده، مازاد قابل بررسی ۳۰۰ میلیون ریال است، نه کل ذخیره ثبت‌شده. شرایط و مدارک هر مطالبه باید جداگانه احراز شود.',
      'کل ذخیره ۱٬۵۰۰ میلیون ریالی ثبت‌شده در دفاتر، بدون هیچ شرطی هزینه قابل قبول مالیاتی است.',
      'هیچ‌یک از مطالبات لاوصول حتی در صورت اثبات و مازاد بر ذخیره، قابل بررسی مالیاتی نیست.',
    ];
    const relatedOptions = [
      'تسهیلات اشخاص مرتبط ۸٬۰۰۰ میلیون ریال است. مالکیت، مدیریت مشترک، مصوبات اعتباری، وثایق، نرخ و شرایط تسهیلات، جریان وجوه و بازپرداخت را با تسهیلات مشتریان مستقل مقایسه کن. رابطه به‌تنهایی اثبات تخلف نیست؛ اما شرایط غیرمتعارف، تضاد منافع یا نبود مستندات می‌تواند ریسک رسیدگی باشد. تسهیلات اعطایی را با درآمد سود، مانده اصل و دریافت‌های بانکی خلط نکن.',
      'هر تسهیلات به شخص مرتبط، بدون بررسی اسناد و شرایط، معامله صوری و درآمد کتمان‌شده است.',
      'تسهیلات اشخاص مرتبط از دامنه رسیدگی مالیاتی خارج است.',
    ];
    const taxOptions = [
      'دفاتر کل و معین، گزارش سامانه تسهیلات، قراردادها، صورتحساب‌ها، گردش حساب، صورت‌های مالی و اظهارنامه عملکرد را تطبیق بده. هزینه سود و کارمزد پرداختی برای عملیات مؤسسه را با بند ۱۸ ماده ۱۴۸ و سایر هزینه‌ها را با شرایط مواد ۱۴۷ و ۱۴۸ بررسی کن. مطالبات لاوصول فقط در چارچوب بند ۲۳ ماده ۱۴۸ و با اثبات و مازاد بر مانده ذخیره بررسی می‌شود. درآمد مشمول مالیات شخص حقوقی پس از تعدیلات قانونی و با رعایت ماده ۱۰۵ تعیین می‌شود؛ هیچ ذخیره یا هزینه‌ای صرفاً به دلیل ثبت حسابداری خودکار پذیرفته نیست.',
      'تمام ذخایر و هزینه‌های ثبت‌شده بانک بدون بررسی اسناد و مقررات، قابل قبول مالیاتی هستند.',
      'درآمد مشمول مالیات بانک فقط از جمع مانده اصل تسهیلات به دست می‌آید.',
    ];
    return Card(
      key: const ValueKey('city-bank-audit-case-panel'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('رسیدگی مالیاتی بانک‌ها و مؤسسات اعتباری | پرونده ۱۴۰۵-۰۴۵',
            style: TextStyle(color: gold, fontWeight: FontWeight.w900, fontSize: 15)),
          const Text('سود تسهیلات، درآمد کارمزد، وجه التزام، ذخیره مطالبات و تسهیلات اشخاص مرتبط را تحلیل کن.',
            style: TextStyle(fontSize: 11, height: 1.8)),
          const Divider(),
          const Text('شش مدرک پرونده را بررسی کن', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          ...docs.asMap().entries.map((e) => CheckboxListTile(
            key: ValueKey('city-bank-audit-document-' + e.key.toString()),
            value: _isCaseDocumentReviewed(_reviewedBankAuditDocs, e.value.$1),
            onChanged: (v) => _setCaseDocumentReviewed(_reviewedBankAuditDocs, e.value.$1, v),
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(e.value.$1, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
            subtitle: Text(e.value.$2, style: const TextStyle(fontSize: 11, height: 1.5)),
          )),
          const Divider(),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-bank-income'), value: _restoredDecisionValue('city-bank-income', _bankIncome), isExpanded: true,
            decoration: const InputDecoration(labelText: '۱) سود تسهیلات و مطالبات معوق', border: OutlineInputBorder()),
            items: incomeOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 7, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _bankIncome = v); _saveDecisionAnswer('city-bank-income', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-bank-fees'), value: _restoredDecisionValue('city-bank-fees', _bankFees), isExpanded: true,
            decoration: const InputDecoration(labelText: '۲) درآمد کارمزد و وجه التزام', border: OutlineInputBorder()),
            items: feeOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 7, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _bankFees = v); _saveDecisionAnswer('city-bank-fees', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-bank-reserve'), value: _restoredDecisionValue('city-bank-reserve', _bankReserve), isExpanded: true,
            decoration: const InputDecoration(labelText: '۳) ذخیره مطالبات مشکوک‌الوصول', border: OutlineInputBorder()),
            items: reserveOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 7, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _bankReserve = v); _saveDecisionAnswer('city-bank-reserve', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-bank-related'), value: _restoredDecisionValue('city-bank-related', _bankRelated), isExpanded: true,
            decoration: const InputDecoration(labelText: '۴) تسهیلات اشخاص مرتبط', border: OutlineInputBorder()),
            items: relatedOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 7, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _bankRelated = v); _saveDecisionAnswer('city-bank-related', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-bank-tax'), value: _restoredDecisionValue('city-bank-tax', _bankTax), isExpanded: true,
            decoration: const InputDecoration(labelText: '۵) تطبیق دفاتر و تعیین درآمد مشمول مالیات', border: OutlineInputBorder()),
            items: taxOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 7, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _bankTax = v); _saveDecisionAnswer('city-bank-tax', v); },
            ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const ValueKey('city-check-bank-audit-case'),
            onPressed: _checkBankAuditCase,
            icon: const Icon(Icons.account_balance_rounded),
            label: const Text('تحلیل پرونده بانکی و تنظیم گزارش رسیدگی')),
          if (bankAuditFeedback != null) ...[
            const SizedBox(height: 8),
            Text(bankAuditFeedback!, style: const TextStyle(height: 1.8, fontWeight: FontWeight.w700)),
          ],
          if (bankAuditSolved)
            const Text('گزارش آموزشی در بخش آخرین گزارش ذخیره شد.',
              style: TextStyle(color: gold, fontSize: 11)),
          TextButton(
            onPressed: () => setState(() => bankAuditCaseOpen = false),
            child: const Text('بازگشت به اداره'),
          ),
        ]),
      ),
    );
  }

  void _openLeasingAuditCase() {
    _markCaseStarted('city-open-leasing-audit-case');
    setState(() {
      leasingAuditCaseOpen = true; leasingAuditSolved = false;
      bankAuditCaseOpen = false; bankAuditSolved = false;
      insuranceAuditCaseOpen = false; insuranceAuditSolved = false;
      contractorProgressAuditOpen = false; knowledgeBasedAuditCaseOpen = false;
      manufacturingAuditCaseOpen = false; importAuditCaseOpen = false;
      governmentContractCaseOpen = false; shellCompanyCaseOpen = false;
      vatChainCaseOpen = false; rentalTaxCaseOpen = false;
      contractorTaxCaseOpen = false; payrollAuditCaseOpen = false;
      vatAuditCaseOpen = false; invoiceNetworkCaseOpen = false;
      lossCompanyCaseOpen = false; relatedPartyCaseOpen = false;
      taxCrimeCaseOpen = false; exceptionalReviewOpen = false;
      councilReviewOpen = false; taxBoardCaseOpen = false;
      objectionCaseOpen = false; documentAuditOpen = false;
      complexAuditCaseOpen = false; forensicAuditCaseOpen = false;
      taxAdjustmentCaseOpen = false; practicalCaseOpen = false;
      auditWorksheetOpen = false; auditWorkflowOpen = false; caseOpen = false;
      _reviewedLeasingDocs.clear();
      _leasingPrincipal = null; _leasingInterest = null; _leasingSettlement = null;
      _leasingAsset = null; _leasingVat = null; leasingAuditFeedback = null;
      feedback = null;
    });
  }

  Future<void> _checkLeasingAuditCase() async {
    const principal = 'مانده اصل قراردادهای اجاره ۲۴٬۰۰۰ میلیون ریال است. قرارداد، بهای نقدی دارایی، مبلغ تأمین مالی، پیش‌پرداخت، جدول اقساط و دریافت‌های بانکی را تطبیق بده. بازپرداخت اصل را از درآمد سود و کارمزد جدا کن؛ کل قسط وصولی را بدون تفکیک، درآمد شرکت تلقی نکن.';
    const interest = 'درآمد سود و اجاره‌بهای تأمین مالی شناسایی‌شده ۳٬۶۰۰ و وصول‌شده ۳٬۱۰۰ میلیون ریال است. نرخ مؤثر، سررسید، دوره قرارداد، جدول اقساط، کارمزدهای مستقل و تعدیلات را بررسی کن. مانده وصول‌نشده را با وضعیت مطالبات، امهال و مبنای شناسایی درآمد تطبیق بده؛ عدم وصول به‌تنهایی حذف خودکار درآمد یا اثبات وصول نیست.';
    const settlement = 'در تسویه زودهنگام، مانده اصل ۸٬۰۰۰، سود تحقق‌یافته تا تاریخ تسویه ۴۵۰ و تخفیف/وجه تسویه ۱۵۰ میلیون ریال است. تاریخ درخواست و پرداخت، فرمول قرارداد، مانده اصل، سود تا روز تسویه، تخفیف و اصلاح/ابطال صورتحساب را بررسی کن؛ سود آتی تحقق‌نیافته را بدون مبنای قراردادی و حسابداری درآمد قطعی دوره ندان.';
    const asset = 'دارایی تملک‌شده بابت عدم ایفای تعهد به ارزش دفتری ۲٬۰۰۰ و فروش بعدی ۲٬۳۵۰ میلیون ریال است. اسناد انتقال مالکیت، ارزیابی، هزینه‌های تملک، استهلاک، قیمت فروش، صورتحساب و وصول وجه را بررسی کن. عایدی فروش را از تسویه اصل بدهی و درآمد اجاره تفکیک کن.';
    const vat = 'نوع قرارداد و مجوز شرکت را احراز کن. طبق جزء ۱۲ بند «ب» ماده ۹ قانون مالیات بر ارزش افزوده، صرفاً سود تسهیلات اعطایی شرکت واسپاری (لیزینگ) دارای مجوز فعالیت از بانک مرکزی به مشتریان (مصرف‌کنندگان) معاف است؛ تبصره همان جزء نیز مقرر می‌کند دارایی‌ها و اموال مورد واگذاری موضوع قرارداد لیزینگ با مشتریان، مشمول این فعالیت نیستند. بنابراین سود تسهیلات، اصل دارایی، کارمزد مستقل، خدمات جانبی و فروش دارایی تملک‌شده را با ماهیت واقعی قرارداد تفکیک کن و معافیت را به شرکت فاقد مجوز یا هر خدمت جانبی تعمیم نده. صورتحساب‌های الکترونیکی، شناسه قرارداد، اقساط و اصلاحیه/ابطال را نیز کنترل کن.';
    final correct = _reviewedLeasingDocs.length == 6 && _leasingPrincipal == principal &&
      _leasingInterest == interest && _leasingSettlement == settlement &&
      _leasingAsset == asset && _leasingVat == vat;
    final report = [
      'گزارش آموزشی رسیدگی مالیاتی شرکت لیزینگ | پرونده ۱۴۰۵-۰۶۰',
      'مؤدی: شرکت تأمین مالی و لیزینگ آتیه؛ دوره فرضی ۱۴۰۵؛ مبالغ میلیون ریال.',
      'مانده اصل قراردادهای اجاره ۲۴٬۰۰۰؛ سود/اجاره‌بهای تأمین مالی شناسایی‌شده ۳٬۶۰۰؛ وصولی ۳٬۱۰۰.',
      'تسویه زودهنگام: مانده اصل ۸٬۰۰۰؛ سود تا تاریخ تسویه ۴۵۰؛ تخفیف/وجه تسویه ۱۵۰.',
      'دارایی تملک‌شده: ارزش دفتری ۲٬۰۰۰؛ فروش بعدی ۲٬۳۵۰؛ تفاوت اولیه ۳۵۰ پیش از تعدیلات.',
      'مبنای رسیدگی: مواد ۱۰۵، ۱۴۷ و ۱۴۸ قانون مالیات‌های مستقیم؛ ماده ۹ قانون مالیات بر ارزش افزوده؛ قانون پایانه‌های فروشگاهی و سامانه مؤدیان.',
      'اصل اقساط، سود و کارمزد، تسویه زودهنگام و فروش دارایی تملک‌شده جداگانه تحلیل شوند. معافیت ارزش افزوده فقط با انطباق دقیق خدمت و حکم قانونی قابل اعمال است.',
      'ارقام فرضی‌اند؛ ماهیت قرارداد، استاندارد حسابداری، تاریخ معامله و مقررات معتبر دوره برای نتیجه نهایی ضروری است.',
    ].join('\\n');
    setState(() {
      leasingAuditSolved = correct;
      leasingAuditFeedback = correct
        ? 'رسیدگی درست انجام شد؛ اصل، سود، تسویه زودهنگام و فروش دارایی را تفکیک کردی. گزارش ذخیره شد.'
        : 'شش مدرک و پنج محور تصمیم‌گیری را کامل کن؛ اصل قسط را با سود و کارمزد یکی نگیر.';
      if (correct) {
        lastAuditReport = report;
        _recordActiveCaseCompletion(report);
      }
    });
    if (correct) await _persistProgress();
  }

  Widget _leasingAuditCasePanel() {
    const docs = [
      ('قراردادهای لیزینگ و پیوست‌ها', 'نوع قرارداد، بهای نقدی دارایی، نرخ، مدت، پیش‌پرداخت و شروط فسخ.'),
      ('جدول اقساط و دفتر تفصیلی', 'مانده اصل ۲۴٬۰۰۰؛ سود شناسایی‌شده ۳٬۶۰۰؛ وصولی ۳٬۱۰۰ میلیون ریال.'),
      ('گردش بانکی و وصول اقساط', 'تفکیک اصل، سود، کارمزد، جرایم، برگشت و تاریخ واقعی وصول.'),
      ('پرونده تسویه زودهنگام', 'مانده اصل ۸٬۰۰۰؛ سود تا تسویه ۴۵۰؛ تخفیف/وجه تسویه ۱۵۰ میلیون ریال.'),
      ('اسناد تملک و فروش دارایی', 'ارزش دفتری ۲٬۰۰۰ و فروش بعدی ۲٬۳۵۰ میلیون ریال؛ انتقال مالکیت و هزینه‌ها.'),
      ('صورتحساب‌ها، اظهارنامه و دفاتر', 'شناسه قرارداد، صورتحساب اقساط، اصلاحیه/ابطال، مالیات ارزش افزوده و هزینه تأمین مالی.'),
    ];
    const principalOptions = [
      'مانده اصل قراردادهای اجاره ۲۴٬۰۰۰ میلیون ریال است. قرارداد، بهای نقدی دارایی، مبلغ تأمین مالی، پیش‌پرداخت، جدول اقساط و دریافت‌های بانکی را تطبیق بده. بازپرداخت اصل را از درآمد سود و کارمزد جدا کن؛ کل قسط وصولی را بدون تفکیک، درآمد شرکت تلقی نکن.',
      'تمام اقساط وصولی، بدون تفکیک اصل و سود، درآمد شرکت لیزینگ است.',
      'اصل قراردادها هیچ‌گاه در دفاتر یا رسیدگی مالیاتی بررسی نمی‌شوند.',
    ];
    const interestOptions = [
      'درآمد سود و اجاره‌بهای تأمین مالی شناسایی‌شده ۳٬۶۰۰ و وصول‌شده ۳٬۱۰۰ میلیون ریال است. نرخ مؤثر، سررسید، دوره قرارداد، جدول اقساط، کارمزدهای مستقل و تعدیلات را بررسی کن. مانده وصول‌نشده را با وضعیت مطالبات، امهال و مبنای شناسایی درآمد تطبیق بده؛ عدم وصول به‌تنهایی حذف خودکار درآمد یا اثبات وصول نیست.',
      'هر سود وصول‌نشده‌ای بدون توجه به قرارداد و مبنای شناسایی باید از درآمد حذف شود.',
      'تمام مانده اصل قرارداد، درآمد سود همان سال محسوب می‌شود.',
    ];
    const settlementOptions = [
      'در تسویه زودهنگام، مانده اصل ۸٬۰۰۰، سود تحقق‌یافته تا تاریخ تسویه ۴۵۰ و تخفیف/وجه تسویه ۱۵۰ میلیون ریال است. تاریخ درخواست و پرداخت، فرمول قرارداد، مانده اصل، سود تا روز تسویه، تخفیف و اصلاح/ابطال صورتحساب را بررسی کن؛ سود آتی تحقق‌نیافته را بدون مبنای قراردادی و حسابداری درآمد قطعی دوره ندان.',
      'تمام سود آتی قرارداد حتی پس از تسویه زودهنگام، بدون تعدیل درآمد قطعی دوره است.',
      'در تسویه زودهنگام، اصل بدهی و سود تحقق‌یافته قابل تفکیک نیستند.',
    ];
    const assetOptions = [
      'دارایی تملک‌شده بابت عدم ایفای تعهد به ارزش دفتری ۲٬۰۰۰ و فروش بعدی ۲٬۳۵۰ میلیون ریال است. اسناد انتقال مالکیت، ارزیابی، هزینه‌های تملک، استهلاک، قیمت فروش، صورتحساب و وصول وجه را بررسی کن. عایدی فروش را از تسویه اصل بدهی و درآمد اجاره تفکیک کن.',
      'ارزش فروش دارایی تملک‌شده همیشه معادل اصل بدهی تسویه‌شده است و درآمد جداگانه‌ای ایجاد نمی‌کند.',
      'تملک وثیقه بدون بررسی اسناد، درآمد اجاره همان دوره محسوب می‌شود.',
    ];
    const vatOptions = [
      'نوع قرارداد و مجوز شرکت را احراز کن. طبق جزء ۱۲ بند «ب» ماده ۹ قانون مالیات بر ارزش افزوده، صرفاً سود تسهیلات اعطایی شرکت واسپاری (لیزینگ) دارای مجوز فعالیت از بانک مرکزی به مشتریان (مصرف‌کنندگان) معاف است؛ تبصره همان جزء نیز مقرر می‌کند دارایی‌ها و اموال مورد واگذاری موضوع قرارداد لیزینگ با مشتریان، مشمول این فعالیت نیستند. بنابراین سود تسهیلات، اصل دارایی، کارمزد مستقل، خدمات جانبی و فروش دارایی تملک‌شده را با ماهیت واقعی قرارداد تفکیک کن و معافیت را به شرکت فاقد مجوز یا هر خدمت جانبی تعمیم نده. صورتحساب‌های الکترونیکی، شناسه قرارداد، اقساط و اصلاحیه/ابطال را نیز کنترل کن.',
      'تمام خدمات شرکت‌های لیزینگ صرفاً به دلیل عنوان تأمین مالی، در همه شرایط معاف از ارزش افزوده هستند.',
      'اصل دارایی، سود، کارمزد و فروش وثیقه در هر نوع قرارداد یک حکم ارزش افزوده یکسان دارند.',
    ];
    return Card(
      key: const ValueKey('city-leasing-audit-case-panel'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('رسیدگی مالیاتی شرکت‌های لیزینگ و تأمین مالی | پرونده ۱۴۰۵-۰۶۰',
            style: TextStyle(color: gold, fontWeight: FontWeight.w900, fontSize: 15)),
          const Text('شرکت تأمین مالی و لیزینگ آتیه؛ اصل اقساط، سود، تسویه زودهنگام و دارایی‌های تملک‌شده را تفکیک کن.',
            style: TextStyle(fontSize: 11, height: 1.8)),
          const Divider(),
          const Text('شش مدرک پرونده را بررسی کن', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          ...docs.asMap().entries.map((e) => CheckboxListTile(
            key: ValueKey('city-leasing-document-' + e.key.toString()),
            value: _isCaseDocumentReviewed(_reviewedLeasingDocs, e.value.$1),
            onChanged: (v) => _setCaseDocumentReviewed(_reviewedLeasingDocs, e.value.$1, v),
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(e.value.$1, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
            subtitle: Text(e.value.$2, style: const TextStyle(fontSize: 11, height: 1.5)),
          )),
          const Divider(),
          const Text('پنج تصمیم تخصصی ممیز', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-leasing-principal'), value: _restoredDecisionValue('city-leasing-principal', _leasingPrincipal), isExpanded: true,
            decoration: const InputDecoration(labelText: '۱. تفکیک اصل اقساط از درآمد'),
            items: principalOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 6, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _leasingPrincipal = v); _saveDecisionAnswer('city-leasing-principal', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-leasing-interest'), value: _restoredDecisionValue('city-leasing-interest', _leasingInterest), isExpanded: true,
            decoration: const InputDecoration(labelText: '۲. سود، کارمزد و مطالبات معوق'),
            items: interestOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 6, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _leasingInterest = v); _saveDecisionAnswer('city-leasing-interest', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-leasing-settlement'), value: _restoredDecisionValue('city-leasing-settlement', _leasingSettlement), isExpanded: true,
            decoration: const InputDecoration(labelText: '۳. تسویه زودهنگام'),
            items: settlementOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 6, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _leasingSettlement = v); _saveDecisionAnswer('city-leasing-settlement', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-leasing-asset'), value: _restoredDecisionValue('city-leasing-asset', _leasingAsset), isExpanded: true,
            decoration: const InputDecoration(labelText: '۴. تملک و فروش دارایی'),
            items: assetOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 6, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _leasingAsset = v); _saveDecisionAnswer('city-leasing-asset', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-leasing-vat'), value: _restoredDecisionValue('city-leasing-vat', _leasingVat), isExpanded: true,
            decoration: const InputDecoration(labelText: '۵. ارزش افزوده و صورتحساب'),
            items: vatOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 6, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _leasingVat = v); _saveDecisionAnswer('city-leasing-vat', v); },
            ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const ValueKey('city-check-leasing-audit-case'),
            onPressed: _checkLeasingAuditCase,
            icon: const Icon(Icons.fact_check_rounded),
            label: const Text('ارزیابی رسیدگی و ذخیره گزارش')),
          if (leasingAuditFeedback != null)
            Padding(padding: const EdgeInsets.only(top: 8),
              child: Text(leasingAuditFeedback!, key: const ValueKey('city-leasing-feedback'),
                style: const TextStyle(color: gold, fontWeight: FontWeight.w800))),
          if (leasingAuditSolved)
            const Text('گزارش آموزشی در بخش آخرین گزارش ذخیره شد.',
              style: TextStyle(color: gold, fontSize: 11)),
          TextButton(
            onPressed: () => setState(() => leasingAuditCaseOpen = false),
            child: const Text('بازگشت به اداره'),
          ),
        ]),
      ),
    );
  }


  void _openPetrochemicalAuditCase() {
    _markCaseStarted('city-open-petrochemical-audit-case');
    setState(() {
      petrochemicalAuditOpen = true; petrochemicalAuditSolved = false;
      longTermContractAuditOpen = false; internationalAuditOpen = false;
      holdingAuditOpen = false; healthcareAuditOpen = false;
      telecomAuditOpen = false; digitalAuditOpen = false;
      exportAuditOpen = false; constructionAuditOpen = false;
      pharmaAuditOpen = false; logisticsAuditOpen = false;
      listedCompanyAuditOpen = false;
      leasingAuditCaseOpen = false; bankAuditCaseOpen = false;
      insuranceAuditCaseOpen = false; contractorProgressAuditOpen = false;
      knowledgeBasedAuditCaseOpen = false; manufacturingAuditCaseOpen = false;
      importAuditCaseOpen = false; governmentContractCaseOpen = false;
      shellCompanyCaseOpen = false; vatChainCaseOpen = false;
      rentalTaxCaseOpen = false; contractorTaxCaseOpen = false;
      payrollAuditCaseOpen = false; vatAuditCaseOpen = false;
      invoiceNetworkCaseOpen = false; lossCompanyCaseOpen = false;
      relatedPartyCaseOpen = false; taxCrimeCaseOpen = false;
      exceptionalReviewOpen = false; councilReviewOpen = false;
      taxBoardCaseOpen = false; objectionCaseOpen = false;
      documentAuditOpen = false; complexAuditCaseOpen = false;
      forensicAuditCaseOpen = false; taxAdjustmentCaseOpen = false;
      practicalCaseOpen = false; auditWorksheetOpen = false;
      auditWorkflowOpen = false; caseOpen = false;
      _reviewedPetrochemicalDocs.clear();
      _petroFeedstock = null; _petroYield = null; _petroExport = null;
      _petroFx = null; _petroRepairs = null; petrochemicalAuditFeedback = null;
      feedback = null;
    });
  }

  Future<void> _checkPetrochemicalAuditCase() async {
    const feedstock = 'خوراک دریافتی، بهای خرید، موجودی اول و پایان دوره، حواله‌های مصرف و برگشت خوراک را با اسناد تحویل و تراز مقداری تطبیق بده. خرید خوراک را با مصرف واقعی و موجودی پایان دوره یکی نگیر؛ کسری یا اختلاف باید مستند و از ضایعات عادی، افت فرایندی و مغایرت توضیح‌نداده تفکیک شود.';
    const yieldValue = 'نسبت تولید محصول اصلی، محصولات جانبی، گازهای همراه، ضایعات و فلرینگ را با ظرفیت، گزارش تولید، آزمایشگاه، باسکول و فروش تطبیق بده. تمام اختلاف بازده را خودکار فروش کتمان‌شده یا ضایعات قابل قبول تلقی نکن؛ علت فنی، استاندارد فرایند، مقدار قابل بازیافت و اسناد امحا/فروش را بررسی کن.';
    const exportValue = 'برای هر محصول صادراتی، ماهیت دقیق کالا و کد/شرح آن را با فهرست مصوب مواد خام و کالاهای واسطه‌ای نیمه‌خام موضوع ماده ۱۴۱ و مقررات همان دوره تطبیق بده. طبق متن ماده ۱۴۱، ۱۰۰٪ درآمد صادرات خدمات و کالاهای غیرنفتی و ۲۰٪ درآمد صادرات مواد خام و کالاهای واسطه‌ای نیمه‌خام مشمول نرخ صفر است؛ این حکم را به کل صادرات پتروشیمی تعمیم نده. اسناد گمرکی، بازگشت ارز و شروط قانونی را احراز کن. همچنین طبق تبصره ۲ ماده ۱۰ قانون ارزش افزوده، استرداد مالیات و عوارض خرید برای صادرات مواد خام و مواد اولیه تولید مندرج در فهرست ماده ۱۴۱ ممنوع است.';
    const fx = 'فروش ارزی، تاریخ شناسایی درآمد، نرخ تسعیر، دریافت‌های بانکی، مانده مطالبات ارزی و سود یا زیان تسعیر را به تفکیک هر معامله تطبیق بده. درآمد صادراتی و سود تسعیر را در دفاتر و سامانه مؤدیان طبق تکلیف قابل اعمال ثبت کن؛ هزینه زیان تسعیر و درآمد ارزی را صرفاً به دلیل نبود صورتحساب الکترونیکی نادیده نگیر و مدارک و مسیر اعلام قانونی را بررسی کن.';
    const repairs = 'هزینه تعمیرات اساسی، تعویض قطعات عمده و توقف تولید را از مخارج ایجاد یا افزایش ظرفیت و منافع آتی دارایی تفکیک کن. قرارداد، صورت‌وضعیت، گزارش فنی، عمر مفید، بهره‌برداری و سیاست حسابداری را بررسی کن؛ عنوان تعمیرات یا ثبت حسابداری به‌تنهایی تعیین‌کننده پذیرش هزینه نیست و مواد ۱۴۷، ۱۴۸ و ۱۴۹ باید با ماهیت مخارج تطبیق داده شوند.';
    final correct = _reviewedPetrochemicalDocs.length == 6 &&
      _petroFeedstock == feedstock && _petroYield == yieldValue &&
      _petroExport == exportValue && _petroFx == fx && _petroRepairs == repairs;
    final report = [
      'گزارش آموزشی رسیدگی مالیاتی شرکت پتروشیمی و پالایشگاهی | پرونده ۱۴۰۵-۰۶۱',
      'مؤدی: شرکت پتروشیمی پارس‌آور؛ دوره فرضی ۱۴۰۵؛ ارقام پرونده فرضی‌اند.',
      'محورها: تراز خوراک و موجودی، بازده تولید و محصولات جانبی، طبقه‌بندی صادرات طبق ماده ۱۴۱، درآمد و تسعیر ارز، تعمیرات اساسی و مخارج سرمایه‌ای.',
      'مبنای آموزشی: مواد ۱۰۵، ۱۴۱، ۱۴۷، ۱۴۸ و ۱۴۹ قانون مالیات‌های مستقیم؛ ماده ۹ قانون مالیات بر ارزش افزوده؛ قانون پایانه‌های فروشگاهی و سامانه مؤدیان.',
      'طبق ماده ۱۴۱، ۱۰۰٪ درآمد صادرات خدمات و کالاهای غیرنفتی و ۲۰٪ درآمد صادرات مواد خام و کالاهای واسطه‌ای نیمه‌خام مشمول نرخ صفر است؛ فهرست مصوب و وضعیت محصول در دوره مربوط باید احراز شود.',
      'طبق تبصره ۲ ماده ۱۰ قانون مالیات بر ارزش افزوده، استرداد مالیات و عوارض خرید برای صادرات مواد خام و مواد اولیه تولید مندرج در فهرست ماده ۱۴۱ ممنوع است.',
      'معافیت ارزش افزوده یا نرخ هر محصول و خدمت باید بر اساس ماهیت دقیق عرضه و حکم معتبر همان دوره بررسی شود؛ عنوان پتروشیمی به‌تنهایی معافیت ایجاد نمی‌کند.',
      'گزارش نهایی باید مغایرت‌های مقداری و ریالی را با اسناد فنی، گمرکی، بانکی، حسابداری و صورتحساب الکترونیکی مستند کند.',
    ].join('\\n');
    setState(() {
      petrochemicalAuditSolved = correct;
      petrochemicalAuditFeedback = correct
        ? 'رسیدگی درست انجام شد؛ تراز خوراک، بازده تولید، صادرات، ارز و تعمیرات را تفکیک کردی. گزارش ذخیره شد.'
        : 'شش مدرک و پنج محور تصمیم‌گیری را کامل کن؛ صادرات پتروشیمی را یکپارچه مشمول نرخ صفر فرض نکن.';
      if (correct) {
        lastAuditReport = report;
        _recordActiveCaseCompletion(report);
      }
    });
    if (correct) await _persistProgress();
  }

  Widget _petrochemicalAuditCasePanel() {
    const docs = [
      ('قرارداد خوراک و اسناد تحویل', 'قرارداد خرید خوراک، صورتحساب، حواله تحویل، باسکول، کیفیت و برگشت خوراک.'),
      ('تراز موجودی و مصرف مواد', 'موجودی اول و پایان دوره، مصرف واقعی، انتقال بین واحدها و مغایرت مقداری.'),
      ('گزارش تولید و محصولات جانبی', 'ظرفیت، گزارش تولید، بازده، آزمایشگاه، ضایعات، فلرینگ و فروش محصولات فرعی.'),
      ('پرونده صادرات و گمرک', 'شرح و کد محصول، اظهارنامه، پروانه صادراتی، فهرست ماده ۱۴۱ و اسناد بازگشت ارز.'),
      ('دفاتر ارزی و گردش بانکی', 'قرارداد ارزی، تاریخ شناسایی، نرخ تسعیر، وصول ارز، مطالبات و سود/زیان تسعیر.'),
      ('اسناد تعمیرات و سرمایه‌ای', 'گزارش فنی، توقف تولید، قطعات، صورت‌وضعیت پیمانکار، افزایش ظرفیت و دارایی ثابت.'),
    ];
    const options = [
      ['خوراک دریافتی، بهای خرید، موجودی اول و پایان دوره، حواله‌های مصرف و برگشت خوراک را با اسناد تحویل و تراز مقداری تطبیق بده. خرید خوراک را با مصرف واقعی و موجودی پایان دوره یکی نگیر؛ کسری یا اختلاف باید مستند و از ضایعات عادی، افت فرایندی و مغایرت توضیح‌نداده تفکیک شود.','کل خوراک خریداری‌شده بدون توجه به موجودی پایان دوره، هزینه قطعی همان سال است.','هر اختلاف مقداری خوراک را بدون بررسی فنی، فروش کتمان‌شده قطعی تلقی کن.'],
      ['نسبت تولید محصول اصلی، محصولات جانبی، گازهای همراه، ضایعات و فلرینگ را با ظرفیت، گزارش تولید، آزمایشگاه، باسکول و فروش تطبیق بده. تمام اختلاف بازده را خودکار فروش کتمان‌شده یا ضایعات قابل قبول تلقی نکن؛ علت فنی، استاندارد فرایند، مقدار قابل بازیافت و اسناد امحا/فروش را بررسی کن.','تمام اختلاف بازده تولید، بدون بررسی فنی، ضایعات قابل قبول است.','فقط محصول اصلی بررسی شود و محصولات جانبی و فلرینگ از رسیدگی خارج باشند.'],
      ['برای هر محصول صادراتی، ماهیت دقیق کالا و کد/شرح آن را با فهرست مصوب مواد خام و کالاهای واسطه‌ای نیمه‌خام موضوع ماده ۱۴۱ و مقررات همان دوره تطبیق بده. طبق متن ماده ۱۴۱، ۱۰۰٪ درآمد صادرات خدمات و کالاهای غیرنفتی و ۲۰٪ درآمد صادرات مواد خام و کالاهای واسطه‌ای نیمه‌خام مشمول نرخ صفر است؛ این حکم را به کل صادرات پتروشیمی تعمیم نده. اسناد گمرکی، بازگشت ارز و شروط قانونی را احراز کن. همچنین طبق تبصره ۲ ماده ۱۰ قانون ارزش افزوده، استرداد مالیات و عوارض خرید برای صادرات مواد خام و مواد اولیه تولید مندرج در فهرست ماده ۱۴۱ ممنوع است.','تمام صادرات شرکت پتروشیمی بدون توجه به نوع محصول، مشمول نرخ صفر ماده ۱۴۱ است.','تمام صادرات مواد خام و نیمه‌خام از هر نوع، صددرصد مشمول نرخ صفر است.'],
      ['فروش ارزی، تاریخ شناسایی درآمد، نرخ تسعیر، دریافت‌های بانکی، مانده مطالبات ارزی و سود یا زیان تسعیر را به تفکیک هر معامله تطبیق بده. درآمد صادراتی و سود تسعیر را در دفاتر و سامانه مؤدیان طبق تکلیف قابل اعمال ثبت کن؛ هزینه زیان تسعیر و درآمد ارزی را صرفاً به دلیل نبود صورتحساب الکترونیکی نادیده نگیر و مدارک و مسیر اعلام قانونی را بررسی کن.','درآمد ارزی فقط هنگام ورود وجه به بانک شناسایی می‌شود و مانده مطالبات اهمیتی ندارد.','سود و زیان تسعیر ارز در هر شرایطی از رسیدگی مالیاتی خارج است.'],
      ['هزینه تعمیرات اساسی، تعویض قطعات عمده و توقف تولید را از مخارج ایجاد یا افزایش ظرفیت و منافع آتی دارایی تفکیک کن. قرارداد، صورت‌وضعیت، گزارش فنی، عمر مفید، بهره‌برداری و سیاست حسابداری را بررسی کن؛ عنوان تعمیرات یا ثبت حسابداری به‌تنهایی تعیین‌کننده پذیرش هزینه نیست و مواد ۱۴۷، ۱۴۸ و ۱۴۹ باید با ماهیت مخارج تطبیق داده شوند.','تمام مخارج تعمیرات اساسی صرفاً به دلیل ثبت در حساب هزینه، قابل قبول مالیاتی است.','تمام تعمیرات و نگهداری بدون توجه به ماهیت، باید به بهای تمام‌شده دارایی اضافه شود.'],
    ];
    final selected = [_petroFeedstock, _petroYield, _petroExport, _petroFx, _petroRepairs];
    final setters = [
      (String? v) => setState(() => _petroFeedstock = v),
      (String? v) => setState(() => _petroYield = v),
      (String? v) => setState(() => _petroExport = v),
      (String? v) => setState(() => _petroFx = v),
      (String? v) => setState(() => _petroRepairs = v),
    ];
    const labels = ['۱. تراز خوراک و موجودی مواد','۲. بازده تولید و محصولات جانبی','۳. طبقه‌بندی صادرات طبق ماده ۱۴۱','۴. درآمد ارزی و تسعیر ارز','۵. تعمیرات اساسی یا مخارج سرمایه‌ای'];
    return Card(
      key: const ValueKey('city-petrochemical-audit-case-panel'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('رسیدگی مالیاتی شرکت‌های پتروشیمی و پالایشگاهی | پرونده ۱۴۰۵-۰۶۱',style: TextStyle(color: gold,fontWeight: FontWeight.w900,fontSize: 15)),
          const Text('شرکت پتروشیمی پارس‌آور؛ تراز خوراک، بازده تولید، محصولات جانبی، صادرات، ارز و تعمیرات اساسی را بررسی کن.',style: TextStyle(fontSize: 11,height: 1.8)),
          const Divider(),
          const Text('شش مدرک پرونده را بررسی کن',style: TextStyle(color: gold,fontWeight: FontWeight.w900)),
          ...docs.asMap().entries.map((e) => CheckboxListTile(
            key: ValueKey('city-petrochemical-document-' + e.key.toString()),
            value: _isCaseDocumentReviewed(_reviewedPetrochemicalDocs, e.value.$1),
            onChanged: (v) => _setCaseDocumentReviewed(_reviewedPetrochemicalDocs, e.value.$1, v),
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(e.value.$1,style: const TextStyle(fontSize: 12,fontWeight: FontWeight.w800)),
            subtitle: Text(e.value.$2,style: const TextStyle(fontSize: 11,height: 1.5)),
          )),
          const Divider(),
          const Text('پنج تصمیم تخصصی ممیز',style: TextStyle(color: gold,fontWeight: FontWeight.w900)),
          ...List.generate(5,(i) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: DropdownButtonFormField<String>(
              key: ValueKey('city-petrochemical-decision-$i'),value: _restoredDecisionValue('city-petrochemical-decision-$i', selected[i]),isExpanded: true,
              decoration: InputDecoration(labelText: labels[i]),
              items: options[i].map((v) => DropdownMenuItem(value: v,child: Text(v,maxLines: 6,overflow: TextOverflow.ellipsis))).toList(),
              onChanged: (v) { _saveDecisionAnswer('city-petrochemical-decision-$i', v); setters[i](v); },
            ),
          )),
          FilledButton.icon(key: const ValueKey('city-check-petrochemical-audit-case'),onPressed: _checkPetrochemicalAuditCase,icon: const Icon(Icons.fact_check_rounded),label: const Text('ارزیابی رسیدگی و ذخیره گزارش')),
          if (petrochemicalAuditFeedback != null) Padding(padding: const EdgeInsets.only(top: 8),child: Text(petrochemicalAuditFeedback!,key: const ValueKey('city-petrochemical-feedback'),style: const TextStyle(color: gold,fontWeight: FontWeight.w800))),
          if (petrochemicalAuditSolved) const Text('گزارش آموزشی در بخش آخرین گزارش ذخیره شد.',style: TextStyle(color: gold,fontSize: 11)),
          TextButton(onPressed: () => setState(() => petrochemicalAuditOpen = false),child: const Text('بازگشت به اداره')),
        ]),
      ),
    );
  }

  void _openContractorProgressAudit() {
    _markCaseStarted('city-open-contractor-progress-audit-case');
    setState(() {
      contractorProgressAuditOpen = true; contractorProgressAuditSolved = false;
      knowledgeBasedAuditCaseOpen = false; manufacturingAuditCaseOpen = false;
      importAuditCaseOpen = false; governmentContractCaseOpen = false;
      shellCompanyCaseOpen = false; vatChainCaseOpen = false;
      rentalTaxCaseOpen = false; contractorTaxCaseOpen = false;
      payrollAuditCaseOpen = false; vatAuditCaseOpen = false;
      invoiceNetworkCaseOpen = false; lossCompanyCaseOpen = false;
      relatedPartyCaseOpen = false; taxCrimeCaseOpen = false;
      exceptionalReviewOpen = false; councilReviewOpen = false;
      taxBoardCaseOpen = false; objectionCaseOpen = false;
      documentAuditOpen = false; complexAuditCaseOpen = false;
      forensicAuditCaseOpen = false; taxAdjustmentCaseOpen = false;
      practicalCaseOpen = false; auditWorksheetOpen = false;
      auditWorkflowOpen = false; caseOpen = false;
      _reviewedContractorProgressDocs.clear();
      _cpContract = null; _cpProgress = null; _cpVat = null;
      _cpAdvance = null; _cpIncome = null;
      contractorProgressFeedback = null; feedback = null;
    });
  }

  Future<void> _checkContractorProgressAudit() async {
    const contract = 'قرارداد ۳۰٬۰۰۰ میلیون ریالی و الحاقیه‌ها را با موضوع، مبلغ، مدت، تعدیل، دامنه کار و کارفرما تطبیق بده. مبلغ قرارداد به‌تنهایی درآمد تحقق‌یافته یا فروش قطعی دوره نیست؛ کار انجام‌شده، تأییدشده و تعهدات باقیمانده را جدا کن.';
    const progress = 'صورت‌وضعیت ناخالص تأییدشده ۱۸٬۰۰۰ میلیون ریال است. آن را با گزارش پیشرفت، صورت‌جلسه تحویل، مقادیر کارکرد و ثبت حسابداری تطبیق بده؛ صورت‌وضعیت تأییدنشده ۲٬۰۰۰ را بدون بررسی شرایط شناسایی درآمد، قطعی تلقی نکن.';
    const vat = 'برای دوره ارزش افزوده، صورتحساب الکترونیکی و تاریخ تعلق مالیات را با ماهیت نقدی/غیرنقدی قرارداد تطبیق بده. در قرارداد غیرنقدی، تاریخ صدور صورتحساب مبنای تعلق است؛ امکان پرداخت متناسب با دریافت مابه‌ازا فقط در حدود تبصره ۱ ماده ۴ قانون و شرایط آن بررسی می‌شود. در قرارداد با دستگاه عمومی، تکالیف ثبت قرارداد و پرداخت‌های موضوع تبصره ۳ ماده ۴ جداگانه کنترل شود. نرخ را برای سال و نوع عرضه احراز کن و از فرض نرخ ثابت خودداری کن.';
    const advance = 'از صورت‌وضعیت ناخالص ۱۸٬۰۰۰، استهلاک پیش‌پرداخت ۱٬۸۰۰، سپرده حسن انجام کار ۹۰۰ و کسور قراردادی مستند ۳۰۰ کسر شده و خالص پرداخت ۱۵٬۰۰۰ میلیون ریال است. پیش‌پرداخت قبلی ۶٬۰۰۰ را دوباره درآمد یا فروش این دوره نشمار؛ استهلاک آن را از دریافت/پرداخت جدید تفکیک کن. سپرده حسن انجام کار و سایر کسور تا زمان تحقق شرایط آزادسازی، با درآمد یا هزینه قطعی یکی نیستند.';
    const income = 'درآمد پیمان را با مبنای تحقق و اسناد کارکرد، نه صرفاً وصول نقدی یا کل مبلغ قرارداد، بررسی کن. هزینه‌های مستقیم و سربار قابل انتساب، صورت‌وضعیت‌ها، تعدیلات، کار در جریان و تعهدات را مستند کن. هزینه قابل قبول باید شرایط مواد ۱۴۷ و ۱۴۸ را داشته باشد؛ درآمد مشمول مالیات شخص حقوقی طبق ماده ۱۰۵ و پس از تعدیلات قانونی تعیین می‌شود. کسور بیمه/قراردادی یا سپرده‌ها را بدون بررسی ماهیت و اسناد، مالیات تکلیفی فرض نکن.';
    final correct = _reviewedContractorProgressDocs.length == 6 &&
      _cpContract == contract && _cpProgress == progress && _cpVat == vat &&
      _cpAdvance == advance && _cpIncome == income;
    final report = [
      'گزارش آموزشی رسیدگی پیمانکاری و صورت‌وضعیت | پرونده ۱۴۰۵-۰۴۴',
      'مؤدی: شرکت سازه‌گستر؛ دوره فرضی: عملکرد و دوره ارزش افزوده ۱۴۰۵؛ مبالغ میلیون ریال.',
      'مبلغ قرارداد: ۳۰٬۰۰۰؛ صورت‌وضعیت ناخالص تأییدشده: ۱۸٬۰۰۰؛ صورت‌وضعیت در انتظار تأیید: ۲٬۰۰۰.',
      'پیش‌پرداخت قبلی: ۶٬۰۰۰؛ استهلاک پیش‌پرداخت در این صورت‌وضعیت: ۱٬۸۰۰؛ سپرده حسن انجام کار: ۹۰۰؛ سایر کسور مستند قراردادی: ۳۰۰؛ خالص پرداخت بانکی: ۱۵٬۰۰۰.',
      'کنترل ریاضی: ۱۸٬۰۰۰ - ۱٬۸۰۰ - ۹۰۰ - ۳۰۰ = ۱۵٬۰۰۰ میلیون ریال. این تطبیق، به‌تنهایی زمان تعلق مالیات یا شناسایی درآمد را تعیین نمی‌کند.',
      'ارزش افزوده: تاریخ صورتحساب، نقدی/غیرنقدی بودن قرارداد، تاریخ دریافت هر بخش از مابه‌ازا، ثبت قرارداد و پرداخت‌ها برای کارفرمای عمومی و شرایط تبصره‌های ۱ و ۳ ماده ۴ بررسی شود.',
      'درآمد عملکرد: مبلغ قرارداد، پیشرفت واقعی، صورت‌وضعیت تأییدشده، تعدیلات، کار در جریان و مبنای شناسایی درآمد در دفاتر با هم تطبیق داده شوند.',
      'هزینه‌ها: اسناد هزینه مستقیم و سربار و شرایط مواد ۱۴۷ و ۱۴۸؛ درآمد مشمول مالیات شخص حقوقی با رعایت ماده ۱۰۵.',
      'مبنای آموزشی: مواد ۱۰۵، ۱۴۷ و ۱۴۸ قانون مالیات‌های مستقیم؛ ماده ۴ و تبصره‌های ۱ و ۳ قانون مالیات بر ارزش افزوده؛ مقررات صورتحساب الکترونیکی.',
      'تذکر: نرخ ارزش افزوده، زمان پرداخت و آثار مالیاتی هر کسور باید با تاریخ، ماهیت قرارداد و مقررات معتبر همان دوره احراز شود؛ این پرونده محاسبه قطعی مالیات نیست.',
    ].join('\\n');
    setState(() {
      contractorProgressAuditSolved = correct;
      contractorProgressFeedback = correct
        ? 'تحلیل درست است. مبلغ قرارداد، کارکرد، صورتحساب، دریافت وجه و کسور را از هم تفکیک کردی. گزارش ذخیره شد.'
        : 'پرونده را دوباره بررسی کن؛ مبلغ قرارداد، صورت‌وضعیت، پیش‌پرداخت و خالص دریافتی مفاهیم یکسانی نیستند.';
      if (correct) {
        lastAuditReport = report;
        _recordActiveCaseCompletion(report);
      }
    });
    if (correct) await _persistProgress();
  }

  Widget _contractorProgressAuditPanel() {
    const docs = [
      ('قرارداد و الحاقیه‌ها', 'مبلغ قرارداد ۳۰٬۰۰۰ میلیون ریال؛ موضوع، مدت، تعدیل، دامنه خدمات و شروط پرداخت.'),
      ('صورت‌وضعیت‌ها و گزارش پیشرفت', 'صورت‌وضعیت تأییدشده ۱۸٬۰۰۰ و صورت‌وضعیت در انتظار تأیید ۲٬۰۰۰ میلیون ریال؛ همراه صورت‌جلسات کارکرد.'),
      ('صورتحساب‌های الکترونیکی', 'تاریخ و شناسه صورتحساب، مبالغ، نوع معامله و تطبیق با صورت‌وضعیت و کارفرما.'),
      ('اسناد پیش‌پرداخت و کسور', 'پیش‌پرداخت قبلی ۶٬۰۰۰؛ استهلاک ۱٬۸۰۰؛ سپرده حسن انجام کار ۹۰۰؛ سایر کسور مستند ۳۰۰ میلیون ریال.'),
      ('گردش بانکی و تأییدیه کارفرما', 'خالص پرداخت ۱۵٬۰۰۰ میلیون ریال؛ تاریخ پرداخت‌ها، ثبت نزد کارفرمای عمومی و رسید کسور.'),
      ('دفاتر، بهای تمام‌شده و اظهارنامه', 'هزینه مستقیم و سربار، کار در جریان، درآمد شناسایی‌شده، تعدیلات و اظهارنامه ارزش افزوده و عملکرد.'),
    ];
    const contractOptions = [
      'قرارداد ۳۰٬۰۰۰ میلیون ریالی و الحاقیه‌ها را با موضوع، مبلغ، مدت، تعدیل، دامنه کار و کارفرما تطبیق بده. مبلغ قرارداد به‌تنهایی درآمد تحقق‌یافته یا فروش قطعی دوره نیست؛ کار انجام‌شده، تأییدشده و تعهدات باقیمانده را جدا کن.',
      'تمام مبلغ قرارداد در روز امضا بدون توجه به مدت، پیشرفت یا تعهدات، درآمد قطعی دوره است.',
      'فقط مبلغ واریزشده به حساب بانکی درآمد است و اسناد کارکرد اهمیتی ندارد.',
    ];
    const progressOptions = [
      'صورت‌وضعیت ناخالص تأییدشده ۱۸٬۰۰۰ میلیون ریال است. آن را با گزارش پیشرفت، صورت‌جلسه تحویل، مقادیر کارکرد و ثبت حسابداری تطبیق بده؛ صورت‌وضعیت تأییدنشده ۲٬۰۰۰ را بدون بررسی شرایط شناسایی درآمد، قطعی تلقی نکن.',
      'صورت‌وضعیت تأییدنشده نیز بدون بررسی، درآمد قطعی و قابل مطالبه مالیاتی است.',
      'صورت‌وضعیت تأییدشده فقط پس از وصول کامل وجه می‌تواند در هیچ شرایطی در دفاتر منعکس شود.',
    ];
    const vatOptions = [
      'برای دوره ارزش افزوده، صورتحساب الکترونیکی و تاریخ تعلق مالیات را با ماهیت نقدی/غیرنقدی قرارداد تطبیق بده. در قرارداد غیرنقدی، تاریخ صدور صورتحساب مبنای تعلق است؛ امکان پرداخت متناسب با دریافت مابه‌ازا فقط در حدود تبصره ۱ ماده ۴ قانون و شرایط آن بررسی می‌شود. در قرارداد با دستگاه عمومی، تکالیف ثبت قرارداد و پرداخت‌های موضوع تبصره ۳ ماده ۴ جداگانه کنترل شود. نرخ را برای سال و نوع عرضه احراز کن و از فرض نرخ ثابت خودداری کن.',
      'در هر قرارداد پیمانکاری، مالیات ارزش افزوده فقط زمان دریافت آخرین قسط تعلق می‌گیرد و صدور صورتحساب اثری ندارد.',
      'همه قراردادها بدون توجه به طرف قرارداد و تاریخ، مشمول یک نرخ ثابت و زمان پرداخت یکسان هستند.',
    ];
    const advanceOptions = [
      'از صورت‌وضعیت ناخالص ۱۸٬۰۰۰، استهلاک پیش‌پرداخت ۱٬۸۰۰، سپرده حسن انجام کار ۹۰۰ و کسور قراردادی مستند ۳۰۰ کسر شده و خالص پرداخت ۱۵٬۰۰۰ میلیون ریال است. پیش‌پرداخت قبلی ۶٬۰۰۰ را دوباره درآمد یا فروش این دوره نشمار؛ استهلاک آن را از دریافت/پرداخت جدید تفکیک کن. سپرده حسن انجام کار و سایر کسور تا زمان تحقق شرایط آزادسازی، با درآمد یا هزینه قطعی یکی نیستند.',
      'پیش‌پرداخت قبلی ۶٬۰۰۰ و صورت‌وضعیت ۱۸٬۰۰۰ هر دو باید دوباره به عنوان وجه دریافتی دوره جمع شوند.',
      'سپرده حسن انجام کار و هر نوع کسور قراردادی همیشه مالیات تکلیفی قطعی محسوب می‌شوند.',
    ];
    const incomeOptions = [
      'درآمد پیمان را با مبنای تحقق و اسناد کارکرد، نه صرفاً وصول نقدی یا کل مبلغ قرارداد، بررسی کن. هزینه‌های مستقیم و سربار قابل انتساب، صورت‌وضعیت‌ها، تعدیلات، کار در جریان و تعهدات را مستند کن. هزینه قابل قبول باید شرایط مواد ۱۴۷ و ۱۴۸ را داشته باشد؛ درآمد مشمول مالیات شخص حقوقی طبق ماده ۱۰۵ و پس از تعدیلات قانونی تعیین می‌شود. کسور بیمه/قراردادی یا سپرده‌ها را بدون بررسی ماهیت و اسناد، مالیات تکلیفی فرض نکن.',
      'تمام هزینه‌های پیمانکار بدون سند و ارتباط با فعالیت قابل قبول است و تمام کسور نیز مالیات تکلیفی است.',
      'درآمد مشمول مالیات همیشه دقیقاً برابر کل مبلغ قرارداد است و هزینه‌ها و تعدیلات اثری ندارند.',
    ];
    return Card(
      key: const ValueKey('city-contractor-progress-audit-case'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('رسیدگی مالیاتی شرکت‌های پیمانکاری و صورت‌وضعیت‌ها | پرونده ۱۴۰۵-۰۴۴',
            style: TextStyle(color: gold, fontWeight: FontWeight.w900, fontSize: 15)),
          const Text('قرارداد، کارکرد، صورتحساب، پیش‌پرداخت، سپرده و خالص دریافتی را از هم تفکیک کن.',
            style: TextStyle(fontSize: 11, height: 1.8)),
          const Divider(),
          const Text('شش مدرک پرونده را بررسی کن', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          ...docs.asMap().entries.map((e) => CheckboxListTile(
            key: ValueKey('city-contractor-progress-document-' + e.key.toString()),
            value: _isCaseDocumentReviewed(_reviewedContractorProgressDocs, e.value.$1),
            onChanged: (v) => _setCaseDocumentReviewed(_reviewedContractorProgressDocs, e.value.$1, v),
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(e.value.$1, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
            subtitle: Text(e.value.$2, style: const TextStyle(fontSize: 11, height: 1.5)),
          )),
          const Divider(),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-cp-contract'), value: _restoredDecisionValue('city-cp-contract', _cpContract), isExpanded: true,
            decoration: const InputDecoration(labelText: '۱) تحلیل قرارداد و مبلغ اسمی', border: OutlineInputBorder()),
            items: contractOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 6, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _cpContract = v); _saveDecisionAnswer('city-cp-contract', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-cp-progress'), value: _restoredDecisionValue('city-cp-progress', _cpProgress), isExpanded: true,
            decoration: const InputDecoration(labelText: '۲) صورت‌وضعیت و پیشرفت واقعی', border: OutlineInputBorder()),
            items: progressOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 6, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _cpProgress = v); _saveDecisionAnswer('city-cp-progress', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-cp-vat'), value: _restoredDecisionValue('city-cp-vat', _cpVat), isExpanded: true,
            decoration: const InputDecoration(labelText: '۳) زمان تعلق و پرداخت ارزش افزوده', border: OutlineInputBorder()),
            items: vatOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 7, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _cpVat = v); _saveDecisionAnswer('city-cp-vat', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-cp-advance'), value: _restoredDecisionValue('city-cp-advance', _cpAdvance), isExpanded: true,
            decoration: const InputDecoration(labelText: '۴) پیش‌پرداخت، سپرده و کسور', border: OutlineInputBorder()),
            items: advanceOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 7, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _cpAdvance = v); _saveDecisionAnswer('city-cp-advance', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-cp-income'), value: _restoredDecisionValue('city-cp-income', _cpIncome), isExpanded: true,
            decoration: const InputDecoration(labelText: '۵) درآمد عملکرد و هزینه قابل قبول', border: OutlineInputBorder()),
            items: incomeOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 7, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _cpIncome = v); _saveDecisionAnswer('city-cp-income', v); },
            ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const ValueKey('city-check-contractor-progress-audit-case'),
            onPressed: _checkContractorProgressAudit,
            icon: const Icon(Icons.fact_check_rounded),
            label: const Text('تحلیل صورت‌وضعیت و تنظیم گزارش رسیدگی')),
          if (contractorProgressFeedback != null) ...[
            const SizedBox(height: 8),
            Text(contractorProgressFeedback!, style: const TextStyle(height: 1.8, fontWeight: FontWeight.w700)),
          ],
          if (contractorProgressAuditSolved)
            const Text('گزارش آموزشی در بخش آخرین گزارش ذخیره شد.',
              style: TextStyle(color: gold, fontSize: 11)),
          TextButton(
            onPressed: () => setState(() => contractorProgressAuditOpen = false),
            child: const Text('بازگشت به اداره'),
          ),
        ]),
      ),
    );
  }

  void _openKnowledgeBasedAuditCase() {
    _markCaseStarted('city-open-knowledge-based-audit-case');
    setState(() {
      knowledgeBasedAuditCaseOpen = true; knowledgeBasedAuditCaseSolved = false;
      manufacturingAuditCaseOpen = false; importAuditCaseOpen = false;
      governmentContractCaseOpen = false; shellCompanyCaseOpen = false;
      vatChainCaseOpen = false; rentalTaxCaseOpen = false;
      contractorTaxCaseOpen = false; payrollAuditCaseOpen = false;
      vatAuditCaseOpen = false; invoiceNetworkCaseOpen = false;
      lossCompanyCaseOpen = false; relatedPartyCaseOpen = false;
      taxCrimeCaseOpen = false; exceptionalReviewOpen = false;
      councilReviewOpen = false; taxBoardCaseOpen = false;
      objectionCaseOpen = false; documentAuditOpen = false;
      complexAuditCaseOpen = false; forensicAuditCaseOpen = false;
      taxAdjustmentCaseOpen = false; practicalCaseOpen = false;
      auditWorksheetOpen = false; auditWorkflowOpen = false; caseOpen = false;
      _reviewedKnowledgeBasedDocs.clear();
      _kbCertificate = null; _kbRevenueSplit = null; _kbExpenses = null;
      _kbRAndD = null; _kbTaxBenefit = null;
      knowledgeBasedAuditFeedback = null; feedback = null;
    });
  }

  Future<void> _checkKnowledgeBasedAuditCase() async {
    const certificate = 'گواهی دانش‌بنیان به‌تنهایی تمام درآمد شرکت را معاف نمی‌کند. اعتبار گواهی، نوع شرکت و محصول/خدمت تأییدشده، تاریخ شروع و پایان تأیید و فهرست ابلاغی برای سال عملکرد را جداگانه احراز کن؛ فروش پیش از تاریخ تأیید یا محصول خارج از فهرست را خودکار مشمول حمایت فرض نکن.';
    const revenue = 'درآمدها را تفکیک کن: محصول الفِ تأییدشده پس از تاریخ تأیید ۶٬۰۰۰؛ همان محصول پیش از تأیید ۱٬۰۰۰؛ محصول بِ تأییدنشده ۳٬۰۰۰؛ خدمات مشاوره عادی ۲٬۰۰۰؛ فروش مجدد تجهیزات ۱٬۰۰۰ و قرارداد تحقیق‌وتوسعه ۲٬۰۰۰ میلیون ریال. فقط درآمدهای واجد شرایط و تأییدشده در چارچوب مقررات مربوط بررسی می‌شوند؛ کل فروش شرکت معاف نیست.';
    const expenses = 'هزینه‌های مستقیم هر فعالیت را به همان فعالیت منتسب کن و سربار مشترک را با مبنای منطقی، مستند و یکنواخت تخصیص بده. هزینه‌های مربوط به درآمد معاف و مشمول را مخلوط نکن؛ حقوق، مواد، پیمانکار، استهلاک و هزینه‌های مشترک باید با دفاتر و اسناد پشتیبان تطبیق داده شوند.';
    const rnd = 'قرارداد تحقیق‌وتوسعه ۲٬۰۰۰ و هزینه‌های مستند ۱٬۲۰۰ میلیون ریالی را جداگانه بررسی کن: موضوع، خروجی فنی، طرف قرارداد، پرداخت، ثبت حسابداری و تأیید مرجع ذی‌صلاح لازم است. معافیت درآمد ناشی از فعالیت واجد شرایط و اعتبار مالیاتی تحقیق‌وتوسعه موضوع بند «ب» ماده ۱۱ قانون جهش تولید دانش‌بنیان دو سازوکار متفاوت‌اند؛ اعتبار را خودکار و بدون تأیید و شرایط قانونی منظور نکن.';
    const benefit = 'مبنای بررسی، بند «الف» ماده ۳ قانون حمایت از شرکت‌ها و مؤسسات دانش‌بنیان، مقررات اجرایی و مصوبات معتبر شورای راهبری در سال عملکرد است. مدت پانزده‌ساله، نوع محصول، سطح/نوع تأیید، حدود و شرایط مصوبه و تاریخ اعتبار را احراز کن؛ برای محصولات نوع ۲ یا پرونده‌های دارای نصاب و سقف ویژه، محدودیت‌های مصوبه و هزینه تحقیق‌وتوسعه تأییدشده را کنترل کن و حکم یک سال را به سال دیگر تعمیم نده.';
    final correct = _reviewedKnowledgeBasedDocs.length == 6 &&
      _kbCertificate == certificate && _kbRevenueSplit == revenue &&
      _kbExpenses == expenses && _kbRAndD == rnd && _kbTaxBenefit == benefit;
    final report = [
      'گزارش آموزشی رسیدگی مالیاتی شرکت دانش‌بنیان | پرونده ۱۴۰۵-۰۴۳',
      'مؤدی: شرکت فناوری سپهر؛ دوره فرضی: عملکرد ۱۴۰۵؛ تمام مبالغ میلیون ریال است.',
      'درآمدهای ثبت‌شده: محصول الف پس از تأیید ۶٬۰۰۰؛ محصول الف پیش از تأیید ۱٬۰۰۰؛ محصول ب تأییدنشده ۳٬۰۰۰؛ مشاوره عادی ۲٬۰۰۰؛ فروش مجدد تجهیزات ۱٬۰۰۰؛ قرارداد تحقیق‌وتوسعه ۲٬۰۰۰.',
      'جمع درآمدهای نمونه ۱۵٬۰۰۰ میلیون ریال است؛ این جمع به معنی معافیت کل درآمد نیست. دامنه حمایت باید برای هر محصول/خدمت، تاریخ و فعالیت با مستندات و تأییدیه سال عملکرد تعیین شود.',
      'هزینه‌ها: هزینه مستقیم محصول تأییدشده ۴٬۲۰۰؛ هزینه مستقیم سایر فعالیت‌ها ۱٬۰۰۰؛ سربار مشترک ۱٬۵۰۰؛ هزینه تحقیق‌وتوسعه مستند ادعایی ۱٬۲۰۰. تخصیص هزینه و ارتباط آن با درآمدها باید بررسی شود.',
      'کنترل گواهی: اعتبار و تاریخ تأیید شرکت و محصول، نوع/سطح محصول، فهرست سالانه و ابلاغ به سازمان امور مالیاتی.',
      'کنترل درآمد: قرارداد، صورتحساب الکترونیکی، تحویل محصول/خدمت، گردش بانکی و تفکیک فعالیت واجد شرایط از فروش عادی و فروش مجدد.',
      'کنترل هزینه و R&D: اسناد هزینه مستقیم و مشترک، قرارداد تحقیق‌وتوسعه، خروجی فنی، پرداخت و تأیید مرجع ذی‌صلاح.',
      'مبانی آموزشی: بند «الف» ماده ۳ قانون حمایت از شرکت‌ها و مؤسسات دانش‌بنیان؛ ماده ۱۰۵ قانون مالیات‌های مستقیم؛ بند «ب» ماده ۱۱ قانون جهش تولید دانش‌بنیان و مقررات اجرایی و مصوبات معتبر سال عملکرد.',
      'تذکر: این پرونده حکم قطعی معافیت صادر نمی‌کند؛ ضوابط، مصوبات و حدود حمایت باید برای همان سال عملکرد و همان نوع محصول/خدمت احراز شود.',
    ].join('\n');
    setState(() {
      knowledgeBasedAuditCaseSolved = correct;
      knowledgeBasedAuditFeedback = correct
        ? 'درست است. گواهی، درآمد واجد شرایط، تخصیص هزینه و اعتبار تحقیق‌وتوسعه را از هم تفکیک کردی. گزارش ذخیره شد.'
        : 'پرونده را دوباره بررسی کن؛ داشتن عنوان دانش‌بنیان به معنی معافیت تمام درآمدها نیست.';
      if (correct) {
        lastAuditReport = report;
        _recordActiveCaseCompletion(report);
      }
    });
    if (correct) await _persistProgress();
  }

  Widget _knowledgeBasedAuditCasePanel() {
    const docs = [
      ('گواهی دانش‌بنیان و فهرست محصولات', 'نوع شرکت، محصول/خدمت تأییدشده، سطح فناوری، تاریخ اعتبار و فهرست ابلاغی برای سال عملکرد را بررسی کن.'),
      ('قراردادها و صورتحساب‌های فروش', 'محصول الف پس از تأیید ۶٬۰۰۰، پیش از تأیید ۱٬۰۰۰، محصول ب ۳٬۰۰۰، مشاوره ۲٬۰۰۰، فروش مجدد ۱٬۰۰۰ و قرارداد R&D مبلغ ۲٬۰۰۰ میلیون ریال.'),
      ('اسناد تحویل و گردش بانکی', 'تحویل محصول، صورت‌جلسه پذیرش، خدمات انجام‌شده، دریافت وجه، برگشت از فروش و ثبت درآمد را با صورتحساب‌ها تطبیق بده.'),
      ('دفاتر هزینه و مراکز هزینه', 'هزینه مستقیم محصول تأییدشده ۴٬۲۰۰، سایر فعالیت‌ها ۱٬۰۰۰ و سربار مشترک ۱٬۵۰۰ میلیون ریال؛ مبنای تخصیص را کنترل کن.'),
      ('قرارداد و مستندات تحقیق‌وتوسعه', 'قرارداد R&D، شرح پروژه، خروجی فنی، گزارش پیشرفت و هزینه مستند ادعایی ۱٬۲۰۰ میلیون ریال را بررسی کن.'),
      ('اظهارنامه و مکاتبات مراجع ذی‌صلاح', 'اظهارنامه عملکرد، درخواست حمایت، تأییدیه‌های سالانه، مکاتبات دبیرخانه شورا و سوابق اعمال اعتبار مالیاتی را تطبیق بده.'),
    ];
    const certificateOptions = [
      'گواهی دانش‌بنیان به‌تنهایی تمام درآمد شرکت را معاف نمی‌کند. اعتبار گواهی، نوع شرکت و محصول/خدمت تأییدشده، تاریخ شروع و پایان تأیید و فهرست ابلاغی برای سال عملکرد را جداگانه احراز کن؛ فروش پیش از تاریخ تأیید یا محصول خارج از فهرست را خودکار مشمول حمایت فرض نکن.',
      'به محض دریافت گواهی، تمام درآمدهای گذشته و آینده شرکت بدون محدودیت معاف می‌شود.',
      'قرار گرفتن شرکت در پارک علم و فناوری به‌تنهایی برای معافیت همه درآمدها کافی است.',
    ];
    const revenueOptions = [
      'درآمدها را تفکیک کن: محصول الفِ تأییدشده پس از تاریخ تأیید ۶٬۰۰۰؛ همان محصول پیش از تأیید ۱٬۰۰۰؛ محصول بِ تأییدنشده ۳٬۰۰۰؛ خدمات مشاوره عادی ۲٬۰۰۰؛ فروش مجدد تجهیزات ۱٬۰۰۰ و قرارداد تحقیق‌وتوسعه ۲٬۰۰۰ میلیون ریال. فقط درآمدهای واجد شرایط و تأییدشده در چارچوب مقررات مربوط بررسی می‌شوند؛ کل فروش شرکت معاف نیست.',
      'تمام ۱۵٬۰۰۰ میلیون ریال درآمد شرکت صرفاً به دلیل داشتن گواهی دانش‌بنیان معاف است.',
      'فقط نام شرکت و موضوع اساسنامه ملاک است و نوع محصول، تاریخ تأیید و ماهیت قرارداد اهمیت ندارد.',
    ];
    const expenseOptions = [
      'هزینه‌های مستقیم هر فعالیت را به همان فعالیت منتسب کن و سربار مشترک را با مبنای منطقی، مستند و یکنواخت تخصیص بده. هزینه‌های مربوط به درآمد معاف و مشمول را مخلوط نکن؛ حقوق، مواد، پیمانکار، استهلاک و هزینه‌های مشترک باید با دفاتر و اسناد پشتیبان تطبیق داده شوند.',
      'تمام هزینه‌های شرکت را بدون تفکیک فعالیت، از درآمد مشمول مالیات کسر کن.',
      'هیچ‌یک از هزینه‌های مشترک یا مستقیم نیاز به سند و مبنای تخصیص ندارد.',
    ];
    const rndOptions = [
      'قرارداد تحقیق‌وتوسعه ۲٬۰۰۰ و هزینه‌های مستند ۱٬۲۰۰ میلیون ریالی را جداگانه بررسی کن: موضوع، خروجی فنی، طرف قرارداد، پرداخت، ثبت حسابداری و تأیید مرجع ذی‌صلاح لازم است. معافیت درآمد ناشی از فعالیت واجد شرایط و اعتبار مالیاتی تحقیق‌وتوسعه موضوع بند «ب» ماده ۱۱ قانون جهش تولید دانش‌بنیان دو سازوکار متفاوت‌اند؛ اعتبار را خودکار و بدون تأیید و شرایط قانونی منظور نکن.',
      'هر هزینه‌ای که عنوان تحقیق‌وتوسعه داشته باشد، بدون قرارداد و تأیید، اعتبار مالیاتی قطعی ایجاد می‌کند.',
      'اعتبار مالیاتی تحقیق‌وتوسعه همان معافیت ماده ۳ است و نیازی به بررسی جداگانه ندارد.',
    ];
    const benefitOptions = [
      'مبنای بررسی، بند «الف» ماده ۳ قانون حمایت از شرکت‌ها و مؤسسات دانش‌بنیان، مقررات اجرایی و مصوبات معتبر شورای راهبری در سال عملکرد است. مدت پانزده‌ساله، نوع محصول، سطح/نوع تأیید، حدود و شرایط مصوبه و تاریخ اعتبار را احراز کن؛ برای محصولات نوع ۲ یا پرونده‌های دارای نصاب و سقف ویژه، محدودیت‌های مصوبه و هزینه تحقیق‌وتوسعه تأییدشده را کنترل کن و حکم یک سال را به سال دیگر تعمیم نده.',
      'معافیت پانزده‌ساله به معنی معافیت همه درآمدها و همه فعالیت‌های شرکت از هر نوع مالیات است.',
      'مقررات و مصوبات سال عملکرد اهمیتی ندارد و فقط متن گواهی اولیه ملاک است.',
    ];
    return Card(
      key: const ValueKey('city-knowledge-based-audit-case'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('رسیدگی مالیاتی شرکت‌های دانش‌بنیان | پرونده ۱۴۰۵-۰۴۳',
            style: TextStyle(color: gold, fontWeight: FontWeight.w900, fontSize: 15)),
          const Text('عنوان دانش‌بنیان را با معافیت تمام درآمدها یکی نگیر؛ محصول، تاریخ تأیید، نوع درآمد و هزینه‌های هر فعالیت را جداگانه رسیدگی کن.',
            style: TextStyle(fontSize: 11, height: 1.8)),
          const Divider(),
          const Text('شش مدرک پرونده را بررسی کن', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          ...docs.asMap().entries.map((e) => CheckboxListTile(
            key: ValueKey('city-knowledge-based-document-' + e.key.toString()),
            value: _isCaseDocumentReviewed(_reviewedKnowledgeBasedDocs, e.value.$1),
            onChanged: (v) => _setCaseDocumentReviewed(_reviewedKnowledgeBasedDocs, e.value.$1, v),
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(e.value.$1, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
            subtitle: Text(e.value.$2, style: const TextStyle(fontSize: 11, height: 1.5)),
          )),
          const Divider(),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-kb-certificate'), value: _restoredDecisionValue('city-kb-certificate', _kbCertificate), isExpanded: true,
            decoration: const InputDecoration(labelText: '۱) اعتبار گواهی و دامنه تأیید', border: OutlineInputBorder()),
            items: certificateOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 6, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _kbCertificate = v); _saveDecisionAnswer('city-kb-certificate', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-kb-revenue-split'), value: _restoredDecisionValue('city-kb-revenue-split', _kbRevenueSplit), isExpanded: true,
            decoration: const InputDecoration(labelText: '۲) تفکیک درآمدهای مشمول حمایت', border: OutlineInputBorder()),
            items: revenueOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 6, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _kbRevenueSplit = v); _saveDecisionAnswer('city-kb-revenue-split', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-kb-expenses'), value: _restoredDecisionValue('city-kb-expenses', _kbExpenses), isExpanded: true,
            decoration: const InputDecoration(labelText: '۳) تخصیص هزینه‌های مستقیم و مشترک', border: OutlineInputBorder()),
            items: expenseOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 6, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _kbExpenses = v); _saveDecisionAnswer('city-kb-expenses', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-kb-r-and-d'), value: _restoredDecisionValue('city-kb-r-and-d', _kbRAndD), isExpanded: true,
            decoration: const InputDecoration(labelText: '۴) بررسی قرارداد و اعتبار تحقیق‌وتوسعه', border: OutlineInputBorder()),
            items: rndOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 6, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _kbRAndD = v); _saveDecisionAnswer('city-kb-r-and-d', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-kb-tax-benefit'), value: _restoredDecisionValue('city-kb-tax-benefit', _kbTaxBenefit), isExpanded: true,
            decoration: const InputDecoration(labelText: '۵) اعمال صحیح حمایت مالیاتی', border: OutlineInputBorder()),
            items: benefitOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 6, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _kbTaxBenefit = v); _saveDecisionAnswer('city-kb-tax-benefit', v); },
            ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const ValueKey('city-check-knowledge-based-audit-case'),
            onPressed: _checkKnowledgeBasedAuditCase,
            icon: const Icon(Icons.fact_check_rounded),
            label: const Text('تحلیل حمایت‌ها و تنظیم گزارش رسیدگی')),
          if (knowledgeBasedAuditFeedback != null) ...[
            const SizedBox(height: 8),
            Text(knowledgeBasedAuditFeedback!, style: const TextStyle(height: 1.8, fontWeight: FontWeight.w700)),
          ],
          if (knowledgeBasedAuditCaseSolved)
            const Text('گزارش آموزشی در بخش آخرین گزارش ذخیره شد.',
              style: TextStyle(color: gold, fontSize: 11)),
          TextButton(
            onPressed: () => setState(() => knowledgeBasedAuditCaseOpen = false),
            child: const Text('بازگشت به اداره'),
          ),
        ]),
      ),
    );
  }

  void _openManufacturingAuditCase() {
    _markCaseStarted('city-open-manufacturing-audit-case');
    setState(() {
      manufacturingAuditCaseOpen = true; manufacturingAuditCaseSolved = false;
      importAuditCaseOpen = false; governmentContractCaseOpen = false;
      shellCompanyCaseOpen = false; vatChainCaseOpen = false;
      rentalTaxCaseOpen = false; contractorTaxCaseOpen = false;
      payrollAuditCaseOpen = false; vatAuditCaseOpen = false;
      invoiceNetworkCaseOpen = false; lossCompanyCaseOpen = false;
      relatedPartyCaseOpen = false; taxCrimeCaseOpen = false;
      exceptionalReviewOpen = false; councilReviewOpen = false;
      taxBoardCaseOpen = false; objectionCaseOpen = false;
      documentAuditOpen = false; complexAuditCaseOpen = false;
      forensicAuditCaseOpen = false; taxAdjustmentCaseOpen = false;
      practicalCaseOpen = false; auditWorksheetOpen = false;
      auditWorkflowOpen = false; caseOpen = false;
      _reviewedManufacturingDocs.clear();
      _manufacturingMaterial = null; _manufacturingCost = null;
      _manufacturingInventory = null; _manufacturingScrap = null;
      _manufacturingSales = null; manufacturingAuditFeedback = null;
      feedback = null;
    });
  }

  Future<void> _checkManufacturingAuditCase() async {
    const material = 'مصرف مواد اولیه = موجودی اول دوره ۵۰۰ + خرید ۳٬۰۰۰ − موجودی پایان دوره ۷۰۰ = ۲٬۸۰۰ میلیون ریال. خرید به‌تنهایی مصرف تولید نیست؛ موجودی اول و پایان دوره و برگشت خرید نیز باید کنترل شود.';
    const cost = 'بهای ساخت کالای تکمیل‌شده = کالای در جریان ساخت اول دوره ۳۰۰ + هزینه تولید دوره ۴٬۲۰۰ − کالای در جریان ساخت پایان دوره ۵۰۰ = ۴٬۰۰۰ میلیون ریال. هزینه تولید دوره از مواد مستقیم ۲٬۸۰۰، دستمزد مستقیم ۸۰۰ و سربار ۶۰۰ تشکیل شده است.';
    const inventory = 'بهای تمام‌شده کالای فروش‌رفته = موجودی کالای ساخته‌شده اول دوره ۹۰۰ + بهای ساخت کالای تکمیل‌شده ۴٬۰۰۰ − موجودی پایان دوره ۱٬۱۰۰ = ۳٬۸۰۰ میلیون ریال. تولید تکمیل‌شده را با گزارش تولید، رسید انبار محصول و شمارش موجودی تطبیق بده.';
    const scrap = 'ضایعات عادی و غیرعادی را از هم تفکیک کن؛ مقدار، علت، نرخ ضایعات استاندارد، فروش ضایعات و وصول وجه باید مستند باشد. ارزش ضایعات را بدون تعیین رویه حسابداری و جلوگیری از دوباره‌شماری، خودکار از بهای ساخت کسر یا به‌عنوان فروش مستقل اضافه نکن.';
    const sales = 'فروش خالص دفاتر ۵٬۰۰۰ میلیون ریال است. صورتحساب‌های الکترونیکی ۴٬۸۵۰ و برگشت مستند ۱۵۰، فروش خالص سامانه‌ای ۴٬۷۰۰ را نشان می‌دهد؛ اختلاف ۳۰۰ میلیون ریالی نیازمند تطبیق تاریخ شناسایی، صورتحساب اصلاحی/ابطالی، ارسال امانی، خروج انبار و ثبت دفاتر است و به‌تنهایی اثبات کتمان فروش نیست.';
    final correct = _reviewedManufacturingDocs.length == 6 &&
      _manufacturingMaterial == material && _manufacturingCost == cost &&
      _manufacturingInventory == inventory && _manufacturingScrap == scrap &&
      _manufacturingSales == sales;
    final report = [
      'گزارش آموزشی رسیدگی شرکت تولیدی و صنعتی | پرونده ۱۴۰۵-۰۴۲',
      'مؤدی: شرکت تولیدی پارس قطعه؛ تمام مبالغ فرضی و به میلیون ریال است.',
      'مواد اولیه مصرف‌شده: ۵۰۰ + ۳٬۰۰۰ − ۷۰۰ = ۲٬۸۰۰.',
      'هزینه تولید دوره: مواد مستقیم ۲٬۸۰۰ + دستمزد مستقیم ۸۰۰ + سربار ۶۰۰ = ۴٬۲۰۰.',
      'بهای ساخت کالای تکمیل‌شده: ۳۰۰ + ۴٬۲۰۰ − ۵۰۰ = ۴٬۰۰۰.',
      'بهای تمام‌شده کالای فروش‌رفته: ۹۰۰ + ۴٬۰۰۰ − ۱٬۱۰۰ = ۳٬۸۰۰.',
      'کنترل تولید: گزارش مصرف مواد، حواله انبار، کارکرد ماشین‌آلات، دستمزد، ساعات کار، ظرفیت عادی، سربار جذب‌شده، کالای در جریان ساخت و محصول تکمیل‌شده.',
      'کنترل ضایعات: تفکیک عادی/غیرعادی، گزارش مقدار و علت، فروش ضایعات و وصول وجه؛ از کسر یا شناسایی دوباره ارزش ضایعات جلوگیری شود.',
      'کنترل فروش: فروش خالص دفاتر ۵٬۰۰۰ در برابر فروش خالص سامانه‌ای ۴٬۷۰۰؛ اختلاف ۳۰۰ نیازمند بررسی و مستندسازی است.',
      'مبنای آموزشی: مواد ۱۴۷ و ۱۴۸ قانون مالیات‌های مستقیم درباره هزینه‌های قابل قبول و بهای تمام‌شده؛ ماده ۲۳۷ درباره مستند و موجه بودن برگ تشخیص.',
      'تذکر: تخصیص سربار، ظرفیت عادی و نحوه برخورد با ضایعات باید بر پایه مدارک واقعی و رویه قابل اتکای مؤدی بررسی شود؛ این محاسبات جایگزین رسیدگی به اسناد نیست.',
    ].join('\\n');
    setState(() {
      manufacturingAuditCaseSolved = correct;
      manufacturingAuditFeedback = correct
        ? 'تحلیل درست است. مصرف مواد، بهای ساخت، موجودی، ضایعات و فروش را جداگانه تطبیق دادی. گزارش ذخیره شد.'
        : 'مراحل بهای ساخت و بهای تمام‌شده را دوباره بررسی کن و همه اسناد را علامت بزن.';
      if (correct) {
        lastAuditReport = report;
        _recordActiveCaseCompletion(report);
      }
    });
    if (correct) await _persistProgress();
  }

  Widget _manufacturingAuditCasePanel() {
    const docs = [
      ('کاردکس مواد اولیه و خریدها', 'موجودی اول ۵۰۰، خرید ۳٬۰۰۰ و موجودی پایان ۷۰۰ میلیون ریال؛ خرید، برگشت، حواله مصرف و شمارش انبار را تطبیق بده.'),
      ('حواله مصرف و گزارش تولید', 'مصرف مواد مستقیم، مقدار تولید، ضریب مصرف استاندارد و ضایعات هر خط تولید را بررسی کن.'),
      ('لیست حقوق و دستمزد', 'دستمزد مستقیم ۸۰۰ میلیون ریال را با حضور و غیاب، کارکرد خطوط، لیست بیمه و تخصیص مراکز هزینه تطبیق بده.'),
      ('دفتر سربار و ظرفیت تولید', 'سربار ۶۰۰ میلیون ریال شامل انرژی، تعمیرات، استهلاک و هزینه‌های کارخانه؛ مبنای جذب و ظرفیت عادی را بررسی کن.'),
      ('کاردکس کالای در جریان ساخت و محصول', 'WIP اول ۳۰۰ و پایان ۵۰۰؛ محصول ساخته‌شده اول ۹۰۰ و پایان ۱٬۱۰۰ میلیون ریال را با رسید انبار و شمارش تطبیق بده.'),
      ('صورتحساب فروش و اسناد ضایعات', 'فروش خالص دفاتر ۵٬۰۰۰ در برابر فروش سامانه‌ای خالص ۴٬۷۰۰؛ برگشت ۱۵۰، ارسال امانی و فروش ضایعات را بررسی کن.'),
    ];
    const materialOptions = [
      'مصرف مواد اولیه = موجودی اول دوره ۵۰۰ + خرید ۳٬۰۰۰ − موجودی پایان دوره ۷۰۰ = ۲٬۸۰۰ میلیون ریال. خرید به‌تنهایی مصرف تولید نیست؛ موجودی اول و پایان دوره و برگشت خرید نیز باید کنترل شود.',
      'مصرف مواد اولیه برابر کل خرید دوره یعنی ۳٬۰۰۰ میلیون ریال است و موجودی اول و پایان دوره اثری ندارد.',
      'مصرف مواد اولیه برابر خرید به‌علاوه موجودی پایان دوره است؛ موجودی اول دوره کسر می‌شود.',
    ];
    const costOptions = [
      'بهای ساخت کالای تکمیل‌شده = کالای در جریان ساخت اول دوره ۳۰۰ + هزینه تولید ۴٬۲۰۰ − کالای در جریان ساخت پایان دوره ۵۰۰ = ۴٬۰۰۰ میلیون ریال. هزینه تولید دوره از مواد مستقیم ۲٬۸۰۰، دستمزد مستقیم ۸۰۰ و سربار ۶۰۰ تشکیل شده است.',
      'بهای ساخت کالای تکمیل‌شده فقط برابر هزینه تولید دوره یعنی ۴٬۲۰۰ میلیون ریال است و WIP اثری ندارد.',
      'WIP پایان دوره به هزینه تولید اضافه و WIP اول دوره از آن کسر می‌شود.',
    ];
    const inventoryOptions = [
      'بهای تمام‌شده کالای فروش‌رفته = موجودی کالای ساخته‌شده اول دوره ۹۰۰ + بهای ساخت کالای تکمیل‌شده ۴٬۰۰۰ − موجودی پایان دوره ۱٬۱۰۰ = ۳٬۸۰۰ میلیون ریال. تولید تکمیل‌شده را با گزارش تولید، رسید انبار محصول و شمارش موجودی تطبیق بده.',
      'بهای تمام‌شده کالای فروش‌رفته برابر بهای ساخت کالای تکمیل‌شده ۴٬۰۰۰ است و موجودی محصول اثری ندارد.',
      'موجودی پایان دوره به بهای تمام‌شده کالای فروش‌رفته اضافه می‌شود.',
    ];
    const scrapOptions = [
      'ضایعات عادی و غیرعادی را از هم تفکیک کن؛ مقدار، علت، نرخ ضایعات استاندارد، فروش ضایعات و وصول وجه باید مستند باشد. ارزش ضایعات را بدون تعیین رویه حسابداری و جلوگیری از دوباره‌شماری، خودکار از بهای ساخت کسر یا به‌عنوان فروش مستقل اضافه نکن.',
      'تمام ضایعات بدون توجه به علت و استاندارد تولید، خودکار هزینه قابل قبول و بدون نیاز به سند است.',
      'هرگونه ضایعات نشانه فروش کتمان‌شده است و باید کل بهای تولید رد شود.',
    ];
    const salesOptions = [
      'فروش خالص دفاتر ۵٬۰۰۰ میلیون ریال است. صورتحساب‌های الکترونیکی ۴٬۸۵۰ و برگشت مستند ۱۵۰، فروش خالص سامانه‌ای ۴٬۷۰۰ را نشان می‌دهد؛ اختلاف ۳۰۰ میلیون ریالی نیازمند تطبیق تاریخ شناسایی، صورتحساب اصلاحی/ابطالی، ارسال امانی، خروج انبار و ثبت دفاتر است و به‌تنهایی اثبات کتمان فروش نیست.',
      'اختلاف ۳۰۰ میلیون ریالی بدون بررسی اسناد، قطعاً فروش کتمان‌شده و مشمول مطالبه مالیات است.',
      'صرف ثبت فروش در دفاتر کافی است و تطبیق صورتحساب‌ها و خروج انبار ضرورتی ندارد.',
    ];
    return Card(
      key: const ValueKey('city-manufacturing-audit-case'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('رسیدگی جامع شرکت تولیدی و صنعتی | پرونده ۱۴۰۵-۰۴۲',
            style: TextStyle(color: gold, fontWeight: FontWeight.w900, fontSize: 15)),
          const Text('از مواد اولیه تا محصول فروش‌رفته را بازسازی کن؛ خرید، مصرف، تولید، موجودی و فروش را یکی فرض نکن.',
            style: TextStyle(fontSize: 11, height: 1.8)),
          const Divider(),
          const Text('شش مدرک پرونده را بررسی کن', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          ...docs.asMap().entries.map((e) => CheckboxListTile(
            key: ValueKey('city-manufacturing-document-${e.key}'),
            value: _isCaseDocumentReviewed(_reviewedManufacturingDocs, e.value.$1),
            onChanged: (v) => _setCaseDocumentReviewed(_reviewedManufacturingDocs, e.value.$1, v),
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(e.value.$1, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
            subtitle: Text(e.value.$2, style: const TextStyle(fontSize: 11, height: 1.5)),
          )),
          const Divider(),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-manufacturing-material'), value: _restoredDecisionValue('city-manufacturing-material', _manufacturingMaterial), isExpanded: true,
            decoration: const InputDecoration(labelText: '۱) محاسبه مصرف مواد اولیه', border: OutlineInputBorder()),
            items: materialOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 6, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _manufacturingMaterial = v); _saveDecisionAnswer('city-manufacturing-material', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-manufacturing-cost'), value: _restoredDecisionValue('city-manufacturing-cost', _manufacturingCost), isExpanded: true,
            decoration: const InputDecoration(labelText: '۲) محاسبه بهای ساخت کالای تکمیل‌شده', border: OutlineInputBorder()),
            items: costOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 6, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _manufacturingCost = v); _saveDecisionAnswer('city-manufacturing-cost', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-manufacturing-inventory'), value: _restoredDecisionValue('city-manufacturing-inventory', _manufacturingInventory), isExpanded: true,
            decoration: const InputDecoration(labelText: '۳) محاسبه بهای تمام‌شده کالای فروش‌رفته', border: OutlineInputBorder()),
            items: inventoryOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 6, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _manufacturingInventory = v); _saveDecisionAnswer('city-manufacturing-inventory', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-manufacturing-scrap'), value: _restoredDecisionValue('city-manufacturing-scrap', _manufacturingScrap), isExpanded: true,
            decoration: const InputDecoration(labelText: '۴) رسیدگی به ضایعات و سربار', border: OutlineInputBorder()),
            items: scrapOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 6, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _manufacturingScrap = v); _saveDecisionAnswer('city-manufacturing-scrap', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-manufacturing-sales'), value: _restoredDecisionValue('city-manufacturing-sales', _manufacturingSales), isExpanded: true,
            decoration: const InputDecoration(labelText: '۵) تطبیق فروش و کشف مغایرت', border: OutlineInputBorder()),
            items: salesOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 6, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _manufacturingSales = v); _saveDecisionAnswer('city-manufacturing-sales', v); },
            ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const ValueKey('city-check-manufacturing-audit-case'),
            onPressed: _checkManufacturingAuditCase,
            icon: const Icon(Icons.fact_check_rounded),
            label: const Text('تحلیل تولید و تنظیم گزارش رسیدگی')),
          if (manufacturingAuditFeedback != null) ...[
            const SizedBox(height: 8),
            Text(manufacturingAuditFeedback!, style: const TextStyle(height: 1.8, fontWeight: FontWeight.w700)),
          ],
          if (manufacturingAuditCaseSolved)
            const Text('گزارش آموزشی در بخش آخرین گزارش ذخیره شد.',
              style: TextStyle(color: gold, fontSize: 11)),
          TextButton(
            onPressed: () => setState(() => manufacturingAuditCaseOpen = false),
            child: const Text('بازگشت به اداره'),
          ),
        ]),
      ),
    );
  }

  void _openImportAuditCase() {
    _markCaseStarted('city-open-import-audit-case');
    setState(() {
      importAuditCaseOpen = true; importAuditCaseSolved = false;
      governmentContractCaseOpen = false; shellCompanyCaseOpen = false;
      vatChainCaseOpen = false; rentalTaxCaseOpen = false;
      contractorTaxCaseOpen = false; payrollAuditCaseOpen = false;
      vatAuditCaseOpen = false; invoiceNetworkCaseOpen = false;
      lossCompanyCaseOpen = false; relatedPartyCaseOpen = false;
      taxCrimeCaseOpen = false; exceptionalReviewOpen = false;
      councilReviewOpen = false; taxBoardCaseOpen = false;
      objectionCaseOpen = false; documentAuditOpen = false;
      complexAuditCaseOpen = false; forensicAuditCaseOpen = false;
      taxAdjustmentCaseOpen = false; practicalCaseOpen = false;
      auditWorksheetOpen = false; auditWorkflowOpen = false; caseOpen = false;
      _reviewedImportAuditDocs.clear();
      _importCustomsBase = null; _importVatCredit = null;
      _importInventory = null; _importSalesMatch = null;
      _importTaxTreatment = null; importAuditFeedback = null; feedback = null;
    });
  }

  Future<void> _checkImportAuditCase() async {
    const customs = 'طبق ماده ۶ قانون مالیات بر ارزش افزوده، مأخذ مالیات و عوارض واردات کالا مجموع ارزش گمرکی موضوع ماده ۱۴ قانون امور گمرکی و حقوق ورودی (حقوق گمرکی و سود بازرگانی) است؛ خود مالیات و عوارض واردات جزء حقوق ورودی محسوب نمی‌شود. در پرونده: ۱۰٬۰۰۰ + ۲٬۰۰۰ = ۱۲٬۰۰۰ میلیون ریال.';
    const credit = 'مالیات و عوارض پرداخت‌شده در گمرک را فقط با پروانه/رسید قطعی پرداخت و اسناد واردات تطبیق بده؛ اعتبار آن در فعالیت مشمول و با رعایت شرایط قانونی و نسبت به فعالیت‌های معاف/مختلط قابل پذیرش است. صرف ثبت سفارش یا اظهارنامه بدون احراز پرداخت، دلیل کافی برای اعتبار پرداخت‌شده نیست.';
    const inventory = 'تعداد و بهای کالای واردشده را با قبض انبار، رسید انبار شرکت، حواله خروج و موجودی پایان دوره تطبیق بده. حقوق ورودی و مخارج مستقیم قابل انتساب به تحصیل کالا در بهای تمام‌شده/موجودی بررسی می‌شود؛ مالیات بر ارزش افزوده قابل اعتبار را با بهای تمام‌شده مخلوط نکن.';
    const sales = 'فروش داخلی را با صورتحساب‌های الکترونیکی، خروج انبار، برگشت از فروش، دریافت‌های بانکی و دفاتر تطبیق بده. اختلاف مقدار یا مبلغ ابتدا مغایرت رسیدگی است؛ فروش پنهان یا کتمان درآمد فقط پس از بررسی زمان شناسایی، برگشت، انتقال بین انبارها و اسناد مثبته قابل نتیجه‌گیری است.';
    const treatment = 'سه موضوع مستقل است: حقوق ورودی و ارزش گمرکی برای مأخذ واردات؛ مالیات و عوارض پرداختی در گمرک برای اعتبار مالیاتی با رعایت شرایط؛ و درآمد/هزینه و بهای تمام‌شده در مالیات عملکرد. نرخ مالیات و عوارض را از سند معتبر همان تاریخ و نوع کالا استخراج کن و نرخ ثابت فرضی به همه کالاها تعمیم نده.';
    final correct = _reviewedImportAuditDocs.length == 6 &&
      _importCustomsBase == customs && _importVatCredit == credit &&
      _importInventory == inventory && _importSalesMatch == sales &&
      _importTaxTreatment == treatment;
    final report = [
      'گزارش آموزشی رسیدگی واردات و فروش داخلی | پرونده ۱۴۰۵-۰۴۱',
      'واردکننده: شرکت بازرگانی آریا؛ دوره فرضی: ۱۴۰۵؛ کالا: قطعات صنعتی.',
      'ارزش گمرکی فرضی ۱۰٬۰۰۰ میلیون ریال؛ حقوق ورودی ۲٬۰۰۰ میلیون ریال؛ مأخذ واردات طبق ماده ۶ برابر ۱۲٬۰۰۰ میلیون ریال است.',
      'رسید گمرکی فرضی مالیات و عوارض پرداخت‌شده: ۱٬۲۰۰ میلیون ریال؛ مبلغ صرفاً داده آموزشی است و نرخ قانونی از آن استنتاج نمی‌شود.',
      'کنترل اعتبار: پروانه گمرکی، رسید پرداخت، هویت واردکننده، مصرف در فعالیت مشمول و شرایط قانونی اعتبار؛ نسبت فعالیت معاف/مختلط جداگانه بررسی شود.',
      'کنترل موجودی: تعداد و بهای کالای ترخیص‌شده با رسید انبار، حواله خروج، موجودی پایان دوره و فروش داخلی تطبیق داده شود.',
      'کنترل فروش: صورتحساب الکترونیکی، برگشت از فروش، دریافت بانکی، خروج انبار و دفاتر با هم تطبیق داده شوند؛ مغایرت به‌تنهایی اثبات کتمان درآمد نیست.',
      'تفکیک آثار: حقوق ورودی و مخارج مستقیم در بهای تمام‌شده؛ مالیات و عوارض قابل اعتبار در اعتبار مالیاتی؛ فروش و هزینه واقعی در مالیات عملکرد، با رعایت ضوابط هر بخش.',
      'مبنای آموزشی: ماده ۶ و مواد مربوط به اعتبار مالیاتی قانون مالیات بر ارزش افزوده مصوب ۱۴۰۰؛ ماده ۱۴ قانون امور گمرکی؛ قانون پایانه‌های فروشگاهی و سامانه مؤدیان.',
      'تذکر: مبالغ پرونده فرضی‌اند؛ نرخ و معافیت هر کالا باید بر اساس تاریخ، ردیف تعرفه و حکم قانونی معتبر احراز شود.',
    ].join('\n');
    setState(() {
      importAuditCaseSolved = correct;
      importAuditFeedback = correct
        ? 'درست است. مأخذ گمرکی، اعتبار مالیاتی، موجودی و فروش داخلی را تفکیک کردی. گزارش ذخیره شد.'
        : 'اسناد را کامل بررسی کن؛ مأخذ واردات با اعتبار مالیاتی و بهای تمام‌شده یکی نیست.';
      if (correct) {
        lastAuditReport = report;
        _recordActiveCaseCompletion(report);
      }
    });
    if (correct) await _persistProgress();
  }

  Widget _importAuditCasePanel() {
    const docs = [
      ('ثبت سفارش و پروفرما', 'کد تعرفه، شرح کالا، فروشنده خارجی، ارز، تعداد و شرایط معامله را استخراج کن.'),
      ('اظهارنامه و پروانه گمرکی', 'ارزش گمرکی ۱۰٬۰۰۰ و حقوق ورودی ۲٬۰۰۰ میلیون ریال؛ مأخذ قانونی را محاسبه و با پروانه تطبیق بده.'),
      ('رسید پرداخت مالیات و عوارض گمرکی', 'رسید پرداخت فرضی ۱٬۲۰۰ میلیون ریال را با شناسه واردکننده، پروانه و تاریخ ترخیص تطبیق بده.'),
      ('قبض انبار و اسناد ترخیص', 'تعداد کالای ترخیص‌شده، رسید انبار شرکت، هزینه حمل و بیمه و موجودی را کنترل کن.'),
      ('صورتحساب فروش و حواله خروج', 'فروش داخلی، خروج کالا، برگشت از فروش و مانده موجودی را با هم تطبیق بده.'),
      ('دفاتر و گردش بانکی', 'پرداخت به فروشنده خارجی، کارگزار گمرکی، دریافت از خریداران و ثبت بهای تمام‌شده را بررسی کن.'),
    ];
    const customsOptions = [
      'طبق ماده ۶ قانون مالیات بر ارزش افزوده، مأخذ مالیات و عوارض واردات کالا مجموع ارزش گمرکی موضوع ماده ۱۴ قانون امور گمرکی و حقوق ورودی (حقوق گمرکی و سود بازرگانی) است؛ خود مالیات و عوارض واردات جزء حقوق ورودی محسوب نمی‌شود. در پرونده: ۱۰٬۰۰۰ + ۲٬۰۰۰ = ۱۲٬۰۰۰ میلیون ریال.',
      'مأخذ واردات فقط مبلغ پرداختی به فروشنده خارجی است و حقوق ورودی در آن وارد نمی‌شود.',
      'مأخذ واردات، ارزش گمرکی به‌علاوه حقوق ورودی و سپس مالیات بر ارزش افزوده واردات است.',
    ];
    const creditOptions = [
      'مالیات و عوارض پرداخت‌شده در گمرک را فقط با پروانه/رسید قطعی پرداخت و اسناد واردات تطبیق بده؛ اعتبار آن در فعالیت مشمول و با رعایت شرایط قانونی و نسبت به فعالیت‌های معاف/مختلط قابل پذیرش است. صرف ثبت سفارش یا اظهارنامه بدون احراز پرداخت، دلیل کافی برای اعتبار پرداخت‌شده نیست.',
      'صرف ثبت سفارش، بدون ترخیص و پرداخت مالیات و عوارض، اعتبار قطعی ایجاد می‌کند.',
      'مالیات پرداخت‌شده در گمرک در هیچ شرایطی اعتبار مالیاتی واردکننده نیست.',
    ];
    const inventoryOptions = [
      'تعداد و بهای کالای واردشده را با قبض انبار، رسید انبار شرکت، حواله خروج و موجودی پایان دوره تطبیق بده. حقوق ورودی و مخارج مستقیم قابل انتساب به تحصیل کالا در بهای تمام‌شده/موجودی بررسی می‌شود؛ مالیات بر ارزش افزوده قابل اعتبار را با بهای تمام‌شده مخلوط نکن.',
      'کل مالیات بر ارزش افزوده قابل اعتبار را بدون بررسی، جزو بهای تمام‌شده موجودی ثبت کن.',
      'پس از صدور پروانه گمرکی، کنترل تعداد و موجودی کالا ضرورتی ندارد.',
    ];
    const salesOptions = [
      'فروش داخلی را با صورتحساب‌های الکترونیکی، خروج انبار، برگشت از فروش، دریافت‌های بانکی و دفاتر تطبیق بده. اختلاف مقدار یا مبلغ ابتدا مغایرت رسیدگی است؛ فروش پنهان یا کتمان درآمد فقط پس از بررسی زمان شناسایی، برگشت، انتقال بین انبارها و اسناد مثبته قابل نتیجه‌گیری است.',
      'هر اختلاف بین واردات و فروش ثبت‌شده، بدون بررسی موجودی و برگشت، کتمان درآمد قطعی است.',
      'فروش داخلی کالای وارداتی نیازی به صورتحساب یا ثبت در دفاتر ندارد.',
    ];
    const treatmentOptions = [
      'سه موضوع مستقل است: حقوق ورودی و ارزش گمرکی برای مأخذ واردات؛ مالیات و عوارض پرداختی در گمرک برای اعتبار مالیاتی با رعایت شرایط؛ و درآمد/هزینه و بهای تمام‌شده در مالیات عملکرد. نرخ مالیات و عوارض را از سند معتبر همان تاریخ و نوع کالا استخراج کن و نرخ ثابت فرضی به همه کالاها تعمیم نده.',
      'حقوق ورودی، مالیات ارزش افزوده و مالیات عملکرد همگی یک نوع مالیات هستند و در یک حساب ثبت می‌شوند.',
      'نرخ و معافیت یک کالا را می‌توان بدون توجه به ردیف تعرفه و تاریخ به همه واردات تعمیم داد.',
    ];
    return Card(
      key: const ValueKey('city-import-audit-case'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('رسیدگی واردات، گمرک و اعتبار مالیاتی | پرونده ۱۴۰۵-۰۴۱',
            style: TextStyle(color: gold, fontWeight: FontWeight.w900, fontSize: 15)),
          const Text('از ثبت سفارش تا فروش داخلی را بررسی کن؛ مأخذ گمرکی، اعتبار مالیاتی و بهای تمام‌شده را از هم جدا نگه دار.',
            style: TextStyle(fontSize: 11, height: 1.8)),
          const Divider(),
          const Text('شش مدرک پرونده را بررسی کن', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          ...docs.asMap().entries.map((e) => CheckboxListTile(
            key: ValueKey('city-import-audit-document-${e.key}'),
            value: _isCaseDocumentReviewed(_reviewedImportAuditDocs, e.value.$1),
            onChanged: (v) => _setCaseDocumentReviewed(_reviewedImportAuditDocs, e.value.$1, v),
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(e.value.$1, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
            subtitle: Text(e.value.$2, style: const TextStyle(fontSize: 11, height: 1.5)),
          )),
          const Divider(),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-import-customs-base'), value: _restoredDecisionValue('city-import-customs-base', _importCustomsBase), isExpanded: true,
            decoration: const InputDecoration(labelText: '۱) مأخذ مالیات و عوارض واردات', border: OutlineInputBorder()),
            items: customsOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 6, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _importCustomsBase = v); _saveDecisionAnswer('city-import-customs-base', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-import-credit'), value: _restoredDecisionValue('city-import-credit', _importVatCredit), isExpanded: true,
            decoration: const InputDecoration(labelText: '۲) احراز اعتبار مالیاتی واردات', border: OutlineInputBorder()),
            items: creditOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 6, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _importVatCredit = v); _saveDecisionAnswer('city-import-credit', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-import-inventory'), value: _restoredDecisionValue('city-import-inventory', _importInventory), isExpanded: true,
            decoration: const InputDecoration(labelText: '۳) کنترل موجودی و بهای تمام‌شده', border: OutlineInputBorder()),
            items: inventoryOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 6, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _importInventory = v); _saveDecisionAnswer('city-import-inventory', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-import-sales-match'), value: _restoredDecisionValue('city-import-sales-match', _importSalesMatch), isExpanded: true,
            decoration: const InputDecoration(labelText: '۴) تطبیق فروش داخلی', border: OutlineInputBorder()),
            items: salesOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 6, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _importSalesMatch = v); _saveDecisionAnswer('city-import-sales-match', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-import-tax-treatment'), value: _restoredDecisionValue('city-import-tax-treatment', _importTaxTreatment), isExpanded: true,
            decoration: const InputDecoration(labelText: '۵) تفکیک آثار مالیاتی', border: OutlineInputBorder()),
            items: treatmentOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 6, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _importTaxTreatment = v); _saveDecisionAnswer('city-import-tax-treatment', v); },
            ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const ValueKey('city-check-import-audit-case'),
            onPressed: _checkImportAuditCase,
            icon: const Icon(Icons.fact_check_rounded),
            label: const Text('تحلیل اسناد واردات و تنظیم گزارش')),
          if (importAuditFeedback != null) ...[
            const SizedBox(height: 8),
            Text(importAuditFeedback!, style: const TextStyle(height: 1.8, fontWeight: FontWeight.w700)),
          ],
          if (importAuditCaseSolved)
            const Text('گزارش آموزشی در بخش آخرین گزارش ذخیره شد.',
              style: TextStyle(color: gold, fontSize: 11)),
          TextButton(
            onPressed: () => setState(() => importAuditCaseOpen = false),
            child: const Text('بازگشت به اداره'),
          ),
        ]),
      ),
    );
  }

  void _openGovernmentContractCase() {
    _markCaseStarted('city-open-government-contract-case');
    setState(() {
      governmentContractCaseOpen = true;
      governmentContractCaseSolved = false;
      shellCompanyCaseOpen = false; shellCompanyCaseSolved = false;
      vatChainCaseOpen = false; rentalTaxCaseOpen = false;
      contractorTaxCaseOpen = false; payrollAuditCaseOpen = false;
      vatAuditCaseOpen = false; invoiceNetworkCaseOpen = false;
      lossCompanyCaseOpen = false; relatedPartyCaseOpen = false;
      taxCrimeCaseOpen = false; exceptionalReviewOpen = false;
      councilReviewOpen = false; taxBoardCaseOpen = false;
      objectionCaseOpen = false; documentAuditOpen = false;
      complexAuditCaseOpen = false; forensicAuditCaseOpen = false;
      taxAdjustmentCaseOpen = false; practicalCaseOpen = false;
      auditWorksheetOpen = false; auditWorkflowOpen = false; caseOpen = false;
      _reviewedGovernmentContractDocs.clear();
      _governmentVatTiming = null; _governmentEmployerDuty = null;
      _governmentPaymentReconcile = null; _governmentCredit = null;
      _governmentTaxTreatment = null;
      governmentContractFeedback = null; feedback = null;
    });
  }

  Future<void> _checkGovernmentContractCase() async {
    const timing = 'در قرارداد پیمانکاری غیرنقدی، تاریخ تعلق مالیات و عوارض فروش اصولاً تاریخ صدور صورتحساب است؛ اما با رعایت تبصره ۱ ماده ۴، پرداخت مالیات فروش متناسب با ثمن دریافتی/مبلغ پرداختی کارفرما تا زمان پرداخت قابل تأخیر است. برای بخش پرداخت‌نشده، جریمه تأخیر تا زمان پرداخت مالیات فروش توسط خریدار/کارفرما اعمال نمی‌شود.';
    const employer = 'کارفرمای دولتی مشمول ماده ۵ قانون مدیریت خدمات کشوری یا ماده ۲۹ قانون برنامه ششم باید اصل قرارداد پیمانکاری و همه پرداخت‌ها را در سامانه مؤدیان ثبت کند و همزمان با هر پرداخت، مالیات و عوارض متناسب را به پیمانکار بپردازد. اگر از پرداخت مالیات و عوارض خودداری کند، پس از مهلت قانونی اصل و جرایم از کارفرما وصول و اصل مالیات به حساب پیمانکار منظور می‌شود.';
    const reconcile = 'صورت‌وضعیت تأییدشده، صورتحساب الکترونیکی، مبلغ ناخالص کارکرد، پیش‌پرداخت مستهلک‌شده، کسور قراردادی و مبلغ خالص پرداختی باید ردیف‌به‌ردیف تطبیق داده شوند. سپرده حسن انجام کار و کسور تضمینی را از مبلغ کارکرد و مالیات مندرج در صورتحساب جدا ثبت کن؛ صرف نگهداری سپرده به‌تنهایی صورتحساب یا مالیات متعلق را باطل نمی‌کند.';
    const credit = 'اعتبار مالیاتی خرید کارفرما بابت معامله غیرنقدی تا زمان پرداخت مالیات و عوارض فروش به پیمانکار منظور نمی‌شود. مبلغ اعتبار باید با پرداخت واقعی مالیات و عوارض متناظر و اسناد صورتحساب/پرداخت تطبیق داده شود؛ از ثبت اعتبار زودهنگام برای بخش پرداخت‌نشده خودداری کن.';
    const tax = 'مالیات عملکرد شرکت پیمانکار را جدا از مالیات و عوارض ارزش افزوده بررسی کن: درآمد و هزینه واقعی، صورت‌وضعیت‌های تأییدشده، درآمد تحقق‌یافته، پیش‌دریافت‌ها، کسور و دفاتر را تطبیق بده. صرف عنوان پیمانکاری مجوز کسر ۵٪ بر مبنای ماده ۱۰۴ سابق نیست؛ ماده ۱۰۴ حذف شده و هیچ نرخ یا کسور تکلیفی دیگری بدون احراز حکم خاص و ماهیت پرداخت اعمال نمی‌شود.';
    final correct = _reviewedGovernmentContractDocs.length == 6 &&
      _governmentVatTiming == timing && _governmentEmployerDuty == employer &&
      _governmentPaymentReconcile == reconcile && _governmentCredit == credit &&
      _governmentTaxTreatment == tax;
    final report = [
      'گزارش آموزشی رسیدگی قرارداد پیمانکاری دولتی | پرونده ۱۴۰۵-۰۴۰',
      'کارفرما: دستگاه اجرایی دولتی؛ پیمانکار: شرکت سازه‌گستر؛ مبلغ قرارداد فرضی: ۲۴٬۰۰۰ میلیون ریال.',
      'صورت‌وضعیت‌های تأییدشده مرحله‌ای باید با صورتحساب الکترونیکی، صورت‌جلسه تحویل، پرداخت بانکی و دفاتر دو طرف تطبیق داده شوند.',
      'مالیات و عوارض فروش قرارداد غیرنقدی: تاریخ تعلق اصولاً تاریخ صدور صورتحساب؛ امکان تأخیر پرداخت متناسب تا زمان دریافت ثمن/پرداخت کارفرما طبق تبصره ۱ ماده ۴ قانون مالیات بر ارزش افزوده.',
      'تکلیف کارفرمای دولتی: ثبت قرارداد و هر پرداخت در سامانه مؤدیان و پرداخت همزمان مالیات و عوارض متناسب با هر پرداخت طبق تبصره ۳ ماده ۴.',
      'اعتبار مالیاتی کارفرما بابت معامله غیرنقدی تا زمان پرداخت مالیات و عوارض فروش به پیمانکار منظور نمی‌شود.',
      'کنترل کسور: پیش‌پرداخت مستهلک‌شده، سپرده حسن انجام کار، کسور تضمینی، جرایم قراردادی و مبلغ خالص پرداختی باید جداگانه با صورت‌وضعیت و قرارداد تطبیق داده شوند؛ نرخ قراردادی را به عنوان نرخ مالیاتی تلقی نکن.',
      'مالیات عملکرد پیمانکار از ارزش افزوده و تکالیف ثبت/پرداخت کارفرما تفکیک می‌شود. ماده ۱۰۴ سابق مبنای کسر عمومی ۵٪ نیست.',
      'مبنای آموزشی: قانون مالیات بر ارزش افزوده مصوب ۱۴۰۰، ماده ۴ و تبصره‌های ۱ تا ۳؛ قانون مالیات‌های مستقیم و مقررات مربوط به اشخاص حقوقی؛ قانون پایانه‌های فروشگاهی و سامانه مؤدیان.',
      'تذکر: مبالغ و شرایط قراردادی تمرینی‌اند؛ هیچ نرخ ارزش افزوده یا کسور تکلیفی خارج از سند و حکم قانونی فرض نشده است.',
    ].join('\n');
    setState(() {
      governmentContractCaseSolved = correct;
      governmentContractFeedback = correct
        ? 'تحلیل درست است. تعلق، پرداخت، اعتبار مالیاتی و کسور قراردادی را تفکیک کردی. گزارش ذخیره شد.'
        : 'اسناد را دوباره تطبیق بده؛ تاریخ تعلق، زمان پرداخت و زمان ایجاد اعتبار سه موضوع جدا هستند.';
      if (correct) {
        lastAuditReport = report;
        _recordActiveCaseCompletion(report);
      }
    });
    if (correct) await _persistProgress();
  }

  Widget _governmentContractCasePanel() {
    const docs = [
      ('قرارداد اصلی و الحاقیه‌ها', 'مبلغ پایه ۲۴٬۰۰۰ میلیون ریال؛ شرایط پیش‌پرداخت، سپرده حسن انجام کار، کسور و برنامه پرداخت را استخراج کن.'),
      ('صورت‌وضعیت‌های مرحله‌ای', 'صورت‌وضعیت‌های تأییدشده و تاریخ تأیید کارفرما را با پیشرفت فیزیکی و مبلغ تجمعی تطبیق بده.'),
      ('صورتحساب‌های الکترونیکی', 'شماره مالیاتی، تاریخ صدور، مبلغ کارکرد و مالیات و عوارض مندرج را با صورت‌وضعیت متناظر تطبیق بده.'),
      ('دفتر ثبت قرارداد و پرداخت کارفرما', 'ثبت اصل قرارداد و هر پرداخت در سامانه مؤدیان و پرداخت همزمان مالیات و عوارض متناسب را کنترل کن.'),
      ('گردش بانکی و صورت‌حساب پیمانکار', 'مبلغ ناخالص، مالیات و عوارض، استهلاک پیش‌پرداخت، سپرده و مبلغ خالص واریزی را تطبیق بده.'),
      ('دفاتر و حساب سپرده‌ها/کسور', 'مانده پیش‌پرداخت، سپرده حسن انجام کار، کسور تضمینی و درآمد/هزینه ثبت‌شده در دفاتر هر دو طرف را بررسی کن.'),
    ];
    const timingOptions = [
      'در قرارداد پیمانکاری غیرنقدی، تاریخ تعلق مالیات و عوارض فروش اصولاً تاریخ صدور صورتحساب است؛ اما با رعایت تبصره ۱ ماده ۴، پرداخت مالیات فروش متناسب با ثمن دریافتی/مبلغ پرداختی کارفرما تا زمان پرداخت قابل تأخیر است. برای بخش پرداخت‌نشده، جریمه تأخیر تا زمان پرداخت مالیات فروش توسط خریدار/کارفرما اعمال نمی‌شود.',
      'مالیات و عوارض فقط در تاریخ تسویه کامل قرارداد تعلق می‌گیرد و تاریخ صدور صورتحساب هیچ اثری ندارد.',
      'کل مالیات و عوارض همه صورت‌وضعیت‌ها باید پیش از دریافت هرگونه وجه و بدون توجه به حکم قرارداد غیرنقدی پرداخت شود.',
    ];
    const employerOptions = [
      'کارفرمای دولتی مشمول ماده ۵ قانون مدیریت خدمات کشوری یا ماده ۲۹ قانون برنامه ششم باید اصل قرارداد پیمانکاری و همه پرداخت‌ها را در سامانه مؤدیان ثبت کند و همزمان با هر پرداخت، مالیات و عوارض متناسب را به پیمانکار بپردازد. اگر از پرداخت مالیات و عوارض خودداری کند، پس از مهلت قانونی اصل و جرایم از کارفرما وصول و اصل مالیات به حساب پیمانکار منظور می‌شود.',
      'کارفرمای دولتی فقط قرارداد اولیه را ثبت می‌کند و ثبت پرداخت‌های بعدی اختیاری است.',
      'کارفرما می‌تواند مالیات و عوارض متناظر را از پرداخت پیمانکار حذف کند و مسئولیتی ندارد.',
    ];
    const reconcileOptions = [
      'صورت‌وضعیت تأییدشده، صورتحساب الکترونیکی، مبلغ ناخالص کارکرد، پیش‌پرداخت مستهلک‌شده، کسور قراردادی و مبلغ خالص پرداختی باید ردیف‌به‌ردیف تطبیق داده شوند. سپرده حسن انجام کار و کسور تضمینی را از مبلغ کارکرد و مالیات مندرج در صورتحساب جدا ثبت کن؛ صرف نگهداری سپرده به‌تنهایی صورتحساب یا مالیات متعلق را باطل نمی‌کند.',
      'هر مبلغ کسرشده بابت سپرده یا تضمین، خودبه‌خود از مبلغ کارکرد و مالیات فروش حذف می‌شود.',
      'فقط مبلغ خالص واریزی به حساب پیمانکار ملاک است و صورت‌وضعیت و صورتحساب نیازی به تطبیق ندارند.',
    ];
    const creditOptions = [
      'اعتبار مالیاتی خرید کارفرما بابت معامله غیرنقدی تا زمان پرداخت مالیات و عوارض فروش به پیمانکار منظور نمی‌شود. مبلغ اعتبار باید با پرداخت واقعی مالیات و عوارض متناظر و اسناد صورتحساب/پرداخت تطبیق داده شود؛ از ثبت اعتبار زودهنگام برای بخش پرداخت‌نشده خودداری کن.',
      'کارفرما از تاریخ دریافت صورتحساب، حتی پیش از پرداخت مالیات و عوارض به پیمانکار، کل اعتبار را قطعی منظور می‌کند.',
      'اعتبار مالیاتی خرید در قراردادهای پیمانکاری دولتی هیچ‌گاه قابل استفاده نیست.',
    ];
    const taxOptions = [
      'مالیات عملکرد شرکت پیمانکار را جدا از مالیات و عوارض ارزش افزوده بررسی کن: درآمد و هزینه واقعی، صورت‌وضعیت‌های تأییدشده، درآمد تحقق‌یافته، پیش‌دریافت‌ها، کسور و دفاتر را تطبیق بده. صرف عنوان پیمانکاری مجوز کسر ۵٪ بر مبنای ماده ۱۰۴ سابق نیست؛ ماده ۱۰۴ حذف شده و هیچ نرخ یا کسور تکلیفی دیگری بدون احراز حکم خاص و ماهیت پرداخت اعمال نمی‌شود.',
      'از هر پرداخت به شرکت پیمانکار، بدون توجه به مقررات و تاریخ، ۵٪ طبق ماده ۱۰۴ سابق کسر کن.',
      'مالیات ارزش افزوده و مالیات عملکرد یک مالیات هستند و باید در یک رقم واحد رسیدگی شوند.',
    ];
    return Card(
      key: const ValueKey('city-government-contract-case'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('رسیدگی جامع قرارداد پیمانکاری دولتی | پرونده ۱۴۰۵-۰۴۰',
            style: TextStyle(color: gold, fontWeight: FontWeight.w900, fontSize: 15)),
          const Text('قرارداد، صورت‌وضعیت، صورتحساب، پرداخت، سپرده و اعتبار مالیاتی را در یک پرونده چندمرحله‌ای تطبیق بده.',
            style: TextStyle(fontSize: 11, height: 1.8)),
          const Divider(),
          const Text('شش مدرک پرونده را بررسی کن', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          ...docs.asMap().entries.map((e) => CheckboxListTile(
            key: ValueKey('city-government-contract-document-${e.key}'),
            value: _isCaseDocumentReviewed(_reviewedGovernmentContractDocs, e.value.$1),
            onChanged: (v) => _setCaseDocumentReviewed(_reviewedGovernmentContractDocs, e.value.$1, v),
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(e.value.$1, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
            subtitle: Text(e.value.$2, style: const TextStyle(fontSize: 11, height: 1.5)),
          )),
          const Divider(),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-government-contract-timing'), value: _restoredDecisionValue('city-government-contract-timing', _governmentVatTiming), isExpanded: true,
            decoration: const InputDecoration(labelText: '۱) زمان تعلق و پرداخت مالیات و عوارض', border: OutlineInputBorder()),
            items: timingOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 6, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _governmentVatTiming = v); _saveDecisionAnswer('city-government-contract-timing', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-government-contract-employer'), value: _restoredDecisionValue('city-government-contract-employer', _governmentEmployerDuty), isExpanded: true,
            decoration: const InputDecoration(labelText: '۲) تکلیف کارفرمای دولتی', border: OutlineInputBorder()),
            items: employerOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 6, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _governmentEmployerDuty = v); _saveDecisionAnswer('city-government-contract-employer', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-government-contract-reconcile'), value: _restoredDecisionValue('city-government-contract-reconcile', _governmentPaymentReconcile), isExpanded: true,
            decoration: const InputDecoration(labelText: '۳) تطبیق کارکرد، کسور و پرداخت', border: OutlineInputBorder()),
            items: reconcileOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 6, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _governmentPaymentReconcile = v); _saveDecisionAnswer('city-government-contract-reconcile', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-government-contract-credit'), value: _restoredDecisionValue('city-government-contract-credit', _governmentCredit), isExpanded: true,
            decoration: const InputDecoration(labelText: '۴) زمان شناسایی اعتبار مالیاتی کارفرما', border: OutlineInputBorder()),
            items: creditOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 6, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _governmentCredit = v); _saveDecisionAnswer('city-government-contract-credit', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-government-contract-tax'), value: _restoredDecisionValue('city-government-contract-tax', _governmentTaxTreatment), isExpanded: true,
            decoration: const InputDecoration(labelText: '۵) تفکیک مالیات عملکرد و ارزش افزوده', border: OutlineInputBorder()),
            items: taxOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 6, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _governmentTaxTreatment = v); _saveDecisionAnswer('city-government-contract-tax', v); },
            ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const ValueKey('city-check-government-contract-case'),
            onPressed: _checkGovernmentContractCase,
            icon: const Icon(Icons.account_balance_rounded),
            label: const Text('تطبیق قرارداد و تنظیم گزارش رسیدگی')),
          if (governmentContractFeedback != null) ...[
            const SizedBox(height: 8),
            Text(governmentContractFeedback!, style: const TextStyle(height: 1.8, fontWeight: FontWeight.w700)),
          ],
          if (governmentContractCaseSolved)
            const Text('گزارش آموزشی در بخش آخرین گزارش ذخیره شد.',
              style: TextStyle(color: gold, fontSize: 11)),
          TextButton(
            onPressed: () => setState(() => governmentContractCaseOpen = false),
            child: const Text('بازگشت به اداره'),
          ),
        ]),
      ),
    );
  }

  void _openVatChainCase() {
    _markCaseStarted('city-open-vat-chain-case');
    setState(() {
      vatChainCaseOpen = true; vatChainCaseSolved = false;
      rentalTaxCaseOpen = false; contractorTaxCaseOpen = false;
      payrollAuditCaseOpen = false; vatAuditCaseOpen = false;
      invoiceNetworkCaseOpen = false; lossCompanyCaseOpen = false;
      relatedPartyCaseOpen = false; taxCrimeCaseOpen = false;
      exceptionalReviewOpen = false; councilReviewOpen = false;
      taxBoardCaseOpen = false; objectionCaseOpen = false;
      documentAuditOpen = false; complexAuditCaseOpen = false;
      forensicAuditCaseOpen = false; taxAdjustmentCaseOpen = false;
      practicalCaseOpen = false; auditWorksheetOpen = false;
      auditWorkflowOpen = false; caseOpen = false;
      _reviewedVatChainDocs.clear();
      _vatCreditDecision = null; _vatReturnDecision = null;
      _vatVoidDecision = null; _vatNetDecision = null;
      vatChainFeedback = null; feedback = null;
    });
  }

  Future<void> _checkVatChainCase() async {
    const credit = 'اعتبار ۱٬۲۰۰ میلیون ریالی فقط برای صورتحساب الکترونیکی نوع اول صادرشده توسط فروشنده دارای شرایط لازم و با تأیید خریدار مؤدی قابل پذیرش است؛ نوع صورتحساب و وضعیت کارپوشه و تأیید خریدار باید احراز شود.';
    const returned = 'برای کاهش بخشی از کالا، فروشنده باید صورتحساب برگشت از فروش با ارجاع به شماره منحصر‌به‌فرد مالیاتی صورتحساب مرجع صادر کند و مقدار کالا در آن از صورتحساب مرجع کمتر باشد. در برگشت تمام اقلام، صورتحساب ابطالی لازم است.';
    const voided = 'ابطال صورتحساب در موارد مقرر از جمله تغییر اطلاعات خریدار، برگشت تمام اقلام یا احراز عدم تحقق معامله با اسناد مثبته توسط فروشنده انجام می‌شود؛ صورتحساب ابطالی قابل اصلاح نیست. رد خریدار به‌تنهایی جایگزین ابطال فروشنده نیست.';
    const net = 'مالیات و عوارض خروجی پس از برگشت مستند ۲۰۰ میلیون ریالی برابر ۲٬۲۰۰ میلیون ریال است. پس از کسر اعتبار خرید قابل قبول ۱٬۲۰۰ میلیون ریالی، مانده این محاسبه ۱٬۰۰۰ میلیون ریال خواهد بود؛ مشروط به احراز تمام شرایط اعتبار و نبود تعدیلات دیگر.';
    final correct = _reviewedVatChainDocs.length == 6 &&
      _vatCreditDecision == credit && _vatReturnDecision == returned &&
      _vatVoidDecision == voided && _vatNetDecision == net;
    final report = [
      'گزارش آموزشی رسیدگی زنجیره معاملات VAT | پرونده ۱۴۰۵-۰۳۸',
      'فروشنده: شرکت تولیدی آریا؛ خریدار: شرکت پخش پارس؛ دوره: یک دوره مالیاتی فرضی.',
      'مالیات و عوارض خروجی اولیه ۲٬۴۰۰ میلیون ریال؛ برگشت بخشی از کالا با سند ارجاعی معتبر ۲۰۰ میلیون ریال؛ خروجی تعدیل‌شده ۲٬۲۰۰ میلیون ریال.',
      'خرید اول: صورتحساب الکترونیکی نوع اول، فروشنده دارای شرایط لازم و تأیید خریدار؛ مالیات خرید ۱٬۲۰۰ میلیون ریال، در فرض احراز سایر شرایط اعتبار قابل قبول.',
      'خرید دوم: صورتحساب فاقد شرایط اعتبار در این سناریو؛ مبلغ آن در اعتبار قابل کسر منظور نشده است.',
      'خالص محاسبه آموزشی: ۲٬۲۰۰ - ۱٬۲۰۰ = ۱٬۰۰۰ میلیون ریال، پیش از سایر تعدیلات و با فرض احراز اعتبار.',
      'کنترل‌ها: شماره مالیاتی و صورتحساب مرجع، نوع و الگو، وضعیت کارپوشه فروشنده و خریدار، تأیید/رد، برگشت مقدار کالا، صورتحساب ابطالی و انطباق دفاتر و گردش وجوه.',
      'مبنای آموزشی: قانون مالیات بر ارزش افزوده مصوب ۱۴۰۰، قانون پایانه‌های فروشگاهی و سامانه مؤدیان، قانون تسهیل تکالیف مؤدیان و پرسش‌های متداول رسمی همراه قانون.',
      'تذکر: این پرونده نرخ مالیات بر ارزش افزوده را مفروض نمی‌گیرد و صرفاً ارقام مالیات مندرج در صورتحساب‌ها را بررسی می‌کند. اعتبار مالیاتی منوط به احراز شرایط قانونی و مقررات دوره مربوط است.',
    ].join('\n');
    setState(() {
      vatChainCaseSolved = correct;
      vatChainFeedback = correct
        ? 'درست است. اعتبار خرید، صورتحساب ارجاعی و ابطال را تفکیک کردی. گزارش رسیدگی ذخیره شد.'
        : 'اسناد را کامل بررسی کن؛ اعتبار خرید را بدون احراز نوع صورتحساب و تأیید خریدار نپذیر و برگشت/ابطال را طبق قواعد ارجاعی تشخیص بده.';
      if (correct) {
        lastAuditReport = report;
        _recordActiveCaseCompletion(report);
      }
    });
    if (correct) await _persistProgress();
  }

  Widget _vatChainCasePanel() {
    const docs = [
      ('صورتحساب فروش اصلی', 'صورتحساب نوع اول با مالیات و عوارض خروجی ۲٬۴۰۰ میلیون ریال؛ شماره مالیاتی مرجع باید ثبت و ردیابی شود.'),
      ('صورتحساب خرید نوع اول', 'مالیات خرید ۱٬۲۰۰ میلیون ریال؛ وضعیت فروشنده و کارپوشه و تأیید خریدار مؤدی را کنترل کن.'),
      ('صورتحساب خرید فاقد شرایط اعتبار', 'برای این خرید، شرایط لازم اعتبار در سناریو احراز نشده است؛ آن را خودکار قابل کسر فرض نکن.'),
      ('اسناد برگشت بخشی از کالا', 'بخشی از اقلام برگشت شده و مالیات و عوارض متناظر ۲۰۰ میلیون ریال است؛ مقدار و شماره مرجع کنترل شود.'),
      ('درخواست تغییر مشخصات خریدار', 'اطلاعات خریدار در صورتحساب ارجاعی قابل اصلاح نیست؛ در موارد مقرر باید صورتحساب مرجع ابطال و صورتحساب جدید صادر شود.'),
      ('کارپوشه و دفاتر دو طرف', 'وضعیت تأیید یا رد، ثبت صورتحساب ارجاعی، فروش و خرید در دفاتر و گردش بانکی را تطبیق بده.'),
    ];
    const creditOptions = [
      'اعتبار ۱٬۲۰۰ میلیون ریالی فقط برای صورتحساب الکترونیکی نوع اول صادرشده توسط فروشنده دارای شرایط لازم و با تأیید خریدار مؤدی قابل پذیرش است؛ نوع صورتحساب و وضعیت کارپوشه و تأیید خریدار باید احراز شود.',
      'هر مبلغ مالیات مندرج در هر رسید یا صورتحسابی بدون بررسی نوع صورتحساب و وضعیت طرفین اعتبار است.',
      'صورتحساب نوع دوم در همه شرایط و بدون احراز هویت فروشنده و وضعیت خریدار اعتبار کامل ایجاد می‌کند.',
    ];
    const returnOptions = [
      'برای کاهش بخشی از کالا، فروشنده باید صورتحساب برگشت از فروش با ارجاع به شماره منحصر‌به‌فرد مالیاتی صورتحساب مرجع صادر کند و مقدار کالا در آن از صورتحساب مرجع کمتر باشد. در برگشت تمام اقلام، صورتحساب ابطالی لازم است.',
      'خریدار به‌تنهایی صورتحساب اصلی را از دفاتر حذف می‌کند و نیازی به صورتحساب ارجاعی نیست.',
      'برای برگشت بخشی از کالا باید صورتحساب اصلی را بدون ارجاع و با مبلغ صفر دوباره صادر کرد.',
    ];
    const voidOptions = [
      'ابطال صورتحساب در موارد مقرر از جمله تغییر اطلاعات خریدار، برگشت تمام اقلام یا احراز عدم تحقق معامله با اسناد مثبته توسط فروشنده انجام می‌شود؛ صورتحساب ابطالی قابل اصلاح نیست. رد خریدار به‌تنهایی جایگزین ابطال فروشنده نیست.',
      'رد صورتحساب توسط خریدار به‌تنهایی آن را برای فروشنده باطل می‌کند.',
      'صورتحساب ابطالی را می‌توان با صدور صورتحساب اصلاحی دیگری اصلاح کرد.',
    ];
    const netOptions = [
      'مالیات و عوارض خروجی پس از برگشت مستند ۲۰۰ میلیون ریالی برابر ۲٬۲۰۰ میلیون ریال است. پس از کسر اعتبار خرید قابل قبول ۱٬۲۰۰ میلیون ریالی، مانده این محاسبه ۱٬۰۰۰ میلیون ریال خواهد بود؛ مشروط به احراز تمام شرایط اعتبار و نبود تعدیلات دیگر.',
      'مانده مالیات ۱٬۲۰۰ میلیون ریال است؛ چون برگشت از فروش در مالیات خروجی اثری ندارد.',
      'مانده مالیات ۲٬۴۰۰ میلیون ریال است؛ زیرا اعتبار خرید و برگشت از فروش هر دو نادیده گرفته می‌شوند.',
    ];
    return Card(
      key: const ValueKey('city-vat-chain-case'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('رسیدگی زنجیره معاملات و اعتبار VAT | پرونده ۱۴۰۵-۰۳۸',
            style: TextStyle(color: gold, fontWeight: FontWeight.w900, fontSize: 15)),
          const Text('اعتبار مالیاتی را راستی‌آزمایی کن؛ صورتحساب‌های اصلی، اصلاحی، برگشت از فروش و ابطالی را از هم تفکیک کن.',
            style: TextStyle(fontSize: 11, height: 1.8)),
          const Divider(),
          const Text('شش مدرک پرونده را بررسی کن', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          ...docs.asMap().entries.map((e) => CheckboxListTile(
            key: ValueKey('city-vat-chain-document-${e.key}'),
            value: _isCaseDocumentReviewed(_reviewedVatChainDocs, e.value.$1),
            onChanged: (v) => _setCaseDocumentReviewed(_reviewedVatChainDocs, e.value.$1, v),
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(e.value.$1, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
            subtitle: Text(e.value.$2, style: const TextStyle(fontSize: 11, height: 1.5)),
          )),
          const Divider(),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-vat-chain-credit'), value: _restoredDecisionValue('city-vat-chain-credit', _vatCreditDecision), isExpanded: true,
            decoration: const InputDecoration(labelText: '۱) اعتبار خرید قابل قبول', border: OutlineInputBorder()),
            items: creditOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 6, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _vatCreditDecision = v); _saveDecisionAnswer('city-vat-chain-credit', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-vat-chain-return'), value: _restoredDecisionValue('city-vat-chain-return', _vatReturnDecision), isExpanded: true,
            decoration: const InputDecoration(labelText: '۲) برگشت بخشی از کالا', border: OutlineInputBorder()),
            items: returnOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 6, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _vatReturnDecision = v); _saveDecisionAnswer('city-vat-chain-return', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-vat-chain-void'), value: _restoredDecisionValue('city-vat-chain-void', _vatVoidDecision), isExpanded: true,
            decoration: const InputDecoration(labelText: '۳) ابطال و رد صورتحساب', border: OutlineInputBorder()),
            items: voidOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 6, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _vatVoidDecision = v); _saveDecisionAnswer('city-vat-chain-void', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-vat-chain-net'), value: _restoredDecisionValue('city-vat-chain-net', _vatNetDecision), isExpanded: true,
            decoration: const InputDecoration(labelText: '۴) محاسبه مانده دوره', border: OutlineInputBorder()),
            items: netOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 6, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _vatNetDecision = v); _saveDecisionAnswer('city-vat-chain-net', v); },
            ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const ValueKey('city-check-vat-chain-case'),
            onPressed: _checkVatChainCase,
            icon: const Icon(Icons.receipt_long_rounded),
            label: const Text('رسیدگی اعتبار و محاسبه مانده VAT')),
          if (vatChainFeedback != null) ...[
            const SizedBox(height: 8),
            Text(vatChainFeedback!, style: const TextStyle(height: 1.8, fontWeight: FontWeight.w700)),
          ],
          if (vatChainCaseSolved)
            const Text('گزارش آموزشی در بخش آخرین گزارش ذخیره شد.',
              style: TextStyle(color: gold, fontSize: 11)),
          TextButton(
            onPressed: () => setState(() => vatChainCaseOpen = false),
            child: const Text('بازگشت به اداره'),
          ),
        ]),
      ),
    );
  }

  void _openRentalTaxCase() {
    _markCaseStarted('city-open-rental-tax-case');
    setState(() {
      rentalTaxCaseOpen = true; rentalTaxCaseSolved = false;
      contractorTaxCaseOpen = false; payrollAuditCaseOpen = false;
      vatAuditCaseOpen = false; invoiceNetworkCaseOpen = false;
      lossCompanyCaseOpen = false; relatedPartyCaseOpen = false;
      taxCrimeCaseOpen = false; exceptionalReviewOpen = false;
      councilReviewOpen = false; taxBoardCaseOpen = false;
      objectionCaseOpen = false; documentAuditOpen = false;
      complexAuditCaseOpen = false; forensicAuditCaseOpen = false;
      taxAdjustmentCaseOpen = false; practicalCaseOpen = false;
      auditWorksheetOpen = false; auditWorkflowOpen = false; caseOpen = false;
      _reviewedRentalDocuments.clear();
      _rentalBase = null; _rentalTax = null; _rentalDuty = null;
      _rentalConclusion = null; rentalTaxFeedback = null; feedback = null;
    });
  }

  Future<void> _checkRentalTaxCase() async {
    const base = 'اجاره نقدی سالانه ۲۴٬۰۰۰ میلیون ریال است؛ با کسر ۲۵٪ موضوع ماده ۵۳، درآمد مشمول مالیات اجاره ۱۸٬۰۰۰ میلیون ریال خواهد بود. این کسر قانونی جایگزین رسیدگی به واقعی بودن قرارداد و مبلغ اجاره نیست.';
    const tax = 'موجر شخص حقوقی ایرانی است؛ با فرض نبود معافیت یا نرخ خاص، مالیات عملکرد اجاره با نرخ ۲۵٪ ماده ۱۰۵ برابر ۴٬۵۰۰ میلیون ریال در سال است (۱۸٬۰۰۰ × ۲۵٪).';
    const duty = 'مستأجر شخص حقوقی مشمول تبصره ۹ ماده ۵۳ است؛ باید مالیات موضوع فصل اجاره را از اجاره‌بهای پرداختی کسر کند، تا پایان ماه بعد به اداره امور مالیاتی محل وقوع ملک بپردازد و رسید را به موجر تحویل دهد. در فرض اجاره یکنواخت و موجر حقوقی، مبلغ محاسباتی ماهانه ۳۷۵ میلیون ریال است.';
    const conclusion = 'اجاره ماهانه ۲٬۰۰۰ میلیون ریال؛ کسر قانونی ۲۵٪؛ درآمد مشمول ماهانه ۱٬۵۰۰ میلیون ریال؛ مالیات ماهانه با نرخ ۲۵٪ برای موجر حقوقی ۳۷۵ میلیون ریال. جمع سالانه ۴٬۵۰۰ میلیون ریال. پرداخت و ارائه رسید در مهلت تبصره ۹ ماده ۵۳ تا پایان ماه بعد کنترل شود.';
    final correct = _reviewedRentalDocuments.length == 6 &&
      _rentalBase == base && _rentalTax == tax &&
      _rentalDuty == duty && _rentalConclusion == conclusion;
    final report = [
      'گزارش آموزشی رسیدگی مالیات اجاره املاک | پرونده ۱۴۰۵-۰۳۷',
      'موجر: شرکت آریا؛ مستأجر: شرکت توسعه پارس؛ ملک اداری در ایران.',
      'اجاره ماهانه ۲٬۰۰۰ میلیون ریال؛ اجاره نقدی سالانه ۲۴٬۰۰۰ میلیون ریال.',
      'درآمد مشمول مالیات اجاره طبق ماده ۵۳: ۲۴٬۰۰۰ × ۷۵٪ = ۱۸٬۰۰۰ میلیون ریال.',
      'مالیات فرضی موجر حقوقی طبق ماده ۱۰۵ با نرخ ۲۵٪: ۱۸٬۰۰۰ × ۲۵٪ = ۴٬۵۰۰ میلیون ریال در سال.',
      'تکلیف مستأجر حقوقی طبق تبصره ۹ ماده ۵۳: کسر مالیات موضوع فصل از مال‌الاجاره پرداختی، پرداخت تا پایان ماه بعد به اداره امور مالیاتی محل وقوع ملک و تحویل رسید به موجر.',
      'با فرض اجاره یکنواخت و موجر حقوقی و نبود معافیت/نرخ خاص: مالیات ماهانه ۳۷۵ میلیون ریال؛ اجاره خالص پرداختی پس از کسر مالیات ۱٬۶۲۵ میلیون ریال.',
      'کنترل‌ها: اصالت قرارداد و تمدیدیه‌ها، مبلغ پرداخت واقعی، گردش بانکی، ثبت هزینه اجاره، محل وقوع ملک، هویت و وضعیت مالیاتی موجر، اسناد کسر و رسید پرداخت.',
      'مبنای حقوقی: مواد ۵۲، ۵۳، ۵۴ و ۱۰۵ قانون مالیات‌های مستقیم و تبصره ۹ ماده ۵۳.',
      'تذکر: این سناریو برای موجر شخص حقوقی ایرانی و اجاره نقدی یکنواخت طراحی شده است؛ برای موجر حقیقی، املاک دارای معافیت یا تخفیف و اجاره غیرنقدی، محاسبه و نرخ باید جداگانه بررسی شود.',
    ].join('\n');
    setState(() {
      rentalTaxCaseSolved = correct;
      rentalTaxFeedback = correct
        ? 'درست است. پایه مشمول، نرخ موجر حقوقی و تکلیف کسر و پرداخت مستأجر را درست تشخیص دادی. گزارش ذخیره شد.'
        : 'ابتدا ۲۵٪ ماده ۵۳ را از کل اجاره کسر کن؛ سپس نرخ موجر حقوقی و تکلیف مستقل مستأجر طبق تبصره ۹ را بررسی کن.';
      if (correct) {
        lastAuditReport = report;
        _recordActiveCaseCompletion(report);
      }
    });
    if (correct) await _persistProgress();
  }

  Widget _rentalTaxCasePanel() {
    const docs = [
      ('قرارداد اجاره ملک اداری', 'اجاره ماهانه ۲٬۰۰۰ میلیون ریال؛ موجر شرکت آریا و مستأجر شرکت توسعه پارس است.'),
      ('الحاقیه و تمدید قرارداد', 'مدت قرارداد دوازده ماه است؛ تغییر مبلغ یا توافق جانبی را کنترل کن.'),
      ('گردش بانکی پرداخت اجاره', 'پرداخت ماهانه ۲٬۰۰۰ میلیون ریال؛ با ثبت حسابداری و رسید موجر تطبیق بده.'),
      ('روزنامه و دفتر کل هزینه اجاره', 'هزینه اجاره ثبت‌شده با قرارداد و پرداخت بانکی تطبیق داده شود؛ مالیات کسرشده نباید دوباره هزینه اجاره تلقی شود.'),
      ('مدارک هویتی و وضعیت موجر', 'موجر شخص حقوقی ایرانی است؛ نرخ عمومی ماده ۱۰۵ در این تمرین و نبود معافیت فرض شده است.'),
      ('رسیدهای مالیات اجاره و تحویل به موجر', 'کنترل کن مالیات هر ماه تا پایان ماه بعد پرداخت و رسید آن به موجر تحویل شده باشد.'),
    ];
    final baseOptions = [
      'اجاره نقدی سالانه ۲۴٬۰۰۰ میلیون ریال است؛ با کسر ۲۵٪ موضوع ماده ۵۳، درآمد مشمول مالیات اجاره ۱۸٬۰۰۰ میلیون ریال خواهد بود. این کسر قانونی جایگزین رسیدگی به واقعی بودن قرارداد و مبلغ اجاره نیست.',
      'تمام ۲۴٬۰۰۰ میلیون ریال بدون هیچ کسر قانونی درآمد مشمول مالیات است.',
      'فقط ۲۵٪ اجاره‌بها درآمد مشمول مالیات است.',
    ];
    const taxOptions = [
      'موجر شخص حقوقی ایرانی است؛ با فرض نبود معافیت یا نرخ خاص، مالیات عملکرد اجاره با نرخ ۲۵٪ ماده ۱۰۵ برابر ۴٬۵۰۰ میلیون ریال در سال است (۱۸٬۰۰۰ × ۲۵٪).',
      'مالیات موجر حقوقی با نرخ ماده ۱۳۱ اشخاص حقیقی محاسبه می‌شود.',
      'نرخ ۲۵٪ روی کل اجاره ناخالص ۲۴٬۰۰۰ میلیون ریال اعمال می‌شود و مالیات ۶٬۰۰۰ میلیون ریال است.',
    ];
    final dutyOptions = [
      'مستأجر شخص حقوقی مشمول تبصره ۹ ماده ۵۳ است؛ باید مالیات موضوع فصل اجاره را از اجاره‌بهای پرداختی کسر کند، تا پایان ماه بعد به اداره امور مالیاتی محل وقوع ملک بپردازد و رسید را به موجر تحویل دهد. در فرض اجاره یکنواخت و موجر حقوقی، مبلغ محاسباتی ماهانه ۳۷۵ میلیون ریال است.',
      'مستأجر حقوقی هیچ تکلیف کسر و پرداختی ندارد و موجر فقط در پایان سال مالیات را می‌پردازد.',
      'مستأجر باید ۲۵٪ کل اجاره ناخالص را بدون کسر قانونی ماده ۵۳ بپردازد.',
    ];
    final conclusions = [
      'اجاره ماهانه ۲٬۰۰۰ میلیون ریال؛ کسر قانونی ۲۵٪؛ درآمد مشمول ماهانه ۱٬۵۰۰ میلیون ریال؛ مالیات ماهانه با نرخ ۲۵٪ برای موجر حقوقی ۳۷۵ میلیون ریال. جمع سالانه ۴٬۵۰۰ میلیون ریال. پرداخت و ارائه رسید در مهلت تبصره ۹ ماده ۵۳ تا پایان ماه بعد کنترل شود.',
      'مالیات ماهانه ۵۰۰ میلیون ریال است و رسید به موجر ضرورتی ندارد.',
      'مالیات سالانه ۶٬۰۰۰ میلیون ریال است و مستأجر می‌تواند آن را در پایان سال پرداخت کند.',
    ];
    return Card(
      key: const ValueKey('city-rental-tax-case'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('رسیدگی مالیات اجاره املاک | پرونده ۱۴۰۵-۰۳۷',
            style: TextStyle(color: gold, fontWeight: FontWeight.w900, fontSize: 15)),
          const Text('موجر و مستأجر هر دو شخص حقوقی‌اند؛ درآمد مشمول اجاره و تکلیف کسر مالیات مستأجر را محاسبه کن.',
            style: TextStyle(fontSize: 11, height: 1.8)),
          const Divider(),
          const Text('شش مدرک پرونده را بررسی کن', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          ...docs.asMap().entries.map((e) => CheckboxListTile(
            key: ValueKey('city-rental-document-${e.key}'),
            value: _isCaseDocumentReviewed(_reviewedRentalDocuments, e.value.$1),
            onChanged: (v) => _setCaseDocumentReviewed(_reviewedRentalDocuments, e.value.$1, v),
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(e.value.$1, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
            subtitle: Text(e.value.$2, style: const TextStyle(fontSize: 11, height: 1.5)),
          )),
          const Divider(),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-rental-base'), value: _restoredDecisionValue('city-rental-base', _rentalBase), isExpanded: true,
            decoration: const InputDecoration(labelText: '۱) تعیین درآمد مشمول اجاره', border: OutlineInputBorder()),
            items: baseOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _rentalBase = v); _saveDecisionAnswer('city-rental-base', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-rental-tax'), value: _restoredDecisionValue('city-rental-tax', _rentalTax), isExpanded: true,
            decoration: const InputDecoration(labelText: '۲) نرخ و مالیات موجر حقوقی', border: OutlineInputBorder()),
            items: taxOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _rentalTax = v); _saveDecisionAnswer('city-rental-tax', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-rental-duty'), value: _restoredDecisionValue('city-rental-duty', _rentalDuty), isExpanded: true,
            decoration: const InputDecoration(labelText: '۳) تکلیف مستأجر حقوقی', border: OutlineInputBorder()),
            items: dutyOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 6, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _rentalDuty = v); _saveDecisionAnswer('city-rental-duty', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-rental-conclusion'), value: _restoredDecisionValue('city-rental-conclusion', _rentalConclusion), isExpanded: true,
            decoration: const InputDecoration(labelText: '۴) جمع‌بندی محاسبه و کنترل', border: OutlineInputBorder()),
            items: conclusions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 6, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _rentalConclusion = v); _saveDecisionAnswer('city-rental-conclusion', v); },
            ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const ValueKey('city-check-rental-tax-case'),
            onPressed: _checkRentalTaxCase,
            icon: const Icon(Icons.home_work_rounded),
            label: const Text('محاسبه مالیات اجاره و تنظیم گزارش')),
          if (rentalTaxFeedback != null) ...[
            const SizedBox(height: 8),
            Text(rentalTaxFeedback!, style: const TextStyle(height: 1.8, fontWeight: FontWeight.w700)),
          ],
          if (rentalTaxCaseSolved)
            const Text('گزارش آموزشی در بخش آخرین گزارش ذخیره شد.',
              style: TextStyle(color: gold, fontSize: 11)),
          TextButton(
            onPressed: () => setState(() => rentalTaxCaseOpen = false),
            child: const Text('بازگشت به اداره'),
          ),
        ]),
      ),
    );
  }

  void _openContractorTaxCase() {
    _markCaseStarted('city-open-contractor-tax-case');
    setState(() {
      contractorTaxCaseOpen = true; contractorTaxCaseSolved = false;
      payrollAuditCaseOpen = false; vatAuditCaseOpen = false;
      invoiceNetworkCaseOpen = false; lossCompanyCaseOpen = false;
      relatedPartyCaseOpen = false; taxCrimeCaseOpen = false;
      exceptionalReviewOpen = false; councilReviewOpen = false;
      taxBoardCaseOpen = false; objectionCaseOpen = false;
      documentAuditOpen = false; complexAuditCaseOpen = false;
      forensicAuditCaseOpen = false; taxAdjustmentCaseOpen = false;
      practicalCaseOpen = false; auditWorksheetOpen = false;
      auditWorkflowOpen = false; caseOpen = false;
      _reviewedContractorDocuments.clear();
      _contractorClassification = null; _contractorWithholding = null;
      _contractorCompliance = null; contractorTaxFeedback = null; feedback = null;
    });
  }

  Future<void> _checkContractorTaxCase() async {
    const classification = 'قرارداد ۱۲٬۰۰۰ میلیون ریالی با شرکت پیمانکار: ماده ۱۰۴ و تبصره‌های آن به موجب بند ۲۵ اصلاحیه ۱۳۹۴ حذف شده است؛ بنابراین صرف عنوان پیمانکاری، مجوز کسر علی‌الحساب عمومی ۵٪ طبق ماده ۱۰۴ سابق نیست. درآمد شرکت پیمانکار تابع مقررات مالیات اشخاص حقوقی از جمله ماده ۱۰۵ است.';
    const withholding = 'حق‌الزحمه ۱٬۰۰۰ میلیون ریالی شخص حقیقی، در این سناریو با احراز ماهیت درآمد حقوق و پرداخت از سوی شخصی غیر از پرداخت‌کننده اصلی حقوق، مشمول تبصره ۱ ماده ۸۶ است: با فرض نبود معافیت قابل اعمال به‌جز معافیت ماده ۸۴ که در این حکم قابل استفاده نیست، مالیات مقطوع ۱۰٪ برابر ۱۰۰ میلیون ریال است. این حکم را نباید به هر قرارداد با شخص حقیقی بدون احراز ماهیت پرداخت تعمیم داد.';
    const compliance = 'برای شرکت پیمانکار: قرارداد، صورت‌وضعیت تأییدشده، صورت‌حساب، تحویل کار، پرداخت‌ها و ثبت درآمد/هزینه را تطبیق بده و مالیات عملکرد را در چارچوب مواد ۱۰۵ و ۱۱۰ بررسی کن؛ کسر ۵٪ بر مبنای ماده ۱۰۴ سابق را مطالبه نکن. مالیات بر ارزش افزوده را مستقل از مالیات عملکرد بررسی کن: مأخذ و زمان تعلق را با ماده ۵ و نرخ را با ماده ۷ و مقررات دوره مربوط تطبیق بده؛ معافیت فقط با احراز انطباق خدمت با ماده ۹ اعمال می‌شود و صرف عنوان پیمانکاری معافیت ایجاد نمی‌کند. برای پرداخت شخص حقیقی در این سناریو، چون ماهیت پرداخت درآمد حقوق موضوع قانون مالیات‌های مستقیم فرض شده، خدمت مشمول جزء ۴ بند «ب» ماده ۹ قانون ارزش افزوده از مالیات و عوارض معاف است؛ این معافیت را به کل قرارداد شرکت تعمیم نده. در قرارداد شرکت تأمین نیروی انسانی نیز فقط بخش حقوق و دستمزد، با تأیید میزان آن توسط سازمان بیمه‌گر، طبق تبصره همان جزء معاف است. برای حق‌الزحمه شخص حقیقی: هنگام پرداخت کسر، فهرست مشخصات و مبلغ را تهیه و مالیات را حداکثر تا پایان ماه بعد پرداخت کن؛ در صورت عدم کسر/پرداخت، مسئولیت پرداخت و جرایم طبق تبصره ۱ ماده ۸۶ متوجه پرداخت‌کننده است.';
    final correct = _reviewedContractorDocuments.length == 6 &&
      _contractorClassification == classification &&
      _contractorWithholding == withholding &&
      _contractorCompliance == compliance;
    final report = [
      'گزارش آموزشی رسیدگی پرداخت‌های پیمانکاری و تکلیفی | پرونده ۱۴۰۵-۰۳۶',
      'قرارداد شرکت پیمانکار: ۱۲٬۰۰۰ میلیون ریال؛ ماده ۱۰۴ و تبصره‌های آن به موجب بند ۲۵ اصلاحیه قانون مالیات‌های مستقیم مصوب ۱۳۹۴ حذف شده است؛ کسر عمومی ۵٪ بر اساس ماده حذف‌شده مبنای قانونی جاری ندارد.',
      'پرداخت به شخص حقیقی: ۱٬۰۰۰ میلیون ریال؛ با فرض احراز ماهیت درآمد حقوق و شمول تبصره ۱ ماده ۸۶، مالیات مقطوع ۱۰٪ = ۱۰۰ میلیون ریال.',
      'مهلت کسر و ایصال/ارسال فهرست در حکم تبصره ۱ ماده ۸۶ حداکثر تا پایان ماه بعد از پرداخت است.',
      'مبنای رسیدگی شرکت پیمانکار: مواد ۱۰۵ و ۱۱۰؛ کنترل اسناد قرارداد، صورت‌وضعیت، صورت‌حساب، تحویل، پرداخت و دفاتر.',
      'ارزش افزوده مستقل از مالیات عملکرد بررسی می‌شود؛ مأخذ و نرخ تابع مواد ۵ و ۷ و مقررات دوره است. معافیت جزء ۴ بند «ب» ماده ۹ فقط برای خدمتی است که مابه‌ازای آن به‌صورت حقوق و دستمزد پرداخت و مشمول مالیات بر درآمد حقوق باشد؛ در شرکت‌های تأمین نیروی انسانی نیز معافیت بخش حقوق و دستمزد منوط به تأیید سازمان بیمه‌گر است.',
      'تذکر: صرف نام پیمانکاری یا حقیقی بودن طرف قرارداد به تنهایی برای تعیین تکلیف مالیاتی کافی نیست؛ ماهیت واقعی پرداخت، نوع شخص و حکم قانونی قابل اعمال باید احراز شود.',
    ].join('\n');
    setState(() {
      contractorTaxCaseSolved = correct;
      contractorTaxFeedback = correct
        ? 'تحلیل درست است. ماده ۱۰۴ سابق را از حکم فعلی تبصره ۱ ماده ۸۶ تفکیک کردی. گزارش ذخیره شد.'
        : 'به تاریخچه ماده ۱۰۴ دقت کن: حذف شده است. تبصره ۱ ماده ۸۶ نیز فقط با احراز شرایط و ماهیت پرداخت اعمال می‌شود.';
      if (correct) {
        lastAuditReport = report;
        _recordActiveCaseCompletion(report);
      }
    });
    if (correct) await _persistProgress();
  }

  Widget _contractorTaxCasePanel() {
    const docs = [
      ('قرارداد پیمانکاری با شرکت سازه‌گستر', 'مبلغ قرارداد ۱۲٬۰۰۰ میلیون ریال؛ طرف قرارداد شخص حقوقی ایرانی است.'),
      ('صورت‌وضعیت‌های تأییدشده', 'صورت‌وضعیت‌های مرحله‌ای و تأیید کارفرما، پیشرفت و مبلغ کار را نشان می‌دهد.'),
      ('صورت‌حساب و اسناد تحویل', 'صورت‌حساب صادره و صورت‌جلسه تحویل کار را با قرارداد و دفاتر تطبیق بده.'),
      ('گردش پرداخت به شرکت پیمانکار', 'پرداخت‌های مرحله‌ای ۱۲٬۰۰۰ میلیون ریالی؛ واحد مالی به اشتباه ۵٪ از ماده ۱۰۴ سابق را پیشنهاد کرده است.'),
      ('قرارداد خدمات تخصصی با شخص حقیقی', 'پرداخت مستقل ۱٬۰۰۰ میلیون ریالی؛ در این سناریو ماهیت خدمت، درآمد حقوق موضوع تبصره ۱ ماده ۸۶ فرض شده است.'),
      ('رسید کسر و فهرست پرداخت به شخص حقیقی', 'بررسی کن ۱۰۰ میلیون ریال مالیات مقطوع کسر و تا پایان ماه بعد فهرست و وجه ارسال شده باشد.'),
    ];
    const classificationOptions = [
      'قرارداد ۱۲٬۰۰۰ میلیون ریالی با شرکت پیمانکار: ماده ۱۰۴ و تبصره‌های آن به موجب بند ۲۵ اصلاحیه ۱۳۹۴ حذف شده است؛ بنابراین صرف عنوان پیمانکاری، مجوز کسر علی‌الحساب عمومی ۵٪ طبق ماده ۱۰۴ سابق نیست. درآمد شرکت پیمانکار تابع مقررات مالیات اشخاص حقوقی از جمله ماده ۱۰۵ است.',
      'از هر پرداخت پیمانکاری به شرکت، بدون توجه به تاریخ قرارداد، ۵٪ طبق ماده ۱۰۴ باید کسر شود.',
      'شرکت پیمانکار از مالیات عملکرد معاف است چون کارفرما مالیات را از صورت‌وضعیت کسر می‌کند.',
    ];
    const withholdingOptions = [
      'حق‌الزحمه ۱٬۰۰۰ میلیون ریالی شخص حقیقی، در این سناریو با احراز ماهیت درآمد حقوق و پرداخت از سوی شخصی غیر از پرداخت‌کننده اصلی حقوق، مشمول تبصره ۱ ماده ۸۶ است: با فرض نبود معافیت قابل اعمال به‌جز معافیت ماده ۸۴ که در این حکم قابل استفاده نیست، مالیات مقطوع ۱۰٪ برابر ۱۰۰ میلیون ریال است. این حکم را نباید به هر قرارداد با شخص حقیقی بدون احراز ماهیت پرداخت تعمیم داد.',
      'هر پرداخت به هر شخص حقیقی، بدون بررسی ماهیت، مشمول مالیات مقطوع ۵٪ ماده ۱۰۴ است.',
      'پرداخت مستقل به شخص حقیقی همیشه از معافیت ماده ۸۴ استفاده می‌کند و مالیات آن صفر است.',
    ];
    const complianceOptions = [
      'برای شرکت پیمانکار: قرارداد، صورت‌وضعیت تأییدشده، صورت‌حساب، تحویل کار، پرداخت‌ها و ثبت درآمد/هزینه را تطبیق بده و مالیات عملکرد را در چارچوب مواد ۱۰۵ و ۱۱۰ بررسی کن؛ کسر ۵٪ بر مبنای ماده ۱۰۴ سابق را مطالبه نکن. مالیات بر ارزش افزوده را مستقل از مالیات عملکرد بررسی کن: مأخذ و زمان تعلق را با ماده ۵ و نرخ را با ماده ۷ و مقررات دوره مربوط تطبیق بده؛ معافیت فقط با احراز انطباق خدمت با ماده ۹ اعمال می‌شود و صرف عنوان پیمانکاری معافیت ایجاد نمی‌کند. برای پرداخت شخص حقیقی در این سناریو، چون ماهیت پرداخت درآمد حقوق موضوع قانون مالیات‌های مستقیم فرض شده، خدمت مشمول جزء ۴ بند «ب» ماده ۹ قانون ارزش افزوده از مالیات و عوارض معاف است؛ این معافیت را به کل قرارداد شرکت تعمیم نده. در قرارداد شرکت تأمین نیروی انسانی نیز فقط بخش حقوق و دستمزد، با تأیید میزان آن توسط سازمان بیمه‌گر، طبق تبصره همان جزء معاف است. برای حق‌الزحمه شخص حقیقی: هنگام پرداخت کسر، فهرست مشخصات و مبلغ را تهیه و مالیات را حداکثر تا پایان ماه بعد پرداخت کن؛ در صورت عدم کسر/پرداخت، مسئولیت پرداخت و جرایم طبق تبصره ۱ ماده ۸۶ متوجه پرداخت‌کننده است.',
      'فقط صورت‌وضعیت نهایی را بررسی کن و برای همه پرداخت‌ها ۵٪ کسر کن.',
      'مالیات شخص حقیقی را در پایان سال و بدون ارائه فهرست پرداخت کن.',
    ];
    return Card(
      key: const ValueKey('city-contractor-tax-case'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('رسیدگی مالیات تکلیفی و پیمانکاری | پرونده ۱۴۰۵-۰۳۶',
            style: TextStyle(color: gold, fontWeight: FontWeight.w900, fontSize: 15)),
          const Text('دو پرداخت با ماهیت متفاوت؛ تشخیص بده کدام حکم کسر مالیات دارد و چرا ماده ۱۰۴ سابق قابل استناد نیست.',
            style: TextStyle(fontSize: 11, height: 1.8)),
          const Divider(),
          const Text('شش مدرک پرونده را بررسی کن', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          ...docs.asMap().entries.map((e) => CheckboxListTile(
            key: ValueKey('city-contractor-document-${e.key}'),
            value: _isCaseDocumentReviewed(_reviewedContractorDocuments, e.value.$1),
            onChanged: (v) => _setCaseDocumentReviewed(_reviewedContractorDocuments, e.value.$1, v),
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(e.value.$1, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
            subtitle: Text(e.value.$2, style: const TextStyle(fontSize: 11, height: 1.5)),
          )),
          const Divider(),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-contractor-classification'), value: _restoredDecisionValue('city-contractor-classification', _contractorClassification), isExpanded: true,
            decoration: const InputDecoration(labelText: '۱) تشخیص حکم قرارداد شرکت پیمانکار', border: OutlineInputBorder()),
            items: classificationOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 6, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _contractorClassification = v); _saveDecisionAnswer('city-contractor-classification', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-contractor-withholding'), value: _restoredDecisionValue('city-contractor-withholding', _contractorWithholding), isExpanded: true,
            decoration: const InputDecoration(labelText: '۲) مالیات پرداخت به شخص حقیقی', border: OutlineInputBorder()),
            items: withholdingOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 6, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _contractorWithholding = v); _saveDecisionAnswer('city-contractor-withholding', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-contractor-compliance'), value: _restoredDecisionValue('city-contractor-compliance', _contractorCompliance), isExpanded: true,
            decoration: const InputDecoration(labelText: '۳) اقدام و کنترل اسناد', border: OutlineInputBorder()),
            items: complianceOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 7, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _contractorCompliance = v); _saveDecisionAnswer('city-contractor-compliance', v); },
            ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const ValueKey('city-check-contractor-tax-case'),
            onPressed: _checkContractorTaxCase,
            icon: const Icon(Icons.gavel_rounded),
            label: const Text('بررسی تکالیف و تنظیم گزارش')),
          if (contractorTaxFeedback != null) ...[
            const SizedBox(height: 8),
            Text(contractorTaxFeedback!, style: const TextStyle(height: 1.8, fontWeight: FontWeight.w700)),
          ],
          if (contractorTaxCaseSolved)
            const Text('گزارش آموزشی در بخش آخرین گزارش ذخیره شد.',
              style: TextStyle(color: gold, fontSize: 11)),
          TextButton(
            onPressed: () => setState(() => contractorTaxCaseOpen = false),
            child: const Text('بازگشت به اداره'),
          ),
        ]),
      ),
    );
  }

  void _openPayrollAuditCase() {
    _markCaseStarted('city-open-payroll-audit-case');
    setState(() {
      payrollAuditCaseOpen = true; payrollAuditCaseSolved = false;
      vatAuditCaseOpen = false; invoiceNetworkCaseOpen = false;
      lossCompanyCaseOpen = false; relatedPartyCaseOpen = false;
      taxCrimeCaseOpen = false; exceptionalReviewOpen = false;
      councilReviewOpen = false; taxBoardCaseOpen = false;
      objectionCaseOpen = false; documentAuditOpen = false;
      complexAuditCaseOpen = false; forensicAuditCaseOpen = false;
      taxAdjustmentCaseOpen = false; practicalCaseOpen = false;
      auditWorksheetOpen = false; auditWorkflowOpen = false; caseOpen = false;
      _reviewedPayrollDocuments.clear();
      _payrollBase = null; _payrollTax = null; _payrollDuty = null;
      _payrollConclusion = null; _payrollExemptions = null; _payrollOtherExemptions = null; _payrollEmployerCosts = null; _payrollReconciliation = null; _payrollPaymentTracing = null; _payrollNumericReconciliation = null; _payrollRelatedAccounts = null; _payrollBankReconciliation = null; _payrollAffiliateGateway = null; payrollAuditFeedback = null; feedback = null;
    });
  }

  Future<void> _checkPayrollAuditCase() async {
    const base = 'حقوق و مزایای نقدی سالانه ۶٬۳۰۰ + پاداش ۹۰۰ - معافیت عیدی بند ۱۰ ماده ۹۱ به مبلغ ۳۰۰ = ۶٬۹۰۰؛ ارزش سالانه مسکن مبله ۱٬۵۷۵ و خودروی اختصاصی بدون راننده ۳۱۵ طبق تبصره ماده ۸۳، جمعاً ۱٬۸۹۰؛ معافیت مزایای غیرنقدی بند ۱۳ ماده ۹۱ برابر دو دوازدهم سقف ماده ۸۴ یعنی ۶۰۰؛ پایه نهایی قبل از معافیت ماده ۸۴ برابر ۸٬۱۹۰ میلیون ریال.';
    const tax = 'فرض آموزشی معافیت سالانه ماده ۸۴ برابر ۳٬۶۰۰ میلیون ریال است؛ پس از کسر آن از پایه ۸٬۱۹۰، مبلغ مشمول ۴٬۵۹۰ میلیون ریال و در محدوده تا هفت برابر معافیت با نرخ ۱۰٪، مالیات ۴۵۹ میلیون ریال است. نرخ ۲۰٪ فقط نسبت به مازاد بر هفت برابر سقف معافیت اعمال می‌شود.';
    const duty = 'کارفرمای اصلی ۴۵۹ میلیون ریال را هنگام پرداخت/تخصیص کسر و تا پایان ماه بعد همراه فهرست حقوق ارسال می‌کند. پرداخت‌کننده مستقل بابت حق‌الزحمه ۱٬۰۰۰ میلیون ریالی، با رعایت معافیت‌های قانونی مربوط به حقوق به‌جز معافیت ماده ۸۴، ۱۰٪ یعنی ۱۰۰ میلیون ریال کسر و تا پایان ماه بعد فهرست و وجه را ایصال می‌کند.';
    const exemptions = 'هزینه سفر و فوق‌العاده مأموریتِ مستند و مربوط به شغل طبق بند ۶ ماده ۹۱ معاف است؛ مسکن واگذاری در محل کارگاه یا کارخانه برای استفاده کارگران و خانه سازمانی ارزان‌قیمت خارج از محل کارگاه که مورد استفاده کارگران باشد طبق بند ۸ معاف است. کمک‌هزینه نقدی بدون احراز مأموریت و اسناد آن، صرفاً با عنوان مأموریت معاف نمی‌شود.';
    const otherExemptions = 'بند ۵ ماده ۹۱: حقوق بازنشستگی، وظیفه، مستمری، پایان خدمت، خسارت اخراج، بازخرید خدمت، حق سنوات و حقوق مرخصی استفاده‌نشده معاف‌اند؛ بند ۹: وجوه بیمه بابت جبران خسارت بدنی، معالجه و موارد مشابه معاف است؛ بند ۱۱: خانه سازمانی واگذارشده به مأموران کشوری با مجوز قانونی یا طبق آیین‌نامه خاص معاف است. این موارد را نباید به هر دریافتی بیمه‌ای یا هر خانه سازمانی تعمیم داد؛ معافیت دریافتی شخص و قابل‌قبول بودن هزینه کارفرما طبق ماده ۱۴۸ مستقل بررسی می‌شوند.';
    const employerCosts = 'ماده ۱۴۸ بند ۲: حقوق و مزد و مزایای مستمر و غیرمستمر متناسب با خدمت و مقررات استخدامی، هزینه‌های بهداشتی و درمانی و وجوه بیمه سلامت، عمر و حوادث ناشی از کار کارکنان، در چارچوب شرایط قانونی قابل بررسی‌اند. پرداخت‌های بازنشستگی، وظیفه، پایان خدمت، خسارت اخراج و بازخرید نیز طبق مقررات استخدامی/قوانین مربوط و فقط مازاد بر مانده ذخیره مربوط قابل قبول‌اند. ذخیره پایان خدمت نیز فقط در حدود فرمول و شرایط جزء «و» بند ۲ ماده ۱۴۸ (معادل یک ماه آخرین حقوق و مابه‌التفاوت تعدیل حقوق سنوات قبل) بررسی می‌شود؛ پرداخت واقعی و ذخیره‌گیری را دوباره‌کاری و دو بار کسر نکن. وجوه تأمین اجتماعی طبق مقررات و پس‌انداز کارکنان تا سقف ۳٪ حقوق سالانه با رعایت آیین‌نامه جزء «هـ» جداگانه بررسی می‌شوند.';
    const conclusion = 'مالیات صحیح سناریو ۵۵۹ میلیون ریال است: ۴۵۹ توسط کارفرمای اصلی پس از ارزش‌گذاری مزایای غیرنقدی طبق ماده ۸۳ و اعمال دو معافیت جداگانه بندهای ۱۰ و ۱۳ ماده ۹۱، و ۱۰۰ توسط پرداخت‌کننده مستقل طبق تبصره ۱ ماده ۸۶. با توجه به کسر واقعی ۳۳۰ توسط کارفرمای اصلی و ۱۰۰ توسط پرداخت‌کننده مستقل، جمع کسرشده ۴۳۰ و کسری مالیات حقوق ۱۲۹ میلیون ریال است. هزینه مأموریت مستند و مرتبط با شغل طبق بند ۶ ماده ۹۱ و مسکن کارگران با شرایط بند ۸، جداگانه معاف‌اند؛ کمک‌هزینه نقدی فاقد اسناد مأموریت صرفاً با تغییر عنوان معاف نمی‌شود. فهرست و پرداخت باید تا پایان ماه بعد انجام شود. معافیت ۳٬۶۰۰ صرفاً فرض آموزشی است و باید در پرونده واقعی با قانون بودجه همان سال جایگزین شود.';
    const reconciliation = 'فهرست مالیات حقوق را با دفتر حقوق، حساب‌های پرداختنی کارکنان و گردش بانکی به تفکیک شخص و ماه تطبیق بده؛ تفاوت تاریخ ثبت، تخصیص و پرداخت را جداگانه بررسی کن. پرداخت یا تخصیص مشمولِ خارج از فهرست، مزایای غیرنقدی ثبت‌نشده و پرداخت شخص ثالث را شناسایی و اصلاح کن. لیست بیمه تأمین اجتماعی را صرفاً قرینه تطبیقی بدان: مأخذ و اقلام مشمول بیمه با مأخذ مالیات حقوق یکسان فرض نمی‌شوند؛ اقلام اختلافی را با مقررات بیمه و مالیات جداگانه تحلیل کن. مغایرت به‌تنهایی اثبات کتمان درآمد یا تخلف نیست و باید با اسناد و توضیح مسئول حقوق رفع شود.';
    const paymentTracing = 'هر پرداخت به حساب مدیر، سهامدار، شرکت وابسته، تنخواه‌گردان یا پیمانکار را با ذی‌نفع نهایی، علت پرداخت، قرارداد، صورت‌وضعیت، اسناد انجام کار، ثبت حسابداری و گردش برگشت وجه ردیابی کن. فقط در صورت احراز رابطه استخدامی و ماهیت مزد یا مزایا، پرداخت را درآمد حقوق و مشمول قواعد مواد ۸۳ تا ۸۶ بدان؛ پرداخت به شخص ثالث به‌تنهایی حقوق نیست و تبصره ۱ ماده ۸۶ فقط وقتی اعمال می‌شود که ماهیت پرداخت، درآمد حقوق باشد. مساعده یا وام واقعی، بازپرداخت هزینه مستند و بهای خدمت مستقل را با اسناد و واقعیت اقتصادی جدا کن؛ عنوان‌گذاری صوری یا عبور وجه از حساب وابسته ماهیت واقعی را تغییر نمی‌دهد. هزینه کارفرما نیز جداگانه با معیارهای ماده ۱۴۷ و ماده ۱۴۸ و مدارک مربوط سنجیده شود. مدیر یا صاحب سرمایه شخص حقوقی در صورت داشتن شغل موظف، طبق تبصره ۲ ماده ۱۴۸ کارمند محسوب می‌شود؛ این حکم را به صاحب مؤسسه غیرحقوقی و خانواده او تعمیم نده.';
    const numericReconciliation = 'تطبیق عددی (همه مبالغ میلیون ریال): دفتر و فهرست حقوق ناخالص ۶٬۳۰۰ است؛ پرداخت خالص بانکی ۵٬۸۵۰ به‌علاوه مالیات کسرشده ۴۵۰ دقیقاً ۶٬۳۰۰ می‌شود. حق بیمه سهم کارفرما ۱٬۲۰۰ جدا از حقوق ناخالص است. علاوه بر آن، پاداش ۲۴۰ به کارمند از تنخواه پرداخت و با مجوز و رسید دریافت تأیید شده اما در فهرست حقوق نیامده؛ این مبلغ با احراز ماهیت پاداش، به پرداخت‌های حقوق اضافه و آثار مالیاتی آن با معافیت‌ها و نرخ‌های سال مربوط محاسبه شود. بازپرداخت مأموریت ۹۰ دارای اسناد سفر و ارتباط شغلی است و با احراز شرایط بند ۶ ماده ۹۱ حقوق نیست. مساعده ۱۵۰ در حساب دریافتنی کارکنان ثبت و قابل تسویه است؛ تا وقتی ماهیت وام/مساعده واقعی مستند است، آن را حقوق تلقی نکن. حق‌الزحمه پیمانکار مستقل ۱۲۰ با قرارداد، خروجی و تحویل خدمت مستند شده و صرف پرداخت به شخص حقیقی، آن را حقوق نمی‌کند؛ ماهیت رابطه و تکالیف مستقل مالیاتی جداگانه بررسی شود. جمع خروجی‌های بانکی و تنخواه در این تطبیق ۸٬۱۰۰ = ۵٬۸۵۰ + ۴۵۰ + ۱٬۲۰۰ + ۲۴۰ + ۹۰ + ۱۵۰ + ۱۲۰ است؛ از جمع دوباره مالیات کسرشده یا بیمه کارفرما در پایه حقوق خودداری کن. این ارقام صرفاً سناریوی آموزشی‌اند و نرخ/معافیت سالانه باید جداگانه احراز شود.';
    const relatedAccounts = 'ردیابی حساب جاری مدیر و سهامدار (مبالغ میلیون ریال): طی سال ۲٬۴۰۰ به حساب شخصی مدیرعامل منتقل شده است. از این مبلغ، ۱٬۵۰۰ با مصوبه هیئت‌مدیره، قرارداد قرض، ثبت بدهکار در حساب دریافتنی مدیر و بازپرداخت بانکی ۱٬۲۰۰ مستند است؛ مانده ۳۰۰ باید تا تسویه و احراز شرایط، طلب شرکت باقی بماند و صرف انتقال وجه حقوق نیست. مبلغ ۳۶۰ بابت سفر کاری مدیر با برنامه مأموریت، بلیت و صورتحساب مستند شده و در صورت احراز شرایط بند ۶ ماده ۹۱، هزینه مأموریت معاف است. مبلغ ۲۴۰ بابت هزینه شخصی مدیر از حساب شرکت پرداخت شده؛ اگر رابطه استخدامی و انتفاع شخصی احراز شود، باید به‌عنوان مزیت/پرداخت حقوق طبق مواد ۸۳ تا ۸۶ بررسی و در صورت لزوم در فهرست اصلاحی منظور شود. بنابراین ۲٬۴۰۰ انتقال به حساب مدیر را یکجا حقوق یا هزینه قابل قبول تلقی نکن؛ اجزای آن را با اسناد، مانده حساب، برگشت وجه و ماهیت واقعی تفکیک کن. از انتقال ۲٬۴۰۰، مبلغ ۳۰۰ نیز در این سناریو هنوز فاقد توضیح قطعی است و باید تا ارائه سند در حساب مغایرت/مطالبات تحت رسیدگی بماند، نه اینکه خودکار حقوق یا هزینه شود. پرداخت به حساب سهامدار یا شرکت وابسته نیز به‌تنهایی نه درآمد حقوق است و نه هزینه قابل قبول؛ ذی‌نفع نهایی، قرارداد، تصویب، خدمت واقعی و گردش برگشت باید احراز شود. این سناریو آموزشی است و نتیجه حقوقی تابع واقعیت و مدارک پرونده است.';
    const bankReconciliation = 'تطبیق کارت‌خوان و واریزی بانکی (مبالغ میلیون ریال): مجموع واریزی‌های کارت‌خوان به حساب شخصی مدیر ۳٬۶۰۰ است. از آن، ۲٬۱۰۰ با شناسه تراکنش و فاکتور به فروش ثبت‌شده شرکت وصل می‌شود و نباید دوباره فروش شناسایی شود؛ ۴۵۰ با سفارش، تحویل کالا و تأیید مشتری، فروش شرکت است که در دفاتر و فهرست فروش نیامده و باید در دوره درست بررسی و در صورت احراز، اصلاح شود؛ ۶۰۰ پیش‌دریافت مشتری برای سفارش‌های تحویل‌نشده با قرارداد و مانده تعهد مستند است و نباید بدون بررسی زمان تحقق معامله، خودکار فروش قطعی همین دوره تلقی شود؛ ۳۰۰ انتقال بین حساب‌های خود مدیر است که با گردش مبدأ و مقصد تطبیق می‌شود؛ ۱۵۰ برگشت وجه مشتری با سند برگشت و گردش بانکی تأیید شده است. جمع اجزا ۳٬۶۰۰ است. نتیجه: کل واریزی کارت‌خوان مساوی فروش مشمول مالیات نیست؛ اما وجوه مشتریِ مربوط به فروش انجام‌شده نیز با عبور از کارت شخصی از تکالیف شرکت خارج نمی‌شود. برای هر تراکنش شناسه پذیرنده، تسویه، کارمزد، فاکتور/شناسه مالیاتی، سفارش، تحویل، برگشت، حساب مقصد و ذی‌نفع نهایی را تطبیق بده. پیش‌دریافت را با تعهد قراردادی، زمان تحویل، شناسایی حسابداری و مقررات مالیات بر ارزش افزوده دوره مربوط جداگانه بررسی کن؛ نتیجه VAT را صرفاً از عنوان پیش‌دریافت استنتاج نکن. این سناریو آموزشی است و تشخیص نهایی نیازمند اسناد بانکی و فروش است.';
    const affiliateGateway = 'رسیدگی درگاه تجمیعی و اشخاص وابسته (مبالغ میلیون ریال): گزارش درگاه ۶٬۰۰۰ تراکنش ناخالص دارد: ۳٬۶۰۰ مربوط به فروش شرکت اصلی، ۱٬۲۰۰ متعلق به شرکت وابسته با قرارداد نمایندگی/وصول و انتقال بانکی مستند، ۷۰۰ پیش‌دریافت سفارش‌های تحویل‌نشده، ۳۰۰ برگشت وجه، ۱۰۰ تراکنش برگشتی/اعتراض مشتری و ۱۰۰ کارمزد درگاه است. بنابراین تسویه خالص بانکی ۵٬۵۰۰ است. از فروش ۳٬۶۰۰ شرکت اصلی، مبلغ ۲٬۸۰۰ در فاکتورها و دفاتر ثبت شده و ۸۰۰ فروش انجام‌شده اما ثبت‌نشده است که پس از احراز، در دوره مربوط اصلاح می‌شود. مبلغ ۱٬۲۰۰ شرکت وابسته فقط در صورت اثبات مالکیت وجه، قرارداد نمایندگی، صورتحساب صادرکننده واقعی و انتقال وجه، درآمد شرکت اصلی نیست؛ اگر شرکت اصلی اصیل معامله یا ذی‌نفع واقعی باشد، صرف قرارداد صوری نمایندگی کافی نیست. مبلغ ۷۰۰ پیش‌دریافت با سفارش، تعهد تحویل و مانده قرارداد تطبیق شود؛ زمان تحقق درآمد و مأخذ/زمان تعلق ارزش افزوده بر اساس قانون و ماهیت معامله همان دوره تعیین شود. برگشت و اعتراض فقط با شناسه تراکنش و تأیید نهایی پذیرنده کسر می‌شود؛ کارمزد نیز هزینه جداگانه با سند درگاه است و از فروش ناخالص پنهان یا دوباره‌کسر نشود. فروش ثبت‌شده، صورتحساب الکترونیکی، مأخذ و مالیات اظهارنامه ارزش افزوده و دفتر کل را به تفکیک شرکت و دوره تطبیق بده؛ تفاوت اظهارنامه به‌تنهایی اثبات فروش پنهان نیست. نرخ و معافیت VAT را از عنوان صنعت یا شرکت وابسته نتیجه نگیر و برای هر کالا/خدمت و دوره، حکم مربوط را کنترل کن. این سناریو آموزشی است و نتیجه به قرارداد، ذی‌نفع واقعی و اسناد تسویه وابسته است.';
    final correct = _reviewedPayrollDocuments.length == 18 &&
      _payrollBase == base && _payrollTax == tax &&
      _payrollDuty == duty && _payrollConclusion == conclusion &&
      _payrollExemptions == exemptions &&
      _payrollOtherExemptions == otherExemptions &&
      _payrollEmployerCosts == employerCosts &&
      _payrollReconciliation == reconciliation &&
      _payrollPaymentTracing == paymentTracing &&
      _payrollNumericReconciliation == numericReconciliation &&
      _payrollRelatedAccounts == relatedAccounts &&
      _payrollBankReconciliation == bankReconciliation &&
      _payrollAffiliateGateway == affiliateGateway;
    final report = [
      'گزارش آموزشی رسیدگی مالیات حقوق | پرونده ۱۴۰۵-۰۳۵ | شرکت راهبرد صنعت',
      'کنترل سایر معافیت‌های ماده ۹۱: بند ۵ شامل حقوق بازنشستگی، وظیفه، مستمری، پایان خدمت، خسارت اخراج، بازخرید خدمت، حق سنوات و حقوق مرخصی استفاده‌نشده است؛ بند ۹ وجوه بیمه بابت جبران خسارت بدنی و معالجه و موارد مشابه را معاف می‌کند؛ بند ۱۱ ناظر به خانه سازمانی مأموران کشوری با مجوز قانونی یا آیین‌نامه خاص است. این موارد به هر دریافتی بیمه‌ای یا هر خانه سازمانی قابل تسری نیستند. معافیت دریافتی شخص و قابل‌قبول بودن هزینه کارفرما طبق ماده ۱۴۸ مستقل بررسی می‌شوند.',
      'کنترل هزینه کارفرما طبق ماده ۱۴۸ بند ۲: حقوق و مزایای متناسب با خدمت، هزینه درمان و بیمه‌های کارکنان، وجوه تأمین اجتماعی و پس‌انداز کارکنان با سقف و شرایط مقرر، و ذخیره پایان خدمت در حدود جزء «و» قابل بررسی‌اند. پرداخت واقعی پایان خدمت/بازخرید فقط طبق مقررات و مازاد بر مانده ذخیره مربوط قابل قبول است؛ ذخیره‌گیری و پرداخت واقعی نباید دوباره کسر شوند.',
      'پایه نقدی پس از معافیت عیدی: ۶٬۹۰۰ میلیون ریال. ارزش مسکن مبله: (۶٬۳۰۰ ÷ ۱۲) × ۲۵٪ × ۱۲ = ۱٬۵۷۵؛ ارزش خودروی اختصاصی بدون راننده: (۶٬۳۰۰ ÷ ۱۲) × ۵٪ × ۱۲ = ۳۱۵؛ جمع مزایای غیرنقدی ۱٬۸۹۰ میلیون ریال.',
      'معافیت سالانه ماده ۸۴ در این تمرین ۳٬۶۰۰ میلیون ریال فرض شده است؛ این عدد نرخ/سقف رسمی سال ۱۴۰۵ نیست و باید با قانون بودجه سال مربوط جایگزین شود. برای ارزش‌گذاری، حقوق و مزایای نقدی مستمر ماهانه ۵۲۵ میلیون ریال فرض شده است؛ مسکن مبله ۲۵٪ و خودروی بدون راننده ۵٪ این مبنا طبق تبصره ماده ۸۳ تقویم شده‌اند.',
      'معافیت پاداش پایان سال: یک‌دوازدهم سقف ماده ۸۴ یعنی ۳۰۰ میلیون ریال طبق بند ۱۰ ماده ۹۱. معافیت مزایای غیرنقدی: دو‌دوازدهم سقف ماده ۸۴ یعنی ۶۰۰ میلیون ریال طبق بند ۱۳ ماده ۹۱؛ این دو سقف مستقل‌اند.',
      'پایه پس از افزودن مزایای غیرنقدی و کسر معافیت بند ۱۳ ماده ۹۱: ۶٬۹۰۰ + ۱٬۸۹۰ - ۶۰۰ = ۸٬۱۹۰؛ مالیات کارفرمای اصلی: (۸٬۱۹۰ - ۳٬۶۰۰) × ۱۰٪ = ۴۵۹ میلیون ریال.',
      'پرداخت مستقل ۱٬۰۰۰ میلیون ریالی: ۱۰٪ طبق تبصره ۱ ماده ۸۶ = ۱۰۰ میلیون ریال؛ معافیت ماده ۸۴ در این محاسبه اعمال نمی‌شود.',
      'مالیات صحیح ۵۵۹ میلیون ریال؛ کسر واقعی ۳۳۰ + ۱۰۰ = ۴۳۰؛ کسری قابل مطالبه در سناریو ۱۲۹ میلیون ریال است. مطالبه از پرداخت‌کنندگان حقوق با رعایت ماده ۹۰ انجام می‌شود.',
      'تکلیف: کسر هنگام پرداخت یا تخصیص، ارسال فهرست و ایصال تا پایان ماه بعد؛ در پرداخت‌های مستقل نیز تبصره ۱ ماده ۸۶ رعایت شود.',
      'تطبیق کنترلی: دفتر حقوق، حساب پرداختنی کارکنان، بانک و فهرست مالیات حقوق باید به تفکیک شخص و ماه تطبیق شوند. لیست بیمه فقط قرینه تطبیقی است؛ مأخذ و اقلام مشمول بیمه و مالیات لزوماً یکسان نیستند. مغایرت به‌تنهایی اثبات تخلف نیست و باید مستند رفع شود.',
      'رسیدگی درگاه تجمیعی و شرکت وابسته: از تراکنش ناخالص ۶٬۰۰۰، تسویه خالص ۵٬۵۰۰ پس از ۳۰۰ برگشت، ۱۰۰ اعتراض و ۱۰۰ کارمزد است. فروش شرکت اصلی ۳٬۶۰۰ (۲٬۸۰۰ ثبت‌شده و ۸۰۰ ثبت‌نشده)، وجوه شرکت وابسته ۱٬۲۰۰ و پیش‌دریافت ۷۰۰ است. سهم وابسته فقط با اثبات نمایندگی و ذی‌نفع واقعی تفکیک می‌شود؛ پیش‌دریافت و زمان تعلق VAT جداگانه بررسی می‌شوند. دفاتر، فاکتور الکترونیکی و اظهارنامه VAT را به تفکیک شرکت و دوره تطبیق کن.',
      'تطبیق کارت‌خوان و بانک: از واریزی ۳٬۶۰۰ به حساب شخصی مدیر، ۲٬۱۰۰ فروش ثبت‌شده و غیرقابل‌شمارش مجدد، ۴۵۰ فروش احرازشده اما ثبت‌نشده، ۶۰۰ پیش‌دریافت سفارش تحویل‌نشده، ۳۰۰ انتقال بین حساب‌های خود مدیر و ۱۵۰ برگشت مستند مشتری است. کل واریزی را فروش ندان؛ فروش انجام‌شده، پیش‌دریافت، انتقال داخلی و برگشت را با قرارداد، تحویل، فاکتور، شناسه تراکنش و مقررات دوره تفکیک کن.',
      'حساب جاری مدیر و سهامدار: از انتقال ۲٬۴۰۰ به حساب مدیر، ۱٬۵۰۰ قرض مستند با بازپرداخت ۱٬۲۰۰ و مانده طلب ۳۰۰ است؛ مأموریت مستند ۳۶۰ با احراز شرایط بند ۶ ماده ۹۱ از حقوق تفکیک می‌شود؛ هزینه شخصی ۲۴۰ در صورت احراز رابطه استخدامی و انتفاع شخصی، مزیت حقوقی قابل بررسی طبق مواد ۸۳ تا ۸۶ است. کل انتقال را یکجا حقوق یا هزینه ندان؛ مانده، اسناد و ذی‌نفع واقعی را تطبیق کن.',
      'تطبیق عددی حقوق و پرداخت‌ها: حقوق ناخالص ۶٬۳۰۰ = خالص بانکی ۵٬۸۵۰ + مالیات کسرشده ۴۵۰؛ بیمه سهم کارفرما ۱٬۲۰۰ جداست. پاداش تأییدشده خارج از فهرست ۲۴۰ به پایه پرداخت‌های حقوق افزوده و آثار مالیاتی آن با معافیت و نرخ سال مربوط محاسبه شود. مأموریت مستند ۹۰، مساعده قابل تسویه ۱۵۰ و خدمت مستقل مستند پیمانکار ۱۲۰ صرفاً به دلیل گردش بانکی حقوق محسوب نمی‌شوند. جمع پرداخت‌ها ۸٬۱۰۰ میلیون ریال است؛ اقلام را دوباره‌شماری نکن و مغایرت را با سند احراز کن.',
      'ردیابی پرداخت‌های غیرمستقیم: پرداخت به حساب مدیر، سهامدار، شرکت وابسته، تنخواه یا پیمانکار را با ذی‌نفع نهایی، قرارداد، اسناد کار و گردش وجه بررسی کن. فقط پرداختی که در ماهیت، حقوق یا مزایای ناشی از رابطه استخدامی باشد درآمد حقوق است؛ تبصره ۱ ماده ۸۶ برای پرداخت حقوق توسط شخصی غیر از پرداخت‌کننده اصلی است، نه هر قرارداد خدماتی. وام واقعی، مساعده، بازپرداخت هزینه مستند و بهای خدمت مستقل باید جداگانه احراز شوند. هزینه نیز با معیارهای ماده ۱۴۷ و موارد ماده ۱۴۸ سنجیده می‌شود. مدیر یا صاحب سرمایه شخص حقوقی در صورت شغل موظف، طبق تبصره ۲ ماده ۱۴۸ کارمند محسوب می‌شود.',
      'مبنای حقوقی: تبصره ماده ۸۳ (تقویم مسکن و خودروی اختصاصی و سایر مزایای غیرنقدی)، مواد ۸۴، ۸۵، ۸۶ و بندهای ۱۰ و ۱۳ ماده ۹۱ قانون مالیات‌های مستقیم؛ مسئولیت مطالبه مالیات و جرایم از پرداخت‌کننده حقوق در صورت عدم پرداخت یا پرداخت کمتر، طبق ماده ۹۰ است.',
      'تذکر: این محاسبه آموزشی است؛ سقف ماده ۸۴ و هر حکم خاص حقوق/مزایا باید با قانون بودجه و مقررات لازم‌الاجرا در سال عملکرد کنترل شود.',
    ].join('\n');
    setState(() {
      payrollAuditCaseSolved = correct;
      payrollAuditFeedback = correct
        ? 'درست است. پایه حقوق، سقف معافیت سالانه، نرخ پلکانی و تکلیف پرداخت‌کننده مستقل را تفکیک کردی. گزارش ذخیره شد.'
        : 'پایه حقوق را از کسور جدا کن؛ سقف ماده ۸۴ سالانه است؛ پرداخت‌کننده مستقل مشمول حکم جداگانه تبصره ۱ ماده ۸۶ است.';
      if (correct) {
        lastAuditReport = report;
        _recordActiveCaseCompletion(report);
      }
    });
    if (correct) await _persistProgress();
  }

  Widget _payrollAuditCasePanel() {
    const docs = [
      ('قرارداد استخدام و حکم حقوقی', 'حقوق و مزایای نقدی مستمر سالانه ۶٬۳۰۰ میلیون ریال؛ مسکن مبله و خودروی اختصاصی بدون راننده نیز در اختیار کارمند است.'),
      ('فیش‌های حقوق و پاداش', 'پاداش پایان سال ۹۰۰ میلیون ریال و مزایای نقدی مستمر سالانه ۳۰۰ میلیون ریال؛ مبلغ پرداختی کارمند بابت مسکن و خودرو صفر است.'),
      ('اسناد کسور و بیمه', 'کارفرما برخی کسور را از جمع دریافتی کم کرده؛ باید بررسی شود آیا قانوناً از درآمد مشمول مالیات کسر می‌شوند یا خیر.'),
      ('قانون بودجه و جدول معافیت', 'برای تمرین، سقف ماده ۸۴ برابر ۳٬۶۰۰ میلیون ریال فرض شده؛ در رسیدگی واقعی باید رقم مصوب سال عملکرد جایگزین شود.'),
      ('قرارداد و سند پرداخت‌کننده مستقل', 'شخص حقوقی دیگری بابت خدمات شخص حقیقی ۱٬۰۰۰ میلیون ریال پرداخت کرده؛ پرداخت از کارفرمای اصلی نیست.'),
      ('فهرست مالیات حقوق و رسید پرداخت', 'کارفرما ۳۳۰ میلیون ریال و پرداخت‌کننده مستقل ۱۰۰ میلیون ریال کسر کرده‌اند؛ ارزش مزایای غیرنقدی و کسری احتمالی مالیات را کنترل کن.'),
      ('دفتر حقوق و حساب پرداختنی کارکنان', 'ثبت ماهانه حقوق و مزایا و مانده پرداختنی کارکنان را با فهرست مالیات حقوق و زمان پرداخت/تخصیص تطبیق کن؛ پرداخت‌های ثبت‌نشده در فهرست را شناسایی کن.'),
      ('گردش بانکی و اسناد پرداخت', 'واریزهای بانکی به کارکنان و پرداخت‌های اشخاص ثالث را با فیش حقوقی و حساب پرداختنی تطبیق بده؛ تفاوت تاریخ و مبلغ را مستند کن.'),
      ('لیست بیمه تأمین اجتماعی', 'اقلام مشمول بیمه را با اقلام مشمول مالیات مقایسه کن؛ تفاوت مأخذها را مفروض نگیر و هر مغایرت را با مقررات مربوط بررسی کن.'),
      ('دفتر تنخواه و اسناد هزینه', 'پرداخت‌های تنخواه به کارکنان و اشخاص ثالث، فاکتور، رسید، تأیید مأموریت و تسویه تنخواه را ردیابی کن؛ پرداخت شخصی یا فاقد سند را خودکار هزینه یا حقوق تلقی نکن.'),
      ('گردش حساب مدیران و صاحبان امضا', 'واریزهای شرکت به حساب مدیران/صاحبان امضا و برداشت‌های بعدی را با مصوبه، قرارداد، حساب جاری شرکا، اسناد هزینه و ذی‌نفع نهایی تطبیق بده.'),
      ('حساب شرکت‌های وابسته و اشخاص مرتبط', 'تراکنش‌های بین‌شرکتی، تسویه‌های متقابل، واریز به حساب وابسته و پرداخت از طرف شرکت دیگر را با قرارداد، فاکتور، خدمت واقعی و اسناد بانکی ردیابی کن.'),
      ('قرارداد پیمانکاران و صورت‌وضعیت خدمات', 'قرارداد، شرح خدمت، حضور و خروجی کار، صورت‌وضعیت، فاکتور، کسورات و پرداخت به شخص حقیقی را بررسی کن؛ ماهیت رابطه را از عنوان قرارداد تشخیص بده.'),
      ('ریز تراکنش‌های کارت‌خوان و گزارش تسویه پذیرنده', 'شناسه پذیرنده، شماره پیگیری، زمان تراکنش، مبلغ ناخالص، کارمزد، مبلغ تسویه‌شده، حساب مقصد، ابطال و برگشت وجه را با گزارش بانک تطبیق بده.'),
      ('فاکتور فروش، سفارش مشتری و اسناد تحویل/مرجوعی', 'هر واریزی را به سفارش، فاکتور، تحویل کالا یا خدمت، پیش‌دریافت، برگشت و تعهد باقی‌مانده وصل کن؛ فروش ثبت‌شده را دوباره‌شماری نکن.'),
      ('قرارداد نمایندگی وصول و حساب‌های شرکت وابسته', 'اصیل معامله، مالک وجه، تعهد تحویل، صادرکننده صورتحساب، کارمزد نمایندگی، انتقال وجه و مانده بدهی بین دو شرکت را احراز کن.'),
      ('اظهارنامه ارزش افزوده و گزارش صورتحساب‌های الکترونیکی', 'مأخذ فروش و مالیات هر شرکت را با صورتحساب‌ها، گزارش درگاه، برگشت‌ها و دفاتر همان دوره تطبیق بده؛ نرخ و معافیت را موردی کنترل کن.'),
      ('گزارش تجمیعی درگاه و فایل تسویه‌های چند پذیرنده', 'مبالغ ناخالص، پذیرنده/شناسه ملی، کارمزد، برگشت، اعتراض، مبلغ خالص و تاریخ تسویه را به تفکیک پذیرنده استخراج کن.'),
    ];
    const baseOptions = [
      'حقوق و مزایای نقدی سالانه ۶٬۳۰۰ + پاداش ۹۰۰ - معافیت عیدی بند ۱۰ ماده ۹۱ به مبلغ ۳۰۰ = ۶٬۹۰۰؛ ارزش سالانه مسکن مبله ۱٬۵۷۵ و خودروی اختصاصی بدون راننده ۳۱۵ طبق تبصره ماده ۸۳، جمعاً ۱٬۸۹۰؛ معافیت مزایای غیرنقدی بند ۱۳ ماده ۹۱ برابر دو دوازدهم سقف ماده ۸۴ یعنی ۶۰۰؛ پایه نهایی قبل از معافیت ماده ۸۴ برابر ۸٬۱۹۰ میلیون ریال.',
      'فقط حقوق پایه ۶٬۰۰۰ مشمول است و پاداش و مزایای شغلی بدون بررسی معافیت حذف می‌شوند.',
      'همه دریافتی‌ها پس از کسر هر نوع کسور بیمه‌ای و قراردادی، بدون توجه به قانون، از پایه حذف می‌شوند.',
    ];
    const taxOptions = [
      'فرض آموزشی معافیت سالانه ماده ۸۴ برابر ۳٬۶۰۰ میلیون ریال است؛ پس از کسر آن از پایه ۸٬۱۹۰، مبلغ مشمول ۴٬۵۹۰ میلیون ریال و در محدوده تا هفت برابر معافیت با نرخ ۱۰٪، مالیات ۴۵۹ میلیون ریال است. نرخ ۲۰٪ فقط نسبت به مازاد بر هفت برابر سقف معافیت اعمال می‌شود.',
      'کل درآمد ۷٬۲۰۰ با نرخ ۲۰٪ مشمول است.',
      'معافیت ماده ۸۴ ماهانه است و باید دوازده بار از مبلغ سالانه کسر شود.',
    ];
    const dutyOptions = [
      'کارفرمای اصلی ۴۵۹ میلیون ریال را هنگام پرداخت/تخصیص کسر و تا پایان ماه بعد همراه فهرست حقوق ارسال می‌کند. پرداخت‌کننده مستقل بابت حق‌الزحمه ۱٬۰۰۰ میلیون ریالی، با رعایت معافیت‌های قانونی مربوط به حقوق به‌جز معافیت ماده ۸۴، ۱۰٪ یعنی ۱۰۰ میلیون ریال کسر و تا پایان ماه بعد فهرست و وجه را ایصال می‌کند.',
      'پرداخت‌کننده مستقل نیز می‌تواند معافیت ماده ۸۴ را دوباره اعمال کند و هیچ مالیاتی کسر نکند.',
      'ارسال فهرست حقوق فقط در پایان سال لازم است.',
    ];
    const conclusions = [
      'مالیات صحیح سناریو ۵۵۹ میلیون ریال است: ۴۵۹ توسط کارفرمای اصلی پس از ارزش‌گذاری مزایای غیرنقدی طبق ماده ۸۳ و اعمال دو معافیت جداگانه بندهای ۱۰ و ۱۳ ماده ۹۱، و ۱۰۰ توسط پرداخت‌کننده مستقل طبق تبصره ۱ ماده ۸۶. با توجه به کسر واقعی ۳۳۰ توسط کارفرمای اصلی و ۱۰۰ توسط پرداخت‌کننده مستقل، جمع کسرشده ۴۳۰ و کسری مالیات حقوق ۱۲۹ میلیون ریال است. هزینه مأموریت مستند و مرتبط با شغل طبق بند ۶ ماده ۹۱ و مسکن کارگران با شرایط بند ۸، جداگانه معاف‌اند؛ کمک‌هزینه نقدی فاقد اسناد مأموریت صرفاً با تغییر عنوان معاف نمی‌شود. فهرست و پرداخت باید تا پایان ماه بعد انجام شود. معافیت ۳٬۶۰۰ صرفاً فرض آموزشی است و باید در پرونده واقعی با قانون بودجه همان سال جایگزین شود.',
      'مالیات کل ۳۶۰ میلیون ریال است و پرداخت مستقل از هرگونه تکلیف کسر معاف است.',
      'پرداخت‌کننده مستقل باید ۱۰٪ را پس از اعمال مجدد معافیت ماده ۸۴ محاسبه کند.',
    ];
    final exemptionOptions = [
      'هزینه سفر و فوق‌العاده مأموریتِ مستند و مربوط به شغل طبق بند ۶ ماده ۹۱ معاف است؛ مسکن واگذاری در محل کارگاه یا کارخانه برای استفاده کارگران و خانه سازمانی ارزان‌قیمت خارج از محل کارگاه که مورد استفاده کارگران باشد طبق بند ۸ معاف است. کمک‌هزینه نقدی بدون احراز مأموریت و اسناد آن، صرفاً با عنوان مأموریت معاف نمی‌شود.',
      'هر پرداخت نقدی با عنوان مأموریت، حتی بدون سفر یا اسناد، معاف است و همه منازل سازمانی برای هر کارمندی معاف‌اند.',
      'هزینه سفر و مسکن همیشه مزایای مشمول مالیات‌اند و هیچ‌یک در ماده ۹۱ معاف نشده‌اند.',
    ];
    final reconciliationOptions = [
      'دفتر حقوق و مزایا را ماه‌به‌ماه با فهرست مالیات، پرداخت بانکی و لیست بیمه تطبیق بده؛ تفاوت مأخذ بیمه و مالیات را بدون بررسی مقررات، کتمان درآمد تلقی نکن.',
      'هر مغایرت میان لیست بیمه و مالیات حقوق قطعاً کتمان درآمد است و باید بدون بررسی به درآمد مشمول اضافه شود.',
      'فقط جمع کل بانک را با جمع کل فهرست مقایسه کن؛ تطبیق شخص‌به‌شخص و ماه‌به‌ماه لازم نیست و تاریخ پرداخت یا تخصیص اهمیتی ندارد.',
    ];
    final paymentTracingOptions = [
      'هر پرداخت به مدیر، کارکنان یا پیمانکار را با قرارداد، ذی‌نفع نهایی، سند هزینه، حساب جاری و گردش بانکی ردیابی کن؛ فقط بخش فاقد توجیه و مرتبط با رابطه استخدامی را پس از احراز، حقوق احتمالی بررسی کن.',
      'تمام واریزی‌های شرکت به حساب مدیران، سهامداران، وابستگان و پیمانکاران حقوق تلقی می‌شود و بدون بررسی، مشمول مالیات حقوق و غیرقابل قبول است.',
      'اگر پرداخت از حساب شرکت وابسته یا تنخواه انجام شده باشد، دیگر نیازی به شناسایی ذی‌نفع نهایی و ماهیت واقعی پرداخت نیست.',
    ];
    final numericReconciliationOptions = [
      'حقوق و مزایا ۶٬۳۰۰ را با خالص بانک ۵٬۸۵۰ و مالیات کسرشده ۴۵۰ تطبیق بده؛ بیمه کارفرما ۱٬۲۰۰، پاداش تنخواه ۲۴۰، مأموریت مستند ۹۰، مساعده ۱۵۰ و حق‌الزحمه مستقل ۱۲۰ را جداگانه طبقه‌بندی کن.',
      'تمام خروجی بانکی ۸٬۱۰۰ میلیون ریالی حقوق است؛ مالیات کسرشده، بیمه کارفرما، مأموریت، مساعده و پیمانکار را نیز دوباره به حقوق اضافه کن.',
      'فقط پرداخت خالص ۵٬۸۵۰ میلیون ریالی حقوق است؛ پاداش ۲۴۰ پرداخت‌شده از تنخواه و مالیات کسرشده هیچ‌گاه در تطبیق حقوق لحاظ نمی‌شوند.',
    ];
    final relatedAccountsOptions = [
      'از انتقال ۲٬۴۰۰ به مدیر، وام ۱٬۵۰۰ و بازپرداخت ۱٬۲۰۰ را خالص‌سازی کن؛ مأموریت مستند ۳۶، هزینه شخصی احتمالی ۲۴۰ و مبلغ توضیح‌نداده ۳۰۰ را جداگانه و با احراز ماهیت بررسی کن.',
      'تمام ۲٬۴۰۰ میلیون ریال انتقال به مدیر حقوق است و بدون تفکیک، تمام آن باید به هزینه حقوق اضافه شود.',
      'تمام انتقال‌ها به حساب مدیر و سهامدار و هر هزینه شخصی، وام یا مأموریت صرفاً با ثبت در حساب جاری، از رسیدگی مالیاتی خارج می‌شود.',
    ];
    final bankReconciliationOptions = [
      'از کارت‌خوان ۳٬۶۰۰، فروش قبلاً صورتحساب‌شده ۲٬۱۰۰، فروش ثبت‌نشده ۴۵۰، پیش‌دریافت ۶۰۰، انتقال داخلی ۳۰۰ و برگشت ۱۵۰ را تفکیک کن؛ فقط رویداد فروش جدید و اثبات‌شده را به فروش اضافه کن.',
      'تمام ۳٬۶۰۰ میلیون ریال واریزی کارت‌خوان، بدون توجه به فاکتور، پیش‌دریافت، انتقال داخلی و برگشت، فروش جدید همین دوره است.',
      'چون کارت‌خوان به نام مدیر است، هیچ‌یک از وجوه به شرکت ارتباط ندارد و رسیدگی به آن لازم نیست.',
    ];
    final affiliateGatewayOptions = [
      'از درگاه ۶٬۰۰۰، فروش شرکت ۳٬۶۰۰، وصول نمایندگی برای وابسته ۱٬۲۰۰، پیش‌دریافت ۷۰۰، برگشت ۳۰۰، اعتراض ۱۰۰ و کارمزد ۱۰۰ است؛ فروش ثبت‌نشده ۸۰۰ را با اسناد و ذی‌نفع واقعی بررسی کن.',
      'تمام ۶٬۰۰۰ میلیون ریال تراکنش درگاه، درآمد شرکت اصلی است؛ قرارداد نمایندگی، وجوه شرکت وابسته، پیش‌دریافت، برگشت و کارمزد اثری در تشخیص ندارند.',
      'تمام ۱٬۲۰۰ میلیون ریال متعلق به شرکت وابسته است، حتی اگر شرکت اصلی فروشنده واقعی و ذی‌نفع وجه باشد؛ عنوان وابسته برای حذف آن از فروش کافی است.',
    ];
    final employerCostOptions = [
      'حقوق و مزایا، بیمه درمانی و سهم کارفرما و ذخیره سنوات را فقط با رعایت مواد ۱۴۷ و ۱۴۸، اسناد و حدود قانونی بپذیر؛ ذخیره و پرداخت واقعی یک هزینه را هم‌زمان دوباره کسر نکن.',
      'تمام حقوق و مزایا، هر نوع بیمه و تمام ذخایر و پرداخت‌های پایان خدمت بدون سقف و بدون اسناد، همگی هزینه قابل قبول‌اند و ذخیره و پرداخت را می‌توان هم‌زمان دوباره کسر کرد.',
      'هیچ‌یک از حقوق، مزایای کارکنان، درمان، بیمه یا پایان خدمت تحت هیچ شرایطی هزینه قابل قبول نیست.',
    ];
    final otherExemptionOptions = [
      'معافیت‌های ماده ۹۱ را موردی احراز کن: مأموریت مستند بند ۶، مسکن کارگران با شرایط بند ۸، حقوق بازنشستگی و مزایای مقرر بند ۵، خسارت بدنی و درمان بیمه‌ای بند ۹ و خانه سازمانی مأموران کشوری بند ۱۱.',
      'تمامی پرداخت‌های بیمه‌ای، همه انواع سنوات و هر خانه سازمانی برای هر کارمندی بدون شرط معاف‌اند.',
      'هیچ‌یک از حقوق بازنشستگی، خسارت بدنی بیمه‌ای یا خانه سازمانی مأموران کشوری در ماده ۹۱ معاف نشده‌اند.',
    ];
    return Card(
      key: const ValueKey('city-payroll-audit-case'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('رسیدگی مالیات حقوق | پرونده ۱۴۰۵-۰۳۵',
            style: TextStyle(color: gold, fontWeight: FontWeight.w900, fontSize: 15)),
          const Text('شرکت راهبرد صنعت؛ حقوق، پاداش، مزایای شغلی، معافیت سالانه و پرداخت مستقل را بررسی کن.',
            style: TextStyle(fontSize: 11, height: 1.8)),
          const Divider(),
          const Text('هجده مدرک پرونده را بررسی کن', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          ...docs.asMap().entries.map((e) => CheckboxListTile(
            key: ValueKey('city-payroll-document-${e.key}'),
            value: _isCaseDocumentReviewed(_reviewedPayrollDocuments, e.value.$1),
            onChanged: (v) => _setCaseDocumentReviewed(_reviewedPayrollDocuments, e.value.$1, v),
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(e.value.$1, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
            subtitle: Text(e.value.$2, style: const TextStyle(fontSize: 11, height: 1.5)),
          )),
          const Divider(),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-payroll-base'), value: _restoredDecisionValue('city-payroll-base', _payrollBase), isExpanded: true,
            decoration: const InputDecoration(labelText: '۱) تشخیص درآمد مشمول حقوق', border: OutlineInputBorder()),
            items: baseOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _payrollBase = v); _saveDecisionAnswer('city-payroll-base', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-payroll-tax'), value: _restoredDecisionValue('city-payroll-tax', _payrollTax), isExpanded: true,
            decoration: const InputDecoration(labelText: '۲) محاسبه مالیات سالانه', border: OutlineInputBorder()),
            items: taxOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _payrollTax = v); _saveDecisionAnswer('city-payroll-tax', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-payroll-duty'), value: _restoredDecisionValue('city-payroll-duty', _payrollDuty), isExpanded: true,
            decoration: const InputDecoration(labelText: '۳) تکلیف پرداخت‌کنندگان حقوق', border: OutlineInputBorder()),
            items: dutyOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 6, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _payrollDuty = v); _saveDecisionAnswer('city-payroll-duty', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-payroll-exemptions'), isExpanded: true,
            decoration: const InputDecoration(labelText: '۵) احراز معافیت مأموریت و مسکن کارگران', border: OutlineInputBorder()),
            items: exemptionOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 6, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) => setState(() => _payrollExemptions = v)),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-payroll-other-exemptions'), isExpanded: true,
            decoration: const InputDecoration(labelText: '۶) طبقه‌بندی سایر معافیت‌های ماده ۹۱', border: OutlineInputBorder()),
            items: otherExemptionOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 7, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) => setState(() => _payrollOtherExemptions = v)),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-payroll-employer-costs'), isExpanded: true,
            decoration: const InputDecoration(labelText: '۷) پذیرش هزینه‌های حقوق و مزایا در ماده ۱۴۸', border: OutlineInputBorder()),
            items: employerCostOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 8, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) => setState(() => _payrollEmployerCosts = v)),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-payroll-reconciliation'), isExpanded: true,
            decoration: const InputDecoration(labelText: '۸) تطبیق فهرست حقوق، دفاتر، بانک و بیمه', border: OutlineInputBorder()),
            items: reconciliationOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 8, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) => setState(() => _payrollReconciliation = v)),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-payroll-payment-tracing'), isExpanded: true,
            decoration: const InputDecoration(labelText: '۹) ردیابی پرداخت‌های غیرمستقیم و تشخیص ماهیت واقعی', border: OutlineInputBorder()),
            items: paymentTracingOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 9, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) => setState(() => _payrollPaymentTracing = v)),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-payroll-numeric-reconciliation'), isExpanded: true,
            decoration: const InputDecoration(labelText: '۱۰) تطبیق عددی حقوق، مالیات، بیمه و پرداخت‌های خارج از فهرست', border: OutlineInputBorder()),
            items: numericReconciliationOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 10, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) => setState(() => _payrollNumericReconciliation = v)),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-payroll-related-accounts'), isExpanded: true,
            decoration: const InputDecoration(labelText: '۱۱) رسیدگی به حساب جاری مدیران، سهامداران و حساب‌های واسط', border: OutlineInputBorder()),
            items: relatedAccountsOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 10, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) => setState(() => _payrollRelatedAccounts = v)),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-payroll-bank-reconciliation'), isExpanded: true,
            decoration: const InputDecoration(labelText: '۱۲) تطبیق کارت‌خوان، حساب بانکی و فروش ثبت‌شده', border: OutlineInputBorder()),
            items: bankReconciliationOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 12, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) => setState(() => _payrollBankReconciliation = v)),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-payroll-affiliate-gateway'), isExpanded: true,
            decoration: const InputDecoration(labelText: '۱۳) درگاه تجمیعی، شرکت وابسته و اظهارنامه ارزش افزوده', border: OutlineInputBorder()),
            items: affiliateGatewayOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 14, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) => setState(() => _payrollAffiliateGateway = v)),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-payroll-conclusion'), value: _restoredDecisionValue('city-payroll-conclusion', _payrollConclusion), isExpanded: true,
            decoration: const InputDecoration(labelText: '۴) جمع‌بندی رسیدگی', border: OutlineInputBorder()),
            items: conclusions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 6, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _payrollConclusion = v); _saveDecisionAnswer('city-payroll-conclusion', v); },
            ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const ValueKey('city-check-payroll-audit-case'),
            onPressed: _checkPayrollAuditCase,
            icon: const Icon(Icons.payments_rounded),
            label: const Text('محاسبه مالیات حقوق و تنظیم گزارش')),
          if (payrollAuditFeedback != null) ...[
            const SizedBox(height: 8),
            Text(payrollAuditFeedback!, style: const TextStyle(height: 1.8, fontWeight: FontWeight.w700)),
          ],
          if (payrollAuditCaseSolved)
            const Text('گزارش آموزشی در بخش آخرین گزارش ذخیره شد.',
              style: TextStyle(color: gold, fontSize: 11)),
          TextButton(
            onPressed: () => setState(() => payrollAuditCaseOpen = false),
            child: const Text('بازگشت به اداره'),
          ),
        ]),
      ),
    );
  }

  void _openVatAuditCase() {
    _markCaseStarted('city-open-vat-audit-case');
    setState(() {
      vatAuditCaseOpen = true; vatAuditCaseSolved = false;
      invoiceNetworkCaseOpen = false; lossCompanyCaseOpen = false;
      relatedPartyCaseOpen = false; taxCrimeCaseOpen = false;
      exceptionalReviewOpen = false; councilReviewOpen = false;
      taxBoardCaseOpen = false; objectionCaseOpen = false;
      documentAuditOpen = false; complexAuditCaseOpen = false;
      forensicAuditCaseOpen = false; taxAdjustmentCaseOpen = false;
      practicalCaseOpen = false; auditWorksheetOpen = false;
      auditWorkflowOpen = false; caseOpen = false;
      _reviewedVatDocuments.clear();
      _vatSales = null; _vatReturns = null; _vatPurchases = null;
      _vatConclusion = null; vatAuditFeedback = null; feedback = null;
    });
  }

  Future<void> _checkVatAuditCase() async {
    const sales = 'فروش مشمول ثبت‌شده ۱۰٬۰۰۰ میلیون ریال و مالیات فروش ۹۰۰ میلیون ریال است؛ پس از برگشت معتبر ۱٬۰۰۰ میلیون ریالی با مالیات ۹۰ میلیون ریال، فروش خالص ۹٬۰۰۰ و مالیات فروش خالص ۸۱۰ میلیون ریال می‌شود.';
    const returns = 'برگشت فروش ۱٬۰۰۰ میلیون ریالی با صورتحساب ارجاعی معتبر به صورتحساب اصلی و ثبت متناظر خریدار پشتیبانی شده است؛ مالیات فروش ۹۰ میلیون ریال از مالیات فروش دوره کسر می‌شود.';
    const purchases = 'اعتبار قابل پذیرش ۵۴۰ میلیون ریال است: خرید مرتبط با فروش مشمول ۳۶۰ و ماشین‌آلات خط تولید ۱۸۰. مالیات خرید مختص فعالیت معاف ۹۰ و صورتحساب فاقد تطبیق/اعتبارسنجی ۶۰، فعلاً اعتبار قابل کسر نیست؛ خالص مالیات پرداختنی ۸۱۰ منهای ۵۴۰ برابر ۲۷۰ میلیون ریال است.';
    const conclusion = 'اظهارنامه پیشنهادی: مالیات فروش پس از برگشت ۸۱۰؛ اعتبار خرید قابل پذیرش ۵۴۰؛ خالص بدهی دوره ۲۷۰ میلیون ریال. اعتبار مربوط به فعالیت معاف و صورتحساب فاقد احراز، تا زمان احراز شرایط ماده ۸ پذیرفته نمی‌شود؛ اعتبار ماشین‌آلات خط تولید طبق تبصره ۴ ماده ۸ حتی با فعالیت همزمان معاف و مشمول قابل کسر/تهاتر/استرداد است. این جمع‌بندی مشروط به صحت مدارک و عدم ثبت تکراری است.';
    final correct = _reviewedVatDocuments.length == 6 &&
      _vatSales == sales && _vatReturns == returns &&
      _vatPurchases == purchases && _vatConclusion == conclusion;
    final report = [
      'گزارش آموزشی رسیدگی مالیات بر ارزش افزوده | پرونده ۱۴۰۵-۰۳۴ | شرکت پخش و تولید سپهر',
      'فروش مشمول: پایه ۱۰٬۰۰۰ و مالیات ۹۰۰ میلیون ریال.',
      'برگشت معتبر: پایه ۱٬۰۰۰ و مالیات ۹۰؛ فروش خالص ۹٬۰۰۰ و مالیات فروش خالص ۸۱۰.',
      'اعتبار خرید مرتبط با فروش مشمول: ۳۶۰ میلیون ریال.',
      'اعتبار ماشین‌آلات خط تولید: ۱۸۰ میلیون ریال؛ با توجه به تبصره ۴ ماده ۸، حتی در فعالیت توأم مشمول و معاف قابل کسر/تهاتر/استرداد است.',
      'مالیات خرید مختص فعالیت معاف: ۹۰ میلیون ریال؛ طبق تبصره ۳ ماده ۸ قابل کسر از مالیات فروش فعالیت مشمول نیست.',
      'صورتحساب خرید فاقد تطبیق و احراز: ۶۰ میلیون ریال؛ تا تکمیل استعلام و مدارک، اعتبار پذیرفته نشود.',
      'اعتبار قابل پذیرش: ۵۴۰؛ خالص مالیات پرداختنی: ۸۱۰ - ۵۴۰ = ۲۷۰ میلیون ریال.',
      'مبنای حقوقی: ماده ۸ و تبصره‌های ۲، ۳، ۴ و ۵ آن؛ ماده ۱۷ درباره وصول مالیات فروش و کسر مالیات پرداختی.',
      'تذکر: نرخ‌ها و مبالغ سناریو آموزشی‌اند و نرخ قانونی هر دوره و مقررات لازم‌الاجرا باید جداگانه کنترل شود. اعتبار بیش از مالیات فروش طبق ماده ۸ به دوره بعد منتقل می‌شود یا با درخواست مؤدی مطابق مقررات مسترد می‌گردد.',
    ].join('\n');
    setState(() {
      vatAuditCaseSolved = correct;
      vatAuditFeedback = correct
        ? 'درست است. فروش، برگشت، نوع مصرف خرید و استثنای ماشین‌آلات را جداگانه بررسی کردی. گزارش ذخیره شد.'
        : 'دوباره بررسی کن: برگشت فروش معتبر را کسر کن، خرید مختص فعالیت معاف را از اعتبار خارج کن و استثنای ماشین‌آلات خط تولید را در نظر بگیر.';
      if (correct) {
        lastAuditReport = report;
        _recordActiveCaseCompletion(report);
      }
    });
    if (correct) await _persistProgress();
  }

  Widget _vatAuditCasePanel() {
    const docs = [
      ('دفتر فروش و اظهارنامه دوره', 'فروش مشمول ۱۰٬۰۰۰ میلیون ریال و مالیات فروش ثبت‌شده ۹۰۰ میلیون ریال است.'),
      ('صورتحساب اصلی فروش', 'صورتحساب الکترونیکی نوع اول به مبلغ ۱٬۰۰۰ میلیون ریال با مالیات ۹۰ میلیون ریال صادر شده است.'),
      ('صورتحساب برگشت از فروش', 'صورتحساب ارجاعی معتبر به صورتحساب اصلی و ثبت متناظر خریدار وجود دارد؛ مبلغ برگشت ۱٬۰۰۰ و مالیات ۹۰ میلیون ریال است.'),
      ('فاکتور خرید مواد و کالا', 'خرید مرتبط با فروش مشمول ۴٬۰۰۰ میلیون ریال با مالیات پرداختی ۳۶۰ میلیون ریال و اسناد قابل تطبیق.'),
      ('فاکتور مواد مصرفی فعالیت معاف', 'خرید ۱٬۰۰۰ میلیون ریال با مالیات ۹۰ میلیون ریال؛ مصرف آن منحصراً مربوط به فعالیت معاف شرکت است.'),
      ('فاکتور ماشین‌آلات و صورتحساب نامنطبق', 'مالیات خرید ماشین‌آلات خط تولید ۱۸۰ میلیون ریال مستند است؛ یک ادعای اعتبار دیگر به مبلغ ۶۰ میلیون ریال فاقد تطبیق و احراز در سامانه است.'),
    ];
    const salesOptions = [
      'فروش مشمول ثبت‌شده ۱۰٬۰۰۰ میلیون ریال و مالیات فروش ۹۰۰ میلیون ریال است؛ پس از برگشت معتبر ۱٬۰۰۰ میلیون ریالی با مالیات ۹۰ میلیون ریال، فروش خالص ۹٬۰۰۰ و مالیات فروش خالص ۸۱۰ میلیون ریال می‌شود.',
      'برگشت فروش را نادیده بگیر و مالیات فروش را ۹۰۰ میلیون ریال نگه دار.',
      'کل مبلغ برگشت را بدون بررسی صورتحساب مرجع از فروش کسر کن.',
    ];
    const returnOptions = [
      'برگشت فروش ۱٬۰۰۰ میلیون ریالی با صورتحساب ارجاعی معتبر به صورتحساب اصلی و ثبت متناظر خریدار پشتیبانی شده است؛ مالیات فروش ۹۰ میلیون ریال از مالیات فروش دوره کسر می‌شود.',
      'هر صورتحساب برگشت از فروش بدون شماره مرجع پذیرفته است.',
      'ثبت برگشت در دفاتر فروشنده به‌تنهایی برای پذیرش کافی است.',
    ];
    const purchaseOptions = [
      'اعتبار قابل پذیرش ۵۴۰ میلیون ریال است: خرید مرتبط با فروش مشمول ۳۶۰ و ماشین‌آلات خط تولید ۱۸۰. مالیات خرید مختص فعالیت معاف ۹۰ و صورتحساب فاقد تطبیق/اعتبارسنجی ۶۰، فعلاً اعتبار قابل کسر نیست؛ خالص مالیات پرداختنی ۸۱۰ منهای ۵۴۰ برابر ۲۷۰ میلیون ریال است.',
      'تمام ۶۹۰ میلیون ریال اعتبار ادعایی بدون بررسی نوع مصرف و اعتبار صورتحساب پذیرفته شود.',
      'هیچ‌یک از مالیات‌های خرید، حتی ماشین‌آلات خط تولید، قابل کسر نیست.',
    ];
    const conclusions = [
      'اظهارنامه پیشنهادی: مالیات فروش پس از برگشت ۸۱۰؛ اعتبار خرید قابل پذیرش ۵۴۰؛ خالص بدهی دوره ۲۷۰ میلیون ریال. اعتبار مربوط به فعالیت معاف و صورتحساب فاقد احراز، تا زمان احراز شرایط ماده ۸ پذیرفته نمی‌شود؛ اعتبار ماشین‌آلات خط تولید طبق تبصره ۴ ماده ۸ حتی با فعالیت همزمان معاف و مشمول قابل کسر/تهاتر/استرداد است. این جمع‌بندی مشروط به صحت مدارک و عدم ثبت تکراری است.',
      'مالیات فروش خالص ۸۱۰ است اما کل اعتبار ادعایی ۶۹۰ بدون رسیدگی پذیرفته می‌شود.',
      'به دلیل داشتن فعالیت معاف، تمام اعتبار خرید از جمله ماشین‌آلات خط تولید رد می‌شود.',
    ];
    return Card(
      key: const ValueKey('city-vat-audit-case'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('رسیدگی مالیات بر ارزش افزوده | پرونده ۱۴۰۵-۰۳۴',
            style: TextStyle(color: gold, fontWeight: FontWeight.w900, fontSize: 15)),
          const Text('شرکت پخش و تولید سپهر؛ فروش مشمول و فعالیت معاف هم‌زمان، برگشت فروش، اعتبار خرید و ماشین‌آلات خط تولید را بررسی کن.',
            style: TextStyle(fontSize: 11, height: 1.8)),
          const Divider(),
          const Text('شش مدرک پرونده را بررسی کن', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          ...docs.asMap().entries.map((e) => CheckboxListTile(
            key: ValueKey('city-vat-document-${e.key}'),
            value: _isCaseDocumentReviewed(_reviewedVatDocuments, e.value.$1),
            onChanged: (v) => _setCaseDocumentReviewed(_reviewedVatDocuments, e.value.$1, v),
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(e.value.$1, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
            subtitle: Text(e.value.$2, style: const TextStyle(fontSize: 11, height: 1.5)),
          )),
          const Divider(),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-vat-sales'), value: _restoredDecisionValue('city-vat-sales', _vatSales), isExpanded: true,
            decoration: const InputDecoration(labelText: '۱) محاسبه مالیات فروش', border: OutlineInputBorder()),
            items: salesOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _vatSales = v); _saveDecisionAnswer('city-vat-sales', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-vat-returns'), value: _restoredDecisionValue('city-vat-returns', _vatReturns), isExpanded: true,
            decoration: const InputDecoration(labelText: '۲) پذیرش برگشت از فروش', border: OutlineInputBorder()),
            items: returnOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _vatReturns = v); _saveDecisionAnswer('city-vat-returns', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-vat-purchases'), value: _restoredDecisionValue('city-vat-purchases', _vatPurchases), isExpanded: true,
            decoration: const InputDecoration(labelText: '۳) اعتبار مالیاتی خرید', border: OutlineInputBorder()),
            items: purchaseOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 6, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _vatPurchases = v); _saveDecisionAnswer('city-vat-purchases', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-vat-conclusion'), value: _restoredDecisionValue('city-vat-conclusion', _vatConclusion), isExpanded: true,
            decoration: const InputDecoration(labelText: '۴) جمع‌بندی اظهارنامه دوره', border: OutlineInputBorder()),
            items: conclusions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 6, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _vatConclusion = v); _saveDecisionAnswer('city-vat-conclusion', v); },
            ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const ValueKey('city-check-vat-audit-case'),
            onPressed: _checkVatAuditCase,
            icon: const Icon(Icons.receipt_long_rounded),
            label: const Text('محاسبه اعتبار و تنظیم گزارش')),
          if (vatAuditFeedback != null) ...[
            const SizedBox(height: 8),
            Text(vatAuditFeedback!, style: const TextStyle(height: 1.8, fontWeight: FontWeight.w700)),
          ],
          if (vatAuditCaseSolved)
            const Text('گزارش آموزشی در بخش آخرین گزارش ذخیره شد.',
              style: TextStyle(color: gold, fontSize: 11)),
          TextButton(
            onPressed: () => setState(() => vatAuditCaseOpen = false),
            child: const Text('بازگشت به اداره'),
          ),
        ]),
      ),
    );
  }

  void _openInvoiceNetworkCase() {
    _markCaseStarted('city-open-invoice-network-case');
    setState(() {
      invoiceNetworkCaseOpen = true; invoiceNetworkCaseSolved = false;
      lossCompanyCaseOpen = false; relatedPartyCaseOpen = false;
      taxCrimeCaseOpen = false; exceptionalReviewOpen = false;
      councilReviewOpen = false; taxBoardCaseOpen = false;
      objectionCaseOpen = false; documentAuditOpen = false;
      complexAuditCaseOpen = false; forensicAuditCaseOpen = false;
      taxAdjustmentCaseOpen = false; practicalCaseOpen = false;
      auditWorksheetOpen = false; auditWorkflowOpen = false; caseOpen = false;
      _reviewedInvoiceNetworkDocuments.clear();
      _invoiceNetworkChain = null; _invoiceNetworkPayment = null;
      _invoiceNetworkConclusion = null; _invoiceNetworkInventory = null; _invoiceNetworkSettlement = null; _invoiceNetworkPricing = null; _invoiceNetworkDuplicates = null; _invoiceNetworkStock = null; _invoiceNetworkCost = null; _invoiceNetworkCapacity = null; invoiceNetworkFeedback = null;
      feedback = null;
    });
  }

  Future<void> _checkInvoiceNetworkCase() async {
    const chain = 'زنجیره ثبت‌شده: تولیدکننده آریا ← واسطه تجارت‌گستر ← خریدار پارس. شماره مالیاتی ۲۲ کاراکتری هر صورتحساب و شماره صورتحساب مرجع در اصلاحی/ابطالی را کنترل کن؛ صورتحساب ردشده خریدار را بدون سند ارجاعی، باطل فرض نکن.';
    const payment = 'از حساب پارس ۱٬۱۵۰ به تجارت‌گستر و از آنجا ۱٬۱۲۰ به آریا منتقل شده؛ اختلاف ۳۰ میلیون ریال باید از نظر کارمزد، بدهی، تهاتر یا گردش برگشتی مستند شود. پرداخت بانکی به‌تنهایی ماهیت معامله را ثابت نمی‌کند.';
    const settlement = 'تطبیق تهاتر، برگشت و انتقال کالا (مبالغ میلیون ریال): پارس از فاکتور ۱٬۱۵۰ تجارت‌گستر، کالای ۱۰۰ را با حواله برگشت و صورتحساب اصلاحی ارجاعی معتبر به فروشنده بازگردانده است؛ فروش خالص این حلقه ۱٬۰۵۰ می‌شود، مشروط به انطباق ثبت دو طرف و دوره. تجارت‌گستر از بدهی ۱٬۱۲۰ خود به آریا، مبلغ ۸۰ طلب قطعی و سررسیدشده آریا بابت خدمت مستقل مستند را طبق توافق تهاتر امضا‌شده کسر کرده و ۱٬۰۴۰ از بانک پرداخته است؛ تهاتر را هم‌زمان دریافت و پرداخت نقدی یا هزینه خرید کالا ثبت نکن. انتقال ۲۰۰ کالای امانی بین انبارهای وابسته بدون انتقال مالکیت، فروش نیست؛ رسید و حواله امانی و مالکیت را جدا ثبت کن. کنترل کن برگشت کالا واقعاً دریافت و در انبار ثبت شده، صورتحساب اصلاحی به اصل ارجاع دارد، تهاتر دوطرفه و قانونی/قراردادی است و قیمت معامله با شرایط واقعی، تخفیف و خدمات قابل اثبات سازگار است. انتقال انبار، تهاتر و برگشت نباید در فروش، خرید، موجودی یا اعتبار مالیاتی دوباره‌شماری شود.';
    const pricing = 'بررسی قیمت‌گذاری و سود ناخالص (مبالغ میلیون ریال): بهای خرید تجارت‌گستر از آریا ۱٬۱۲۰ و فروش به پارس ۱٬۱۵۰ است؛ سود ناخالص پیش از هزینه‌های عملیاتی ۳۰، افزایش نسبت به بهای خرید حدود ۲٫۶۸٪ و حاشیه سود نسبت به فروش حدود ۲٫۶۱٪ است. این درصد به‌تنهایی نه متعارف بودن قیمت را ثابت می‌کند و نه غیرمتعارف بودن آن را. قراردادها، تاریخ و شرایط بازار، کیفیت و مقدار، تخفیف و برگشت، هزینه حمل و بیمه، مهلت پرداخت و اعتبار، خدمات واقعی واسطه، ریسک مالکیت و مقایسه معاملات همسان مستقل را بررسی کن. اگر تخفیف ۵٪ بر فروش ۱٬۱۵۰ اعمال شده باشد، مبلغ آن ۵۷٫۵ است و باید روشن شود آیا در قیمت نهایی/صورتحساب و ثبت هر دو طرف منعکس شده یا نه؛ آن را دوباره از مبلغ فروش کسر نکن. رابطه وابستگی به‌تنهایی موجب رد معامله یا هزینه نیست؛ تعدیل مالیاتی فقط با احراز شرایط قانونی، مستندات و روش قابل دفاع انجام می‌شود.';
    const duplicates = 'کنترل تکرار و ابطال صورتحساب (مبالغ میلیون ریال): در خروجی دریافت‌شده، یک صورتحساب فروش ۷۰۰ میلیون ریالی با شناسه مالیاتی یکسان دو بار در فایل تجمیعی ظاهر شده؛ مبلغ معامله ۷۰۰ است، نه ۱٬۴۰۰، مگر دو رویداد مستقل با شناسه و اسناد مستقل اثبات شود. یک صورتحساب ۲۵۰ میلیون ریالی نیز در دفاتر باطل ثبت شده، اما سند ارجاعی ابطال/اصلاح و وضعیت کارپوشه ارائه نشده؛ صرف ثبت داخلی برای حذف فروش کافی نیست. صورتحساب خرید ۴۰۰ میلیون ریالی در دفاتر خریدار ثبت شده ولی فروشنده آن را در گزارش خود ندارد؛ تأیید طرفین، شناسه، تاریخ، تحویل کالا، پرداخت و دوره را تطبیق کن. شناسه یکسان در دو نسخه استخراجی را دوباره‌شماری نکن؛ اما صورتحساب مستقل، اصلاحی، برگشت یا فروش واقعی را بدون بررسی وضعیت و مستندات حذف نکن. ثبت فروش و خرید متناظر در دفاتر دو طرف، دو معامله مستقل نیست؛ هر طرف را از منظر خودش و سپس تطبیق متقابل بررسی کن.';
    const stock = 'رسیدگی موجودی و برش زمانی (مبالغ میلیون ریال): موجودی اول دوره ۵۰۰، خرید قطعی تحویل‌شده ۱٬۲۰۰، برگشت خرید ۱۰۰، خروج فروش/مصرف ۱٬۰۰۰ و موجودی دفتری پایان دوره ۶۰۰ است؛ محاسبه ۵۰۰+۱٬۲۰۰−۱۰۰−۱٬۰۰۰=۶۰۰. شمارش فیزیکی ۵۵۰ است؛ کسری اولیه ۵۰ فقط پس از شمارش مجدد، بررسی واحد سنجش، ضایعات مجاز، حواله‌های ثبت‌نشده و کالای امانی/در راه تحلیل می‌شود. از خرید ۱٬۲۰۰، مبلغ ۱۵۰ کالای در راه است که تا تاریخ گزارش تحویل و انتقال کنترل/مالکیت آن احراز نشده؛ آن را بدون بررسی قرارداد و شرایط تحویل به موجودی تحویل‌شده اضافه نکن. کالای امانی ۸۰ متعلق به شرکت دیگر در انبار موجود است و موجودی شرکت محسوب نمی‌شود؛ کالای امانی شرکت نزد دیگران ۶۰ نیز با تأییدیه امین پیگیری می‌شود. یک حواله خروج ۴۰ ثبت انبار دارد ولی در دفتر فروش ثبت نشده؛ باید سفارش، تحویل، صورتحساب، برگشت، مصرف داخلی و زمان شناسایی بررسی شود و خودکار فروش پنهان تلقی نشود. اختلاف ۵۰، کالای در راه ۱۵۰، امانی ۸۰ و ۶۰ و حواله ۴۰ را با هم جمع یا تهاتر نکن؛ هرکدام ماهیت و اثر جداگانه دارد.';
    const cost = 'تطبیق بهای تمام‌شده تولید (مبالغ میلیون ریال): مواد اولیه اول دوره ۲۰۰، خرید خالص تحویل‌شده ۱٬۰۰۰، مواد قابل مصرف ۱٬۲۰۰ است. مصرف استاندارد برای تولید واقعی ۸۰۰ واحد، ۹۰۰ و مصرف واقعی ثبت‌شده ۹۶۰ است؛ انحراف مصرف ۶۰ نامساعد است، اما ابتدا ضایعات عادی، افت مجاز، دوباره‌کاری و حواله‌های بین خطوط را تفکیک کن. موجودی مواد پایان دوره طبق کارت ۲۴۰ است؛ معادله ۲۰۰+۱٬۰۰۰−۹۶۰=۲۴۰. تولید در جریان ساخت اول دوره ۱۰۰، هزینه تبدیل ۴۰۰ و انتقال به کالای ساخته‌شده ۴۲۰ است؛ مانده در جریان ساخت ۸۰ می‌شود. کالای ساخته‌شده اول دوره ۱۵۰، انتقال از تولید ۴۲۰، بهای کالای آماده فروش ۵۷۰ و خروج فروش ۴۵۰ است؛ مانده پایان دوره ۱۲۰. اختلاف مصرف استاندارد و واقعی ۶۰ را مستقیم هزینه مردود یا فروش پنهان تلقی نکن؛ رسید مواد، حواله مصرف، برگشت به انبار، گزارش تولید، ضایعات، محصول معیوب، ظرفیت بلااستفاده و ثبت انتقال بین مراحل را تطبیق بده. هزینه تبدیل شامل دستمزد مستقیم و سربار تولید قابل انتساب است؛ هزینه‌های اداری/فروش را بی‌دلیل وارد بهای ساخت نکن. ضایعات غیرعادی و هزینه‌های فاقد ارتباط با تولید را جداگانه بررسی کن؛ یک هزینه را هم‌زمان در مواد مصرفی و سربار دوباره منظور نکن.';
    const capacity = 'تحلیل ظرفیت و سربار تولید (مبالغ میلیون ریال): ظرفیت عادی ماهانه خط ۱٬۰۰۰ واحد و تولید واقعی ۷۰۰ واحد است؛ سربار ثابت واقعی ۵۰۰، نرخ سربار ثابت بر مبنای ظرفیت عادی ۰٫۵ میلیون ریال برای هر واحد و سهم تخصیص‌یافته به تولید ۳۵۰ میلیون ریال است؛ ۱۵۰ میلیون ریال سربار ثابت جذب‌نشده باید جداگانه با علت توقف و رویه حسابداری یکنواخت بررسی شود. سربار متغیر ۲۸۰ میلیون ریال برای ۷۰۰ واحد، معادل ۰٫۴ میلیون ریال برای هر واحد است؛ سربار تخصیص‌یافته ثابت و متغیر جمعاً ۶۳۰ میلیون ریال یا ۰٫۹ میلیون ریال به ازای هر واحد می‌شود. از توقف ۱۰۰ ساعته، ۴۰ ساعت تعمیرات برنامه‌ریزی‌شده، ۲۰ ساعت خرابی ناگهانی و ۴۰ ساعت نبود سفارش ثبت شده؛ علت، مسئولیت، بیمه و آثار هرکدام را جدا کن. مخارج تعمیر ۹۰ شامل ۵۵ تعمیر و نگهداری عادی و ۳۵ تعویض/ارتقای اساسی است؛ بند ۲۰ ماده ۱۴۸ صراحتاً تعمیر و نگهداری و قطعات یدکی غیر اساسی را نام می‌برد، پس ماهیت ۳۵ را بدون بررسی سرمایه‌ای/اساسی بودن، خودکار هزینه جاری تلقی نکن. سربار جذب‌نشده نیز صرفاً به دلیل توقف، خودکار مردود نیست؛ ارتباط با فعالیت، اسناد، دوره، استاندارد حسابداری مربوط و شرایط ماده ۱۴۷ را بررسی کن. این روش تخصیص یک محاسبه آموزشی بر مبنای ظرفیت عادی است و حکم صریح مستقل ماده ۱۴۷ یا ۱۴۸ درباره فرمول جذب سربار محسوب نمی‌شود.';
    const conclusion = 'مدارک فعلی برای احراز کامل نقش واسطه کافی نیست: تحویل مستقیم کالا از آریا به پارس ثبت شده، اما اسناد انبار/حمل تجارت‌گستر ارائه نشده و نشانی و مدیر تماس مشترک قرینه بررسی است. باید اصالت معامله، اختیار و نقش واقعی واسطه، تحویل، اصلاح/ابطال صورتحساب و جریان وجوه تکمیل شود؛ فعلاً نه معامله صوری و نه جرم قطعی اعلام نشود.';
    const inventory = 'تطبیق معاملات وابسته و بهای تمام‌شده (مبالغ میلیون ریال): آریا ۱٬۱۲۰ به تجارت‌گستر و تجارت‌گستر ۱٬۱۵۰ به پارس صورتحساب کرده است؛ در ثبت‌های متقابل، خرید تجارت‌گستر از آریا ۱٬۱۲۰ و فروش آن به پارس ۱٬۱۵۰ درج شده؛ تفاوت ۳۰ میلیون ریالی حاشیه ناخالص معامله است، نه هزینه جداگانه اثبات‌شده. در انبار پارس، رسید ۱٬۱۵۰ ثبت شده ولی خروج ۱٬۰۵۰ و مانده ۱۰۰ با شمارش فیزیکی تطبیق دارد. تجارت‌گستر باید نقش واقعی خود را با خرید و فروش، مالکیت کالا/ریسک، انبار یا حمل، قیمت‌گذاری و خدمت مستقل مستند کند؛ حاشیه ۳۰ را با قرارداد، قیمت‌گذاری، تخفیف و نقش واقعی واسطه بررسی کن؛ آن را هزینه حمل جداگانه فرض نکن. تطبیق دوطرفه مانده حساب‌ها، فاکتورهای هر دو شرکت، حواله‌های انبار، بارنامه، بهای خرید، موجودی اول و پایان دوره، برگشت و تعدیلات را انجام بده. اختلاف موجودی یا بهای تمام‌شده به‌تنهایی اثبات فروش پنهان یا معامله صوری نیست؛ اثر مالیاتی فقط پس از تعیین مالکیت، تحویل، دوره شناسایی و اسناد قابل قبول ارزیابی می‌شود. از یک فاکتور یا خرید در دو دفتر، هزینه یا اعتبار را دوباره‌پذیرش نکن.';
    final correct = _reviewedInvoiceNetworkDocuments.length == 24 &&
      _invoiceNetworkChain == chain && _invoiceNetworkPayment == payment &&
      _invoiceNetworkConclusion == conclusion &&
      _invoiceNetworkInventory == inventory &&
      _invoiceNetworkSettlement == settlement &&
      _invoiceNetworkPricing == pricing &&
      _invoiceNetworkDuplicates == duplicates &&
      _invoiceNetworkStock == stock &&
      _invoiceNetworkCost == cost && _invoiceNetworkCapacity == capacity;
    final report = [
      'گزارش آموزشی ردیابی زنجیره معاملات | پرونده ۱۴۰۵-۰۳۳ | شبکه آریا، تجارت‌گستر و پارس',
      'زنجیره صورتحساب: آریا ← تجارت‌گستر ← پارس. شماره منحصر به فرد مالیاتی و ارجاع صورتحساب‌های اصلاحی/ابطالی باید برای هر حلقه جداگانه تطبیق شود.',
      'جریان وجوه: ۱٬۱۵۰ میلیون ریال از پارس به تجارت‌گستر و ۱٬۱۲۰ میلیون ریال از تجارت‌گستر به آریا؛ اختلاف ۳۰ میلیون ریال نیازمند مستندات ماهوی است.',
      'قرائن: تحویل مستقیم کالا از آریا به پارس، نبود اسناد حمل/انبار واسطه، نشانی و مدیر تماس مشترک. این موارد قرینه تحقیق‌اند نه اثبات مستقل معامله صوری.',
      'اقدام پیشنهادی: اخذ قراردادها، سفارش‌ها، اسناد حمل و انبار، تأییدیه طرفین، گردش کامل بانکی، وضعیت صورتحساب‌ها در کارپوشه و توضیح اختلاف وجوه؛ سپس ارزیابی نقش واقعی واسطه و آثار مالیاتی.',
      'تهاتر و برگشت: برگشت مستند ۱۰۰ از فروش ۱٬۱۵۰، فروش خالص ۱٬۰۵۰؛ تهاتر ۸۰ از بدهی ۱٬۱۲۰ و پرداخت بانکی ۱٬۰۴۰؛ انتقال ۲۰۰ کالای امانی بدون انتقال مالکیت، فروش محسوب نشده است. ثبت متقابل، صورتحساب اصلاحی ارجاعی و گردش انبار باید تطبیق شود.',
      'تطبیق معاملات وابسته و موجودی: خرید تجارت‌گستر از آریا ۱٬۱۲۰ و فروش آن به پارس ۱٬۱۵۰ ثبت شده؛ حاشیه ناخالص ۳۰ میلیون ریالی بین خرید ۱٬۱۲۰ و فروش ۱٬۱۵۰ باید با نقش واقعی واسطه و اسناد قیمت‌گذاری بررسی شود. در پارس، رسید ۱٬۱۵۰، خروج ۱٬۰۵۰ و موجودی ۱۰۰ با شمارش فیزیکی تطبیق دارد. مالکیت کالا، ریسک، تحویل، نقش واسطه، مانده دوطرفه و بهای تمام‌شده باید با دفاتر و اسناد انبار بررسی شوند؛ مغایرت به‌تنهایی اثبات فروش پنهان نیست.',
      'قیمت‌گذاری: بهای خرید ۱٬۱۲۰ و فروش ۱٬۱۵۰؛ سود ناخالص ۳۰، افزایش روی بهای خرید حدود ۲٫۶۸٪ و حاشیه روی فروش حدود ۲٫۶۱٪ است. تخفیف فرضی ۵٪ برابر ۵۷٫۵ است و فقط در صورت احراز، مطابق صورتحساب و ثبت دوطرفه اعمال می‌شود. بدون داده همسان بازار، غیرمتعارف بودن قیمت نتیجه‌گیری نمی‌شود.',
      'کنترل تکرار و ابطال: صورتحساب ۷۰۰ با شناسه یکسان در دو نسخه استخراجی فقط یک بار شمارش می‌شود؛ صورتحساب ۲۵۰ تا مشاهده ارجاع ابطال/اصلاح و وضعیت کارپوشه از فروش حذف نمی‌شود؛ اختلاف خرید ۴۰۰ در گزارش فروشنده با تأییدیه، تحویل، پرداخت و دوره بررسی می‌شود.',
      'موجودی و برش زمانی: موجودی دفتری ۶۰۰ (۵۰۰+۱٬۲۰۰−۱۰۰−۱٬۰۰۰)، شمارش فیزیکی ۵۵۰ و اختلاف اولیه ۵۰ است. کالای در راه ۱۵۰ تا احراز شرایط تحویل جدا می‌ماند؛ امانی دیگران ۸۰ دارایی شرکت نیست و امانی شرکت نزد دیگران ۶۰ با تأییدیه پیگیری می‌شود. حواله خروج ۴۰ ثبت‌نشده در فروش باید با سفارش، تحویل، صورتحساب و مصرف داخلی بررسی شود؛ اختلاف موجودی به‌تنهایی فروش پنهان نیست.',
      'بهای تمام‌شده تولید: مواد قابل مصرف ۱٬۲۰۰ و مصرف واقعی ۹۶۰؛ مانده مواد ۲۴۰. انحراف مصرف واقعی از استاندارد ۶۰ نامساعد است و باید با ضایعات، دوباره‌کاری و حواله‌ها بررسی شود. در جریان ساخت پایان دوره ۸۰ و کالای ساخته‌شده پایان دوره ۱۲۰ است؛ هزینه تبدیل و انتقال تولید نباید دوباره‌شماری شود.',
      'ظرفیت و سربار: ظرفیت عادی ۱٬۰۰۰ واحد، تولید واقعی ۷۰۰؛ از سربار ثابت ۵۰۰، مبلغ ۳۵۰ تخصیص و ۱۵۰ جذب‌نشده است. سربار متغیر ۲۸۰ و مجموع سربار تخصیص‌یافته ۶۳۰ (۰٫۹ به ازای هر واحد) است. توقف ۱۰۰ ساعت شامل ۴۰ ساعت تعمیر برنامه‌ریزی‌شده، ۲۰ ساعت خرابی و ۴۰ ساعت نبود سفارش است. از مخارج تعمیر ۹۰، مبلغ ۵۵ عادی و ۳۵ اساسی/ارتقایی است؛ تفکیک و مستندسازی شود. فرمول ظرفیت عادی، روش حسابداری آموزشی است و حکم صریح مستقل مالیاتی تلقی نمی‌شود؛ پذیرش هزینه بر پایه ماده ۱۴۷ و بند ۲۰ ماده ۱۴۸ و ماهیت واقعی هر قلم بررسی می‌شود.',
      'نتیجه: با مدارک فعلی برای انتساب معامله صوری یا جرم کفایت وجود ندارد. رد صورتحساب توسط خریدار به‌تنهایی آن را باطل نمی‌کند و باید صورتحساب ارجاعی و وضعیت سامانه بررسی شود.',
      'مبنای آموزشی: بررسی دفاتر و اسناد مرتبط در چارچوب ماده ۲۲۹ قانون مالیات‌های مستقیم و کنترل صورتحساب‌های الکترونیکی طبق قانون پایانه‌های فروشگاهی و سامانه مؤدیان. این گزارش یافته حسابرسی و مسیر تکمیل رسیدگی را نشان می‌دهد و به‌تنهایی اعلام جرم یا انتساب مسئولیت کیفری نیست.',
    ].join('\n');
    setState(() {
      invoiceNetworkCaseSolved = correct;
      invoiceNetworkFeedback = correct
        ? 'تحلیل درست است. زنجیره و جریان وجوه را ردیابی کردی و قرائن را با اثبات قطعی اشتباه نگرفتی. گزارش ذخیره شد.'
        : 'مدارک را کامل بررسی کن؛ شماره صورتحساب و ارجاعات، مسیر پول، تحویل واقعی و قرائن ارتباط اشخاص را از هم تفکیک کن.';
      if (correct) {
        lastAuditReport = report;
        _recordActiveCaseCompletion(report);
      }
    });
    if (correct) await _persistProgress();
  }

  Widget _invoiceNetworkCasePanel() {
    const docs = [
      ('پرونده هویتی و ارتباط اشخاص', 'آریا، تجارت‌گستر و پارس؛ دو شرکت نشانی ثبتی یکسان و مدیر تماس مشترک دارند. این موضوع به‌تنهایی اثبات‌کننده صوری بودن نیست.'),
      ('صورتحساب فروش آریا', 'صورتحساب الکترونیکی نوع اول به مبلغ ۱٬۱۲۰ میلیون ریال برای تجارت‌گستر؛ شماره مالیاتی ۲۲ کاراکتری و وضعیت کارپوشه قابل استعلام است.'),
      ('صورتحساب فروش تجارت‌گستر', 'صورتحساب ۱٬۱۵۰ میلیون ریالی برای پارس؛ خریدار آن را رد کرده اما صورتحساب ارجاعی اصلاحی/ابطالی در پرونده ارائه نشده است.'),
      ('رسید انبار و بارنامه', 'پارس تحویل مستقیم ۱٬۱۵۰ میلیون ریال کالا از آریا را ثبت کرده؛ تجارت‌گستر سند انبار یا حمل مستقل ارائه نکرده است.'),
      ('گردش حساب بانکی', 'پارس ۱٬۱۵۰ به تجارت‌گستر و تجارت‌گستر ۱٬۱۲۰ به آریا پرداخته؛ اختلاف ۳۰ میلیون ریال توضیح مستند ندارد.'),
      ('قراردادها و مکاتبات', 'قرارداد واسطه‌گری و مکاتبات موجود است، اما شرح خدمت، مسئولیت حمل و مبنای کارمزد به‌طور کامل روشن نیست.'),
      ('دفاتر معین و تأییدیه مانده حساب‌های متقابل', 'مانده حساب‌های دریافتنی و پرداختنی هر سه شرکت را در تاریخ واحد تطبیق بده؛ ثبت یک‌طرفه، تهاتر، تسویه و مانده باز را تفکیک کن.'),
      ('کاردکس انبار و صورت‌جلسه شمارش فیزیکی', 'رسید و حواله خروج، برگشت، انتقال بین انبارها، موجودی اول و پایان دوره و شمارش فیزیکی را به تفکیک کالا تطبیق بده.'),
      ('فاکتور خرید، هزینه حمل و محاسبه بهای تمام‌شده', 'فاکتورهای خرید و فروش، هزینه حمل/کارمزد، مالکیت و ریسک کالا و مبنای تخصیص بهای تمام‌شده را بررسی کن؛ یک قلم را دوباره‌شماری نکن.'),
      ('صورتحساب اصلاحی، برگشت فروش و رسید برگشت کالا', 'برگشت ۱۰۰ میلیون ریالی از فاکتور ۱٬۱۵۰ را با شماره مرجع، تأیید طرفین، رسید انبار و ثبت دوطرفه تطبیق بده.'),
      ('توافق تهاتر و اسناد تسویه بین‌شرکتی', 'تهاتر ۸۰ میلیون ریالی طلب خدمت مستقل آریا با بدهی تجارت‌گستر را با توافق امضاشده، سررسید، دفاتر دو طرف و پرداخت باقیمانده ۱٬۰۴۰ تطبیق بده.'),
      ('حواله انتقال کالای امانی بین انبارهای وابسته', 'انتقال ۲۰۰ میلیون ریالی کالای امانی را با مالکیت، حواله خروج و رسید مقصد بررسی کن؛ جابه‌جایی فیزیکی بدون انتقال مالکیت را فروش تلقی نکن.'),
      ('قرارداد قیمت‌گذاری، فهرست تخفیف‌ها و مقایسه معاملات همسان', 'قیمت، مقدار، کیفیت، تاریخ، مهلت پرداخت، تخفیف، برگشت، حمل، بیمه و خدمت واسطه را با معاملات همسان و شرایط بازار مقایسه کن؛ وابستگی به‌تنهایی اثبات عدم‌انصاف قیمت نیست.'),
      ('خروجی خام سامانه و فایل تجمیعی صورتحساب‌ها', 'یک صورتحساب ۷۰۰ میلیون ریالی با شناسه مالیاتی یکسان در دو فایل استخراجی تکرار شده؛ فایل خام، زمان استخراج، شناسه یکتا و رکوردهای منبع را نگه دار.'),
      ('سوابق ابطال/اصلاح و کارپوشه فروشنده و خریدار', 'صورتحساب ۲۵۰ میلیون ریالی در دفتر باطل شده اما ارجاع ابطال/اصلاح و وضعیت کارپوشه ارائه نشده؛ خرید ۴۰۰ میلیون ریالی نیز بین گزارش خریدار و فروشنده اختلاف دارد.'),
      ('اسناد تحویل، حواله انبار و تأییدیه طرف معامله', 'برای اختلاف ۴۰۰، سفارش، تحویل، حمل، پرداخت، تأییدیه طرفین و دوره شناسایی را تطبیق بده؛ عدم درج در گزارش طرف مقابل به‌تنهایی اثبات معامله صوری نیست.'),
      ('کاردکس، شمارش فیزیکی و صورت‌جلسه کسری موجودی', 'موجودی اول ۵۰۰، خرید تحویل‌شده ۱٬۲۰۰، برگشت خرید ۱۰۰ و خروج ۱٬۰۰۰؛ مانده دفتری ۶۰۰ و شمارش فیزیکی ۵۵۰ است.'),
      ('اسناد کالای در راه و شرایط تحویل', 'از خرید ۱٬۲۰۰، مبلغ ۱۵۰ تا تاریخ گزارش تحویل نشده؛ قرارداد، بارنامه، بیمه و شرط انتقال کنترل/مالکیت را بررسی کن.'),
      ('رسید و حواله کالای امانی و تأییدیه امین', 'کالای امانی دیگران ۸۰ در انبار شرکت و کالای شرکت ۶۰ نزد امین است؛ مالکیت و موجودی دو طرف را جداگانه تأیید کن.'),
      ('حواله خروج ثبت‌شده بدون ثبت فروش', 'حواله خروج ۴۰ ثبت انبار دارد اما در دفتر فروش نیامده؛ سفارش، تحویل، صورتحساب، مصرف داخلی، ضایعات و برگشت را بررسی کن.'),
      ('کارت مواد اولیه، رسید خرید و حواله مصرف خط تولید', 'مواد اول دوره ۲۰۰، خرید خالص ۱٬۰۰۰، مصرف واقعی ۹۶۰ و مانده مواد ۲۴۰؛ استاندارد مصرف ۹۰۰ برای تولید واقعی ۸۰۰ واحد است.'),
      ('گزارش تولید، ضایعات و محصول معیوب', 'گزارش تولید واقعی، ضایعات عادی/غیرعادی، افت مجاز، دوباره‌کاری و محصول معیوب را با حواله مصرف تطبیق بده.'),
      ('کاربرگ بهای تبدیل و کارت کالای در جریان ساخت', 'در جریان ساخت اول دوره ۱۰۰، هزینه تبدیل ۴۰۰ و انتقال به کالای ساخته‌شده ۴۲۰؛ مانده پایان دوره ۸۰ است.'),
      ('کاردکس کالای ساخته‌شده و حواله فروش', 'کالای ساخته‌شده اول دوره ۱۵۰، انتقال از تولید ۴۲۰، آماده فروش ۵۷۰، خروج فروش ۴۵۰ و مانده پایان دوره ۱۲۰ است.'),
      ('گزارش ظرفیت عادی، ساعات توقف و کاربرگ سربار', 'ظرفیت عادی ۱٬۰۰۰ واحد، تولید واقعی ۷۰۰؛ سربار ثابت ۵۰۰، سربار متغیر ۲۸۰؛ توقف ۱۰۰ ساعت به تفکیک تعمیر برنامه‌ریزی‌شده، خرابی و نبود سفارش؛ مخارج تعمیر ۹۰ شامل ۵۵ عادی و ۳۵ اساسی/ارتقایی.'),
    ];
    const chainOptions = [
      'زنجیره ثبت‌شده: تولیدکننده آریا ← واسطه تجارت‌گستر ← خریدار پارس. شماره مالیاتی ۲۲ کاراکتری هر صورتحساب و شماره صورتحساب مرجع در اصلاحی/ابطالی را کنترل کن؛ صورتحساب ردشده خریدار را بدون سند ارجاعی، باطل فرض نکن.',
      'صورتحساب ردشده خودبه‌خود باطل است و نیازی به بررسی شماره مرجع یا وضعیت سامانه نیست.',
      'وجود نشانی مشترک یعنی هر سه شرکت یک مؤدی و معامله قطعاً صوری است.',
    ];
    const paymentOptions = [
      'از حساب پارس ۱٬۱۵۰ به تجارت‌گستر و از آنجا ۱٬۱۲۰ به آریا منتقل شده؛ اختلاف ۳۰ میلیون ریال باید از نظر کارمزد، بدهی، تهاتر یا گردش برگشتی مستند شود. پرداخت بانکی به‌تنهایی ماهیت معامله را ثابت نمی‌کند.',
      'تمام ۱٬۱۵۰ میلیون ریال قطعاً درآمد تجارت‌گستر است و پرداخت بعدی اهمیتی ندارد.',
      'اختلاف ۳۰ میلیون ریال اثبات قطعی پول‌شویی یا فرار مالیاتی است.',
    ];
    const conclusions = [
      'مدارک فعلی برای احراز کامل نقش واسطه کافی نیست: تحویل مستقیم کالا از آریا به پارس ثبت شده، اما اسناد انبار/حمل تجارت‌گستر ارائه نشده و نشانی و مدیر تماس مشترک قرینه بررسی است. باید اصالت معامله، اختیار و نقش واقعی واسطه، تحویل، اصلاح/ابطال صورتحساب و جریان وجوه تکمیل شود؛ فعلاً نه معامله صوری و نه جرم قطعی اعلام نشود.',
      'به دلیل نشانی مشترک، تمام صورتحساب‌ها صوری و همه مدیران مجرم هستند.',
      'چون پول از حساب بانکی عبور کرده، تمام معاملات واقعی و بدون نیاز به رسیدگی هستند.',
    ];
    return Card(
      key: const ValueKey('city-invoice-network-case'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('ردیابی زنجیره معاملات | پرونده ۱۴۰۵-۰۳۳',
            style: TextStyle(color: gold, fontWeight: FontWeight.w900, fontSize: 15)),
          const Text('شبکه آریا، تجارت‌گستر و پارس؛ سه شخصیت حقوقی، صورتحساب‌های زنجیره‌ای و جریان وجوهی که باید از روی اسناد تحلیل شود.',
            style: TextStyle(fontSize: 11, height: 1.8)),
          const Divider(),
          const Text('بیست‌وپنج مدرک پرونده را بررسی کن', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          ...docs.asMap().entries.map((e) => CheckboxListTile(
            key: ValueKey('city-network-document-${e.key}'),
            value: _isCaseDocumentReviewed(_reviewedInvoiceNetworkDocuments, e.value.$1),
            onChanged: (v) => _setCaseDocumentReviewed(_reviewedInvoiceNetworkDocuments, e.value.$1, v),
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(e.value.$1, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
            subtitle: Text(e.value.$2, style: const TextStyle(fontSize: 11, height: 1.5)),
          )),
          const Divider(),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-network-chain'), value: _restoredDecisionValue('city-network-chain', _invoiceNetworkChain), isExpanded: true,
            decoration: const InputDecoration(labelText: '۱) تحلیل زنجیره صورتحساب‌ها', border: OutlineInputBorder()),
            items: chainOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _invoiceNetworkChain = v); _saveDecisionAnswer('city-network-chain', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-network-payment'), value: _restoredDecisionValue('city-network-payment', _invoiceNetworkPayment), isExpanded: true,
            decoration: const InputDecoration(labelText: '۲) ردیابی جریان وجوه', border: OutlineInputBorder()),
            items: paymentOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _invoiceNetworkPayment = v); _saveDecisionAnswer('city-network-payment', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-network-conclusion'), value: _restoredDecisionValue('city-network-conclusion', _invoiceNetworkConclusion), isExpanded: true,
            decoration: const InputDecoration(labelText: '۳) نتیجه و اقدام رسیدگی', border: OutlineInputBorder()),
            items: conclusions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 6, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _invoiceNetworkConclusion = v); _saveDecisionAnswer('city-network-conclusion', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-network-inventory'), isExpanded: true,
            decoration: const InputDecoration(labelText: '۴) تطبیق معاملات وابسته، انبار و بهای تمام‌شده', border: OutlineInputBorder()),
            items: [
              'موجودی پایان دفتری ۶۰۰ و شمارش فیزیکی ۵۵۰ است؛ کسری اولیه ۵۰ را با کالای در راه، امانی، حواله‌ها و شمارش مجدد بررسی کن. انتقال کالای امانی بدون انتقال مالکیت، فروش قطعی نیست.',
              'اختلاف ۳۰ میلیون ریالی قطعاً هزینه قابل قبول است و بدون سند باید ثبت شود؛ موجودی پایان دوره نیز اهمیتی ندارد.',
              'هر اختلاف در مانده شرکت‌های وابسته یا شمارش انبار، اثبات قطعی فروش پنهان و معامله صوری است.',
            ].map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 8, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) => setState(() => _invoiceNetworkInventory = v)),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-network-settlement'), isExpanded: true,
            decoration: const InputDecoration(labelText: '۵) تهاتر، برگشت و انتقال بین‌شرکتی', border: OutlineInputBorder()),
            items: ['برگشت ۱۰۰ با صورتحساب اصلاحی و رسید انبار مستند شود؛ از طلب ۱٬۱۲۰، تهاتر قراردادی ۸۰ کسر و پرداخت نقدی ۱٬۰۴۰ ردیابی شود. انتقال کالای امانی بدون انتقال مالکیت فروش نیست.',
              'برگشت ۱۰۰ بدون صورتحساب ارجاعی و رسید انبار پذیرفته شود؛ تهاتر ۸۰ را فروش نقدی و انتقال کالای امانی را فروش قطعی ثبت کن.',
              'هر تهاتر یا انتقال کالای بین شرکت‌های وابسته، بدون بررسی مالکیت و اسناد، معامله صوری است.',
            ].map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 9, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) => setState(() => _invoiceNetworkSettlement = v)),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-network-pricing'), isExpanded: true,
            decoration: const InputDecoration(labelText: '۶) قیمت‌گذاری، تخفیف و سود ناخالص', border: OutlineInputBorder()),
            items: ['فروش ۱٬۱۲۰ و فروش بعدی ۱٬۱۵۰ به‌تنهایی فقط حاشیه ناخالص ۳۰ را نشان می‌دهد؛ تخفیف ۱۸٪ را با کیفیت، مقدار، شرایط اعتبار، حمل، زمان و کارکرد طرفین مقایسه کن.',
              'چون شرکت‌ها وابسته‌اند، کل سود ۳۰ میلیون ریالی قطعاً درآمد پنهان و قیمت‌گذاری غیرمتعارف است؛ بدون مقایسه و مدرک تعدیل کن.',
              'حاشیه سود ۲٫۶۸٪ به‌تنهایی ثابت می‌کند قیمت کاملاً متعارف است و بررسی تخفیف و شرایط معامله لازم نیست.',
            ].map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 9, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) => setState(() => _invoiceNetworkPricing = v)),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-network-duplicates'), isExpanded: true,
            decoration: const InputDecoration(labelText: '۷) کشف صورتحساب تکراری، ابطال و مغایرت طرفین', border: OutlineInputBorder()),
            items: ['شناسه تکراری ۷۰۰ را یک‌بار بشمار؛ ابطال ۲۵۰ را با صورتحساب اصلاحی و سامانه کنترل کن؛ مغایرت خریدار و فروشنده به‌تنهایی اثبات معامله صوری یا کتمان نیست.',
              'هر صورتحسابی که در دو فایل دیده شد دو فروش مستقل است؛ صورتحساب داخلی باطل‌شده را بدون بررسی سامانه از فروش حذف کن و اختلاف طرفین را تخلف قطعی بدان.',
              'هر صورتحسابی که فروشنده در گزارش خود ندارد، حتی با تحویل و پرداخت مستند، معامله صوری است.',
            ].map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 9, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) => setState(() => _invoiceNetworkDuplicates = v)),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-network-stock'), isExpanded: true,
            decoration: const InputDecoration(labelText: '۸) مغایرت موجودی، کالای در راه و امانی', border: OutlineInputBorder()),
            items: ['موجودی دفتری پایان دوره ۶۰۰ و فیزیکی ۵۵۰ است؛ کسری ۵۰ را پس از بررسی کالای در راه، امانی، حواله و شمارش مجدد تعیین تکلیف کن.',
              'کسری ۵۰ را بدون شمارش مجدد فوراً فروش پنهان ثبت کن؛ کالای در راه و امانی را نیز به موجودی شرکت اضافه کن.',
              'تمام حواله‌های خروج انبار، بدون توجه به تحویل یا مصرف داخلی، فروش قطعی هستند.',
            ].map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 9, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) => setState(() => _invoiceNetworkStock = v)),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-network-cost'), isExpanded: true,
            decoration: const InputDecoration(labelText: '۹) بهای تمام‌شده، انحراف مصرف و تولید', border: OutlineInputBorder()),
            items: ['مواد اولیه پایان دوره ۲۴۰، انحراف مصرف ۶۰ و کالای در جریان ساخت ۸۰ است؛ انحراف را با استاندارد و اسناد تولید بررسی کن و هزینه تبدیل را دوباره‌شماری نکن.',
              'انحراف ۶۰ را بدون بررسی، تماماً هزینه مردود اعلام کن و مانده مواد، کالای در جریان ساخت و کالای ساخته‌شده را نادیده بگیر.',
              'تمام هزینه تبدیل را بدون تفکیک به مواد اولیه اضافه کن و یک بار دیگر در سربار هم ثبت کن.',
            ].map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 9, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) => setState(() => _invoiceNetworkCost = v)),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-network-capacity'), isExpanded: true,
            decoration: const InputDecoration(labelText: '۱۰) ظرفیت تولید، سربار و توقف خط', border: OutlineInputBorder()),
            items: ['ظرفیت عادی ۱٬۰۰۰ و تولید ۷۰۰ واحد است؛ سربار ثابت ۵۰۰ و متغیر ۲۸۰ را با روش بهایابی مستند تخصیص بده؛ ۱۵۰ جذب‌نشده و تعمیر اساسی ۳۵ را بدون بررسی خودکار مردود نکن.',
              'تمام ۵۰۰ سربار ثابت را بر ۷۰۰ واحد تقسیم کن و کل ۱۵۰ جذب‌نشده را بدون بررسی، هزینه مردود بدان؛ همه ۹۰ تعمیرات نیز هزینه جاری است.',
              'هزینه‌های اداری و فروش را به سربار تولید اضافه کن و ۳۵ تعمیر اساسی را بدون بررسی، با ۵۵ تعمیر عادی یکسان تلقی کن.',
            ].map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 9, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) => setState(() => _invoiceNetworkCapacity = v)),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const ValueKey('city-check-invoice-network-case'),
            onPressed: _checkInvoiceNetworkCase,
            icon: const Icon(Icons.account_tree_rounded),
            label: const Text('تحلیل شبکه و تنظیم گزارش')),
          if (invoiceNetworkFeedback != null) ...[
            const SizedBox(height: 8),
            Text(invoiceNetworkFeedback!, style: const TextStyle(height: 1.8, fontWeight: FontWeight.w700)),
          ],
          if (invoiceNetworkCaseSolved)
            const Text('گزارش آموزشی در بخش آخرین گزارش ذخیره شد.',
              style: TextStyle(color: gold, fontSize: 11)),
          TextButton(
            onPressed: () => setState(() => invoiceNetworkCaseOpen = false),
            child: const Text('بازگشت به اداره'),
          ),
        ]),
      ),
    );
  }

  void _openLossCompanyCase() {
    _markCaseStarted('city-open-loss-company-case');
    setState(() {
      lossCompanyCaseOpen = true; lossCompanyCaseSolved = false;
      relatedPartyCaseOpen = false; taxCrimeCaseOpen = false;
      exceptionalReviewOpen = false; councilReviewOpen = false;
      taxBoardCaseOpen = false; objectionCaseOpen = false;
      documentAuditOpen = false; complexAuditCaseOpen = false;
      forensicAuditCaseOpen = false; taxAdjustmentCaseOpen = false;
      practicalCaseOpen = false; auditWorksheetOpen = false;
      auditWorkflowOpen = false; caseOpen = false;
      _reviewedLossCompanyDocuments.clear();
      _lossCompanySales = null; _lossCompanyCogs = null;
      _lossCompanyExpenses = null; _lossCompanyDepreciation = null;
      _lossCompanyConclusion = null; lossCompanyFeedback = null;
      feedback = null;
    });
  }

  Future<void> _checkLossCompanyCase() async {
    const sales = 'فروش ثبت‌شده ۱۸٬۵۰۰ میلیون ریال است؛ صورتحساب‌های معتبر ۱۹٬۱۰۰ میلیون ریال را نشان می‌دهند. پس از کسر ابطال و برگشت مستند ۲۵۰ میلیون ریالی، اختلاف باقی‌مانده ۳۵۰ میلیون ریال است.';
    const cogs = 'بهای تمام‌شده ثبت‌شده ۱۲٬۱۰۰ میلیون ریال است؛ با موجودی اول دوره ۲٬۴۰۰، خرید مستند ۱۲٬۰۰۰ و موجودی پایان دوره تأییدشده ۳٬۱۰۰، بهای تمام‌شده قابل پشتیبانی ۱۱٬۳۰۰ و اختلاف ۸۰۰ میلیون ریال است.';
    const expenses = 'از هزینه‌های ثبت‌شده، ۲۵۰ میلیون ریال خرید شخصی مدیر فاقد ارتباط با فعالیت شرکت است؛ این مبلغ با سند پرداخت و فاکتور شخصی قابل تفکیک و پیشنهاد تعدیل است.';
    const depreciation = 'هزینه استهلاک ثبت‌شده ۵۵۰ میلیون ریال است؛ جدول و بهای تمام‌شده دارایی‌ها فقط ۴۰۰ میلیون ریال استهلاک قابل قبول را پشتیبانی می‌کند؛ اختلاف ۱۵۰ میلیون ریال نیازمند تعدیل طبق مقررات استهلاک است.';
    const conclusion = 'زیان دفتری ۱٬۲۰۰ میلیون ریالی با تعدیلات مستند ۱٬۵۵۰ میلیون ریالی به درآمد مشمول مالیات پیشنهادی ۳۵۰ میلیون ریال پیش از بررسی زیان سنواتی و سایر معافیت‌ها/اعتبارات می‌رسد. این نتیجه مشروط به صحت اسناد و عدم هم‌پوشانی اقلام است؛ زیان‌ده بودن یا مغایرت به‌تنهایی اثبات فرار مالیاتی نیست.';
    final correct = _reviewedLossCompanyDocuments.length == 6 &&
      _lossCompanySales == sales && _lossCompanyCogs == cogs &&
      _lossCompanyExpenses == expenses && _lossCompanyDepreciation == depreciation &&
      _lossCompanyConclusion == conclusion;
    final report = [
      'گزارش آموزشی رسیدگی به شرکت زیان‌ده | پرونده ۱۴۰۵-۰۳۲ | شرکت تولیدی آذرخش',
      'زیان دفتری قبل از مالیات: ۱٬۲۰۰ میلیون ریال.',
      'فروش: اختلاف اولیه ۶۰۰ میلیون ریال؛ پس از کسر ابطال و برگشت مستند ۲۵۰ میلیون ریالی، تعدیل پیشنهادی فروش ۳۵۰ میلیون ریال.',
      'بهای تمام‌شده: ۲٬۴۰۰ + ۱۲٬۰۰۰ - ۳٬۱۰۰ = ۱۱٬۳۰۰ میلیون ریال؛ در برابر ۱۲٬۱۰۰ ثبت‌شده، تعدیل پیشنهادی ۸۰۰ میلیون ریال.',
      'هزینه شخصی مدیر فاقد ارتباط با فعالیت: ۲۵۰ میلیون ریال.',
      'استهلاک: ۵۵۰ ثبت‌شده در برابر ۴۰۰ مستند و قابل قبول؛ تعدیل پیشنهادی ۱۵۰ میلیون ریال.',
      'جمع تعدیلات پیشنهادی: ۱٬۵۵۰ میلیون ریال. نتیجه: زیان دفتری ۱٬۲۰۰- + تعدیلات ۱٬۵۵۰ = درآمد مشمول مالیات پیشنهادی ۳۵۰ میلیون ریال، پیش از بررسی زیان سنواتی، معافیت‌ها و سایر اقلام قانونی.',
      'مبنای حقوقی: مواد ۱۴۷ و ۱۴۸ درباره شرایط هزینه‌های قابل قبول و ماده ۱۴۹ درباره استهلاک. تشخیص باید مستند و مبتنی بر بررسی اسناد و ماهیت هر قلم باشد.',
      'تذکر: این سناریو آموزشی است؛ وجود زیان، اختلاف فروش یا خطای بهای تمام‌شده به‌تنهایی دلیل جرم یا کتمان درآمد نیست. احتمال هم‌پوشانی تعدیلات باید کنترل شود.',
    ].join('\n');
    setState(() {
      lossCompanyCaseSolved = correct;
      lossCompanyFeedback = correct
        ? 'درست است. تعدیلات را از روی اسناد محاسبه کردی و زیان دفتری را با درآمد مشمول مالیات یکی نگرفتی. گزارش ذخیره شد.'
        : 'دوباره تطبیق کن: برگشت فروش معتبر را کسر کن، بهای تمام‌شده را از گردش موجودی بساز و فقط هزینه‌های فاقد شرایط قانونی را تعدیل کن.';
      if (correct) {
        lastAuditReport = report;
        _recordActiveCaseCompletion(report);
      }
    });
    if (correct) await _persistProgress();
  }

  Widget _lossCompanyCasePanel() {
    const docs = [
      ('اظهارنامه و صورت سود و زیان', 'فروش ثبت‌شده ۱۸٬۵۰۰، بهای تمام‌شده ۱۲٬۱۰۰ و زیان قبل از مالیات ۱٬۲۰۰ میلیون ریال گزارش شده است.'),
      ('گزارش صورتحساب‌های فروش', 'صورتحساب‌های معتبر فروش ۱۹٬۱۰۰ میلیون ریال را نشان می‌دهد؛ بخشی از اختلاف باید با ابطال و برگشت بررسی شود.'),
      ('اسناد ابطال و برگشت فروش', 'ابطال و برگشت مستند ۲۵۰ میلیون ریالی تأیید شده است؛ این مبلغ نباید دوباره به فروش اضافه شود.'),
      ('کاردکس و شمارش موجودی', 'موجودی اول دوره ۲٬۴۰۰، خرید مستند ۱۲٬۰۰۰ و موجودی پایان دوره تأییدشده ۳٬۱۰۰ میلیون ریال است.'),
      ('فاکتورهای هزینه و پرداخت بانکی', '۲۵۰ میلیون ریال از هزینه‌ها مربوط به خرید شخصی مدیر است و ارتباطی با فعالیت شرکت ندارد.'),
      ('دفتر دارایی ثابت و جدول استهلاک', 'استهلاک ثبت‌شده ۵۵۰ میلیون ریال است؛ اسناد دارایی و جدول قابل اعمال ۴۰۰ میلیون ریال را پشتیبانی می‌کند.'),
    ];
    const salesOptions = [
      'فروش ثبت‌شده ۱۸٬۵۰۰ میلیون ریال است؛ صورتحساب‌های معتبر ۱۹٬۱۰۰ میلیون ریال را نشان می‌دهند. پس از کسر ابطال و برگشت مستند ۲۵۰ میلیون ریالی، اختلاف باقی‌مانده ۳۵۰ میلیون ریال است.',
      'تمام اختلاف ۶۰۰ میلیون ریالی باید به فروش اضافه شود و برگشت مستند اهمیتی ندارد.',
      'به دلیل زیان شرکت، اختلاف فروش قابل پیگیری نیست.',
    ];
    const cogsOptions = [
      'بهای تمام‌شده ثبت‌شده ۱۲٬۱۰۰ میلیون ریال است؛ با موجودی اول دوره ۲٬۴۰۰، خرید مستند ۱۲٬۰۰۰ و موجودی پایان دوره تأییدشده ۳٬۱۰۰، بهای تمام‌شده قابل پشتیبانی ۱۱٬۳۰۰ و اختلاف ۸۰۰ میلیون ریال است.',
      'بهای تمام‌شده ۱۲٬۱۰۰ میلیون ریال بدون تطبیق موجودی پذیرفته شود.',
      'کل خرید ۱۲٬۰۰۰ میلیون ریالی باید درآمد تلقی شود.',
    ];
    const expenseOptions = [
      'از هزینه‌های ثبت‌شده، ۲۵۰ میلیون ریال خرید شخصی مدیر فاقد ارتباط با فعالیت شرکت است؛ این مبلغ با سند پرداخت و فاکتور شخصی قابل تفکیک و پیشنهاد تعدیل است.',
      'تمام هزینه‌های شرکت زیان‌ده غیرقابل قبول است.',
      'هزینه شخصی مدیر به دلیل پرداخت بانکی حتماً هزینه قابل قبول شرکت است.',
    ];
    const depreciationOptions = [
      'هزینه استهلاک ثبت‌شده ۵۵۰ میلیون ریال است؛ جدول و بهای تمام‌شده دارایی‌ها فقط ۴۰۰ میلیون ریال استهلاک قابل قبول را پشتیبانی می‌کند؛ اختلاف ۱۵۰ میلیون ریال نیازمند تعدیل طبق مقررات استهلاک است.',
      'تمام استهلاک ثبت‌شده بدون بررسی جدول پذیرفته شود.',
      'هیچ‌گونه استهلاکی در مالیات قابل قبول نیست.',
    ];
    const conclusions = [
      'زیان دفتری ۱٬۲۰۰ میلیون ریالی با تعدیلات مستند ۱٬۵۵۰ میلیون ریالی به درآمد مشمول مالیات پیشنهادی ۳۵۰ میلیون ریال پیش از بررسی زیان سنواتی و سایر معافیت‌ها/اعتبارات می‌رسد. این نتیجه مشروط به صحت اسناد و عدم هم‌پوشانی اقلام است؛ زیان‌ده بودن یا مغایرت به‌تنهایی اثبات فرار مالیاتی نیست.',
      'چون شرکت زیان‌ده است، باید تمام هزینه‌ها رد و کل گردش بانکی درآمد تلقی شود.',
      'هر اختلافی دلیل قطعی کتمان درآمد است و نیازی به بررسی برگشت‌ها و موجودی نیست.',
    ];
    return Card(
      key: const ValueKey('city-loss-company-case'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('رسیدگی به شرکت زیان‌ده | پرونده ۱۴۰۵-۰۳۲',
            style: TextStyle(color: gold, fontWeight: FontWeight.w900, fontSize: 15)),
          const Text('شرکت تولیدی آذرخش؛ گردش مالی بالا و زیان دفتری ۱٬۲۰۰ میلیون ریالی. علت زیان را از روی اسناد پیدا کن؛ زیان‌ده بودن به‌تنهایی نشانه تخلف نیست.',
            style: TextStyle(fontSize: 11, height: 1.8)),
          const Divider(),
          const Text('شش مدرک پرونده را بررسی کن', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          ...docs.asMap().entries.map((e) => CheckboxListTile(
            key: ValueKey('city-loss-document-${e.key}'),
            value: _isCaseDocumentReviewed(_reviewedLossCompanyDocuments, e.value.$1),
            onChanged: (v) => _setCaseDocumentReviewed(_reviewedLossCompanyDocuments, e.value.$1, v),
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(e.value.$1, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
            subtitle: Text(e.value.$2, style: const TextStyle(fontSize: 11, height: 1.5)),
          )),
          const Divider(),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-loss-sales'), value: _restoredDecisionValue('city-loss-sales', _lossCompanySales), isExpanded: true,
            decoration: const InputDecoration(labelText: '۱) تطبیق فروش و برگشت‌ها', border: OutlineInputBorder()),
            items: salesOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _lossCompanySales = v); _saveDecisionAnswer('city-loss-sales', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-loss-cogs'), value: _restoredDecisionValue('city-loss-cogs', _lossCompanyCogs), isExpanded: true,
            decoration: const InputDecoration(labelText: '۲) محاسبه بهای تمام‌شده', border: OutlineInputBorder()),
            items: cogsOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _lossCompanyCogs = v); _saveDecisionAnswer('city-loss-cogs', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-loss-expenses'), value: _restoredDecisionValue('city-loss-expenses', _lossCompanyExpenses), isExpanded: true,
            decoration: const InputDecoration(labelText: '۳) هزینه‌های فاقد ارتباط', border: OutlineInputBorder()),
            items: expenseOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _lossCompanyExpenses = v); _saveDecisionAnswer('city-loss-expenses', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-loss-depreciation'), value: _restoredDecisionValue('city-loss-depreciation', _lossCompanyDepreciation), isExpanded: true,
            decoration: const InputDecoration(labelText: '۴) کنترل استهلاک', border: OutlineInputBorder()),
            items: depreciationOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 5, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _lossCompanyDepreciation = v); _saveDecisionAnswer('city-loss-depreciation', v); },
            ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('city-loss-conclusion'), value: _restoredDecisionValue('city-loss-conclusion', _lossCompanyConclusion), isExpanded: true,
            decoration: const InputDecoration(labelText: '۵) جمع‌بندی مأخذ پیشنهادی', border: OutlineInputBorder()),
            items: conclusions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 6, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) { setState(() => _lossCompanyConclusion = v); _saveDecisionAnswer('city-loss-conclusion', v); },
            ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const ValueKey('city-check-loss-company-case'),
            onPressed: _checkLossCompanyCase,
            icon: const Icon(Icons.query_stats_rounded),
            label: const Text('محاسبه تعدیلات و تنظیم گزارش')),
          if (lossCompanyFeedback != null) ...[
            const SizedBox(height: 8),
            Text(lossCompanyFeedback!, style: const TextStyle(height: 1.8, fontWeight: FontWeight.w700)),
          ],
          if (lossCompanyCaseSolved)
            const Text('گزارش آموزشی در بخش آخرین گزارش ذخیره شد.',
              style: TextStyle(color: gold, fontSize: 11)),
          TextButton(
            onPressed: () => setState(() => lossCompanyCaseOpen = false),
            child: const Text('بازگشت به اداره'),
          ),
        ]),
      ),
    );
  }

  void _openExceptionalReview() {
    _markCaseStarted('city-open-exceptional-review');
    setState(() {
      exceptionalReviewOpen = true;
      councilReviewOpen = false; taxBoardCaseOpen = false; objectionCaseOpen = false;
      documentAuditOpen = false; complexAuditCaseOpen = false; forensicAuditCaseOpen = false;
      taxAdjustmentCaseOpen = false; practicalCaseOpen = false; auditWorksheetOpen = false;
      auditWorkflowOpen = false; caseOpen = false; exceptionalReviewSolved = false;
      _reviewedExceptionalDocuments.clear(); _exceptionalFinality = null;
      _exceptionalEvidence = null; _exceptionalAction = null;
      exceptionalReviewFeedback = null; feedback = null;
    });
  }

  Future<void> _checkExceptionalReview() async {
    const finality = 'مالیات قطعی شده و موضوع در مرجع دیگری قابل طرح نیست';
    const evidence = 'صورتحساب اصلی و فایل تجمیعی، شناسه یکتای یکسان دارند؛ مبلغ ۱٬۲۰۰ میلیون ریال یک معامله است که دوبار در مأخذ تشخیص منظور شده است';
    const action = 'با توجه به قطعیت مالیات، نبود مرجع دیگر و اسناد کافی، پرونده برای تصمیم وزیر درباره ارجاع به هیأت سه‌نفره پیشنهاد شود؛ ارجاع حق خودکار مؤدی نیست';
    final all = _reviewedExceptionalDocuments.length == 5;
    final correct = all && _exceptionalFinality == finality &&
      _exceptionalEvidence == evidence && _exceptionalAction == action;
    final report = [
      'گزارش آموزشی ماده ۲۵۱ مکرر | پرونده ۱۴۰۵-۰۲۹ | شرکت راهکار شرق',
      'مالیات قطعی شده و در فرض پرونده، موضوع در مرجع دیگری قابل طرح نیست.',
      'اسناد بررسی‌شده: برگ قطعی و ابلاغ، گردش پرونده، صورتحساب اصلی، فایل تجمیعی با شناسه یکتای T-778 و دفتر فروش.',
      'قرینه: مبلغ ۱٬۲۰۰ میلیون ریال یک معامله در دو منبع اطلاعاتی ثبت شده و در گزارش مبنای تشخیص دوباره‌شماری شده است.',
      'ارزیابی: ادعا با اسناد مشخص و قابل راستی‌آزمایی پشتیبانی می‌شود؛ اصالت داده‌ها و اثر آن بر مأخذ باید بررسی شود.',
      'پیشنهاد: پرونده برای تصمیم وزیر امور اقتصادی و دارایی درباره ارجاع به هیأت سه‌نفره موضوع ماده ۲۵۱ مکرر ارائه شود.',
      'ارجاع با اختیار وزیر است؛ رأی هیأت با اکثریت آرا قطعی و لازم‌الاجراست. این مسیر با شکایت ماده ۲۵۱ متفاوت است.',
      'این گزارش آموزشی است و به معنای پذیرش قطعی درخواست یا دستور ارجاع نیست.',
    ].join('\n');
    setState(() {
      exceptionalReviewSolved = correct;
      exceptionalReviewFeedback = correct
        ? 'درست است. قطعیت، نبود مرجع دیگر، دلیل مستند و اختیار وزیر را از یکدیگر تفکیک کردی. گزارش ذخیره شد.'
        : 'سه شرط را جداگانه بسنج: قطعیت مالیات، نبود مرجع دیگر و مدارک کافی برای ادعای غیرعادلانه بودن. ارجاع در اختیار وزیر است.';
      if (correct) {
        lastAuditReport = report;
        _recordActiveCaseCompletion(report);
      }
    });
    if (correct) await _persistProgress();
  }

  Widget _exceptionalReviewPanel() {
    const docs = [
      ('برگ قطعی مالیات و ابلاغ', 'مالیات عملکرد شرکت قطعی و به مؤدی ابلاغ شده است.'),
      ('گردش پرونده و وضعیت مراجع دیگر', 'در فرض آموزشی، راه‌های عادی طی شده و موضوع در مرجع دیگری قابل طرح نیست.'),
      ('صورتحساب اصلی معامله', 'صورتحساب الکترونیکی مبلغ ۱٬۲۰۰ میلیون ریال با شناسه یکتای T-778 دارد.'),
      ('فایل تجمیعی', 'همان مبلغ با همان شناسه T-778 در فایل ثانویه نیز آمده؛ این فروش جداگانه نیست.'),
      ('دفتر فروش', 'دفتر فروش فقط یک معامله را ثبت کرده، اما گزارش تشخیص دو ردیف را به فروش اضافه کرده است.'),
    ];
    const finals = ['مالیات قطعی شده و موضوع در مرجع دیگری قابل طرح نیست','مالیات هنوز قطعی نشده و ماده ۲۵۱ مکرر مسیر اعتراض عادی است','وجود مرجع دیگر برای رسیدگی مانعی ندارد'];
    const evidences = [
      'صورتحساب اصلی و فایل تجمیعی، شناسه یکتای یکسان دارند؛ مبلغ ۱٬۲۰۰ میلیون ریال یک معامله است که دوبار در مأخذ تشخیص منظور شده است',
      'صرف ادعای سنگین بودن مالیات برای اثبات غیرعادلانه بودن کافی است',
      'هر اختلاف تفسیری بدون ارائه سند مشخص دلیل کافی است',
    ];
    const actions = [
      'با توجه به قطعیت مالیات، نبود مرجع دیگر و اسناد کافی، پرونده برای تصمیم وزیر درباره ارجاع به هیأت سه‌نفره پیشنهاد شود؛ ارجاع حق خودکار مؤدی نیست',
      'با ثبت درخواست، پرونده الزاماً و بدون بررسی به هیأت ارجاع می‌شود',
      'شورای عالی مالیاتی باید طبق ماده ۲۵۱ مکرر مبلغ را دوباره محاسبه کند',
    ];
    return Card(key: const ValueKey('city-exceptional-review-case'), child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('ماده ۲۵۱ مکرر | پرونده ۱۴۰۵-۰۲۹', style: TextStyle(color: gold, fontWeight: FontWeight.w900, fontSize: 15)),
        const Text('شرکت راهکار شرق مدعی است یک معامله دوبار در مأخذ مالیات قطعی منظور شده. نقش تو: ارزیابی شرایط قانونی و کفایت مدارک، نه صدور رأی قطعی.', style: TextStyle(fontSize: 11, height: 1.8)),
        const Divider(),
        const Text('مدارک پرونده', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
        ...docs.asMap().entries.map((e) => CheckboxListTile(
          key: ValueKey('city-exceptional-evidence-${e.key}'),
          value: _isCaseDocumentReviewed(_reviewedExceptionalDocuments, e.value.$1),
            onChanged: (v) => _setCaseDocumentReviewed(_reviewedExceptionalDocuments, e.value.$1, v),
          controlAffinity: ListTileControlAffinity.leading,
          title: Text(e.value.$1, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
          subtitle: Text(e.value.$2, style: const TextStyle(fontSize: 11, height: 1.5)),
        )),
        const Divider(),
        DropdownButtonFormField<String>(
          key: const ValueKey('city-exceptional-finality'), value: _restoredDecisionValue('city-exceptional-finality', _exceptionalFinality), isExpanded: true,
          decoration: const InputDecoration(labelText: '۱) شرط قطعیت و نبود مرجع دیگر', border: OutlineInputBorder()),
          items: finals.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 3, overflow: TextOverflow.ellipsis))).toList(),
          onChanged: (v) { setState(() => _exceptionalFinality = v); _saveDecisionAnswer('city-exceptional-finality', v); },
          ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          key: const ValueKey('city-exceptional-evidence'), value: _restoredDecisionValue('city-exceptional-evidence', _exceptionalEvidence), isExpanded: true,
          decoration: const InputDecoration(labelText: '۲) ارزیابی دلیل غیرعادلانه بودن', border: OutlineInputBorder()),
          items: evidences.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 3, overflow: TextOverflow.ellipsis))).toList(),
          onChanged: (v) { setState(() => _exceptionalEvidence = v); _saveDecisionAnswer('city-exceptional-evidence', v); },
          ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          key: const ValueKey('city-exceptional-action'), value: _restoredDecisionValue('city-exceptional-action', _exceptionalAction), isExpanded: true,
          decoration: const InputDecoration(labelText: '۳) اقدام پیشنهادی', border: OutlineInputBorder()),
          items: actions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 3, overflow: TextOverflow.ellipsis))).toList(),
          onChanged: (v) { setState(() => _exceptionalAction = v); _saveDecisionAnswer('city-exceptional-action', v); },
          ),
        const SizedBox(height: 12),
        FilledButton.icon(key: const ValueKey('city-check-exceptional-review'),
          onPressed: exceptionalReviewSolved ? null : _checkExceptionalReview,
          icon: const Icon(Icons.fact_check_rounded), label: const Text('ارزیابی شرایط و تنظیم گزارش')),
        if (exceptionalReviewFeedback != null) Padding(padding: const EdgeInsets.only(top: 10),
          child: Text(exceptionalReviewFeedback!, key: const ValueKey('city-exceptional-feedback'), style: const TextStyle(height: 1.8, fontWeight: FontWeight.w700))),
        const Divider(),
        const Text('ماده ۲۵۱ مکرر: درباره مالیات قطعی که در مرجع دیگری قابل طرح نباشد، در صورت شکایت مستند مؤدی به ادعای غیرعادلانه بودن، وزیر می‌تواند پرونده را به هیأت سه‌نفره ارجاع دهد. رأی هیأت با اکثریت آرا قطعی و لازم‌الاجراست.', style: TextStyle(color: gold, fontSize: 10, height: 1.8)),
        TextButton(onPressed: () => setState(() => exceptionalReviewOpen = false), child: const Text('بازگشت به اداره')),
      ]),
    ));
  }

  void _openCouncilReview() {
    _markCaseStarted('city-open-council-review');
    setState(() {
      councilReviewOpen = true;
      taxBoardCaseOpen = false;
      objectionCaseOpen = false;
      documentAuditOpen = false;
      complexAuditCaseOpen = false;
      forensicAuditCaseOpen = false;
      taxAdjustmentCaseOpen = false;
      practicalCaseOpen = false;
      auditWorksheetOpen = false;
      auditWorkflowOpen = false;
      caseOpen = false;
      councilReviewSolved = false;
      _reviewedCouncilDocuments.clear();
      _councilDeadline = null;
      _councilGround = null;
      _councilScope = null;
      councilReviewFeedback = null;
      feedback = null;
    });
  }

  Future<void> _checkCouncilReview() async {
    const deadline = 'اعتراض در مهلت دو ماه از تاریخ ابلاغ رأی قطعی ثبت شده است';
    const ground = 'عدم بررسی و پاسخ مستدل به سند مؤثر و دفاع مشخص مؤدی در رأی؛ ادعای نقص رسیدگی باید با ذکر سند و اثر آن مطرح شود';
    const scope = 'شورای عالی مالیاتی فقط رعایت قوانین، تشریفات و کامل بودن رسیدگی را بررسی می‌کند و وارد ماهیت و محاسبه مجدد مالیات نمی‌شود';
    final all = _reviewedCouncilDocuments.containsAll(const [
      'رأی قطعی هیأت و گواهی ابلاغ',
      'اعتراض ثبت‌شده و رسید دبیرخانه',
      'لایحه دفاعیه و فهرست اسناد ارائه‌شده',
      'صورتجلسه جلسه هیأت',
      'پرونده و گزارش رسیدگی',
    ]);
    final correct = all && _councilDeadline == deadline &&
      _councilGround == ground && _councilScope == scope;
    final report = [
      'گزارش آموزشی بررسی شکایت از رأی قطعی | پرونده ۱۴۰۵-۰۲۸',
      'موضوع: بررسی قابلیت طرح شکایت در شورای عالی مالیاتی از حیث نقض قوانین و مقررات یا نقص رسیدگی.',
      'تاریخ ابلاغ رأی قطعی: ۱۴۰۵/۰۵/۰۱؛ تاریخ ثبت شکایت: ۱۴۰۵/۰۶/۲۰؛ در فرض پرونده، شکایت در مهلت دوماهه ماده ۲۵۱ ثبت شده است.',
      'ایراد ادعایی: رأی هیأت به سند تحویل ۱۲۰ میلیون ریالی و دفاع مرتبط مؤدی پاسخ نداده و اثر آن را در استدلال رأی روشن نکرده است.',
      'مستندات بررسی: رأی و ابلاغ، رسید ثبت شکایت، لایحه و فهرست اسناد، صورتجلسه جلسه و پرونده رسیدگی.',
      'حدود رسیدگی: مطابق ماده ۲۵۶، شعبه شورای عالی مالیاتی بدون ورود به ماهیت، از حیث رعایت تشریفات، کامل بودن رسیدگی‌های قانونی و انطباق با قوانین و مقررات بررسی می‌کند؛ نتیجه می‌تواند نقض رأی یا رد شکایت باشد.',
      'نتیجه آموزشی: در صورت احراز نقص مؤثر رسیدگی، موضوع قابلیت بررسی در شورای عالی مالیاتی دارد؛ صرف نارضایتی از ارزیابی دلایل یا درخواست محاسبه مجدد، به‌تنهایی جایگزین ایراد قانونی یا شکلی مستدل نیست.',
      'تذکر: ماده ۲۵۱ مکرر مسیر جداگانه‌ای برای مالیات قطعیِ ادعاشده به‌عنوان غیرعادلانه با مدارک کافی و در شرایط مقرر قانونی است؛ با شکایت ماده ۲۵۱ یکی نیست.',
      'این گزارش تمرینی است و تصمیم واقعی درباره پذیرش شکایت یا نقض رأی با مرجع قانونی خواهد بود.',
    ].join('\n');
    setState(() {
      councilReviewSolved = correct;
      councilReviewFeedback = correct
        ? 'درست است. مهلت، جهت شکایت و حدود نظارت شورای عالی مالیاتی را تفکیک کردی. گزارش آموزشی ذخیره شد.'
        : 'دوباره بررسی کن: ماده ۲۵۱ مهلت دوماهه دارد و ماده ۲۵۶ ورود به ماهیت را برای شعبه شورای عالی مالیاتی منع می‌کند.';
      if (correct) {
        lastAuditReport = report;
        _recordActiveCaseCompletion(report);
      }
    });
    if (correct) await _persistProgress();
  }

  Widget _councilReviewPanel() {
    const docs = [
      ('رأی قطعی هیأت و گواهی ابلاغ', 'رأی در ۱۴۰۵/۰۵/۰۱ ابلاغ شده است. در استدلال رأی، درباره سند تحویل تکمیلی ۱۲۰ میلیون ریالی پاسخ صریحی درج نشده است.'),
      ('اعتراض ثبت‌شده و رسید دبیرخانه', 'شکایت مؤدی در ۱۴۰۵/۰۶/۲۰ ثبت شده و در آن به نقص رسیدگی و عدم پاسخ به سند مؤثر استناد شده است.'),
      ('لایحه دفاعیه و فهرست اسناد ارائه‌شده', 'مؤدی پیش از صدور رأی، رسید انبار و حواله حمل ۱۲۰ میلیون ریالی را به هیأت تسلیم کرده است.'),
      ('صورتجلسه جلسه هیأت', 'در صورتجلسه، ارائه اسناد ثبت شده اما درباره بررسی یا رد آن‌ها توضیحی درج نشده است.'),
      ('پرونده و گزارش رسیدگی', 'گزارش اولیه اختلاف ۱۸۰ میلیون ریالی را مطرح کرده؛ مدارک بعدی در پرونده وجود دارد و باید بررسی شود آیا هیأت آن‌ها را ارزیابی کرده است یا خیر.'),
    ];
    const deadlines = [
      'اعتراض در مهلت دو ماه از تاریخ ابلاغ رأی قطعی ثبت شده است',
      'مهلت از تاریخ صدور برگ تشخیص محاسبه می‌شود و دو ماه نیست',
      'هر زمان پس از قطعیت، بدون رعایت مهلت می‌توان طبق ماده ۲۵۱ شکایت کرد',
    ];
    const grounds = [
      'عدم بررسی و پاسخ مستدل به سند مؤثر و دفاع مشخص مؤدی در رأی؛ ادعای نقص رسیدگی باید با ذکر سند و اثر آن مطرح شود',
      'صرفاً مؤدی از نتیجه رأی ناراضی است و می‌خواهد شورای عالی مالیاتی مبلغ مالیات را دوباره محاسبه کند',
      'اداره مالیاتی با نتیجه رأی موافق نیست، پس رأی بدون ارائه دلیل نقض قانون باید نقض شود',
    ];
    const scopes = [
      'شورای عالی مالیاتی فقط رعایت قوانین، تشریفات و کامل بودن رسیدگی را بررسی می‌کند و وارد ماهیت و محاسبه مجدد مالیات نمی‌شود',
      'شورای عالی مالیاتی تمام اسناد را از ابتدا بررسی و مبلغ واقعی مالیات را تعیین می‌کند',
      'شورای عالی مالیاتی صرفاً درباره عدالت اقتصادی مالیات نظر می‌دهد',
    ];
    return Card(key: const ValueKey('city-council-review-case'), child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('شورای عالی مالیاتی | پرونده ۱۴۰۵-۰۲۸',
          style: TextStyle(color: gold, fontWeight: FontWeight.w900, fontSize: 15)),
        const Text('نقش تو: بررسی‌کننده شکایت از رأی قطعی. آیا ایراد مطرح‌شده از جنس نقض قانون یا نقص رسیدگی است یا فقط اعتراض به ماهیت رأی؟',
          style: TextStyle(fontSize: 11, height: 1.8)),
        const Divider(),
        const Text('مدارک را پیش از تصمیم بررسی کن', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
        ...docs.asMap().entries.map((entry) => CheckboxListTile(
          key: ValueKey('city-council-evidence-${entry.key}'),
          value: _reviewedCouncilDocuments.contains(entry.value.$1),
          onChanged: (value) => setState(() {
            if (value == true) { _reviewedCouncilDocuments.add(entry.value.$1); }
            else { _reviewedCouncilDocuments.remove(entry.value.$1); }
          }),
          controlAffinity: ListTileControlAffinity.leading,
          title: Text(entry.value.$1, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
          subtitle: Text(entry.value.$2, style: const TextStyle(fontSize: 11, height: 1.6)),
        )),
        const Divider(),
        DropdownButtonFormField<String>(
          key: const ValueKey('city-council-deadline'), value: _restoredDecisionValue('city-council-deadline', _councilDeadline), isExpanded: true,
          decoration: const InputDecoration(labelText: '۱) مهلت شکایت ماده ۲۵۱', border: OutlineInputBorder()),
          items: deadlines.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 3, overflow: TextOverflow.ellipsis))).toList(),
          onChanged: (v) { setState(() => _councilDeadline = v); _saveDecisionAnswer('city-council-deadline', v); },
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          key: const ValueKey('city-council-ground'), value: _restoredDecisionValue('city-council-ground', _councilGround), isExpanded: true,
          decoration: const InputDecoration(labelText: '۲) جهت قانونی شکایت', border: OutlineInputBorder()),
          items: grounds.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 3, overflow: TextOverflow.ellipsis))).toList(),
          onChanged: (v) { setState(() => _councilGround = v); _saveDecisionAnswer('city-council-ground', v); },
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          key: const ValueKey('city-council-scope'), value: _restoredDecisionValue('city-council-scope', _councilScope), isExpanded: true,
          decoration: const InputDecoration(labelText: '۳) حدود رسیدگی شورای عالی مالیاتی', border: OutlineInputBorder()),
          items: scopes.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 3, overflow: TextOverflow.ellipsis))).toList(),
          onChanged: (v) { setState(() => _councilScope = v); _saveDecisionAnswer('city-council-scope', v); },
        ),
        const SizedBox(height: 12),
        FilledButton.icon(key: const ValueKey('city-check-council-review'),
          onPressed: councilReviewSolved ? null : _checkCouncilReview,
          icon: const Icon(Icons.policy_rounded), label: const Text('ارزیابی شکایت و تنظیم گزارش')),
        if (councilReviewFeedback != null)
          Padding(padding: const EdgeInsets.only(top: 10), child: Text(councilReviewFeedback!,
            key: const ValueKey('city-council-feedback'), style: const TextStyle(height: 1.8, fontWeight: FontWeight.w700))),
        const Divider(),
        const Text('تفکیک قانونی مهم: ماده ۲۵۱ درباره شکایت ظرف دو ماه از ابلاغ رأی قطعی به استناد نقض قوانین یا نقص رسیدگی است. ماده ۲۵۶ حدود بررسی شعبه را بدون ورود به ماهیت تعیین می‌کند. ماده ۲۵۱ مکرر مسیر جداگانه‌ای است.',
          style: TextStyle(color: gold, fontSize: 10, height: 1.8)),
        TextButton(onPressed: () => setState(() => councilReviewOpen = false), child: const Text('بازگشت به اداره')),
      ]),
    ));
  }

  void _openTaxBoardCase() {
    _markCaseStarted('city-open-tax-board-case');
    setState(() {
      taxBoardCaseOpen = true;
      objectionCaseOpen = false;
      documentAuditOpen = false;
      complexAuditCaseOpen = false;
      forensicAuditCaseOpen = false;
      taxAdjustmentCaseOpen = false;
      practicalCaseOpen = false;
      auditWorksheetOpen = false;
      auditWorkflowOpen = false;
      caseOpen = false;
      taxBoardCaseSolved = false;
      _reviewedBoardEvidence.clear();
      _boardTaxOfficeArgument = null;
      _boardTaxpayerArgument = null;
      _boardFinding = null;
      taxBoardFeedback = null;
      feedback = null;
    });
  }

  Future<void> _checkTaxBoardCase() async {
    const office = 'اداره: مبلغ ۶۰ میلیون ریال باقی‌مانده فاقد دلیل کافی تحویل است؛ نسبت به همین بخش از تشخیص دفاع می‌شود';
    const taxpayer = 'مؤدی: تحویل ۱۲۰ میلیون ریال با رسید انبار، حواله حمل و تأییدیه فروشنده ثابت است؛ نسبت به ۶۰ باقی‌مانده ادعای اثبات‌نشده مطرح نمی‌شود';
    const finding = 'پذیرش دفاع مؤدی نسبت به ۱۲۰ میلیون ریال و تأیید مستدل بخش ۶۰ میلیون ریالی باقیمانده، صرفاً بر پایه مدارک همین پرونده';
    final allEvidence = _reviewedBoardEvidence.containsAll(const [
      'برگ تشخیص و گزارش مبنای مطالبه',
      'صورتجلسه رسیدگی ماده ۲۳۸',
      'رسید انبار و حواله حمل ۱۲۰',
      'تأییدیه فروشنده',
      'دفتر معین پرداختنی برای ۶۰',
    ]);
    final correct = allEvidence && _boardTaxOfficeArgument == office &&
      _boardTaxpayerArgument == taxpayer && _boardFinding == finding;
    final report = [
      'پیش‌نویس رأی آموزشی هیأت حل اختلاف مالیاتی | پرونده ۱۴۰۵-۰۲۷ | شرکت پخش باران',
      'موضوع اختلاف: مبلغ ۱۸۰ میلیون ریال بابت کسری تحویل کالای خریداری‌شده.',
      'مدارک ملاحظه‌شده: برگ تشخیص و گزارش مبنا، صورتجلسه رسیدگی مجدد ماده ۲۳۸، رسید انبار و حواله حمل ۱۲۰، تأییدیه فروشنده و دفتر معین پرداختنی.',
      'دفاع اداره: بخش ۶۰ میلیون ریالی باقیمانده فاقد دلیل کافی بر تحویل است.',
      'دفاع مؤدی: تحویل ۱۲۰ میلیون ریال با اسناد هم‌خوان اثبات شده و نسبت به ۶۰ باقی‌مانده دلیل تحویل ارائه نشده است.',
      'جمع‌بندی پیشنهادی: دفاع مؤدی نسبت به ۱۲۰ میلیون ریال پذیرفته و بخش ۶۰ میلیون ریالی باقی‌مانده، با ذکر مستندات و حدود رسیدگی، تأیید شود.',
      'مبنای آموزشی: ماده ۲۴۴ قانون مالیات‌های مستقیم با متن جایگزین‌شده به موجب ماده ۵۰ قانون مالیات بر ارزش افزوده؛ مرجع رسیدگی به اختلافات مالیاتی هیأت حل اختلاف مالیاتی است.',
      'این متن پیش‌نویس تمرینی است، نه رأی واقعی یا قطعی هیأت. رأی واقعی باید با رعایت ترکیب قانونی هیأت، بررسی دفاعیات طرفین و استدلال مستند صادر شود.',
    ].join('\n');
    setState(() {
      taxBoardCaseSolved = correct;
      taxBoardFeedback = correct
        ? 'تحلیل متوازن است: ۱۲۰ میلیون ریال مستند پذیرفته شد و درباره ۶۰ میلیون ریال باقی‌مانده تصمیم مستدل گرفته شد. پیش‌نویس رأی ذخیره شد.'
        : 'هنوز همه مدارک و دفاعیات را درست ارزیابی نکرده‌ای. هیأت باید هر دو طرف را بشنود و برای هر بخش از اختلاف دلیل مستقل داشته باشد.';
      if (correct) {
        lastAuditReport = report;
        _recordActiveCaseCompletion(report);
      }
    });
    if (correct) await _persistProgress();
  }

  Widget _taxBoardCasePanel() {
    const docs = [
      ('برگ تشخیص و گزارش مبنای مطالبه', 'گزارش ممیزی، کل ۱۸۰ میلیون ریال را به دلیل کسری تحویل، از هزینه قابل قبول خارج کرده است.'),
      ('صورتجلسه رسیدگی ماده ۲۳۸', 'مسئول رسیدگی، ۱۲۰ میلیون ریال را قابل تعدیل دانسته؛ مؤدی با تعدیل موافقت نکرده و اختلاف ارجاع شده است.'),
      ('رسید انبار و حواله حمل ۱۲۰', 'دو سند از نظر تاریخ، مقدار و سفارش با یکدیگر منطبق‌اند و ورود کالا به ارزش ۱۲۰ میلیون ریال را نشان می‌دهند.'),
      ('تأییدیه فروشنده', 'فروشنده تحویل ۱۲۰ میلیون ریال را تأیید کرده و درباره ۶۰ میلیون ریال باقیمانده، تحویل را تأیید نمی‌کند.'),
      ('دفتر معین پرداختنی برای ۶۰', '۶۰ میلیون ریال در حساب پرداختنی باقی مانده و سند تحویل یا تسویه آن ارائه نشده است.'),
    ];
    const officeOptions = [
      'اداره: مبلغ ۶۰ میلیون ریال باقی‌مانده فاقد دلیل کافی تحویل است؛ نسبت به همین بخش از تشخیص دفاع می‌شود',
      'اداره: کل ۱۸۰ میلیون ریال بدون توجه به اسناد جدید باید تأیید شود',
      'اداره: هیچ توضیحی درباره مبنای تشخیص ارائه نمی‌کند',
    ];
    const taxpayerOptions = [
      'مؤدی: تحویل ۱۲۰ میلیون ریال با رسید انبار، حواله حمل و تأییدیه فروشنده ثابت است؛ نسبت به ۶۰ باقی‌مانده ادعای اثبات‌نشده مطرح نمی‌شود',
      'مؤدی: کل ۱۸۰ میلیون ریال باید پذیرفته شود، حتی بدون سند تحویل',
      'مؤدی: صرف پرداخت وجه بانکی برای اثبات تحویل تمام کالا کافی است',
    ];
    const findings = [
      'پذیرش دفاع مؤدی نسبت به ۱۲۰ میلیون ریال و تأیید مستدل بخش ۶۰ میلیون ریالی باقیمانده، صرفاً بر پایه مدارک همین پرونده',
      'رد کامل اعتراض بدون تحلیل اسناد',
      'پذیرش کامل ۱۸۰ میلیون ریال بدون وجود سند',
    ];
    return Card(key: const ValueKey('city-tax-board-case'), child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('هیأت حل اختلاف مالیاتی | پرونده ۱۴۰۵-۰۲۷',
          style: TextStyle(color: gold, fontWeight: FontWeight.w900, fontSize: 15)),
        const Text('نقش تو: عضو هیأت. استمع به دفاع نماینده اداره و مؤدی، اسناد را بررسی و پیش‌نویس رأی مستدل تهیه کن. این شبیه‌سازی آموزشی است.',
          style: TextStyle(fontSize: 11, height: 1.8)),
        const Divider(),
        const Text('سه دیدگاه در جلسه', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
        const ListTile(dense: true, leading: Icon(Icons.account_balance, color: gold), title: Text('نماینده اداره امور مالیاتی'), subtitle: Text('دفاع از مبنای تشخیص و توضیح مستندات پرونده')),
        const ListTile(dense: true, leading: Icon(Icons.person, color: gold), title: Text('مؤدی / نماینده قانونی'), subtitle: Text('ارائه دفاعیات، اسناد و توضیح درباره بخش مورد اختلاف')),
        const ListTile(dense: true, leading: Icon(Icons.gavel, color: gold), title: Text('هیأت حل اختلاف'), subtitle: Text('بررسی مستقل ادله و صدور رأی مستدل در چارچوب قانون')),
        const Divider(),
        const Text('مدارک پرونده را بررسی کن', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
        ...docs.asMap().entries.map((entry) => CheckboxListTile(
          key: ValueKey('city-board-evidence-${entry.key}'),
          value: _reviewedBoardEvidence.contains(entry.value.$1),
          onChanged: (value) => setState(() {
            if (value == true) { _reviewedBoardEvidence.add(entry.value.$1); }
            else { _reviewedBoardEvidence.remove(entry.value.$1); }
          }),
          controlAffinity: ListTileControlAffinity.leading,
          title: Text(entry.value.$1, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
          subtitle: Text(entry.value.$2, style: const TextStyle(fontSize: 11, height: 1.6)),
        )),
        const Divider(),
        DropdownButtonFormField<String>(
          key: const ValueKey('city-board-office-argument'), value: _restoredDecisionValue('city-board-office-argument', _boardTaxOfficeArgument), isExpanded: true,
          decoration: const InputDecoration(labelText: '۱) دفاع نماینده اداره', border: OutlineInputBorder()),
          items: officeOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 3, overflow: TextOverflow.ellipsis))).toList(),
          onChanged: (v) { setState(() => _boardTaxOfficeArgument = v); _saveDecisionAnswer('city-board-office-argument', v); },
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          key: const ValueKey('city-board-taxpayer-argument'), value: _restoredDecisionValue('city-board-taxpayer-argument', _boardTaxpayerArgument), isExpanded: true,
          decoration: const InputDecoration(labelText: '۲) دفاع مؤدی', border: OutlineInputBorder()),
          items: taxpayerOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 3, overflow: TextOverflow.ellipsis))).toList(),
          onChanged: (v) { setState(() => _boardTaxpayerArgument = v); _saveDecisionAnswer('city-board-taxpayer-argument', v); },
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          key: const ValueKey('city-board-finding'), value: _restoredDecisionValue('city-board-finding', _boardFinding), isExpanded: true,
          decoration: const InputDecoration(labelText: '۳) جمع‌بندی و نتیجه پیشنهادی', border: OutlineInputBorder()),
          items: findings.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 3, overflow: TextOverflow.ellipsis))).toList(),
          onChanged: (v) { setState(() => _boardFinding = v); _saveDecisionAnswer('city-board-finding', v); },
        ),
        const SizedBox(height: 12),
        FilledButton.icon(key: const ValueKey('city-check-tax-board-case'),
          onPressed: taxBoardCaseSolved ? null : _checkTaxBoardCase,
          icon: const Icon(Icons.gavel_rounded), label: const Text('تنظیم پیش‌نویس رأی هیأت')),
        if (taxBoardFeedback != null)
          Padding(padding: const EdgeInsets.only(top: 10), child: Text(taxBoardFeedback!,
            key: const ValueKey('city-tax-board-feedback'), style: const TextStyle(height: 1.8, fontWeight: FontWeight.w700))),
        const Divider(),
        const Text('مبنای قانونی: ماده ۲۴۴ قانون مالیات‌های مستقیم با متن جایگزین‌شده به موجب ماده ۵۰ قانون مالیات بر ارزش افزوده. این بازی ترکیب و نقش‌ها را آموزشی نمایش می‌دهد؛ رأی واقعی باید مطابق متن کامل و جاری قانون و مقررات مربوط صادر شود.',
          style: TextStyle(color: gold, fontSize: 10, height: 1.8)),
        TextButton(onPressed: () => setState(() => taxBoardCaseOpen = false), child: const Text('بازگشت به اداره')),
      ]),
    ));
  }

  void _openObjectionCase() {
    _markCaseStarted('city-open-objection-case');
    setState(() {
      objectionCaseOpen = true;
      documentAuditOpen = false;
      complexAuditCaseOpen = false;
      forensicAuditCaseOpen = false;
      taxAdjustmentCaseOpen = false;
      practicalCaseOpen = false;
      auditWorksheetOpen = false;
      auditWorkflowOpen = false;
      caseOpen = false;
      objectionCaseSolved = false;
      _reviewedObjectionDocuments.clear();
      _objectionDeadlineDecision = null;
      _objectionEvidenceDecision = null;
      _objectionAdjustmentDecision = null;
      objectionFeedback = null;
      feedback = null;
    });
  }

  Future<void> _checkObjectionCase() async {
    const deadline = 'اعتراض کتبی در مهلت ۳۰ روز از تاریخ ابلاغ ثبت شده و باید رسیدگی مجدد شود';
    const evidence = 'اسناد جدید، تحویل ۱۲۰ میلیون ریال را در همان سال مالی تأیید می‌کند؛ ۶۰ میلیون ریال همچنان فاقد دلیل کافی است';
    const adjustment = 'در صورت پذیرش تعدیل ۱۲۰، درآمد تعدیل‌شده قطعی است؛ در صورت عدم پذیرش، فقط مابه‌التفاوت مورد اعتراض به هیأت ارجاع می‌شود';
    final allDocs = _reviewedObjectionDocuments.containsAll(const [
      'برگ تشخیص و گواهی ابلاغ',
      'اعتراض کتبی مؤدی و رسید ثبت',
      'رسید انبار تکمیلی به مبلغ ۱۲۰',
      'تأییدیه فروشنده و حواله حمل',
      'دفتر معین حساب پرداختنی',
    ]);
    final correct = allDocs && _objectionDeadlineDecision == deadline &&
      _objectionEvidenceDecision == evidence && _objectionAdjustmentDecision == adjustment;
    final report = [
      'صورتجلسه رسیدگی مجدد به اعتراض | پرونده ۱۴۰۵-۰۲۶ | شرکت پخش باران',
      'برگ تشخیص در تاریخ ۱۴۰۵/۰۴/۱۰ ابلاغ شده و اعتراض کتبی در تاریخ ۱۴۰۵/۰۴/۲۸ ثبت شده است؛ اعتراض در مهلت ۳۰ روزه ماده ۲۳۸ است.',
      'اسناد جدید: رسید انبار، تأییدیه فروشنده و حواله حمل، تحویل ۱۲۰ میلیون ریال از مبلغ مورد اختلاف ۱۸۰ را در همان سال مالی تأیید می‌کند.',
      'مبلغ ۶۰ میلیون ریال باقی‌مانده فاقد سند کافی تحویل است و باید در حدود موضوع اعتراض بررسی شود.',
      'پیشنهاد: تعدیل ۱۲۰ میلیون ریال از افزایش درآمد مشمول مالیات؛ در صورت قبول مؤدی، درآمد تعدیل‌شده قطعی است. در صورت عدم قبول، مابه‌التفاوت مورد اعتراض به هیأت حل اختلاف مالیاتی ارجاع شود.',
      'مهلت رسیدگی مسئول مربوط: حداکثر ۴۵ روز از تاریخ ثبت درخواست؛ تصمیم باید مستدل و مستند باشد.',
      'مستند: ماده ۲۳۸ قانون مالیات‌های مستقیم. ماده ۲۳۹ نیز آثار عدم اعتراض در مهلت و مختومه شدن در صورت قبول/توافق را بیان می‌کند.',
      'این صورتجلسه پیشنهادی و آموزشی است و جایگزین تصمیم مقام مالیاتی یا رأی هیأت نیست.',
    ].join('\n');
    setState(() {
      objectionCaseSolved = correct;
      objectionFeedback = correct
        ? 'درست است. اعتراض به‌موقع است؛ اسناد ۱۲۰ را پشتیبانی می‌کنند و ۶۰ باقی‌مانده باید در مسیر قانونی تعیین تکلیف شود. صورتجلسه ذخیره شد.'
        : 'پرونده را کامل بررسی کن. تاریخ ابلاغ و ثبت، اسناد تحویل تکمیلی و اثر قبول یا عدم قبول تعدیل را در ماده ۲۳۸ دنبال کن.';
      if (correct) {
        lastAuditReport = report;
        _recordActiveCaseCompletion(report);
      }
    });
    if (correct) await _persistProgress();
  }

  Widget _objectionCasePanel() {
    const docs = [
      ('برگ تشخیص و گواهی ابلاغ', 'تاریخ ابلاغ: ۱۴۰۵/۰۴/۱۰؛ مبلغ مورد اختلاف بابت کسری تحویل: ۱۸۰ میلیون ریال.'),
      ('اعتراض کتبی مؤدی و رسید ثبت', 'تاریخ ثبت اعتراض: ۱۴۰۵/۰۴/۲۸؛ اعتراض با ذکر دلایل و درخواست رسیدگی مجدد ثبت شده است.'),
      ('رسید انبار تکمیلی به مبلغ ۱۲۰', 'رسید ورود کالا به تاریخ ۱۴۰۵/۱۲/۲۰؛ مبلغ ۱۲۰ میلیون ریال و مرتبط با همان سفارش است.'),
      ('تأییدیه فروشنده و حواله حمل', 'فروشنده تحویل ۱۲۰ را تأیید کرده و حواله حمل با رسید انبار مطابقت دارد.'),
      ('دفتر معین حساب پرداختنی', 'مانده ۶۰ میلیون ریال بابت بخش تحویل‌نشده در حساب پرداختنی باقی مانده است؛ سند تسویه یا تحویل برای این بخش ارائه نشده است.'),
    ];
    const deadlineOptions = [
      'اعتراض کتبی در مهلت ۳۰ روز از تاریخ ابلاغ ثبت شده و باید رسیدگی مجدد شود',
      'اعتراض خارج از مهلت است چون از تاریخ صدور برگ تشخیص محاسبه می‌شود',
      'اعتراض فقط با پرداخت کامل مالیات قابل بررسی است',
    ];
    const evidenceOptions = [
      'اسناد جدید، تحویل ۱۲۰ میلیون ریال را در همان سال مالی تأیید می‌کند؛ ۶۰ میلیون ریال همچنان فاقد دلیل کافی است',
      'تمام ۱۸۰ میلیون ریال باید بدون بررسی پذیرفته شود',
      'هیچ‌یک از اسناد جدید قابل بررسی نیستند چون پس از صدور برگ تشخیص ارائه شده‌اند',
    ];
    const adjustmentOptions = [
      'در صورت پذیرش تعدیل ۱۲۰، درآمد تعدیل‌شده قطعی است؛ در صورت عدم پذیرش، فقط مابه‌التفاوت مورد اعتراض به هیأت ارجاع می‌شود',
      'با هر میزان تعدیل، تمام پرونده خودکار به هیأت ارجاع می‌شود',
      'مسئول رسیدگی می‌تواند بدون رضایت مؤدی کل اختلاف را قطعی کند',
    ];
    return Card(key: const ValueKey('city-objection-case'), child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('جلسه رسیدگی به اعتراض | پرونده ۱۴۰۵-۰۲۶',
          style: TextStyle(color: gold, fontWeight: FontWeight.w900, fontSize: 15)),
        const Text('نقش تو: مسئول رسیدگی مجدد. اعتراض مؤدی را ثبت‌شده فرض کن، اسناد دفاعی را بررسی و درباره تعدیل یا ارجاع اختلاف تصمیم بگیر.',
          style: TextStyle(fontSize: 11, height: 1.8)),
        const Divider(),
        const Text('خط زمانی پرونده', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
        const Text('ابلاغ برگ تشخیص: ۱۴۰۵/۰۴/۱۰\nثبت اعتراض: ۱۴۰۵/۰۴/۲۸\nمهلت اعتراض: ۳۰ روز از تاریخ ابلاغ\nمهلت رسیدگی مسئول: حداکثر ۴۵ روز از تاریخ ثبت درخواست',
          style: TextStyle(fontSize: 11, height: 1.9)),
        const Divider(),
        const Text('مدارک دفاعی مؤدی', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
        ...docs.asMap().entries.map((entry) => Card(
          color: const Color(0x182F8F68),
          child: CheckboxListTile(
            key: ValueKey('city-objection-doc-${entry.key}'),
            value: _reviewedObjectionDocuments.contains(entry.value.$1),
            onChanged: (value) => setState(() {
              if (value == true) { _reviewedObjectionDocuments.add(entry.value.$1); }
              else { _reviewedObjectionDocuments.remove(entry.value.$1); }
            }),
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(entry.value.$1, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
            subtitle: Text(entry.value.$2, style: const TextStyle(fontSize: 11, height: 1.6)),
          ),
        )),
        const Divider(),
        DropdownButtonFormField<String>(
          key: const ValueKey('city-objection-deadline'), value: _restoredDecisionValue('city-objection-deadline', _objectionDeadlineDecision), isExpanded: true,
          decoration: const InputDecoration(labelText: '۱) تشخیص مهلت اعتراض', border: OutlineInputBorder()),
          items: deadlineOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 3, overflow: TextOverflow.ellipsis))).toList(),
          onChanged: (v) { setState(() => _objectionDeadlineDecision = v); _saveDecisionAnswer('city-objection-deadline', v); },
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          key: const ValueKey('city-objection-evidence'), value: _restoredDecisionValue('city-objection-evidence', _objectionEvidenceDecision), isExpanded: true,
          decoration: const InputDecoration(labelText: '۲) ارزیابی اسناد دفاعی', border: OutlineInputBorder()),
          items: evidenceOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 3, overflow: TextOverflow.ellipsis))).toList(),
          onChanged: (v) { setState(() => _objectionEvidenceDecision = v); _saveDecisionAnswer('city-objection-evidence', v); },
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          key: const ValueKey('city-objection-adjustment'), value: _restoredDecisionValue('city-objection-adjustment', _objectionAdjustmentDecision), isExpanded: true,
          decoration: const InputDecoration(labelText: '۳) تصمیم نهایی طبق ماده ۲۳۸', border: OutlineInputBorder()),
          items: adjustmentOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 3, overflow: TextOverflow.ellipsis))).toList(),
          onChanged: (v) { setState(() => _objectionAdjustmentDecision = v); _saveDecisionAnswer('city-objection-adjustment', v); },
        ),
        const SizedBox(height: 12),
        FilledButton.icon(key: const ValueKey('city-check-objection-case'),
          onPressed: objectionCaseSolved ? null : _checkObjectionCase,
          icon: const Icon(Icons.gavel_rounded), label: const Text('ثبت تصمیم رسیدگی مجدد')),
        if (objectionFeedback != null)
          Padding(padding: const EdgeInsets.only(top: 10), child: Text(objectionFeedback!,
            key: const ValueKey('city-objection-feedback'), style: const TextStyle(height: 1.8, fontWeight: FontWeight.w700))),
        const Divider(),
        const Text('مستند قانونی: ماده ۲۳۸ قانون مالیات‌های مستقیم؛ مهلت ۳۰ روز برای درخواست کتبی رسیدگی مجدد، مهلت حداکثر ۴۵ روز برای رسیدگی مسئول مربوط و تعیین تکلیف تعدیل یا ارجاع مابه‌التفاوت به هیأت. ماده ۲۳۹ آثار قبول و عدم اعتراض را بیان می‌کند.',
          style: TextStyle(color: gold, fontSize: 10, height: 1.8)),
        TextButton(onPressed: () => setState(() => objectionCaseOpen = false), child: const Text('بازگشت به اداره')),
      ]),
    ));
  }

  void _openDocumentAuditCase() {
    _markCaseStarted('city-open-document-audit-case');
    setState(() {
      documentAuditOpen = true;
      complexAuditCaseOpen = false;
      forensicAuditCaseOpen = false;
      taxAdjustmentCaseOpen = false;
      practicalCaseOpen = false;
      auditWorksheetOpen = false;
      auditWorkflowOpen = false;
      caseOpen = false;
      documentAuditSolved = false;
      _reviewedAuditDocuments.clear();
      _documentFinding = null;
      _documentConclusion = null;
      _documentReportBasis = null;
      documentAuditFeedback = null;
      feedback = null;
    });
  }

  Future<void> _checkDocumentAuditCase() async {
    const finding = 'عدم انطباق مقدار تحویل‌شده با صورتحساب؛ نیازمند تطبیق حواله انبار و صورتجلسه کسری';
    const conclusion = 'فعلاً فقط بخش فاقد تحویل مستند را در حد قرینه ثبت کن؛ از انتساب قطعی معامله صوری خودداری کن';
    const basis = 'در گزارش، فعالیت، مبلغ، اسناد مؤید و نحوه محاسبه را روشن و قابل پیگیری درج کن';
    final allDocs = _reviewedAuditDocuments.containsAll(const [
      'قرارداد خرید و سفارش کالا', 'صورتحساب الکترونیکی فروشنده',
      'رسید انبار و حواله ورود', 'گردش بانکی و سند پرداخت',
      'مکاتبه فروشنده درباره کسری تحویل',
    ]);
    final correct = allDocs && _documentFinding == finding &&
        _documentConclusion == conclusion && _documentReportBasis == basis;
    final report = [
      'گزارش کار رسیدگی پیشنهادی | پرونده ۱۴۰۵-۰۲۵ | شرکت پخش باران',
      'موضوع: بررسی اختلاف خرید کالا و ادعای تحویل ناقص',
      'قرارداد و سفارش: ۱٬۰۰۰ میلیون ریال؛ صورتحساب الکترونیکی: ۱٬۰۰۰ میلیون ریال.',
      'پرداخت بانکی: ۱٬۰۰۰ میلیون ریال؛ رسید انبار: ۸۲۰ میلیون ریال.',
      'مکاتبه فروشنده: اعلام کسری تحویل به مبلغ ۱۸۰ میلیون ریال و وعده ارسال در ماه بعد؛ رسید تکمیلی در پرونده موجود نیست.',
      'یافته: عدم انطباق مقدار تحویل‌شده با صورتحساب؛ مبلغ ۱۸۰ میلیون ریال نیازمند پیگیری و تطبیق با تحویل بعدی، برگشت، اصلاح صورتحساب و وضعیت بدهی/طلب است.',
      'نتیجه پیشنهادی: فعلاً فقط بخش فاقد تحویل مستند به‌عنوان قرینه درج شود؛ معامله صوری یا هزینه غیرقابل قبول بودن آن بدون تکمیل رسیدگی احراز نمی‌شود.',
      'مستند تنظیم گزارش: ماده ۲۳۷ قانون مالیات‌های مستقیم؛ برگ تشخیص باید بر مأخذ صحیح، دلایل و اطلاعات کافی استوار و فعالیت‌ها و درآمدها صریح و روشن درج شوند.',
      'اقدام بعدی: اخذ تأییدیه فروشنده، بررسی رسید تکمیلی دوره بعد، اصلاح یا ابطال صورتحساب، وضعیت حساب پرداختنی و ثبت انبار.',
      'این گزارش تمرینی است و جایگزین تصمیم نهایی رسیدگی نیست.',
    ].join('\n');
    setState(() {
      documentAuditSolved = correct;
      documentAuditFeedback = correct
        ? 'عالی! مدارک را کامل بررسی کردی و نتیجه را با احتیاط حرفه‌ای تنظیم کردی. گزارش مستند ذخیره شد.'
        : 'هنوز پرونده کامل نیست. همه پنج سند را بررسی کن، یافته را دقیق انتخاب کن و از نتیجه‌گیری قطعی بدون دلیل کافی خودداری کن.';
      if (correct) {
        lastAuditReport = report;
        _recordActiveCaseCompletion(report);
      }
    });
    if (correct) await _persistProgress();
  }

  Widget _documentAuditCasePanel() {
    const docs = [
      ('قرارداد خرید و سفارش کالا', 'مبلغ قرارداد ۱٬۰۰۰؛ تحویل یک محموله در دو مرحله پیش‌بینی شده است.'),
      ('صورتحساب الکترونیکی فروشنده', 'صورتحساب ثبت‌شده در سامانه: ۱٬۰۰۰ میلیون ریال؛ وضعیت صورتحساب فعال است.'),
      ('رسید انبار و حواله ورود', 'ورود کالای ثبت‌شده در انبار: ۸۲۰ میلیون ریال؛ رسید مرحله دوم پیوست نشده است.'),
      ('گردش بانکی و سند پرداخت', 'پرداخت بانکی به فروشنده: ۱٬۰۰۰ میلیون ریال؛ پرداخت به‌تنهایی اثبات تحویل کامل نیست.'),
      ('مکاتبه فروشنده درباره کسری تحویل', 'فروشنده کسری ۱۸۰ میلیون ریالی را تأیید کرده و وعده ارسال در ماه بعد داده است.'),
    ];
    const findings = [
      'عدم انطباق مقدار تحویل‌شده با صورتحساب؛ نیازمند تطبیق حواله انبار و صورتجلسه کسری',
      'معامله صوری و هزینه غیرقابل قبول به‌طور قطعی احراز شده است',
      'کل مبلغ صورتحساب بدون بررسی بیشتر قابل قبول است',
    ];
    const conclusions = [
      'فعلاً فقط بخش فاقد تحویل مستند را در حد قرینه ثبت کن؛ از انتساب قطعی معامله صوری خودداری کن',
      'کل مبلغ ۱٬۰۰۰ را فوراً رد کن و فروشنده را متخلف قطعی بدان',
      'به دلیل پرداخت کامل، تحویل کامل کالا را قطعی فرض کن',
    ];
    const bases = [
      'در گزارش، فعالیت، مبلغ، اسناد مؤید و نحوه محاسبه را روشن و قابل پیگیری درج کن',
      'صرفاً عبارت «هزینه غیرقابل قبول است» را بدون ذکر سند و محاسبه بنویس',
      'فقط مبلغ نهایی را ذکر کن و مدارک مبنا را حذف کن',
    ];
    return Card(key: const ValueKey('city-document-audit-case'), child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('پرونده اسنادی ۱۴۰۵-۰۲۵ | شرکت پخش باران',
          style: TextStyle(color: gold, fontWeight: FontWeight.w900, fontSize: 15)),
        const Text('نقش تو: ممیز پرونده. اسناد را یک‌به‌یک باز کن، یافته را استخراج کن و گزارش مستدل تنظیم کن.',
          style: TextStyle(fontSize: 11, height: 1.8)),
        const Divider(),
        const Text('پوشه اسناد پرونده', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
        ...docs.asMap().entries.map((entry) => Card(
          color: const Color(0x182F8F68),
          child: CheckboxListTile(
            key: ValueKey('city-doc-${entry.key}'),
            value: _reviewedAuditDocuments.contains(entry.value.$1),
            onChanged: (value) => setState(() {
              if (value == true) { _reviewedAuditDocuments.add(entry.value.$1); }
              else { _reviewedAuditDocuments.remove(entry.value.$1); }
            }),
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(entry.value.$1, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
            subtitle: Text(entry.value.$2, style: const TextStyle(fontSize: 11, height: 1.6)),
          ),
        )),
        const Divider(),
        DropdownButtonFormField<String>(
          key: const ValueKey('city-document-finding'), value: _restoredDecisionValue('city-document-finding', _documentFinding), isExpanded: true,
          decoration: const InputDecoration(labelText: 'یافته اصلی رسیدگی', border: OutlineInputBorder()),
          items: findings.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 3, overflow: TextOverflow.ellipsis))).toList(),
          onChanged: (v) { setState(() => _documentFinding = v); _saveDecisionAnswer('city-document-finding', v); },
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          key: const ValueKey('city-document-conclusion'), value: _restoredDecisionValue('city-document-conclusion', _documentConclusion), isExpanded: true,
          decoration: const InputDecoration(labelText: 'نتیجه‌گیری حرفه‌ای', border: OutlineInputBorder()),
          items: conclusions.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 3, overflow: TextOverflow.ellipsis))).toList(),
          onChanged: (v) { setState(() => _documentConclusion = v); _saveDecisionAnswer('city-document-conclusion', v); },
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          key: const ValueKey('city-document-report-basis'), value: _restoredDecisionValue('city-document-report-basis', _documentReportBasis), isExpanded: true,
          decoration: const InputDecoration(labelText: 'استاندارد تنظیم گزارش', border: OutlineInputBorder()),
          items: bases.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontSize: 11), maxLines: 3, overflow: TextOverflow.ellipsis))).toList(),
          onChanged: (v) { setState(() => _documentReportBasis = v); _saveDecisionAnswer('city-document-report-basis', v); },
        ),
        const SizedBox(height: 12),
        FilledButton.icon(key: const ValueKey('city-check-document-audit'),
          onPressed: documentAuditSolved ? null : _checkDocumentAuditCase,
          icon: const Icon(Icons.description_rounded), label: const Text('تنظیم و ثبت گزارش رسیدگی')),
        if (documentAuditFeedback != null)
          Padding(padding: const EdgeInsets.only(top: 10), child: Text(documentAuditFeedback!,
            key: const ValueKey('city-document-audit-feedback'), style: const TextStyle(height: 1.8, fontWeight: FontWeight.w700))),
        const Divider(),
        const Text('مستند قانونی: ماده ۲۳۷ قانون مالیات‌های مستقیم؛ ضرورت اتکای برگ تشخیص به مأخذ صحیح، دلایل و اطلاعات کافی و روشن بودن فعالیت‌ها و درآمدها برای مؤدی.',
          style: TextStyle(color: gold, fontSize: 10, height: 1.8)),
        TextButton(onPressed: () => setState(() => documentAuditOpen = false), child: const Text('بازگشت به اداره')),
      ]),
    ));
  }

  void _openComplexAuditCase() {
    _markCaseStarted('city-open-complex-audit-case');
    setState(() {
      complexAuditCaseOpen = true;
      forensicAuditCaseOpen = false;
      taxAdjustmentCaseOpen = false;
      practicalCaseOpen = false;
      auditWorksheetOpen = false;
      auditWorkflowOpen = false;
      caseOpen = false;
      complexAuditCaseSolved = false;
      complexAuditFeedback = null;
      _complexSalesGapController.clear();
      _complexCogsGapController.clear();
      _complexRelatedPartyRiskController.clear();
      _complexNoEInvoiceCostController.clear();
      _complexInvoiceAction = null;
      _complexExpenseAction = null;
      _complexRelatedAction = null;
      feedback = null;
    });
  }

  Future<void> _checkComplexAuditCase() async {
    final sales = _parsePersianAmount(_complexSalesGapController.text);
    final cogs = _parsePersianAmount(_complexCogsGapController.text);
    final related = _parsePersianAmount(_complexRelatedPartyRiskController.text);
    final expense = _parsePersianAmount(_complexNoEInvoiceCostController.text);
    if (sales == null || cogs == null || related == null || expense == null ||
        _complexInvoiceAction == null || _complexExpenseAction == null || _complexRelatedAction == null) {
      setState(() => complexAuditFeedback = 'چهار مبلغ و هر سه تصمیم رسیدگی را تکمیل کن.');
      return;
    }
    const invoice = 'بررسی صورتحساب‌های ابطالی و برگشتی؛ در صورت احراز تخلف، اقدام مستند طبق ماده ۹';
    const expenseAction = 'رسیدگی به اعلام مؤدی از طریق کارپوشه تجاری طبق تبصره ۵ ماده ۵';
    const relatedAction = 'احراز واقعیت خدمت و متعارف بودن مبلغ؛ عدم رد صرفاً به علت وابستگی';
    final correct = sales == 300 && cogs == 400 && related == 80 && expense == 250 &&
        _complexInvoiceAction == invoice && _complexExpenseAction == expenseAction &&
        _complexRelatedAction == relatedAction;
    final report = [
      'پرونده تخصصی شماره ۱۴۰۵-۰۲۴ | شرکت بازرگانی سپیدار',
      'واحد ارقام: میلیون ریال',
      'فروش دفاتر ۱۴٬۸۰۰؛ صورتحساب سامانه ۱۶٬۱۰۰؛ ابطال ۶۰۰؛ برگشت ۴۰۰؛ مغایرت خالص ۳۰۰.',
      'بهای تمام‌شده ثبت‌شده ۹٬۶۰۰؛ موجودی اول ۱٬۸۰۰ + خرید ۹٬۵۰۰ - موجودی پایان ۲٬۱۰۰ = ۹٬۲۰۰؛ اختلاف نیازمند رسیدگی ۴۰۰.',
      'خدمت شخص وابسته ۸۰۰؛ مبلغ قابل مقایسه ۷۲۰؛ بخش نیازمند بررسی ۸۰.',
      'هزینه فاقد صورتحساب الکترونیکی ۲۵۰ که در کارپوشه تجاری اعلام شده؛ رسیدگی طبق تبصره ۵ ماده ۵.',
      'مستندات: ماده ۹ و تبصره ۵ ماده ۵ قانون پایانه‌های فروشگاهی؛ مواد ۱۴۷ و ۱۴۸ قانون مالیات‌های مستقیم حسب ماهیت هزینه.',
      'اختلاف محاسباتی به‌تنهایی اثبات کتمان فروش یا رد هزینه نیست؛ اسناد اصلاحی، برگشت، موجودی، تحویل کالا، قرارداد و انجام خدمت باید بررسی شوند.',
      'پرونده فرضی و آموزشی است و نتیجه قطعی مالیاتی صادر نمی‌کند.',
    ].join('\n');
    setState(() {
      complexAuditCaseSolved = correct;
      complexAuditFeedback = correct
        ? 'تصمیم‌های رسیدگی صحیح است. مغایرت فروش ۳۰۰، اختلاف بهای تمام‌شده ۴۰۰ و ریسک مبلغ خدمت وابسته ۸۰ میلیون ریال شناسایی شد. گزارش ذخیره شد.'
        : 'محاسبات و تصمیم‌ها را بازبینی کن؛ به ابطال و برگشت فروش، فرمول موجودی کالا، اسناد خدمت شخص وابسته و مسیر کارپوشه تجاری توجه کن.';
      if (correct) {
        lastAuditReport = report;
        _recordActiveCaseCompletion(report);
      }
    });
    if (correct) await _persistProgress();
  }

  Widget _complexAuditCasePanel() {
    Widget row(String title, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(children: [
        Expanded(child: Text(title, style: const TextStyle(fontSize: 11, color: Colors.white70))),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 11)),
      ]),
    );
    Widget field(String label, TextEditingController controller, String key) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: TextField(key: ValueKey(key), controller: controller, keyboardType: TextInputType.number,
        textAlign: TextAlign.right,
        decoration: const InputDecoration(helperText: 'میلیون ریال', border: OutlineInputBorder()).copyWith(labelText: label)),
    );
    Widget decision(String label, String key, String? value, List<String> options, ValueChanged<String?> onChanged) =>
      Padding(padding: const EdgeInsets.only(top: 9), child: DropdownButtonFormField<String>(
        key: ValueKey(key), value: value, isExpanded: true,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
        items: options.map((v) => DropdownMenuItem(value: v, child: Text(v, maxLines: 3, overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 11)))).toList(),
        onChanged: onChanged,
      ));
    const invoiceOptions = [
      'بررسی صورتحساب‌های ابطالی و برگشتی؛ در صورت احراز تخلف، اقدام مستند طبق ماده ۹',
      'کل اختلاف سامانه را بدون بررسی، درآمد کتمان‌شده قطعی تلقی کن',
      'به دلیل وجود برگشت فروش، کل اختلاف را نادیده بگیر',
    ];
    const expenseOptions = [
      'رسیدگی به اعلام مؤدی از طریق کارپوشه تجاری طبق تبصره ۵ ماده ۵',
      'هزینه را بدون رسیدگی صرفاً به علت نبود صورتحساب رد کن',
      'هزینه را بدون بررسی، قطعی و قابل قبول اعلام کن',
    ];
    const relatedOptions = [
      'احراز واقعیت خدمت و متعارف بودن مبلغ؛ عدم رد صرفاً به علت وابستگی',
      'رد کل هزینه فقط به دلیل وابستگی طرفین',
      'پذیرش کل مبلغ بدون بررسی قرارداد و شواهد انجام خدمت',
    ];
    return Card(key: const ValueKey('city-complex-audit-case'), child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('پرونده تخصصی ۱۴۰۵-۰۲۴ | شرکت بازرگانی سپیدار',
          style: TextStyle(color: gold, fontWeight: FontWeight.w900, fontSize: 15)),
        const Text('تطبیق دفاتر، سامانه مؤدیان، موجودی کالا و معامله با شخص وابسته؛ همه مبالغ میلیون ریال است.',
          style: TextStyle(fontSize: 11, height: 1.8)),
        const Divider(),
        const Text('الف) فروش و صورتحساب‌ها', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
        row('فروش ثبت‌شده در دفاتر', '۱۴٬۸۰۰'),
        row('صورتحساب‌های سامانه', '۱۶٬۱۰۰'),
        row('ابطال مستند', '۶۰۰'),
        row('برگشت فروش مستند', '۴۰۰'),
        field('مغایرت خالص فروش', _complexSalesGapController, 'city-complex-sales-gap'),
        decision('اقدام درباره مغایرت فروش', 'city-complex-invoice-action', _complexInvoiceAction, invoiceOptions,
          (v) => setState(() => _complexInvoiceAction = v)),
        const Divider(),
        const Text('ب) آزمون بهای تمام‌شده', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
        row('موجودی اول دوره', '۱٬۸۰۰'),
        row('خرید طی دوره', '۹٬۵۰۰'),
        row('موجودی پایان دوره', '۲٬۱۰۰'),
        row('بهای تمام‌شده ثبت‌شده', '۹٬۶۰۰'),
        field('اختلاف بهای تمام‌شده', _complexCogsGapController, 'city-complex-cogs-gap'),
        const Text('فرمول: موجودی اول + خرید - موجودی پایان. اختلاف، نقطه شروع رسیدگی است نه دلیل قطعی رد هزینه.',
          style: TextStyle(fontSize: 10, height: 1.7, color: Colors.white70)),
        const Divider(),
        const Text('پ) معامله با شخص وابسته', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
        row('مبلغ خدمت ثبت‌شده', '۸۰۰'),
        row('مبلغ قابل مقایسه اولیه', '۷۲۰'),
        const Text('قرارداد و گزارش خدمت موجود است؛ دامنه خدمت، مبنای قیمت‌گذاری و علت اختلاف باید بررسی شود.',
          style: TextStyle(fontSize: 11, height: 1.7)),
        field('مبلغ نیازمند بررسی بیشتر', _complexRelatedPartyRiskController, 'city-complex-related-risk'),
        decision('اقدام درباره هزینه شخص وابسته', 'city-complex-related-action', _complexRelatedAction, relatedOptions,
          (v) => setState(() => _complexRelatedAction = v)),
        const Divider(),
        const Text('ت) هزینه فاقد صورتحساب الکترونیکی', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
        row('هزینه اعلام‌شده در کارپوشه تجاری', '۲۵۰'),
        field('مبلغ هزینه نیازمند رسیدگی', _complexNoEInvoiceCostController, 'city-complex-no-invoice-cost'),
        decision('اقدام قانونی درباره هزینه', 'city-complex-expense-action', _complexExpenseAction, expenseOptions,
          (v) => setState(() => _complexExpenseAction = v)),
        const SizedBox(height: 12),
        FilledButton.icon(key: const ValueKey('city-check-complex-audit'), onPressed: complexAuditCaseSolved ? null : _checkComplexAuditCase,
          icon: const Icon(Icons.fact_check_rounded), label: const Text('ارزیابی یافته‌ها و ثبت گزارش')),
        if (complexAuditFeedback != null)
          Padding(padding: const EdgeInsets.only(top: 10), child: Text(complexAuditFeedback!,
            key: const ValueKey('city-complex-audit-feedback'), style: const TextStyle(height: 1.8, fontWeight: FontWeight.w700))),
        const Divider(),
        const Text('مستندات آموزشی: ماده ۹ و تبصره ۵ ماده ۵ قانون پایانه‌های فروشگاهی و سامانه مؤدیان؛ مواد ۱۴۷ و ۱۴۸ قانون مالیات‌های مستقیم. در پرونده واقعی، وضعیت اجرای حکم در دوره رسیدگی و تمام اسناد باید بررسی شود.',
          style: TextStyle(color: gold, fontSize: 10, height: 1.8)),
        TextButton(onPressed: () => setState(() => complexAuditCaseOpen = false), child: const Text('بازگشت به اداره')),
      ]),
    ));
  }

  void _openForensicAuditCase() {
    _markCaseStarted('city-open-forensic-audit-case');
    setState(() {
      forensicAuditCaseOpen = true;
      taxAdjustmentCaseOpen = false;
      practicalCaseOpen = false;
      auditWorksheetOpen = false;
      auditWorkflowOpen = false;
      caseOpen = false;
      forensicAuditCaseSolved = false;
      forensicAuditFeedback = null;
      _unexplainedDepositController.clear();
      _closingReceivableController.clear();
      _personalExpenseController.clear();
      _forensicTaxableIncomeController.clear();
      feedback = null;
    });
  }

  Future<void> _checkForensicAuditCase() async {
    final unexplained = _parsePersianAmount(_unexplainedDepositController.text);
    final receivable = _parsePersianAmount(_closingReceivableController.text);
    final personal = _parsePersianAmount(_personalExpenseController.text);
    final taxable = _parsePersianAmount(_forensicTaxableIncomeController.text);
    if (unexplained == null || receivable == null || personal == null || taxable == null) {
      setState(() => forensicAuditFeedback = 'هر چهار مبلغ را به میلیون ریال وارد کن.');
      return;
    }
    final correct = unexplained == 0 && receivable == 300 &&
        personal == 400 && taxable == 2700;
    final report = [
      'پرونده تحلیلی شماره ۱۴۰۵-۰۲۳ | شرکت داده‌پرداز آفتاب',
      'واحد ارقام: میلیون ریال',
      'جمع بستانکار گردش حساب بانکی: ۱۸٬۹۰۰',
      'تسهیلات بانکی مستند: ۲٬۰۰۰؛ انتقال بین حساب‌های خود شرکت: ۳٬۱۰۰؛ افزایش سرمایه مستند: ۱٬۰۰۰؛ ودیعه قابل استرداد مستند: ۷۰۰',
      'واریزی باقیمانده منتسب به دریافت از مشتریان: ۱۲٬۱۰۰',
      'فروش خالص: ۱۳٬۱۰۰ صورتحساب منهای ۷۰۰ برگشت از فروش = ۱۲٬۴۰۰',
      'مطالبات پایان دوره: ۳۰۰؛ اختلاف واریزی توضیح‌نداده‌شده: صفر',
      'سود حسابداری: ۲٬۳۰۰؛ هزینه شخصی احرازشده: ۴۰۰؛ درآمد مشمول مالیات تمرینی: ۲٬۷۰۰',
      'مستند: ماده ۱۴۷ و ماده ۲۲۹ قانون مالیات‌های مستقیم.',
      'فرض پرونده: اسناد واریزهای غیرعملیاتی، برگشت فروش، مانده مطالبات و ماهیت شخصی هزینه در رسیدگی احراز شده‌اند.',
      'واریزی بانکی به‌تنهایی درآمد نیست؛ ماهیت هر تراکنش و اسناد آن باید بررسی شود. این گزارش آموزشی است.',
    ].join('\n');
    setState(() {
      forensicAuditCaseSolved = correct;
      forensicAuditFeedback = correct
          ? 'تحلیل درست است. واریزی توضیح‌نداده‌شده صفر، مطالبات ۳۰۰ و هزینه شخصی قابل انتساب ۴۰۰ است؛ درآمد مشمول مالیات تمرینی ۲٬۷۰۰ میلیون ریال. گزارش ذخیره شد.'
          : 'دوباره تطبیق بده: ۱۸٬۹۰۰ منهای وام، انتقال داخلی، افزایش سرمایه و ودیعه؛ فروش خالص ۱۳٬۱۰۰ منهای برگشت ۷۰۰؛ سپس مطالبات و هزینه شخصی را بررسی کن.';
      if (correct) {
        lastAuditReport = report;
        _recordActiveCaseCompletion(report);
      }
    });
    if (correct) await _persistProgress();
  }

  Widget _forensicAuditCasePanel() {
    Widget row(String title, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(children: [
        Expanded(child: Text(title, style: const TextStyle(fontSize: 12, color: Colors.white70))),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12)),
      ]),
    );
    Widget field(String label, TextEditingController controller, String key) => Padding(
      padding: const EdgeInsets.only(top: 10),
      child: TextField(
        key: ValueKey(key),
        controller: controller,
        keyboardType: TextInputType.number,
        textAlign: TextAlign.right,
        decoration: InputDecoration(labelText: label, helperText: 'میلیون ریال', border: const OutlineInputBorder()),
      ),
    );
    return Card(
      key: const ValueKey('city-forensic-audit-case'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('پرونده تحلیلی ۱۴۰۵-۰۲۳ | شرکت داده‌پرداز آفتاب',
            style: TextStyle(color: gold, fontWeight: FontWeight.w900, fontSize: 15)),
          const SizedBox(height: 6),
          const Text('این بار پاسخ آماده نیست. از روی گردش حساب، ترازنامه، صورت سود و زیان و مستندات، جریان‌های واقعی را کشف کن. همه ارقام میلیون ریال است.',
            style: TextStyle(fontSize: 12, height: 1.8)),
          const Divider(),
          const Text('۱) گردش حساب بانکی؛ جمع بستانکار: ۱۸٬۹۰۰',
            style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          row('قرارداد تسهیلات بانکی و واریز بانک', '۲٬۰۰۰'),
          row('انتقال از حساب دیگر خود شرکت', '۳٬۱۰۰'),
          row('واریز افزایش سرمایه با مصوبه مجمع', '۱٬۰۰۰'),
          row('ودیعه دریافتی قابل استرداد با قرارداد', '۷۰۰'),
          const Text('سایر واریزها از مشتریان یا بابت مطالبات فروش است. اسناد هر چهار قلم بالا در پرونده موجود است.',
            style: TextStyle(fontSize: 11, height: 1.7)),
          const Divider(),
          const Text('۲) اطلاعات فروش و ترازنامه',
            style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          row('صورتحساب‌های فروش صادرشده', '۱۳٬۱۰۰'),
          row('برگشت از فروش مستند و ثبت‌شده', '۷۰۰'),
          row('مانده حساب‌های دریافتنی پایان دوره', '۳۰۰'),
          const Text('مانده اول دوره مطالبات صفر است. بخشی از فروش خالص هنوز وصول نشده؛ سایر دریافت‌های مشتریان از طریق بانک وصول شده‌اند.',
            style: TextStyle(fontSize: 11, height: 1.7)),
          const Divider(),
          const Text('۳) صورت سود و زیان و سند هزینه مشکوک',
            style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          row('فروش خالص در دفاتر', '۱۲٬۴۰۰'),
          row('بهای تمام‌شده کالای فروش‌رفته', '۷٬۱۰۰'),
          row('جمع سایر هزینه‌های ثبت‌شده', '۳٬۰۰۰'),
          row('سود حسابداری قبل از مالیات', '۲٬۳۰۰'),
          const Text('درون مبلغ ۳٬۰۰۰، هزینه‌ای ۴۰۰ میلیونی بابت خرید شخصی مدیرعامل ثبت شده است. فاکتور و گردش پرداخت به نام شخص و اسناد تحویل کالا به نشانی منزل اوست؛ ارتباط با فعالیت شرکت احراز نشده است.',
            style: TextStyle(fontSize: 11, height: 1.7)),
          const Divider(),
          const Text('وظیفه مأمور رسیدگی؛ چهار خروجی را محاسبه کن',
            style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          field('واریزی بانکی توضیح‌داده‌نشده', _unexplainedDepositController, 'city-forensic-unexplained'),
          field('مانده مطالبات پایان دوره', _closingReceivableController, 'city-forensic-receivable'),
          field('هزینه شخصی قابل اضافه به سود', _personalExpenseController, 'city-forensic-personal-expense'),
          field('درآمد مشمول مالیات پیشنهادی', _forensicTaxableIncomeController, 'city-forensic-taxable-income'),
          const SizedBox(height: 10),
          FilledButton.icon(
            key: const ValueKey('city-check-forensic-audit'),
            onPressed: forensicAuditCaseSolved ? null : _checkForensicAuditCase,
            icon: const Icon(Icons.manage_search_rounded),
            label: const Text('ثبت نتیجه تطبیق و جمع‌بندی'),
          ),
          if (forensicAuditFeedback != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(forensicAuditFeedback!, key: const ValueKey('city-forensic-feedback'),
                style: const TextStyle(height: 1.8, fontWeight: FontWeight.w700)),
            ),
          const Divider(),
          const Text('راهنمای حقوقی: ماده ۲۲۹ امکان رسیدگی به دفاتر و اسناد مربوط را مقرر می‌کند؛ ماده ۱۴۷ شرایط هزینه قابل قبول را بیان می‌کند. صرف واریز به حساب، بدون بررسی ماهیت و اسناد، به‌تنهایی اثبات درآمد نیست.',
            style: TextStyle(color: gold, fontSize: 11, height: 1.8)),
          TextButton(
            onPressed: () => setState(() => forensicAuditCaseOpen = false),
            child: const Text('بازگشت به اداره'),
          ),
        ]),
      ),
    );
  }

  void _openTaxAdjustmentCase() {
    _markCaseStarted('city-open-tax-adjustment-case');
    setState(() {
      taxAdjustmentCaseOpen = true;
      practicalCaseOpen = false;
      auditWorksheetOpen = false;
      auditWorkflowOpen = false;
      caseOpen = false;
      taxAdjustmentCaseSolved = false;
      taxAdjustmentFeedback = null;
      _addBackController.clear();
      _exemptIncomeController.clear();
      _taxableIncomeController.clear();
      feedback = null;
    });
  }

  Future<void> _checkTaxAdjustmentCase() async {
    final addBack = _parsePersianAmount(_addBackController.text);
    final exempt = _parsePersianAmount(_exemptIncomeController.text);
    final taxable = _parsePersianAmount(_taxableIncomeController.text);
    if (addBack == null || exempt == null || taxable == null) {
      setState(() => taxAdjustmentFeedback = 'هر سه مبلغ را به میلیون ریال وارد کن.');
      return;
    }
    final correct = addBack == 500 && exempt == 1000 && taxable == 5100;
    final report = [
      'پرونده تمرینی شماره ۱۴۰۵-۰۲۲ | شرکت نمونه سپهر',
      'واحد ارقام: میلیون ریال',
      'سود حسابداری قبل از مالیات: ۵٬۶۰۰',
      'استهلاک ناشی از افزایش تجدید ارزیابی: ۲۰۰',
      'هزینه مرتبط با درآمد معاف: ۳۰۰',
      'درآمد معاف منظورشده در سود حسابداری: ۱٬۰۰۰',
      'جمع تعدیلات افزایشی: ۵۰۰',
      'کسر درآمد معاف: ۱٬۰۰۰',
      'درآمد مشمول مالیات تمرینی: ۵٬۱۰۰',
      'پاسخ کاربر: تعدیلات افزایشی ' + addBack.toString() + '؛ کسر درآمد معاف ' + exempt.toString() + '؛ درآمد مشمول مالیات ' + taxable.toString(),
      'مستند: تبصره ۲ ماده ۱۴۷ و تبصره ۱ ماده ۱۴۹ قانون مالیات‌های مستقیم.',
      'فرض پرونده: ماهیت و ارتباط هزینه‌ها با درآمد معاف، و تعلق استهلاک به مازاد تجدید ارزیابی، قبلاً با اسناد احراز شده است.',
      'این پرونده فرضی و آموزشی است و جایگزین محاسبه رسمی با بررسی همه مواد و معافیت‌ها نیست.',
    ].join('\n');
    setState(() {
      taxAdjustmentCaseSolved = correct;
      taxAdjustmentFeedback = correct
          ? 'درست است. ۵۰۰ تعدیل افزایشی، منهای ۱٬۰۰۰ درآمد معاف؛ درآمد مشمول مالیات تمرینی ۵٬۱۰۰ میلیون ریال. گزارش محاسبات ذخیره شد.'
          : 'محاسبه را دوباره بررسی کن: ۲۰۰ + ۳۰۰ تعدیل افزایشی؛ ۱٬۰۰۰ کسر درآمد معاف؛ سپس از سود حسابداری ۵٬۶۰۰ محاسبه کن.';
      if (correct) {
        lastAuditReport = report;
        _recordActiveCaseCompletion(report);
      }
    });
    if (correct) await _persistProgress();
  }

  Widget _taxAdjustmentCasePanel() {
    Widget row(String title, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(children: [
        Expanded(child: Text(title, style: const TextStyle(fontSize: 12, color: Colors.white70))),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12)),
      ]),
    );
    Widget field(String label, TextEditingController controller, String key) => Padding(
      padding: const EdgeInsets.only(top: 10),
      child: TextField(
        key: ValueKey(key),
        controller: controller,
        keyboardType: TextInputType.number,
        textAlign: TextAlign.right,
        decoration: InputDecoration(labelText: label, helperText: 'میلیون ریال', border: const OutlineInputBorder()),
      ),
    );
    return Card(
      key: const ValueKey('city-tax-adjustment-case'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('پرونده عملیاتی ۱۴۰۵-۰۲۲ | شرکت نمونه سپهر',
            style: TextStyle(color: gold, fontWeight: FontWeight.w900, fontSize: 15)),
          const SizedBox(height: 6),
          const Text('صورت سود و زیان و یادداشت‌های حسابداری را بررسی کن و تعدیلات مالیاتی را محاسبه کن. تمام مبالغ میلیون ریال است.',
            style: TextStyle(fontSize: 12, height: 1.8)),
          const Divider(),
          row('سود حسابداری قبل از مالیات', '۵٬۶۰۰'),
          row('استهلاک ناشی از افزایش تجدید ارزیابی', '۲۰۰'),
          row('هزینه مرتبط با درآمد معاف', '۳۰۰'),
          row('درآمد معاف ثبت‌شده در سود', '۱٬۰۰۰'),
          const Divider(),
          const Text('یادداشت‌های رسیدگی', style: TextStyle(fontWeight: FontWeight.w900)),
          const Text('۱) مبلغ ۲۰۰، تماماً ناشی از افزایش تجدید ارزیابی دارایی است و مستندات آن بررسی شده است.\n۲) مبلغ ۳۰۰ هزینه‌ای است که مستقیماً به تحصیل درآمد معاف مربوط است.\n۳) درآمد معاف ۱٬۰۰۰ در سود حسابداری منظور شده است.\n۴) سایر اقلام در این تمرین فاقد تعدیل هستند.',
            style: TextStyle(fontSize: 12, height: 1.8)),
          const Divider(),
          const Text('وظیفه مأمور رسیدگی', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          field('جمع تعدیلات افزایشی', _addBackController, 'city-tax-addbacks'),
          field('مبلغ کسر درآمد معاف', _exemptIncomeController, 'city-tax-exempt-deduction'),
          field('درآمد مشمول مالیات نهایی', _taxableIncomeController, 'city-tax-taxable-income'),
          const SizedBox(height: 10),
          FilledButton.icon(
            key: const ValueKey('city-check-tax-adjustments'),
            onPressed: taxAdjustmentCaseSolved ? null : _checkTaxAdjustmentCase,
            icon: const Icon(Icons.calculate_rounded),
            label: const Text('کنترل تعدیلات و محاسبه نهایی'),
          ),
          if (taxAdjustmentFeedback != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(taxAdjustmentFeedback!, key: const ValueKey('city-tax-adjustment-feedback'),
                style: const TextStyle(height: 1.8, fontWeight: FontWeight.w700)),
            ),
          const SizedBox(height: 8),
          const Text('مستندات: تبصره ۲ ماده ۱۴۷ (هزینه مرتبط با درآمد معاف) و تبصره ۱ ماده ۱۴۹ (استهلاک ناشی از افزایش تجدید ارزیابی). فرض‌های پرونده باید در رسیدگی واقعی احراز شوند.',
            style: TextStyle(color: gold, fontSize: 11, height: 1.8)),
          TextButton(
            onPressed: () => setState(() => taxAdjustmentCaseOpen = false),
            child: const Text('بازگشت به اداره'),
          ),
        ]),
      ),
    );
  }

  void _openPracticalAuditCase() {
    _markCaseStarted('city-open-practical-audit-case');
    setState(() {
      practicalCaseOpen = true;
      auditWorksheetOpen = false;
      auditWorkflowOpen = false;
      caseOpen = false;
      practicalCaseSolved = false;
      practicalCaseFeedback = null;
      _salesDifferenceController.clear();
      _purchaseDifferenceController.clear();
      feedback = null;
    });
  }

  int? _parsePersianAmount(String raw) {
    const persian = '۰۱۲۳۴۵۶۷۸۹';
    const arabic = '٠١٢٣٤٥٦٧٨٩';
    var normalized = raw.trim();
    for (var i = 0; i < 10; i++) {
      normalized = normalized.replaceAll(persian[i], '$i').replaceAll(arabic[i], '$i');
    }
    normalized = normalized.replaceAll(',', '').replaceAll('٬', '').replaceAll(' ', '');
    return int.tryParse(normalized);
  }

  Future<void> _checkPracticalAuditCase() async {
    final sales = _parsePersianAmount(_salesDifferenceController.text);
    final purchases = _parsePersianAmount(_purchaseDifferenceController.text);
    if (sales == null || purchases == null) {
      setState(() => practicalCaseFeedback = 'هر دو اختلاف را به میلیون ریال و فقط با عدد وارد کن.');
      return;
    }
    final correct = sales == 1700 && purchases == 700;
    final report = [
      'پرونده تمرینی شماره ۱۴۰۵-۰۲۱ | شرکت نمونه آریا',
      'واحد ارقام: میلیون ریال',
      'فروش اظهارشده: ۱۸٬۴۰۰',
      'فروش منعکس در صورتحساب‌های سامانه: ۲۰٬۱۰۰',
      'اختلاف فروش محاسباتی: ۱٬۷۰۰',
      'خرید اظهارشده: ۱۱٬۶۰۰',
      'خرید منعکس در صورتحساب‌های سامانه: ۱۰٬۹۰۰',
      'اختلاف خرید محاسباتی: ۷۰۰',
      'واریزی بانکی: ۲۲٬۸۰۰؛ شامل تسهیلات مستند ۱٬۲۰۰ و انتقال بین‌حسابی مستند ۲٬۴۰۰.',
      'پاسخ کاربر: اختلاف فروش ' + sales.toString() + ' و اختلاف خرید ' + purchases.toString() + ' میلیون ریال.',
      'نتیجه آموزشی: اختلاف داده‌ای به‌تنهایی درآمد مشمول مالیات یا تخلف قطعی را اثبات نمی‌کند. صورتحساب‌های اصلاحی/ابطالی، برگشت از فروش، تاریخ شناسایی، ماهیت خرید و اسناد بانکی باید بررسی و از دوباره‌شماری جلوگیری شود.',
      'مستند آموزشی: ماده ۱۹ قانون پایانه‌های فروشگاهی و سامانه مؤدیان؛ ماده ۹ همان قانون در صورت احراز کتمان یا عدم ثبت و طی تشریفات مقرر.',
      'این پرونده و ارقام کاملاً فرضی است و گزارش رسمی محسوب نمی‌شود.',
    ].join('\n');
    setState(() {
      practicalCaseSolved = correct;
      practicalCaseFeedback = correct
          ? 'هر دو اختلاف را درست محاسبه کردی. امتیاز آموزشی +۲۰؛ حالا یافته‌ها را با اسناد پشتیبان راستی‌آزمایی کن. اختلاف داده‌ای به‌تنهایی تشخیص قطعی نیست.'
          : 'حداقل یکی از محاسبات درست نیست. فروش: ۲۰٬۱۰۰ منهای ۱۸٬۴۰۰؛ خرید: ۱۱٬۶۰۰ منهای ۱۰٬۹۰۰. ارقام را دوباره بررسی کن.';
      if (correct) {
        treasury += 20;
        prosperity += 5;
        _clampStats();
        lastAuditReport = report;
      }
    });
    if (correct) await _persistProgress();
  }

  Widget _practicalAuditCasePanel() {
    Widget evidence(String title, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Text(title, style: const TextStyle(fontSize: 12, color: Colors.white70))),
        const SizedBox(width: 8),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12)),
      ]),
    );
    Widget amountField(String label, TextEditingController controller, String key) =>
      Padding(
        padding: const EdgeInsets.only(top: 10),
        child: TextField(
          key: ValueKey(key),
          controller: controller,
          keyboardType: TextInputType.number,
          textAlign: TextAlign.right,
          decoration: InputDecoration(
            labelText: label,
            helperText: 'واحد: میلیون ریال',
            border: const OutlineInputBorder(),
          ),
        ),
      );
    return Card(
      key: const ValueKey('city-practical-audit-case'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('پرونده عملیاتی ۱۴۰۵-۰۲۱ | شرکت نمونه آریا',
            style: TextStyle(color: gold, fontWeight: FontWeight.w900, fontSize: 15)),
          const SizedBox(height: 6),
          const Text('سناریوی کاملاً فرضی؛ نقش مأمور رسیدگی را بر عهده بگیر و اختلاف داده‌ها را محاسبه کن.',
            style: TextStyle(height: 1.7, fontSize: 12)),
          const Divider(),
          evidence('فروش اظهارشده', '۱۸٬۴۰۰'),
          evidence('فروش صورتحساب‌های سامانه', '۲۰٬۱۰۰'),
          evidence('خرید اظهارشده', '۱۱٬۶۰۰'),
          evidence('خرید صورتحساب‌های سامانه', '۱۰٬۹۰۰'),
          evidence('جمع واریزی بانکی', '۲۲٬۸۰۰'),
          evidence('تسهیلات بانکی با قرارداد', '۱٬۲۰۰'),
          evidence('انتقال بین‌حسابی مستند', '۲٬۴۰۰'),
          const SizedBox(height: 8),
          const Text('مدارک پیوست پرونده', style: TextStyle(fontWeight: FontWeight.w900)),
          const Text('۱) خلاصه اظهارنامه عملکرد و جدول فروش/خرید\n۲) خروجی صورتحساب‌های الکترونیکی کارپوشه\n۳) گردش حساب بانکی و قرارداد تسهیلات\n۴) اسناد انتقال بین‌حسابی',
            style: TextStyle(fontSize: 12, height: 1.8)),
          const Divider(),
          const Text('وظیفه مأمور رسیدگی', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          const Text('اختلاف فروش و اختلاف خرید را جداگانه محاسبه کن. پاسخ را به میلیون ریال وارد کن.',
            style: TextStyle(height: 1.7, fontSize: 12)),
          amountField('اختلاف فروش', _salesDifferenceController, 'city-practical-sales-difference'),
          amountField('اختلاف خرید', _purchaseDifferenceController, 'city-practical-purchase-difference'),
          const SizedBox(height: 10),
          FilledButton.icon(
            key: const ValueKey('city-check-practical-audit'),
            onPressed: practicalCaseSolved ? null : _checkPracticalAuditCase,
            icon: const Icon(Icons.calculate_rounded),
            label: const Text('بررسی محاسبات'),
          ),
          if (practicalCaseFeedback != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(practicalCaseFeedback!, key: const ValueKey('city-practical-audit-feedback'),
                style: const TextStyle(height: 1.8, fontWeight: FontWeight.w700)),
            ),
          const SizedBox(height: 8),
          const Text('هشدار رسیدگی: اختلاف سامانه و اظهارنامه، به‌تنهایی اثبات‌کننده فروش کتمان‌شده یا هزینه غیرقابل‌قبول نیست. اسناد اصلاحی، برگشت از فروش، ماهیت وجوه بانکی و دوره تعلق باید بررسی شوند.',
            style: TextStyle(fontSize: 11, height: 1.8, color: gold)),
          TextButton(
            onPressed: () => setState(() => practicalCaseOpen = false),
            child: const Text('بازگشت به اداره'),
          ),
        ]),
      ),
    );
  }

  void _openAuditWorksheet() {
    _markCaseStarted('city-open-audit-worksheet');
    setState(() {
      auditWorksheetOpen = true;
      auditWorkflowOpen = false;
      caseOpen = false;
      _findingController.clear();
      _evidenceController.clear();
      _discrepancyController.clear();
      _legalBasisController.clear();
      _proposedActionController.clear();
      feedback = null;
    });
  }

  String _composeAuditReport() {
    String value(TextEditingController controller) =>
        controller.text.trim().isEmpty ? 'در این تمرین ثبت نشده است.' : controller.text.trim();
    return [
      'برگه کار و گزارش آموزشی رسیدگی مالیاتی',
      'دوره رسیدگی: $turn',
      '',
      '۱) یافته‌های رسیدگی:',
      value(_findingController),
      '',
      '۲) اسناد و مدارک مؤید:',
      value(_evidenceController),
      '',
      '۳) مغایرت‌های احرازشده:',
      value(_discrepancyController),
      '',
      '۴) مستند قانونی:',
      value(_legalBasisController),
      '',
      '۵) پیشنهاد اقدام و نتیجه:',
      value(_proposedActionController),
      '',
      'تذکر: این گزارش نمونه آموزشی است و جایگزین گزارش رسمی، تشریفات ابلاغ یا بررسی کامل پرونده نیست.',
    ].join('\n');
  }

  Future<void> _saveAuditReport() async {
    final report = _composeAuditReport();
    setState(() {
      lastAuditReport = report;
      _recordActiveCaseCompletion(report);
      auditWorksheetOpen = false;
      feedback = 'برگه کار رسیدگی ذخیره شد. گزارش آموزشی آماده مشاهده و کپی است.';
    });
    await _persistProgress();
  }

  Widget _auditField(String label, String hint, TextEditingController controller, String key) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: TextField(
        key: ValueKey(key),
        controller: controller,
        minLines: 2,
        maxLines: 4,
        textAlign: TextAlign.right,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          alignLabelWithHint: true,
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }

  Widget _auditWorksheetPanel() {
    return Card(
      key: const ValueKey('city-audit-worksheet'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('برگه کار رسیدگی مالیاتی',
              style: TextStyle(color: gold, fontWeight: FontWeight.w900, fontSize: 16)),
          const SizedBox(height: 6),
          const Text('اطلاعات پرونده را مستند و بی‌طرفانه ثبت کن. از درج اطلاعات هویتی واقعی مؤدی در این تمرین خودداری کن.',
              style: TextStyle(height: 1.8, fontSize: 12)),
          _auditField('یافته‌های رسیدگی', 'چه موضوع یا رویدادی مشاهده شد؟', _findingController, 'city-audit-finding'),
          _auditField('اسناد و مدارک مؤید', 'دفاتر، صورتحساب‌ها، قراردادها یا داده‌های کارپوشه...', _evidenceController, 'city-audit-evidence'),
          _auditField('مغایرت‌های احرازشده', 'مبلغ، دوره، نوع مغایرت و روش تطبیق...', _discrepancyController, 'city-audit-discrepancy'),
          _auditField('مستند قانونی', 'ماده، تبصره، بند یا دستورالعمل مرتبط...', _legalBasisController, 'city-audit-legal-basis'),
          _auditField('پیشنهاد اقدام و نتیجه', 'درخواست توضیح، تکمیل مستندات، اصلاح یا اقدام بعدی...', _proposedActionController, 'city-audit-proposed-action'),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const ValueKey('city-save-audit-report'),
            onPressed: _saveAuditReport,
            icon: const Icon(Icons.save_alt_rounded),
            label: const Text('ثبت و ساخت گزارش آموزشی'),
          ),
          TextButton(
            onPressed: () => setState(() => auditWorksheetOpen = false),
            child: const Text('بازگشت بدون ثبت'),
          ),
        ]),
      ),
    );
  }

  String _caseReportTitle(String key) {
    final cleaned = key.replaceFirst('city-open-', '').replaceAll('-', ' ');
    const names = <String, String>{
      'petrochemical audit case': 'پتروشیمی و پالایشگاه | پرونده ۱۴۰۵-۰۶۱',
      'leasing audit case': 'شرکت لیزینگ و تأمین مالی',
      'international audit case': 'فعالیت بین‌المللی و تسعیر ارز',
      'holding audit case': 'شرکت هلدینگ و سرمایه‌گذاری',
      'healthcare audit case': 'بیمارستان و مرکز تشخیصی',
      'telecom audit case': 'اپراتور مخابرات و اینترنت',
      'digital audit case': 'کسب‌وکار دیجیتال و نرم‌افزار',
      'export audit case': 'صادرات و واردات',
      'construction audit case': 'ساخت‌وساز و انبوه‌سازی',
      'pharma audit case': 'دارو و پخش تجهیزات پزشکی',
      'logistics audit case': 'حمل‌ونقل و لجستیک',
      'insurance audit case': 'شرکت بیمه',
      'bank audit case': 'بانک و مؤسسه اعتباری',
      'listed company audit case': 'شرکت پذیرفته‌شده در بورس',
      'long term contract audit case': 'پیمان بلندمدت',
      'invoice network case': 'ردیابی زنجیره صورتحساب‌ها',
      'payroll audit case': 'مالیات حقوق و تکالیف کارفرما',
    };
    return names[cleaned] ?? cleaned;
  }

  Widget _caseReportArchivePanel() {
    final reports = _caseProgress.entries
        .where((entry) => entry.value['report'] is String &&
            (entry.value['report'] as String).trim().isNotEmpty)
        .toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    if (reports.isEmpty) return const SizedBox.shrink();
    return Card(
      key: const ValueKey('city-case-report-archive'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('آرشیو گزارش‌های پرونده‌ها',
              style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
          const SizedBox(height: 6),
          Text('گزارش مستقل ${reports.length} پرونده تکمیل‌شده؛ ذخیره‌شده روی همین دستگاه.',
              style: const TextStyle(fontSize: 11, color: Colors.white70)),
          ...reports.map((entry) {
            final report = entry.value['report'] as String;
            final title = _caseReportTitle(entry.key);
            return ExpansionTile(
              key: ValueKey('city-case-report-${entry.key}'),
              tilePadding: EdgeInsets.zero,
              title: Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
              subtitle: const Text('مشاهده گزارش ذخیره‌شده', style: TextStyle(fontSize: 10)),
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: SelectableText(report,
                      key: ValueKey('city-case-report-content-${entry.key}'),
                      style: const TextStyle(fontSize: 11, height: 1.8)),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: report));
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('گزارش این پرونده کپی شد.')),
                        );
                      }
                    },
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    label: const Text('کپی گزارش همین پرونده'),
                  ),
                ),
              ],
            );
          }),
        ]),
      ),
    );
  }

  Widget _savedAuditReportPanel() {
    final report = lastAuditReport;
    if (report == null) return const SizedBox.shrink();
    return Card(
      key: const ValueKey('city-saved-audit-report'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('آخرین گزارش آموزشی ثبت‌شده',
              style: TextStyle(fontWeight: FontWeight.w900, color: gold)),
          const SizedBox(height: 8),
          SelectableText(report, style: const TextStyle(height: 1.8, fontSize: 12)),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const ValueKey('city-copy-audit-report'),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: report));
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('گزارش در کلیپ‌بورد کپی شد.')),
                );
              }
            },
            icon: const Icon(Icons.copy_rounded),
            label: const Text('کپی گزارش'),
          ),
        ]),
      ),
    );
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
        const SnackBar(content: Text('منابع عملیاتی اداره برای این واحد کافی نیست.')),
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
      feedback = 'واحد «$name» با موفقیت در اداره فعال شد.';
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
    final shown = currency ? '$value واحد' : '$value از ۱۰۰';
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
          if (current.sourceReference != null) ...[
            const SizedBox(height: 8),
            Text('مستند قانونی: ${current.sourceReference}',
                key: const ValueKey('city-case-source'),
                style: const TextStyle(color: gold, fontSize: 11, height: 1.7)),
          ],
          const SizedBox(height: 8),
          const Text('کدام اقدام مالیاتی را انتخاب می‌کنی؟',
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
          if (current.sourceReference != null) ...[
            const SizedBox(height: 8),
            Text('مستند قانونی: ${current.sourceReference}',
                style: const TextStyle(color: gold, fontSize: 11, height: 1.7)),
          ],
          const SizedBox(height: 8),
          const Text('برای مدیریت این چالش تصمیم بگیر:',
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
        subtitle: Text(built ? 'فعال • $description' : '$description • هزینه: $cost',
            style: const TextStyle(height: 1.6, fontSize: 11)),
        trailing: built
            ? const Icon(Icons.check_circle, color: Colors.green)
            : IconButton(
                tooltip: 'فعال‌سازی واحد',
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
        title: const Text('مدیریت مالیاتی؛ اداره من، تصمیم من'),
        actions: [
        if (widget.fetchCloudProgress != null && widget.saveCloudProgress != null)
          IconButton(
            tooltip: 'همگام‌سازی پیشرفت با حساب',
            onPressed: _syncingCloud ? null : _syncCloudProgress,
            icon: _syncingCloud
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.cloud_sync_rounded),
          ),
        IconButton(
          tooltip: 'شروع دوباره اداره',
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
                const Text('مدیر اداره امور مالیاتی باش',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                const SizedBox(height: 6),
                const Text('پرونده‌ها را رسیدگی کن، تکالیف مؤدیان را پیگیری کن و وصولی را با دقت و عدالت افزایش بده. هر پرونده مختومه ۵ امتیاز منابع عملیاتی ایجاد می‌کند.',
                    style: TextStyle(height: 1.8, color: Colors.white70)),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(child: Text('دوره رسیدگی $turn',
                      key: const ValueKey('city-turn'),
                      style: const TextStyle(color: gold, fontWeight: FontWeight.w900))),
                  Text('شاخص عملکرد اداره: $cityScore',
                      key: const ValueKey('city-score'),
                      style: const TextStyle(fontWeight: FontWeight.w900)),
                ]),
              ]),
            ),
            const SizedBox(height: 10),
            Row(children: [
              _metric('وصولی', treasury, Icons.account_balance_wallet_rounded, currency: true),
              _metric('کیفیت خدمت', trust, Icons.people_alt_rounded),
            ]),
            Row(children: [
              _metric('تمکین مؤدیان', compliance, Icons.fact_check_rounded),
              _metric('دقت رسیدگی', prosperity, Icons.trending_up_rounded),
            ]),
            _cityCompetition(),
            Card(child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('عملکرد اداره', style: TextStyle(fontWeight: FontWeight.w900)),
                const SizedBox(height: 8),
                _meter('کیفیت خدمت', trust, Icons.people),
                _meter('تمکین مؤدیان', compliance, Icons.fact_check),
                _meter('دقت رسیدگی', prosperity, Icons.storefront),
                Text('پرونده‌های مختومه: $resolvedCases  •  واحدهای فعال: $buildings',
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
            else if (auditWorkflowOpen)
              _auditWorkflowPanel()
            else if (auditWorksheetOpen)
              _auditWorksheetPanel()
            else if (practicalCaseOpen)
              _practicalAuditCasePanel()
            else if (taxAdjustmentCaseOpen)
              _taxAdjustmentCasePanel()
            else if (forensicAuditCaseOpen)
              _forensicAuditCasePanel()
            else if (complexAuditCaseOpen)
              _complexAuditCasePanel()
            else if (documentAuditOpen)
              _documentAuditCasePanel()
            else if (objectionCaseOpen)
              _objectionCasePanel()
            else if (taxBoardCaseOpen)
              _taxBoardCasePanel()
            else if (councilReviewOpen)
              _councilReviewPanel()

            else if (governmentContractCaseOpen)
              _governmentContractCasePanel()
            else if (shellCompanyCaseOpen)
              _shellCompanyCasePanel()
            else if (vatChainCaseOpen)
              _vatChainCasePanel()
            else if (rentalTaxCaseOpen)
              _rentalTaxCasePanel()
            else if (contractorTaxCaseOpen)
              _contractorTaxCasePanel()
            else if (payrollAuditCaseOpen)
              _payrollAuditCasePanel()
            else if (vatAuditCaseOpen)
              _vatAuditCasePanel()
            else if (invoiceNetworkCaseOpen)
              _invoiceNetworkCasePanel()
            else if (lossCompanyCaseOpen)
              _lossCompanyCasePanel()
            else if (relatedPartyCaseOpen)
              _relatedPartyCasePanel()
            else if (taxCrimeCaseOpen)
              _taxCrimeCasePanel()
            else if (exceptionalReviewOpen)
              _exceptionalReviewPanel()
            else if (caseOpen) _casePanel()
            else if (importAuditCaseOpen)
              _importAuditCasePanel()
            else if (manufacturingAuditCaseOpen)
              _manufacturingAuditCasePanel()
            else if (knowledgeBasedAuditCaseOpen)
              _knowledgeBasedAuditCasePanel()
            else if (contractorProgressAuditOpen)
              _contractorProgressAuditPanel()
            else if (petrochemicalAuditOpen)
              _petrochemicalAuditCasePanel()
            else if (leasingAuditCaseOpen)
              _leasingAuditCasePanel()
            else if (bankAuditCaseOpen)
              _bankAuditCasePanel()
            else if (longTermContractAuditOpen)
              _longTermContractAuditCasePanel()
            else if (internationalAuditOpen)
              _internationalAuditCasePanel()
            else if (holdingAuditOpen)
              _holdingAuditCasePanel()
            else if (healthcareAuditOpen)
              _healthcareAuditCasePanel()
            else if (telecomAuditOpen)
              _telecomAuditCasePanel()
            else if (digitalAuditOpen)
              _digitalAuditCasePanel()
            else if (exportAuditOpen)
              _exportAuditCasePanel()
            else if (constructionAuditOpen)
              _constructionAuditCasePanel()
            else if (pharmaAuditOpen)
              _pharmaAuditCasePanel()
            else if (logisticsAuditOpen)
              _logisticsAuditCasePanel()
            else if (insuranceAuditCaseOpen)
              _insuranceAuditCasePanel()
            else if (listedCompanyAuditOpen)
              _listedCompanyAuditCasePanel()
            else Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('کتابخانه آزاد پرونده‌های مالیاتی',
                style: TextStyle(color: gold, fontWeight: FontWeight.w900, fontSize: 16)),
              const SizedBox(height: 5),
              const Text('از هر پرونده‌ای که می‌خواهی شروع کن؛ هیچ پرونده‌ای به تکمیل پرونده قبلی قفل نیست. مسیر پیشنهادی آموزشی فقط راهنماست و انتخاب آزاد تو را محدود نمی‌کند.',
                key: ValueKey('city-free-case-selection-note'),
                style: TextStyle(fontSize: 11, height: 1.8, color: Colors.white70)),
              const SizedBox(height: 10),
              Container(
                key: const ValueKey('city-suggested-learning-path'),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: gold.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: gold.withValues(alpha: 0.35)),
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('مسیر پیشنهادی یادگیری', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
                    SizedBox(height: 5),
                    Text('۱) مبانی و اسناد رسیدگی  ←  ۲) مالیات‌های حقوق، ارزش افزوده و قراردادها  ←  ۳) تحلیل ریسک و معاملات  ←  ۴) پرونده‌های تخصصی صنایع  ←  ۵) اختلافات و دادرسی',
                      style: TextStyle(fontSize: 11, height: 1.9, color: Colors.white70)),
                    Text('این ترتیب صرفاً پیشنهاد آموزشی است؛ برای ورود به هیچ پرونده‌ای پیش‌نیاز اجباری وجود ندارد.',
                      style: TextStyle(fontSize: 10, height: 1.8, color: Colors.white60)),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Container(
                key: const ValueKey('city-case-progress-summary'),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: gold.withValues(alpha: 0.07),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: gold.withValues(alpha: 0.25)),
                ),
                child: Row(children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('پیشرفت پرونده‌های من', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 4),
                    Text('شروع‌شده: $_startedCaseCount از ۴۱  •  تکمیل‌شده: $_completedCaseCount از ۴۱',
                      key: const ValueKey('city-case-progress-counts'),
                      style: const TextStyle(fontSize: 11)),
                  ])),
                  const Icon(Icons.bookmark_added_rounded, color: gold),
                ]),
              ),
              const SizedBox(height: 10),
              _caseReportArchivePanel(),
              const Text('فیلتر سطح دشواری برای فهرست کامل پرونده‌ها', style: TextStyle(color: gold, fontWeight: FontWeight.w900)),
              const SizedBox(height: 5),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: const [
                  Chip(label: Text('مقدماتی: ۳')),
                  Chip(label: Text('متوسط: ۱۳')),
                  Chip(label: Text('پیشرفته: ۱۵')),
                  Chip(label: Text('نخبگانی: ۱۰')),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: ['همه', 'مقدماتی', 'متوسط', 'پیشرفته', 'نخبگانی']
                    .map((level) => ChoiceChip(
                      key: ValueKey('city-difficulty-filter-$level'),
                      label: Text(level),
                      selected: _selectedCaseDifficulty == level,
                      onSelected: (_) => setState(() => _selectedCaseDifficulty = level),
                    )).toList(),
              ),
              const SizedBox(height: 8),
              if (_selectedCaseDifficulty == 'مقدماتی' || _selectedCaseDifficulty == 'همه') ...[
                const Text('مقدماتی · آشنایی با فرایند رسیدگی', style: TextStyle(color: Colors.white70, fontSize: 11)),
                OutlinedButton.icon(
                  key: const ValueKey('city-difficulty-open-audit-workflow'),
                  onPressed: _openAuditWorkflow,
                  icon: const Icon(Icons.fact_check_rounded),
                  label: const Text('شروع مسیر جامع رسیدگی'),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('city-difficulty-open-audit-worksheet'),
                  onPressed: _openAuditWorksheet,
                  icon: const Icon(Icons.assignment_rounded),
                  label: const Text('تکمیل برگه کار رسیدگی'),
                ),
              ],
              if (_selectedCaseDifficulty == 'متوسط' || _selectedCaseDifficulty == 'همه') ...[
                const Text('متوسط · موضوعات و تکالیف تخصصی', style: TextStyle(color: Colors.white70, fontSize: 11)),
                OutlinedButton.icon(
                  key: const ValueKey('city-difficulty-open-vat'),
                  onPressed: _openVatAuditCase,
                  icon: const Icon(Icons.receipt_long_rounded),
                  label: const Text('مالیات بر ارزش افزوده و اعتبار خرید'),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('city-difficulty-open-payroll'),
                  onPressed: _openPayrollAuditCase,
                  icon: const Icon(Icons.payments_rounded),
                  label: const Text('مالیات حقوق و تکالیف کارفرما'),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('city-difficulty-open-contractor'),
                  onPressed: _openContractorTaxCase,
                  icon: const Icon(Icons.engineering_rounded),
                  label: const Text('مالیات تکلیفی و پیمانکاری'),
                ),
              ],
              if (_selectedCaseDifficulty == 'پیشرفته' || _selectedCaseDifficulty == 'همه') ...[
                const Text('پیشرفته · تحلیل اسناد و ریسک معاملات', style: TextStyle(color: Colors.white70, fontSize: 11)),
                OutlinedButton.icon(
                  key: const ValueKey('city-difficulty-open-invoice-network'),
                  onPressed: _openInvoiceNetworkCase,
                  icon: const Icon(Icons.account_tree_rounded),
                  label: const Text('ردیابی زنجیره معاملات'),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('city-difficulty-open-shell-company'),
                  onPressed: _openShellCompanyCase,
                  icon: const Icon(Icons.manage_search_rounded),
                  label: const Text('کشف معاملات غیرواقعی و شرکت‌های صوری'),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('city-difficulty-open-forensic'),
                  onPressed: _openForensicAuditCase,
                  icon: const Icon(Icons.search_rounded),
                  label: const Text('کشف مغایرت از گردش حساب'),
                ),
              ],
              if (_selectedCaseDifficulty == 'نخبگانی' || _selectedCaseDifficulty == 'همه') ...[
                const Text('نخبگانی · پرونده‌های چندلایه و صنایع پیچیده', style: TextStyle(color: Colors.white70, fontSize: 11)),
                OutlinedButton.icon(
                  key: const ValueKey('city-difficulty-open-petrochemical'),
                  onPressed: _openPetrochemicalAuditCase,
                  icon: const Icon(Icons.factory_rounded),
                  label: const Text('پتروشیمی و پالایشگاه'),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('city-difficulty-open-international'),
                  onPressed: _openInternationalAuditCase,
                  icon: const Icon(Icons.public_rounded),
                  label: const Text('شرکت بین‌المللی و درآمد ارزی'),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('city-difficulty-open-listed'),
                  onPressed: _openListedCompanyAuditCase,
                  icon: const Icon(Icons.account_balance_rounded),
                  label: const Text('شرکت بورسی و فرابورسی'),
                ),
              ],
              const SizedBox(height: 10),
              FilledButton.icon(
                key: const ValueKey('city-open-case'),
                onPressed: _openCase,
                icon: const Icon(Icons.assignment_turned_in_rounded),
                label: const Text('دریافت پرونده جدید'),
              ),
              const SizedBox(height: 8),
              const SizedBox(height: 14),
              Text('پرونده‌های تخصصی صنایع و کسب‌وکارها', key: const ValueKey('city-category-industry'),
                style: const TextStyle(color: gold, fontSize: 13, fontWeight: FontWeight.w900)),
              const SizedBox(height: 6),
              if (_caseIsVisible('city-open-logistics-audit-case'))
                OutlinedButton.icon(
                key: const ValueKey('city-open-logistics-audit-case'),
                onPressed: _openLogisticsAuditCase,
                icon: const Icon(Icons.local_shipping_rounded),
                label: Text('رسیدگی مالیاتی شرکت‌های حمل‌ونقل و لجستیک  •  ${_difficultyForCase('city-open-logistics-audit-case')}  •  ${_caseStatusLabel('city-open-logistics-audit-case')}'),
              ),
              const SizedBox(height: 8),
              if (_caseIsVisible('city-open-pharma-audit-case'))
                OutlinedButton.icon(
                key: const ValueKey('city-open-pharma-audit-case'),
                onPressed: _openPharmaAuditCase,
                icon: const Icon(Icons.medical_services_rounded),
                label: Text('رسیدگی مالیاتی شرکت‌های دارویی و پخش تجهیزات پزشکی  •  ${_difficultyForCase('city-open-pharma-audit-case')}  •  ${_caseStatusLabel('city-open-pharma-audit-case')}'),
              ),
              const SizedBox(height: 8),
              if (_caseIsVisible('city-open-construction-audit-case'))
                OutlinedButton.icon(
                key: const ValueKey('city-open-construction-audit-case'),
                onPressed: _openConstructionAuditCase,
                icon: const Icon(Icons.apartment_rounded),
                label: Text('رسیدگی مالیاتی شرکت‌های ساختمانی و انبوه‌سازان  •  ${_difficultyForCase('city-open-construction-audit-case')}  •  ${_caseStatusLabel('city-open-construction-audit-case')}'),
              ),
              const SizedBox(height: 8),
              if (_caseIsVisible('city-open-export-audit-case'))
                OutlinedButton.icon(
                key: const ValueKey('city-open-export-audit-case'),
                onPressed: _openExportAuditCase,
                icon: const Icon(Icons.public_rounded),
                label: Text('رسیدگی مالیاتی شرکت‌های صادراتی و وارداتی  •  ${_difficultyForCase('city-open-export-audit-case')}  •  ${_caseStatusLabel('city-open-export-audit-case')}'),
              ),
              const SizedBox(height: 8),
              if (_caseIsVisible('city-open-digital-audit-case'))
                OutlinedButton.icon(
                key: const ValueKey('city-open-digital-audit-case'),
                onPressed: _openDigitalAuditCase,
                icon: const Icon(Icons.devices_rounded),
                label: Text('رسیدگی مالیاتی شرکت‌های فناوری و کسب‌وکار دیجیتال  •  ${_difficultyForCase('city-open-digital-audit-case')}  •  ${_caseStatusLabel('city-open-digital-audit-case')}'),
              ),
              const SizedBox(height: 8),
              if (_caseIsVisible('city-open-telecom-audit-case'))
                OutlinedButton.icon(
                key: const ValueKey('city-open-telecom-audit-case'),
                onPressed: _openTelecomAuditCase,
                icon: const Icon(Icons.cell_tower_rounded),
                label: Text('رسیدگی مالیاتی اپراتورهای ارتباطات و اینترنت  •  ${_difficultyForCase('city-open-telecom-audit-case')}  •  ${_caseStatusLabel('city-open-telecom-audit-case')}'),
              ),
              const SizedBox(height: 8),
              if (_caseIsVisible('city-open-long-term-contract-audit-case'))
                OutlinedButton.icon(
                key: const ValueKey('city-open-long-term-contract-audit-case'),
                onPressed: _openLongTermContractAuditCase,
                icon: const Icon(Icons.engineering_rounded),
                label: Text('رسیدگی مالیاتی پیمان‌های چندساله و پروژه‌های عمرانی  •  ${_difficultyForCase('city-open-long-term-contract-audit-case')}  •  ${_caseStatusLabel('city-open-long-term-contract-audit-case')}'),
              ),
              const SizedBox(height: 8),
              if (_caseIsVisible('city-open-international-audit-case'))
                OutlinedButton.icon(
                key: const ValueKey('city-open-international-audit-case'),
                onPressed: _openInternationalAuditCase,
                icon: const Icon(Icons.public_rounded),
                label: Text('رسیدگی مالیاتی شرکت‌های بین‌المللی و درآمد ارزی  •  ${_difficultyForCase('city-open-international-audit-case')}  •  ${_caseStatusLabel('city-open-international-audit-case')}'),
              ),
              const SizedBox(height: 8),
              if (_caseIsVisible('city-open-holding-audit-case'))
                OutlinedButton.icon(
                key: const ValueKey('city-open-holding-audit-case'),
                onPressed: _openHoldingAuditCase,
                icon: const Icon(Icons.account_balance_rounded),
                label: Text('رسیدگی مالیاتی شرکت مادر و هلدینگ سرمایه‌گذاری  •  ${_difficultyForCase('city-open-holding-audit-case')}  •  ${_caseStatusLabel('city-open-holding-audit-case')}'),
              ),
              const SizedBox(height: 8),
              if (_caseIsVisible('city-open-healthcare-audit-case'))
                OutlinedButton.icon(
                key: const ValueKey('city-open-healthcare-audit-case'),
                onPressed: _openHealthcareAuditCase,
                icon: const Icon(Icons.local_hospital_rounded),
                label: Text('رسیدگی مالیاتی بیمارستان‌ها و مراکز تشخیصی  •  ${_difficultyForCase('city-open-healthcare-audit-case')}  •  ${_caseStatusLabel('city-open-healthcare-audit-case')}'),
              ),
              const SizedBox(height: 8),
              if (_caseIsVisible('city-open-listed-company-audit-case'))
                OutlinedButton.icon(
                key: const ValueKey('city-open-listed-company-audit-case'),
                onPressed: _openListedCompanyAuditCase,
                icon: const Icon(Icons.account_balance_rounded),
                label: Text('رسیدگی مالیاتی شرکت‌های بورسی و فرابورسی  •  ${_difficultyForCase('city-open-listed-company-audit-case')}  •  ${_caseStatusLabel('city-open-listed-company-audit-case')}'),
              ),
              const SizedBox(height: 8),
              if (_caseIsVisible('city-open-insurance-audit-case'))
                OutlinedButton.icon(
                key: const ValueKey('city-open-insurance-audit-case'),
                onPressed: _openInsuranceAuditCase,
                icon: const Icon(Icons.health_and_safety_rounded),
                label: Text('رسیدگی مالیاتی شرکت‌های بیمه  •  ${_difficultyForCase('city-open-insurance-audit-case')}  •  ${_caseStatusLabel('city-open-insurance-audit-case')}'),
              ),
              const SizedBox(height: 8),
              if (_caseIsVisible('city-open-petrochemical-audit-case'))
                OutlinedButton.icon(
                key: const ValueKey('city-open-petrochemical-audit-case'),
                onPressed: _openPetrochemicalAuditCase,
                icon: const Icon(Icons.factory_rounded),
                label: Text('رسیدگی مالیاتی شرکت‌های پتروشیمی و پالایشگاهی  •  ${_difficultyForCase('city-open-petrochemical-audit-case')}  •  ${_caseStatusLabel('city-open-petrochemical-audit-case')}'),
              ),
              const SizedBox(height: 8),
              if (_caseIsVisible('city-open-leasing-audit-case'))
                OutlinedButton.icon(
                key: const ValueKey('city-open-leasing-audit-case'),
                onPressed: _openLeasingAuditCase,
                icon: const Icon(Icons.payments_rounded),
                label: Text('رسیدگی مالیاتی شرکت‌های لیزینگ و تأمین مالی  •  ${_difficultyForCase('city-open-leasing-audit-case')}  •  ${_caseStatusLabel('city-open-leasing-audit-case')}'),
              ),
              const SizedBox(height: 8),
              if (_caseIsVisible('city-open-bank-audit-case'))
                OutlinedButton.icon(
                key: const ValueKey('city-open-bank-audit-case'),
                onPressed: _openBankAuditCase,
                icon: const Icon(Icons.account_balance_rounded),
                label: Text('رسیدگی مالیاتی بانک‌ها و مؤسسات اعتباری  •  ${_difficultyForCase('city-open-bank-audit-case')}  •  ${_caseStatusLabel('city-open-bank-audit-case')}'),
              ),
              const SizedBox(height: 8),
              if (_caseIsVisible('city-open-contractor-progress-audit-case'))
                OutlinedButton.icon(
                key: const ValueKey('city-open-contractor-progress-audit-case'),
                onPressed: _openContractorProgressAudit,
                icon: const Icon(Icons.assignment_turned_in_rounded),
                label: Text('رسیدگی پیمانکاری و صورت‌وضعیت‌ها  •  ${_difficultyForCase('city-open-contractor-progress-audit-case')}  •  ${_caseStatusLabel('city-open-contractor-progress-audit-case')}'),
              ),
              const SizedBox(height: 8),
              if (_caseIsVisible('city-open-knowledge-based-audit-case'))
                OutlinedButton.icon(
                key: const ValueKey('city-open-knowledge-based-audit-case'),
                onPressed: _openKnowledgeBasedAuditCase,
                icon: const Icon(Icons.biotech_rounded),
                label: Text('رسیدگی مالیاتی شرکت‌های دانش‌بنیان  •  ${_difficultyForCase('city-open-knowledge-based-audit-case')}  •  ${_caseStatusLabel('city-open-knowledge-based-audit-case')}'),
              ),
              const SizedBox(height: 8),
              if (_caseIsVisible('city-open-manufacturing-audit-case'))
                OutlinedButton.icon(
                key: const ValueKey('city-open-manufacturing-audit-case'),
                onPressed: _openManufacturingAuditCase,
                icon: const Icon(Icons.factory_rounded),
                label: Text('رسیدگی جامع شرکت‌های تولیدی و صنعتی  •  ${_difficultyForCase('city-open-manufacturing-audit-case')}  •  ${_caseStatusLabel('city-open-manufacturing-audit-case')}'),
              ),
              const SizedBox(height: 8),
              if (_caseIsVisible('city-open-import-audit-case'))
                OutlinedButton.icon(
                key: const ValueKey('city-open-import-audit-case'),
                onPressed: _openImportAuditCase,
                icon: const Icon(Icons.local_shipping_rounded),
                label: Text('رسیدگی واردات، گمرک و اعتبار مالیاتی  •  ${_difficultyForCase('city-open-import-audit-case')}  •  ${_caseStatusLabel('city-open-import-audit-case')}'),
              ),
              const SizedBox(height: 8),
              if (_caseIsVisible('city-open-government-contract-case'))
                OutlinedButton.icon(
                key: const ValueKey('city-open-government-contract-case'),
                onPressed: _openGovernmentContractCase,
                icon: const Icon(Icons.account_balance_rounded),
                label: Text('رسیدگی جامع قراردادهای پیمانکاری دولتی  •  ${_difficultyForCase('city-open-government-contract-case')}  •  ${_caseStatusLabel('city-open-government-contract-case')}'),
              ),
              const SizedBox(height: 8),
              const SizedBox(height: 14),
              Text('تحلیل ریسک، معاملات و زنجیره اسناد', key: const ValueKey('city-category-risk'),
                style: const TextStyle(color: gold, fontSize: 13, fontWeight: FontWeight.w900)),
              const SizedBox(height: 6),
              if (_caseIsVisible('city-open-shell-company-case'))
                OutlinedButton.icon(
                key: const ValueKey('city-open-shell-company-case'),
                onPressed: _openShellCompanyCase,
                icon: const Icon(Icons.manage_search_rounded),
                label: Text('کشف معاملات غیرواقعی و شرکت‌های صوری  •  ${_difficultyForCase('city-open-shell-company-case')}  •  ${_caseStatusLabel('city-open-shell-company-case')}'),
              ),
              const SizedBox(height: 8),
              if (_caseIsVisible('city-open-vat-chain-case'))
                OutlinedButton.icon(
                key: const ValueKey('city-open-vat-chain-case'),
                onPressed: _openVatChainCase,
                icon: const Icon(Icons.receipt_long_rounded),
                label: Text('رسیدگی زنجیره معاملات و اعتبار مالیات بر ارزش افزوده  •  ${_difficultyForCase('city-open-vat-chain-case')}  •  ${_caseStatusLabel('city-open-vat-chain-case')}'),
              ),
              const SizedBox(height: 8),
              const SizedBox(height: 14),
              Text('موضوعات تخصصی مالیاتی و تکالیف مؤدیان', key: const ValueKey('city-category-tax-topics'),
                style: const TextStyle(color: gold, fontSize: 13, fontWeight: FontWeight.w900)),
              const SizedBox(height: 6),
              if (_caseIsVisible('city-open-rental-tax-case'))
                OutlinedButton.icon(
                key: const ValueKey('city-open-rental-tax-case'),
                onPressed: _openRentalTaxCase,
                icon: const Icon(Icons.home_work_rounded),
                label: Text('رسیدگی به مالیات اجاره املاک و تکالیف مستأجر  •  ${_difficultyForCase('city-open-rental-tax-case')}  •  ${_caseStatusLabel('city-open-rental-tax-case')}'),
              ),
              const SizedBox(height: 8),
              if (_caseIsVisible('city-open-contractor-tax-case'))
                OutlinedButton.icon(
                key: const ValueKey('city-open-contractor-tax-case'),
                onPressed: _openContractorTaxCase,
                icon: const Icon(Icons.gavel_rounded),
                label: Text('رسیدگی به مالیات تکلیفی و قراردادهای پیمانکاری  •  ${_difficultyForCase('city-open-contractor-tax-case')}  •  ${_caseStatusLabel('city-open-contractor-tax-case')}'),
              ),
              const SizedBox(height: 8),
              if (_caseIsVisible('city-open-payroll-audit-case'))
                OutlinedButton.icon(
                key: const ValueKey('city-open-payroll-audit-case'),
                onPressed: _openPayrollAuditCase,
                icon: const Icon(Icons.payments_rounded),
                label: Text('رسیدگی به مالیات حقوق و تکالیف کارفرما  •  ${_difficultyForCase('city-open-payroll-audit-case')}  •  ${_caseStatusLabel('city-open-payroll-audit-case')}'),
              ),
              const SizedBox(height: 8),
              if (_caseIsVisible('city-open-vat-audit-case'))
                OutlinedButton.icon(
                key: const ValueKey('city-open-vat-audit-case'),
                onPressed: _openVatAuditCase,
                icon: const Icon(Icons.receipt_long_rounded),
                label: Text('رسیدگی به مالیات بر ارزش افزوده و اعتبار خرید  •  ${_difficultyForCase('city-open-vat-audit-case')}  •  ${_caseStatusLabel('city-open-vat-audit-case')}'),
              ),
              const SizedBox(height: 8),
              if (_caseIsVisible('city-open-invoice-network-case'))
                OutlinedButton.icon(
                key: const ValueKey('city-open-invoice-network-case'),
                onPressed: _openInvoiceNetworkCase,
                icon: const Icon(Icons.account_tree_rounded),
                label: Text('ردیابی زنجیره معاملات و شرکت‌های کاغذی  •  ${_difficultyForCase('city-open-invoice-network-case')}  •  ${_caseStatusLabel('city-open-invoice-network-case')}'),
              ),
              const SizedBox(height: 8),
              if (_caseIsVisible('city-open-loss-company-case'))
                OutlinedButton.icon(
                key: const ValueKey('city-open-loss-company-case'),
                onPressed: _openLossCompanyCase,
                icon: const Icon(Icons.query_stats_rounded),
                label: Text('رسیدگی به شرکت زیان‌ده و گردش مالی بالا  •  ${_difficultyForCase('city-open-loss-company-case')}  •  ${_caseStatusLabel('city-open-loss-company-case')}'),
              ),
              const SizedBox(height: 8),
              if (_caseIsVisible('city-open-related-party-case'))
                OutlinedButton.icon(
                key: const ValueKey('city-open-related-party-case'),
                onPressed: _openRelatedPartyCase,
                icon: const Icon(Icons.account_tree_rounded),
                label: Text('رسیدگی به اشخاص وابسته و معاملات درون‌گروهی  •  ${_difficultyForCase('city-open-related-party-case')}  •  ${_caseStatusLabel('city-open-related-party-case')}'),
              ),
              const SizedBox(height: 8),
              const SizedBox(height: 14),
              Text('اعتراض، اختلاف و ضمانت اجرا', key: const ValueKey('city-category-disputes'),
                style: const TextStyle(color: gold, fontSize: 13, fontWeight: FontWeight.w900)),
              const SizedBox(height: 6),
              if (_caseIsVisible('city-open-tax-crime-case'))
                OutlinedButton.icon(
                key: const ValueKey('city-open-tax-crime-case'),
                onPressed: _openTaxCrimeCase,
                icon: const Icon(Icons.gavel_rounded),
                label: Text('پرونده ظن جرم مالیاتی؛ مواد ۲۷۴ تا ۲۷۷  •  ${_difficultyForCase('city-open-tax-crime-case')}  •  ${_caseStatusLabel('city-open-tax-crime-case')}'),
              ),
              const SizedBox(height: 8),
              if (_caseIsVisible('city-open-exceptional-review'))
                OutlinedButton.icon(
                key: const ValueKey('city-open-exceptional-review'),
                onPressed: _openExceptionalReview,
                icon: const Icon(Icons.balance_rounded),
                label: Text('درخواست ماده ۲۵۱ مکرر؛ مالیات غیرعادلانه  •  ${_difficultyForCase('city-open-exceptional-review')}  •  ${_caseStatusLabel('city-open-exceptional-review')}'),
              ),
              const SizedBox(height: 8),
              if (_caseIsVisible('city-open-council-review'))
                OutlinedButton.icon(
                key: const ValueKey('city-open-council-review'),
                onPressed: _openCouncilReview,
                icon: const Icon(Icons.policy_rounded),
                label: Text('شکایت از رأی قطعی؛ شورای عالی مالیاتی  •  ${_difficultyForCase('city-open-council-review')}  •  ${_caseStatusLabel('city-open-council-review')}'),
              ),
              const SizedBox(height: 8),
              if (_caseIsVisible('city-open-tax-board-case'))
                OutlinedButton.icon(
                key: const ValueKey('city-open-tax-board-case'),
                onPressed: _openTaxBoardCase,
                icon: const Icon(Icons.account_balance_rounded),
                label: Text('هیأت حل اختلاف؛ جلسه سه‌جانبه  •  ${_difficultyForCase('city-open-tax-board-case')}  •  ${_caseStatusLabel('city-open-tax-board-case')}'),
              ),
              const SizedBox(height: 8),
              if (_caseIsVisible('city-open-objection-case'))
                OutlinedButton.icon(
                key: const ValueKey('city-open-objection-case'),
                onPressed: _openObjectionCase,
                icon: const Icon(Icons.gavel_rounded),
                label: Text('جلسه رسیدگی به اعتراض مؤدی  •  ${_difficultyForCase('city-open-objection-case')}  •  ${_caseStatusLabel('city-open-objection-case')}'),
              ),
              const SizedBox(height: 8),
              const SizedBox(height: 14),
              Text('مبانی رسیدگی و مهارت‌های پایه', key: const ValueKey('city-category-foundations'),
                style: const TextStyle(color: gold, fontSize: 13, fontWeight: FontWeight.w900)),
              const SizedBox(height: 6),
              if (_caseIsVisible('city-open-document-audit-case'))
                OutlinedButton.icon(
                key: const ValueKey('city-open-document-audit-case'),
                onPressed: _openDocumentAuditCase,
                icon: const Icon(Icons.folder_open_rounded),
                label: Text('پرونده اسنادی و تنظیم گزارش ممیزی  •  ${_difficultyForCase('city-open-document-audit-case')}  •  ${_caseStatusLabel('city-open-document-audit-case')}'),
              ),
              const SizedBox(height: 8),
              if (_caseIsVisible('city-open-complex-audit-case'))
                OutlinedButton.icon(
                key: const ValueKey('city-open-complex-audit-case'),
                onPressed: _openComplexAuditCase,
                icon: const Icon(Icons.policy_rounded),
                label: Text('پرونده تخصصی تطبیق و معاملات وابسته  •  ${_difficultyForCase('city-open-complex-audit-case')}  •  ${_caseStatusLabel('city-open-complex-audit-case')}'),
              ),
              const SizedBox(height: 8),
              if (_caseIsVisible('city-open-forensic-audit-case'))
                OutlinedButton.icon(
                key: const ValueKey('city-open-forensic-audit-case'),
                onPressed: _openForensicAuditCase,
                icon: const Icon(Icons.manage_search_rounded),
                label: Text('کشف مغایرت از روی اسناد و گردش حساب  •  ${_difficultyForCase('city-open-forensic-audit-case')}  •  ${_caseStatusLabel('city-open-forensic-audit-case')}'),
              ),
              const SizedBox(height: 8),
              if (_caseIsVisible('city-open-tax-adjustment-case'))
                OutlinedButton.icon(
                key: const ValueKey('city-open-tax-adjustment-case'),
                onPressed: _openTaxAdjustmentCase,
                icon: const Icon(Icons.account_balance_rounded),
                label: Text('محاسبه درآمد مشمول مالیات  •  ${_difficultyForCase('city-open-tax-adjustment-case')}  •  ${_caseStatusLabel('city-open-tax-adjustment-case')}'),
              ),
              const SizedBox(height: 8),
              if (_caseIsVisible('city-open-practical-audit-case'))
                OutlinedButton.icon(
                key: const ValueKey('city-open-practical-audit-case'),
                onPressed: _openPracticalAuditCase,
                icon: const Icon(Icons.analytics_rounded),
                label: Text('رسیدگی عملی به پرونده نمونه  •  ${_difficultyForCase('city-open-practical-audit-case')}  •  ${_caseStatusLabel('city-open-practical-audit-case')}'),
              ),
              const SizedBox(height: 8),
              if (_caseIsVisible('city-open-audit-worksheet'))
                OutlinedButton.icon(
                key: const ValueKey('city-open-audit-worksheet'),
                onPressed: _openAuditWorksheet,
                icon: const Icon(Icons.assignment_rounded),
                label: Text('تکمیل برگه کار رسیدگی  •  ${_difficultyForCase('city-open-audit-worksheet')}  •  ${_caseStatusLabel('city-open-audit-worksheet')}'),
              ),
              const SizedBox(height: 8),
              if (_caseIsVisible('city-open-audit-workflow'))
                OutlinedButton.icon(
                key: const ValueKey('city-open-audit-workflow'),
                onPressed: _openAuditWorkflow,
                icon: const Icon(Icons.fact_check_rounded),
                label: Text('شروع مسیر جامع رسیدگی  •  ${_difficultyForCase('city-open-audit-workflow')}  •  ${_caseStatusLabel('city-open-audit-workflow')}'),
              ),
            ]),
            const SizedBox(height: 12),
            _savedAuditReportPanel(),
            Text('چالش‌های مدیریتی حل‌شده: $eventsResolved',
                style: const TextStyle(fontSize: 11, color: Colors.white70)),
            const SizedBox(height: 8),
            const Text('توسعه ظرفیت اداره', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
            const Text('با منابع عملیاتی، واحدهای تخصصی و ظرفیت خدمت‌رسانی را تقویت کن.',
                style: TextStyle(fontSize: 11, color: Colors.white70, height: 1.8)),
            _district('واحد آموزش و پاسخگویی', 'آموزش تکالیف و راهنمایی مؤدیان', Icons.school_rounded, 25, 8, 3),
            _district('واحد پایش صورتحساب‌ها', 'کنترل مغایرت‌ها و تحلیل ریسک', Icons.storefront_rounded, 30, 4, 8),
            _district('گروه رسیدگی تخصصی', 'افزایش کیفیت و سرعت رسیدگی', Icons.directions_bus_rounded, 35, 5, 7),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _restart,
              icon: const Icon(Icons.restart_alt_rounded),
              label: const Text('شروع دوره مالیاتی تازه'),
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

class _AuditStage {
  const _AuditStage({
    required this.title,
    required this.question,
    required this.options,
    required this.correct,
    required this.source,
    required this.lesson,
  });
  final String title;
  final String question;
  final List<String> options;
  final int correct;
  final String source;
  final String lesson;
}

class _CityCase {
  const _CityCase({
    required this.title,
    required this.story,
    required this.choices,
    this.sourceReference,
    this.lesson,
  });
  final String title;
  final String story;
  final List<_Choice> choices;
  final String? sourceReference;
  final String? lesson;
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
