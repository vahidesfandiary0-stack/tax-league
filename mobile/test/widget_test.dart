import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tax_league/main.dart';

void main() {
  group('display name validation', () {
    test('requires at least two words', () {
      expect(isValidDisplayName('علی'), isFalse);
      expect(isValidDisplayName(''), isFalse);
      expect(isValidDisplayName('علی رضایی'), isTrue);
    });

    test('normalizes repeated whitespace before validation', () {
      expect(normalizeDisplayName('  علی   رضایی  '), 'علی رضایی');
      expect(isValidDisplayName('  علی   رضایی  '), isTrue);
    });
  });

  testWidgets('RAQTIVA application root renders its splash screen',
      (tester) async {
    await tester.pumpWidget(const TaxLeagueApp());

    expect(find.byType(MaterialApp), findsOneWidget);
    expect(find.byType(Scaffold), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
