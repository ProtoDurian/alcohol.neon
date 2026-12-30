// Today, Me, Settings and New habit with money stakes on (as the app looked
// before the switch) and off, one screenshot each, on a real phone or
// simulator. A fake zinc stands in for the network: no account.
//
// Android: scripts/e2e/run-android.sh integration_test/stakes_switch_screens_test.dart --account none
// iOS simulator: flutter drive --driver test_driver/integration_test.dart \
//   --target integration_test/stakes_switch_screens_test.dart --flavor pichu
import 'dart:io';

import 'package:alcohol_neon/auth/auth_service.dart';
import 'package:alcohol_neon/config/stakes_feature.dart';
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

/// zinc with one $5 habit, $5.00 owed and a card on file.
Future<http.Response?> _fake(http.Request r) async {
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
      'totalDebt': '5.00',
      'habits': [
        {
          ...overviewHabit('h1', 'Morning run'),
          'stake': {'amount': 5, 'currency': 'USD'},
        },
      ],
    });
  }
  if (path.endsWith('/consent')) {
    return jsonResponse({'hasPaymentConsent': true});
  }
  return null;
}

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
    Widget home,
    Future<void> Function() steps,
  ) async {
    final h = SessionHarness(respond: _fake);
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
          navigatorObservers: [routeObserver],
          builder: (_, child) => StakesScope(child: child!),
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

  testWidgets('Today, Me, Settings and New habit, stakes on and off', (
    tester,
  ) async {
    for (final on in [true, false]) {
      StakesFeature.instance.answer(on);
      final s = on ? 'on' : 'off';
      await run(tester, const DashboardView(), () async {
        await shot(tester, 'today-$s');
        await tapText(tester, 'Me');
        await wait(tester, 2000);
        await shot(tester, 'me-top-$s');
        await tester.scrollUntilVisible(
          find.text('Who hears when you miss'),
          300,
          scrollable: find.byType(Scrollable).last,
        );
        await wait(tester, 800);
        await shot(tester, 'me-groups-$s');
      });
      await run(tester, const SettingsView(), () async {
        await shot(tester, 'settings-$s');
      });
      await run(tester, const CreateHabitView(), () async {
        await tester.enterText(find.byType(TextField).first, 'Morning run');
        await wait(tester, 500);
        for (var i = 0; i < 3; i++) {
          await tapText(tester, 'Next');
        }
        FocusManager.instance.primaryFocus?.unfocus();
        await wait(tester, 800);
        await shot(tester, 'create-step-$s');
        await tapText(tester, 'Next');
        await shot(tester, 'create-review-$s');
      });
    }
  });
}
