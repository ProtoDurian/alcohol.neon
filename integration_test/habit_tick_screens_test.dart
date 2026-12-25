// The pencil tick (B.1) on a real Today list, in light and dark: to do,
// tag, done, skipped and frozen rows, the habit panel's big button raised
// and pressed, and one tap from pressed through saving to done. A fake zinc
// stands in for the network: no account.
// Android: gh workflow run android-e2e.yaml -f test=integration_test/habit_tick_screens_test.dart \
//   -f account=none -f peer_account=none
// iOS simulator: flutter drive --driver test_driver/integration_test.dart \
//   --target integration_test/habit_tick_screens_test.dart --flavor pichu
import 'dart:io';

import 'package:alcohol_neon/auth/auth_service.dart';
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
import 'support/qa.dart' show initQaBinding, screenshot;

void main() {
  final binding = initQaBinding();
  final platform = Platform.isIOS ? 'ios' : 'android';

  Future<void> wait(WidgetTester tester, [int ms = 1500]) async {
    final end = DateTime.now().add(Duration(milliseconds: ms));
    while (DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  // Presses sent as if from the screen, so the test's touch crosshair
  // doesn't cover the tick. Returns lift (or cancel when [lift] is false).
  binding.shouldPropagateDevicePointerEvents = true;
  var pointer = 900;
  void Function({bool lift}) touch(Offset at) {
    final id = pointer++;
    binding.handlePointerEvent(PointerDownEvent(pointer: id, position: at));
    return ({bool lift = true}) => binding.handlePointerEvent(
      lift
          ? PointerUpEvent(pointer: id, position: at)
          : PointerCancelEvent(pointer: id, position: at),
    );
  }

  setUpAll(() async {
    await loadHarnessConfig();
    NotificationService.instance.skipPermissionAsk();
  });

  testWidgets('pencil tick states on Today', (tester) async {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      final shot = '${mode.name}-$platform';
      // Walk turns done once its check-in is saved, 900 ms after the tap,
      // so the saving arc shows.
      var walked = false;
      Map<String, Object?> habit(
        String id,
        String name,
        String time, {
        String status = 'not_applicable',
        num stake = 0,
        String? proof,
      }) {
        final h = overviewHabit(id, name, status: status, versionId: 'v$id');
        return {
          ...h,
          'notificationTime': time,
          'stake': {'amount': stake, 'currency': 'USD'},
          'proof': ?proof,
        };
      }

      final h = SessionHarness(
        respond: (r) async {
          final path = r.url.path;
          if (path.endsWith('/overview')) {
            return jsonResponse({
              ...overviewBody(),
              'habits': [
                habit('h1', 'Read 10 pages', '20:00:00', stake: 5),
                habit(
                  'h2',
                  'Walk 30 minutes',
                  '20:30:00',
                  status: walked ? 'succeeded' : 'not_applicable',
                ),
                habit('h3', 'Drink water', '21:00:00', proof: 'nfc'),
                habit('h4', 'Stretch', '07:00:00', status: 'succeeded'),
                habit('h5', 'Journal', '07:30:00', status: 'skip'),
                habit('h6', 'Gym', '09:00:00', status: 'frozen', stake: 5),
              ],
            });
          }
          if (r.method == 'POST' && path.endsWith('/vh2/executions')) {
            await Future<void>.delayed(const Duration(milliseconds: 900));
            walked = true;
            return jsonResponse({
              'id': 'e2',
              'habitVersionId': 'vh2',
              'paymentProcessed': false,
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
      await wait(tester, 4000);

      // Finished today opens under the list.
      final header = find.bySemanticsLabel(RegExp('^(Done|Finished) today'));
      if (header.evaluate().isNotEmpty) {
        await tester.ensureVisible(header);
        await tester.tap(header);
        await wait(tester, 1200);
      }
      await tester.ensureVisible(
        find.bySemanticsLabel('Check in Read 10 pages'),
      );
      await wait(tester, 600);
      await screenshot(binding, tester, 'tick-today-$shot');
      await tester.ensureVisible(find.bySemanticsLabel('Frozen'));
      await wait(tester, 600);
      await screenshot(binding, tester, 'tick-finished-$shot');

      // The habit panel: the big tick raised, then pressed.
      for (final (name, label) in [
        ('Read 10 pages', 'complete'),
        ('Drink water', 'scan'),
      ]) {
        await tester.ensureVisible(find.text(name));
        await tester.tap(find.text(name));
        await wait(tester, 1200);
        await screenshot(binding, tester, 'tick-panel-$label-$shot');
        final big = find.bySemanticsLabel(
          label == 'scan' ? 'Scan tag' : 'Complete',
        );
        final release = touch(tester.getCenter(big) - const Offset(0, 14));
        await wait(tester, 300);
        await screenshot(
          binding,
          tester,
          'tick-panel-$label-pressed-$shot',
          settle: Duration.zero,
        );
        release(lift: false);
        await tester.tap(find.text('Close'));
        await wait(tester, 800);
      }

      // One tap: pressed, saving, then the tick and wash draw in.
      final walk = find.bySemanticsLabel('Check in Walk 30 minutes');
      await tester.ensureVisible(walk);
      await wait(tester, 800);
      final lift = touch(tester.getCenter(walk));
      await wait(tester, 200);
      await screenshot(
        binding,
        tester,
        'tick-tap-1-pressed-$shot',
        settle: Duration.zero,
      );
      lift();
      await wait(tester, 600);
      await screenshot(
        binding,
        tester,
        'tick-tap-2-saving-$shot',
        settle: Duration.zero,
      );
      await wait(tester, 650);
      await screenshot(
        binding,
        tester,
        'tick-tap-3-done-$shot',
        settle: Duration.zero,
      );
      await wait(tester, 2500);

      await tester.pumpWidget(const SizedBox.shrink());
      await wait(tester, 300);
      links.dispose();
      h.dispose();
    }
  });
}
