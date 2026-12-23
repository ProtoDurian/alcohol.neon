// Today's visit card with the live Wisp, for side-by-side checks with the
// approved mockup: Wisp daydreaming (a later open), cheering on the first
// open, and the perfect-week flight at its key frames, in light and dark.
// The empty Today (Wisp waving) is in button_screens_test.dart.
// Android: gh workflow run android-e2e.yaml -f test=integration_test/today_wisp_screens_test.dart \
//   -f account=none -f peer_account=none
import 'dart:io';

import 'package:alcohol_neon/features/visit/visit_card.dart';
import 'package:alcohol_neon/features/visit/visit_controller.dart';
import 'package:alcohol_neon/features/visit/visit_streak.dart';
import 'package:alcohol_neon/theme/app_theme.dart';
import 'package:alcohol_neon/widgets/glass_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/qa.dart';

void main() {
  final binding = initQaBinding();

  testWidgets('Today Wisp: daydream, cheer, perfect-week flight', (
    tester,
  ) async {
    // The Android emulator runs with animations off, which Flutter reads as
    // Reduce Motion: turn them back on to shoot the motion.
    binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: false);
    addTearDown(binding.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final today = DateTime.now().toUtc();
    final day = DateTime.utc(today.year, today.month, today.day);
    VisitGreeting greeting({bool counted = false}) => VisitGreeting(
      streak: computeVisitStreak([
        for (var i = 6; i >= 0; i--) day.subtract(Duration(days: i)),
      ], day),
      first: false,
      offline: false,
      counted: counted,
    );

    Future<void> show(
      ThemeMode mode, {
      bool counted = false,
      ValueNotifier<bool>? flight,
    }) async {
      VisitCard.resetPlayed();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: mode,
          home: GlassPage(
            title: 'Today',
            tab: true,
            children: [
              VisitCard(
                greeting: greeting(counted: counted),
                hour: 9,
                onOpen: () {},
                flight: flight,
              ),
            ],
          ),
        ),
      );
    }

    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      final m = mode.name;
      await show(mode, counted: true);
      await screenshot(
        binding,
        tester,
        'wisp-daydream-$m',
        settle: const Duration(seconds: 2),
      );

      await show(mode);
      await screenshot(
        binding,
        tester,
        'wisp-cheer-$m',
        settle: const Duration(milliseconds: 700),
      );

      // A screenshot takes real time while the flight keeps going, so each
      // frame gets its own flight, 20 times slower, to land the shot on it.
      for (final ms in [0, 160, 275, 505, 735, 965]) {
        final flight = ValueNotifier(false);
        await show(mode, counted: true, flight: flight);
        await tester.pump(const Duration(seconds: 1));
        timeDilation = 20;
        flight.value = true;
        await screenshot(
          binding,
          tester,
          'flight-${ms.toString().padLeft(4, '0')}-$m',
          settle: Duration(milliseconds: ms * 20),
        );
        timeDilation = 1;
        await tester.pump(const Duration(seconds: 2));
      }
      await screenshot(binding, tester, 'flight-after-$m');
    }
    if (Platform.isIOS) await tester.pump(const Duration(seconds: 1));
  });
}
