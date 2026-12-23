// Today's friend rings (look A) for side-by-side checks with the approved
// mockup: 4 friends (done, 40%, 0%, rest) and 6 friends (75% and "+3"), in
// light and dark, plus 6 friends on a 360 px wide phone, where the "Next"
// line must not be cut. A fake zinc stands in for the network: no account.
// Android: gh workflow run android-e2e.yaml -f test=integration_test/friend_rings_screens_test.dart \
//   -f account=none -f peer_account=none
// iOS simulator: flutter drive --driver test_driver/integration_test.dart \
//   --target integration_test/friend_rings_screens_test.dart --flavor pichu
import 'dart:io';

import 'package:alcohol_neon/auth/auth_service.dart';
import 'package:alcohol_neon/core/navigation.dart';
import 'package:alcohol_neon/features/dashboard/dashboard_view.dart';
import 'package:alcohol_neon/features/nfc/nfc_deep_links.dart';
import 'package:alcohol_neon/services/notification_service.dart';
import 'package:alcohol_neon/session/session_controller.dart';
import 'package:alcohol_neon/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../test/support/session_harness.dart';
import 'support/qa.dart' show initQaBinding;

/// The mockup's friends: name, done, scheduled (0 is a rest day).
const _four = [('Jim', 0, 3), ('Kai', 4, 4), ('Sam', 0, 0), ('Mei', 2, 5)];
const _six = [..._four, ('Tom', 3, 4), ('Ana', 1, 5)];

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

  testWidgets('Friend rings on Today', (tester) async {
    binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: false);
    addTearDown(binding.platformDispatcher.clearAccessibilityFeaturesTestValue);
    var converted = false;

    Future<void> shot(
      String name,
      ThemeMode mode,
      List<(String, int, int)> friends, {
      double? width,
    }) async {
      final h = SessionHarness(
        respond: (r) async {
          final path = r.url.path;
          if (path.endsWith('/overview')) {
            return jsonResponse({
              ...overviewBody(),
              'habits': [
                {
                  ...overviewHabit('h1', 'Read 10 pages'),
                  'notificationTime': '20:00:00',
                },
                for (var i = 2; i <= 6; i++) overviewHabit('h$i', 'Habit $i'),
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
                'doneCount': 0,
                'scheduledCount': 6,
              },
              for (final (i, (name, done, due)) in friends.indexed)
                {
                  'userId': 'f$i',
                  'username': name,
                  'isSelf': false,
                  'date': '2026-11-29',
                  'doneCount': done,
                  'scheduledCount': due,
                },
            ]);
          }
          return null;
        },
      );
      await h.start();
      final links = NfcDeepLinkService(links: () => const Stream.empty());
      Widget app = MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: mode,
        navigatorObservers: [routeObserver],
        home: const DashboardView(),
      );
      if (width != null) {
        app = Builder(
          builder: (context) {
            final mq = MediaQuery.of(context);
            return ColoredBox(
              color: Colors.black,
              child: Center(
                child: SizedBox(
                  width: width,
                  child: MediaQuery(
                    data: mq.copyWith(size: Size(width, mq.size.height)),
                    child: app,
                  ),
                ),
              ),
            );
          },
        );
      }
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<SessionController>.value(value: h.session),
            ChangeNotifierProvider<AuthService>.value(value: h.auth),
            ChangeNotifierProvider<NfcDeepLinkService>.value(value: links),
          ],
          child: app,
        ),
      );
      await wait(tester, 3500);
      final next = find.textContaining('Next: Read 10 pages');
      expect(next, findsOneWidget);
      final line = tester.renderObject<RenderParagraph>(next);
      expect(line.didExceedMaxLines, isFalse, reason: '$name: Next is cut');
      if (Platform.isAndroid && !converted) {
        await binding.convertFlutterSurfaceToImage();
        converted = true;
      }
      await binding.takeScreenshot('$name-${mode.name}-$platform');
      await tester.pumpWidget(const SizedBox.shrink());
      await wait(tester, 300);
      links.dispose();
      h.dispose();
    }

    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      await shot('rings-4', mode, _four);
      await shot('rings-6', mode, _six);
      await shot('rings-360', mode, _six, width: 360);
    }
  });
}
