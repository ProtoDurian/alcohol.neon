import 'package:alcohol_neon/features/dashboard/dashboard_controller.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

import 'support/session_harness.dart';

/// zinc answers a check-in with 404 when that day has nothing open to settle,
/// e.g. Strava already finished the habit while Today was stale.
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

  /// The overview shows h1 open until the check-in is tried, then
  /// [afterwards]; the check-in itself gets zinc's 404.
  SessionHarness zinc(String afterwards) {
    var tried = false;
    return SessionHarness(
      respond: (http.Request r) async {
        if (r.url.path.endsWith('/executions')) {
          tried = true;
          return jsonResponse({
            'type': 'https://zinc/not_found',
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
}
