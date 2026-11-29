import 'package:alcohol_neon/features/dashboard/circle_week.dart';
import 'package:alcohol_neon/features/dashboard/circle_week_controller.dart';
import 'package:flutter_test/flutter_test.dart';

/// Today's \"Your circle today\" and \"Perfect week\" cards.
void main() {
  const p = WeekDayState.perfect,
      n = WeekDayState.notPerfect,
      o = WeekDayState.pending,
      r = WeekDayState.rest;

  group('circle headline', () {
    test('names who finished, then who is halfway', () {
      expect(
        circleHeadline(const [
          CircleMember('You', 25, me: true),
          CircleMember('Jim', 100),
          CircleMember('Ana', 50),
        ]),
        'Jim finished everything. Ana is halfway.',
      );
    });
    test('the user finishing comes first and says today', () {
      expect(
        circleHeadline(const [
          CircleMember('You', 100, me: true),
          CircleMember('Jim', 100),
        ]),
        'You and Jim finished everything today.',
      );
    });
    test('nobody started', () {
      expect(
        circleHeadline(const [
          CircleMember('You', 0, me: true),
          CircleMember('Jim', 0),
        ]),
        'Nobody has started yet today.',
      );
    });
  });

  group('perfect week line', () {
    // Thursday is today (index 4).
    test('today open: finish today to keep the freeze in reach', () {
      expect(
        perfectWeekLine([p, p, p, p, o, o, o], today: 4, earns: true),
        '4 perfect days so far. Finish today to keep the freeze in reach.',
      );
    });
    test('today done: counts what is left to earn a freeze', () {
      expect(
        perfectWeekLine([p, p, p, p, p, o, o], today: 4, earns: true),
        'Day complete. 5 perfect days so far, 2 more to earn a freeze.',
      );
    });
    test('Free (no earning) never mentions a freeze', () {
      for (final days in [
        [p, p, p, p, o, o, o],
        [p, p, p, p, p, o, o],
        [p, n, p, p, o, o, o],
        [p, p, p, p, p, p, p],
      ]) {
        final line = perfectWeekLine(days, today: 4, earns: false);
        expect(line, isNot(contains('freeze')), reason: line);
      }
    });
    test('a missed day ends the week, a rest day does not', () {
      expect(
        perfectWeekLine([p, n, p, p, o, o, o], today: 4, earns: true),
        contains('No freeze this week'),
      );
      expect(
        perfectWeekLine([r, p, p, p, o, o, o], today: 4, earns: true),
        contains('Finish today'),
      );
    });
  });

  test('zinc day states decode; unknown is a rest day', () {
    final w = PerfectWeek.fromJson({
      'today': 'd4',
      'earnsThisWeek': true,
      'days': [
        for (final (i, s) in [
          'perfect',
          'not_perfect',
          'pending',
          'rest',
          'pending',
          'pending',
          'something_new',
        ].indexed)
          {'date': 'd$i', 'state': s},
      ],
    });
    expect(w!.days, [p, n, o, r, o, o, r]);
    expect(w.earns, isTrue);
    expect(w.today, 4);
  });
}
