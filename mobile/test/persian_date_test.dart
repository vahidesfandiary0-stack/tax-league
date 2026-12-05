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

  test('converts Jalali dates entered in the editor to Gregorian API dates', () {
    expect(RaqtivaDate.toGregorianIso('۱۴۰۵/۰۱/۰۱'), '2026-03-21');
    expect(RaqtivaDate.toGregorianIso('1405/01/01'), '2026-03-21');
    expect(RaqtivaDate.toGregorianIso('1403/12/30'), '2025-03-20');
    expect(RaqtivaDate.toGregorianIso('1404/12/30'), isNull);
  });

  test('handles empty and non-date values safely', () {
    expect(RaqtivaDate.format(null), '—');
    expect(RaqtivaDate.format(''), '—');
    expect(RaqtivaDate.format('نامشخص'), 'نامشخص');
  });
}
