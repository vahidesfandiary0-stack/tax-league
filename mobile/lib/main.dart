import 'dart:async';
import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'ui/raqtiva_design.dart';
import 'bazaar_poolakey_stub.dart';
import 'widgets/raqtiva_showcase_carousel.dart';
import 'utils/persian_date.dart';
import 'games/raqtiva_games.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

const bool _bazaarBillingEnabled = bool.fromEnvironment('BAZAAR_BILLING_ENABLED', defaultValue: false);

void main() => runApp(const TaxLeagueApp());

class TaxLeagueApp extends StatelessWidget {
  const TaxLeagueApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'لیگ نخبگان مالیاتی',
        locale: const Locale('fa', 'IR'),
        supportedLocales: const [Locale('fa', 'IR')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: RaqtivaTheme.dark.copyWith(
          visualDensity: VisualDensity.adaptivePlatformDensity,
        ),
        home: const LeagueSplashScreen(),
      );
}

class ApiException implements Exception {
  ApiException(this.statusCode, this.message);
  final int statusCode;
  final String message;

  @override
  String toString() => message;
}

String normalizeDisplayName(String value) =>
    value.trim().replaceAll(RegExp(r'\s+'), ' ');

bool isValidDisplayName(String value) {
  final normalized = normalizeDisplayName(value);
  return normalized.length >= 3 && normalized.split(' ').length >= 2;
}

class LeagueApi {
  static const storage = FlutterSecureStorage();
  static const baseUrl = String.fromEnvironment('API_BASE_URL',
      defaultValue: 'https://raqtiva.ir');
  Future<String?> get token => storage.read(key: 'api_token');
  Future<void> saveToken(String value) =>
      storage.write(key: 'api_token', value: value);
  Future<void> clearToken() => storage.delete(key: 'api_token');
  Future<String?> get accountId => storage.read(key: 'api_user_id');
  Future<void> saveAccountId(String value) =>
      storage.write(key: 'api_user_id', value: value);
  Future<void> clearAccountId() => storage.delete(key: 'api_user_id');

  static String encodePendingAnswers(Map<int, int> answers) => jsonEncode(
        answers.map((questionId, optionId) =>
            MapEntry(questionId.toString(), optionId)),
      );

  static Map<int, int> decodePendingAnswers(String raw) {
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    return decoded.map((key, value) => MapEntry(int.parse(key), value as int));
  }

  Future<Map<int, int>> readPendingAnswers(String attemptId) async {
    final raw = await storage.read(key: 'pending_answers_$attemptId');
    if (raw == null || raw.isEmpty) return {};
    return decodePendingAnswers(raw);
  }

  Future<void> writePendingAnswers(
      String attemptId, Map<int, int> answers) async {
    final key = 'pending_answers_$attemptId';
    if (answers.isEmpty) {
      await storage.delete(key: key);
    } else {
      await storage.write(key: key, value: encodePendingAnswers(answers));
    }
  }

  static String encodePendingQuestionTimes(Map<int, int> times) => jsonEncode(
        times.map((questionId, seconds) =>
            MapEntry(questionId.toString(), seconds)),
      );

  static Map<int, int> decodePendingQuestionTimes(String raw) {
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    return decoded.map((key, value) => MapEntry(int.parse(key), value as int));
  }

  Future<Map<int, int>> readPendingQuestionTimes(String attemptId) async {
    final raw = await storage.read(key: 'pending_question_times_$attemptId');
    if (raw == null || raw.isEmpty) return {};
    return decodePendingQuestionTimes(raw);
  }

  Future<void> writePendingQuestionTimes(
      String attemptId, Map<int, int> times) async {
    final key = 'pending_question_times_$attemptId';
    if (times.isEmpty) {
      await storage.delete(key: key);
    } else {
      await storage.write(key: key, value: encodePendingQuestionTimes(times));
    }
  }

  Future<Map<int, int>> readPendingConfidence(String attemptId) async {
    final raw = await storage.read(key: 'pending_confidence_$attemptId');
    if (raw == null || raw.isEmpty) return {};
    return decodePendingQuestionTimes(raw);
  }

  Future<void> writePendingConfidence(
      String attemptId, Map<int, int> confidence) async {
    final key = 'pending_confidence_$attemptId';
    if (confidence.isEmpty) {
      await storage.delete(key: key);
    } else {
      await storage.write(key: key, value: encodePendingQuestionTimes(confidence));
    }
  }

  Future<Map<int, Map<String, int>>> readPendingAnswerBundle(
      String attemptId) async {
    final raw = await storage.read(key: 'pending_answer_bundle_$attemptId');
    if (raw != null && raw.isNotEmpty) {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) throw const FormatException('Invalid answer bundle');
      return decoded.map((key, value) {
        if (value is! Map) throw const FormatException('Invalid answer item');
        final item = <String, int>{};
        value.forEach((field, number) {
          if (number is num) item[field.toString()] = number.toInt();
        });
        return MapEntry(int.parse(key.toString()), item);
      });
    }

    // One-time migration from older app versions that used three independent keys.
    final answers = await readPendingAnswers(attemptId);
    final times = await readPendingQuestionTimes(attemptId);
    final confidence = await readPendingConfidence(attemptId);
    final ids = <int>{...answers.keys, ...times.keys, ...confidence.keys};
    final migrated = <int, Map<String, int>>{};
    for (final id in ids) {
      final item = <String, int>{};
      if (answers[id] != null) item['option_id'] = answers[id]!;
      if (times[id] != null) item['time_spent_seconds'] = times[id]!;
      if (confidence[id] != null) item['confidence_level'] = confidence[id]!;
      if (item.isNotEmpty) migrated[id] = item;
    }
    return migrated;
  }

  Future<void> writePendingAnswerBundle(
    String attemptId, {
    required Map<int, int> answers,
    required Map<int, int> times,
    required Map<int, int> confidence,
  }) async {
    final ids = <int>{...answers.keys, ...times.keys, ...confidence.keys};
    final bundle = <String, Map<String, int>>{};
    for (final id in ids) {
      final item = <String, int>{};
      if (answers[id] != null) item['option_id'] = answers[id]!;
      if (times[id] != null) item['time_spent_seconds'] = times[id]!;
      if (confidence[id] != null) item['confidence_level'] = confidence[id]!;
      if (item.isNotEmpty) bundle[id.toString()] = item;
    }

    final key = 'pending_answer_bundle_$attemptId';
    if (bundle.isEmpty) {
      // Delete legacy records first so a crash cannot resurrect stale answers.
      await storage.delete(key: 'pending_answers_$attemptId');
      await storage.delete(key: 'pending_question_times_$attemptId');
      await storage.delete(key: 'pending_confidence_$attemptId');
      await storage.delete(key: key);
    } else {
      // A single secure-storage write keeps answer, timing and confidence together.
      await storage.write(key: key, value: jsonEncode(bundle));
      // Remove legacy keys only after the combined record is safely written.
      await storage.delete(key: 'pending_answers_$attemptId');
      await storage.delete(key: 'pending_question_times_$attemptId');
      await storage.delete(key: 'pending_confidence_$attemptId');
    }
  }

  dynamic decode(http.Response response) {
    final body = utf8.decode(response.bodyBytes).trim();
    dynamic data;

    if (body.isEmpty) {
      data = null;
    } else {
      try {
        data = jsonDecode(body);
      } on FormatException {
        final contentType =
            (response.headers['content-type'] ?? '').toLowerCase();
        final lowerBody = body.toLowerCase();
        final isHtml = contentType.contains('text/html') ||
            lowerBody.startsWith('<!doctype html') ||
            lowerBody.startsWith('<html');
        final message = response.statusCode == 404
            ? 'مسیر درخواست‌شده در نسخه فعلی سرور در دسترس نیست (۴۰۴).'
            : isHtml
                ? 'سرور به‌جای پاسخ JSON، صفحه HTML ارسال کرد. لطفاً بعداً دوباره تلاش کنید.'
                : 'پاسخ سرور در قالب JSON معتبر نیست.';
        throw ApiException(response.statusCode, message);
      }
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      var message = 'خطای ارتباط با سرور';
      if (data is Map && data['detail'] != null) {
        message = data['detail'].toString();
      }
      throw ApiException(response.statusCode, message);
    }
    return data;
  }

  Future<dynamic> publicGet(
    String path, {
    Map<String, String> queryParameters = const {},
  }) async {
    final uri = Uri.parse('$baseUrl/api/v1/$path').replace(
      queryParameters: queryParameters.isEmpty ? null : queryParameters,
    );
    final response = await http
        .get(uri)
        .timeout(const Duration(seconds: 20));
    return decode(response);
  }

  Future<dynamic> publicPost(String path, Map<String, dynamic> body) async {
    final response = await http
        .post(Uri.parse(baseUrl + '/api/v1/' + path),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(body))
        .timeout(const Duration(seconds: 20));
    return decode(response);
  }

  Future<dynamic> requestPost(String path, Map<String, dynamic> body) async {
    final t = await token;
    if (t == null || t.isEmpty) throw Exception('ابتدا وارد حساب شوید.');
    final response = await http
        .post(Uri.parse(baseUrl + '/api/v1/' + path),
            headers: {
              'Authorization': 'Token ' + t,
              'Content-Type': 'application/json'
            },
            body: jsonEncode(body))
        .timeout(const Duration(seconds: 20));
    return decode(response);
  }

  Future<dynamic> requestPatch(String path, Map<String, dynamic> body) async {
    final t = await token;
    if (t == null || t.isEmpty) throw Exception('ابتدا وارد حساب شوید.');
    final response = await http
        .patch(Uri.parse(baseUrl + '/api/v1/' + path),
            headers: {
              'Authorization': 'Token ' + t,
              'Content-Type': 'application/json'
            },
            body: jsonEncode(body))
        .timeout(const Duration(seconds: 20));
    return decode(response);
  }

  Future<dynamic> request(String path) async {
    final t = await token;
    if (t == null || t.isEmpty) throw Exception('ابتدا وارد حساب شوید.');
    final response = await http.get(Uri.parse(baseUrl + '/api/v1/' + path),
        headers: {
          'Authorization': 'Token ' + t
        }).timeout(const Duration(seconds: 20));
    return decode(response);
  }

  Future<dynamic> requestPut(String path, Map<String, dynamic> body) async {
    final t = await token;
    if (t == null || t.isEmpty) throw Exception('ابتدا وارد حساب شوید.');
    final response = await http
        .put(Uri.parse(baseUrl + '/api/v1/' + path),
            headers: {
              'Authorization': 'Token ' + t,
              'Content-Type': 'application/json'
            },
            body: jsonEncode(body))
        .timeout(const Duration(seconds: 20));
    return decode(response);
  }

  Future<dynamic> uploadPaymentReceipt({
    required String orderId,
    required String filename,
    required List<int> bytes,
    String trackingCode = '',
    String note = '',
  }) async {
    final t = await token;
    if (t == null || t.isEmpty) throw Exception('ابتدا وارد حساب شوید.');
    final request = http.MultipartRequest(
      'POST',
      Uri.parse(baseUrl + '/api/v1/payments/orders/' + orderId + '/submit/'),
    );
    request.headers['Authorization'] = 'Token ' + t;
    request.fields['tracking_code'] = trackingCode;
    request.fields['note'] = note;
    request.files.add(
        http.MultipartFile.fromBytes('receipt', bytes, filename: filename));
    final streamed = await request.send().timeout(const Duration(seconds: 45));
    final response = await http.Response.fromStream(streamed);
    return decode(response);
  }
}

class LeagueSplashScreen extends StatefulWidget {
  const LeagueSplashScreen({super.key});

  @override
  State<LeagueSplashScreen> createState() => _LeagueSplashScreenState();
}

class _LeagueSplashScreenState extends State<LeagueSplashScreen> {
  Timer? _splashTimer;
  bool _showSplash = true;

  @override
  void initState() {
    super.initState();
    _splashTimer = Timer(const Duration(milliseconds: 2400), () {
      if (mounted) {
        setState(() => _showSplash = false);
      }
    });
  }

  @override
  void dispose() {
    _splashTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 650),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, animation) {
          return FadeTransition(
            opacity: animation,
            child: ScaleTransition(
              scale: Tween<double>(
                begin: 0.985,
                end: 1,
              ).animate(animation),
              child: child,
            ),
          );
        },
        child: _showSplash
            ? const _LeagueSplashArtwork(
                key: ValueKey<String>('league-splash'),
              )
            : const LeagueHomePage(
                key: ValueKey<String>('league-home'),
              ),
      ),
    );
  }
}

class _LeagueSplashArtwork extends StatelessWidget {
  const _LeagueSplashArtwork({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.42),
            radius: 1.28,
            colors: [
              Color(0xFF183A5E),
              Color(0xFF0B1D36),
              Color(0xFF050D1D),
            ],
            stops: [0, .48, 1],
          ),
        ),
        child: SafeArea(
          child: Stack(
            children: [
              Positioned(
                top: -100,
                right: -90,
                child: Container(
                  width: 260,
                  height: 260,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFFD2B477).withValues(alpha: 0.055),
                  ),
                ),
              ),
              Positioned(
                bottom: -120,
                left: -90,
                child: Container(
                  width: 290,
                  height: 290,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFF54749A).withValues(alpha: 0.10),
                  ),
                ),
              ),
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0.88, end: 1),
                    duration: const Duration(milliseconds: 1000),
                    curve: Curves.easeOutBack,
                    builder: (context, scale, child) {
                      return Opacity(
                        opacity: scale.clamp(0.0, 1.0).toDouble(),
                        child: Transform.scale(
                          scale: scale,
                          child: child,
                        ),
                      );
                    },
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 190,
                          height: 190,
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              begin: Alignment.topRight,
                              end: Alignment.bottomLeft,
                              colors: [
                                Color(0xFF254766),
                                Color(0xFF132B48),
                                Color(0xFF071326),
                              ],
                            ),
                            borderRadius: BorderRadius.circular(38),
                            border: Border.all(
                              color: const Color(0xFFFFD15A),
                              width: 1.6,
                            ),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x66F5B82E),
                                blurRadius: 28,
                                spreadRadius: -5,
                              ),
                              BoxShadow(
                                color: Color(0x88000000),
                                blurRadius: 35,
                                offset: Offset(0, 15),
                              ),
                            ],
                          ),
                          child: Image.asset(
                            'assets/brand/logo_full.png',
                            fit: BoxFit.contain,
                          ),
                        ),
                        const SizedBox(height: 30),
                        const Text(
                          'لیگ نخبگان مالیاتی',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Color(0xFFF5F1E8),
                            fontSize: 24,
                            fontWeight: FontWeight.w900,
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'رقابت کن، رتبه بگیر، نخبه شو!',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Color(0xFFE4C98F),
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 14),
                        const Text(
                          'رقابت تخصصی  •  رتبه‌بندی ملی و استانی  •  آکادمی',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Color(0xFFB8C5D6),
                            fontSize: 11,
                            height: 1.8,
                          ),
                        ),
                        const SizedBox(height: 54),
                        const SizedBox(
                          width: 120,
                          child: LinearProgressIndicator(
                            minHeight: 3,
                            borderRadius: BorderRadius.all(
                              Radius.circular(10),
                            ),
                            backgroundColor: Color(0x334F6684),
                            valueColor: AlwaysStoppedAnimation<Color>(
                              Color(0xFFE4C98F),
                            ),
                          ),
                        ),
                        const SizedBox(height: 15),
                        const Text(
                          'RAQTIVA',
                          textDirection: TextDirection.ltr,
                          style: TextStyle(
                            color: Color(0xFF8193AA),
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Maps each home tile to the card rendered when that section is opened.
/// Keep this mapping explicit so a UI reorder cannot silently open the wrong card.
int raqtivaHomeSectionCardIndex(int section) => switch (section) {
      0 => 2, // Published exams / competition field.
      1 => 4, // Personal result history.
      2 => 3, // Unified leaderboards.
      _ => throw RangeError.index(section, const [0, 1, 2], 'section'),
    };

/// Routes the four agreed home tiles without creating a duplicate dashboard.
({int accountPage, int? selectedHomeSection}) raqtivaHomeTileNavigation(
  int section,
) => section == 3
    ? (accountPage: 10, selectedHomeSection: null)
    : (accountPage: 0, selectedHomeSection: section);

/// The shared competition card used on the dashboard.
/// Keeping it public allows a widget test to exercise the real exam-entry tile.
Widget raqtivaCompetitionFieldCard({
  required Widget heading,
  required List<dynamic> exams,
  required bool busy,
  required ValueChanged<Map<String, dynamic>> onStartExam,
}) =>
Card(
          key: const ValueKey('raqtiva-competition-field-card'),
          child: Padding(
        padding: const EdgeInsets.all(17),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          heading,
          if (exams.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text('فعلاً آزمون منتشرشده‌ای وجود ندارد.'),
            ),
          for (final exam in exams)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.centerRight,
                  end: Alignment.centerLeft,
                  colors: [
                    Color(0xFF294968),
                    Color(0xFF172F4C),
                    Color(0xFF09172A),
                  ],
                ),
                borderRadius: BorderRadius.circular(21),
                border: Border.all(color: const Color(0x88E4D0A0), width: 1.0),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x22E4D0A0),
                    blurRadius: 18,
                    spreadRadius: .2,
                    offset: Offset(0, 2),
                  ),
                  BoxShadow(
                    color: Color(0xCC00030D),
                    blurRadius: 18,
                    offset: Offset(0, 10),
                  ),
                ],
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(19),
                  onTap: busy ? null : () => onStartExam(Map<String, dynamic>.from(exam as Map)),
                  child: Padding(
                    padding: const EdgeInsets.all(15),
                    child: Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                Color(0xFFFFE9AD),
                                Color(0xFFE0BD70),
                                Color(0xFF9D7135),
                              ],
                            ),
                            borderRadius: BorderRadius.circular(15),
                            border: Border.all(
                              color: const Color(0xFFFFE8B0),
                              width: 1.1,
                            ),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x55E6C27B),
                                blurRadius: 15,
                                offset: Offset(0, 4),
                              ),
                              BoxShadow(
                                color: Color(0x99000000),
                                blurRadius: 8,
                                offset: Offset(0, 4),
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.nightlight_round,
                            color: Color(0xFFFFE4A8),
                            size: 27,
                          ),
                        ),
                        const SizedBox(width: 13),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                (exam['title'] ?? 'آزمون').toString(),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w900,
                                  color: Color(0xFFFFE4A8),
                                ),
                              ),
                              const SizedBox(height: 9),
                              Wrap(
                                spacing: 7,
                                runSpacing: 7,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0x223D9BE9),
                                      borderRadius: BorderRadius.circular(9),
                                    ),
                                    child: Text(
                                      '${exam['duration_minutes'] ?? '—'} دقیقه',
                                      style: const TextStyle(
                                        fontSize: 10,
                                        color: Color(0xFFBBDFFF),
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0x22D2B477),
                                      borderRadius: BorderRadius.circular(9),
                                    ),
                                    child: Text(
                                      '${exam['question_count'] ?? '—'} سؤال',
                                      style: const TextStyle(
                                        fontSize: 10,
                                        color: Color(0xFFFFE4A8),
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 9),
                              const Text(
                                'برای ورود به میدان رقابت لمس کنید',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: Color(0xFF9EADC1),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Icon(
                          Icons.play_circle_fill_rounded,
                          color: Color(0xFFE7C779),
                          size: 36,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ]),
      ));


/// Selects the actual purchase page for the current Android distribution.
Widget raqtivaSubscriptionPurchasePage({
  required bool useBazaar,
  required Widget manualPage,
  required Widget bazaarPage,
}) =>
    useBazaar ? bazaarPage : manualPage;

class LeagueHomePage extends StatefulWidget {
  const LeagueHomePage({super.key});
  @override
  State<LeagueHomePage> createState() => _LeagueHomePageState();
}

class _LeagueHomePageState extends State<LeagueHomePage> {
  final api = LeagueApi();
  final phone = TextEditingController(), code = TextEditingController();
  final cityController = TextEditingController();
  final displayNameController = TextEditingController();
  final ScrollController _dashboardScrollController = ScrollController();
  static const List<String> provinces = [
    'آذربایجان شرقی',
    'آذربایجان غربی',
    'اردبیل',
    'اصفهان',
    'البرز',
    'ایلام',
    'بوشهر',
    'تهران',
    'چهارمحال و بختیاری',
    'خراسان جنوبی',
    'خراسان رضوی',
    'خراسان شمالی',
    'خوزستان',
    'زنجان',
    'سمنان',
    'سیستان و بلوچستان',
    'فارس',
    'قزوین',
    'قم',
    'کردستان',
    'کرمان',
    'کرمانشاه',
    'کهگیلویه و بویراحمد',
    'گلستان',
    'گیلان',
    'لرستان',
    'مازندران',
    'مرکزی',
    'هرمزگان',
    'همدان',
    'یزد',
  ];
  String? selectedProvince;
  String? selectedCity;
  List<String> availableCities = [];
  bool citiesLoading = false;
  bool busy = false, otpRequested = false;
  int otpResendSeconds = 0;
  Timer? otpResendTimer;
  int accountPage = 0;
  int? selectedHomeSection;
  String? error;
  Map<String, dynamic>? stats;
  List<dynamic> board = [],
      provincialBoard = [],
      cityBoard = [],
      appeals = [],
      exams = [],
      results = [];
  List<dynamic> topRecords = [];
  List<dynamic> latestNightBoard = [];
  Map<String, dynamic>? latestNightExam;
  Map<String, dynamic>? latestNightPersonalResult;
  bool showFullLeaderboards = true;
  bool cityRankingVerified = false;
  List<dynamic> showcaseSlides = [];
  String? provincialName;
  String? provincialMessage;
  Map<String, dynamic> locationProfile = {};
  String displayName = '';
  int displayNameChangesRemaining = 2;
  bool displayNameLocked = false;
  bool displayNameLoaded = false;
  String? cityName;
  String? cityMessage;
  String? accountId;

  Timer? showcasePoller;

  @override
  void initState() {
    super.initState();
    _loadIfSignedIn();
    showcasePoller = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted && stats != null) _loadShowcaseSlides();
    });
  }

  @override
  void dispose() {
    showcasePoller?.cancel();
    otpResendTimer?.cancel();
    phone.dispose();
    code.dispose();
    cityController.dispose();
    displayNameController.dispose();
    _dashboardScrollController.dispose();
    super.dispose();
  }

  Future<void> _loadIfSignedIn() async {
    if (await api.token != null) await loadDashboard();
  }

  List<dynamic> _stampExams(dynamic raw) {
    final receivedAt = DateTime.now().toUtc().toIso8601String();
    return List<dynamic>.from(raw as List).map((item) {
      final exam = Map<String, dynamic>.from(item as Map);
      exam['received_at'] = receivedAt;
      return exam;
    }).toList();
  }

  Future<void> _loadShowcaseSlides() async {
    try {
      final data = await api.request('notifications/showcase/');
      if (!mounted || stats == null) return;
      if (data is! List) {
        throw const FormatException('پاسخ اسلایدر ساختار معتبری ندارد.');
      }
      // A successful server response is authoritative, including an empty list.
      // Stamp server time receipt so countdowns stay aligned with the API clock.
      final receivedAt = DateTime.now().toUtc().toIso8601String();
      final slides = List<dynamic>.from(data).map((item) {
        final slide = Map<String, dynamic>.from(item as Map);
        slide['received_at'] = receivedAt;
        return slide;
      }).toList();
      setState(() => showcaseSlides = slides);
    } catch (_) {
      // The administrator-managed API is authoritative. Never replace its
      // content with hard-coded slides; retain the last valid response instead.
    }
    // Refresh the published schedule with server time so the countdown remains
    // correct when administrators publish or reschedule the official exam.
    try {
      final examData = await api.request('exams/');
      if (!mounted || stats == null || examData is! List) return;
      setState(() => exams = _stampExams(examData));
    } catch (_) {
      // Keep the last valid schedule if the exam endpoint is temporarily unavailable.
    }
  }

  Future<void> _selectProvince(String? province) async {
    setState(() {
      selectedProvince = province;
      selectedCity = null;
      availableCities = [];
      citiesLoading = province != null;
      error = null;
    });
    if (province == null) return;

    try {
      final response = await api.publicGet(
        'auth/locations/',
        queryParameters: {'province': province},
      );
      final rawCities = response is Map ? response['cities'] : null;
      final cities = rawCities is List
          ? rawCities.map((city) => city.toString()).toList()
          : <String>[];
      if (!mounted || selectedProvince != province) return;
      setState(() {
        availableCities = cities;
        citiesLoading = false;
        if (cities.isEmpty) {
          error = 'فهرست شهرهای این استان در دسترس نیست؛ دوباره استان را انتخاب کنید.';
        }
      });
    } catch (e) {
      if (!mounted || selectedProvince != province) return;
      setState(() {
        citiesLoading = false;
        error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> requestCode() async {
    if (busy || otpResendSeconds > 0) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await api
          .publicPost('auth/request-otp/', {'phone_number': phone.text.trim()});
      if (mounted) {
        setState(() => otpRequested = true);
        _startOtpResendCountdown();
      }
    } catch (e) {
      if (mounted)
        setState(() => error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void _startOtpResendCountdown() {
    otpResendTimer?.cancel();
    if (!mounted) return;
    setState(() => otpResendSeconds = 60);

    otpResendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (otpResendSeconds <= 1) {
        timer.cancel();
        setState(() => otpResendSeconds = 0);
      } else {
        setState(() => otpResendSeconds--);
      }
    });
  }

  Future<void> verifyCode() async {
    if (busy) return;
    if (selectedProvince != null && selectedCity == null) {
      setState(() => error = 'لطفاً شهر محل سکونت را از فهرست شهرهای استان انتخاب کنید.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final payload = <String, dynamic>{
        'phone_number': phone.text.trim(),
        'code': code.text.trim(),
      };
      if (selectedProvince != null && selectedCity != null) {
        payload['province'] = selectedProvince;
        payload['city'] = selectedCity;
      }
      final data = await api.publicPost('auth/verify-otp/', payload);
      await api.saveToken(data['token'].toString());
      final verifiedUser = data['user'];
      if (verifiedUser is Map && verifiedUser['id'] != null) {
        accountId = verifiedUser['id'].toString();
        await api.saveAccountId(accountId!);
      }
      otpResendTimer?.cancel();
      if (mounted) {
        setState(() {
          otpRequested = false;
          otpResendSeconds = 0;
          code.clear();
        });
      }
      await loadDashboard();
    } catch (e) {
      if (mounted)
        setState(() => error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _startExam(Map<String, dynamic> exam) async {
    if (displayNameLoaded && displayName.trim().isEmpty) {
      setState(() {
        accountPage = 8;
        selectedHomeSection = null;
        error = 'برای شروع آزمون ابتدا نام و نام خانوادگی خود را ثبت کنید.';
      });
      if (kIsWeb) _scrollSubscriptionToTop();
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final attempt = await api
          .requestPost('exams/' + exam['id'].toString() + '/start/', {});
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ExamTakingPage(
            api: api,
            attempt: Map<String, dynamic>.from(attempt),
            examTitle: exam['title'] ?? 'آزمون'),
      ));
      await loadDashboard();
    } catch (e) {
      if (mounted) {
        final message = e.toString().replaceFirst('Exception: ', '');
        final requiresDisplayName = message.contains('نام و نام خانوادگی') ||
            message.contains('display_name');
        setState(() {
          if (requiresDisplayName) {
            accountPage = 8;
            selectedHomeSection = null;
          }
          error = message;
        });
        if (requiresDisplayName && kIsWeb) _scrollSubscriptionToTop();
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> logout() async {
    await api.clearToken();
    await api.clearAccountId();
    if (!mounted) return;
    setState(() {
      accountId = null;
      stats = null;
      board = [];
      provincialBoard = [];
      cityBoard = [];
      locationProfile = {};
      displayName = '';
      displayNameController.clear();
      displayNameChangesRemaining = 2;
      displayNameLocked = false;
      displayNameLoaded = false;
      cityName = null;
      cityMessage = null;
      selectedProvince = null;
      selectedCity = null;
      availableCities = [];
      citiesLoading = false;
      cityController.clear();
      provincialName = null;
      provincialMessage = null;
      appeals = [];
      exams = [];
      results = [];
      topRecords = [];
      latestNightBoard = [];
      latestNightExam = null;
      latestNightPersonalResult = null;
      showFullLeaderboards = false;
      cityRankingVerified = false;
      showcaseSlides = [];
      otpRequested = false;
      accountPage = 0;
      selectedHomeSection = null;
      code.clear();
    });
  }

  Future<void> _saveProfileName() async {
    if (busy) return;
    final requestedName = normalizeDisplayName(displayNameController.text);
    if (!isValidDisplayName(requestedName)) {
      setState(() => error = 'نام و نام خانوادگی را کامل وارد کنید (حداقل دو واژه).');
      return;
    }
    if (displayNameLocked && requestedName != displayName) {
      setState(() => error = 'مهلت انتخاب و تغییر نام شما به پایان رسیده است.');
      return;
    }

    setState(() {
      busy = true;
      error = null;
    });
    try {
      final response = await api.requestPost(
        'auth/profile/name/',
        {'display_name': requestedName},
      );
      if (response is! Map) {
        throw Exception('پاسخ ثبت نام از سرور معتبر نیست.');
      }
      final profile = Map<String, dynamic>.from(response);
      if (!mounted) return;
      setState(() {
        displayName = profile['display_name']?.toString() ?? requestedName;
        displayNameController.text = displayName;
        displayNameChangesRemaining =
            (profile['display_name_changes_remaining'] as num?)?.toInt() ?? 0;
        displayNameLocked = profile['display_name_locked'] == true;
        displayNameLoaded = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('نام و نام خانوادگی با موفقیت ثبت شد.')),
      );
    } catch (e) {
      if (mounted) {
        setState(() => error = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _saveProfileLocation() async {
    if (busy) return;
    if (selectedProvince == null || selectedProvince!.trim().isEmpty) {
      setState(() => error = 'انتخاب استان الزامی است.');
      return;
    }
    setState(() { busy = true; error = null; });
    try {
      final profile = await api.requestPatch('auth/profile/location/', {
        'province': selectedProvince,
        'city': cityController.text.trim(),
      });
      if (!mounted) return;
      setState(() => locationProfile = Map<String, dynamic>.from(profile as Map));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('محل سکونت ثبت شد؛ رتبه‌بندی پس از تأیید مدیر فعال می‌شود.')),
      );
      await loadDashboard();
    } catch (e) {
      if (mounted) setState(() => error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<Map<String, dynamic>> _loadTopRecordsSafely() async {
    try {
      final response = await api.request('league/me/top-records/');
      if (response is Map) {
        return Map<String, dynamic>.from(response);
      }
    } catch (_) {
      // Top 5 is an optional dashboard section. A missing or temporarily
      // unavailable endpoint must not prevent the rest of the dashboard loading.
    }
    return <String, dynamic>{'results': <dynamic>[]};
  }

  Future<Map<String, dynamic>> _loadLatestNightBoardSafely() async {
    try {
      final limit = showFullLeaderboards ? 500 : 10;
      final response =
          await api.request('league/night/latest-leaderboard/?limit=$limit');
      if (response is Map) {
        return Map<String, dynamic>.from(response);
      }
    } catch (_) {
      // This public league table must not block the rest of the dashboard.
    }
    return <String, dynamic>{
      'exam': null,
      'results': <dynamic>[],
      'personal_result': null,
    };
  }

  Future<void> _toggleFullLeaderboards() async {
    if (!mounted) return;
    setState(() => showFullLeaderboards = !showFullLeaderboards);
    await loadDashboard();
  }

  Future<void> loadDashboard() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {

        final data = await Future.wait([
          api.request('league/me/'),
          api.request('league/leaderboard/?limit=${showFullLeaderboards ? 500 : 10}'),
          api.request('league/appeals/'),
          api.request('exams/'),
          api.request('exams/results/'),
          _loadTopRecordsSafely(),
          _loadLatestNightBoardSafely(),
        ]);
        List<dynamic> provincialRows = [];
        String? province;
        String? provinceNotice;
        try {
          final provincial =
              await api.request('league/provincial-leaderboard/?limit=${showFullLeaderboards ? 500 : 10}');
          provincialRows = List<dynamic>.from(provincial['results'] ?? []);
          province = provincial['province']?.toString();
          if (provincialRows.isEmpty) {
            provinceNotice =
                'هنوز امتیاز معتبری برای رتبه‌بندی این استان ثبت نشده است.';
          }
        } catch (e) {
          provinceNotice = e.toString().replaceFirst('Exception: ', '');
        }
        Map<String, dynamic> profile = {};
        try {
          final response = await api.request('auth/profile/location/');
          if (response is Map) profile = Map<String, dynamic>.from(response);
        } catch (_) {}
        Map<String, dynamic> nameProfile = {};
        var nameProfileLoaded = false;
        try {
          final response = await api.request('auth/profile/name/');
          if (response is Map) {
            nameProfile = Map<String, dynamic>.from(response);
            nameProfileLoaded = true;
            final profileId = nameProfile['id'];
            if (profileId != null) {
              accountId = profileId.toString();
              await api.saveAccountId(accountId!);
            }
          }
        } catch (_) {}
        List<dynamic> cityRows = [];
        String? city;
        String? cityNotice;
        bool cityVerified = false;
        try {
          final response = await api.request(
            'league/city-leaderboard/?limit=${showFullLeaderboards ? 500 : 10}',
          );
          cityRows = List<dynamic>.from(response['results'] ?? []);
          city = response['city']?.toString();
          cityVerified = response['verified'] == true;
          if (!cityVerified) {
            cityNotice = 'برای حضور در رتبه‌بندی شهر، تأیید استان و شهر لازم است.';
          } else if (cityRows.isEmpty) {
            cityNotice = 'هنوز امتیاز معتبری برای رتبه‌بندی این شهر ثبت نشده است.';
          }
        } catch (e) {
          cityNotice = e.toString().replaceFirst('Exception: ', '');
        }
        if (!mounted) return;
        final profileProvince = profile['province']?.toString();
        setState(() {
          locationProfile = profile;
          displayName = nameProfile['display_name']?.toString() ?? '';
          displayNameController.text = displayName;
          displayNameChangesRemaining =
              (nameProfile['display_name_changes_remaining'] as num?)?.toInt() ?? 2;
          displayNameLocked = nameProfile['display_name_locked'] == true;
          displayNameLoaded = nameProfileLoaded;
          selectedProvince = provinces.contains(profileProvince) ? profileProvince : null;
          cityController.text = profile['city']?.toString() ?? cityController.text;
          cityBoard = cityRows;
          cityName = city;
          cityMessage = cityNotice;
          cityRankingVerified = cityVerified;
          stats = Map<String, dynamic>.from(data[0] as Map);
          board = List<dynamic>.from((data[1] as Map)['results'] ?? []);
          provincialBoard = provincialRows;
          provincialName = province;
          provincialMessage = provinceNotice;
          appeals = List<dynamic>.from(data[2] as List);
          exams = _stampExams(data[3]);
          results = List<dynamic>.from(data[4] as List);
          topRecords = List<dynamic>.from((data[5] as Map)['results'] ?? []);
          latestNightExam = (data[6] as Map)['exam'] is Map
              ? Map<String, dynamic>.from((data[6] as Map)['exam'] as Map)
              : null;
          latestNightBoard =
              List<dynamic>.from((data[6] as Map)['results'] ?? []);
          latestNightPersonalResult =
              (data[6] as Map)['personal_result'] is Map
                  ? Map<String, dynamic>.from(
                      (data[6] as Map)['personal_result'] as Map,
                    )
                  : null;
        });
      
    } catch (e) {
      if (mounted)
        setState(() => error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => busy = false);
    }
    if (mounted && stats != null) await _loadShowcaseSlides();
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: stats != null &&
                  accountPage == 0 &&
                  selectedHomeSection == null
              ? null
              : AppBar(
                  leading: stats != null &&
                          (accountPage > 0 || selectedHomeSection != null)
                      ? IconButton(
                          onPressed: () => setState(() {
                            if (accountPage > 0) {
                              accountPage = accountPage == 4 || accountPage == 5
                                  ? 0
                                  : accountPage == 9 ||
                                                  accountPage == 6 ||
                                                  accountPage == 7 ||
                                                  accountPage == 8
                                              ? 1
                                              : 0;
                            } else {
                              selectedHomeSection = null;
                            }
                          }),
                          icon: const Icon(Icons.arrow_back_rounded),
                        )
                      : null,
                  title: Text(accountPage == 0
                      ? (selectedHomeSection == null
                          ? 'لیگ نخبگان مالیاتی'
                          : const [
                              'آزمون‌های منتشرشده',
                              'تاریخچه نتایج من',
                              'جدول برترین‌ها',
                              'عملکرد من',
                            ][selectedHomeSection!])
                      : accountPage == 1
                          ? 'حساب کاربری'
                          : accountPage == 4
                                      ? 'اشتراک ویژه'
                                      : accountPage == 5
                                          ? 'آکادمی'
                                          : accountPage == 6
                                              ? 'پیگیری و پشتیبانی'
                                              : accountPage == 7
                                                  ? 'تاریخچه نتایج'
                                                  : accountPage == 9
                                                      ? 'باشگاه طراحان سؤال'
                                                      : accountPage == 10
                                                          ? 'عملکرد من'
                                                          : 'اطلاعات حساب'),
                  actions: [
                    if (stats != null)
                      IconButton(
                          onPressed: busy ? null : logout,
                          icon: const Icon(Icons.logout)),
                    IconButton(
                        onPressed: busy ? null : loadDashboard,
                        icon: const Icon(Icons.refresh)),
                  ],
                ),
          body: RaqtivaStadiumBackdrop(
            child: SafeArea(
              child: RefreshIndicator(
                onRefresh: loadDashboard,
                child: ListView(
                    controller: _dashboardScrollController,
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
                    children: [
                      if (stats == null)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.fromLTRB(18, 20, 18, 22),
                          margin: const EdgeInsets.only(bottom: 18),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              begin: Alignment.topRight,
                              end: Alignment.bottomLeft,
                              colors: [
                                Color(0xFF1A385A),
                                Color(0xFF102541),
                                Color(0xFF071326)
                              ],
                            ),
                            borderRadius: BorderRadius.circular(26),
                            border: Border.all(
                                color: const Color(0x77E4D0A0), width: 1),
                            boxShadow: const [
                              BoxShadow(
                                  color: Color(0x224D8BC4),
                                  blurRadius: 28,
                                  offset: Offset(0, 5)),
                              BoxShadow(
                                  color: Color(0x99000000),
                                  blurRadius: 24,
                                  offset: Offset(0, 13)),
                            ],
                          ),
                          child: Column(children: [
                            TweenAnimationBuilder<double>(
                              tween: Tween(begin: .88, end: 1),
                              duration: const Duration(milliseconds: 900),
                              curve: Curves.easeOutBack,
                              builder: (context, scale, child) =>
                                  Transform.scale(scale: scale, child: child),
                              child: const Icon(
                                Icons.emoji_events_rounded,
                                size: 62,
                                color: Color(0xFFFFD76A),
                                shadows: [
                                  Shadow(
                                      color: Color(0xFFFFC34A), blurRadius: 18),
                                  Shadow(
                                      color: Color(0xAAFFB82E), blurRadius: 30),
                                ],
                              ),
                            ),
                            const SizedBox(height: 4),
                            Image.asset(
                              "assets/brand/logo_full.png",
                              height: 190,
                              fit: BoxFit.contain,
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              "رقابت کن، رتبه بگیر، نخبه شو!",
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Color(0xFFE4C98F),
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                letterSpacing: .2,
                              ),
                            ),
                            const SizedBox(height: 5),
                          ]),
                        ),
                      if (error != null)
                        Card(
                            child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Text(error!,
                                    style: const TextStyle(
                                        color: Colors.orangeAccent)))),
                      if (stats == null)
                        _loginCard()
                      else if (accountPage == 0)
                        ..._content()
                      else
                        _accountContent(),
                      if (busy)
                        const Center(
                          child: Padding(
                            padding: EdgeInsets.all(16),
                            child: CircularProgressIndicator(),
                          ),
                        ),
                    ]),
              ),
            ),
          ),
          bottomNavigationBar: stats == null
              ? null
              : RaqtivaBottomNavigationBar(
                  selectedIndex: _selectedNavigationIndex,
                  onDestinationSelected: _selectNavigation,
                ),
        ),
      );

  int get _selectedNavigationIndex => accountPage == 4
      ? 4
      : accountPage == 5
          ? 3
          : accountPage == 9
              ? 0
              : selectedHomeSection == 0
                  ? 1
                  : selectedHomeSection == 2
                      ? 2
                      : 0;

  void _openAccountPage(int page) {
    setState(() => accountPage = page);
    if (page == 4 || (kIsWeb && page == 8)) _scrollSubscriptionToTop();
  }

  void _scrollSubscriptionToTop() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _dashboardScrollController.hasClients) {
        _dashboardScrollController.jumpTo(0);
      }
    });
  }

  void _selectNavigation(int index) {
    setState(() {
      selectedHomeSection = null;
      if (index == 0) {
        accountPage = 0;
      } else if (index == 1) {
        accountPage = 0;
        selectedHomeSection = 0;
      } else if (index == 2) {
        accountPage = 0;
        selectedHomeSection = 2;
      } else if (index == 3) {
        accountPage = 5;
      } else {
        accountPage = 4;
      }
    });
    if (index == 4) _scrollSubscriptionToTop();
  }

  Widget _loginCard() {
    Widget feature(IconData icon, String title, String subtitle) {
      return Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 5),
          decoration: BoxDecoration(
            color: RaqtivaColors.navyLight.withValues(alpha: .75),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: RaqtivaColors.gold.withValues(alpha: .22),
            ),
          ),
          child: Column(
            children: [
              Icon(icon, color: RaqtivaColors.gold, size: 25),
              const SizedBox(height: 9),
              Text(title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: RaqtivaColors.text,
                    fontWeight: FontWeight.w900,
                    fontSize: 11,
                  )),
              const SizedBox(height: 5),
              Text(subtitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: RaqtivaColors.muted,
                    fontSize: 9,
                  )),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TweenAnimationBuilder<double>(
          tween: Tween(begin: .94, end: 1),
          duration: const Duration(milliseconds: 850),
          curve: Curves.easeOutBack,
          builder: (context, scale, child) =>
              Transform.scale(scale: scale, child: child),
          child: Container(
            padding: const EdgeInsets.fromLTRB(19, 25, 19, 21),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              gradient: const LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [
                  Color(0xFF294968),
                  Color(0xFF172F4C),
                  Color(0xFF09172A),
                ],
              ),
              border: Border.all(
                color: RaqtivaColors.gold.withValues(alpha: .42),
              ),
              boxShadow: [
                BoxShadow(
                  color: RaqtivaColors.gold.withValues(alpha: .10),
                  blurRadius: 32,
                  spreadRadius: 1,
                ),
                const BoxShadow(
                  color: Color(0x55000000),
                  blurRadius: 22,
                  offset: Offset(0, 12),
                ),
              ],
            ),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .045),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                      color: RaqtivaColors.gold.withValues(alpha: .25),
                    ),
                  ),
                  child: Image.asset(
                    'assets/brand/logo_full.png',
                    height: 75,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => const Icon(
                      Icons.emoji_events_rounded,
                      size: 60,
                      color: RaqtivaColors.gold,
                    ),
                  ),
                ),
                const SizedBox(height: 19),
                const RaqtivaGoldBadge(
                  'باشگاه رقابت و یادگیری مالیاتی',
                  icon: Icons.auto_awesome_rounded,
                ),
                const SizedBox(height: 17),
                const Text(
                  'رقابت کن، رتبه بگیر، نخبه شو!',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: RaqtivaColors.goldLight,
                    fontSize: 21,
                    height: 1.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 9),
                const Text(
                  'دانش مالیاتی‌ات را به جایگاه برتر تبدیل کن؛ '
                  'در آزمون‌های تخصصی شرکت کن و در لیگ ملی بدرخش.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Color(0xFFD0D9E5),
                    fontSize: 12,
                    height: 1.9,
                  ),
                ),
                const SizedBox(height: 21),
                Row(
                  children: [
                    feature(
                        Icons.nightlight_round, 'آزمون شبانه', 'رقابت تخصصی'),
                    const SizedBox(width: 9),
                    feature(
                        Icons.emoji_events_rounded, 'لیگ ملی', 'رتبه کشوری'),
                    const SizedBox(width: 9),
                    feature(Icons.school_rounded, 'آکادمی', 'یادگیری هدفمند'),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 22),
        AnimatedContainer(
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeInOut,
          padding: const EdgeInsets.all(21),
          decoration: BoxDecoration(
            color: RaqtivaColors.surface,
            borderRadius: BorderRadius.circular(26),
            border: Border.all(
              color: otpRequested
                  ? RaqtivaColors.green.withValues(alpha: .55)
                  : RaqtivaColors.gold.withValues(alpha: .30),
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x33000000),
                blurRadius: 22,
                offset: Offset(0, 9),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    width: 49,
                    height: 49,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: otpRequested
                            ? [
                                RaqtivaColors.green.withValues(alpha: .25),
                                RaqtivaColors.green.withValues(alpha: .08),
                              ]
                            : [
                                RaqtivaColors.gold.withValues(alpha: .25),
                                RaqtivaColors.gold.withValues(alpha: .08),
                              ],
                      ),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(
                      otpRequested
                          ? Icons.mark_email_read_rounded
                          : Icons.lock_person_rounded,
                      color: otpRequested
                          ? RaqtivaColors.green
                          : RaqtivaColors.gold,
                      size: 25,
                    ),
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          otpRequested
                              ? 'تأیید هویت شما'
                              : 'ورود به لیگ نخبگان',
                          style: const TextStyle(
                            color: RaqtivaColors.text,
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          otpRequested
                              ? 'کد یک‌بارمصرف را وارد کنید'
                              : 'شروع رقابت فقط چند ثانیه زمان می‌برد',
                          style: const TextStyle(
                            color: RaqtivaColors.muted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      height: 4,
                      decoration: BoxDecoration(
                        color: RaqtivaColors.gold,
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      height: 4,
                      decoration: BoxDecoration(
                        color: otpRequested
                            ? RaqtivaColors.green
                            : RaqtivaColors.border,
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 19),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                child: otpRequested
                    ? Column(
                        key: const ValueKey('otp-entry'),
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'کد شش‌رقمی پیامک‌شده',
                            style: TextStyle(
                              color: RaqtivaColors.text,
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 11),
                          TextField(
                            controller: code,
                            keyboardType: TextInputType.number,
                            textDirection: TextDirection.ltr,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 25,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 10,
                              color: RaqtivaColors.goldLight,
                            ),
                            maxLength: 6,
                            autofillHints: const [AutofillHints.oneTimeCode],
                            decoration: const InputDecoration(
                              hintText: '------',
                              prefixIcon: Icon(Icons.password_rounded),
                            ),
                          ),
                        ],
                      )
                    : Column(
                        key: const ValueKey('phone-entry'),
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'شماره تلفن همراه',
                            style: TextStyle(
                              color: RaqtivaColors.text,
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: phone,
                            keyboardType: TextInputType.phone,
                            textDirection: TextDirection.ltr,
                            textAlign: TextAlign.center,
                            autofillHints: const [
                              AutofillHints.telephoneNumber,
                            ],
                            decoration: const InputDecoration(
                              hintText: '09xxxxxxxxx',
                              prefixIcon: Icon(Icons.phone_android_rounded),
                            ),
                          ),
                          const SizedBox(height: 15),
                          DropdownButtonFormField<String>(
                            value: selectedProvince,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'استان محل سکونت',
                              helperText:
                                  'برای حساب جدید یا تأییدنشده لازم است',
                              prefixIcon: Icon(Icons.location_on_outlined),
                            ),
                            items: provinces
                                .map((province) => DropdownMenuItem<String>(
                                      value: province,
                                      child: Text(province),
                                    ))
                                .toList(),
                            onChanged: busy ? null : _selectProvince,
                          ),
                          const SizedBox(height: 10),
                          DropdownButtonFormField<String>(
                            value: selectedCity,
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText: 'شهر محل سکونت',
                              hintText: selectedProvince == null
                                  ? 'ابتدا استان را انتخاب کنید'
                                  : citiesLoading
                                      ? 'در حال دریافت فهرست شهرها...'
                                      : 'شهر محل سکونت را انتخاب کنید',
                              prefixIcon: const Icon(Icons.location_city_outlined),
                            ),
                            items: availableCities
                                .map((city) => DropdownMenuItem<String>(
                                      value: city,
                                      child: Text(city),
                                    ))
                                .toList(),
                            onChanged: busy ||
                                    selectedProvince == null ||
                                    citiesLoading ||
                                    availableCities.isEmpty
                                ? null
                                : (value) => setState(() => selectedCity = value),
                          ),
                        ],
                      ),
              ),
              const SizedBox(height: 17),
              SizedBox(
                height: 55,
                child: FilledButton.icon(
                  onPressed:
                      busy ? null : (otpRequested ? verifyCode : requestCode),
                  icon: busy
                      ? const SizedBox(
                          width: 19,
                          height: 19,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(
                          otpRequested
                              ? Icons.verified_rounded
                              : Icons.sms_rounded,
                        ),
                  label: Text(
                    otpRequested ? 'تأیید کد و ورود به لیگ' : 'دریافت کد ورود',
                    style: const TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
              ),
              if (otpRequested) ...[
                const SizedBox(height: 10),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: otpResendSeconds > 0
                      ? Container(
                          key: const ValueKey('otp-countdown'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: RaqtivaColors.navyLight,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(
                                Icons.timer_outlined,
                                color: RaqtivaColors.gold,
                                size: 18,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'ارسال دوباره تا ۰۰:${otpResendSeconds.toString().padLeft(2, '0')}',
                                style: const TextStyle(
                                  color: RaqtivaColors.muted,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        )
                      : TextButton.icon(
                          key: const ValueKey('otp-resend'),
                          onPressed: busy ? null : requestCode,
                          icon: const Icon(Icons.refresh_rounded),
                          label: const Text('ارسال دوباره کد'),
                        ),
                ),
              ],
              const SizedBox(height: 15),
              const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.shield_rounded,
                    color: RaqtivaColors.green,
                    size: 16,
                  ),
                  SizedBox(width: 7),
                  Flexible(
                    child: Text(
                      'حفاظت از حساب با کد یک‌بارمصرف پیامکی',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: RaqtivaColors.muted,
                        fontSize: 10,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 17),
        const Text(
          'به جمع متخصصانی بپیوند که دانش را به رقابت و پیشرفت تبدیل می‌کنند.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: RaqtivaColors.muted,
            fontSize: 11,
            height: 1.9,
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  Future<void> _showAppealForm(String attemptId, String examTitle) async {
    final reason = TextEditingController();
    final details = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text('اعتراض به ' + examTitle),
          content: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
                controller: reason,
                maxLength: 200,
                decoration: const InputDecoration(labelText: 'موضوع اعتراض')),
            TextField(
                controller: details,
                minLines: 3,
                maxLines: 5,
                maxLength: 4000,
                decoration: const InputDecoration(labelText: 'شرح اعتراض')),
          ])),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('انصراف')),
            FilledButton(
              onPressed: () async {
                if (reason.text.trim().isEmpty || details.text.trim().isEmpty)
                  return;
                Navigator.pop(dialogContext);
                setState(() {
                  busy = true;
                  error = null;
                });
                try {
                  await api.requestPost('league/appeals/', {
                    'attempt_id': attemptId,
                    'reason': reason.text.trim(),
                    'details': details.text.trim(),
                  });
                  if (mounted)
                    ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('اعتراض ثبت شد.')));
                  await loadDashboard();
                } catch (e) {
                  if (mounted)
                    setState(() =>
                        error = e.toString().replaceFirst('Exception: ', ''));
                } finally {
                  if (mounted) setState(() => busy = false);
                }
              },
              child: const Text('ثبت اعتراض'),
            ),
          ],
        ),
      ),
    );
    reason.dispose();
    details.dispose();
  }

  Widget _accountContent() {
    if (accountPage == 1) {
      return Column(
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.person_outline),
              title: const Text('اطلاعات حساب'),
              subtitle: const Text('مشاهده و مدیریت اطلاعات کاربری'),
              trailing: const Icon(Icons.chevron_left),
              onTap: () => _openAccountPage(8),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.history_rounded),
              title: const Text('تاریخچه نتایج'),
              subtitle: const Text('نتایج نهایی آزمون‌های شما'),
              trailing: const Icon(Icons.chevron_left),
              onTap: () => setState(() => accountPage = 7),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.support_agent_rounded),
              title: const Text('پیگیری و پشتیبانی'),
              subtitle: const Text('اعتراض‌ها، راهنما و مسیرهای پشتیبانی'),
              trailing: const Icon(Icons.chevron_left),
              onTap: () => setState(() => accountPage = 6),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.edit_note_rounded),
              title: const Text('خدمات و باشگاه طراحان سؤال'),
              subtitle: const Text('طراحی، ارسال و پیگیری داوری'),
              trailing: const Icon(Icons.chevron_left),
              onTap: () => setState(() => accountPage = 9),
            ),
          ),
        ],
      );
    }
    if (accountPage == 4) {
      // Bazaar remains opt-in. When it is disabled, show the existing manual
      // subscription purchase flow on Android as well as web, rather than a
      // status-only page that hides the active plans returned by the API.
      return (!kIsWeb && _bazaarBillingEnabled)
          ? _BazaarSubscriptionPage(api: api)
          : _ManualSubscriptionPage(api: api);
    }
    if (accountPage == 5) {
      return _AcademyPage(api: api);
    }
    if (accountPage == 10) {
      // League rank/score/count come only from the official league ledger.
      // Activity metrics below are explicitly labelled as all exam attempts.
      final allResults = results;
      final scores = allResults
          .map((item) => num.tryParse(item['score']?.toString() ?? ''))
          .whereType<num>()
          .toList();
      final averageScore = scores.isEmpty
          ? '—'
          : (scores.reduce((a, b) => a + b) / scores.length).toStringAsFixed(1);
      final correctTotal = allResults.fold<int>(
        0,
        (sum, item) =>
            sum + (int.tryParse(item['correct_count']?.toString() ?? '') ?? 0),
      );
      final wrongTotal = allResults.fold<int>(
        0,
        (sum, item) =>
            sum + (int.tryParse(item['wrong_count']?.toString() ?? '') ?? 0),
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('عملکرد رسمی من در لیگ',
                      style:
                          TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 6),
                  const Text(
                    'آمار رتبه و امتیاز فقط از آزمون‌های رسمیِ مؤثر بر لیگ محاسبه می‌شود.',
                    style: TextStyle(
                        color: RaqtivaColors.muted, fontSize: 11, height: 1.7),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      _RaqtivaPerformanceMetric(
                          label: 'رتبه لیگ',
                          value: stats?['rank']?.toString() ?? '—',
                          icon: Icons.emoji_events_rounded),
                      _RaqtivaPerformanceMetric(
                          label: 'امتیاز کل لیگ',
                          value: stats?['total_score']?.toString() ?? '۰',
                          icon: Icons.stars_rounded),
                      _RaqtivaPerformanceMetric(
                          label: 'آزمون‌های مؤثر در لیگ',
                          value: stats?['exams_count']?.toString() ?? '۰',
                          icon: Icons.assignment_turned_in_rounded),
                      _RaqtivaPerformanceMetric(
                          label: 'میانگین امتیاز همه آزمون‌ها',
                          value: averageScore,
                          icon: Icons.insights_rounded),
                      _RaqtivaPerformanceMetric(
                          label: 'پاسخ صحیح همه آزمون‌ها',
                          value: correctTotal.toString(),
                          icon: Icons.check_circle_rounded),
                      _RaqtivaPerformanceMetric(
                          label: 'پاسخ غلط همه آزمون‌ها',
                          value: wrongTotal.toString(),
                          icon: Icons.cancel_rounded),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          PremiumAnalyticsLabPanel(
            api: api,
            onOpenSubscription: () => setState(() => accountPage = 4),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(17),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('پنج رکورد برتر آزمون‌های شبانه من',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 8),
                  const Text('این بخش برای همه کاربران رایگان است و از بهترین نتیجه هر آزمون شبانه رسمی تشکیل می‌شود.',
                      style: TextStyle(color: RaqtivaColors.muted, fontSize: 11, height: 1.7)),
                  if (topRecords.isEmpty)
                    const Text('هنوز رکورد رسمی شبانه‌ای برای نمایش ثبت نشده است.'),
                  for (final item in topRecords)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text((item['exam_title'] ?? 'آزمون شبانه').toString()),
                      subtitle: Text('صحیح: ${item['correct_count'] ?? 0} · غلط: ${item['wrong_count'] ?? 0} · زمان: ${item['elapsed_seconds'] ?? 0} ثانیه'),
                      trailing: Text('${item['score'] ?? 0} امتیاز',
                          style: const TextStyle(color: RaqtivaColors.goldLight, fontWeight: FontWeight.bold)),
                    ),
                ],
              ),
            ),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(17),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('آخرین نتایج آزمون‌ها',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 8),
                  if (allResults.isEmpty)
                    const Text(
                        'پس از شرکت در آزمون‌ها، نتایج و جزئیات عملکرد شما اینجا نمایش داده می‌شود.'),
                  for (final item in allResults.take(5))
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text((item['exam_title'] ?? 'آزمون').toString()),
                      subtitle: Text(
                          'صحیح: ${item['correct_count'] ?? 0} · غلط: ${item['wrong_count'] ?? 0} · نزده: ${item['blank_count'] ?? 0}'),
                      trailing: Text('${item['score'] ?? 0} امتیاز',
                          style: const TextStyle(
                              color: RaqtivaColors.goldLight,
                              fontWeight: FontWeight.bold)),
                    ),
              ],
            ),
          ),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(17),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('تاریخچه نتایج من',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 8),
                  const Text(
                    'همه نتایج نهایی‌شده و امکان ثبت اعتراض به هر نتیجه.',
                    style: TextStyle(color: RaqtivaColors.muted, fontSize: 11, height: 1.7),
                  ),
                  if (allResults.isEmpty)
                    const Text('هنوز نتیجه نهایی‌شده‌ای ندارید.'),
                  for (final item in allResults)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text((item['exam_title'] ?? 'آزمون').toString()),
                      subtitle: Text(
                        'شناسه: ${item['id']} · صحیح: ${item['correct_count']} · غلط: ${item['wrong_count']} · نزده: ${item['blank_count']}',
                      ),
                      isThreeLine: true,
                      onTap: () => _showAppealForm(
                        item['id'].toString(),
                        (item['exam_title'] ?? 'آزمون').toString(),
                      ),
                      trailing: Text('${item['score'] ?? 0} امتیاز',
                          style: const TextStyle(
                            color: RaqtivaColors.goldLight,
                            fontWeight: FontWeight.bold,
                          )),
                    ),
                ],
              ),
            ),
          ),
        ],
      );
    }
    if (accountPage == 9) return DesignerClubPage(api: api);
    if (accountPage == 6) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(17),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.gavel_rounded, color: RaqtivaColors.gold),
                      SizedBox(width: 9),
                      Text(
                        'اعتراض‌های من',
                        style: TextStyle(
                            fontWeight: FontWeight.w900, fontSize: 16),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (appeals.isEmpty)
                    const Text('هنوز اعتراضی ثبت نکرده‌اید.'),
                  for (final item in appeals)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text((item['reason'] ?? 'اعتراض').toString()),
                      subtitle: Text(
                        (item['decision_note'] ?? '').toString().isEmpty
                            ? 'در انتظار بررسی'
                            : item['decision_note'].toString(),
                      ),
                      trailing: Text(_status(item['status'])),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Card(
            child: Padding(
              padding: EdgeInsets.all(17),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.help_outline_rounded,
                          color: RaqtivaColors.gold),
                      SizedBox(width: 9),
                      Text(
                        'راهنما و پشتیبانی',
                        style: TextStyle(
                            fontWeight: FontWeight.w900, fontSize: 16),
                      ),
                    ],
                  ),
                  SizedBox(height: 9),
                  Text(
                    'مرکز راهنما و ثبت درخواست پشتیبانی در نقشه توسعه قرار دارد و پس از آماده‌شدن مسیر واقعی پاسخ‌گویی فعال می‌شود.',
                    style: TextStyle(height: 1.8),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }
    if (accountPage == 7) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(17),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'تاریخچه نتایج آزمون',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
              ),
              const SizedBox(height: 12),
              if (results.isEmpty)
                const Text('هنوز نتیجه نهایی‌شده‌ای ندارید.'),
              for (final item in results)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text((item['exam_title'] ?? 'آزمون').toString()),
                  subtitle: Text(
                    'شناسه: ${item['id']}'
                    'صحیح: ${item['correct_count']}'
                    ' · غلط: ${item['wrong_count']}'
                    ' · نزده: ${item['blank_count']}',
                  ),
                  isThreeLine: true,
                  onTap: () => _showAppealForm(
                    item['id'].toString(),
                    (item['exam_title'] ?? 'آزمون').toString(),
                  ),
                  trailing: Text(
                    '${item['score'] ?? 0} امتیاز',
                    style: const TextStyle(
                      color: RaqtivaColors.goldLight,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }
    if (accountPage == 8) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(17),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'اطلاعات حساب کاربری',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: displayNameController,
                enabled: !busy && !displayNameLocked,
                maxLength: 80,
                textDirection: TextDirection.rtl,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                  labelText: 'نام و نام خانوادگی',
                  hintText: 'مثال: علی رضایی',
                  prefixIcon: Icon(Icons.badge_outlined),
                  helperText: 'ثبت نام و نام خانوادگی برای شروع آزمون الزامی است.',
                ),
              ),
              Text(
                displayNameLocked
                    ? 'مهلت تغییر نام به پایان رسیده است؛ برای اصلاح با پشتیبانی تماس بگیرید.'
                    : 'دفعات باقی‌مانده برای انتخاب یا تغییر نام: $displayNameChangesRemaining',
                style: TextStyle(
                  color: displayNameLocked
                      ? Colors.orangeAccent
                      : RaqtivaColors.goldLight,
                  fontSize: 12,
                  height: 1.8,
                ),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: busy || displayNameLocked ? null : _saveProfileName,
                icon: const Icon(Icons.person_outline),
                label: const Text('ثبت نام و نام خانوادگی'),
              ),
              const Divider(height: 24),
              DropdownButtonFormField<String>(
                value: selectedProvince,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'استان محل سکونت'),
                items: provinces.map((p) => DropdownMenuItem(value: p, child: Text(p))).toList(),
                onChanged: busy ? null : (value) => setState(() => selectedProvince = value),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: cityController,
                enabled: !busy,
                decoration: const InputDecoration(labelText: 'شهر محل سکونت', prefixIcon: Icon(Icons.location_city_outlined)),
              ),
              const SizedBox(height: 10),
              Text('وضعیت تأیید استان: ${locationProfile['province_verified'] == true ? 'تأیید شده' : 'در انتظار تأیید مدیر'}'),
              Text('وضعیت تأیید شهر: ${locationProfile['city_verified'] == true ? 'تأیید شده' : 'در انتظار تأیید مدیر'}'),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: busy ? null : _saveProfileLocation,
                icon: const Icon(Icons.save_outlined),
                label: const Text('ثبت یا اصلاح محل سکونت'),
              ),
              const Divider(),
              const ListTile(
                leading:
                    Icon(Icons.privacy_tip_outlined, color: RaqtivaColors.gold),
                title: Text('حریم خصوصی و تنظیمات'),
                subtitle: Text('بخش تنظیمات تکمیلی در حال آماده‌سازی است.'),
              ),
            ],
          ),
        ),
      );
    }
    return const SizedBox.shrink();
  }

  List<Widget> _content() {
    Widget heading(IconData icon, String title, {String? subtitle}) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: const Color(0x22D2B477),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(icon, color: const Color(0xFFD2B477)),
          ),
          const SizedBox(width: 11),
          Expanded(
              child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  )),
              if (subtitle != null)
                Text(subtitle,
                    style: const TextStyle(
                      color: Color(0xFF9EADC1),
                      fontSize: 11,
                    )),
            ],
          )),
        ]),
      );
    }

    Widget boardRow(
      dynamic row, {
      bool provincial = false,
      bool personal = false,
    }) {
      final position = (row['rank'] ?? '—').toString();
      final name = (row['display_name'] ?? 'کاربر').toString();
      final points = (row['total_score'] ?? row['score'] ?? 0).toString();
      final isFirst = position == '1';
      final isPodium = position == '1' || position == '2' || position == '3';
      final medalColor = position == '1'
          ? const Color(0xFFE7C779)
          : position == '2'
              ? const Color(0xFFB9C7D8)
              : const Color(0xFFC58B61);

      return Container(
        margin: const EdgeInsets.only(bottom: 9),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.centerRight,
            end: Alignment.centerLeft,
            colors: isFirst
                ? const [Color(0xFF34445A), Color(0xFF1B2B42)]
                : const [Color(0xFF192A40), Color(0xFF111E32)],
          ),
          borderRadius: BorderRadius.circular(17),
          border: Border.all(
            color: personal
                ? const Color(0xFFFFD76A)
                : isPodium
                    ? medalColor.withAlpha(140)
                    : const Color(0x223D5575),
          ),
          boxShadow: isFirst || personal
              ? const [
                  BoxShadow(
                    color: Color(0x33E7C779),
                    blurRadius: 13,
                    offset: Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Row(
          children: [
            Container(
              width: 39,
              height: 39,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: personal
                    ? const Color(0x55E7C779)
                    : isPodium
                        ? medalColor.withAlpha(46)
                        : const Color(0xFF263A55),
                border: Border.all(
                  color: personal
                      ? const Color(0xFFFFD76A)
                      : isPodium
                          ? medalColor
                          : const Color(0x334F6684),
                ),
              ),
              child: Text(
                position,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  color: isPodium ? medalColor : Colors.white,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      color: personal || isFirst
                          ? const Color(0xFFFFE4A8)
                          : const Color(0xFFF5F1E8),
                    ),
                  ),
                  if (personal)
                    const Text(
                      'رتبه شخصی شما',
                      style: TextStyle(
                        color: Color(0xFFFFD76A),
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  if (provincial)
                    Text(
                      'آزمون معتبر: ${(row['exams_count'] ?? 0)}',
                      style: const TextStyle(
                        color: Color(0xFF9EADC1),
                        fontSize: 10,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  points,
                  style: TextStyle(
                    color: personal || isFirst
                        ? const Color(0xFFFFE4A8)
                        : const Color(0xFFE4C98F),
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const Text(
                  'امتیاز',
                  style: TextStyle(
                    color: Color(0xFF9EADC1),
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    Widget personalRankSection(
      dynamic rank, {
      dynamic row,
      bool provincial = false,
    }) {
      final rankNumber = int.tryParse(rank?.toString() ?? '');
      if (rankNumber == null) return const SizedBox.shrink();
      final visibleLimit = showFullLeaderboards ? 500 : 10;
      if (rankNumber <= visibleLimit) return const SizedBox.shrink();
      final personalRow = row is Map
          ? Map<String, dynamic>.from(row)
          : <String, dynamic>{
              'rank': rankNumber,
              'display_name': stats?['display_name'] ?? 'شما',
              'total_score': stats?['total_score'] ?? 0,
            };
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Divider(height: 24, color: Color(0x334F6684)),
          const Text(
            'جایگاه شخصی شما خارج از فهرست برترین‌ها',
            style: TextStyle(
              color: Color(0xFFFFD76A),
              fontWeight: FontWeight.w900,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 8),
          boardRow(personalRow, provincial: provincial, personal: true),
        ],
      );
    }

    final cards = [
      Card(
          child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 17, vertical: 5),
        leading: const CircleAvatar(
          backgroundColor: Color(0x223D9BE9),
          child: Icon(Icons.person_outline, color: Color(0xFF8FC8FF)),
        ),
        title: const Text('حساب کاربری',
            style: TextStyle(fontWeight: FontWeight.w800)),
        subtitle: const Text('اطلاعات و تنظیمات حساب'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => setState(() => accountPage = 1),
      )),
      Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: null,
          child: Ink(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.centerRight,
                end: Alignment.centerLeft,
                colors: [Color(0xFF35445B), Color(0xFF17263D)],
              ),
              border: Border.all(color: const Color(0x66D2B477)),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 17,
                vertical: 17,
              ),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: const Color(0x33D2B477),
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: const Icon(
                      Icons.workspace_premium_rounded,
                      color: Color(0xFFFFE4A8),
                      size: 27,
                    ),
                  ),
                  const SizedBox(width: 13),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'تمام امکانات رایگان است',
                          style: TextStyle(
                            color: Color(0xFFFFE4A8),
                            fontSize: 14,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        SizedBox(height: 5),
                        Text(
                          'آزمون‌ها، آکادمی و تحلیل عملکرد بدون خرید اشتراک',
                          style: TextStyle(
                            color: Color(0xFFBCC9D9),
                            fontSize: 11,
                            height: 1.6,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(
                    Icons.chevron_left_rounded,
                    color: Color(0xFFE4C98F),
                    size: 27,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
      raqtivaCompetitionFieldCard(
        heading: heading(
          Icons.nightlight_round,
          'میدان رقابت',
          subtitle: 'آزمون‌های منتشرشده و رسمی',
        ),
        exams: exams,
        busy: busy,
        onStartExam: _startExam,
      ),
          const SizedBox(height: 12),
        ],
      ),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(17),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              heading(
                Icons.nightlight_round,
                'رتبه‌بندی آخرین آزمون شبانه',
                subtitle: latestNightExam == null
                    ? 'هنوز آزمون شبانه پایان‌یافته‌ای وجود ندارد.'
                    : (latestNightExam!['title'] ?? 'آخرین آزمون شبانه').toString(),
              ),
              if (latestNightBoard.isEmpty)
                const Text('هنوز نتیجه معتبری برای آخرین آزمون شبانه ثبت نشده است.'),
              for (final row in latestNightBoard)
                boardRow(
                  row,
                  personal: row['rank']?.toString() ==
                      latestNightPersonalResult?['rank']?.toString(),
                ),
              if (latestNightPersonalResult == null)
                const Text('برای این آزمون هنوز رتبه شخصی ثبت‌شده‌ای ندارید.'),
              personalRankSection(
                latestNightPersonalResult?['rank'],
                row: latestNightPersonalResult,
              ),
              const Divider(height: 28, color: Color(0x334F6684)),
              heading(
                Icons.leaderboard_rounded,
                'رتبه‌بندی ملی',
                subtitle: '۱۰ نفر برتر و جایگاه واقعی شما',
              ),
              if (board.isEmpty)
                const Text('هنوز رتبه‌ای برای نمایش وجود ندارد.'),
              for (final row in board)
                boardRow(
                  row,
                  personal: row['rank']?.toString() == stats?['rank']?.toString(),
                ),
              personalRankSection(stats?['rank']),
              const Divider(height: 28, color: Color(0x334F6684)),
              heading(
                Icons.location_on_outlined,
                provincialName == null
                    ? 'رتبه‌بندی استانی'
                    : 'برترین‌های استان $provincialName',
                subtitle: 'بر اساس نتایج معتبر استان تأییدشده',
              ),
              if (provincialBoard.isEmpty)
                Text(
                  provincialMessage ??
                      'اطلاعات رتبه‌بندی استانی در دسترس نیست.',
                ),
              for (final row in provincialBoard)
                boardRow(
                  row,
                  provincial: true,
                  personal: row['rank']?.toString() ==
                      stats?['provincial_rank']?.toString(),
                ),
              personalRankSection(
                stats?['provincial_rank'],
                provincial: true,
              ),
              const Divider(height: 28, color: Color(0x334F6684)),
              heading(
                Icons.location_city_rounded,
                cityName == null
                    ? 'رتبه‌بندی شهری'
                    : 'برترین‌های شهر $cityName',
                subtitle: 'فقط کاربران دارای استان و شهر تأییدشده',
              ),
              if (!cityRankingVerified)
                Text(
                  cityMessage ??
                      'برای نمایش رتبه شهری، تأیید استان و شهر لازم است.',
                )
              else if (cityBoard.isEmpty)
                Text(
                  cityMessage ??
                      'هنوز امتیاز معتبری برای این شهر ثبت نشده است.',
                ),
              if (cityRankingVerified)
                for (final row in cityBoard)
                  boardRow(
                    row,
                    personal: row['rank']?.toString() ==
                        stats?['city_rank']?.toString(),
                  ),
              if (cityRankingVerified)
                personalRankSection(stats?['city_rank']),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.center,
                child: OutlinedButton.icon(
                  onPressed: busy ? null : _toggleFullLeaderboards,
                  icon: Icon(
                    showFullLeaderboards
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                  ),
                  label: Text(
                    showFullLeaderboards
                        ? 'نمایش ۱۰ نفر برتر'
                        : 'مشاهده جدول کامل (تا ۵۰۰ نفر)',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      Card(
          child: Padding(
        padding: const EdgeInsets.all(17),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          heading(Icons.history_rounded, 'تاریخچه نتایج',
              subtitle: 'مشاهده عملکرد و ثبت اعتراض'),
          if (results.isEmpty) const Text('هنوز نتیجه نهایی‌شده‌ای ندارید.'),
          for (final item in results)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text((item['exam_title'] ?? 'آزمون').toString()),
              subtitle: Text(
                'شناسه: ${item['id']}'
                'صحیح: ${item['correct_count']}'
                ' · غلط: ${item['wrong_count']}'
                ' · نزده: ${item['blank_count']}',
              ),
              isThreeLine: true,
              onTap: () => _showAppealForm(
                item['id'].toString(),
                (item['exam_title'] ?? 'آزمون').toString(),
              ),
              trailing: Text('${item['score'] ?? 0} امتیاز',
                  style: const TextStyle(
                    color: Color(0xFFE4C98F),
                    fontWeight: FontWeight.bold,
                  )),
            ),
        ]),
      )),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(17),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              heading(
                Icons.sports_kabaddi_rounded,
                'میدان رقابت و دوئل‌ها',
                subtitle: 'رقابت یک‌در‌یک با انتخاب حریف و موضوع',
              ),
              const Text(
                'جایگاه دوئل در ساختار برنامه مشخص شده است. این قابلیت پس از تکمیل چرخه دعوت، اتصال، ثبت پاسخ و تعیین نتیجه فعال می‌شود.',
                style: TextStyle(height: 1.8),
              ),
              const SizedBox(height: 10),
              const Align(
                alignment: Alignment.centerRight,
                child: RaqtivaGoldBadge(
                  'در حال آماده‌سازی',
                  icon: Icons.construction_rounded,
                ),
              ),
            ],
          ),
        ),
      ),
    ];

    Widget tile(int section, IconData icon, String title, String subtitle) =>
          _RaqtivaHomeTile(
            icon: icon,
            title: title,
            subtitle: subtitle,
            onTap: () => setState(() {
              final navigation = raqtivaHomeTileNavigation(section);
              accountPage = navigation.accountPage;
              selectedHomeSection = navigation.selectedHomeSection;
            }),
          );
      if (selectedHomeSection != null)
        return [cards[raqtivaHomeSectionCardIndex(selectedHomeSection!)]];
      return [
        RaqtivaShowcaseCarousel(slides: showcaseSlides, exams: exams),
        if (showcaseSlides.isNotEmpty) const SizedBox(height: 14),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 13,
          childAspectRatio: 1.08,
          children: [
            tile(
              0,
              Icons.school_rounded,
              'آزمون‌های منتشرشده',
              exams.isEmpty
                  ? 'فعلاً آزمونی منتشر نشده است.'
                  : '${exams.length} آزمون در دسترس',
            ),
            _RaqtivaHomeTile(
              icon: Icons.sports_esports_rounded,
              title: 'سرگرمی و چالش',
              subtitle: 'بازی‌های مهارتی؛ از جمله سودوکو مالیاتی',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => RaqtivaGamesPage(
                    accountId: accountId,
                    fetchTaxAuditProgress: () => api.request('auth/games/tax-audit-progress/'),
                    saveTaxAuditProgress: (revision, payload) => api.requestPut(
                      'auth/games/tax-audit-progress/',
                      {'revision': revision, 'payload': payload},
                    ),
                    loadQuestions: () => api.request('questions/games/quiz/?limit=10'),
                    submitAnswer: (questionId, optionId) => api.requestPost(
                      'questions/games/quiz/$questionId/answer/',
                      {'option_id': optionId},
                    ),
                  ),
                ),
              ),
            ),
            tile(
              2,
              Icons.bar_chart_rounded,
              'جدول برترین‌ها',
              board.isEmpty
                  ? 'هنوز رتبه‌ای برای نمایش نیست.'
                  : 'ملی، استانی، شهری و آخرین آزمون شبانه',
            ),
            tile(
              3,
              Icons.insights_rounded,
              'عملکرد من',
              results.isEmpty
                  ? 'آمار و پیشرفت شخصی شما'
                  : '${results.length} نتیجه و گزارش عملکرد',
            ),
            _RaqtivaHomeTile(
              icon: Icons.school_rounded,
              title: 'آکادمی',
              subtitle: 'محتوای آموزشی و آزمایشگاه تحلیل اختصاصی',
              onTap: () => setState(() {
                accountPage = 5;
                selectedHomeSection = null;
              }),
            ),
            _RaqtivaHomeTile(
              icon: Icons.person_outline_rounded,
              title: 'حساب کاربری',
              subtitle: 'اطلاعات و تنظیمات حساب',
              onTap: () => setState(() {
                accountPage = 1;
                selectedHomeSection = null;
              }),
            ),
          ],
        ),
      ];
  }

  String _status(dynamic status) => switch (status) {
        'pending' => 'در انتظار',
        'approved' => 'پذیرفته',
        'rejected' => 'ردشده',
        _ => 'نامشخص',
      };
}

class _RaqtivaPerformanceMetric extends StatelessWidget {
  const _RaqtivaPerformanceMetric(
      {required this.label, required this.value, required this.icon});
  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
        width: 145,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        decoration: BoxDecoration(
          color: const Color(0xFF172B46),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0x55D2B477)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: RaqtivaColors.gold, size: 21),
            const SizedBox(height: 8),
            Text(value,
                style: const TextStyle(
                    color: RaqtivaColors.goldLight,
                    fontSize: 19,
                    fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            Text(label,
                style:
                    const TextStyle(color: RaqtivaColors.muted, fontSize: 10)),
          ],
        ),
      );
}

class DesignerClubPage extends StatefulWidget {
  const DesignerClubPage({super.key, required this.api});
  final LeagueApi api;
  @override
  State<DesignerClubPage> createState() => _DesignerClubPageState();
}

class _DesignerClubPageState extends State<DesignerClubPage> {
  final formKey = GlobalKey<FormState>();
  final prompt = TextEditingController(),
      explanation = TextEditingController(),
      source = TextEditingController(),
      validFrom = TextEditingController(),
      validUntil = TextEditingController();
  final options = List.generate(4, (_) => TextEditingController());
  final labels = const {
    'direct_tax': 'مالیات‌های مستقیم',
    'vat': 'مالیات بر ارزش افزوده',
    'taxpayer_system': 'سامانه مؤدیان',
    'disputes': 'دادرسی مالیاتی',
    'audit': 'حسابرسی مالیاتی',
    'other_laws': 'سایر قوانین'
  };
  final difficulties = const {
    'hard': 'سخت',
    'very_hard': 'خیلی سخت',
    'specialist': 'تخصصی'
  };
  List<dynamic> questions = [], revisions = [];
  String subject = 'direct_tax', difficulty = 'hard';
  String? editingId, status, feedback, error;
  int correct = 0;
  bool loading = true, saving = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    prompt.dispose();
    explanation.dispose();
    source.dispose();
    validFrom.dispose();
    validUntil.dispose();
    for (final c in options) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final d = await widget.api.request('questions/designer/');
      if (mounted) setState(() => questions = List<dynamic>.from(d));
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void reset() {
    editingId = null;
    status = null;
    feedback = null;
    subject = 'direct_tax';
    difficulty = 'hard';
    correct = 0;
    prompt.clear();
    explanation.clear();
    source.clear();
    validFrom.clear();
    validUntil.clear();
    for (final c in options) {
      c.clear();
    }
    revisions = [];
  }

  Future<void> open(Map<String, dynamic> q) async {
    setState(() {
      editingId = q['id'].toString();
      status = q['status']?.toString();
      feedback = q['review_feedback']?.toString();
      subject = q['subject'] ?? 'direct_tax';
      difficulty = q['difficulty'] ?? 'hard';
      prompt.text = q['prompt'] ?? '';
      explanation.text = q['explanation'] ?? '';
      source.text = q['source_reference'] ?? '';
      validFrom.text = RaqtivaDate.format(q['valid_from']);
      validUntil.text = RaqtivaDate.format(q['valid_until']);
      correct = 0;
      final list = List<dynamic>.from(q['options'] ?? []);
      for (var i = 0; i < 4; i++) {
        final o =
            list.firstWhere((v) => v['position'] == i + 1, orElse: () => {});
        options[i].text = o['text']?.toString() ?? '';
        if (o['is_correct'] == true) correct = i;
      }
    });
    try {
      final d = await widget.api
          .request('questions/designer/${editingId}/revisions/');
      if (mounted) setState(() => revisions = List<dynamic>.from(d));
    } catch (_) {}
  }

  Map<String, dynamic> payload() => {
        'subject': subject,
        'difficulty': difficulty,
        'prompt': prompt.text.trim(),
        'explanation': explanation.text.trim(),
        'source_reference': source.text.trim(),
        'valid_from': RaqtivaDate.toGregorianIso(validFrom.text),
        'valid_until': RaqtivaDate.toGregorianIso(validUntil.text),
        'options': List.generate(
            4,
            (i) => {
                  'position': i + 1,
                  'text': options[i].text.trim(),
                  'is_correct': i == correct
                }),
      };
  Future<void> save() async {
    for (final entry in [validFrom, validUntil]) {
      if (entry.text.trim().isNotEmpty && RaqtivaDate.toGregorianIso(entry.text) == null) {
        setState(() => error = 'تاریخ را به‌صورت شمسی و با قالب سال/ماه/روز معتبر وارد کنید.');
        return;
      }
    }
    if (!formKey.currentState!.validate()) return;
    setState(() => saving = true);
    try {
      if (editingId == null) {
        await widget.api.requestPost('questions/designer/', payload());
      } else {
        await widget.api
            .requestPatch('questions/designer/${editingId}/', payload());
      }
      setState(reset);
      await load();
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> submit() async {
    if (editingId == null) return;
    setState(() => saving = true);
    try {
      await widget.api
          .requestPost('questions/designer/${editingId}/submit/', {});
      setState(reset);
      await load();
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  String statusText(String? v) => switch (v) {
        'draft' => 'پیش‌نویس',
        'pending_review' => 'در انتظار داوری',
        'approved' => 'تأیید داور؛ منتظر تأیید مالک',
        'rejected' => 'نیازمند اصلاح',
        'published' => 'منتشرشده با تأیید مالک',
        _ => 'نامشخص'
      };
  Widget field(String label, TextEditingController c, {int lines = 1}) =>
      Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: TextFormField(
              controller: c,
              minLines: lines,
              maxLines: lines,
              decoration: InputDecoration(labelText: label),
              validator: (v) => (v == null || v.trim().isEmpty)
                  ? 'این فیلد الزامی است.'
                  : null));
  @override
  Widget build(BuildContext context) {
    if (editingId != null || (!loading && questions.isEmpty)) return editor();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Card(
          child: Padding(
              padding: EdgeInsets.all(16),
              child: Column(children: [
                Icon(Icons.edit_note_rounded,
                    size: 42, color: RaqtivaColors.gold),
                SizedBox(height: 8),
                Text('باشگاه طراحان سؤال',
                    style:
                        TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                SizedBox(height: 6),
                Text(
                    'هر پیشنهاد ابتدا پیش‌نویس است؛ پس از داوری تخصصی، انتشار فقط با تأیید نهایی مالک انجام می‌شود.',
                    textAlign: TextAlign.center),
              ]))),
      if (error != null)
        Text(error!, style: const TextStyle(color: Colors.orangeAccent)),
      FilledButton.icon(
          onPressed: () => setState(reset),
          icon: const Icon(Icons.add),
          label: const Text('ثبت سؤال جدید')),
      if (loading) const Center(child: CircularProgressIndicator()),
      if (!loading && questions.isEmpty)
        const Text('هنوز سؤالی ثبت نکرده‌اید.'),
      for (final q in questions)
        Card(
            child: ListTile(
                title: Text((q['prompt'] ?? 'سؤال').toString(),
                    maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: Text(
                    '${labels[q['subject']] ?? q['subject']} · ${statusText(q['status']?.toString())}'),
                trailing: const Icon(Icons.chevron_left),
                onTap: () => open(Map<String, dynamic>.from(q)))),
    ]);
  }

  Widget editor() {
    final editable =
        status == null || status == 'draft' || status == 'rejected';
    return Form(
        key: formKey,
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            IconButton(
                onPressed: () {
                  setState(reset);
                  load();
                },
                icon: const Icon(Icons.arrow_back)),
            const Text('طراحی و پیگیری سؤال',
                style: TextStyle(fontWeight: FontWeight.w900))
          ]),
          if (status != null)
            Card(
                child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('وضعیت: ${statusText(status)}'),
                          if (feedback?.isNotEmpty == true)
                            Text('نظر داور: ${feedback!}'),
                        ]))),
          if (editable) ...[
            DropdownButtonFormField<String>(
                value: subject,
                decoration: const InputDecoration(labelText: 'موضوع'),
                items: labels.entries
                    .map((e) =>
                        DropdownMenuItem(value: e.key, child: Text(e.value)))
                    .toList(),
                onChanged: (v) => setState(() => subject = v ?? subject)),
            DropdownButtonFormField<String>(
                value: difficulty,
                decoration: const InputDecoration(labelText: 'سطح دشواری'),
                items: difficulties.entries
                    .map((e) =>
                        DropdownMenuItem(value: e.key, child: Text(e.value)))
                    .toList(),
                onChanged: (v) => setState(() => difficulty = v ?? difficulty)),
            const SizedBox(height: 10),
            field('متن کامل سؤال', prompt, lines: 4),
            for (var i = 0; i < 4; i++)
              Row(children: [
                Expanded(child: field('گزینه ${i + 1}', options[i])),
                Radio<int>(
                    value: i,
                    groupValue: correct,
                    onChanged: (v) => setState(() => correct = v ?? 0)),
                const Text('صحیح')
              ]),
            field('پاسخ تشریحی', explanation, lines: 4),
            field('مستند قانونی دقیق', source, lines: 2),
            TextFormField(
                controller: validFrom,
                decoration: const InputDecoration(
                    labelText: 'اعتبار از تاریخ (شمسی؛ سال/ماه/روز)')),
            TextFormField(
                controller: validUntil,
                decoration: const InputDecoration(
                    labelText: 'اعتبار تا تاریخ (شمسی؛ سال/ماه/روز)')),
            const Text(
                'یادداشت تله‌شناسی و نکات اختصاصی در فرم عمومی ثبت نمی‌شود.',
                style: TextStyle(fontSize: 11, color: RaqtivaColors.muted)),
            FilledButton.icon(
                onPressed: saving ? null : save,
                icon: const Icon(Icons.save),
                label: Text(saving ? 'در حال ذخیره…' : 'ذخیره پیش‌نویس')),
            if (editingId != null)
              OutlinedButton.icon(
                  onPressed: saving ? null : submit,
                  icon: const Icon(Icons.send),
                  label: const Text('ارسال برای داوری')),
          ] else ...[
            Text(prompt.text),
            for (var i = 0; i < 4; i++)
              ListTile(
                  title: Text(options[i].text),
                  trailing: i == correct
                      ? const Icon(Icons.check_circle, color: Colors.green)
                      : null),
            Text('پاسخ تشریحی: ${explanation.text}'),
            Text('منبع: ${source.text}'),
          ],
          if (revisions.isNotEmpty)
            ExpansionTile(title: const Text('تاریخچه نسخه‌ها'), children: [
              for (final v in revisions)
                ListTile(
                    title: Text('نسخه ${v['version']}'),
                    subtitle: Text(RaqtivaDate.format(v['created_at'], withTime: true)))
            ]),
          if (error != null)
            Text(error!, style: const TextStyle(color: Colors.orangeAccent)),
        ]));
  }
}


class PremiumAnalyticsLabPanel extends StatefulWidget {
  const PremiumAnalyticsLabPanel({
    super.key,
    required this.api,
    required this.onOpenSubscription,
  });

  final LeagueApi api;
  final VoidCallback onOpenSubscription;

  @override
  State<PremiumAnalyticsLabPanel> createState() =>
      _PremiumAnalyticsLabPanelState();
}

class _PremiumAnalyticsLabPanelState extends State<PremiumAnalyticsLabPanel> {
  Map<String, dynamic>? report;
  bool loading = true;
  bool subscriberRequired = false;
  String? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      loading = true;
      error = null;
      subscriberRequired = false;
    });
    try {
      final response = await widget.api.request('exams/analytics/lab/');
      if (response is! Map) {
        throw Exception('ساختار گزارش تحلیل معتبر نیست.');
      }
      if (!mounted) return;
      setState(() => report = Map<String, dynamic>.from(response));
    } catch (e) {
      if (!mounted) return;
      if (e is ApiException && e.statusCode == 403) {
        setState(() {
          subscriberRequired = true;
          report = null;
        });
      } else {
        setState(() => error = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Widget _metric(String label, String value, IconData icon) {
    return Container(
      width: 145,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF17263D),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0x55C6A96A)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: const Color(0xFFE4C98F), size: 19),
          const SizedBox(height: 7),
          Text(value, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
          const SizedBox(height: 3),
          Text(label, style: const TextStyle(fontSize: 11, color: Colors.white70)),
        ],
      ),
    );
  }

  String _duration(dynamic value) {
    final seconds = int.tryParse(value?.toString() ?? '');
    if (seconds == null) return 'ثبت نشده';
    if (seconds < 60) return '$seconds ثانیه';
    return '${seconds ~/ 60} دقیقه و ${seconds % 60} ثانیه';
  }

  String _subjectTitle(dynamic value) {
    const names = <String, String>{
      'direct_tax': 'مالیات‌های مستقیم', 'vat': 'مالیات بر ارزش افزوده',
      'indirect_tax': 'مالیات‌های غیرمستقیم', 'taxpayer_system': 'سامانه مؤدیان',
      'disputes': 'دادرسی و اختلافات مالیاتی', 'audit': 'حسابرسی مالیاتی',
      'other_laws': 'سایر قوانین و مقررات مالیاتی', 'unknown': 'موضوع نامشخص',
    };
    final key = (value ?? '').toString().trim();
    return names[key] ?? 'سایر مباحث مالیاتی';
  }

  String _examTitle(dynamic value) {
    final title = (value ?? '').toString().trim();
    if (title.isEmpty || RegExp(r'[A-Za-z]').hasMatch(title)) return 'آزمون برگزارشده';
    return title;
  }

  String _timingComparison(dynamic value) {
    switch (value?.toString()) {
      case 'above_personal_average': return 'برای پاسخ به این مبحث، نسبت به میانگین خودتان زمان بیشتری صرف کرده‌اید';
      case 'below_personal_average': return 'برای پاسخ به این مبحث، نسبت به میانگین خودتان زمان کمتری صرف کرده‌اید';
      case 'near_personal_average': return 'زمان پاسخ‌گویی شما نزدیک به میانگین خودتان است';
      default: return 'برای مقایسه، هنوز پاسخ زمان‌دار کافی ثبت نشده است';
    }
  }

  String _responseStatus(dynamic value) {
    switch (value?.toString()) {
      case 'correct': return 'پاسخ شما درست بوده است';
      case 'incorrect': return 'پاسخ شما نادرست بوده است';
      default: return 'برای این سؤال پاسخی ثبت نکرده‌اید';
    }
  }

  String _confidenceTitle(dynamic value) {
    switch (int.tryParse(value?.toString() ?? '')) {
      case 1: return 'اطمینان بسیار کم';
      case 2: return 'اطمینان کم';
      case 3: return 'اطمینان متوسط';
      case 4: return 'اطمینان زیاد';
      case 5: return 'اطمینان بسیار زیاد';
      default: return 'میزان اطمینان ثبت نشده';
    }
  }

  Widget _learningBlock(String title, dynamic value) {
    final content = (value ?? '').toString().trim();
    if (content.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w800, color: RaqtivaColors.goldLight)),
          const SizedBox(height: 3),
          Text(content, style: const TextStyle(fontSize: 12, height: 1.8, color: Colors.white70)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final metrics = report?['metrics'] is Map
        ? Map<String, dynamic>.from(report!['metrics'] as Map)
        : <String, dynamic>{};
    final heatmap = report?['subject_heatmap'] is List
        ? List<dynamic>.from(report!['subject_heatmap'] as List)
        : <dynamic>[];
    final trend = report?['trend'] is List
        ? List<dynamic>.from(report!['trend'] as List)
        : <dynamic>[];
    final questionInsights = report?['question_insights'] is List
        ? List<dynamic>.from(report!['question_insights'] as List)
        : <dynamic>[];
    final confidence = report?['confidence_calibration'] is Map
        ? Map<String, dynamic>.from(report!['confidence_calibration'] as Map)
        : <String, dynamic>{};
    final limitations = report?['limitations'] is List
        ? List<dynamic>.from(report!['limitations'] as List)
        : <dynamic>[];
    final confidenceInsights = report?['confidence_insights'] is Map
        ? Map<String, dynamic>.from(report!['confidence_insights'] as Map)
        : <String, dynamic>{};
    final topicDiagnosis = report?['topic_diagnosis'] is Map
        ? Map<String, dynamic>.from(report!['topic_diagnosis'] as Map)
        : <String, dynamic>{};
    final strengths = topicDiagnosis['strengths'] is List
        ? List<dynamic>.from(topicDiagnosis['strengths'] as List)
        : <dynamic>[];
    final weaknesses = topicDiagnosis['weaknesses'] is List
        ? List<dynamic>.from(topicDiagnosis['weaknesses'] as List)
        : <dynamic>[];
    final roadmap = report?['personal_roadmap'] is Map &&
            report!['personal_roadmap']['items'] is List
        ? List<dynamic>.from(report!['personal_roadmap']['items'] as List)
        : <dynamic>[];
    final readiness = report?['readiness_forecast'] is Map
        ? Map<String, dynamic>.from(report!['readiness_forecast'] as Map)
        : <String, dynamic>{};

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(17),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.analytics_rounded, color: RaqtivaColors.gold),
                const SizedBox(width: 9),
                const Expanded(
                  child: Text('آزمایشگاه تحلیل اختصاصی',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                ),
                IconButton(
                  onPressed: loading ? null : _load,
                  tooltip: 'به‌روزرسانی گزارش',
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ],
            ),
            const Text(
              'تمام ابزارهای تحلیل عملکرد برای همه کاربران رایگان است و در امتیاز یا رتبه رسمی لیگ اثری ندارد.',
              style: TextStyle(fontSize: 11, color: RaqtivaColors.muted, height: 1.7),
            ),
            const SizedBox(height: 12),
            if (loading)
              const Center(child: Padding(
                padding: EdgeInsets.all(14),
                child: CircularProgressIndicator(),
              ))
            else if (subscriberRequired) ...[
              const Icon(Icons.info_outline_rounded, color: RaqtivaColors.gold, size: 32),
              const SizedBox(height: 8),
              const Text(
                'گزارش تحلیل در حال حاضر در دسترس نیست. لطفاً دوباره تلاش کنید.',
                textAlign: TextAlign.center,
                style: TextStyle(height: 1.8),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('تلاش دوباره'),
              ),
            ] else if (error != null) ...[
              Text(error!, style: const TextStyle(color: Colors.orangeAccent, height: 1.7)),
              OutlinedButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh),
                label: const Text('تلاش دوباره'),
              ),
            ] else if (report != null) ...[
              Text(
                'تعداد آزمون‌های بررسی‌شده: ${report!['sample_size'] ?? 0} · ${report!['data_sufficiency'] == 'usable' ? 'تعداد داده برای بررسی اولیه مناسب است' : report!['data_sufficiency'] == 'limited' ? 'تعداد آزمون‌ها کم است؛ نتیجه‌ها موقت‌اند' : 'هنوز آزمون کافی برای نتیجه‌گیری وجود ندارد'}',
                style: const TextStyle(color: RaqtivaColors.goldLight, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 9,
                runSpacing: 9,
                children: [
                  _metric('دقت پاسخ‌گویی', metrics['accuracy_percent'] == null ? '—' : '${metrics['accuracy_percent']}٪', Icons.track_changes_rounded),
                  _metric('پاسخ صحیح', '${metrics['correct'] ?? 0}', Icons.check_circle_outline_rounded),
                  _metric('پاسخ غلط', '${metrics['wrong'] ?? 0}', Icons.highlight_off_rounded),
                  _metric('بدون پاسخ', '${metrics['blank'] ?? 0}', Icons.remove_circle_outline_rounded),
                  _metric('میانگین زمان سؤال', _duration(metrics['average_question_time_seconds']), Icons.timer_outlined),
                  _metric('میانگین زمان آزمون', _duration(metrics['average_attempt_duration_seconds']), Icons.hourglass_bottom_rounded),
                ],
              ),
              const SizedBox(height: 16),
              const Text('بررسی عملکرد در هر مبحث', style: TextStyle(fontWeight: FontWeight.w900)),
              const Text('در این بخش می‌بینید از هر مبحث چند پاسخ درست، غلط یا بدون پاسخ داشته‌اید. درصد دقت فقط از پاسخ‌هایی محاسبه می‌شود که برای آن‌ها گزینه‌ای انتخاب کرده‌اید؛ بنابراین تعداد پاسخ‌ها را هم کنار درصد بررسی کنید.', style: TextStyle(fontSize: 11, color: RaqtivaColors.muted, height: 1.8)),
              if (heatmap.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 9),
                  child: Text('برای تحلیل موضوعی هنوز پاسخ ثبت‌شده کافی وجود ندارد.'),
                ),
              for (final raw in heatmap)
                if (raw is Map)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(child: Text(_subjectTitle(raw['subject']))),
                            Text(raw['accuracy_percent'] == null ? 'بدون داده' : '${raw['accuracy_percent']}٪'),
                          ],
                        ),
                        const SizedBox(height: 5),
                        LinearProgressIndicator(
                          value: raw['accuracy_percent'] == null
                              ? 0
                              : (num.tryParse(raw['accuracy_percent'].toString()) ?? 0).clamp(0, 100) / 100,
                          minHeight: 7,
                          backgroundColor: Colors.white12,
                          valueColor: const AlwaysStoppedAnimation<Color>(RaqtivaColors.gold),
                        ),
                        Text(
                          'صحیح: ${raw['correct'] ?? 0} · غلط: ${raw['wrong'] ?? 0} · نزده: ${raw['blank'] ?? 0}',
                          style: const TextStyle(fontSize: 10, color: Colors.white60),
                        ),
                        Text(
                          'میانگین زمان پاسخ: ${raw['average_time_seconds'] ?? '—'} ثانیه · سؤال دارای داده زمانی: ${raw['timed_question_count'] ?? 0}',
                          style: const TextStyle(fontSize: 10, color: Colors.white54),
                        ),
                        if (raw['personal_timing_comparison'] is Map)
                          Text(
                            'مقایسه زمان پاسخ با میانگین خودتان: ${_timingComparison(raw['personal_timing_comparison']['status'])}'
                            '${raw['personal_timing_comparison']['difference_percent'] == null ? '' : ' · ${raw['personal_timing_comparison']['difference_percent']}٪ اختلاف'}',
                            style: const TextStyle(fontSize: 10, color: Colors.white54),
                          ),
                      ],
                    ),
                  ),
              const Divider(height: 25),
              const Text('شناخت بخش‌های مسلط و نیازمند تمرین', style: TextStyle(fontWeight: FontWeight.w900)),
              const Text('این نتیجه‌گیری بر پایه درصد پاسخ‌های درست شماست، نه حدس درباره علت اشتباه. برای هر مبحث دست‌کم سه پاسخ بررسی‌شده لازم است. پایین بودن دقت به‌تنهایی نشان نمی‌دهد اشتباه از بی‌دقتی، محاسبه یا برداشت نادرست قانون بوده است.', style: TextStyle(fontSize: 11, color: RaqtivaColors.muted, height: 1.8)),
              if (strengths.isEmpty && weaknesses.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text('برای تشخیص قابل اتکا، حداقل سه پاسخ ثبت‌شده در هر مبحث لازم است.'),
                ),
              for (final raw in strengths)
                if (raw is Map)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.verified_rounded, color: RaqtivaColors.gold),
                    title: Text('نقطه قوت: ${_subjectTitle(raw['subject'])}'),
                    subtitle: Text('دقت مشاهده‌شده: ${raw['accuracy_percent']}٪ · ${raw['answered']} پاسخ'),
                  ),
              for (final raw in weaknesses)
                if (raw is Map)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.flag_rounded, color: Colors.orangeAccent),
                    title: Text('نیازمند تمرین بیشتر: ${_subjectTitle(raw['subject'])}'),
                    subtitle: Text('دقت مشاهده‌شده: ${raw['accuracy_percent']}٪ · ${raw['answered']} پاسخ'),
                  ),
              if (roadmap.isNotEmpty) ...[
                const SizedBox(height: 8),
                const Text('برنامه پیشنهادی برای جبران ضعف‌ها', style: TextStyle(fontWeight: FontWeight.w900)),
                const Text('پیشنهادهای زیر از مباحثی انتخاب شده‌اند که دقت پاسخ‌گویی شما در آن‌ها پایین‌تر بوده است. ابتدا منبع معتبر همان مبحث را بخوانید، سپس تمرین هدفمند انجام دهید و با چند سؤال تازه میزان پیشرفت را بسنجید.', style: TextStyle(fontSize: 11, color: RaqtivaColors.muted, height: 1.8)),
                for (final raw in roadmap)
                  if (raw is Map)
                    Padding(
                      padding: const EdgeInsets.only(top: 7),
                      child: Text(
                        '• ${_subjectTitle(raw['subject'])}: ${raw['recommendation']}',
                        style: const TextStyle(fontSize: 11, height: 1.7),
                      ),
                    ),
              ],
              const Divider(height: 25),
              const Text('بررسی آموزشی تک‌تک سؤال‌ها', style: TextStyle(fontWeight: FontWeight.w900)),
              const Text('در این بخش، پاسخ انتخابی شما با پاسخ درست مقایسه می‌شود. سپس توضیح پاسخ، تله پنهان در صورت سؤال، دلیل درستی یا نادرستی هر گزینه و روش بهتر حل نمایش داده می‌شود. این تحلیل فقط زمانی کامل است که محتوای اختصاصی همان سؤال بررسی و تأیید شده باشد.', style: TextStyle(fontSize: 11, color: RaqtivaColors.muted, height: 1.8)),
              if (questionInsights.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 9),
                  child: Text('هنوز سؤال نهایی‌شده‌ای برای بررسی آموزشی ثبت نشده است.'),
                ),
              for (final raw in questionInsights)
                if (raw is Map)
                  Card(
                    margin: const EdgeInsets.only(top: 9),
                    color: const Color(0xFF17263D),
                    child: ExpansionTile(
                      tilePadding: const EdgeInsets.symmetric(horizontal: 12),
                      childrenPadding: const EdgeInsets.fromLTRB(13, 0, 13, 14),
                      title: Text('سؤال ${raw['position'] ?? ''} · ${_subjectTitle(raw['subject'])}', style: const TextStyle(fontWeight: FontWeight.w800)),
                      subtitle: Text('${_examTitle(raw['exam_title'])} · ${_responseStatus(raw['response_status'])}', style: const TextStyle(fontSize: 10, color: Colors.white60)),
                      children: [
                        _learningBlock('صورت سؤال', raw['prompt']),
                        _learningBlock('پاسخی که شما انتخاب کردید', raw['selected_option_text'] ?? 'بدون پاسخ'),
                        _learningBlock('پاسخ درست', raw['correct_option_text'] ?? 'پاسخ درست در نسخه ثبت‌شده موجود نیست'),
                        _learningBlock('توضیح پاسخ', raw['explanation']),
                        _learningBlock('زمان ثبت‌شده برای پاسخ', raw['time_spent_seconds'] == null ? 'زمانی ثبت نشده است' : _duration(raw['time_spent_seconds'])),
                        _learningBlock('میزان اطمینان شما هنگام پاسخ', _confidenceTitle(raw['confidence_level'])),
                        if (raw['premium_analysis_available'] == true && raw['premium_analysis'] is Map) ...[
                          _learningBlock('تله پنهان سؤال و دلیل گمراه‌کننده بودن آن', raw['premium_analysis']['trap_analysis']),
                          _learningBlock('روش درست برخورد با این تله', raw['premium_analysis']['solving_technique']),
                          _learningBlock('تحلیل کلی چهار گزینه', raw['premium_analysis']['option_analysis']),
                          _learningBlock('نکته‌های کلیدی که باید به خاطر بسپارید', raw['premium_analysis']['golden_points']),
                          _learningBlock('روش سریع‌تر و کم‌خطاتر حل', raw['premium_analysis']['fast_solution']),
                          _learningBlock('تمرین مشابه برای سنجش یادگیری', raw['premium_analysis']['similar_exercise']),
                          _learningBlock('جمع‌بندی آموزشی', raw['premium_analysis']['learning_summary']),
                          const Padding(
                            padding: EdgeInsets.only(top: 12),
                            child: Text('بررسی جداگانه هر گزینه', style: TextStyle(fontWeight: FontWeight.w900)),
                          ),
                          for (final option in (raw['options'] is List ? raw['options'] as List : const []))
                            if (option is Map)
                              _learningBlock(
                                '${option['is_correct'] == true ? 'گزینه درست' : 'گزینه نادرست'}: ${option['text'] ?? ''}',
                                option['analysis'] ?? 'برای این گزینه توضیح جداگانه‌ای ثبت نشده است',
                              ),
                        ] else ...[
                          _learningBlock('وضعیت تحلیل تخصصی', 'تحلیل اختصاصی تله‌ها و روش حل این سؤال هنوز تکمیل و تأیید نشده است؛ بنابراین برای این سؤال توضیح ساختگی نمایش داده نمی‌شود.'),
                        ],
                        _learningBlock('منبع و مستند پاسخ', raw['source_reference']),
                      ],
                    ),
                  ),
              const Divider(height: 25),
              const Text('روند نتیجه‌های آزمون شما', style: TextStyle(fontWeight: FontWeight.w900)),
              const Text('این فهرست نشان می‌دهد دقت، امتیاز و زمان شما در آزمون‌های ثبت‌شده چگونه تغییر کرده است. بهتر شدن زمان فقط زمانی نشانه پیشرفت است که دقت پاسخ‌ها نیز حفظ یا بیشتر شده باشد.', style: TextStyle(fontSize: 11, color: RaqtivaColors.muted, height: 1.8)),
              if (trend.isEmpty) const Text('هنوز روندی برای نمایش وجود ندارد.'),
              for (final raw in trend.reversed)
                if (raw is Map)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(_examTitle(raw['exam_title'])),
                    subtitle: Text('دقت: ${raw['accuracy_percent'] ?? '—'}٪ · زمان: ${_duration(raw['duration_seconds'])}'),
                    trailing: Text('${raw['score'] ?? 0} امتیاز',
                        style: const TextStyle(color: RaqtivaColors.goldLight, fontWeight: FontWeight.bold)),
                  ),
              const Divider(height: 25),
              const Text('بررسی میزان اطمینان به پاسخ‌ها', style: TextStyle(fontWeight: FontWeight.w900)),
              const Text('در هر سؤال می‌توانید میزان اطمینان خود را ثبت کنید. این بخش نشان می‌دهد پاسخ‌هایی که با اطمینان بیشتری انتخاب کرده‌اید چند بار درست یا غلط بوده‌اند. اگر هنگام آزمون میزان اطمینان را ثبت نکرده باشید، برای آن سؤال داده‌ای وجود ندارد.',
                  style: TextStyle(fontSize: 11, color: RaqtivaColors.muted, height: 1.6)),
              for (var level = 1; level <= 5; level++)
                Builder(builder: (context) {
                  final row = confidence['$level'] is Map
                      ? Map<String, dynamic>.from(confidence['$level'] as Map)
                      : <String, dynamic>{};
                  return ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(_confidenceTitle(level)),
                    subtitle: Text('پاسخ درست: ${row['correct'] ?? 0} · پاسخ نادرست: ${row['wrong'] ?? 0} · دقت: ${row['accuracy_percent'] ?? 'ثبت نشده'}٪'),
                    trailing: Text('${row['total'] ?? 0} پاسخ'),
                  );
                }),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'پاسخ غلط با اطمینان زیاد: ${confidenceInsights['high_confidence_wrong'] ?? 0} · پاسخ صحیح با اطمینان کم: ${confidenceInsights['low_confidence_correct'] ?? 0}',
                  style: const TextStyle(fontSize: 11, color: RaqtivaColors.goldLight, height: 1.7),
                ),
              ),
              const Divider(height: 25),
              const Text('ارزیابی آمادگی برای آزمون بعدی', style: TextStyle(fontWeight: FontWeight.w900)),
              Text(
                readiness['status'] == 'not_available'
                    ? (readiness['reason'] ?? 'پیش‌بینی تا زمان اعتبارسنجی مدل ارائه نمی‌شود.').toString()
                    : 'وضعیت پیش‌بینی در دسترس نیست.',
                style: const TextStyle(fontSize: 11, color: RaqtivaColors.muted, height: 1.7),
              ),
              const Divider(height: 25),
              const Text('نکته‌های مهم درباره دقت این گزارش', style: TextStyle(fontWeight: FontWeight.w900)),
              const Text('این گزارش فقط داده‌هایی را نشان می‌دهد که واقعاً از آزمون‌های شما ثبت شده‌اند. موارد زیر را هنگام برداشت از نتیجه‌ها در نظر بگیرید:', style: TextStyle(fontSize: 11, color: RaqtivaColors.muted, height: 1.8)),
              for (final item in limitations)
                Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Text('• ${item.toString()}', style: const TextStyle(fontSize: 11, height: 1.7, color: Colors.white70)),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

Widget raqtivaExamCompletionView({
  required Map<String, dynamic> result,
  required VoidCallback onReturnHome,
}) {
  return ListView(
    padding: const EdgeInsets.all(20),
    children: [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(Icons.emoji_events_rounded,
                  color: Color(0xFFE4C98F), size: 52),
              const SizedBox(height: 12),
              const Text(
                'آزمون با موفقیت پایان یافت',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 18),
              Text('امتیاز: ${result['score'] ?? 0}'),
              Text('پاسخ صحیح: ${result['correct_count'] ?? 0}'),
              Text('پاسخ غلط: ${result['wrong_count'] ?? 0}'),
              Text('بدون پاسخ: ${result['blank_count'] ?? 0}'),
              const SizedBox(height: 22),
              FilledButton.icon(
                onPressed: onReturnHome,
                icon: const Icon(Icons.home_rounded),
                label: const Text('بازگشت به صفحه خانه'),
              ),
            ],
          ),
        ),
      ),
    ],
  );
}

class ExamTakingPage extends StatefulWidget {
  const ExamTakingPage(
      {super.key,
      required this.api,
      required this.attempt,
      required this.examTitle});
  final LeagueApi api;
  final Map<String, dynamic> attempt;
  final String examTitle;

  @override
  State<ExamTakingPage> createState() => _ExamTakingPageState();
}

class _ExamTakingPageState extends State<ExamTakingPage> with WidgetsBindingObserver {
  late final List<dynamic> questions;
  final Map<int, int> selected = {};
  final Map<int, int> pendingAnswers = {};
  final Map<int, int> pendingQuestionTimes = {};
  final Map<int, int> pendingConfidence = {};
  final Map<int, DateTime> questionOpenedAt = {};
  final Map<int, int> questionElapsedSeconds = {};
  final Map<int, int> confidenceByQuestion = {};
  Timer? ticker;
  late DateTime deadline;
  Duration remaining = Duration.zero;
  int currentIndex = 0;
  bool busy = false;
  // Network synchronization is deliberately independent from answer-entry
  // busy state so a slow server never blocks the participant from continuing.
  bool syncingPending = false;
  bool restoringPending = true;
  bool pendingRestoreFailed = false;
  bool restoreRetryInProgress = false;
  bool localJournalWriteFailed = false;
  bool localPersistRetryInProgress = false;
  DateTime? nextLocalPersistAttemptAt;
  DateTime? nextRestoreAttemptAt;
  bool finished = false;
  bool deadlineReached = false;
  bool calculatingResult = false;
  bool finalizationStarted = false;
  bool exitConfirmationOpen = false;
  Duration serverClockOffset = Duration.zero;
  DateTime? nextSyncAttemptAt;
  int syncRetryCount = 0;
  Map<String, dynamic>? finalResult;
  String? error;
  // Serialize secure-storage writes so a background acknowledgement cannot
  // overwrite a newer answer journal written while the request was in flight.
  Future<void> _pendingStorageWrite = Future<void>.value();
  bool lifecycleCheckpointInProgress = false;

  bool get isNightExam => widget.attempt['exam_kind'] == 'night';

  bool get hasPendingData =>
      pendingAnswers.isNotEmpty ||
      pendingQuestionTimes.isNotEmpty ||
      pendingConfidence.isNotEmpty;

  Future<void> _writePendingBundleSnapshot({
    required Map<int, int> answers,
    required Map<int, int> times,
    required Map<int, int> confidence,
  }) {
    final answerSnapshot = Map<int, int>.from(answers);
    final timeSnapshot = Map<int, int>.from(times);
    final confidenceSnapshot = Map<int, int>.from(confidence);
    final operation = _pendingStorageWrite.then(
      (_) => widget.api.writePendingAnswerBundle(
        widget.attempt['id'].toString(),
        answers: answerSnapshot,
        times: timeSnapshot,
        confidence: confidenceSnapshot,
      ),
    );
    _pendingStorageWrite = operation.then<void>(
      (_) {},
      onError: (Object _, StackTrace __) {},
    );
    return operation;
  }

  Future<void> _persistPendingBundle() => _writePendingBundleSnapshot(
        answers: pendingAnswers,
        times: pendingQuestionTimes,
        confidence: pendingConfidence,
      );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    questions = List<dynamic>.from(widget.attempt['questions'] ?? []);
    for (final q in questions) {
      final questionId = q['id'] as int;
      if (q['selected_option_id'] != null) {
        selected[questionId] = q['selected_option_id'] as int;
      }
      final savedSeconds = q['time_spent_seconds'];
      if (savedSeconds is num && savedSeconds > 0) {
        questionElapsedSeconds[questionId] = savedSeconds.toInt();
      }
      final savedConfidence = q['confidence_level'];
      if (savedConfidence is num && savedConfidence >= 1 && savedConfidence <= 5) {
        confidenceByQuestion[questionId] = savedConfidence.toInt();
      }
    }
    deadline = DateTime.parse(widget.attempt['deadline_at']).toLocal();
    final serverNowRaw = widget.attempt['server_now'];
    if (serverNowRaw != null) {
      final serverNow = DateTime.parse(serverNowRaw.toString()).toLocal();
      serverClockOffset = serverNow.difference(DateTime.now());
    }
    if (questions.isNotEmpty) {
      questionOpenedAt[questions.first['id'] as int] = DateTime.now();
    }
    _restorePendingAnswers();
    _updateClock();
    ticker = Timer.periodic(const Duration(seconds: 1), (_) => _updateClock());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ticker?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      // Checkpoint locally first, then make a best-effort server sync while
      // the OS is moving the app to the background.
      unawaited(_checkpointForLifecycle());
    } else if (state == AppLifecycleState.resumed) {
      // Timers may not tick while backgrounded; recalculate immediately.
      _updateClock();
      unawaited(_restoreAndSyncAfterResume());
    }
  }

  Future<void> _checkpointForLifecycle() async {
    if (lifecycleCheckpointInProgress || finished || finalizationStarted) return;
    lifecycleCheckpointInProgress = true;
    try {
      if (questions.isNotEmpty) {
        final questionId = questions[currentIndex]['id'] as int;
        final seconds = _consumeQuestionTime(questionId);
        if (seconds > 0) pendingQuestionTimes[questionId] = seconds;
        final optionId = selected[questionId];
        if (optionId != null) pendingAnswers[questionId] = optionId;
        if (confidenceByQuestion[questionId] != null) {
          pendingConfidence[questionId] = confidenceByQuestion[questionId]!;
        }
      }
      await _persistPendingBundle().timeout(const Duration(seconds: 10));
      if (!deadlineReached && !finished) {
        await _syncPendingAnswers(silent: true);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          localJournalWriteFailed = true;
          nextLocalPersistAttemptAt =
              DateTime.now().add(const Duration(seconds: 5));
          error = 'پاسخ‌ها روی گوشی نگهداری شده‌اند؛ همگام‌سازی پس از بازگشت برنامه دوباره انجام می‌شود.';
        });
      }
    } finally {
      lifecycleCheckpointInProgress = false;
    }
  }

  Future<void> _restoreAndSyncAfterResume() async {
    if (finished || finalizationStarted) return;
    await _restorePendingAnswers();
    if (!mounted || finished || finalizationStarted || pendingRestoreFailed) return;
    final now = DateTime.now().add(serverClockOffset);
    final syncGraceEnds = deadline.add(const Duration(seconds: 60));
    if (!deadlineReached || (isNightExam && now.isBefore(syncGraceEnds))) {
      await _syncPendingAnswers(silent: true);
    }
  }

  Future<void> _restorePendingAnswers() async {
    if (restoreRetryInProgress) return;
    restoreRetryInProgress = true;
    if (mounted) setState(() => restoringPending = true);
    try {
      final attemptId = widget.attempt['id'].toString();
      final bundle = await widget.api
          .readPendingAnswerBundle(attemptId)
          .timeout(const Duration(seconds: 10));
      if (!mounted) return;
      if (bundle.isNotEmpty) {
        setState(() {
          for (final entry in bundle.entries) {
            final item = entry.value;
            if (item['option_id'] != null) {
              pendingAnswers[entry.key] = item['option_id']!;
              selected[entry.key] = item['option_id']!;
            }
            if (item['time_spent_seconds'] != null) {
              pendingQuestionTimes[entry.key] = item['time_spent_seconds']!;
              questionElapsedSeconds[entry.key] = item['time_spent_seconds']!;
            }
            if (item['confidence_level'] != null) {
              pendingConfidence[entry.key] = item['confidence_level']!;
              confidenceByQuestion[entry.key] = item['confidence_level']!;
            }
          }
        });
        // Persist migrated legacy data as one atomic record.
        await _persistPendingBundle();
      }
      pendingRestoreFailed = false;
      nextRestoreAttemptAt = null;
    } catch (_) {
      pendingRestoreFailed = true;
      nextRestoreAttemptAt = DateTime.now().add(const Duration(seconds: 5));
      if (mounted) {
        setState(
          () => error = 'بازیابی پاسخ‌های ذخیره‌شده در پس‌زمینه دوباره تلاش خواهد شد.',
        );
      }
    } finally {
      restoreRetryInProgress = false;
      if (mounted) setState(() => restoringPending = false);
    }
  }

  void _updateClock() {
    if (!mounted || finished) return;
    final now = DateTime.now().add(serverClockOffset);
    final diff = deadline.difference(now);
    final ended = !now.isBefore(deadline);
    final syncGraceEnds = deadline.add(const Duration(seconds: 60));
    final nightSyncGraceActive = isNightExam && ended && now.isBefore(syncGraceEnds);
    setState(() {
      remaining = diff.isNegative ? Duration.zero : diff;
      deadlineReached = ended;
      calculatingResult = isNightExam && ended;
    });

    // Restore/retry local data during the one-minute post-exam sync window.
    if (pendingRestoreFailed &&
        (!isNightExam || !ended || nightSyncGraceActive)) {
      if (!restoreRetryInProgress &&
          (nextRestoreAttemptAt == null ||
              !now.isBefore(nextRestoreAttemptAt!))) {
        _restorePendingAnswers();
      }
    }

    if (localJournalWriteFailed &&
        (!isNightExam || !ended || nightSyncGraceActive) &&
        !localPersistRetryInProgress &&
        (nextLocalPersistAttemptAt == null ||
            !now.isBefore(nextLocalPersistAttemptAt!))) {
      _retryLocalJournalPersistence();
    }

    if (!ended) {
      if (!restoringPending &&
          hasPendingData &&
          !busy &&
          (nextSyncAttemptAt == null || !now.isBefore(nextSyncAttemptAt!))) {
        _syncPendingAnswers(silent: true);
      }
      return;
    }

    if (isNightExam && nightSyncGraceActive) {
      if (!restoringPending &&
          !pendingRestoreFailed &&
          !localJournalWriteFailed &&
          hasPendingData &&
          !syncingPending &&
          (nextSyncAttemptAt == null || !now.isBefore(nextSyncAttemptAt!))) {
        _syncPendingAnswers(silent: true);
      }
      return;
    }

    // The server-side worker owns expiry finalization. Close this screen
    // silently after the one-minute sync grace; never show an expired attempt.
    if (isNightExam && mounted && Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      _finalize(auto: true);
    }
  }

  Future<void> _retryLocalJournalPersistence() async {
    if (localPersistRetryInProgress || !localJournalWriteFailed) return;
    localPersistRetryInProgress = true;
    try {
      await _persistPendingBundle().timeout(const Duration(seconds: 10));
      if (!mounted) return;
      setState(() {
        localJournalWriteFailed = false;
        error = null;
      });
      nextLocalPersistAttemptAt = null;
      unawaited(_syncPendingAnswers(silent: true));
    } catch (_) {
      nextLocalPersistAttemptAt =
          DateTime.now().add(const Duration(seconds: 5));
    } finally {
      localPersistRetryInProgress = false;
    }
  }

  String get clockText {
    final minutes =
        remaining.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds =
        remaining.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '${remaining.inHours.toString().padLeft(2, '0')}:$minutes:$seconds';
  }

  int _consumeQuestionTime(int questionId, {DateTime? at}) {
    final now = at ?? DateTime.now();
    final opened = questionOpenedAt[questionId];
    if (opened == null) {
      questionOpenedAt[questionId] = now;
      return questionElapsedSeconds[questionId] ?? 0;
    }
    final elapsed = now.difference(opened).inSeconds.clamp(0, 86400).toInt();
    final total = (questionElapsedSeconds[questionId] ?? 0) + elapsed;
    questionElapsedSeconds[questionId] = total;
    questionOpenedAt[questionId] = now;
    return total;
  }

  Future<void> _goToQuestion(int nextIndex) async {
    if (deadlineReached || busy || nextIndex < 0 || nextIndex >= questions.length) return;
    if (questions.isNotEmpty) {
      final questionId = questions[currentIndex]['id'] as int;
      final seconds = _consumeQuestionTime(questionId);
      final optionId = selected[questionId];
      if (seconds > 0) pendingQuestionTimes[questionId] = seconds;
      if (optionId != null) pendingAnswers[questionId] = optionId;
      if (confidenceByQuestion[questionId] != null) {
        pendingConfidence[questionId] = confidenceByQuestion[questionId]!;
      }
      if (seconds > 0 || optionId != null || confidenceByQuestion[questionId] != null) {
        try {
          await _persistPendingBundle();
          if (!mounted) return;
          unawaited(_syncPendingAnswers(silent: true));
        } catch (_) {
          if (mounted) {
            setState(() {
              localJournalWriteFailed = true;
              nextLocalPersistAttemptAt =
                  DateTime.now().add(const Duration(seconds: 5));
              error = 'ذخیره محلی این سؤال کامل نشد؛ برنامه وضعیت ذخیره‌سازی را دوباره بررسی می‌کند.';
            });
          }
        }
      }
    }
    if (!mounted) return;
    setState(() {
      currentIndex = nextIndex;
      questionOpenedAt[questions[nextIndex]['id'] as int] = DateTime.now();
    });
  }

  Future<void> _saveConfidence(int questionId, int level) async {
    if (deadlineReached || busy || finished) return;
    setState(() {
      confidenceByQuestion[questionId] = level;
      pendingConfidence[questionId] = level;
      error = null;
    });
    try {
      await _persistPendingBundle();
      if (!mounted) return;
      await _syncPendingAnswers(silent: true);
    } catch (_) {
      if (mounted) {
        setState(() {
          error = 'میزان اطمینان روی گوشی ذخیره شد؛ ارسال آن به سرور پس از اتصال دوباره انجام می‌شود.';
        });
      }
    }
  }

  Future<void> _choose(int questionId, int optionId) async {
    if (deadlineReached || busy || finished || restoringPending) return;
    final questionSeconds = _consumeQuestionTime(questionId);

    // Journal the answer locally before any network request. Once the durable
    // write succeeds, the UI is released immediately; network latency is not
    // allowed to block answer selection or navigation.
    setState(() {
      selected[questionId] = optionId;
      pendingAnswers[questionId] = optionId;
      if (questionSeconds > 0) pendingQuestionTimes[questionId] = questionSeconds;
      if (confidenceByQuestion[questionId] != null) {
        pendingConfidence[questionId] = confidenceByQuestion[questionId]!;
      }
      busy = true;
      error = null;
    });
    try {
      await _persistPendingBundle().timeout(const Duration(seconds: 10));
    } catch (_) {
      if (mounted) {
        setState(() {
          // Keep the new selection in memory and retry the durable journal
          // write. Never silently discard a participant's answer.
          localJournalWriteFailed = true;
          nextLocalPersistAttemptAt =
              DateTime.now().add(const Duration(seconds: 5));
          error = 'ذخیره امن پاسخ در حال بازیابی است؛ برنامه را نبندید.';
          busy = false;
        });
      }
      return;
    }

    if (!mounted) return;
    setState(() {
      busy = false;
      localJournalWriteFailed = false;
      error = null;
    });
    // The durable local journal is authoritative until the server confirms
    // the batch. Retry logic runs independently from the answer UI.
    unawaited(_syncPendingAnswers(silent: true));
  }

  Future<void> _syncPendingAnswers({bool silent = false}) async {
    if (syncingPending || !hasPendingData || restoringPending) return;
    setState(() {
      syncingPending = true;
      error = null;
    });
    try {
      final answerSnapshot = Map<int, int>.from(pendingAnswers);
      final timeSnapshot = Map<int, int>.from(pendingQuestionTimes);
      final confidenceSnapshot = Map<int, int>.from(pendingConfidence);
      final questionIds = <int>{
        ...answerSnapshot.keys,
        ...timeSnapshot.keys,
        ...confidenceSnapshot.keys,
      };
      final payloads = questionIds.map((questionId) {
        final payload = <String, dynamic>{'question_id': questionId};
        final optionId = answerSnapshot[questionId] ?? selected[questionId];
        final seconds = questionElapsedSeconds[questionId] ??
            timeSnapshot[questionId] ??
            0;
        if (optionId != null) payload['option_id'] = optionId;
        if (seconds > 0) payload['time_spent_seconds'] = seconds;
        if (confidenceSnapshot[questionId] != null) {
          payload['confidence_level'] = confidenceSnapshot[questionId];
        }
        return payload;
      }).toList();

      final response = await widget.api.requestPost(
        'exams/attempts/' + widget.attempt['id'].toString() + '/answers/batch/',
        {'answers': payloads},
      );
      if (response is! Map || response['saved'] != true ||
          response['saved_count'] != payloads.length) {
        throw Exception('تأیید کامل بسته پاسخ از سرور دریافت نشد.');
      }

      // Only clear journal entries that still match the exact snapshot sent.
      // A newer selection made while this request was in flight must survive.
      final nextAnswers = Map<int, int>.from(pendingAnswers);
      for (final entry in answerSnapshot.entries) {
        if (pendingAnswers[entry.key] == entry.value) {
          nextAnswers.remove(entry.key);
        }
      }
      final nextTimes = Map<int, int>.from(pendingQuestionTimes);
      for (final entry in timeSnapshot.entries) {
        if (pendingQuestionTimes[entry.key] == entry.value) {
          nextTimes.remove(entry.key);
        }
      }
      final nextConfidence = Map<int, int>.from(pendingConfidence);
      for (final entry in confidenceSnapshot.entries) {
        if (pendingConfidence[entry.key] == entry.value) {
          nextConfidence.remove(entry.key);
        }
      }
      await _writePendingBundleSnapshot(
        answers: nextAnswers,
        times: nextTimes,
        confidence: nextConfidence,
      );
      if (!mounted) return;
      setState(() {
        pendingAnswers..clear()..addAll(nextAnswers);
        pendingQuestionTimes..clear()..addAll(nextTimes);
        pendingConfidence..clear()..addAll(nextConfidence);
        syncRetryCount = 0;
        nextSyncAttemptAt = null;
      });
      if (!silent) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('همه پاسخ‌های ذخیره‌شده با تأیید سرور همگام شدند.'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        syncRetryCount = (syncRetryCount + 1).clamp(0, 4);
        final delaySeconds = (2 * (1 << syncRetryCount)).clamp(2, 32).toInt();
        nextSyncAttemptAt = DateTime.now().add(Duration(seconds: delaySeconds));
        setState(() {
          error = silent
              ? null
              : 'همگام‌سازی کامل نشد؛ پاسخ‌ها در صف امن باقی می‌مانند و ارسال مجدد انجام می‌شود.';
        });
      }
    } finally {
      if (mounted) setState(() => syncingPending = false);
    }
  }

  List<Widget> _personalQuestionAnalysisWidgets(
    Map<String, dynamic> raw,
  ) {
    final value = raw['personal_analysis'];
    if (value is! Map) return const [];
    final analysis = Map<String, dynamic>.from(value);
    final status = switch (analysis['response_status']) {
      'correct' => 'پاسخ شما صحیح بوده است.',
      'incorrect' => 'پاسخ شما نادرست بوده است.',
      _ => 'برای این سؤال پاسخی ثبت نشده است.',
    };
    final confidence = analysis['confidence_level'];
    final seconds = analysis['time_spent_seconds'];
    final signal = analysis['confidence_signal'];
    final historicalTiming = analysis['historical_topic_timing'];
    final details = <Widget>[
      const Text(
        'تحلیل شخصی پاسخ شما',
        style: TextStyle(fontWeight: FontWeight.w900),
      ),
      Text(status),
      if (seconds is num)
        Text('زمان ثبت‌شده: ${seconds.toInt()} ثانیه'),
      if (historicalTiming is Map)
        Text(
          historicalTiming['status'] == 'above_personal_average'
              ? 'زمان این پاسخ از میانگین قبلی شما در همین مبحث بیشتر بوده است.'
              : historicalTiming['status'] == 'below_personal_average'
                  ? 'زمان این پاسخ از میانگین قبلی شما در همین مبحث کمتر بوده است.'
                  : historicalTiming['status'] == 'near_personal_average'
                      ? 'زمان این پاسخ نزدیک به میانگین قبلی شما در همین مبحث است.'
                      : 'برای مقایسه زمان این سؤال، حداقل پنج پاسخ زمان‌دار قبلی در همین مبحث لازم است.',
        ),
      if (historicalTiming is Map && historicalTiming['prior_average_seconds'] is num)
        Text(
          'میانگین زمان قبلی شما در این مبحث: ${historicalTiming['prior_average_seconds']} ثانیه · تعداد پاسخ‌های مبنا: ${historicalTiming['prior_timed_answers']}',
          style: const TextStyle(fontSize: 11),
        ),
      if (confidence is num)
        Text('میزان اطمینان ثبت‌شده: ${confidence.toInt()} از ۵'),
      if (signal == 'high_confidence_incorrect')
        const Text(
          'نشانه قابل بررسی: پاسخ نادرست با اطمینان بالا؛ این مبحث را دوباره مرور کنید.',
        ),
      if (signal == 'low_confidence_correct')
        const Text(
          'نشانه قابل بررسی: پاسخ صحیح با اطمینان پایین؛ روی تثبیت اعتماد به دانسته‌ها کار کنید.',
        ),
      if ((analysis['time_measurement_note'] ?? '').toString().isNotEmpty)
        Text(
          analysis['time_measurement_note'].toString(),
          style: const TextStyle(fontSize: 11),
        ),
    ];
    return [
      Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: 8, bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFF14243B),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFC6A45C)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: details,
        ),
      ),
    ];
  }

  List<Widget> _premiumAnalysisWidgets(Map<String, dynamic> raw) {
    final value = raw['premium_analysis'];
    if (value is! Map || value.isEmpty) return const [];
    final premium = Map<String, dynamic>.from(value);
    const labels = <String, String>{
      'trap_analysis': 'کالبدشکافی دام سؤال',
      'solving_technique': 'تکنیک تخصصی حل',
      'option_analysis': 'تحلیل اختصاصی گزینه‌ها',
      'golden_points': 'نکات طلایی',
      'fast_solution': 'روش حل سریع',
      'similar_exercise': 'تمرین مشابه',
      'learning_summary': 'جمع‌بندی آموزشی',
      'trap': 'دام سؤال',
      'learning': 'نکته آموزشی',
      'study_recommendation': 'پیشنهاد مطالعه',
    };
    final details = <Widget>[];
    for (final entry in labels.entries) {
      if (entry.key == 'trap' &&
          (premium['trap_analysis']?.toString().trim().isNotEmpty ?? false)) {
        continue;
      }
      if (entry.key == 'learning' &&
          (premium['learning_summary']?.toString().trim().isNotEmpty ?? false)) {
        continue;
      }
      if (entry.key == 'study_recommendation' &&
          (premium['golden_points']?.toString().trim().isNotEmpty ?? false)) {
        continue;
      }
      final text = premium[entry.key]?.toString().trim() ?? '';
      if (text.isEmpty) continue;
      details.add(
        Padding(
          padding: const EdgeInsets.only(top: 7),
          child: Text(
            '${entry.value}: $text',
            style: const TextStyle(fontSize: 12, height: 1.8),
          ),
        ),
      );
    }
    if (details.isEmpty) return const [];
    return [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'آزمایشگاه تحلیل اختصاصی',
                style: TextStyle(
                  color: RaqtivaColors.gold,
                  fontWeight: FontWeight.w900,
                ),
              ),
              ...details,
            ],
          ),
        ),
      ),
    ];
  }

  Future<void> _confirmExitAndFinalize() async {
    // The full one-minute sync grace must elapse before server finalization.
    if (!mounted || finished || busy || exitConfirmationOpen ||
        (isNightExam && deadlineReached)) return;
    exitConfirmationOpen = true;
    final shouldFinalize = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('خروج از آزمون'),
          content: const Text(
            'با خروج، آزمون شما همین‌جا پایان می‌یابد و پاسخ‌های ذخیره‌شده روی سرور برای نتیجه و رتبه‌بندی محاسبه می‌شوند. اگر اینترنت قطع است و پاسخ همگام‌نشده دارید، ادامه آزمون را انتخاب کنید تا پس از اتصال دوباره پاسخ‌ها ارسال شوند.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('ادامه آزمون'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('خروج و ثبت نتیجه'),
            ),
          ],
        ),
      ),
    );
    exitConfirmationOpen = false;
    if (!mounted || shouldFinalize != true) return;
    await _finalize();
  }

  Future<void> _finalize({bool auto = false}) async {
    final automaticNightExpiry = isNightExam && auto && deadlineReached;
    if (busy || finished || finalizationStarted || restoringPending ||
        (!automaticNightExpiry && (pendingRestoreFailed || localJournalWriteFailed))) {
      return;
    }

    if (isNightExam && !automaticNightExpiry && questions.isNotEmpty) {
      final currentQuestionId = questions[currentIndex]['id'] as int;
      final seconds = _consumeQuestionTime(currentQuestionId);
      if (seconds > 0) pendingQuestionTimes[currentQuestionId] = seconds;
      final optionId = selected[currentQuestionId];
      if (optionId != null) pendingAnswers[currentQuestionId] = optionId;
      if (confidenceByQuestion[currentQuestionId] != null) {
        pendingConfidence[currentQuestionId] = confidenceByQuestion[currentQuestionId]!;
      }
      await _persistPendingBundle();
    } else if (!isNightExam && questions.isNotEmpty) {
      final currentQuestionId = questions[currentIndex]['id'] as int;
      final seconds = _consumeQuestionTime(currentQuestionId);
      if (seconds > 0) pendingQuestionTimes[currentQuestionId] = seconds;
      final optionId = selected[currentQuestionId];
      if (optionId != null) pendingAnswers[currentQuestionId] = optionId;
      if (confidenceByQuestion[currentQuestionId] != null) {
        pendingConfidence[currentQuestionId] = confidenceByQuestion[currentQuestionId]!;
      }
      await _persistPendingBundle();
    }

    // Do not race finalization against an answer batch that was sent before
    // the deadline. Give that in-flight server acknowledgement time to finish.
    for (var wait = 0; syncingPending && wait < 100; wait++) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }

    if (hasPendingData && !automaticNightExpiry) {
      if (!syncingPending) {
        nextSyncAttemptAt = null;
        await _syncPendingAnswers(silent: true);
      }
      if (!mounted || hasPendingData) {
        if (mounted) {
          setState(() {
            error = 'برخی پاسخ‌ها هنوز به تأیید سرور نرسیده‌اند. اتصال اینترنت را برقرار کنید تا پاسخ‌ها ثبت و نتیجه نهایی شود.';
          });
        }
        return;
      }
    }

    if (busy || finished || restoringPending || finalizationStarted) return;
    setState(() {
      busy = true;
      finalizationStarted = true;
      calculatingResult = true;
      error = null;
    });
    try {
      final unsyncedCount = pendingAnswers.length +
          pendingQuestionTimes.length + pendingConfidence.length;
      final result = await widget.api.requestPost(
        'exams/attempts/' + widget.attempt['id'].toString() + '/finalize/',
        {'auto': auto},
      );
      try {
        await widget.api.writePendingAnswerBundle(
          widget.attempt['id'].toString(),
          answers: const {},
          times: const {},
          confidence: const {},
        );
      } catch (_) {
        // The server result is already final; local cleanup must not reopen it.
      }
      if (!mounted) return;
      setState(() {
        finished = true;
        finalResult = Map<String, dynamic>.from(result);
        pendingAnswers.clear();
        pendingQuestionTimes.clear();
        pendingConfidence.clear();
      });
      ticker?.cancel();
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: const Text('آزمون پایان یافت'),
            content: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('امتیاز: ${result['score']}'),
                    Text('پاسخ صحیح: ${result['correct_count']}'),
                    Text('پاسخ غلط: ${result['wrong_count']}'),
                    Text('بدون پاسخ: ${result['blank_count']}'),
                    if (unsyncedCount > 0) Text('$unsyncedCount داده پیش از پایان مهلت به سرور نرسیده و در نتیجه رسمی محاسبه نشده است.'),
                    if (auto) const Text('زمان آزمون به پایان رسیده بود.'),
                    const Divider(height: 24),
                    const Text('بررسی پاسخ‌ها', style: TextStyle(fontWeight: FontWeight.w900)),
                    for (final raw in (result['question_reviews'] ?? const []))
                      if (raw is Map)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${raw['position']}. ${raw['prompt']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                              const SizedBox(height: 6),
                              for (final option in (raw['options'] ?? const []))
                                if (option is Map)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 5),
                                    child: Text(
                                      '${option['is_correct'] == true ? '✓ ' : ''}${option['selected'] == true ? 'انتخاب شما: ' : ''}${option['text']}'
                                      '${(option['premium_analysis'] ?? '').toString().isNotEmpty ? '\\nتحلیل اختصاصی: ${option['premium_analysis']}' : ''}',
                                      style: TextStyle(
                                        color: option['is_correct'] == true ? Colors.green : null,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                              Text('توضیح پاسخ: ${raw['explanation'] ?? ''}', style: const TextStyle(fontSize: 12)),
                              Text('مستند: ${raw['source_reference'] ?? ''}', style: const TextStyle(fontSize: 11)),
                              ..._personalQuestionAnalysisWidgets(
                                Map<String, dynamic>.from(raw),
                              ),
                              ..._premiumAnalysisWidgets(
                                Map<String, dynamic>.from(raw),
                              ),
                              const Divider(height: 20),
                            ],
                          ),
                        ),
                  ],
                ),
              ),
            ),
            actions: [
              FilledButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('مشاهده صفحه نتیجه'))
            ],
          ),
        ),
      );
      if (auto) {
        // Expired night attempts are finalized silently and never shown as
        // an expired attempt/result screen to the participant.
        if (mounted && Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
        }
        return;
      }
      // Keep an explicitly submitted attempt route alive and render its result summary.
    } catch (e) {
      if (mounted)
        setState(() => error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          if (!finished) finalizationStarted = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final question = questions.isEmpty
        ? null
        : Map<String, dynamic>.from(questions[currentIndex]);

    final progress =
        questions.isEmpty ? 0.0 : (currentIndex + 1) / questions.length;

    final urgent = remaining.inMinutes < 2;
    final syncGraceRemaining = isNightExam && deadlineReached
        ? deadline.add(const Duration(seconds: 60))
            .difference(DateTime.now().add(serverClockOffset))
            .inSeconds
            .clamp(0, 60)
        : 0;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: PopScope(
        canPop: finished,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop && !finished) _confirmExitAndFinalize();
        },
        child: Scaffold(
          appBar: AppBar(
            automaticallyImplyLeading: false,
            title: Text(widget.examTitle),
            actions: [
              IconButton(
                tooltip: 'خروج و ثبت پاسخ‌های فعلی',
                onPressed: busy || finished || (isNightExam && deadlineReached)
                  ? null
                  : _confirmExitAndFinalize,
                icon: const Icon(Icons.exit_to_app_rounded),
              ),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
                  decoration: BoxDecoration(
                    color: urgent
                        ? Colors.orange.withOpacity(0.15)
                        : const Color(0xFFC6A96A).withOpacity(0.13),
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(
                      color: urgent
                          ? Colors.orangeAccent
                          : const Color(0xFFC6A96A),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.timer_outlined,
                        size: 18,
                        color: urgent
                            ? Colors.orangeAccent
                            : const Color(0xFFE4C98F),
                      ),
                      const SizedBox(width: 7),
                      Text(
                        deadlineReached
                            ? 'پایان آزمون'
                            : clockText,
                        style: TextStyle(
                          color: urgent
                              ? Colors.orangeAccent
                              : const Color(0xFFE4C98F),
                          fontWeight: FontWeight.bold,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          body: RaqtivaStadiumBackdrop(
            child: finalResult != null
                ? raqtivaExamCompletionView(
                    result: finalResult!,
                    onReturnHome: () => Navigator.pop(context),
                  )
                : question == null
                    ? const Center(child: Text('این آزمون سؤال قابل نمایشی ندارد.'))
                    : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                    children: [
                      Container(
                        padding: const EdgeInsets.all(17),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topRight,
                            end: Alignment.bottomLeft,
                            colors: [Color(0xFF202D49), Color(0xFF121C30)],
                          ),
                          borderRadius: BorderRadius.circular(19),
                          border: Border.all(
                              color: const Color(0xFFC6A96A).withOpacity(0.55)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.quiz_outlined,
                                    color: Color(0xFFE4C98F)),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'سؤال ${currentIndex + 1} از ${questions.length}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold),
                                  ),
                                ),
                                Text(
                                  '${(progress * 100).round()}٪',
                                  style: const TextStyle(
                                    color: Color(0xFFE4C98F),
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 13),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(20),
                              child: LinearProgressIndicator(
                                value: progress,
                                minHeight: 8,
                                backgroundColor: Colors.white12,
                                valueColor: const AlwaysStoppedAnimation<Color>(
                                  Color(0xFFE4C98F),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (isNightExam && deadlineReached && !finished) ...[
                        const SizedBox(height: 13),
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: const Color(0xFF24334B),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFFC6A96A)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Row(
                                children: [
                                  Icon(Icons.hourglass_top_rounded,
                                      color: Color(0xFFE4C98F)),
                                  SizedBox(width: 9),
                                  Expanded(
                                    child: Text(
                                      'در حال همگام‌سازی پاسخ‌ها',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w900,
                                        color: Color(0xFFE4C98F),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'زمان پاسخ‌گویی پایان یافته است. سامانه تا $syncGraceRemaining ثانیه برای همگام‌سازی پاسخ‌های ذخیره‌شده تلاش می‌کند؛ پس از آن نتیجه در پس‌زمینه نهایی می‌شود.',
                                style: const TextStyle(height: 1.8),
                              ),
                              if (hasPendingData) ...[
                                const SizedBox(height: 8),
                                Text(
                                  '${pendingAnswers.length + pendingQuestionTimes.length + pendingConfidence.length} مورد در صف همگام‌سازی است؛ ارسال مجدد خودکار در حال انجام است.',
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                      if (restoringPending) ...[
                        const SizedBox(height: 12),
                        const LinearProgressIndicator(),
                        const SizedBox(height: 7),
                        const Text(
                          'در حال بازیابی پاسخ‌های ذخیره‌شده...',
                          style: TextStyle(color: Colors.white60),
                        ),
                      ],
                      if (!isNightExam &&
                          (pendingAnswers.isNotEmpty ||
                           pendingQuestionTimes.isNotEmpty ||
                           pendingConfidence.isNotEmpty)) ...[
                        const SizedBox(height: 13),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: const Color(0xFF493923).withOpacity(0.38),
                            borderRadius: BorderRadius.circular(15),
                            border: Border.all(color: const Color(0xFFC6A96A)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.cloud_upload_outlined,
                                      color: Color(0xFFE4C98F)),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'پاسخ‌ها یا داده‌های زمان سؤال هنوز به سرور ارسال نشده‌اند.',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              OutlinedButton.icon(
                                onPressed: busy ? null : () => _syncPendingAnswers(),
                                icon: const Icon(Icons.sync),
                                label: const Text('ارسال داده‌های ذخیره‌شده'),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (localJournalWriteFailed) ...[
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 9),
                          decoration: BoxDecoration(
                            color: const Color(0xFF493923).withOpacity(0.34),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                                color: const Color(0xFFC6A96A).withOpacity(0.65)),
                          ),
                          child: const Text(
                            'ذخیره امن پاسخ روی دستگاه هنوز تأیید نشده است. برنامه در حال تلاش دوباره است؛ تا تأیید ذخیره، برنامه را نبندید.',
                            style: TextStyle(height: 1.7, fontSize: 12),
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),
                      const Row(
                        children: [
                          Icon(Icons.menu_book_outlined,
                              color: Color(0xFFE4C98F)),
                          SizedBox(width: 8),
                          Text(
                            'متن سؤال',
                            style: TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 16),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(19),
                        decoration: BoxDecoration(
                          color: const Color(0xFF172238),
                          borderRadius: BorderRadius.circular(19),
                          border: Border.all(color: Colors.white12),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.14),
                              blurRadius: 12,
                              offset: const Offset(0, 5),
                            ),
                          ],
                        ),
                        child: Text(
                          question['prompt'] ?? '',
                          style: const TextStyle(
                            fontSize: 17,
                            height: 1.95,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      const SizedBox(height: 19),
                      const Row(
                        children: [
                          Icon(Icons.fact_check_outlined,
                              color: Color(0xFFE4C98F)),
                          SizedBox(width: 8),
                          Text(
                            'گزینه موردنظر را انتخاب کنید',
                            style: TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 15),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      for (int i = 0;
                          i <
                              List<dynamic>.from(question['options'] ?? [])
                                  .length;
                          i++)
                        Builder(builder: (context) {
                          final option =
                              List<dynamic>.from(question['options'] ?? [])[i];
                          final isSelected =
                              selected[question['id'] as int] == option['id'];

                          return Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? const Color(0xFF273A50)
                                  : const Color(0xFF172238),
                              borderRadius: BorderRadius.circular(15),
                              border: Border.all(
                                color: isSelected
                                    ? const Color(0xFFE4C98F)
                                    : Colors.white12,
                                width: isSelected ? 1.5 : 1,
                              ),
                            ),
                            child: RadioListTile<int>(
                              value: option['id'] as int,
                              groupValue: selected[question['id'] as int],
                              activeColor: const Color(0xFFE4C98F),
                              contentPadding:
                                  const EdgeInsets.symmetric(horizontal: 10),
                              onChanged: busy || finished || restoringPending || deadlineReached
                                  ? null
                                  : (value) {
                                      if (value != null) {
                                        _choose(question['id'] as int, value);
                                      }
                                    },
                              title: Text(
                                option['text'] ?? '',
                                style: TextStyle(
                                  height: 1.7,
                                  fontWeight: isSelected
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                                ),
                              ),
                            ),
                          );
                        }),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(13),
                        decoration: BoxDecoration(
                          color: const Color(0xFF202D49).withOpacity(0.72),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFC6A96A).withOpacity(0.45)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('میزان اطمینان شما به پاسخ', style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFFE4C98F))),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 7,
                              runSpacing: 6,
                              children: [
                                for (final item in const [(1, 'حدسی'), (2, 'کم'), (3, 'متوسط'), (4, 'زیاد'), (5, 'کاملاً مطمئن')])
                                  ChoiceChip(
                                    label: Text(item.$2),
                                    selected: confidenceByQuestion[question['id'] as int] == item.$1,
                                    onSelected: busy || finished || restoringPending || deadlineReached ? null : (_) => _saveConfidence(question['id'] as int, item.$1),
                                    selectedColor: const Color(0xFFC6A96A),
                                    labelStyle: TextStyle(color: confidenceByQuestion[question['id'] as int] == item.$1 ? const Color(0xFF172238) : Colors.white),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 5),
                            const Text('این اطلاعات فقط برای تحلیل شخصی است و هیچ اثری بر امتیاز یا رتبه لیگ ندارد.', style: TextStyle(fontSize: 11, color: Colors.white60, height: 1.5)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 15),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: deadlineReached || currentIndex == 0
                                  ? null
                                  : () => _goToQuestion(currentIndex - 1),
                              icon: const Icon(Icons.arrow_forward_rounded),
                              label: const Text('سؤال قبلی'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: deadlineReached || currentIndex >= questions.length - 1
                                  ? null
                                  : () => _goToQuestion(currentIndex + 1),
                              icon: const Icon(Icons.arrow_back_rounded),
                              label: const Text('سؤال بعدی'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 15),
                      FilledButton.icon(
                        onPressed: busy ||
                                restoringPending ||
                                deadlineReached ||
                                pendingAnswers.isNotEmpty ||
                                pendingQuestionTimes.isNotEmpty ||
                                pendingConfidence.isNotEmpty
                            ? null
                            : () => _finalize(),
                        icon: const Icon(Icons.task_alt_rounded),
                        label: Text(
                          busy ? 'در حال ثبت...' : (isNightExam && deadlineReached ? 'در حال محاسبه نتیجه آزمون' : 'پایان و تحویل آزمون'),
                        ),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(52),
                          backgroundColor: const Color(0xFFC6A96A),
                          foregroundColor: const Color(0xFF172238),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(13),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.045),
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: const Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.shield_outlined,
                                size: 19, color: Color(0xFFE4C98F)),
                            SizedBox(width: 9),
                            Expanded(
                              child: Text(
                                'پاسخ‌ها ابتدا به‌صورت امن روی گوشی نگه‌داری و سپس به سرور ارسال می‌شوند. تا ارسال کامل پاسخ‌ها، تحویل آزمون فعال نمی‌شود. امتیاز نهایی توسط سرور محاسبه می‌شود.',
                                style: TextStyle(
                                  color: Colors.white60,
                                  height: 1.8,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _RaqtivaHomeTile extends StatelessWidget {
  const _RaqtivaHomeTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(25),
          child: Ink(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFF0755C8),
                  Color(0xFF07377F),
                  Color(0xFF031735),
                ],
              ),
              borderRadius: BorderRadius.circular(25),
              border: Border.all(color: const Color(0xFFFFD15A), width: 1.5),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x99F5B82E),
                  blurRadius: 16,
                  spreadRadius: -7,
                ),
                BoxShadow(
                  color: Color(0xAA000000),
                  blurRadius: 13,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: Stack(
              children: [
                const Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: Alignment(0, -0.5),
                          radius: 1.1,
                          colors: [
                            Color(0x443E9BFF),
                            Color(0x003E9BFF),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(painter: _RaqtivaTileLinesPainter()),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        icon,
                        size: 54,
                        color: const Color(0xFFFFD76A),
                        shadows: const [
                          Shadow(color: Color(0xFFFFC34A), blurRadius: 18),
                          Shadow(color: Color(0xAAFFB82E), blurRadius: 30),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Text(
                        title,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFFFFE18A),
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
                Positioned(
                  left: 9,
                  bottom: 9,
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF020A20).withOpacity(.86),
                      border: Border.all(
                        color: const Color(0xFFFFD15A),
                        width: 1.5,
                      ),
                    ),
                    child: const Icon(
                      Icons.chevron_left_rounded,
                      size: 25,
                      color: Color(0xFFFFD15A),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

class _RaqtivaTileLinesPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0x553DA8FF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (var i = 0; i < 5; i++) {
      final rect = Rect.fromCenter(
          center: Offset(size.width * .5, size.height * .35),
          width: size.width * (1.0 + i * .28),
          height: size.height * (.45 + i * .18));
      canvas.drawArc(rect, .15, 2.85, false, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _RaqtivaTileLinesPainter oldDelegate) => false;
}

class _ManualSubscriptionPage extends StatefulWidget {
  const _ManualSubscriptionPage({required this.api});
  final LeagueApi api;

  @override
  State<_ManualSubscriptionPage> createState() =>
      _ManualSubscriptionPageState();
}

class _ManualSubscriptionPageState extends State<_ManualSubscriptionPage> {
  bool loading = true, sending = false;
  String? error;
  List<dynamic> plans = [], orders = [];
  Map<String, dynamic> instructions = {}, subscription = {};
  String trackingCode = '';
  String note = '';

  @override
  void initState() {
    super.initState();
    refresh();
  }

  String _money(dynamic value) {
    final n = int.tryParse(value?.toString() ?? '') ?? 0;
    final s = n.toString();
    return s.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => ',');
  }

  String _status(dynamic value) {
    switch (value?.toString()) {
      case 'awaiting_payment':
        return 'در انتظار پرداخت';
      case 'under_review':
        return 'رسید ارسال شده؛ در انتظار بررسی مدیر';
      case 'approved':
        return 'پرداخت تأیید و اشتراک فعال شده';
      case 'rejected':
        return 'رسید تأیید نشد؛ امکان ارسال مجدد وجود دارد';
      case 'cancelled':
        return 'لغوشده';
      default:
        return 'نامشخص';
    }
  }

  bool get _hasPaymentReadyOrder => orders.any((raw) {
        if (raw is! Map) return false;
        final status = raw['status']?.toString();
        return status == 'awaiting_payment' || status == 'rejected';
      });

  Future<void> refresh() async {
    if (!mounted) return;
    setState(() {
      loading = true;
      error = null;
    });

    Future<dynamic> safeRequest(String path) async {
      try {
        return await widget.api
            .request(path)
            .timeout(const Duration(seconds: 15));
      } catch (e) {
        return e;
      }
    }

    final data = await Future.wait<dynamic>([
      safeRequest('payments/plans/'),
      safeRequest('payments/instructions/'),
      safeRequest('payments/orders/'),
      safeRequest('payments/subscription/me/'),
    ]);
    if (!mounted) return;

    List<dynamic>? responseList(dynamic value) {
      // Accept both a plain DRF list and common API envelope shapes.
      // Keep the parser defensive so one endpoint's wrapper cannot hide
      // otherwise valid subscription plans from the purchase screen.
      if (value is List) return List<dynamic>.from(value);
      if (value is Map) {
        for (final key in const ['results', 'data', 'plans', 'items']) {
          final nested = value[key];
          if (nested is List) return List<dynamic>.from(nested);
          if (nested is Map) {
            final unwrapped = responseList(nested);
            if (unwrapped != null) return unwrapped;
          }
        }
      }
      return null;
    }

    final errors = <String>[];
    setState(() {
      final parsedPlans = responseList(data[0]);
      if (parsedPlans != null) {
        plans = parsedPlans.whereType<Map>().toList();
      } else {
        errors.add('دریافت طرح‌های اشتراک ناموفق بود: ${data[0]}');
      }
      if (data[1] is Map) {
        instructions = Map<String, dynamic>.from(data[1] as Map);
      } else {
        errors.add('دریافت راهنمای پرداخت ناموفق بود: ${data[1]}');
      }
      final parsedOrders = responseList(data[2]);
      if (parsedOrders != null) {
        orders = parsedOrders.whereType<Map>().toList();
      } else {
        errors.add('دریافت سفارش‌ها ناموفق بود: ${data[2]}');
      }
      if (data[3] is Map) {
        subscription = Map<String, dynamic>.from(data[3] as Map);
      } else {
        errors.add('دریافت وضعیت اشتراک ناموفق بود: ${data[3]}');
      }
      error = errors.isEmpty ? null : errors.join('\n');
      loading = false;
    });
  }

  Future<void> createOrder(Map<String, dynamic> plan) async {
    if (sending) return;
    setState(() {
      sending = true;
      error = null;
    });
    try {
      await widget.api.requestPost('payments/orders/create/', {
        'product_type': 'subscription',
        'plan_id': plan['id'].toString(),
      });
      await refresh();
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text(
                  'سفارش ایجاد شد. اکنون مبلغ را کارت‌به‌کارت و رسید را ارسال کنید.')),
        );
    } catch (e) {
      if (mounted)
        setState(() => error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  Future<void> confirmPlan(Map<String, dynamic> plan) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تأیید طرح اشتراک'),
        content: Text(
          '${plan['title'] ?? 'اشتراک'}\n'
          'مدت: ${plan['duration_days'] ?? '—'} روز\n'
          'مبلغ: ${_money(plan['price_irr'])} ریال\n\n'
          'پس از تأیید، سفارش در حساب شما ثبت و اطلاعات کارت مقصد نمایش داده می‌شود.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('بازگشت'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('تأیید و ایجاد سفارش'),
          ),
        ],
      ),
    );
    if (confirmed == true) await createOrder(plan);
  }

  Future<void> uploadReceipt(Map<String, dynamic> order) async {
    if (sending) return;
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['jpg', 'jpeg', 'png', 'pdf'],
    );
    if (file == null) return;
    var bytes = <int>[];
    try {
      final fileSize = await file.length();
      if (fileSize > 5 * 1024 * 1024) {
        setState(() => error = 'حجم رسید نباید بیشتر از ۵ مگابایت باشد.');
        return;
      }
      bytes = await file.readAsBytes();
    } catch (_) {
      if (mounted) {
        setState(
            () => error = 'خواندن فایل انتخاب‌شده ممکن نشد. دوباره انتخاب کنید.');
      }
      return;
    }
    if (bytes.isEmpty || bytes.length > 5 * 1024 * 1024) {
      setState(() => error = bytes.isEmpty
          ? 'خواندن فایل انتخاب‌شده ممکن نشد. دوباره انتخاب کنید.'
          : 'حجم رسید نباید بیشتر از ۵ مگابایت باشد.');
      return;
    }
    setState(() {
      sending = true;
      error = null;
    });
    try {
      await widget.api.uploadPaymentReceipt(
        orderId: order['id'].toString(),
        filename: file.name,
        bytes: bytes,
        trackingCode: trackingCode.trim(),
        note: note.trim(),
      );
      trackingCode = '';
      note = '';
      await refresh();
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content:
                  Text('رسید با موفقیت ارسال شد و برای بررسی مدیر ثبت گردید.')),
        );
    } catch (e) {
      if (mounted)
        setState(() => error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  Widget _sectionTitle(String text) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 10),
        child: Align(
          alignment: Alignment.centerRight,
          child: Text(text,
              style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFFFFE4A8))),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final active = subscription['active'] == true;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (error != null)
          Card(
            color: const Color(0xFF542B32),
            child: Padding(
                padding: const EdgeInsets.all(12),
                child:
                    Text(error!, style: const TextStyle(color: Colors.white))),
          ),
        if (active)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('اشتراک فعال شما',
                        style: TextStyle(
                            fontWeight: FontWeight.w900,
                            color: Color(0xFFFFE4A8))),
                    const SizedBox(height: 7),
                    Text(subscription['plan']?.toString() ?? 'اشتراک ویژه'),
                    Text('شروع اشتراک: ${RaqtivaDate.format(subscription['starts_at'])}'),
                    Text('اعتبار تا: ${RaqtivaDate.format(subscription['ends_at'])}'),
                  ]),
            ),
          ),
        _sectionTitle('انتخاب طرح اشتراک'),
        const Text(
            'یکی از سه طرح زیر را انتخاب کنید. مبلغ نهایی از فهرست رسمی سرور دریافت می‌شود؛ پس از ثبت سفارش، اطلاعات کارت مقصد و امکان ارسال رسید در همین صفحه در دسترس خواهد بود.',
            style: TextStyle(height: 1.8, color: Colors.white70)),
        if (loading && plans.isEmpty)
          const Card(child: Padding(padding: EdgeInsets.all(16), child: Row(children: [
            SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5)),
            SizedBox(width: 12),
            Expanded(child: Text('در حال دریافت طرح‌های اشتراک…')),
          ]))),
        if (!loading && plans.isEmpty)
          Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(Icons.credit_card_off_rounded, size: 30, color: RaqtivaColors.muted),
              const SizedBox(height: 8),
              Text(
                error == null
                    ? 'در حال حاضر طرح فعالی برای خرید در دسترس نیست.'
                    : 'طرح‌های اشتراک دریافت نشدند. اتصال اینترنت را بررسی و دوباره تلاش کنید.',
                textAlign: TextAlign.center, style: const TextStyle(height: 1.8),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(onPressed: loading ? null : refresh, icon: const Icon(Icons.refresh_rounded), label: const Text('تلاش دوباره')),
            ],
          ))),
        if (plans.isNotEmpty)
          Card(
            margin: const EdgeInsets.symmetric(vertical: 7),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var index = 0; index < plans.length; index++) ...[
                    if (index > 0) const Divider(height: 22, color: Colors.white24),
                    Builder(builder: (context) {
                      final raw = plans[index];
                      final plan = Map<String, dynamic>.from(raw as Map);
                      final period = plan['period']?.toString();
                      final periodLabel = switch (period) {
                        'monthly' => 'ماهانه',
                        'quarterly' => 'سه‌ماهه',
                        'annual' => 'سالانه',
                        _ => plan['title']?.toString() ?? 'اشتراک',
                      };
                      final days = int.tryParse(
                              (plan['duration_days'] ?? plan['duration'] ?? '')
                                  .toString()) ??
                          0;
                      final price = _money(
                          plan['price_irr'] ?? plan['price'] ?? plan['amount']);
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.workspace_premium_rounded,
                                  color: Color(0xFFE4C98F), size: 26),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Text(
                                  'اشتراک $periodLabel',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 16,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 9),
                          Text(
                            '$price ریال',
                            style: const TextStyle(
                              color: Color(0xFFFFE4A8),
                              fontWeight: FontWeight.w900,
                              fontSize: 18,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '$days روز اعتبار',
                            style: const TextStyle(color: Colors.white70),
                          ),
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              onPressed: sending ? null : () => confirmPlan(plan),
                              child: const Text('انتخاب این طرح'),
                            ),
                          ),
                        ],
                      );
                    }),
                  ],
                ],
              ),
            ),
          ),
        if (_hasPaymentReadyOrder) ...[
          _sectionTitle('اطلاعات کارت مقصد'),
          if (instructions['configured'] == true)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('شماره کارت',
                        style: TextStyle(color: Colors.white70)),
                    const SizedBox(height: 5),
                    SelectableText(
                      instructions['card_number']?.toString() ?? '',
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.1,
                      ),
                    ),
                    if ((instructions['account_holder'] ?? '')
                        .toString()
                        .isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text('به نام: ${instructions['account_holder']}'),
                    ],
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () {
                          Clipboard.setData(ClipboardData(
                            text: instructions['card_number'].toString(),
                          ));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('شماره کارت کپی شد.')),
                          );
                        },
                        icon: const Icon(Icons.copy_rounded),
                        label: const Text('کپی شماره کارت'),
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            const Card(
              child: Padding(
                padding: EdgeInsets.all(14),
                child: Text(
                  'اطلاعات کارت هنوز توسط مدیر تنظیم نشده است؛ لطفاً تا ثبت شماره کارت از پرداخت خودداری کنید.',
                ),
              ),
            ),
        ] else
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                orders.isEmpty
                    ? 'اطلاعات کارت مقصد پس از انتخاب طرح و ایجاد سفارش نمایش داده می‌شود.'
                    : 'سفارش‌های فعلی شما نیازی به پرداخت یا ارسال مجدد رسید ندارند.',
              ),
            ),
          ),
        _sectionTitle('سفارش‌ها و ارسال رسید'),
        TextField(
          decoration: const InputDecoration(
              labelText: 'شماره پیگیری انتقال (اختیاری)',
              border: OutlineInputBorder()),
          onChanged: (v) => trackingCode = v,
        ),
        const SizedBox(height: 9),
        TextField(
          decoration: const InputDecoration(
              labelText: 'توضیحات پرداخت (اختیاری)',
              border: OutlineInputBorder()),
          onChanged: (v) => note = v,
          maxLines: 2,
        ),
        if (orders.isEmpty)
          const Padding(
              padding: EdgeInsets.all(12),
              child: Text('هنوز سفارشی ثبت نکرده‌اید.')),
        for (final raw in orders)
          Builder(builder: (context) {
            final order = Map<String, dynamic>.from(raw as Map);
            final status = order['status']?.toString();
            final canUpload =
                status == 'awaiting_payment' || status == 'rejected';
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(order['product_title']?.toString() ?? 'اشتراک',
                          style: const TextStyle(fontWeight: FontWeight.w900)),
                      Text('${_money(order['amount_irr'])} ریال'),
                      if (order['created_at'] != null)
                        Text('تاریخ ثبت سفارش: ${RaqtivaDate.format(order['created_at'], withTime: true)}'),
                      const SizedBox(height: 5),
                      Text(_status(status),
                          style: TextStyle(
                              color: status == 'approved'
                                  ? Colors.greenAccent
                                  : const Color(0xFFFFE4A8),
                              height: 1.6)),
                      if ((order['review_note'] ?? '').toString().isNotEmpty)
                        Text(order['review_note'].toString()),
                      if (canUpload) ...[
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed:
                              sending ? null : () => uploadReceipt(order),
                          icon: const Icon(Icons.upload_file_rounded),
                          label: Text(status == 'rejected'
                              ? 'ارسال مجدد رسید'
                              : 'انتخاب و ارسال رسید'),
                        ),
                      ],
                      Text('کد سفارش: ${order['id']}',
                          style: const TextStyle(
                              fontSize: 10, color: Colors.white54)),
                    ]),
              ),
            );
          }),
        const SizedBox(height: 10),
        OutlinedButton.icon(
            onPressed: loading ? null : refresh,
            icon: const Icon(Icons.refresh),
            label: const Text('به‌روزرسانی وضعیت سفارش‌ها')),
        const Padding(
          padding: EdgeInsets.only(top: 10),
          child: Text(
              'توجه: اشتراک فقط پس از بررسی و تأیید رسید توسط مدیریت فعال می‌شود. ارسال رسید به‌تنهایی به معنی تأیید پرداخت نیست.',
              style:
                  TextStyle(color: Colors.white60, height: 1.8, fontSize: 12)),
        ),
      ],
    );
  }
}


/// Academy content is rendered inside the dashboard's outer ListView.
/// Keep this section non-scrollable to avoid a nested unbounded vertical viewport.
Widget raqtivaAcademyContentLayout({required List<Widget> children}) =>
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );

class _AcademyPage extends StatefulWidget {
  const _AcademyPage({required this.api});

  final LeagueApi api;

  @override
  State<_AcademyPage> createState() => _AcademyPageState();
}

class _AcademyPageState extends State<_AcademyPage> {
  bool _loading = true;
  bool _hasActiveSubscription = false;
  String? _error;
  List<Map<String, dynamic>> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final response = await widget.api
          .request('academy/content/')
          .timeout(const Duration(seconds: 15));
      if (response is! Map || response['results'] is! List) {
        throw Exception('پاسخ فهرست آکادمی از سرور معتبر نیست.');
      }
      final items = (response['results'] as List)
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
      if (!mounted) return;
      setState(() {
        _items = items;
        _hasActiveSubscription = response['has_active_subscription'] == true;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  String _categoryLabel(String? value) {
    switch (value) {
      case 'foundations':
        return 'مبانی تخصصی';
      case 'trapology':
        return 'تله‌شناسی';
      case 'case_study':
        return 'تحلیل پرونده';
      case 'checklist':
        return 'چک‌لیست و مرور';
      default:
        return 'آموزشی';
    }
  }

  Future<void> _openContent(Map<String, dynamic> item) async {
    final slug = item['slug']?.toString() ?? '';
    if (slug.isEmpty) return;
    if (item['publication_status'] != null &&
        item['publication_status'] != 'available') {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('محتوا در حال آماده‌سازی'),
          content: const Text(
            'عنوان و سرفصل این مطلب برای آشنایی شما نمایش داده می‌شود. متن کامل و آزمون آن پس از بازبینی علمی و حقوقی منتشر خواهد شد.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('متوجه شدم'),
            ),
          ],
        ),
      );
      return;
    }
    if (item['is_locked'] == true) {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('محتوای اختصاصی آکادمی'),
          content: const Text(
            'برای مشاهده متن کامل و منابع این محتوای تأییدشده، اشتراک فعال لازم است.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('فعلاً نه'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(dialogContext);
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => Scaffold(
                      appBar: AppBar(
                        title: const Text('طرح‌های اشتراک'),
                      ),
                      body: (!kIsWeb && _bazaarBillingEnabled)
                          ? _BazaarSubscriptionPage(api: widget.api)
                          : _ManualSubscriptionPage(api: widget.api),
                    ),
                  ),
                );
              },
              child: const Text('مشاهده طرح‌ها'),
            ),
          ],
        ),
      );
      return;
    }

    try {
      final response = await widget.api
          .request('academy/content/${Uri.encodeComponent(slug)}/')
          .timeout(const Duration(seconds: 15));
      if (response is! Map) {
        throw Exception('محتوای دریافتی از سرور معتبر نیست.');
      }
      if (!mounted) return;
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => _AcademyDetailPage(
            api: widget.api,
            content: Map<String, dynamic>.from(response),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return raqtivaAcademyContentLayout(
      children: [
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _loading ? null : _load,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('به‌روزرسانی آکادمی'),
            ),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                children: [
                  const Icon(Icons.school_rounded,
                      size: 44, color: RaqtivaColors.gold),
                  const SizedBox(height: 10),
                  const Text(
                    'آکادمی لیگ نخبگان مالیاتی',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    _hasActiveSubscription
                        ? 'اشتراک فعال است؛ محتوای اختصاصی قابل مشاهده خواهد بود.'
                        : 'پیش‌نمایش سرفصل‌ها رایگان است؛ محتوای اختصاصی با اشتراک فعال باز می‌شود.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(height: 1.8),
                  ),
                ],
              ),
            ),
          ),
          PremiumAnalyticsLabPanel(
            api: widget.api,
            onOpenSubscription: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => Scaffold(
                    appBar: AppBar(title: const Text('طرح‌های اشتراک')),
                    body: (!kIsWeb && _bazaarBillingEnabled)
                        ? _BazaarSubscriptionPage(api: widget.api)
                        : _ManualSubscriptionPage(api: widget.api),
                  ),
                ),
              );
            },
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: OutlinedButton.icon(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => _AcademyHistoryPage(api: widget.api),
                  ),
                );
              },
              icon: const Icon(Icons.insights_rounded),
              label: const Text('تاریخچه آزمون‌ها و نقاط ضعف من'),
            ),
          ),
          if (_loading && _items.isEmpty)
            const Padding(
              padding: EdgeInsets.all(28),
              child: Center(child: CircularProgressIndicator()),
            ),
          if (_error != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: [
                    Text(_error!, textAlign: TextAlign.center),
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed: _load,
                      icon: const Icon(Icons.refresh),
                      label: const Text('تلاش دوباره'),
                    ),
                  ],
                ),
              ),
            ),
          if (!_loading && _error == null && _items.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(18),
                child: Text(
                  'هنوز محتوای آموزشی تأییدشده‌ای منتشر نشده است. پس از ثبت منبع و بازبینی، مطالب از همین بخش در دسترس قرار می‌گیرند.',
                  textAlign: TextAlign.center,
                  style: TextStyle(height: 1.8),
                ),
              ),
            ),
          for (final item in _items)
            Card(
              child: ListTile(
                leading: Icon(
                  item['is_locked'] == true
                      ? Icons.lock_outline_rounded
                      : Icons.menu_book_rounded,
                  color: RaqtivaColors.gold,
                ),
                title: Text(
                  item['title']?.toString() ?? 'محتوای آموزشی',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Text(
                    '${_categoryLabel(item['category']?.toString())} · '
                    '${item['summary']?.toString() ?? ''}'
                    '${item['publication_status'] != null && item['publication_status'] != 'available' ? ' · در حال بازبینی' : ''}',
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                trailing: item['publication_status'] != null &&
                        item['publication_status'] != 'available'
                    ? const RaqtivaGoldBadge('در حال آماده‌سازی')
                    : item['is_locked'] == true
                        ? const RaqtivaGoldBadge('اختصاصی')
                        : const Icon(Icons.chevron_left),
                onTap: () => _openContent(item),
              ),
            ),
      ],
    );
  }
}

class _AcademyHistoryPage extends StatefulWidget {
  const _AcademyHistoryPage({required this.api});

  final LeagueApi api;

  @override
  State<_AcademyHistoryPage> createState() => _AcademyHistoryPageState();
}

class _AcademyHistoryPageState extends State<_AcademyHistoryPage> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _history = [];
  List<Map<String, dynamic>> _gaps = [];
  bool _learningGapsLocked = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final response = await widget.api
          .request('academy/quiz/attempts/?limit=50')
          .timeout(const Duration(seconds: 15));
      if (response is! Map ||
          response['history'] is! List ||
          response['learning_gaps'] is! List) {
        throw Exception('گزارش آزمون‌های آموزشی معتبر نیست.');
      }
      if (!mounted) return;
      setState(() {
        _history = (response['history'] as List)
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList();
        _gaps = (response['learning_gaps'] as List)
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList();
        _learningGapsLocked = response['learning_gaps_locked'] == true;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  String _trapTypeLabel(String? value) {
    switch (value) {
      case 'credit_allocation_and_machinery_exception':
        return 'تخصیص اعتبار و استثنای ماشین‌آلات';
      case 'exempt_activity_machinery_exception':
        return 'فعالیت معاف و استثنای ماشین‌آلات';
      case 'refund_deadline_and_late_compensation':
        return 'مهلت استرداد و خسارت تأخیر';
      case 'unprocessed_product_and_post_harvest_operations':
        return 'محصول فرآوری‌نشده و عملیات پس از برداشت';
      case 'judicial_ruling_scope_and_non_exhaustive_list':
        return 'دامنه رأی قضایی و غیرحصری بودن فهرست';
      case 'penalty_for_tax_on_exempt_supply':
        return 'جریمه دریافت مالیات از عرضه معاف';
      case 'deductible_expense_conditions':
        return 'شرایط هزینه قابل قبول';
      case 'revaluation_and_tax_depreciation':
        return 'تجدید ارزیابی و استهلاک مالیاتی';
      case 'disposal_loss_tax_basis':
        return 'مبنای مالیاتی زیان فروش دارایی';
      case 'legal_interpretation':
        return 'برداشت و تفسیر حقوقی';
      case 'asset_classification_and_heir_multiplier':
        return 'تفکیک دارایی و ضریب طبقه وراث';
      case 'shares_specific_rate_cross_reference':
        return 'نرخ اختصاصی سهام و ارجاع قانونی';
      case 'estate_deduction_and_proof_of_debt':
        return 'کسر دیون و اثبات بدهی متوفی';
      case 'accounting_profit_vs_taxable_income':
        return 'سود حسابداری در برابر درآمد مشمول مالیات';
      case 'tax_rate_discount_conditions':
        return 'شرایط تخفیف نرخ مالیات شرکت';
      case 'exempt_entity_filing_deadline':
        return 'مهلت اظهارنامه اشخاص معاف';
      case 'capital_gain_transition_first_transfer':
        return 'معافیت انتقال نخست و حکم انتقالی';
      case 'article22_clause_a_vs_b_partial_usage_safe_harbor':
        return 'تفکیک جریمه بندهای الف و ب ماده ۲۲';
      case 'tax_undepreciated_value_after_revaluation':
        return 'ارزش مستهلک‌نشده و اثر تجدید ارزیابی';
      case 'inheritance_asset_rate_and_heir_class_multiplier':
        return 'نرخ نوع دارایی و ضریب طبقه وراث';
      case 'amended_article_105_nonprofit_entity_scope':
        return 'دامنه تبصره اصلاح‌شده ماده ۱۰۵';
      case 'agricultural_processing_case_law_sequence':
        return 'حدود آرای قضایی فرآوری محصولات کشاورزی';
      case 'mixed_activity_input_credit_and_production_line_equipment':
        return 'اعتبار خرید در فعالیت مختلط و ماشین‌آلات خط تولید';
      default:
        return (value ?? '').replaceAll('_', ' ');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('عملکرد آموزشی من')),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_error!, textAlign: TextAlign.center),
                          TextButton.icon(
                            onPressed: _load,
                            icon: const Icon(Icons.refresh),
                            label: const Text('تلاش دوباره'),
                          ),
                        ],
                      ),
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Text(
                              'این گزارش فقط برای یادگیری شخصی است و هیچ امتیازی به رتبه رسمی لیگ اضافه نمی‌کند.',
                              style: const TextStyle(height: 1.8),
                            ),
                          ),
                        ),
                        const Text('نقاط ضعف پرتکرار',
                            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
                        const SizedBox(height: 8),
                        if (_learningGapsLocked)
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const Text(
                                    'تحلیل تفصیلی نقاط ضعف، ویژه کاربران دارای اشتراک فعال است.',
                                    style: TextStyle(height: 1.8),
                                  ),
                                  const SizedBox(height: 8),
                                  FilledButton(
                                    onPressed: () {
                                      Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) => Scaffold(
                                            appBar: AppBar(title: const Text('طرح‌های اشتراک')),
                                            body: (!kIsWeb && _bazaarBillingEnabled)
                                                ? _BazaarSubscriptionPage(api: widget.api)
                                                : _ManualSubscriptionPage(api: widget.api),
                                          ),
                                        ),
                                      );
                                    },
                                    child: const Text('مشاهده طرح‌ها'),
                                  ),
                                ],
                              ),
                            ),
                          )
                        else if (_gaps.isEmpty)
                          const Card(
                            child: Padding(
                              padding: EdgeInsets.all(14),
                              child: Text('هنوز پاسخ اشتباه تکرارشونده‌ای برای تحلیل ثبت نشده است.'),
                            ),
                          ),
                        if (!_learningGapsLocked)
                          for (final gap in _gaps)
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(gap['content_title']?.toString() ?? 'درس آموزشی',
                                      style: const TextStyle(fontWeight: FontWeight.w800)),
                                  const SizedBox(height: 6),
                                  Text(gap['prompt']?.toString() ?? '',
                                      style: const TextStyle(height: 1.8)),
                                  if ((gap['trap_type']?.toString() ?? '').isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 5),
                                      child: Text('نوع تله: ${_trapTypeLabel(gap['trap_type']?.toString())}',
                                          style: const TextStyle(fontWeight: FontWeight.w700)),
                                    ),
                                  const SizedBox(height: 6),
                                  Text('خطا: ${gap['wrong_answers']} از ${gap['attempts']} پاسخ · نرخ خطا: ${gap['error_rate']}٪',
                                      style: const TextStyle(color: RaqtivaColors.gold, fontWeight: FontWeight.w800)),
                                  if (gap['common_wrong_options'] is List)
                                    Wrap(
                                      spacing: 6,
                                      children: (gap['common_wrong_options'] as List)
                                          .whereType<Map>()
                                          .map((item) => Chip(
                                                label: Text('گزینه ${item['option_key']}: ${item['count']} بار'),
                                              ))
                                          .toList(),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        const SizedBox(height: 18),
                        const Text('تاریخچه آزمون‌ها',
                            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
                        const SizedBox(height: 8),
                        if (_history.isEmpty)
                          const Card(
                            child: Padding(
                              padding: EdgeInsets.all(14),
                              child: Text('هنوز آزمون آموزشی ثبت نکرده‌اید.'),
                            ),
                          ),
                        for (final attempt in _history)
                          Card(
                            child: ListTile(
                              onTap: () {
                                final attemptId = attempt['attempt_id']?.toString() ?? '';
                                if (attemptId.isEmpty) return;
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => _AcademyAttemptReviewPage(
                                      api: widget.api,
                                      attemptId: attemptId,
                                    ),
                                  ),
                                );
                              },
                              leading: const Icon(Icons.assignment_turned_in_outlined,
                                  color: RaqtivaColors.gold),
                              title: Text(attempt['content_title']?.toString() ?? 'آزمون آکادمی'),
                              subtitle: Text('${attempt['correct_answers']} پاسخ صحیح از ${attempt['total_questions']} · ${attempt['percentage']}٪'),
                              trailing: const Icon(Icons.chevron_left_rounded),
                            ),
                          ),
                      ],
                    ),
                  ),
      ),
    );
  }
}

class _AcademyAttemptReviewPage extends StatefulWidget {
  const _AcademyAttemptReviewPage({
    required this.api,
    required this.attemptId,
  });

  final LeagueApi api;
  final String attemptId;

  @override
  State<_AcademyAttemptReviewPage> createState() =>
      _AcademyAttemptReviewPageState();
}

class _AcademyAttemptReviewPageState extends State<_AcademyAttemptReviewPage> {
  bool _loading = true;
  bool _locked = false;
  String? _error;
  Map<String, dynamic>? _attempt;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _locked = false;
      _error = null;
    });
    try {
      final response = await widget.api
          .request('academy/quiz/attempts/${Uri.encodeComponent(widget.attemptId)}/')
          .timeout(const Duration(seconds: 15));
      if (response is! Map) throw Exception('جزئیات آزمون معتبر نیست.');
      if (!mounted) return;
      setState(() {
        _attempt = Map<String, dynamic>.from(response);
        _loading = false;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _locked = error.statusCode == 403;
        _error = _locked
            ? null
            : 'دریافت تحلیل آزمون با خطا روبه‌رو شد.';
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  Future<void> _openSubscription() async {
    final useBazaar = !kIsWeb && _bazaarBillingEnabled;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('طرح‌های اشتراک')),
          body: raqtivaSubscriptionPurchasePage(
            useBazaar: useBazaar,
            manualPage: _ManualSubscriptionPage(api: widget.api),
            bazaarPage: _BazaarSubscriptionPage(api: widget.api),
          ),
        ),
      ),
    );
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final answers = _attempt?['answers'] is List
        ? (_attempt!['answers'] as List)
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList()
        : <Map<String, dynamic>>[];

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_attempt?['content_title']?.toString() ?? 'مرور آزمون'),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _locked
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.lock_outline,
                                  color: RaqtivaColors.gold, size: 36),
                              const SizedBox(height: 10),
                              const Text(
                                'مرور پاسخ‌ها و تحلیل گزینه‌ها ویژه کاربران دارای اشتراک فعال است. نتیجه خلاصه آزمون در تاریخچه شما رایگان باقی می‌ماند.',
                                textAlign: TextAlign.center,
                                style: TextStyle(height: 1.8),
                              ),
                              const SizedBox(height: 12),
                              FilledButton.icon(
                                onPressed: _openSubscription,
                                icon: const Icon(Icons.workspace_premium_outlined),
                                label: Text(kIsWeb ? 'مشاهده طرح‌ها' : 'بررسی اشتراک'),
                              ),
                              TextButton(
                                onPressed: _load,
                                child: const Text('تلاش دوباره برای دریافت تحلیل'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  )
                : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(_error!, textAlign: TextAlign.center),
                              TextButton.icon(
                                onPressed: _load,
                                icon: const Icon(Icons.refresh_rounded),
                                label: const Text('تلاش دوباره'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                children: [
                                  Text(
                                    '${_attempt?['correct_answers'] ?? 0} پاسخ صحیح از ${_attempt?['total_questions'] ?? 0} سؤال',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 17,
                                    ),
                                  ),
                                  Text('درصد پاسخ صحیح: ${_attempt?['percentage'] ?? 0}٪'),
                                  const Text(
                                    'این آزمون آموزشی است و امتیازی به رتبه رسمی لیگ اضافه نمی‌کند.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(height: 1.8),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          for (var index = 0; index < answers.length; index++)
                            _buildAnswer(answers[index], index),
                        ],
                      ),
      ),
    );
  }

  Widget _buildAnswer(Map<String, dynamic> answer, int index) {
    final options = answer['options'] is List
        ? (answer['options'] as List)
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList()
        : <Map<String, dynamic>>[];
    final rationales = answer['rationales'] is Map
        ? Map<String, dynamic>.from(answer['rationales'] as Map)
        : <String, dynamic>{};
    final selected = answer['selected_option_key']?.toString();
    final correct = answer['correct_option_key']?.toString();

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('سؤال ${index + 1}',
                style: const TextStyle(
                    color: RaqtivaColors.gold,
                    fontWeight: FontWeight.w900)),
            const SizedBox(height: 7),
            Text(answer['prompt']?.toString() ?? '',
                style: const TextStyle(fontWeight: FontWeight.w800, height: 1.9)),
            const SizedBox(height: 8),
            for (final option in options)
              Container(
                margin: const EdgeInsets.symmetric(vertical: 4),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: option['key'].toString() == correct
                        ? RaqtivaColors.gold
                        : Colors.white12,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${option['key']}. ${option['text']}'
                      '${option['key'].toString() == correct ? '  ✓ پاسخ صحیح' : ''}'
                      '${option['key'].toString() == selected && selected != correct ? '  · انتخاب شما' : ''}',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    if (rationales[option['key'].toString()] != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 5),
                        child: Text(
                          rationales[option['key'].toString()].toString(),
                          style: const TextStyle(height: 1.8),
                        ),
                      ),
                  ],
                ),
              ),
            if ((answer['explanation']?.toString() ?? '').isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'جمع‌بندی: ${answer['explanation']}',
                  style: const TextStyle(height: 1.9),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _AcademyDetailPage extends StatelessWidget {
  const _AcademyDetailPage({required this.api, required this.content});

  final LeagueApi api;
  final Map<String, dynamic> content;

  String _confidenceLabel(String? value) {
    switch (value) {
      case 'high':
        return 'اطمینان علمی: بالا';
      case 'medium':
        return 'اطمینان علمی: متوسط';
      case 'low':
        return 'نیازمند بررسی بیشتر';
      default:
        return '';
    }
  }

  String _sourceTypeLabel(String? value) {
    switch (value) {
      case 'law':
        return 'قانون';
      case 'bylaw':
        return 'آیین‌نامه';
      case 'circular':
        return 'بخشنامه';
      case 'ruling':
        return 'رأی یا نظریه';
      default:
        return 'سایر منابع';
    }
  }

  Widget _sourceLink(BuildContext context, String rawUrl) {
    final uri = Uri.tryParse(rawUrl.trim());
    final valid = uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty;
    return InkWell(
      onTap: !valid
          ? null
          : () async {
              try {
                final opened = await launchUrl(
                  uri,
                  mode: LaunchMode.externalApplication,
                );
                if (!opened && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('باز کردن پیوند منبع ممکن نشد.')),
                  );
                }
              } catch (_) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('خطا در باز کردن پیوند منبع.')),
                  );
                }
              }
            },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            const Icon(Icons.open_in_new, size: 16, color: RaqtivaColors.gold),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                rawUrl,
                style: const TextStyle(
                  height: 1.8,
                  color: RaqtivaColors.gold,
                  decoration: TextDecoration.underline,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sourceTitle = content['source_title']?.toString() ?? '';
    final sourceUrl = content['source_url']?.toString() ?? '';
    final effectiveDate = content['legal_effective_date']?.toString() ?? '';
    final trapType = content['trap_type']?.toString() ?? '';
    final confidence = _confidenceLabel(content['confidence']?.toString());
    final objectives = content['learning_objectives'] is List
        ? (content['learning_objectives'] as List)
            .map((item) => item.toString())
            .where((item) => item.trim().isNotEmpty)
            .toList()
        : <String>[];
    final sources = content['sources'] is List
        ? (content['sources'] as List)
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList()
        : <Map<String, dynamic>>[];

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: Text(content['title']?.toString() ?? 'آکادمی'),
        ),
        body: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            Text(
              content['summary']?.toString() ?? '',
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                height: 1.8,
              ),
            ),
            if (trapType.isNotEmpty || confidence.isNotEmpty) ...[
              const SizedBox(height: 14),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (trapType.isNotEmpty)
                        Text('نوع تله مالیاتی: $trapType',
                            style: const TextStyle(height: 1.8)),
                      if (confidence.isNotEmpty)
                        Text(confidence,
                            style: const TextStyle(
                              color: RaqtivaColors.gold,
                              fontWeight: FontWeight.w800,
                            )),
                    ],
                  ),
                ),
              ),
            ],
            if (objectives.isNotEmpty) ...[
              const SizedBox(height: 14),
              const Text('پس از مطالعه باید بتوانید:',
                  style: TextStyle(fontWeight: FontWeight.w900)),
              const SizedBox(height: 6),
              for (final objective in objectives)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.check_circle_outline,
                          size: 18, color: RaqtivaColors.gold),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(objective,
                            style: const TextStyle(height: 1.8)),
                      ),
                    ],
                  ),
                ),
            ],
            const Divider(height: 30),
            SelectableText(
              content['body']?.toString() ?? '',
              style: const TextStyle(height: 2, fontSize: 14),
            ),
            const SizedBox(height: 20),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'سنجش یادگیری',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'به سؤال‌های چهارگزینه‌ای پاسخ دهید؛ نتیجه خلاصه برای همه و تحلیل گزینه‌ها برای کاربران دارای اشتراک فعال نمایش داده می‌شود.',
                      style: TextStyle(height: 1.8),
                    ),
                    const SizedBox(height: 10),
                    FilledButton.icon(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => _AcademyQuizPage(
                              api: api,
                              slug: content['slug']?.toString() ?? '',
                              title: content['title']?.toString() ?? 'آزمون آکادمی',
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.quiz_outlined),
                      label: const Text('شروع آزمون آموزشی'),
                    ),
                  ],
                ),
              ),
            ),
            if (sourceTitle.isNotEmpty ||
                sourceUrl.isNotEmpty ||
                effectiveDate.isNotEmpty ||
                sources.isNotEmpty) ...[
              const Divider(height: 30),
              const Text(
                'منابع و اعتبار حقوقی',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
              ),
              if (sourceTitle.isNotEmpty || sourceUrl.isNotEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('منبع معرفی‌شده در درس',
                            style: TextStyle(
                                color: RaqtivaColors.gold,
                                fontWeight: FontWeight.w800)),
                        if (sourceTitle.isNotEmpty) Text(sourceTitle),
                        if (sourceUrl.isNotEmpty)
                          _sourceLink(context, sourceUrl),
                        if (effectiveDate.isNotEmpty)
                          Text('تاریخ اثر/اعتبار: ${RaqtivaDate.format(effectiveDate)}'),
                      ],
                    ),
                  ),
                ),
              for (final source in sources)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                _sourceTypeLabel(
                                    source['source_type']?.toString()),
                                style: const TextStyle(
                                  color: RaqtivaColors.gold,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            if (source['is_primary'] == true)
                              const RaqtivaGoldBadge('منبع اصلی'),
                          ],
                        ),
                        const SizedBox(height: 5),
                        Text(source['title']?.toString() ?? '',
                            style:
                                const TextStyle(fontWeight: FontWeight.w700)),
                        if ((source['citation']?.toString() ?? '').isNotEmpty)
                          Text('استناد: ${source['citation']}'),
                        if ((source['url']?.toString() ?? '').isNotEmpty)
                          _sourceLink(context, source['url'].toString()),
                        if ((source['published_on']?.toString() ?? '').isNotEmpty)
                          Text('تاریخ انتشار: ${RaqtivaDate.format(source['published_on'])}'),
                        if ((source['effective_from']?.toString() ?? '').isNotEmpty)
                          Text('شروع اعتبار: ${RaqtivaDate.format(source['effective_from'])}'),
                        if ((source['effective_until']?.toString() ?? '').isNotEmpty)
                          Text('پایان اعتبار: ${RaqtivaDate.format(source['effective_until'])}'),
                        if ((source['notes']?.toString() ?? '').isNotEmpty)
                          Text(source['notes'].toString(),
                              style: const TextStyle(height: 1.8)),
                      ],
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _BazaarSubscriptionPage extends StatefulWidget {
  const _BazaarSubscriptionPage({required this.api});
  final LeagueApi api;

  @override
  State<_BazaarSubscriptionPage> createState() => _BazaarSubscriptionPageState();
}

class _BazaarSubscriptionPageState extends State<_BazaarSubscriptionPage> {
  bool _loading = true;
  bool _busy = false;
  bool _connected = false;
  bool _connecting = false;
  String? _error;
  List<dynamic> _plans = [];
  Map<String, dynamic> _subscription = const {'active': false};

  @override
  void initState() {
    super.initState();
    _refresh();
    if (_bazaarBillingEnabled) {
      _connectAndRestore();
    }
  }

  @override
  void dispose() {
    if (_connected) {
      BazaarPoolakeyBridge.disconnect().catchError((_) {});
    }
    super.dispose();
  }

  String? _skuFor(Map<String, dynamic> plan) {
    switch (plan['period']?.toString()) {
      case 'monthly':
        return 'raqtiva_monthly';
      case 'quarterly':
        return 'raqtiva_quarterly';
      case 'annual':
        return 'raqtiva_annual';
      default:
        return null;
    }
  }

  String _money(dynamic value) {
    final n = int.tryParse(value?.toString() ?? '') ?? 0;
    return n.toString().replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (match) => ',',
    );
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await Future.wait<dynamic>([
        widget.api.request('payments/plans/'),
        widget.api.request('payments/subscription/me/'),
      ]);
      if (!mounted) return;
      final rawPlans = data[0] is List
          ? data[0] as List
          : data[0] is Map && (data[0] as Map)['results'] is List
              ? (data[0] as Map)['results'] as List
              : null;
      if (rawPlans == null || data[1] is! Map) {
        throw Exception('پاسخ طرح‌ها یا وضعیت اشتراک معتبر نیست.');
      }
      setState(() {
        _plans = rawPlans.whereType<Map>().toList();
        _subscription = Map<String, dynamic>.from(data[1] as Map);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  Future<void> _connect() async {
    if (!_bazaarBillingEnabled || _connected || _connecting) return;
    setState(() {
      _connecting = true;
      _error = null;
    });
    final connectionResult = Completer<bool>();
    try {
      await BazaarPoolakeyBridge.connect(
        onConnected: () {
          if (mounted) {
            setState(() {
              _connected = true;
              _connecting = false;
            });
          }
          if (!connectionResult.isCompleted) connectionResult.complete(true);
        },
        onFailed: () {
          if (mounted) {
            setState(() {
              _connected = false;
              _connecting = false;
              _error = 'اتصال به برنامه کافه‌بازار برقرار نشد.';
            });
          }
          if (!connectionResult.isCompleted) connectionResult.complete(false);
        },
        onDisconnected: () {
          if (mounted) {
            setState(() {
              _connected = false;
              _connecting = false;
            });
          }
          if (!connectionResult.isCompleted) connectionResult.complete(false);
        },
      );
      final connected = await connectionResult.future.timeout(const Duration(seconds: 15));
      if (!connected) throw Exception('اتصال به کافه‌بازار برقرار نشد.');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _connecting = false;
        _connected = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _connectAndRestore() async {
    await _connect();
    if (mounted && _connected) {
      await _restore();
    }
  }

  Future<void> _purchase(String sku) async {
    if (!mounted || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (!_connected) await _connect();
      if (!_connected) {
        throw Exception('ابتدا اتصال کافه‌بازار را برقرار کنید.');
      }
      final purchase = await BazaarPoolakeyBridge.subscribe(sku);
      if (purchase['purchased'] != true) {
        throw Exception('وضعیت خرید در کافه‌بازار تأیید نشد.');
      }
      final verification = await widget.api.requestPost(
        'payments/' + 'bazaar/verify/',
        {
          'product_id': purchase['product_id'],
          'purchase_token': purchase['purchase_token'],
        },
      );
      if (verification is! Map || verification['verified'] != true) {
        throw Exception('خرید از سوی سرور کافه‌بازار تأیید نشد.');
      }
      await _refresh();
      if (mounted) {
        final activated = verification['activated'] == true;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              activated
                  ? 'خرید تأیید شد و اشتراک فعال است.'
                  : 'خرید تأیید شد، اما دوره اعتبار آن پایان یافته و اشتراک فعالی ایجاد نشد.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString().replaceFirst('Exception: ', '');
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore() async {
    if (!mounted || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (!_connected) await _connect();
      if (!_connected) {
        throw Exception('اتصال کافه‌بازار برای بازیابی خرید برقرار نشد.');
      }
      final inventory = await BazaarPoolakeyBridge.restore();
      final purchases = inventory
          .where((item) => item['purchased'] == true)
          .map((item) => {
                'product_id': item['product_id'],
                'purchase_token': item['purchase_token'],
              })
          .toList();
      if (purchases.isEmpty) {
        await _refresh();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('خرید فعالی برای بازیابی پیدا نشد.')),
          );
        }
        return;
      }
      final result = await widget.api.requestPost(
        'payments/' + 'bazaar/restore/',
        {'purchases': purchases},
      );
      await _refresh();
      if (mounted) {
        final restoredItems = result is Map && result['restored'] is List
            ? (result['restored'] as List)
            : const <dynamic>[];
        final activeRestored = restoredItems
            .where((item) => item is Map && item['active'] == true)
            .length;
        final inactiveRestored = restoredItems
            .where((item) => item is Map && item['active'] != true)
            .length;
        final rejected = result is Map && result['rejected'] is List
            ? (result['rejected'] as List).length
            : 0;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'اشتراک فعال بازیابی‌شده: $activeRestored؛ '
              'خرید تأییدشده اما غیرفعال/منقضی: $inactiveRestored؛ '
              'موارد ردشده: $rejected. وضعیت نهایی از سرور به‌روزرسانی شد.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString().replaceFirst('Exception: ', '');
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = _subscription['active'] == true;
    final planName = _subscription['plan']?.toString() ?? 'اشتراک ویژه';
    final endsAt = RaqtivaDate.format(_subscription['ends_at']);
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 20),
      children: [
        if (_error != null)
          Card(
            color: const Color(0xFF542B32),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(_error!, style: const TextStyle(color: Colors.white)),
            ),
          ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              children: [
                Icon(
                  active ? Icons.verified_rounded : Icons.workspace_premium_outlined,
                  size: 42,
                  color: RaqtivaColors.gold,
                ),
                const SizedBox(height: 10),
                Text(
                  active ? 'اشتراک شما فعال است' : 'وضعیت اشتراک',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 8),
                if (_loading)
                  const CircularProgressIndicator()
                else
                  Text(
                    active
                        ? 'طرح: $planName\nشروع اشتراک: ${RaqtivaDate.format(_subscription['starts_at'])}\nاعتبار تا: $endsAt'
                        : 'در حال حاضر اشتراک فعالی برای این حساب ثبت نشده است.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(height: 1.8),
                  ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _loading || _busy ? null : _refresh,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('به‌روزرسانی وضعیت'),
                ),
              ],
            ),
          ),
        ),
        if (!_bazaarBillingEnabled)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'خرید و بازیابی اشتراک کافه‌بازار فقط در نسخه مخصوص کافه‌بازار فعال است. این نسخه برای حفظ سازگاری انتشار گوگل‌پلی، بدون SDK پرداخت بازار ساخته می‌شود.',
                textAlign: TextAlign.center,
                style: TextStyle(height: 1.8),
              ),
            ),
          )
        else ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'خرید اشتراک از کافه‌بازار',
                    style: TextStyle(fontWeight: FontWeight.w900, color: Color(0xFFFFE4A8)),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _connected
                        ? 'اتصال به کافه‌بازار برقرار است.'
                        : _connecting
                            ? 'در حال اتصال به کافه‌بازار…'
                            : 'برای خرید، برنامه کافه‌بازار باید روی دستگاه نصب و وارد حساب شده باشد.',
                    style: const TextStyle(height: 1.7),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _busy || _connecting ? null : _restore,
                    icon: const Icon(Icons.restore_rounded),
                    label: const Text('بازیابی خریدهای قبلی'),
                  ),
                ],
              ),
            ),
          ),
          if (!_loading && _error == null && _plans.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    const Icon(Icons.credit_card_off_rounded,
                        size: 30, color: RaqtivaColors.muted),
                    const SizedBox(height: 8),
                    const Text(
                      'هنوز طرح فعالی برای خرید ثبت نشده است. فهرست طرح‌ها پس از تنظیم و فعال‌سازی در سامانه نمایش داده می‌شود.',
                      textAlign: TextAlign.center,
                      style: TextStyle(height: 1.8),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: _loading || _busy ? null : _refresh,
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('تلاش دوباره'),
                    ),
                  ],
                ),
              ),
            ),
          for (final raw in _plans)
            Builder(builder: (context) {
              final plan = Map<String, dynamic>.from(raw as Map);
              final sku = _skuFor(plan);
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      const Icon(Icons.workspace_premium_rounded, color: RaqtivaColors.gold, size: 30),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(plan['title']?.toString() ?? 'اشتراک',
                                style: const TextStyle(fontWeight: FontWeight.w900)),
                            Text(
                              '${plan['duration_days']} روز · ${_money(plan['price_irr'])} ریال',
                              style: const TextStyle(color: Colors.white70),
                            ),
                          ],
                        ),
                      ),
                      FilledButton(
                        onPressed: _busy || _loading || sku == null
                            ? null
                            : () => _purchase(sku),
                        child: const Text('خرید'),
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ],
    );
  }
}

class _SubscriptionStatusPage extends StatefulWidget {
  const _SubscriptionStatusPage({required this.api});

  final LeagueApi api;

  @override
  State<_SubscriptionStatusPage> createState() =>
      _SubscriptionStatusPageState();
}

class _SubscriptionStatusPageState extends State<_SubscriptionStatusPage> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic> _subscription = const {'active': false};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await widget.api
          .request('payments/subscription/me/')
          .timeout(const Duration(seconds: 15));
      if (result is! Map) {
        throw Exception('پاسخ وضعیت اشتراک از سرور معتبر نیست.');
      }
      if (!mounted) return;
      setState(() {
        _subscription = Map<String, dynamic>.from(result);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = _subscription['active'] == true;
    final rawPlan = _subscription['plan'];
    final planTitle = rawPlan is Map
        ? rawPlan['title']?.toString()
        : rawPlan?.toString();
    final endsAt = RaqtivaDate.format(_subscription['ends_at']);

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 18),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              children: [
                Icon(
                  active ? Icons.verified_rounded : Icons.workspace_premium_outlined,
                  size: 44,
                  color: RaqtivaColors.gold,
                ),
                const SizedBox(height: 12),
                Text(
                  active ? 'اشتراک شما فعال است' : 'وضعیت اشتراک',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 8),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: CircularProgressIndicator(),
                  )
                else if (_error != null)
                  Text(_error!, textAlign: TextAlign.center)
                else ...[
                  Text(
                    active
                        ? 'دسترسی محتوای اختصاصی برای این حساب فعال است.'
                        : 'در حال حاضر اشتراک فعالی برای این حساب ثبت نشده است.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(height: 1.8),
                  ),
                  if (active && planTitle != null && planTitle.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text('طرح: $planTitle'),
                    ),
                  if (active && endsAt.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Text('شروع اشتراک: ${RaqtivaDate.format(_subscription['starts_at'])}\\nاعتبار تا: $endsAt'),
                    ),
                ],
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: _loading ? null : _load,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('به‌روزرسانی وضعیت'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}


class _AcademyQuizPage extends StatefulWidget {
  const _AcademyQuizPage({
    required this.api,
    required this.slug,
    required this.title,
  });

  final LeagueApi api;
  final String slug;
  final String title;

  @override
  State<_AcademyQuizPage> createState() => _AcademyQuizPageState();
}

class _AcademyQuizPageState extends State<_AcademyQuizPage> {
  bool _loading = true;
  bool _submitting = false;
  String? _error;
  List<Map<String, dynamic>> _questions = [];
  final Map<String, String> _selected = {};
  Map<String, dynamic>? _result;
  Map<String, dynamic>? _review;
  bool _reviewLocked = false;
  bool _retryingReview = false;
  String? _reviewError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final response = await widget.api
          .request('academy/content/${Uri.encodeComponent(widget.slug)}/quiz/')
          .timeout(const Duration(seconds: 15));
      if (response is! Map || response['questions'] is! List) {
        throw Exception('ساختار آزمون دریافتی معتبر نیست.');
      }
      if (!mounted) return;
      setState(() {
        _questions = (response['questions'] as List)
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  Future<void> _submit() async {
    if (_submitting || _questions.isEmpty) return;
    setState(() => _submitting = true);
    try {
      final response = await widget.api.requestPost(
        'academy/content/${Uri.encodeComponent(widget.slug)}/quiz/',
        {
          'answers': _selected.entries
              .map((entry) => {
                    'question_id': entry.key,
                    'selected_option_key': entry.value,
                  })
              .toList(),
        },
      );
      if (response is! Map || response['review_url'] == null) {
        throw Exception('نتیجه آزمون از سرور معتبر نیست.');
      }
      final result = Map<String, dynamic>.from(response);
      // Persist the successful submission in the UI before requesting the
      // optional premium review. A review/network failure must never invite
      // the user to submit the same quiz a second time.
      if (!mounted) return;
      setState(() {
        _result = result;
        _submitting = false;
        _reviewError = null;
      });

      Map<String, dynamic>? reviewData;
      var reviewLocked = false;
      String? reviewError;
      try {
        final review = await widget.api.request(
          response['review_url'].toString().replaceFirst('/api/v1/', ''),
        );
        if (review is! Map) throw Exception('تحلیل پاسخ‌ها دریافت نشد.');
        reviewData = Map<String, dynamic>.from(review);
      } on ApiException catch (error) {
        if (error.statusCode == 403) {
          reviewLocked = true;
        } else {
          reviewError = 'نتیجه آزمون ثبت شد؛ دریافت تحلیل با خطا روبه‌رو شد. بعداً دوباره تلاش کنید.';
        }
      } catch (_) {
        reviewError = 'نتیجه آزمون ثبت شد؛ دریافت تحلیل با خطا روبه‌رو شد. بعداً دوباره تلاش کنید.';
      }
      if (!mounted) return;
      setState(() {
        _review = reviewData;
        _reviewLocked = reviewLocked;
        _reviewError = reviewError;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _submitting = false;
      });
    }
  }

  Future<void> _retryReview() async {
    if (_retryingReview || _result == null || _review != null) return;
    final reviewUrl = _result!['review_url']?.toString() ?? '';
    if (reviewUrl.isEmpty) return;

    setState(() {
      _retryingReview = true;
      _reviewError = null;
    });
    Map<String, dynamic>? reviewData;
    var reviewLocked = false;
    String? reviewError;
    try {
      final response = await widget.api.request(
        reviewUrl.replaceFirst('/api/v1/', ''),
      );
      if (response is! Map) throw Exception('تحلیل پاسخ‌ها دریافت نشد.');
      reviewData = Map<String, dynamic>.from(response);
    } on ApiException catch (error) {
      if (error.statusCode == 403) {
        reviewLocked = true;
      } else {
        reviewError = 'نتیجه آزمون ثبت شده است؛ دریافت تحلیل انجام نشد. دوباره تلاش کنید.';
      }
    } catch (_) {
      reviewError = 'نتیجه آزمون ثبت شده است؛ دریافت تحلیل انجام نشد. دوباره تلاش کنید.';
    }
    if (!mounted) return;
    setState(() {
      _review = reviewData;
      _reviewLocked = reviewLocked;
      _reviewError = reviewError;
      _retryingReview = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final answers = _review?['answers'] is List
        ? (_review!['answers'] as List)
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList()
        : <Map<String, dynamic>>[];
    final reviewById = {
      for (final answer in answers) answer['question_id'].toString(): answer,
    };

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text(_error!, textAlign: TextAlign.center),
                    ),
                  )
                : _questions.isEmpty
                    ? const Center(
                        child: Text(
                          'برای این درس هنوز آزمون فعالی منتشر نشده است.',
                          textAlign: TextAlign.center,
                        ),
                      )
                    : ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          if (_result != null)
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  children: [
                                    const Icon(Icons.workspace_premium_outlined,
                                        color: RaqtivaColors.gold, size: 36),
                                    const SizedBox(height: 8),
                                    Text(
                                      '${_result!['correct_answers']} پاسخ صحیح از ${_result!['total_questions']} سؤال',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w900,
                                        fontSize: 17,
                                      ),
                                    ),
                                    Text('درصد پاسخ صحیح: ${_result!['percentage']}٪'),
                                    const Text(
                                      'این نتیجه صرفاً آموزشی است و امتیازی به رتبه لیگ اضافه نمی‌کند.',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(height: 1.8),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          if (_reviewError != null)
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  children: [
                                    Text(_reviewError!,
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(height: 1.8)),
                                    const SizedBox(height: 8),
                                    OutlinedButton.icon(
                                      onPressed: _retryingReview ? null : _retryReview,
                                      icon: _retryingReview
                                          ? const SizedBox(
                                              width: 18,
                                              height: 18,
                                              child: CircularProgressIndicator(strokeWidth: 2),
                                            )
                                          : const Icon(Icons.refresh_rounded),
                                      label: const Text('تلاش دوباره برای دریافت تحلیل'),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          if (_reviewLocked)
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  children: [
                                    const Icon(Icons.lock_outline,
                                        color: RaqtivaColors.gold, size: 30),
                                    const SizedBox(height: 8),
                                    const Text(
                                      'تحلیل تفصیلی پاسخ‌ها، علت رد گزینه‌ها و گزارش تله‌های شخصی برای کاربران دارای اشتراک فعال است.',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(height: 1.8),
                                    ),
                                    const SizedBox(height: 8),
                                    OutlinedButton.icon(
                                      onPressed: () {
                                        Navigator.of(context).push(
                                          MaterialPageRoute<void>(
                                            builder: (_) => Scaffold(
                                              appBar: AppBar(
                                                title: const Text('طرح‌های اشتراک'),
                                              ),
                                              body: (!kIsWeb && _bazaarBillingEnabled)
                                                  ? _BazaarSubscriptionPage(api: widget.api)
                                                  : _ManualSubscriptionPage(api: widget.api),
                                            ),
                                          ),
                                        );
                                      },
                                      icon: const Icon(Icons.workspace_premium_outlined),
                                      label: const Text('مشاهده طرح‌های اشتراک'),
                                    ),
                                    const SizedBox(height: 8),
                                    OutlinedButton.icon(
                                      onPressed: _retryingReview ? null : _retryReview,
                                      icon: _retryingReview
                                          ? const SizedBox(
                                              width: 18,
                                              height: 18,
                                              child: CircularProgressIndicator(strokeWidth: 2),
                                            )
                                          : const Icon(Icons.refresh_rounded),
                                      label: const Text('دریافت تحلیل پس از فعال‌سازی اشتراک'),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          for (var index = 0; index < _questions.length; index++)
                            _buildQuestion(
                              _questions[index],
                              index,
                              reviewById[_questions[index]['id']?.toString()],
                            ),
                          if (_result == null) ...[
                            const SizedBox(height: 12),
                            FilledButton(
                              onPressed: _submitting ? null : _submit,
                              child: _submitting
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    )
                                  : const Text('ثبت پاسخ‌ها و مشاهده نتیجه'),
                            ),
                          ],
                        ],
                      ),
      ),
    );
  }

  Widget _buildQuestion(
    Map<String, dynamic> question,
    int index,
    Map<String, dynamic>? review,
  ) {
    final id = question['id']?.toString() ?? '';
    final options = question['options'] is List
        ? (question['options'] as List)
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList()
        : <Map<String, dynamic>>[];
    final rationales = review?['rationales'] is Map
        ? Map<String, dynamic>.from(review!['rationales'] as Map)
        : <String, dynamic>{};
    final correctKey = review?['correct_option_key']?.toString();
    final selectedKey = review?['selected_option_key']?.toString() ?? _selected[id];

    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'سؤال ${index + 1}',
              style: const TextStyle(
                color: RaqtivaColors.gold,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              question['prompt']?.toString() ?? '',
              style: const TextStyle(fontWeight: FontWeight.w800, height: 1.9),
            ),
            const SizedBox(height: 8),
            for (final option in options)
              if (review == null && _result == null)
                RadioListTile<String>(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(option['text']?.toString() ?? '',
                      style: const TextStyle(height: 1.7)),
                  value: option['key'].toString(),
                  groupValue: _selected[id],
                  activeColor: RaqtivaColors.gold,
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() => _selected[id] = value);
                  },
                )
              else if (review == null)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(option['text']?.toString() ?? '',
                      style: const TextStyle(height: 1.7)),
                  subtitle: option['key'].toString() == selectedKey
                      ? const Text('گزینه انتخاب‌شده شما')
                      : null,
                )
              else
                Container(
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: option['key'].toString() == correctKey
                          ? RaqtivaColors.gold
                          : Colors.white12,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${option['key']}. ${option['text']}'
                        '${option['key'].toString() == correctKey ? '  ✓ پاسخ صحیح' : ''}'
                        '${option['key'].toString() == selectedKey && selectedKey != correctKey ? '  · انتخاب شما' : ''}',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      if (rationales[option['key'].toString()] != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 5),
                          child: Text(
                            rationales[option['key'].toString()].toString(),
                            style: const TextStyle(height: 1.8),
                          ),
                        ),
                    ],
                  ),
                ),
            if (review != null &&
                (review['explanation']?.toString() ?? '').isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'جمع‌بندی: ${review['explanation']}',
                  style: const TextStyle(height: 1.9),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
