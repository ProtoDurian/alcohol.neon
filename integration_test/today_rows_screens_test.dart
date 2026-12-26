// Today's finished rows with their habit streak: vacation, skipped, frozen
// and done keep the flame, missed hides it. Shot at normal and large text,
// light and dark, from a fake zinc (no account).
// Android: gh workflow run android-e2e.yaml -f test=integration_test/today_rows_screens_test.dart \
//   -f account=none -f peer_account=none
// iOS simulator: flutter drive --driver test_driver/integration_test.dart \
//   --target integration_test/today_rows_screens_test.dart --flavor pichu
import 'dart:io';

import 'package:alcohol_neon/auth/auth_service.dart';
import 'package:alcohol_neon/core/navigation.dart';
import 'package:alcohol_neon/features/dashboard/dashboard_view.dart';
import 'package:alcohol_neon/features/dashboard/row_hint.dart';
import 'package:alcohol_neon/features/nfc/nfc_deep_links.dart';
import 'package:alcohol_neon/services/notification_service.dart';
import 'package:alcohol_neon/session/session_controller.dart';
import 'package:alcohol_neon/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../test/support/session_harness.dart';
import 'support/qa.dart' show initQaBinding;

/// Name, today's status and zinc's current streak.
const _rows = [
  ('Read', 'not_applicable', 6),
  ('Walk', 'vacation', 10),
  ('Stretch', 'skip', 8),
  ('Water', 'frozen', 21),
  ('Journal', 'succeeded', 4),
  ('Meditate', 'failed', 3),
];

void main() {
  final binding = initQaBinding();
  final platform = Platform.isIOS ? 'ios' : 'android';
  var converted = false;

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
  setUp(() => converted = false);

  testWidgets('Today rows keep the streak on protected days', (tester) async {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      for (final scale in [1.0, 1.5]) {
        RowHint.instance.dismiss();
        final h = SessionHarness(
          respond: (r) async {
            if (!r.url.path.endsWith('/overview')) return null;
            return jsonResponse({
              ...overviewBody(),
              'habits': [
                for (final (i, (name, status, streak)) in _rows.indexed)
                  () {
                    final habit = overviewHabit('h$i', name, status: status);
                    return {
                      ...habit,
                      'status': {
                        ...habit['status']! as Map<String, Object?>,
                        'currentStreak': streak,
                      },
                    };
                  }(),
              ],
            });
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
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: const DashboardView(),
            ),
          ),
        );
        await wait(tester, 3000);
        await tester.tap(find.text('Finished today'));
        await wait(tester, 800);
        // The vacation row near the top, with the rows under it.
        await Scrollable.ensureVisible(
          tester.element(find.text('Walk')),
          alignment: 0.1,
        );
        await wait(tester, 800);
        if (Platform.isAndroid && !converted) {
          await binding.convertFlutterSurfaceToImage();
          converted = true;
        }
        await binding.takeScreenshot(
          'rows-${scale == 1 ? 'normal' : 'large'}-${mode.name}-$platform',
        );
        await tester.pumpWidget(const SizedBox.shrink());
        await wait(tester, 300);
        links.dispose();
        h.dispose();
      }
    }
  });
}
