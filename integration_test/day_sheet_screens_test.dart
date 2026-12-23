// Today's day sheet (look D) for side-by-side checks with the approved
// mockup: 0, 1, 3, 6 and 12 friends and "See all", in light and dark, plus
// the other week states in light.
// Android: gh workflow run android-e2e.yaml -f test=integration_test/day_sheet_screens_test.dart \
//   -f account=none -f peer_account=none
import 'dart:io';

import 'package:alcohol_neon/features/dashboard/circle_week.dart';
import 'package:alcohol_neon/features/dashboard/circle_week_controller.dart';
import 'package:alcohol_neon/features/dashboard/day_sheet.dart';
import 'package:alcohol_neon/theme/app_theme.dart';
import 'package:alcohol_neon/widgets/glass_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/qa.dart';

// The mockup's friends, in its order.
const _friends = [
  ('Jim', 100), ('Ana', 50), ('Mei', 0), ('Sam', -1), ('Ben', 75), //
  ('Zoe', 100), ('Kai', 25), ('Christopher', 0), ('Lin', 100),
  ('Ivy', 80), ('Raj', 100), ('Eva', 40),
];

List<CircleMember> friends(int n) => [
  for (final (name, p) in _friends.take(n))
    CircleMember(name, p < 0 ? 0 : p, rest: p < 0),
];

const p = WeekDayState.perfect,
    x = WeekDayState.notPerfect,
    o = WeekDayState.pending,
    r = WeekDayState.rest;

void main() {
  final binding = initQaBinding();

  testWidgets('Day sheet look D', (tester) async {
    binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: false);
    addTearDown(binding.platformDispatcher.clearAccessibilityFeaturesTestValue);

    Future<void> show(
      ThemeMode mode, {
      int n = 6,
      List<WeekDayState>? days = const [p, p, p, o, o, o, o],
      int today = 3,
      ({int have, int cap})? freezes = (have: 2, cap: 3),
      int done = 3,
      bool loading = false,
      bool list = false,
    }) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: mode,
          home: Builder(
            builder: (context) => GlassPage(
              title: 'Today',
              tab: true,
              children: [
                TextButton(
                  onPressed: () => showDaySheet(
                    context,
                    (_) => DaySheet(
                      at: DaySection.top,
                      me: CircleMember(
                        'You',
                        (100 * done / 5).round(),
                        me: true,
                        done: done,
                        counted: 5,
                      ),
                      friends: loading ? null : friends(n),
                      friendsFailed: false,
                      week: loading || days == null
                          ? null
                          : PerfectWeek(days, today, earns: true),
                      weekFailed: false,
                      freezes: loading ? null : freezes,
                      onInvite: () {},
                    ),
                  ),
                  child: const Text('open'),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      // The flight: 0.3 s wait, 2.7 s, then the dip.
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(seconds: 4));
      if (list) {
        await tester.tap(find.text('See all $n'));
        await tester.pump(const Duration(milliseconds: 600));
      }
    }

    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      final m = mode.name;
      for (final n in [0, 1, 3, 6, 12]) {
        await show(mode, n: n);
        await screenshot(binding, tester, 'day-$n-$m');
      }
      for (final n in [6, 12]) {
        await show(mode, n: n, list: true);
        await screenshot(binding, tester, 'day-all$n-$m');
      }
    }
    await show(
      ThemeMode.light,
      n: 3,
      days: const [p, p, x, o, o, o, o],
      done: 1,
    );
    await screenshot(binding, tester, 'day-missed-light');
    await show(
      ThemeMode.light,
      n: 3,
      days: const [p, p, p, p, p, p, p],
      today: 6,
      done: 5,
    );
    await screenshot(binding, tester, 'day-perfect-light');
    await show(ThemeMode.light, n: 3, freezes: null);
    await screenshot(binding, tester, 'day-free-light');
    await show(ThemeMode.light, loading: true);
    await screenshot(binding, tester, 'day-loading-light');
    await show(
      ThemeMode.light,
      n: 0,
      days: const [r, p, p, o, o, o, o],
      freezes: (have: 0, cap: 3),
    );
    await screenshot(binding, tester, 'day-alone-light');
    if (Platform.isIOS) await tester.pump(const Duration(seconds: 1));
  });
}
