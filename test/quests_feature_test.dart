import 'dart:convert';
import 'dart:io';

import 'package:alcohol_neon/config/quests_feature.dart';
import 'package:alcohol_neon/config/stakes_feature.dart';
import 'package:alcohol_neon/networking/api_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// zinc's `GET /Feature` turns friend quests on per landscape; the app keeps
/// the last answer for a cold start.
void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('quests_feature'));
  tearDown(() => dir.deleteSync(recursive: true));

  ApiClient zinc(http.Response Function(http.Request) answer) => ApiClient(
    baseUrl: Uri.parse('https://zinc.test'),
    tokenProvider: () async => fail('the flag is read signed out'),
    client: MockClient((r) async => answer(r)),
  );

  QuestsFeature feature() => QuestsFeature(directory: () async => dir);

  test('on when zinc says so, and kept for the next start', () async {
    final f = feature();
    await f.refresh(
      zinc((r) {
        expect(r.url.path, '/api/v1.0/Feature');
        expect(r.headers.containsKey('Authorization'), isFalse);
        return http.Response(jsonEncode({'quests': true}), 200);
      }),
    );
    expect(f.value, isTrue);

    final next = feature();
    await next.load();
    expect(next.value, isTrue);
  });

  test('an older zinc without the endpoint turns quests off', () async {
    final f = feature()..value = true;
    expect(await f.refresh(zinc((_) => http.Response('', 404))), isFalse);
    expect(f.value, isFalse);
    expect(f.known, isTrue);
  });

  test('known only after an answer, kept or new; the first one notifies '
      'even when it matches the default', () async {
    final f = feature();
    expect(f.known, isFalse);
    var notified = 0;
    f.addListener(() => notified++);
    expect(
      await f.refresh(zinc((_) => http.Response('{"quests":false}', 200))),
      isFalse,
    );
    expect(f.known, isTrue);
    expect(notified, 1);

    final fresh = feature();
    await fresh.load();
    expect(fresh.known, isTrue, reason: 'the kept answer counts');
  });

  test('an answer without the field is off', () async {
    final f = feature()..value = true;
    await f.refresh(zinc((_) => http.Response('{}', 200)));
    expect(f.value, isFalse);
  });

  test('no answer keeps the last one', () async {
    final f = feature();
    await f.refresh(
      zinc((_) => http.Response(jsonEncode({'quests': true}), 200)),
    );
    expect(await f.refresh(zinc((_) => http.Response('', 503))), isNull);
    expect(f.value, isTrue);
    final next = feature();
    await next.load();
    expect(next.value, isTrue);
  });

  test(
    'stakes read their own field: quests on alone leaves stakes off',
    () async {
      final answer = jsonEncode({'quests': true});
      final stakes = StakesFeature(directory: () async => dir);
      await stakes.refresh(zinc((_) => http.Response(answer, 200)));
      expect(stakes.value, isFalse);
      await stakes.refresh(
        zinc((_) => http.Response(jsonEncode({'stakes': true}), 200)),
      );
      expect(stakes.value, isTrue);

      final quests = feature();
      await quests.load();
      expect(quests.known, isFalse, reason: 'each switch keeps its own file');
    },
  );
}
