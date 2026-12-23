// The visit streak sheet (look A) for side-by-side checks with the approved
// mockup: its states in light and dark, the Me row, and 1, 12, 128, 1,024
// and 10,000 days on the sheet, Today's card and the Me row.
// Android: gh workflow run android-e2e.yaml -f test=integration_test/visit_sheet_screens_test.dart \
//   -f account=none -f peer_account=none
import 'dart:io';

import 'package:alcohol_neon/features/dashboard/day_sheet.dart';
import 'package:alcohol_neon/features/visit/visit_card.dart';
import 'package:alcohol_neon/features/visit/visit_controller.dart';
import 'package:alcohol_neon/features/visit/visit_sheet.dart';
import 'package:alcohol_neon/features/visit/visit_streak.dart';
import 'package:alcohol_neon/theme/app_theme.dart';
import 'package:alcohol_neon/widgets/glass_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/qa.dart';

final _today = DateTime.now().toUtc();
final _day = DateTime.utc(_today.year, _today.month, _today.day);

/// A run of [n] days ending today; [best] adds an older, longer run after
/// [off] days away.
VisitStreak run(int n, {int best = 0, int off = 2}) => computeVisitStreak([
  for (var i = 0; i < best; i++) _day.subtract(Duration(days: n + off + i)),
  for (var i = 0; i < n; i++) _day.subtract(Duration(days: i)),
], _day);

void main() {
  final binding = initQaBinding();

  testWidgets('Visit sheet look A', (tester) async {
    binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: false);
    addTearDown(binding.platformDispatcher.clearAccessibilityFeaturesTestValue);

    Future<void> app(ThemeMode mode, Widget Function(BuildContext) page) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: mode,
          home: Builder(builder: page),
        ),
      );
    }

    Widget card(int n) => VisitCard(
      greeting: VisitGreeting(
        streak: run(n),
        first: false,
        offline: false,
        counted: true,
      ),
      hour: 9,
      onOpen: () {},
    );

    Widget row(int n) => VisitRow(days: n, onTap: () {});

    /// The sheet over Today, after the butterfly lands.
    Future<void> sheet(
      ThemeMode mode,
      VisitStreak? s,
      int best, {
      bool offline = false,
    }) async {
      await app(
        mode,
        (context) => GlassPage(
          title: 'Today',
          tab: true,
          children: [
            card(s?.current ?? 5),
            TextButton(
              onPressed: () => showDaySheet(
                context,
                (_) => VisitSheet(streak: s, best: best, offline: offline),
              ),
              child: const Text('open'),
            ),
          ],
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(seconds: 3));
    }

    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      final m = mode.name;
      for (final (name, s, best, offline) in [
        ('normal', run(5, best: 12), 12, false),
        ('first', run(1), 1, false),
        ('best', run(13), 13, false),
        ('d3', run(128, best: 140), 140, false),
        ('d4', run(1024, best: 1200), 1200, false),
        ('d5', run(10000, best: 10950), 10950, false),
        ('off', run(1, best: 12), 12, false),
        ('offline', run(5, best: 12), 12, true),
        ('load', null, 0, false),
      ]) {
        await sheet(mode, s, best, offline: offline);
        await screenshot(binding, tester, 'sheet-$name-$m');
      }
      for (final n in [1, 12]) {
        await sheet(mode, run(n), n);
        await screenshot(binding, tester, 'sheet-n$n-$m');
      }
      // Me: the small row, then loading.
      for (final (name, days) in [('me', 5), ('me-load', null)]) {
        await app(
          mode,
          (_) => GlassPage(
            title: 'Me',
            tab: true,
            children: [VisitRow(days: days, onTap: () {})],
          ),
        );
        await screenshot(binding, tester, '$name-$m');
      }
      // Today's card and the Me row at every length.
      for (final (name, item) in [('card', card), ('row', row)]) {
        await app(
          mode,
          (_) => GlassPage(
            title: name == 'card' ? 'Today' : 'Me',
            tab: true,
            children: [
              for (final n in [1, 12, 128, 1024, 10000]) ...[
                item(n),
                const SizedBox(height: 8),
              ],
            ],
          ),
        );
        await screenshot(
          binding,
          tester,
          'fit-$name-$m',
          settle: const Duration(seconds: 2),
        );
      }
    }
    if (Platform.isIOS) await tester.pump(const Duration(seconds: 1));
  });
}
