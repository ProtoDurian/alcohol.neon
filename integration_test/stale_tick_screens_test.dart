// The owner's 404 bug on a real Today list: Strava finishes "Run" while Today
// is open. A push in the foreground refreshes Today, so Run's circle goes. A
// tap on a circle zinc has already settled refreshes quietly, and one zinc
// can't settle yet shows a short line, never zinc's raw text. A fake zinc
// stands in for the network: no account.
// Android: gh workflow run android-e2e.yaml -f test=integration_test/stale_tick_screens_test.dart \
//   -f account=none -f peer_account=none
import 'dart:io';

import 'package:alcohol_neon/auth/auth_service.dart';
import 'package:alcohol_neon/core/navigation.dart';
import 'package:alcohol_neon/features/dashboard/dashboard_view.dart';
import 'package:alcohol_neon/features/nfc/nfc_deep_links.dart';
import 'package:alcohol_neon/services/notification_service.dart';
import 'package:alcohol_neon/services/push_service.dart';
import 'package:alcohol_neon/session/session_controller.dart';
import 'package:alcohol_neon/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../test/support/session_harness.dart';
import 'support/qa.dart' show initQaBinding, screenshot;

void main() {
  final binding = initQaBinding();
  final platform = Platform.isIOS ? 'ios' : 'android';
  const raw =
      'Habit not found, not enabled, not scheduled for this day, '
      'or already has execution';
  const kind = 'Can’t tick this one right now. Try again soon.';

  Future<void> wait(WidgetTester tester, [int ms = 1500]) async {
    final end = DateTime.now().add(Duration(milliseconds: ms));
    while (DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  setUpAll(() async {
    await loadHarnessConfig();
    NotificationService.instance.skipPermissionAsk();
  });

  testWidgets('stale circles on Today', (tester) async {
    // What zinc has; the overview only shows it when Today re-reads.
    var run = 'not_applicable', pill = 'not_applicable';
    Map<String, Object?> habit(
      String id,
      String name,
      String status, {
      String? proof,
    }) => {
      ...overviewHabit(id, name, status: status, versionId: 'v$id'),
      'notificationTime': '22:30:00',
      'proof': ?proof,
    };

    final h = SessionHarness(
      respond: (r) async {
        final path = r.url.path;
        if (path.endsWith('/overview')) {
          return jsonResponse({
            ...overviewBody(),
            'habits': [
              habit('h1', 'Run', run, proof: 'strava'),
              habit('h2', 'Atorvastatin', pill),
              habit('h3', 'Skin Care', 'not_applicable'),
            ],
          });
        }
        if (r.method == 'POST' && path.endsWith('/executions')) {
          return jsonResponse({'title': raw, 'status': 404}, 404);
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
          themeMode: ThemeMode.light,
          navigatorObservers: [routeObserver],
          home: const DashboardView(),
        ),
      ),
    );
    await wait(tester, 4000);
    expect(find.bySemanticsLabel('Check in Run'), findsOneWidget);
    await screenshot(binding, tester, 'stale-1-open-$platform');

    // Strava finishes Run; its push arrives while Today is open.
    run = 'succeeded';
    PushService.instance.arrivals.value++;
    await wait(tester, 2500);
    expect(find.bySemanticsLabel('Check in Run'), findsNothing);
    await screenshot(binding, tester, 'stale-2-after-push-$platform');

    // Settled elsewhere with no push: the tap refreshes, and says nothing.
    pill = 'succeeded';
    await tester.tap(find.bySemanticsLabel('Check in Atorvastatin'));
    await wait(tester, 2500);
    expect(find.bySemanticsLabel('Check in Atorvastatin'), findsNothing);
    expect(find.textContaining('Habit not found'), findsNothing);
    expect(find.text(kind), findsNothing);
    await screenshot(binding, tester, 'stale-3-tap-done-$platform');

    // zinc can't settle it and it still looks open: the short line.
    await tester.tap(find.bySemanticsLabel('Check in Skin Care'));
    await wait(tester, 2500);
    expect(find.textContaining('Habit not found'), findsNothing);
    expect(find.text(kind), findsOneWidget);
    await screenshot(binding, tester, 'stale-4-tap-open-$platform');

    await tester.pumpWidget(const SizedBox.shrink());
    await wait(tester, 300);
    links.dispose();
    h.dispose();
  });
}
