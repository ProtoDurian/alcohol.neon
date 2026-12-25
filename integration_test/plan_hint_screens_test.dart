// Me's plan stage (plan hint option E), in light and dark: Free with the
// "See Pro" hint, Pro and Ultimate with their thank-you, one screenshot each
// as in the approved plan hint mockup, on a real phone or simulator. A fake
// zinc stands in for the network, with pichu's plans: no account.
//
// Android: scripts/e2e/run-android.sh integration_test/plan_hint_screens_test.dart --account none
// iOS simulator: flutter drive --driver test_driver/integration_test.dart \
//   --target integration_test/plan_hint_screens_test.dart --flavor pichu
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
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../test/support/session_harness.dart';
import 'support/qa.dart' show initQaBinding;

String _day(int fromToday) =>
    formatStandardDate(DateTime.now().add(Duration(days: fromToday)));

// pichu's plans on 25 Dec 2026.
const _plans = [
  {
    'key': 'free',
    'priceCents': 0,
    'habitsMax': 5,
    'habitsUnlimited': false,
    'skipsMonthly': 3,
    'vacationWindowsYearly': 0,
    'freezeBase': 0,
    'features': ['stake.money', 'stake.friends'],
  },
  {
    'key': 'pro',
    'priceCents': 499,
    'habitsMax': 15,
    'habitsUnlimited': false,
    'skipsMonthly': 5,
    'vacationWindowsYearly': 2,
    'freezeBase': 3,
    'features': ['proof.strava', 'stake.money', 'stake.friends'],
  },
  {
    'key': 'ultimate',
    'priceCents': 799,
    'habitsMax': null,
    'habitsUnlimited': true,
    'skipsMonthly': 10,
    'vacationWindowsYearly': 5,
    'freezeBase': 5,
    'features': ['proof.strava', 'stake.money', 'stake.friends'],
  },
];

/// zinc as the mockup shows it: @alexlee on [tier], a 12-day visit streak,
/// and web checkout allowed.
Future<http.Response?> Function(http.Request) _fake(String tier) => (r) async {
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
      'habits': [overviewHabit('h1', 'Morning run')],
    });
  }
  if (path.contains('/Visit/')) {
    final today = r.method == 'POST';
    return jsonResponse({
      'current': today ? 12 : 11,
      'best': 12,
      'today': today ? _day(0) : null,
      'lastVisit': _day(today ? 0 : -1),
      'previousVisit': _day(today ? -1 : -2),
    });
  }
  if (path.endsWith('/Subscription/plans')) return jsonResponse(_plans);
  if (path.endsWith('/cta')) {
    return jsonResponse({
      'variant': tier == 'free' ? 'web' : 'manage',
      'tier': tier,
      'allowedActions': tier == 'free' ? ['checkout_web'] : ['manage_web'],
    });
  }
  if (path.endsWith('/downgrade-preview')) {
    return jsonResponse({'tier': tier, 'habits': []});
  }
  if (path.contains('/Subscription/')) {
    final paid = tier != 'free';
    return jsonResponse({
      'tier': tier,
      'planTier': tier,
      'cancelAtPeriodEnd': false,
      'state': paid ? 'active' : 'none',
      'source': paid ? 'web' : null,
      'hasAccess': paid,
      'autoRenew': paid,
      'renewsAt': paid ? '2027-01-25T00:00:00Z' : null,
    });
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

  setUpAll(() async {
    await loadHarnessConfig();
    NotificationService.instance.skipPermissionAsk();
    // No "Not now" left over from an earlier run.
    final hints = File(
      '${(await getApplicationSupportDirectory()).path}/hints.json',
    );
    if (await hints.exists()) await hints.delete();
  });

  testWidgets('Me plan stage', (tester) async {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      for (final tier in ['free', 'pro', 'ultimate']) {
        final h = SessionHarness(respond: _fake(tier));
        h.auth.name = 'Alex Lee';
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
        await wait(tester, 2500);
        await tester.tap(find.text('Me').last);
        await wait(tester, 2500);
        await shot(tester, 'me-plan-$tier-${mode.name}');
        await tester.pumpWidget(const SizedBox.shrink());
        await wait(tester, 300);
        links.dispose();
        h.dispose();
      }
    }
  });
}
