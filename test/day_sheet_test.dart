// Today's day sheet (look D): how many friend cards show, "See all", the
// order kept while open, failed parts hiding, and the butterfly landing on
// today with 1 buzz (and sitting still under Reduce Motion).
import 'package:alcohol_neon/features/dashboard/circle_week.dart';
import 'package:alcohol_neon/features/dashboard/circle_week_controller.dart';
import 'package:alcohol_neon/features/dashboard/day_sheet.dart';
import 'package:alcohol_neon/features/visit/visit_card.dart';
import 'package:alcohol_neon/theme/app_theme.dart';
import 'package:alcohol_neon/theme/colour_setting.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _names = [
  'Jim', 'Ana', 'Mei', 'Sam', 'Ben', 'Zoe', //
  'Kai', 'Chris', 'Lin', 'Ivy', 'Raj', 'Eva',
];
const _percents = [100, 50, 0, -1, 75, 100, 25, 0, 100, 80, 100, 40];

List<CircleMember> friends(int n) => [
  for (var i = 0; i < n; i++)
    CircleMember(
      _names[i],
      _percents[i] < 0 ? 0 : _percents[i],
      rest: _percents[i] < 0,
    ),
];

const p = WeekDayState.perfect, o = WeekDayState.pending;

class _Data {
  List<CircleMember>? friends;
  bool friendsFailed = false;
  PerfectWeek? week = const PerfectWeek([p, p, p, o, o, o, o], 3, earns: true);
  bool weekFailed = false;
  _Data(this.friends);
}

void main() {
  late List<String> haptics;
  setUp(() {
    haptics = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            haptics.add(call.arguments as String);
          }
          return null;
        });
  });

  /// Opens the sheet; [data] changes rebuild it, as Today's controllers do.
  Future<ValueNotifier<_Data>> open(
    WidgetTester tester,
    _Data data, {
    bool reduceMotion = false,
    VoidCallback? onInvite,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final live = ValueNotifier(data);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightFor(AppColour.sky),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(disableAnimations: reduceMotion),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => showDaySheet(
                  context,
                  (_) => ValueListenableBuilder(
                    valueListenable: live,
                    builder: (_, d, _) => DaySheet(
                      at: DaySection.top,
                      me: const CircleMember(
                        'You',
                        60,
                        me: true,
                        done: 3,
                        counted: 5,
                      ),
                      friends: d.friends,
                      friendsFailed: d.friendsFailed,
                      week: d.week,
                      weekFailed: d.weekFailed,
                      freezes: (have: 2, cap: 3),
                      onInvite: onInvite ?? () {},
                    ),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return live;
  }

  Finder card(String name) => find.bySemanticsLabel(RegExp('^$name, '));

  testWidgets('1 to 3 friends share the row; 6 swipe with See all; 12 show '
      '5 cards and +7 more', (tester) async {
    for (final (n, cards, seeAll) in [
      (1, 1, false),
      (3, 3, false),
      (6, 6, true),
      (12, 5, true),
    ]) {
      await open(tester, _Data(friends(n)));
      final shown = circleOrder(friends(n));
      for (final (i, f) in shown.indexed) {
        expect(
          card(f.name).hitTestable(),
          // A swipe row lays out only the cards near the screen.
          i < cards ? anything : findsNothing,
          reason: '$n friends, card ${f.name}',
        );
      }
      expect(find.text('See all $n'), seeAll ? findsOneWidget : findsNothing);
      // The swipe row builds the +7 card just past the screen's edge.
      expect(
        find.text('+7', skipOffstage: false),
        n == 12 ? findsOneWidget : findsNothing,
      );
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('the sheet is as tall with 12 friends as with 1', (tester) async {
    await open(tester, _Data(friends(1)));
    final one = tester.getTopLeft(find.text('Your day')).dy;
    await tester.pumpWidget(const SizedBox());
    await open(tester, _Data(friends(12)));
    expect(
      tester.getTopLeft(find.text('Your day')).dy,
      moreOrLessEquals(one, epsilon: 3),
    );
  });

  testWidgets('+7 more opens every friend in groups, you first; Back '
      'returns to the day', (tester) async {
    await open(tester, _Data(friends(12)));
    await tester.ensureVisible(find.text('+7', skipOffstage: false));
    await tester.pumpAndSettle();
    await tester.tap(find.text('+7'));
    await tester.pumpAndSettle();
    expect(find.text('Your day'), findsNothing);
    final you = tester.getTopLeft(find.text('You')).dy;
    final going = tester.getTopLeft(find.text('Still going')).dy;
    final done = tester.getTopLeft(find.text('All done')).dy;
    expect(you, lessThan(going));
    expect(going, lessThan(done));
    expect(find.text('3 of 5'), findsOneWidget);
    // Kai (25%) is still going, above everyone done.
    expect(tester.getTopLeft(find.text('Kai')).dy, lessThan(done));
    await tester.scrollUntilVisible(find.text('Sam'), 40);
    expect(
      tester.getTopLeft(find.text('Sam')).dy,
      greaterThan(tester.getTopLeft(find.text('Rest day')).dy),
    );
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Your day'), findsOneWidget);
  });

  testWidgets('cards keep their places while numbers change', (tester) async {
    final live = await open(
      tester,
      _Data(const [CircleMember('Jim', 60), CircleMember('Ana', 20)]),
    );
    final jim = tester.getTopLeft(card('Jim')).dx;
    final ana = tester.getTopLeft(card('Ana')).dx;
    expect(jim, lessThan(ana));
    live.value = _Data(const [CircleMember('Jim', 60), CircleMember('Ana', 90)])
      ..week = live.value.week;
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Ana, 90 percent done today'), findsOneWidget);
    expect(tester.getTopLeft(card('Jim')).dx, jim);
    expect(tester.getTopLeft(card('Ana')).dx, ana);
  });

  testWidgets('loading shows placeholders; a failed part hides', (
    tester,
  ) async {
    final live = await open(tester, _Data(null)..week = null);
    expect(find.text('Getting your friends...'), findsOneWidget);
    expect(find.text('Getting your week...'), findsOneWidget);
    live.value = _Data(null)
      ..week = null
      ..friendsFailed = true
      ..weekFailed = true;
    await tester.pumpAndSettle();
    expect(find.text('Your circle today'), findsNothing);
    expect(find.text('Your week'), findsNothing);
    expect(find.bySemanticsLabel('You, 3 of 5 done today'), findsOneWidget);
  });

  testWidgets('no friends: 1 line and Invite', (tester) async {
    var invited = 0;
    await open(tester, _Data(const []), onInvite: () => invited++);
    expect(find.text('Habits stick better with a friend.'), findsOneWidget);
    await tester.tap(find.text('Invite a friend'));
    expect(invited, 1);
  });

  Finder butterfly() =>
      find.byWidgetPredicate((w) => w is Image && w.image == visitButterfly);
  Offset today(WidgetTester tester) =>
      tester.getTopLeft(find.bySemanticsLabel(RegExp('^Wednesday, today')));

  testWidgets('the butterfly flies over the sheet, lands on today with 1 '
      'buzz, and later flutters', (tester) async {
    await open(tester, _Data(friends(3)));
    // pumpAndSettle ran the whole flight: it rests on today, 1 buzz.
    final rest = tester.getTopLeft(butterfly());
    expect(rest.dx - today(tester).dx, moreOrLessEquals(19, epsilon: 4));
    expect(haptics, ['HapticFeedbackType.lightImpact']);
    // A small flutter about 6 s later, then back to rest.
    await tester.pump(const Duration(seconds: 6));
    await tester.pump(const Duration(milliseconds: 650));
    expect(tester.getTopLeft(butterfly()).dy, lessThan(rest.dy - 5));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(butterfly()), rest);
    expect(haptics, hasLength(1));
  });

  testWidgets('mid-flight the butterfly is over the sheet\'s top edge', (
    tester,
  ) async {
    final live = await open(tester, _Data(friends(3))..week = null);
    // The week arrives with the sheet open: the flight starts then.
    live.value = _Data(friends(3));
    await tester.pump();
    await tester.pump();
    // 0.3 s wait, then 27% of the 2.7 s flight: the top of the loop.
    await tester.pump(const Duration(milliseconds: 300 + 729));
    final sheetTop = tester.getTopLeft(find.text('Your day')).dy - 50;
    expect(tester.getCenter(butterfly()).dy, lessThan(sheetTop));
    expect(haptics, isEmpty);
    await tester.pumpAndSettle();
    expect(haptics, hasLength(1));
  });

  testWidgets('Reduce Motion: the butterfly already sits on today, no buzz', (
    tester,
  ) async {
    await open(tester, _Data(friends(3)), reduceMotion: true);
    final at = tester.getTopLeft(butterfly());
    expect(at.dx - today(tester).dx, moreOrLessEquals(19, epsilon: 4));
    await tester.pump(const Duration(seconds: 8));
    expect(tester.getTopLeft(butterfly()), at);
    expect(haptics, isEmpty);
  });
}
