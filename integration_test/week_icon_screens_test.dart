// Today's header with each week icon look, in light and dark, for the owner
// to pick one. A fake zinc stands in for the network: no account.
// iOS simulator: flutter drive --driver test_driver/integration_test.dart \
//   --target integration_test/week_icon_screens_test.dart --flavor pichu
import 'dart:io';

import 'package:alcohol_neon/auth/auth_service.dart';
import 'package:alcohol_neon/core/navigation.dart';
import 'package:alcohol_neon/features/dashboard/dashboard_view.dart';
import 'package:alcohol_neon/features/dashboard/week_button.dart';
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

  testWidgets('Week icon looks in the Today header', (tester) async {
    var converted = false;
    for (final look in WeekLook.values) {
      WeekButton.look = look;
      for (final mode in [ThemeMode.light, ThemeMode.dark]) {
        final h = SessionHarness(
          respond: (r) async => r.url.path.endsWith('/overview')
              ? jsonResponse({
                  ...overviewBody(),
                  'habits': [overviewHabit('h1', 'Morning run')],
                })
              : null,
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
        await wait(tester, 3000);
        if (Platform.isAndroid && !converted) {
          await binding.convertFlutterSurfaceToImage();
          converted = true;
        }
        await binding.takeScreenshot(
          'week-${look.name}-${mode.name}-$platform',
        );
        await tester.pumpWidget(const SizedBox.shrink());
        await wait(tester, 300);
        links.dispose();
        h.dispose();
      }
    }
  });
}
