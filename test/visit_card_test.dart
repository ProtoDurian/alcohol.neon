// Today's visit card: the landing (the butterfly flies from Wisp's hand
// round the card to the count over visitLanding, the count steps and 1
// light haptic as it lands), Reduce Motion, once a day, closing, and its
// copy per state.
import 'package:alcohol_neon/features/dev/flight_demo_view.dart';
import 'package:alcohol_neon/features/visit/flight.dart';
import 'package:alcohol_neon/features/visit/visit_card.dart';
import 'package:alcohol_neon/features/visit/visit_controller.dart';
import 'package:alcohol_neon/features/visit/visit_streak.dart';
import 'package:alcohol_neon/theme/app_theme.dart';
import 'package:alcohol_neon/theme/colour_setting.dart';
import 'package:alcohol_neon/widgets/wisp.dart';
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
  late List<double> taps;
  setUp(() {
    VisitCard.resetPlayed();
    haptics = [];
    taps = [];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') {
        haptics.add(call.arguments as String);
      }
      return null;
    });
    messenger.setMockMethodCallHandler(const MethodChannel('neon/haptics'), (
      call,
    ) async {
      if (call.method == 'tap') taps.add(call.arguments as double);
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
    ValueNotifier<bool>? flight,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: brightness == Brightness.light
          ? AppTheme.lightFor(AppColour.sky)
          : AppTheme.darkFor(AppColour.sky),
      home: MediaQuery(
        data: MediaQueryData(
          size: const Size(800, 600),
          disableAnimations: reduceMotion,
          textScaler: TextScaler.linear(textScale),
        ),
        child: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: VisitCard(
              greeting: g,
              hour: 9,
              onOpen: onOpen ?? () {},
              flight: flight,
            ),
          ),
        ),
      ),
    ),
  );

  Finder days(String text) => find.text(text, findRichText: true);
  Finder butterfly() =>
      find.byWidgetPredicate((w) => w is Image && w.image == visitButterfly);
  bool resting(WidgetTester tester) {
    final c = tester.getCenter(butterfly());
    final count = tester.getTopRight(days('5 days'));
    return (c.dx - count.dx - 22).abs() < 1;
  }

  final fiveDays = [d(17), d(18), d(19), d(20), d(21)];

  // The flying butterfly: the one above the screen, not the card's own.
  Offset flyer(WidgetTester tester) {
    final own = find
        .descendant(of: find.byType(VisitCard), matching: butterfly())
        .evaluate()
        .toSet();
    final e = butterfly().evaluate().singleWhere((e) => !own.contains(e));
    return tester.getCenter(find.byElementPredicate((x) => x == e));
  }

  testWidgets('first open: the butterfly lifts off Wisp, loops round the '
      'card and lands on the count; the count steps and 1 buzz as it lands', (
    tester,
  ) async {
    await pump(tester, greeting(fiveDays));
    await tester.pump(); // it flies once Wisp and the count are laid out
    final wisp = tester.getCenter(find.byType(Wisp));
    final card = tester.getRect(find.byType(VisitCard));
    // It takes off from Wisp's hand, on the right of the card.
    expect((flyer(tester).dx - wisp.dx).abs(), lessThan(46));
    expect(visitLanding, const Duration(milliseconds: 2500));

    var above = false, below = false, left = false;
    for (var ms = 50; ms <= 2300; ms += 50) {
      await tester.pump(const Duration(milliseconds: 50));
      final at = flyer(tester);
      above |= at.dy < card.top;
      below |= at.dy > card.bottom;
      left |= at.dx < card.left;
      expect(days('4 days'), findsOneWidget);
      expect(haptics, isEmpty);
    }
    // Round the card: over it, past its left edge and under it.
    expect(above && below && left, isTrue);

    await tester.pump(const Duration(milliseconds: 150)); // 2450 ms
    expect(days('5 days'), findsOneWidget);
    expect(haptics, isEmpty);
    await tester.pump(const Duration(milliseconds: 100)); // 2550 ms
    expect(haptics, ['HapticFeedbackType.lightImpact']);

    await tester.pumpAndSettle();
    expect(butterfly(), findsOneWidget); // the flight is gone
    expect(resting(tester), isTrue);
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

  group('perfect week', () {
    // The butterfly on the count, not the one flying in the overlay.
    double cardButterfly(WidgetTester tester) => tester
        .widget<Opacity>(
          find
              .ancestor(
                of: find.descendant(
                  of: find.byType(VisitCard),
                  matching: butterfly(),
                ),
                matching: find.byType(Opacity),
              )
              .first,
        )
        .opacity;

    Future<void> fly(WidgetTester tester) async {
      for (var ms = 0; ms < 1500; ms += 20) {
        await tester.pump(const Duration(milliseconds: 20));
      }
    }

    testWidgets('1 medium buzz at lift-off, then softer wing taps while he '
        'is on screen; the count keeps his empty place', (tester) async {
      final flight = ValueNotifier(false);
      await pump(tester, greeting(fiveDays, counted: true), flight: flight);
      await tester.pump();
      flight.value = true;
      await tester.pump();
      expect(haptics, ['HapticFeedbackType.mediumImpact']);
      expect(cardButterfly(tester), 0);
      await fly(tester);

      // Beats at 275, 505, 735 and 965 ms; at 1195 ms he is above the
      // screen, so no tap.
      expect(taps, hasLength(4));
      for (var i = 1; i < taps.length; i++) {
        expect(taps[i], lessThan(taps[i - 1]));
      }
      expect(taps.first, lessThanOrEqualTo(0.3));
      expect(haptics, hasLength(1));
      expect(find.image(flightOpen), findsNothing);
      expect(days('5 days'), findsOneWidget);
      expect(cardButterfly(tester), 0);
    });

    testWidgets('Reduce Motion: no flight, only the lift-off buzz', (
      tester,
    ) async {
      final flight = ValueNotifier(false);
      await pump(
        tester,
        greeting(fiveDays, counted: true),
        reduceMotion: true,
        flight: flight,
      );
      await tester.pump();
      flight.value = true;
      await fly(tester);
      expect(haptics, ['HapticFeedbackType.mediumImpact']);
      expect(taps, isEmpty);
      expect(find.image(flightOpen), findsNothing);
      expect(cardButterfly(tester), 1);
    });

    testWidgets('scrolled off, he waits and flies when the card is next on '
        'screen', (tester) async {
      final flight = ValueNotifier(false);
      final scroll = ScrollController(initialScrollOffset: 900);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightFor(AppColour.sky),
          home: Scaffold(
            body: ListView(
              controller: scroll,
              children: [
                const SizedBox(height: 40),
                VisitCard(
                  greeting: greeting(fiveDays, counted: true),
                  hour: 9,
                  onOpen: () {},
                  flight: flight,
                ),
                const SizedBox(height: 2000),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      flight.value = true;
      await fly(tester);
      expect(haptics, isEmpty);

      scroll.jumpTo(0);
      await tester.pump();
      await tester.pump();
      expect(haptics, ['HapticFeedbackType.mediumImpact']);
      await fly(tester);
      expect(taps, isNotEmpty);
      expect(flight.value, isFalse);
    });
  });

  test('the approved keys: from the count, down to the middle, then over '
      'the top, wider than the phone', () {
    const from = Offset(150, 140);
    final start = flightAt(0, from, 376);
    expect(start.centre, from);
    expect(start.width, 36);
    final swoop = flightAt(700, from, 376);
    expect(swoop.centre, const Offset(186, 272));
    final end = flightAt(1300, from, 376);
    expect(end.centre.dy, -230);
    expect(end.width, greaterThan(376));
    // A wider phone scales x and width, not y.
    expect(flightAt(700, from, 752).centre, const Offset(372, 272));
    expect(wingBeats, [275, 505, 735, 965, 1195]);
  });

  group('dev menu demos', () {
    Future<void> open(WidgetTester tester, {required bool landing}) =>
        tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightFor(AppColour.sky),
            home: FlightDemoView(landing: landing),
          ),
        );
    Future<void> again(WidgetTester tester) async {
      await tester.tap(find.text('Play again'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
    }

    testWidgets('the flight plays with its real haptics on every tap', (
      tester,
    ) async {
      await open(tester, landing: false);
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      expect(haptics, ['HapticFeedbackType.mediumImpact']);
      expect(taps, isNotEmpty);
      await again(tester);
      expect(haptics, hasLength(2));
    });

    testWidgets('the landing plays on every tap and leaves today alone', (
      tester,
    ) async {
      await open(tester, landing: true);
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      expect(haptics, ['HapticFeedbackType.lightImpact']);
      await again(tester);
      expect(haptics, hasLength(2));

      // Today's real card still lands on its first open.
      final now = DateTime.now().toUtc();
      final today = DateTime.utc(now.year, now.month, now.day);
      await tester.pumpWidget(const SizedBox());
      await pump(tester, greeting([today]));
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      expect(haptics, hasLength(3));
    });
  });
}
