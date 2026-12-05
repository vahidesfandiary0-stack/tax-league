import 'package:flutter_test/flutter_test.dart';
import '../lib/utils/persian_date.dart';

void main() {
  test('converts Gregorian dates to Jalali dates', () {
    expect(RaqtivaDate.format('2026-03-21'), '۱۴۰۵/۰۱/۰۱');
    expect(RaqtivaDate.format('2025-03-20'), '۱۴۰۳/۱۲/۳۰');
  });

  test('keeps date-only values stable and formats timestamps in Persian', () {
    expect(RaqtivaDate.format('2026-12-05'), '۱۴۰۵/۰۹/۱۴');
    expect(RaqtivaDate.persianDigits('2026-12-05'), '۲۰۲۶-۱۲-۰۵');
  });

  test('handles empty and non-date values safely', () {
    expect(RaqtivaDate.format(null), '—');
    expect(RaqtivaDate.format(''), '—');
    expect(RaqtivaDate.format('نامشخص'), 'نامشخص');
  });
}
