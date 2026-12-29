import 'package:alcohol_neon/features/dashboard/dashboard_controller.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

import 'support/session_harness.dart';

/// zinc answers a check-in with 404 when that day has nothing open to settle.
/// When Strava already finished the habit while Today was stale, zinc 1.72+
/// answers 200 with `settledBy` instead, and older zinc 404.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channels = [
    MethodChannel('home_widget'),
    MethodChannel('neon/widget_store'),
    MethodChannel('dexterous.com/flutter/local_notifications'),
    MethodChannel('flutter_timezone'),
  ];

  setUpAll(loadHarnessConfig);
  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    PackageInfo.setMockInitialValues(
      appName: 'LazyTax',
      packageName: 'cloud.durian.pichu.alcohol.neon.app',
      version: '1',
      buildNumber: '1',
      buildSignature: '',
    );
    for (final c in channels) {
      messenger.setMockMethodCallHandler(
        c,
        (call) async =>
            c.name == 'flutter_timezone' ? 'America/Los_Angeles' : null,
      );
    }
  });
  tearDown(() {
    for (final c in channels) {
      messenger.setMockMethodCallHandler(c, null);
    }
    debugDefaultTargetPlatformOverride = null;
  });

  const raw =
      'Habit not found, not enabled, not scheduled for this day, or already has execution';

  /// zinc's problem type: its error portal URL, ending in the problem id.
  String type(String id) =>
      'http://errors.test/docs/pichu/alcohol/zinc/api/v1/$id';

  /// The overview shows h1 open until the check-in is tried, then
  /// [afterwards]; the check-in itself gets zinc's 404 [problem] (older
  /// zinc's `entity_not_found` unless given).
  SessionHarness zinc(
    String afterwards, {
    String problem = 'entity_not_found',
  }) {
    var tried = false;
    return SessionHarness(
      respond: (http.Request r) async {
        if (r.url.path.endsWith('/executions')) {
          tried = true;
          return jsonResponse({
            'type': type(problem),
            'title': raw,
            'status': 404,
          }, 404);
        }
        if (r.url.path.endsWith('/overview')) {
          return jsonResponse(
            overviewBody(tried ? afterwards : 'not_applicable'),
          );
        }
        return null;
      },
    );
  }

  test('already done elsewhere: Today refreshes and says nothing', () async {
    final h = zinc('succeeded');
    await h.start();
    final c = DashboardController(h.session);
    await c.load();
    expect(c.todayStatus(c.habits.single), 'not_applicable');

    await c.complete(c.habits.single);

    expect(c.actionError, isNull);
    expect(c.todayStatus(c.habits.single), 'succeeded');
    expect(c.isBusy(c.habits.single), isFalse);
    c.dispose();
    h.dispose();
  });

  test('zinc 1.72 names the settled day: Today refreshes the same', () async {
    final h = zinc('skip', problem: 'habit_day_not_open');
    await h.start();
    final c = DashboardController(h.session);
    await c.load();

    await c.complete(c.habits.single);

    expect(c.actionError, isNull);
    expect(c.todayStatus(c.habits.single), 'skip');
    c.dispose();
    h.dispose();
  });

  test('a 404 that is no settled day is shown as an error', () async {
    final h = zinc('succeeded', problem: 'route_missing');
    await h.start();
    final c = DashboardController(h.session);
    await c.load();

    await c.complete(c.habits.single);

    expect(c.actionError?.status, 404);
    expect(c.actionError?.title, raw);
    c.dispose();
    h.dispose();
  });

  test('still open after refresh: a kind line, never zinc\'s text', () async {
    final h = zinc('not_applicable');
    await h.start();
    final c = DashboardController(h.session);
    await c.load();

    await c.complete(c.habits.single);

    expect(
      c.actionError?.title,
      'Can’t tick this one right now. Try again soon.',
    );
    expect(c.isBusy(c.habits.single), isFalse);
    c.dispose();
    h.dispose();
  });

  /// zinc 1.72+: the check-in succeeds with the execution another proof
  /// (here Strava's `run` plugin) already recorded.
  SessionHarness doneBy(String settledBy) {
    var tried = false;
    return SessionHarness(
      respond: (http.Request r) async {
        if (r.url.path.endsWith('/executions')) {
          tried = true;
          return jsonResponse({
            'id': 'e1',
            'habitVersionId': 'v1',
            'status': 'succeeded',
            'paymentProcessed': false,
            'settledBy': settledBy,
          });
        }
        if (r.url.path.endsWith('/overview')) {
          final body = overviewBody(tried ? 'succeeded' : 'not_applicable');
          (body['habits'] as List).single['proof'] = 'strava';
          return jsonResponse(body);
        }
        return null;
      },
    );
  }

  test('Strava had done it: Today names Strava and offers no Undo', () async {
    final h = doneBy('run');
    await h.start();
    final c = DashboardController(h.session);
    await c.load();

    await c.complete(c.habits.single);

    expect(c.actionError, isNull);
    expect(c.todayStatus(c.habits.single), 'succeeded');
    expect(c.undoOffer, 'h1');
    expect(c.undoOfferBy, 'Strava');
    c.dispose();
    h.dispose();
  });

  test('a tap that settled the day itself is not credited to Strava', () async {
    final h = doneBy('manual');
    await h.start();
    final c = DashboardController(h.session);
    await c.load();

    await c.complete(c.habits.single);

    expect(c.undoOfferBy, isNull);
    c.dispose();
    h.dispose();
  });
}
