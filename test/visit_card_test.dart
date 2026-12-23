// Today's visit card: the approved timing (the butterfly flies from Wisp's
// hand to the count, the count steps at 250 ms, 1 light haptic as it lands
// at 600 ms), Reduce Motion, once a day, closing, and its copy per state.
import 'package:alcohol_neon/features/visit/visit_card.dart';
import 'package:alcohol_neon/features/visit/visit_controller.dart';
import 'package:alcohol_neon/features/visit/visit_streak.dart';
import 'package:alcohol_neon/theme/app_theme.dart';
import 'package:alcohol_neon/theme/colour_setting.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

DateTime d(int day) => DateTime.utc(2026, 12, day);

VisitGreeting greeting(
  List<DateTime> dates, {
  bool first = false,
  bool offline = false,
  bool counted = false,
}) => VisitGreeting(
  streak: computeVisitStreak(dates, dates.last),
  first: first,
  offline: offline,
  counted: counted,
);

void main() {
  late List<String> haptics;
  setUp(() {
    VisitCard.resetPlayed();
    haptics = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            haptics.add(call.arguments as String);
          }
          return null;
        });
  });

  Future<void> pump(
    WidgetTester tester,
    VisitGreeting g, {
    bool reduceMotion = false,
    double textScale = 1,
    VoidCallback? onOpen,
    Brightness brightness = Brightness.light,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: brightness == Brightness.light
          ? AppTheme.lightFor(AppColour.sky)
          : AppTheme.darkFor(AppColour.sky),
      home: MediaQuery(
        data: MediaQueryData(
          disableAnimations: reduceMotion,
          textScaler: TextScaler.linear(textScale),
        ),
        child: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: VisitCard(greeting: g, hour: 9, onOpen: onOpen ?? () {}),
          ),
        ),
      ),
    ),
  );

  Finder days(String text) => find.text(text, findRichText: true);
  Finder butterfly() =>
      find.byWidgetPredicate((w) => w is Image && w.image == visitButterfly);
  // The butterfly's resting place: on the count, left of Wisp.
  Offset rest(WidgetTester tester) => tester.getCenter(butterfly());
  bool resting(WidgetTester tester) {
    final c = tester.getCenter(butterfly());
    final count = tester.getTopRight(days('5 days'));
    return (c.dx - count.dx - 22).abs() < 1;
  }

  final fiveDays = [d(17), d(18), d(19), d(20), d(21)];

  testWidgets('first open: the butterfly flies from Wisp to the count, the '
      'count steps 4 → 5 at 250 ms, 1 buzz as it lands', (tester) async {
    await pump(tester, greeting(fiveDays));
    await tester
        .pump(); // the flight starts once Wisp and the count are laid out
    final wisp = tester.getCenter(
      find.byWidgetPredicate((w) => w is Image && w.image == visitCardWisp),
    );
    // It takes off from Wisp's hand, on the right of the card.
    final start = rest(tester);
    expect((start.dx - wisp.dx).abs(), lessThan(46));
    await tester.pump(const Duration(milliseconds: 100));
    expect(days('4 days'), findsOneWidget);
    final early = rest(tester);
    expect(early.dx, lessThan(start.dx));
    expect(haptics, isEmpty);

    await tester.pump(const Duration(milliseconds: 200)); // 300 ms
    expect(days('5 days'), findsOneWidget);
    expect(rest(tester).dx, lessThan(early.dx));
    expect(haptics, isEmpty);

    await tester.pump(const Duration(milliseconds: 250)); // 550 ms
    expect(haptics, isEmpty);
    await tester.pump(const Duration(milliseconds: 100)); // 650 ms
    expect(haptics, ['HapticFeedbackType.lightImpact']);

    await tester.pumpAndSettle();
    expect(days('5 days'), findsOneWidget);
    expect(resting(tester), isTrue);
    expect(start.dx - rest(tester).dx, greaterThan(150));
    expect(haptics, hasLength(1));
    expect(find.text('Good morning!'), findsOneWidget);
  });

  testWidgets('Reduce Motion shows the final count at once and buzzes on '
      'entry', (tester) async {
    await pump(tester, greeting(fiveDays), reduceMotion: true);
    await tester.pump();
    expect(days('5 days'), findsOneWidget);
    expect(resting(tester), isTrue);
    expect(tester.hasRunningAnimations, isFalse);
    expect(haptics, ['HapticFeedbackType.lightImpact']);
    await tester.pump(const Duration(seconds: 1));
    expect(haptics, hasLength(1));
  });

  testWidgets('a later open the same day shows the final state at once and '
      'never buzzes', (tester) async {
    for (final reduceMotion in [false, true]) {
      await pump(
        tester,
        greeting(fiveDays, counted: true),
        reduceMotion: reduceMotion,
      );
      await tester.pump();
      expect(days('5 days'), findsOneWidget);
      expect(resting(tester), isTrue);
      expect(tester.hasRunningAnimations, isFalse);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpWidget(const SizedBox());
    }
    expect(haptics, isEmpty);
  });

  testWidgets('a remount on the first open (refresh, tab switch) does not '
      'buzz or draw again', (tester) async {
    await pump(tester, greeting(fiveDays));
    await tester.pumpAndSettle();
    expect(haptics, hasLength(1));

    await tester.pumpWidget(const SizedBox());
    await pump(tester, greeting(fiveDays));
    await tester.pump();
    expect(days('5 days'), findsOneWidget);
    expect(resting(tester), isTrue);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pump(const Duration(seconds: 1));
    expect(haptics, hasLength(1));

    // The next day plays again.
    await tester.pumpWidget(const SizedBox());
    await pump(tester, greeting([...fiveDays, d(22)]));
    await tester.pumpAndSettle();
    expect(haptics, hasLength(2));
  });

  testWidgets('leaving before it lands cancels the buzz', (tester) async {
    await pump(tester, greeting(fiveDays));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    expect(haptics, isEmpty);
  });

  testWidgets('a tap opens the sheet; there is no close and a swipe keeps '
      'it', (tester) async {
    var opened = 0;
    await pump(tester, greeting(fiveDays), onOpen: () => opened++);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Visit streak'));
    expect(opened, 1);
    expect(find.byTooltip('Close visit card'), findsNothing);
    await tester.fling(find.byType(VisitCard), const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.byType(VisitCard), findsOneWidget);
  });

  testWidgets('first visit, 1 day off, 9 days off and offline copy', (
    tester,
  ) async {
    await pump(tester, greeting([d(21)], first: true));
    await tester.pumpAndSettle();
    expect(find.text('New: visit streak'), findsOneWidget);
    expect(days('1 day'), findsOneWidget);
    expect(find.text('Habit streaks stay separate.'), findsOneWidget);

    await pump(tester, greeting([d(19), d(21)]));
    await tester.pumpAndSettle();
    expect(find.text('Visit streak'), findsOneWidget);
    expect(days('1 day'), findsOneWidget);
    expect(find.text('Welcome back after 1 day off.'), findsOneWidget);

    await pump(tester, greeting([d(11), d(21)]), brightness: Brightness.dark);
    await tester.pumpAndSettle();
    expect(find.text('Welcome back after 9 days away.'), findsOneWidget);

    await pump(tester, greeting(fiveDays, offline: true));
    await tester.pumpAndSettle();
    expect(find.text('Saved on this phone.'), findsOneWidget);
  });

  testWidgets('grows with 2x text instead of clipping', (tester) async {
    await pump(tester, greeting(fiveDays), textScale: 2);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(VisitCard)).height, greaterThan(110));
  });
}
