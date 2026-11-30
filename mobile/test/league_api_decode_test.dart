import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:tax_league/main.dart';

void main() {
  group('LeagueApi.decode', () {
    final api = LeagueApi();

    test('decodes a valid JSON success response', () {
      final result = api.decode(
        http.Response(
          '{"status":"ok"}',
          200,
          headers: {'content-type': 'application/json'},
        ),
      );

      expect(result, <String, dynamic>{'status': 'ok'});
    });

    test('turns an HTML 404 page into a readable API exception', () {
      final response = http.Response(
        '<!doctype html><html><body>Not Found</body></html>',
        404,
        headers: {'content-type': 'text/html; charset=utf-8'},
      );

      expect(
        () => api.decode(response),
        throwsA(
          isA<ApiException>()
              .having((error) => error.statusCode, 'statusCode', 404)
              .having((error) => error.message, 'message', contains('۴۰۴')),
        ),
      );
    });

    test('does not leak a FormatException for HTML on a success status', () {
      final response = http.Response(
        '<html><body>Proxy error</body></html>',
        200,
        headers: {'content-type': 'text/html'},
      );

      expect(
        () => api.decode(response),
        throwsA(
          isA<ApiException>().having(
            (error) => error.message,
            'message',
            contains('HTML'),
          ),
        ),
      );
    });

    test('keeps the API detail from a JSON error response', () {
      final response = http.Response(
        '{"detail":"ابتدا وارد حساب شوید."}',
        401,
        headers: {'content-type': 'application/json'},
      );

      expect(
        () => api.decode(response),
        throwsA(
          isA<ApiException>()
              .having((error) => error.statusCode, 'statusCode', 401)
              .having(
                (error) => error.message,
                'message',
                'ابتدا وارد حساب شوید.',
              ),
        ),
      );
    });

    test('accepts an empty successful response', () {
      expect(api.decode(http.Response('', 204)), isNull);
    });
  });
}
