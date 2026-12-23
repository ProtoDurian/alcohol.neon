// The visit streak sheet (look A): its 7 states, the number size rule
// shared with Today's card and the Me row, and the butterfly's flight.
import 'package:alcohol_neon/features/visit/visit_card.dart';
import 'package:alcohol_neon/features/visit/visit_sheet.dart';
import 'package:alcohol_neon/features/visit/visit_streak.dart';
import 'package:alcohol_neon/theme/app_theme.dart';
import 'package:alcohol_neon/theme/colour_setting.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final today = DateTime.utc(2026, 12, 23);

/// A run of [n] days ending today, after [off] days away.
VisitStreak run(int n, {int off = 0, int before = 0}) => computeVisitStreak([
  for (var i = 0; i < before; i++) today.subtract(Duration(days: n + off + i)),
  for (var i = 0; i < n; i++) today.subtract(Duration(days: i)),
], today);

void main() {
  test('commas from 1,000', () {
    expect(visitNumber(999), '999');
    expect(visitNumber(1024), '1,024');
    expect(visitNumber(10000), '10,000');
    expect(visitNumber(1234567), '1,234,567');
    expect(visitDays(1), '1 day');
    expect(visitDays(1000), '1,000 days');
  });

  test('1 size rule by digit count for the page, the card and the row', () {
    double s(int n, VisitNumberAt at) => visitNumberSize(n, at);
    for (final (n, page, card, row) in [
      (1, 150, 42, 28),
      (12, 150, 42, 28),
      (128, 100, 42, 28),
      (1024, 64, 34, 24),
      (10000, 52, 30, 22),
      (123456, 52, 30, 22),
    ]) {
      expect(
        [s(n, .page), s(n, .card), s(n, .row)],
        [page, card, row],
        reason: '$n',
      );
    }
    // The 1 line is sized by the day it names: day 999 asks for day 1,000.
    expect(s(999 + 1, VisitNumberAt.line), 22);
    expect(s(998 + 1, VisitNumberAt.line), 25);
  });

  test('the 7 states, first match wins', () {
    VisitSheetState st(VisitStreak? s, int best, {bool offline = false}) =>
        VisitSheetState.of(s, best, offline: offline);
    expect(st(null, 12), VisitSheetState.loading);
    expect(st(run(5), 12, offline: true), VisitSheetState.offline);
    expect(st(run(1, off: 3, before: 12), 12), VisitSheetState.back);
    expect(st(run(13), 13), VisitSheetState.newBest);
    expect(st(run(1), 1), VisitSheetState.dayOne);
    expect(st(run(5), 12), VisitSheetState.usual);
    expect(VisitSheetState.usual.line(128), 'Come back tomorrow for day 129.');
    expect(
      VisitSheetState.usual.line(999),
      'Come back tomorrow for day 1,000.',
    );
    expect(VisitSheetState.back.line(1), 'Welcome back! Day 1 again.');
  });

  Future<void> open(
    WidgetTester tester,
    VisitStreak? s,
    int best, {
    bool reduceMotion = false,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightFor(AppColour.sky),
        home: MediaQuery(
          data: MediaQueryData(
            size: const Size(390, 844),
            disableAnimations: reduceMotion,
          ),
          child: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: VisitSheet(streak: s, best: best),
            ),
          ),
        ),
      ),
    );
  }

  Finder butterfly() =>
      find.byWidgetPredicate((w) => w is Image && w.image == visitButterfly);

  testWidgets('no Done button; Best shows only below your best', (
    tester,
  ) async {
    await open(tester, run(5), 12);
    await tester.pumpAndSettle();
    expect(find.text('Done'), findsNothing);
    expect(find.text('Best: 12 days'), findsOneWidget);
    expect(find.text('Come back tomorrow for day 6.'), findsOneWidget);
    await open(tester, run(13), 13);
    await tester.pumpAndSettle();
    expect(find.textContaining('Best:'), findsNothing);
    expect(find.text('Your best yet!'), findsOneWidget);
  });

  testWidgets('loading shows no number, days or butterfly', (tester) async {
    await open(tester, null, 0);
    await tester.pumpAndSettle();
    expect(find.text('Getting your streak…'), findsOneWidget);
    expect(find.text('1'), findsNothing);
    expect(butterfly(), findsNothing);
  });

  testWidgets('the butterfly flies from Wisp to the number, and sits there '
      'still under Reduce Motion', (tester) async {
    await open(tester, run(5), 12);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350 + 1050));
    final mid = tester.getCenter(butterfly());
    await tester.pumpAndSettle();
    final rest = tester.getCenter(butterfly());
    expect((mid - rest).distance, greaterThan(30));
    await open(tester, run(5), 12, reduceMotion: true);
    await tester.pump();
    final calm = tester.getCenter(butterfly());
    await tester.pump(const Duration(seconds: 3));
    expect(tester.getCenter(butterfly()), calm);
  });

  testWidgets('the butterfly never covers or leaves the number, at any '
      'length', (tester) async {
    for (final n in [1, 12, 128, 1024, 10000]) {
      await open(tester, run(n), n);
      await tester.pumpAndSettle();
      final number = tester.getRect(find.text(visitNumber(n)));
      final bug = tester.getRect(butterfly());
      final page = tester.getRect(
        find.bySemanticsLabel(RegExp('^Visit streak, ')),
      );
      // It sits at the top right (1 or 2 digits) or above the last digit,
      // never over the middle of the number, and stays on the page.
      expect(bug.center.dx, greaterThan(number.center.dx), reason: '$n');
      expect(bug.center.dy, lessThan(number.center.dy), reason: '$n');
      expect(page.inflate(20).contains(bug.topRight), isTrue, reason: '$n');
      expect(page.contains(number.topLeft), isTrue, reason: '$n');
      expect(page.contains(number.bottomRight), isTrue, reason: '$n');
    }
  });
}
