import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:alcohol_neon/core/error_words.dart';
import 'package:alcohol_neon/generated/zinc/models/configuration_principal_res.dart';
import 'package:alcohol_neon/generated/zinc/models/habit_overview_response.dart';
import 'package:alcohol_neon/session/session_cache.dart';
import 'package:alcohol_neon/session/session_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'support/session_harness.dart';

void main() {
  late Directory dir;
  late SessionCache cache;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('session_cache');
    cache = SessionCache(dir: () async => dir);
  });
  tearDown(() => dir.delete(recursive: true));

  final config = ConfigurationPrincipalRes.fromJson({
    'id': 'cfg-1',
    'userId': 'u1',
    'timezone': 'Asia/Singapore',
    'endOfDay': '23:59',
    'defaultCharityId': 'c1',
  });
  final overview = HabitOverviewResponse.fromJson({
    'habits': <Object?>[],
    'totalDebt': '12.50',
    'totalSkip': 20,
    'usedSkip': 3,
  });

  test('round-trips the snapshot for the same user on the same day', () async {
    await cache.saveConfig('u1', config);
    await cache.saveOverview('u1', overview);
    final s = await cache.load('u1');
    expect(s, isNotNull);
    expect(s!.config.timezone, 'Asia/Singapore');
    expect(s.overview.totalDebt, '12.50');
    expect(s.overview.usedSkip, 3);
  });

  test('ignores another user, a missing half, and a week-old save', () async {
    await cache.saveConfig('u1', config);
    expect(await cache.load('u1'), isNull, reason: 'no overview yet');
    await cache.saveOverview('u1', overview);
    expect(await cache.load('u2'), isNull);
    // A previous day still loads (shown dimmed as "Updating"); a save older
    // than maxAge does not.
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    expect(await cache.load('u1', now: tomorrow), isNotNull);
    final later = DateTime.now().add(const Duration(days: 8));
    expect(await cache.load('u1', now: later), isNull);
    // A different user's save replaces the file rather than mixing in.
    await cache.saveOverview('u2', overview);
    expect(await cache.load('u2'), isNull, reason: 'u2 has no config');
    expect(await cache.load('u1'), isNull);
  });

  test('an overview saved by the previous version (no sortOrder) still '
      'loads, so Today opens at once', () async {
    final habit = (overviewBody()['habits'] as List).single as Map;
    expect(habit.containsKey('sortOrder'), isFalse);
    await File('${dir.path}/session_cache.json').writeAsString(
      jsonEncode({
        'userId': 'u1',
        'config': config.toJson(),
        'overview': overviewBody(),
        'savedAt': DateTime.now().toIso8601String(),
      }),
    );
    final s = await cache.load('u1');
    expect(s, isNotNull);
    expect(s!.overview.habits!.single.name, 'Read a chapter');
    expect(s.overview.habits!.single.sortOrder, isNull);
  });

  group('bootstrap', () {
    Future<void> turns() async {
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(Duration.zero);
      }
    }

    for (final zinc in [204, 503]) {
      test('Apple\'s code goes to zinc once the user exists ($zinc)', () async {
        final h = SessionHarness(
          respond: (r) async => r.url.path.endsWith('/User/Me/Apple')
              ? (zinc == 204
                    ? http.Response('', 204)
                    : jsonResponse({
                        'type': 'apple_unavailable',
                        'title': 'Apple unavailable',
                        'status': 503,
                        'reason': 'apple_error',
                      }, 503))
              : null,
        );
        h.auth.appleCode = 'apple-code';
        await h.start();
        await turns();
        final put = h.requests.where(
          (r) => r.method == 'PUT' && r.url.path == '/api/v1.0/User/Me/Apple',
        );
        expect(put.single.headers['Authorization'], 'Bearer token');
        expect(jsonDecode(put.single.body), {
          'authorizationCode': 'apple-code',
        });
        expect(h.session.phase, SessionPhase.ready);
        expect(await h.auth.nativeStore.signedInWithApple('user-1'), isTrue);

        // A later bootstrap (Try again, next launch) has no code to send.
        h.requests.clear();
        await h.start();
        expect(h.requests.where((r) => r.method == 'PUT'), isEmpty);
        h.dispose();
      });
    }

    test('a saved Today is ready before any request returns', () async {
      final held = Completer<http.Response>();
      final h = SessionHarness(
        respond: (r) async =>
            r.url.path.endsWith('/User/Me/All') ? held.future : null,
      );
      h.cache.snapshot = SessionSnapshot(
        config,
        HabitOverviewResponse.fromJson(overviewBody()),
        DateTime.now(),
      );
      final run = h.start();
      await turns();
      expect(h.session.phase, SessionPhase.ready);
      expect(h.session.takeCachedOverview(), isNotNull);
      held.complete(
        jsonResponse({
          'principal': {'emailVerified': true, 'active': true},
        }),
      );
      await run;
      expect(h.session.phase, SessionPhase.ready);
      expect(h.cache.savedConfig?.id, 'cfg1', reason: 'fresh config saved');
      expect(
        h.requests.where((r) => r.url.path.endsWith('/overview')),
        isEmpty,
        reason: 'the dashboard refreshes a saved Today itself',
      );
      h.dispose();
    });

    testWidgets('a zinc request that never answers ends on the error '
        'screen, not the loader', (tester) async {
      // Ernest's "loads forever": a stalled connection kept bootstrap in
      // `bootstrapping` (the launch loader) with no way out.
      final h = SessionHarness(
        respond: (r) async => r.url.path.endsWith('/User/Me/All')
            ? Completer<http.Response>().future
            : null,
      );
      var finished = false;
      h.start().then((_) => finished = true);
      await tester.pump(const Duration(seconds: 25));

      expect(finished, isTrue);
      expect(h.session.phase, SessionPhase.error);
      // A timeout, told apart from offline: zinc down or busy.
      expect(h.session.error?.type, 'neon:timeout');
      expect(h.session.error?.noAnswer, isTrue);
      expect(ErrorWords.of(h.session.error!).scenario, ErrorScenario.down);
      h.dispose();
    });

    test(
      'offline, the error screen says what to do, not the exception',
      () async {
        final h = SessionHarness(
          respond: (r) async => r.url.path.endsWith('/User/Me/All')
              ? throw const SocketException(
                  "Failed host lookup: 'api.zinc.example'",
                )
              : null,
        );
        await h.start();
        expect(h.session.phase, SessionPhase.error);
        expect(h.session.error?.noAnswer, isTrue);
        expect(ErrorWords.of(h.session.error!).scenario, ErrorScenario.offline);
        h.dispose();
      },
    );

    test(
      'an unreadable answer shows a plain message, not the parse error',
      () async {
        final h = SessionHarness(
          respond: (r) async => r.url.path.endsWith('/User/Me/All')
              ? http.Response('{"principal": ', 200)
              : null,
        );
        await h.start();
        expect(h.session.phase, SessionPhase.error);
        expect(h.session.error?.code, 'neon:decoding');
        final w = ErrorWords.of(h.session.error!);
        expect(w.headline, isNot(contains('principal')));
        expect(w.line, isNot(contains('FormatException')));
        h.dispose();
      },
    );

    test('reads and the overview start together, not one by one', () async {
      final held = Completer<http.Response>();
      final h = SessionHarness(
        respond: (r) async =>
            r.url.path.endsWith('/User/Me/All') ? held.future : null,
      );
      final run = h.start();
      await turns();
      final paths = h.requests.map((r) => r.url.path).toList();
      expect(paths.where((p) => p.endsWith('/overview')), hasLength(1));
      expect(paths.where((p) => p.endsWith('/Configuration/me')), hasLength(1));
      expect(paths.where((p) => p.endsWith('/consent')), hasLength(1));
      expect(h.session.phase, SessionPhase.bootstrapping);
      held.complete(
        jsonResponse({
          'principal': {'emailVerified': true, 'active': true},
        }),
      );
      await run;
      expect(h.session.phase, SessionPhase.ready);
      expect(h.session.takeOverviewPrefetch(), isNotNull);
      h.dispose();
    });

    test('first sign-in creates the user, then reads config again', () async {
      var created = false;
      final h = SessionHarness(
        respond: (r) async {
          final path = r.url.path;
          if (path.endsWith('/User/Me/All') && !created) {
            return jsonResponse({'title': 'Not found', 'status': 404}, 404);
          }
          if (r.method == 'POST' && path.endsWith('/User')) {
            created = true;
            return jsonResponse({'emailVerified': true, 'active': true});
          }
          return null;
        },
      );
      await h.start();
      expect(created, isTrue);
      final configReads = h.requests
          .where((r) => r.url.path.endsWith('/Configuration/me'))
          .length;
      expect(configReads, 2);
      expect(h.session.phase, SessionPhase.ready);
      expect(
        h.session.takeOverviewPrefetch(),
        isNull,
        reason: 'the overview from before the user existed is dropped',
      );
      h.dispose();
    });

    group('with the phone in Asia/Tokyo', () {
      final messenger =
          TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
      const channel = MethodChannel('flutter_timezone');
      setUp(() {
        messenger.setMockMethodCallHandler(channel, (call) async {
          return call.method == 'getLocalTimezone' ? 'Asia/Tokyo' : null;
        });
      });
      tearDown(() => messenger.setMockMethodCallHandler(channel, null));

      bool isConfigWrite(http.Request r, String method) =>
          r.method == method && r.url.path.contains('/Configuration');

      test('no configuration: creates one in the phone timezone with no '
          'default charity, then is ready', () async {
        Map<String, Object?>? created;
        final h = SessionHarness(
          respond: (r) async {
            if (isConfigWrite(r, 'POST')) {
              created = jsonDecode(r.body) as Map<String, Object?>;
              return jsonResponse({
                'id': 'cfg-new',
                'timezone': created!['timezone'],
                'defaultCharityId': null,
              });
            }
            if (r.url.path.endsWith('/Configuration/me')) {
              return jsonResponse({'title': 'Not found', 'status': 404}, 404);
            }
            return null;
          },
        );
        await h.start();
        expect(created, {'timezone': 'Asia/Tokyo', 'defaultCharityId': null});
        expect(h.session.phase, SessionPhase.ready);
        expect(h.session.config?.id, 'cfg-new');
        expect(h.session.config?.defaultCharityId, isNull);
        expect(h.cache.savedConfig?.id, 'cfg-new');
        expect(h.requests.where((r) => isConfigWrite(r, 'PUT')), isEmpty);
        h.dispose();
      });

      test('a failed create lands on the error screen, not Today', () async {
        final h = SessionHarness(
          respond: (r) async {
            if (isConfigWrite(r, 'POST')) {
              return jsonResponse({'title': 'Bad Request', 'status': 400}, 400);
            }
            if (r.url.path.endsWith('/Configuration/me')) {
              return jsonResponse({'title': 'Not found', 'status': 404}, 404);
            }
            return null;
          },
        );
        await h.start();
        expect(h.session.phase, SessionPhase.error);
        expect(h.session.error?.status, 400);
        h.dispose();
      });

      // LT-09: two devices sign in to a new account at once. The second
      // create gets zinc's 409 EntityConflict; the configuration is there.
      SessionHarness raced({
        required int createStatus,
        required http.Response Function() reread,
        void Function(Map<String, Object?> body)? onPut,
      }) {
        var reads = 0;
        return SessionHarness(
          respond: (r) async {
            if (isConfigWrite(r, 'POST')) {
              return jsonResponse({
                'title': createStatus == 409 ? 'Conflict' : 'Server error',
                'status': createStatus,
              }, createStatus);
            }
            if (isConfigWrite(r, 'PUT')) {
              final body = jsonDecode(r.body) as Map<String, Object?>;
              onPut?.call(body);
              return jsonResponse({
                'id': 'cfg-other',
                'timezone': body['timezone'],
                'defaultCharityId': body['defaultCharityId'],
              });
            }
            if (r.url.path.endsWith('/Configuration/me')) {
              return ++reads == 1
                  ? jsonResponse({'title': 'Not found', 'status': 404}, 404)
                  : reread();
            }
            return null;
          },
        );
      }

      test('a 409 from create reads the configuration again and is ready, '
          'following the phone timezone', () async {
        Map<String, Object?>? put;
        final h = raced(
          createStatus: 409,
          reread: () => jsonResponse({
            'principal': {
              'id': 'cfg-other',
              'timezone': 'Europe/Paris',
              'defaultCharityId': 'c9',
            },
            'charity': null,
          }),
          onPut: (b) => put = b,
        );
        await h.start();
        expect(h.session.phase, SessionPhase.ready);
        expect(h.session.config?.id, 'cfg-other');
        expect(h.session.config?.defaultCharityId, 'c9');
        // The existing-config path's timezone sync runs after the re-read.
        expect(put, {'timezone': 'Asia/Tokyo', 'defaultCharityId': 'c9'});
        expect(h.session.config?.timezone, 'Asia/Tokyo');
        expect(h.requests.where((r) => isConfigWrite(r, 'POST')), hasLength(1));
        h.dispose();
      });

      test('a 500 from create is still an error (older zinc)', () async {
        final h = raced(
          createStatus: 500,
          reread: () => fail('must not read again after a 500'),
        );
        await h.start();
        expect(h.session.phase, SessionPhase.error);
        expect(h.session.error?.status, 500);
        h.dispose();
      });

      test('a 409, then a failed re-read, shows the re-read problem', () async {
        final h = raced(
          createStatus: 409,
          reread: () =>
              jsonResponse({'title': 'Unavailable', 'status': 503}, 503),
        );
        await h.start();
        expect(h.session.phase, SessionPhase.error);
        expect(h.session.error?.status, 503);
        h.dispose();
      });

      test('no default charity still follows the phone timezone', () async {
        Map<String, Object?>? put;
        final h = SessionHarness(
          respond: (r) async {
            if (isConfigWrite(r, 'PUT')) {
              put = jsonDecode(r.body) as Map<String, Object?>;
              return jsonResponse({
                'id': 'cfg1',
                'timezone': put!['timezone'],
                'defaultCharityId': null,
              });
            }
            if (r.url.path.endsWith('/Configuration/me')) {
              return jsonResponse({
                'principal': {
                  'id': 'cfg1',
                  'timezone': 'Asia/Singapore',
                  'defaultCharityId': null,
                },
                'charity': null,
              });
            }
            return null;
          },
        );
        await h.start();
        expect(put, {'timezone': 'Asia/Tokyo', 'defaultCharityId': null});
        expect(h.session.config?.timezone, 'Asia/Tokyo');
        expect(h.session.phase, SessionPhase.ready);
        h.dispose();
      });
    });
  });
}
