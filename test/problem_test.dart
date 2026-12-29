import 'package:alcohol_neon/core/error_words.dart';
import 'package:alcohol_neon/core/problem.dart';
import 'package:alcohol_neon/networking/api_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Screens pick their words by [Problem.code] (see ErrorWords), never from
/// the server's title or detail.
void main() {
  group('Problem.code', () {
    test('is the last part of a zinc problem type', () {
      const p = Problem(
        type:
            'https://api.zinc.alcohol.pichu.cluster.atomi.cloud'
            '/docs/pichu/alcohol/zinc/main/v1/tier_insufficient',
        title: 'Tier Insufficient',
        status: 400,
        detail: '',
      );
      expect(p.code, 'tier_insufficient');
      expect(ErrorWords.of(p).scenario, ErrorScenario.planLimit);
    });

    test('is the type itself for a problem made on the phone', () {
      expect(Problem.local('x', type: 'neon:nfc').code, 'neon:nfc');
    });

    test('is empty for ASP.NET\'s own types; a crash reads server_error', () {
      const crash = Problem(
        type: 'https://tools.ietf.org/html/rfc9110#section-15.6.1',
        title: 'An error occurred while processing your request.',
        status: 500,
      );
      expect(crash.code, '');
      expect(crash.codeLabel, 'server_error');
      const bad = Problem(
        type: 'https://tools.ietf.org/html/rfc9110#section-15.5.1',
        title: 'One or more validation errors occurred.',
        status: 400,
      );
      expect(bad.code, '');
      expect(bad.codeLabel, isNull);
    });

    test('is empty for about:blank', () {
      const p = Problem(type: 'about:blank', title: 'Error', status: 500);
      expect(p.code, '');
    });

    test('a too-big file has its own words, not a wrong file type', () {
      Problem of(String id) => Problem(
        type: 'https://zinc.test/docs/pichu/alcohol/zinc/main/v1/$id',
        title: 'x',
        status: 400,
      );
      final big = ErrorWords.of(of('file_too_large'));
      final ext = ErrorWords.of(of('invalid_file_ext'));
      expect(big.headline, 'That file is too big');
      expect(ext.headline, isNot(big.headline));
    });
  });

  group('ApiClient error bodies', () {
    const nginx404 =
        '<html>\r\n<head><title>404 Not Found</title></head>\r\n<body>\r\n'
        '<center><h1>404 Not Found</h1></center>\r\n<hr><center>nginx</center>'
        '\r\n</body>\r\n</html>\r\n';

    ApiClient client(http.Response res) => ApiClient(
      baseUrl: Uri.parse('https://zinc.test'),
      tokenProvider: () async => 'token',
      client: MockClient((_) async => res),
    );

    Problem problemOf(Result<Object?> r) => switch (r) {
      Err(:final problem) => problem,
      Ok() => fail('expected an error'),
    };

    test('a proxy HTML page never reaches the user verbatim', () async {
      final api = client(
        http.Response(nginx404, 404, headers: {'content-type': 'text/html'}),
      );
      for (final r in [
        await api.get('/api/v1.0/Habit/h1', (j) => j),
        await api.delete('/api/v1.0/Habit/h1'),
      ]) {
        final p = problemOf(r);
        expect(p.status, 404);
        final w = ErrorWords.of(p, thing: 'habit');
        expect(w.scenario, ErrorScenario.gone);
        for (final text in [w.headline, w.line]) {
          expect(text, isNot(contains('<')));
          expect(text, isNot(contains('nginx')));
        }
      }
    });

    test('zinc RFC 7807 problems still pass through', () async {
      final api = client(
        http.Response(
          '{"title":"Habit limit","status":402,"detail":"Your free plan allows up to 2 habits."}',
          402,
          headers: {'content-type': 'application/problem+json'},
        ),
      );
      final p = problemOf(await api.get('/x', (j) => j));
      expect(p.status, 402);
      // Kept for the log and Details, never shown as the card's words.
      expect(p.detail, 'Your free plan allows up to 2 habits.');
      expect(ErrorWords.of(p).headline, isNot(contains('free plan')));
    });
  });
}
