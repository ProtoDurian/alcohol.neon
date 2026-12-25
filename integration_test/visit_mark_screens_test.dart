// Today's visit card with the butterfly mark (option B, D's Gaegu count),
// for side-by-side checks with the mockup: the first open of the day (the
// butterfly lands), a later open the same day, and Reduce Motion, in light
// and dark. No account: the card gets a fixed 2-day greeting.
// Android: gh workflow run android-e2e.yaml -f test=integration_test/visit_mark_screens_test.dart \
//   -f account=none -f peer_account=none
import 'dart:io';

import 'package:alcohol_neon/features/visit/visit_card.dart';
import 'package:alcohol_neon/features/visit/visit_controller.dart';
import 'package:alcohol_neon/features/visit/visit_streak.dart';
import 'package:alcohol_neon/theme/app_theme.dart';
import 'package:alcohol_neon/widgets/glass_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/qa.dart';

void main() {
  final binding = initQaBinding();

  testWidgets('visit card butterfly: first open, later open, Reduce Motion', (
    tester,
  ) async {
    final today = DateTime.now().toUtc();
    final day = DateTime.utc(today.year, today.month, today.day);
    VisitGreeting greeting({bool counted = false}) => VisitGreeting(
      streak: computeVisitStreak([
        day.subtract(const Duration(days: 1)),
        day,
      ], day),
      first: false,
      offline: false,
      counted: counted,
    );

    Future<void> show(
      String name,
      ThemeMode mode, {
      bool counted = false,
      bool reduceMotion = false,
    }) async {
      VisitLanding.resetPlayed();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: mode,
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(disableAnimations: reduceMotion),
              child: GlassPage(
                title: 'Today',
                tab: true,
                children: [
                  VisitCard(
                    greeting: greeting(counted: counted),
                    hour: 9,
                    onOpen: () {},
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await screenshot(
        binding,
        tester,
        'visit-$name-${mode.name}',
        settle: const Duration(milliseconds: 1500),
      );
    }

    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      await show('first', mode);
      await show('later', mode, counted: true);
      await show('reduce-motion', mode, reduceMotion: true);
    }
    // Leaves time for a screen recording to catch the last frame.
    if (Platform.isIOS) await tester.pump(const Duration(seconds: 1));
  });
}
