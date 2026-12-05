/// Persian (Jalali) date presentation helpers for the RAQTIVA client.
/// API values remain Gregorian; conversion happens only at the UI boundary.
abstract final class RaqtivaDate {
  static const _digits = <String>['۰','۱','۲','۳','۴','۵','۶','۷','۸','۹'];
  static String persianDigits(String value) => value.replaceAllMapped(RegExp(r'[0-9]'), (m) => _digits[int.parse(m[0]!)]);
  static String _latinDigits(String value) => value.replaceAllMapped(RegExp(r'[۰-۹]'), (m) => _digits.indexOf(m[0]!).toString());

  static (int, int, int) _gregorianToJalali(int gy, int gm, int gd) {
    const md = <int>[31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
    gy -= 1600; gm--; gd--;
    final leap = gy % 4 == 0 && (gy % 100 != 0 || gy % 400 == 0);
    var n = 365 * gy + (gy + 3) ~/ 4 - (gy + 99) ~/ 100 + (gy + 399) ~/ 400;
    for (var i = 0; i < gm; i++) { n += md[i]; }
    if (gm > 1 && leap) n++;
    n += gd;
    var j = n - 79;
    final cycles = j ~/ 12053; j %= 12053;
    var jy = 979 + 33 * cycles + 4 * (j ~/ 1461); j %= 1461;
    if (j >= 366) { jy += (j - 1) ~/ 365; j = (j - 1) % 365; }
    final jm = j < 186 ? 1 + j ~/ 31 : 7 + (j - 186) ~/ 30;
    final jd = 1 + (j < 186 ? j % 31 : (j - 186) % 30);
    return (jy, jm, jd);
  }

  /// Convert a Jalali date entered by the user to the Gregorian API format.
  static String? toGregorianIso(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    final normalized = _latinDigits(value.trim());
    final m = RegExp(r'^(\d{4})[/-](\d{1,2})[/-](\d{1,2})$').firstMatch(normalized);
    if (m == null) return null;
    final jy = int.parse(m.group(1)!);
    final jm = int.parse(m.group(2)!);
    final jd = int.parse(m.group(3)!);
    if (jm < 1 || jm > 12 || jd < 1 || jd > (jm <= 6 ? 31 : 30)) return null;
    var day = DateTime(jy + 621, 1, 1);
    final end = DateTime(jy + 622, 1, 1);
    while (day.isBefore(end)) {
      final j = _gregorianToJalali(day.year, day.month, day.day);
      if (j.$1 == jy && j.$2 == jm && j.$3 == jd) {
        return '\${day.year.toString().padLeft(4, '0')}-'
            '\${day.month.toString().padLeft(2, '0')}-'
            '\${day.day.toString().padLeft(2, '0')}';
      }
      day = day.add(const Duration(days: 1));
    }
    return null;
  }

  /// Date-only values are timezone-neutral; timestamps are converted to local time.
  static String format(Object? value, {bool withTime = false}) {
    if (value == null) return '—';
    final raw = value.toString().trim();
    if (raw.isEmpty) return '—';
    final onlyDate = RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(raw);
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return persianDigits(raw);
    final d = onlyDate ? parsed : parsed.toLocal();
    final j = _gregorianToJalali(d.year, d.month, d.day);
    final date = '\${j.$1.toString().padLeft(4, '0')}/'
        '\${j.$2.toString().padLeft(2, '0')}/'
        '\${j.$3.toString().padLeft(2, '0')}';
    if (!withTime || onlyDate) return persianDigits(date);
    return persianDigits('$date  \${d.hour.toString().padLeft(2, '0')}:'
        '\${d.minute.toString().padLeft(2, '0')}');
  }
}
