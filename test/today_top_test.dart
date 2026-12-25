// Today's top, layout E: the small sign's words, the signs' screen reader
// labels and taps, Wisp napping and the signs turning blue once all is done,
// a long visit count fitting its sign, and the daily landing from Wisp to
// the "Day N" sign.
import 'package:alcohol_neon/features/dashboard/circle_week.dart';
import 'package:alcohol_neon/features/dashboard/today_top.dart';
import 'package:alcohol_neon/features/visit/visit_card.dart';
import 'package:alcohol_neon/features/visit/visit_controller.dart';
import 'package:alcohol_neon/features/visit/visit_streak.dart';
import 'package:alcohol_neon/theme/app_theme.dart';
import 'package:alcohol_neon/theme/colour_setting.dart';
import 'package:alcohol_neon/theme/raised_paper.dart';
import 'package:alcohol_neon/widgets/wisp.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

DateTime d(int day) => DateTime.utc(2026, 12, day);

VisitGreeting greeting(int count, {bool counted = true}) {
  final dates = [for (var i = count - 1; i >= 0; i--) d(25 - i)];
  final s = computeVisitStreak(dates, d(25));
  return VisitGreeting(
    streak: VisitStreak(
      current: count,
      best: count,
      today: s.today,
      lastVisit: s.lastVisit,
      previousVisit: s.previousVisit,
      last7Days: s.last7Days,
    ),
    first: false,
    offline: false,
    counted: counted,
  );
}

void main() {
  test('the small sign says what is left in words, then digits', () {
    String say(int left, int total, {bool firstDay = false}) =>
        leftToGo(left: left, total: total, firstDay: firstDay);
    expect(say(1, 5), 'one to go');
    expect(say(3, 5), 'three to go');
    expect(say(10, 12), 'ten to go');
    expect(say(11, 12), '11 to go');
    expect(say(0, 5), 'all done!');
    expect(say(0, 0), 'nothing due');
    // A new user's first day, until the first tick.
    expect(say(2, 2, firstDay: true), 'start here');
    expect(say(1, 2, firstDay: true), 'one to go');
  });

  // The branch, Wisp and the signs show once Wisp's file has loaded, which
  // needs real time, not a test's fake clock.
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Wisp.preload(WispPose.hanging);
  });

  late List<String> haptics;
  setUp(() {
    VisitLanding.resetPlayed();
    haptics = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            haptics.add(call.arguments as String);
          }
          return null;
        });
  });

  final opened = <String>[];
  Future<void> pump(
    WidgetTester tester, {
    required int left,
    int total = 5,
    VisitGreeting? visit,
    bool known = true,
  }) async {
    opened.clear();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightFor(AppColour.sky),
        home: Scaffold(
          body: TodayTop(
            left: left,
            total: total,
            greeting: known ? visit ?? greeting(40) : null,
            friends: const [CircleMember('Mei', 50)],
            onOpenDay: (at) => opened.add('day ${at.name}'),
            onOpenVisit: () => opened.add('visit'),
            inbox: false,
          ),
        ),
      ),
    );
  }

  Color signColour(WidgetTester tester, String label) => tester
      .widget<PaperCard>(
        find.descendant(
          of: find.bySemanticsLabel(label),
          matching: find.byType(PaperCard),
        ),
      )
      .color!;

  testWidgets('the signs say the streak and what is left, and open the '
      'visit sheet and the day sheet; the faces open the circle', (
    tester,
  ) async {
    await pump(tester, left: 1);
    await tester.pump();
    expect(find.text('Day 40'), findsOneWidget);
    expect(find.text('one to go'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Visit streak, day 40'));
    await tester.tap(find.bySemanticsLabel('1 habit left today'));
    await tester.tap(find.bySemanticsLabel(RegExp('^Your circle')));
    expect(opened, ['visit', 'day top', 'day circle']);

    await pump(tester, left: 3);
    expect(find.bySemanticsLabel('3 habits left today'), findsOneWidget);
  });

  testWidgets('a sign never hangs alone: the branch, Wisp and both signs '
      'wait for the visit streak, or show without it after a while', (
    tester,
  ) async {
    // Whether the group with the small sign is in sight.
    bool seen() =>
        tester
            .widget<AnimatedOpacity>(
              find.ancestor(
                of: find.text('one to go'),
                matching: find.byWidgetPredicate(
                  (w) => w is AnimatedOpacity && w.alwaysIncludeSemantics,
                ),
              ),
            )
            .opacity ==
        1;
    await pump(tester, left: 1, known: false);
    await tester.pump(const Duration(milliseconds: 500));
    expect(seen(), isFalse);
    await pump(tester, left: 1);
    await tester.pump();
    expect(seen(), isTrue);
    expect(find.text('Day 40'), findsOneWidget);

    // Offline on a first open: no streak, so the rest shows after a while.
    await tester.pumpWidget(const SizedBox.shrink());
    await pump(tester, left: 1, known: false);
    await tester.pump(const Duration(milliseconds: 1400));
    expect(seen(), isFalse);
    await tester.pump(const Duration(milliseconds: 200));
    expect(seen(), isTrue);
    expect(find.text('Day 40'), findsNothing);
  });

  testWidgets('Wisp swings while there is something to do; all done, he '
      'naps and both signs turn blue', (tester) async {
    await pump(tester, left: 1);
    await tester.pump();
    final paper = Paper.skyLight;
    expect(tester.widget<Wisp>(find.byType(Wisp)).clip, WispClip.swing);
    expect(signColour(tester, '1 habit left today'), paper.glass);

    await pump(tester, left: 0);
    await tester.pump();
    final pop = Color.lerp(paper.glass, paper.pop, 0.6);
    expect(tester.widget<Wisp>(find.byType(Wisp)).clip, WispClip.hangNap);
    expect(signColour(tester, 'All done today'), pop);
    expect(signColour(tester, 'Visit streak, day 40'), pop);
    expect(find.text('all done!'), findsOneWidget);
  });

  testWidgets('10,000 days shrinks to fit; the sign keeps its size', (
    tester,
  ) async {
    for (final n in [1, 128, 10000]) {
      await pump(tester, left: 2, visit: greeting(n));
      await tester.pump();
      final sign = find.bySemanticsLabel('Visit streak, day ${visitNumber(n)}');
      final card = find.descendant(of: sign, matching: find.byType(PaperCard));
      expect(tester.getSize(card), const Size(124, 58));
      final text = tester.getRect(find.text('Day ${visitNumber(n)}'));
      final box = tester.getRect(card);
      // Rotated 1.5°, so allow a hair at the ends.
      expect(text.left, greaterThan(box.left));
      expect(text.right, lessThan(box.right));
    }
  });

  testWidgets('first open: the butterfly lifts off Wisp, lands on the "Day" '
      'sign, the number steps and 1 buzz as it lands', (tester) async {
    await pump(tester, left: 1, visit: greeting(40, counted: false));
    await tester.pump(); // it flies once Wisp and the sign are laid out
    final wisp = tester.getRect(find.byType(Wisp));
    Finder flying() =>
        find.byWidgetPredicate((w) => w is Image && w.image == visitButterfly);
    // The flier is the one above the screen; the sign's own is hidden.
    Offset flier() => tester.getCenter(flying().last);
    expect(
      (flier() - (wisp.topLeft + Offset(wisp.width * .447, wisp.height * .517)))
          .distance,
      lessThan(4),
    );
    for (var ms = 50; ms <= 2300; ms += 50) {
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Day 39'), findsOneWidget);
      expect(haptics, isEmpty);
    }
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Day 40'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 100));
    expect(haptics, ['HapticFeedbackType.lightImpact']);
    // It rests on the sign's top left corner.
    final sign = tester.getRect(find.bySemanticsLabel('Visit streak, day 40'));
    final mark = tester.getCenter(flying());
    expect(mark.dx, closeTo(sign.left + 8, 3));
    expect(mark.dy, closeTo(sign.top - 6.5, 3));
  });
}
