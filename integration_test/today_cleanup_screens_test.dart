// Today's header and the visit card on day 3, in light and dark, for the
// before and after shots of the Today clean-up. A fake zinc stands in for
// the network: no account.
// Android: gh workflow run android-e2e.yaml -f test=integration_test/today_cleanup_screens_test.dart \
//   -f account=none -f peer_account=none
// iOS simulator: flutter drive --driver test_driver/integration_test.dart \
//   --target integration_test/today_cleanup_screens_test.dart --flavor pichu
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
import 'package:provider/provider.dart';

import '../test/support/session_harness.dart';
import 'support/qa.dart' show initQaBinding;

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

  testWidgets('Today header and visit card on day 3', (tester) async {
    var converted = false;
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      final h = SessionHarness(
        respond: (r) async {
          final path = r.url.path;
          if (path.endsWith('/overview')) {
            return jsonResponse({
              ...overviewBody(),
              'habits': [overviewHabit('h1', 'Morning run')],
            });
          }
          if (path.contains('/Visit/')) {
            // 2 days to yesterday; recording today's visit makes it 3.
            // Today is the app's (the user's timezone), not this phone's.
            final today = r.method == 'POST'
                ? tryParseStandardDate(jsonDecode(r.body)['date'] as String)!
                : null;
            final last = today ?? DateTime.now().add(const Duration(days: -1));
            String day(int ago) =>
                formatStandardDate(last.subtract(Duration(days: ago)));
            return jsonResponse({
              'current': today != null ? 3 : 2,
              'best': 3,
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
      if (Platform.isAndroid && !converted) {
        await binding.convertFlutterSurfaceToImage();
        converted = true;
      }
      await binding.takeScreenshot('today-day3-${mode.name}-$platform');
      await tester.pumpWidget(const SizedBox.shrink());
      await wait(tester, 300);
      links.dispose();
      h.dispose();
    }
  });
}
