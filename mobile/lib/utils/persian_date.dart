/// Persian (Jalali) date presentation helpers for the RAQTIVA client.
/// API values remain Gregorian; conversion happens only at the UI boundary.
abstract final class RaqtivaDate {
  static const _digits = <String>['۰','۱','۲','۳','۴','۵','۶','۷','۸','۹'];

  static String persianDigits(String value) => value.replaceAllMapped(
        RegExp(r'[0-9]'),
        (m) => _digits[int.parse(m[0]!)],
      );

  static String _latinDigits(String value) => value.replaceAllMapped(
        RegExp(r'[۰-۹]'),
        (m) => (_digits.indexOf(m[0]!)).toString(),
      );

  static (int, int, int) _gregorianToJalali(int gy, int gm, int gd) {
    const monthDays = <int>[31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
    gy -= 1600;
    gm -= 1;
    gd -= 1;
    final leap = gy % 4 == 0 && (gy % 100 != 0 || gy % 400 == 0);
    var dayNo = 365 * gy +
        (gy + 3) ~/ 4 -
        (gy + 99) ~/ 100 +
        (gy + 399) ~/ 400;
    for (var i = 0; i < gm; i++) {
      dayNo += monthDays[i];
    }
    if (gm > 1 && leap) dayNo++;
    dayNo += gd;

    var jDayNo = dayNo - 79;
    final cycles = jDayNo ~/ 12053;
    jDayNo %= 12053;
    var jy = 979 + 33 * cycles + 4 * (jDayNo ~/ 1461);
    jDayNo %= 1461;
    if (jDayNo >= 366) {
      jy += (jDayNo - 1) ~/ 365;
      jDayNo = (jDayNo - 1) % 365;
    }
    final jm = jDayNo < 186 ? 1 + jDayNo ~/ 31 : 7 + (jDayNo - 186) ~/ 30;
    final jd = 1 + (jDayNo < 186 ? jDayNo % 31 : (jDayNo - 186) % 30);
    return (jy, jm, jd);
  }

  /// Converts a Jalali date entered by the user to the ISO Gregorian API format.
  /// Invalid or empty input returns null instead of silently changing the value.
  static String? toGregorianIso(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    final match = RegExp(r'^(\\d{4})[/-](\\d{1,2})[/-](\\d{1,2})  /// Date-only values are kept timezone-neutral to avoid shifting the day.
  static String format(Object? value, {bool withTime = false}) {
    if (value == null) return '—';
    final raw = value.toString().trim();
    if (raw.isEmpty) return '—';
    final dateOnly = RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(raw);
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return persianDigits(raw);
    final date = dateOnly ? parsed : parsed.toLocal();
    final (year, month, day) =
        _gregorianToJalali(date.year, date.month, date.day);
    final result = '${year.toString().padLeft(4, '0')}/'
        '${month.toString().padLeft(2, '0')}/'
        '${day.toString().padLeft(2, '0')}';
    if (!withTime || dateOnly) return persianDigits(result);
    final time = '${date.hour.toString().padLeft(2, '0')}:'
        '${date.minute.toString().padLeft(2, '0')}';
    return persianDigits('$result  $time');
  }
}
)
        .firstMatch(value.trim());
    if (match == null) return null;
    final jy = int.parse(match.group(1)!);
    final jm = int.parse(match.group(2)!);
    final jd = int.parse(match.group(3)!);
    if (jm < 1 || jm > 12 || jd < 1 || jd > (jm <= 6 ? 31 : jm <= 11 ? 30 : 30)) {
      return null;
    }
    var day = DateTime(jy + 621, 1, 1);
    final end = DateTime(jy + 622, 1, 1);
    while (day.isBefore(end)) {
      final converted = _gregorianToJalali(day.year, day.month, day.day);
      if (converted.$1 == jy && converted.$2 == jm && converted.$3 == jd) {
        return '${day.year.toString().padLeft(4, '0')}-'
            '${day.month.toString().padLeft(2, '0')}-'
            '${day.day.toString().padLeft(2, '0')}';
      }
      day = day.add(const Duration(days: 1));
    }
    return null;
  }

  /// Formats an ISO date or timestamp as a Jalali date, with Persian digits.
  /// Date-only values are kept timezone-neutral to avoid shifting the day.
  static String format(Object? value, {bool withTime = false}) {
    if (value == null) return '—';
    final raw = value.toString().trim();
    if (raw.isEmpty) return '—';
    final dateOnly = RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(raw);
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return persianDigits(raw);
    final date = dateOnly ? parsed : parsed.toLocal();
    final (year, month, day) =
        _gregorianToJalali(date.year, date.month, date.day);
    final result = '${year.toString().padLeft(4, '0')}/'
        '${month.toString().padLeft(2, '0')}/'
        '${day.toString().padLeft(2, '0')}';
    if (!withTime || dateOnly) return persianDigits(result);
    final time = '${date.hour.toString().padLeft(2, '0')}:'
        '${date.minute.toString().padLeft(2, '0')}';
    return persianDigits('$result  $time');
  }
}
