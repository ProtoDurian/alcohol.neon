// The visit streak on a real device against pichu: Today's card on the
// first open of the day, its sheet, closing it, Today's habit rows, and the
// Me row, each in light and dark. Which card shows depends on the account's
// visits (first visit, back after days off, a run of days).
// Run: scripts/e2e/run-android.sh integration_test/visit_streak_test.dart --account qa1
import 'package:alcohol_neon/features/profile/profile_view.dart';
import 'package:alcohol_neon/features/visit/visit_card.dart';
import 'package:alcohol_neon/features/visit/visit_sheet.dart';
import 'package:alcohol_neon/theme/appearance_setting.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/qa.dart';

void main() {
  final binding = initQaBinding();

  testWidgets('visit card, sheet, Today and Me in light and dark', (
    tester,
  ) async {
    Future<void> both(String name) async {
      for (final mode in [ThemeMode.light, ThemeMode.dark]) {
        AppearanceSetting.instance.value = mode;
        await tester.pump(const Duration(milliseconds: 300));
        await screenshot(binding, tester, '$name-${mode.name}');
      }
    }

    // Built with --dart-define=QA_DARK=true, the app starts dark, so the
    // recording shows the dark splash and card animation.
    if (const bool.fromEnvironment('QA_DARK')) {
      AppearanceSetting.instance.value = ThemeMode.dark;
    }
    await launchSignedIn(tester);
    await waitFor(tester, find.byType(VisitCard));
    // The tick lands at 800 ms; the screenshot settles past it.
    await both('card');

    await tester.tap(find.byType(VisitCard));
    await waitFor(tester, find.byType(VisitSheet));
    await both('sheet');
    // No Done button: tap outside the sheet.
    await tester.tapAt(const Offset(20, 80));
    await waitForGone(tester, find.byType(VisitSheet));

    await tester.tap(find.byTooltip('Close visit card'));
    await waitForGone(tester, find.byType(VisitCard));
    await both('today');

    await openTab(tester, 'Me');
    await tester.scrollUntilVisible(
      find.text('Visit streak'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(ProfileView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    // Centre the row, so the capture shows it among its neighbours.
    await Scrollable.ensureVisible(
      tester.element(find.text('Visit streak')),
      alignment: 0.4,
    );
    await tester.pump(const Duration(milliseconds: 300));
    await both('me');

    // Back to Today the same day: no card.
    await openTab(tester, 'Today');
    expect(find.byType(VisitCard), findsNothing);
    AppearanceSetting.instance.value = ThemeMode.system;
  });
}
