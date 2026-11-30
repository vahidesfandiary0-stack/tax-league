import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tax_league/main.dart';

void main() {
  testWidgets('RAQTIVA application root renders its splash screen',
      (tester) async {
    await tester.pumpWidget(const TaxLeagueApp());

    expect(find.byType(MaterialApp), findsOneWidget);
    expect(find.byType(Scaffold), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
