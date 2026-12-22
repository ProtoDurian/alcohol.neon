// Me, Settings and the Stake step in New habit, in light and dark, one
// screenshot per state in the approved "Me and Settings" mockup, on a real
// phone or simulator. A fake zinc stands in for the network: no account.
//
// Android: scripts/e2e/run-android.sh integration_test/me_settings_screens_test.dart --account none
// iOS simulator: flutter drive --driver test_driver/integration_test.dart \
//   --target integration_test/me_settings_screens_test.dart --flavor pichu
import 'dart:io';

import 'package:alcohol_neon/auth/auth_service.dart';
import 'package:alcohol_neon/core/date_format.dart';
import 'package:alcohol_neon/core/navigation.dart';
import 'package:alcohol_neon/features/dashboard/dashboard_view.dart';
import 'package:alcohol_neon/features/habit/create_habit_view.dart';
import 'package:alcohol_neon/features/nfc/nfc_deep_links.dart';
import 'package:alcohol_neon/features/settings/settings_view.dart';
import 'package:alcohol_neon/services/notification_service.dart';
import 'package:alcohol_neon/session/session_controller.dart';
import 'package:alcohol_neon/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import '../test/support/session_harness.dart';
import 'support/qa.dart' show initQaBinding;

String _day(int fromToday) =>
    formatStandardDate(DateTime.now().add(Duration(days: fromToday)));

/// zinc as the mockup shows it: @alexlee, a 12-day visit streak, [owed]
/// dollars owed and a card on file when [card].
Future<http.Response?> Function(http.Request) _fake({
  String owed = '0.00',
  bool card = true,
}) => (r) async {
  final path = r.url.path;
  if (path.endsWith('/User/Me/All')) {
    return jsonResponse({
      'principal': {
        'username': 'alexlee',
        'email': 'alex@email.com',
        'emailVerified': true,
        'active': true,
      },
    });
  }
  if (path.endsWith('/overview')) {
    return jsonResponse({
      ...overviewBody(),
      'totalDebt': owed,
      'habits': [overviewHabit('h1', 'Morning run')],
    });
  }
  if (path.contains('/Visit/')) {
    // 11 days to yesterday; recording today's visit makes it 12.
    final today = r.method == 'POST';
    return jsonResponse({
      'current': today ? 12 : 11,
      'best': 12,
      'today': today ? _day(0) : null,
      'lastVisit': _day(today ? 0 : -1),
      'previousVisit': _day(today ? -1 : -2),
    });
  }
  if (path.endsWith('/consent')) {
    return jsonResponse({'hasPaymentConsent': card});
  }
  return null;
};

void main() {
  final binding = initQaBinding();
  final platform = Platform.isIOS ? 'ios' : 'android';

  Future<void> wait(WidgetTester tester, [int ms = 1500]) async {
    final end = DateTime.now().add(Duration(milliseconds: ms));
    while (DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  var converted = false;
  Future<void> shot(WidgetTester tester, String name) async {
    if (Platform.isAndroid && !converted) {
      await binding.convertFlutterSurfaceToImage();
      converted = true;
    }
    await wait(tester, 800);
    await binding.takeScreenshot('$name-$platform');
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    final f = find.text(text).last;
    await tester.ensureVisible(f);
    await wait(tester, 400);
    await tester.tap(f);
    await wait(tester, 900);
  }

  setUpAll(() async {
    await loadHarnessConfig();
    NotificationService.instance.skipPermissionAsk();
    CreateHabitView.askNotifications = () async => true;
  });

  Future<void> run(
    WidgetTester tester,
    ThemeMode mode,
    Widget home,
    Future<void> Function() steps, {
    String owed = '0.00',
    bool card = true,
  }) async {
    final h = SessionHarness(
      respond: _fake(owed: owed, card: card),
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
          home: home,
        ),
      ),
    );
    await wait(tester, 2500);
    await steps();
    await tester.pumpWidget(const SizedBox.shrink());
    await wait(tester, 300);
    links.dispose();
    h.dispose();
  }

  testWidgets('Me, Settings and the Stake step', (tester) async {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      final m = mode.name;
      await run(tester, mode, const DashboardView(), owed: '5.00', () async {
        await tapText(tester, 'Me');
        await wait(tester, 2000);
        await shot(tester, 'me-owed-top-$m');
        await tester.scrollUntilVisible(
          find.text('Delete account'),
          300,
          scrollable: find.byType(Scrollable).last,
        );
        await wait(tester, 800);
        await shot(tester, 'me-owed-bottom-$m');
      });
      await run(tester, mode, const DashboardView(), () async {
        await tapText(tester, 'Me');
        await wait(tester, 2000);
        await shot(tester, 'me-nothing-owed-$m');
      });
      await run(tester, mode, const SettingsView(), () async {
        await shot(tester, 'settings-card-$m');
      });
      await run(tester, mode, const SettingsView(), card: false, () async {
        await shot(tester, 'settings-no-card-$m');
      });
      await run(tester, mode, const CreateHabitView(), () async {
        await tester.enterText(find.byType(TextField).first, 'Morning run');
        await wait(tester, 500);
        for (var i = 0; i < 3; i++) {
          await tapText(tester, 'Next');
        }
        FocusManager.instance.primaryFocus?.unfocus();
        await wait(tester, 800);
        await shot(tester, 'stake-1-opens-$m');
        await tapText(tester, 'Charity');
        await wait(tester, 800);
        await shot(tester, 'stake-2-charity-$m');
        await tapText(tester, '\$5');
        await tapText(tester, 'Done');
        await shot(tester, 'stake-3-picked-$m');
      });
    }
  });
}
