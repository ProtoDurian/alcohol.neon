// Today's top in layout D ("Wisp on the card") for side-by-side checks
// with the approved mockup: 6 to go and All done, 7 and 10,000 days, in
// light and dark, with 4 friends. A fake zinc stands in for the network:
// no account.
// Android: gh workflow run android-e2e.yaml -f test=integration_test/today_layout_d_screens_test.dart \
//   -f account=none -f peer_account=none
// iOS simulator: flutter drive --driver test_driver/integration_test.dart \
//   --target integration_test/today_layout_d_screens_test.dart --flavor pichu
import 'dart:convert';
import 'dart:io';

import 'package:alcohol_neon/auth/auth_service.dart';
import 'package:alcohol_neon/core/date_format.dart';
import 'package:alcohol_neon/core/navigation.dart';
import 'package:alcohol_neon/features/dashboard/dashboard_view.dart';
import 'package:alcohol_neon/features/nfc/nfc_deep_links.dart';
import 'package:alcohol_neon/services/notification_service.dart';
import 'package:alcohol_neon/session/session_controller.dart';
import 'package:alcohol_neon/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../test/support/session_harness.dart';
import 'support/qa.dart' show initQaBinding;

/// The mockup's friends: name, done, scheduled (0 is a rest day).
const _friends = [('Jim', 0, 3), ('Kai', 4, 4), ('Sam', 0, 0), ('Mei', 2, 5)];

void main() {
  final binding = initQaBinding();
  final platform = Platform.isIOS ? 'ios' : 'android';

  Future<void> wait(WidgetTester tester, [int ms = 1500]) async {
    final end = DateTime.now().add(Duration(milliseconds: ms));
    while (DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  setUpAll(() async {
    await loadHarnessConfig();
    NotificationService.instance.skipPermissionAsk();
  });

  testWidgets('Today layout D', (tester) async {
    var converted = false;

    Future<void> shot(
      ThemeMode mode, {
      required bool done,
      required int days,
    }) async {
      // A fresh phone each time: no visits saved by the last shot.
      final saved = File(
        '${(await getApplicationSupportDirectory()).path}/visits.json',
      );
      if (await saved.exists()) await saved.delete();
      final h = SessionHarness(
        respond: (r) async {
          final path = r.url.path;
          if (path.endsWith('/overview')) {
            // 8 habits: 2 done ("6 to go", a quarter of the bar) or all.
            return jsonResponse({
              ...overviewBody(),
              'habits': [
                for (var i = 1; i <= 8; i++)
                  {
                    ...overviewHabit(
                      'h$i',
                      i == 3 ? 'Read 10 pages' : 'Habit $i',
                      status: done || i <= 2 ? 'succeeded' : 'not_applicable',
                    ),
                    'notificationTime': i == 3 ? '20:00:00' : '22:00:00',
                  },
              ],
            });
          }
          if (path.endsWith('/Friend/user-1/today')) {
            return jsonResponse([
              {
                'userId': 'user-1',
                'username': 'me',
                'isSelf': true,
                'date': '2026-11-29',
                'doneCount': done ? 8 : 2,
                'scheduledCount': 8,
              },
              for (final (i, (name, d, due)) in _friends.indexed)
                {
                  'userId': 'f$i',
                  'username': name,
                  'isSelf': false,
                  'date': '2026-11-29',
                  'doneCount': d,
                  'scheduledCount': due,
                },
            ]);
          }
          if (path.contains('/Visit/')) {
            // Today's visit (the app's own date) makes the run [days] long.
            final today = r.method == 'POST'
                ? tryParseStandardDate(jsonDecode(r.body)['date'] as String)!
                : null;
            final last = today ?? DateTime.now().add(const Duration(days: -1));
            String day(int ago) =>
                formatStandardDate(last.subtract(Duration(days: ago)));
            return jsonResponse({
              'current': today != null ? days : days - 1,
              'best': days,
              'today': today != null ? day(0) : null,
              'lastVisit': day(0),
              'previousVisit': day(1),
            });
          }
          return null;
        },
      );
      await h.start();
      final links = NfcDeepLinkService(links: () => const Stream.empty());
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<SessionController>.value(value: h.session),
            ChangeNotifierProvider<AuthService>.value(value: h.auth),
            ChangeNotifierProvider<NfcDeepLinkService>.value(value: links),
          ],
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            themeMode: mode,
            navigatorObservers: [routeObserver],
            home: const DashboardView(),
          ),
        ),
      );
      // The butterfly lands in 2.5 s.
      await wait(tester, 5000);
      expect(find.text(done ? 'All done' : '6 to go'), findsOneWidget);
      if (Platform.isAndroid && !converted) {
        await binding.convertFlutterSurfaceToImage();
        converted = true;
      }
      await binding.takeScreenshot(
        'd-${done ? 'done' : 'togo'}-$days-${mode.name}-$platform',
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await wait(tester, 300);
      links.dispose();
      h.dispose();
    }

    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      for (final done in [false, true]) {
        for (final days in [7, 10000]) {
          await shot(mode, done: done, days: days);
        }
      }
    }
  });
}
