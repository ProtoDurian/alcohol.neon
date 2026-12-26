// Today's rows show zinc's habit streak on the days that protect it
// (vacation, skipped, frozen) as well as open and done, and hide it on
// missed and paused rows, where it would mislead.
import 'package:alcohol_neon/core/navigation.dart';
import 'package:alcohol_neon/features/dashboard/dashboard_view.dart';
import 'package:alcohol_neon/session/session_controller.dart';
import 'package:alcohol_neon/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import 'support/session_harness.dart';

/// Name, today's status and streak; paused has no status.
const _rows = [
  ('Open', 'not_applicable', 11),
  ('Done', 'succeeded', 12),
  ('Away', 'vacation', 13),
  ('Skipped', 'skip', 14),
  ('Frozen', 'frozen', 15),
  ('Missed', 'failed', 16),
  ('Paused', 'not_applicable', 17),
];

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const timezoneChannel = MethodChannel('flutter_timezone');
  const widgetChannel = MethodChannel('home_widget');

  setUpAll(loadHarnessConfig);
  setUp(() {
    PackageInfo.setMockInitialValues(
      appName: 'LazyTax',
      packageName: 'cloud.durian.pichu.alcohol.neon.app',
      version: '1',
      buildNumber: '1',
      buildSignature: '',
    );
    messenger.setMockMethodCallHandler(timezoneChannel, (_) async {
      throw PlatformException(code: 'unavailable');
    });
    messenger.setMockMethodCallHandler(widgetChannel, (_) async => true);
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(timezoneChannel, null);
    messenger.setMockMethodCallHandler(widgetChannel, null);
  });

  testWidgets('the streak shows on protected days, not on missed or paused', (
    tester,
  ) async {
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
                  'enabled': name != 'Paused',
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
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ChangeNotifierProvider<SessionController>.value(
        value: h.session,
        child: MaterialApp(
          theme: AppTheme.light,
          navigatorObservers: [routeObserver],
          home: const DashboardView(),
        ),
      ),
    );
    // Wisp keeps moving, so pump a while instead of waiting to settle.
    Future<void> wait() async {
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await wait();
    // The finished rows sit under their header.
    await tester.tap(find.text('Finished today'));
    await wait();
    Finder streakOf(int days) => find.byWidgetPredicate(
      (w) => w is Semantics && w.properties.label == '$days day streak',
    );
    expect(find.text('Away'), findsOneWidget);

    for (final (name, _, streak) in _rows) {
      final shown = !{'Missed', 'Paused'}.contains(name);
      expect(
        streakOf(streak),
        shown ? findsOneWidget : findsNothing,
        reason: name,
      );
    }

    await tester.pumpWidget(const SizedBox.shrink());
    h.dispose();
  });
}
