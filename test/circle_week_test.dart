import 'package:alcohol_neon/features/dashboard/circle_week.dart';
import 'package:alcohol_neon/features/dashboard/circle_week_controller.dart';
import 'package:alcohol_neon/generated/zinc/models/circle_progress_res.dart';
import 'package:alcohol_neon/generated/zinc/models/perfect_week_res.dart';
import 'package:flutter_test/flutter_test.dart';

/// The day sheet's words and order, and zinc's circle and week.
void main() {
  const p = WeekDayState.perfect,
      n = WeekDayState.notPerfect,
      o = WeekDayState.pending,
      r = WeekDayState.rest;

  test('friends go still going (furthest first), not yet, done, rest', () {
    final order = circleOrder(const [
      CircleMember('Mei', 0),
      CircleMember('Jim', 100),
      CircleMember('Sam', 0, rest: true),
      CircleMember('Ana', 50),
      CircleMember('Ben', 75),
      CircleMember('Kai', 25),
      CircleMember('Zoe', 100),
    ]);
    expect(order.map((m) => m.name), [
      'Ben',
      'Ana',
      'Kai',
      'Mei',
      'Jim',
      'Zoe',
      'Sam',
    ]);
  });

  group('day sheet week words', () {
    test('a perfect week may include days with nothing due', () {
      expect(weekTitle([r, p, p, p, p, p, r]), 'Perfect week!');
      expect(weekTitle([p, p, p, p, o, o, o]), '4 perfect days');
      expect(weekTitle([p, n, o, o, o, o, o]), '1 perfect day');
    });
    test('today open asks for the next perfect day', () {
      expect(
        weekLine([p, p, p, o, o, o, o], today: 3, earns: true, full: false),
        'Finish today for number\u00a04.',
      );
    });
    test('a dash ends the week, without saying missed', () {
      final line = weekLine(
        [p, n, p, o, o, o, o],
        today: 3,
        earns: true,
        full: false,
      );
      expect(line, 'A new week starts Sunday.');
    });
    test('a finished week promises a freeze only when it earns one and '
        'there is room', () {
      const week = [p, p, p, p, p, p, p];
      expect(
        weekLine(week, today: 6, earns: true, full: false),
        'Your freeze comes when the week ends.',
      );
      expect(
        weekLine(week, today: 6, earns: true, full: true),
        'Your freezes are full.',
      );
      expect(
        weekLine(week, today: 6, earns: false, full: false),
        'Every day done.',
      );
    });
    test('today done with days left keeps the old line, and full freezes '
        'promise none', () {
      const week = [p, p, p, p, o, o, o];
      expect(
        weekLine(week, today: 3, earns: true, full: false),
        perfectWeekLine(week, today: 3, earns: true),
      );
      expect(
        weekLine(week, today: 3, earns: true, full: true),
        isNot(contains('freeze')),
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
    test('a rest today is not a finished day', () {
      // Sunday rest, Monday to Friday still to come.
      expect(
        perfectWeekLine([r, o, o, o, o, o, r], today: 0, earns: false),
        'Rest day. 5 days to go for a perfect week.',
      );
      expect(
        perfectWeekLine([p, r, o, r, r, r, r], today: 1, earns: true),
        'Rest day. 1 perfect day so far, 1 more to earn a freeze.',
      );
      expect(
        perfectWeekLine([r, r, r, r, r, r, r], today: 0, earns: true),
        'Nothing due this week.',
      );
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
    final w = PerfectWeek.fromRes(
      PerfectWeekRes.fromJson({
        'userId': 'u1',
        'weekStart': '2026-11-29',
        'today': '2026-12-03',
        'week': 'pending',
        'eligible': true,
        'earnsThisWeek': true,
        'balance': 3,
        'cap': 3,
        'freezePolicy': 'starter-weekly-v1',
        'days': [
          for (final (d, s) in [
            ('2026-11-29', 'perfect'),
            ('2026-11-30', 'not_perfect'),
            ('2026-12-01', 'pending'),
            ('2026-12-02', 'rest'),
            ('2026-12-03', 'pending'),
            ('2026-12-04', 'pending'),
            ('2026-12-05', 'something_new'),
          ])
            {'date': d, 'dayOfWeek': 'x', 'state': s},
        ],
      }),
    );
    expect(w!.days, [p, n, o, r, o, o, r]);
    expect(w.earns, isTrue);
    expect(w.today, 4);
  });

  test('a friend ring is done over scheduled; 0 scheduled is a rest day', () {
    CircleMember m(int done, int scheduled) => circleMemberFromRes(
      CircleProgressRes.fromJson({
        'userId': 'u2',
        'username': 'zed',
        'isSelf': false,
        'date': '2026-11-30',
        'doneCount': done,
        'scheduledCount': scheduled,
      }),
    );
    expect(m(1, 3).percent, 33);
    expect(m(1, 3).rest, isFalse);
    expect(m(2, 2).percent, 100);
    expect(m(0, 0).rest, isTrue);
    expect(m(0, 0).percent, 0);
  });
}
