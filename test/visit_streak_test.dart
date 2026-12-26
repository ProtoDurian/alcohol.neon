// The visit streak on the phone: the same maths as zinc, Today's timezone
// for the date, 1 visit per date with the card only on the first Today
// open, and an offline queue that keeps each visit's real date.
import 'dart:io';

import 'package:alcohol_neon/core/problem.dart';
import 'package:alcohol_neon/data/vacation_repository.dart';
import 'package:alcohol_neon/data/visit_repository.dart';
import 'package:alcohol_neon/features/visit/visit_controller.dart';
import 'package:alcohol_neon/features/visit/visit_streak.dart';
import 'package:alcohol_neon/generated/zinc/models/vacation_res.dart';
import 'package:alcohol_neon/generated/zinc/models/visit_day_res.dart';
import 'package:alcohol_neon/generated/zinc/models/visit_streak_res.dart';
import 'package:flutter_test/flutter_test.dart';

DateTime d(int y, int m, int day) => DateTime.utc(y, m, day);

String f(DateTime x) =>
    '${x.day.toString().padLeft(2, '0')}-'
    '${x.month.toString().padLeft(2, '0')}-${x.year}';

/// zinc's vacation list, in memory.
class FakeVacations implements VacationRepository {
  final List<VisitVacation> rows = [];
  bool offline = false;

  @override
  Future<Result<List<VacationRes>>> list(
    String userId, {
    int? year,
    int? limit,
    int? skip,
  }) async => offline
      ? Err(Problem.network(const SocketException('off')))
      : Ok([
          for (final (i, v) in rows.indexed)
            VacationRes(id: '$i', startDate: f(v.start), endDate: f(v.end)),
        ]);

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

/// zinc, in memory: stores dates, refuses more than 30 days back, and can
/// be taken offline.
class FakeZinc implements VisitRepository {
  final Set<DateTime> rows = {};
  final List<DateTime> calls = [];
  bool offline = false;
  DateTime today;
  final FakeVacations vacations = FakeVacations();
  FakeZinc(this.today);

  Result<VisitStreakRes> _answer() {
    final s = computeVisitStreak(rows, today, vacations: vacations.rows);
    String? o(DateTime? x) => x == null ? null : f(x);
    return Ok(
      VisitStreakRes(
        current: s.current,
        best: s.best,
        today: f(s.today),
        lastVisit: o(s.lastVisit),
        previousVisit: o(s.previousVisit),
        last7Days: [
          for (final day in s.last7Days)
            VisitDayRes(date: f(day.date), ticked: day.ticked),
        ],
      ),
    );
  }

  @override
  Future<Result<VisitStreakRes>> record(String userId, DateTime date) async {
    calls.add(dateOnly(date));
    if (offline) return Err(Problem.network(const SocketException('off')));
    if (dateOnly(date).isBefore(today.subtract(const Duration(days: 30)))) {
      return const Err(
        Problem(type: 'validation_error', title: 'Invalid', status: 400),
      );
    }
    rows.add(dateOnly(date));
    return _answer();
  }

  @override
  Future<Result<VisitStreakRes>> streak(String userId) async =>
      offline ? Err(Problem.network(const SocketException('off'))) : _answer();

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  group('computeVisitStreak', () {
    final today = d(2026, 12, 21);
    DateTime ago(int n) => today.subtract(Duration(days: n));

    test('a first visit is day 1', () {
      final s = computeVisitStreak([today], today);
      expect((s.current, s.best, s.previousVisit), (1, 1, null));
      expect(s.last7Days.map((x) => x.ticked), [
        false, false, false, false, false, false, true, //
      ]);
    });

    test('a miss restarts at 1 and keeps the best', () {
      final s = computeVisitStreak([
        ago(13),
        ago(12),
        ago(11),
        ago(10),
        today,
      ], today);
      expect((s.current, s.best, s.daysOff), (1, 4, 9));
    });

    test('not opened yet today keeps yesterday\'s run; 2 days back is 0', () {
      expect(computeVisitStreak([ago(2), ago(1)], today).current, 2);
      expect(computeVisitStreak([ago(3), ago(2)], today).current, 0);
    });

    test('order and repeats do not matter', () {
      final s = computeVisitStreak([today, ago(2), ago(1), ago(2)], today);
      expect((s.current, s.best), (3, 3));
    });

    test('vacation days join the run without counting', () {
      // Visits Mon to Wed, vacation Thu to Sat, visit Sun: 4, not 1.
      final s = computeVisitStreak(
        [ago(6), ago(5), ago(4), today],
        today,
        vacations: [(start: ago(3), end: ago(1))],
      );
      expect((s.current, s.best), (4, 4));
      expect(s.last7Days.map((x) => x.ticked), [
        true, true, true, false, false, false, true, //
      ]);
      expect(s.last7Days.map((x) => x.vacation), [
        false, false, false, true, true, true, false, //
      ]);
    });

    test('an ongoing vacation keeps the run before today\'s visit', () {
      final s = computeVisitStreak(
        [ago(5), ago(4)],
        today,
        vacations: [(start: ago(3), end: today.add(const Duration(days: 2)))],
      );
      expect(s.current, 2);
    });

    test('only days inside a vacation bridge a gap', () {
      // Ended 2 days ago, then a missed day.
      final ended = computeVisitStreak(
        [ago(6), ago(5)],
        today,
        vacations: [(start: ago(4), end: ago(3))],
      );
      expect((ended.current, ended.best), (0, 2));
      // A future vacation does not save an old run.
      final future = computeVisitStreak(
        [ago(6), ago(5)],
        today,
        vacations: [
          (
            start: today.add(const Duration(days: 10)),
            end: today.add(const Duration(days: 12)),
          ),
        ],
      );
      expect(future.current, 0);
      // A gap only partly covered restarts at 1.
      final partly = computeVisitStreak(
        [ago(6), ago(5), today],
        today,
        vacations: [(start: ago(4), end: ago(2))],
      );
      expect(partly.current, 1);
    });
  });

  group('visitToday follows Today\'s timezone', () {
    test('23:59 and 00:00 in Singapore are different dates', () {
      // 23:59 SGT on the 21st is 15:59 UTC; midnight is 16:00 UTC.
      expect(
        visitToday('Asia/Singapore', DateTime.utc(2026, 12, 21, 15, 59)),
        d(2026, 12, 21),
      );
      expect(
        visitToday('Asia/Singapore', DateTime.utc(2026, 12, 21, 16)),
        d(2026, 12, 22),
      );
    });

    test('evening in Los Angeles is still that date, not UTC\'s', () {
      expect(
        visitToday('America/Los_Angeles', DateTime.utc(2026, 12, 22, 7, 30)),
        d(2026, 12, 21),
      );
    });
  });

  group('VisitController', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('visits'));
    tearDown(() => dir.deleteSync(recursive: true));

    // Singapore, so the UTC clock below crosses midnight at 16:00 UTC.
    VisitController launch(FakeZinc zinc, DateTime Function() now) =>
        VisitController(
          zinc,
          'qa1',
          vacations: zinc.vacations,
          timezone: () => 'Asia/Singapore',
          now: now,
          directory: () async => dir,
        );

    test('the card stays all date: a later open keeps it without a step '
        'up, and the next date steps up again', () async {
      var now = DateTime.utc(2026, 12, 21, 1); // 09:00 SGT
      final zinc = FakeZinc(d(2026, 12, 21));
      final visits = launch(zinc, () => now);

      await visits.open();
      expect(visits.greeting?.count, 1);
      expect(visits.greeting?.first, isTrue);

      // Opening again the same day: still the card, no new visit.
      now = DateTime.utc(2026, 12, 21, 15, 59); // 23:59 SGT
      await visits.open();
      expect(visits.greeting?.count, 1);
      expect(zinc.rows, {d(2026, 12, 21)});

      // 00:00 SGT is a new date: the next open counts and steps up.
      now = DateTime.utc(2026, 12, 21, 16); // 00:00 SGT on the 22nd
      zinc.today = d(2026, 12, 22);
      await visits.open();
      expect(visits.greeting?.count, 2);
      expect(visits.greeting?.from, 1);
      expect(visits.greeting?.first, isFalse);
      expect(zinc.rows, {d(2026, 12, 21), d(2026, 12, 22)});
      visits.dispose();
    });

    test('a restart later the same date shows the card at its count', () async {
      var now = DateTime.utc(2026, 12, 20, 1);
      final zinc = FakeZinc(d(2026, 12, 20));
      var visits = launch(zinc, () => now);
      await visits.open();
      visits.dispose();
      now = DateTime.utc(2026, 12, 21, 1);
      zinc.today = d(2026, 12, 21);
      visits = launch(zinc, () => now);
      await visits.open();
      expect(visits.greeting?.from, 1);
      visits.dispose();

      // The app restarts at 18:00: the card is there, already at 2.
      now = DateTime.utc(2026, 12, 21, 10);
      visits = launch(zinc, () => now);
      await visits.open();
      expect(visits.greeting?.count, 2);
      expect(visits.greeting?.from, 2);
      expect(zinc.rows, {d(2026, 12, 20), d(2026, 12, 21)});
      visits.dispose();
    });

    test(
      'offline opens keep their real dates and sync later, once each',
      () async {
        var now = DateTime.utc(2026, 12, 19, 1);
        final zinc = FakeZinc(d(2026, 12, 19));
        var visits = launch(zinc, () => now);
        await visits.open();
        visits.dispose();

        // Offline the next day: the card says the visit is saved here.
        now = DateTime.utc(2026, 12, 20, 1);
        zinc
          ..today = d(2026, 12, 20)
          ..offline = true;
        visits = launch(zinc, () => now);
        await visits.open();
        expect(visits.greeting?.count, 2);
        expect(visits.greeting?.offline, isTrue);
        expect(visits.greeting?.subtitle(9), 'Saved on this phone.');
        visits.dispose();

        // Still offline after a restart the day after: the phone counts 3.
        now = DateTime.utc(2026, 12, 21, 1);
        zinc.today = d(2026, 12, 21);
        visits = launch(zinc, () => now);
        await visits.open();
        expect(visits.greeting?.count, 3);
        expect(zinc.rows, {d(2026, 12, 19)});
        visits.dispose();

        // Back online: both dates reach zinc, oldest first, and no repeats.
        zinc
          ..offline = false
          ..calls.clear();
        visits = launch(zinc, () => now);
        await visits.refresh();
        expect(zinc.calls, [d(2026, 12, 20), d(2026, 12, 21)]);
        expect(zinc.rows, {d(2026, 12, 19), d(2026, 12, 20), d(2026, 12, 21)});
        expect(visits.streak?.current, 3);

        zinc.calls.clear();
        await visits.refresh();
        expect(zinc.calls, isEmpty);
        visits.dispose();
      },
    );

    test('a date zinc refuses is dropped from the queue', () async {
      var now = DateTime.utc(2026, 11, 1, 1);
      final zinc = FakeZinc(d(2026, 11, 1))..offline = true;
      var visits = launch(zinc, () => now);
      await visits.open();
      visits.dispose();

      // 50 days later zinc refuses the old date; today's still lands.
      now = DateTime.utc(2026, 12, 21, 1);
      zinc
        ..today = d(2026, 12, 21)
        ..offline = false;
      visits = launch(zinc, () => now);
      await visits.open();
      expect(zinc.rows, {d(2026, 12, 21)});
      zinc.calls.clear();
      await visits.refresh();
      expect(zinc.calls, isEmpty);
      visits.dispose();
    });

    test('zinc\'s history wins over a fresh phone', () async {
      final zinc = FakeZinc(d(2026, 12, 21))
        ..rows.addAll([d(2026, 12, 19), d(2026, 12, 20)]);
      final visits = launch(zinc, () => DateTime.utc(2026, 12, 21, 1));
      final shown = <VisitGreeting>[];
      // What the sheet and Me would show at each change: never "1 day".
      final counts = <int?>[];
      visits.addListener(() {
        if (visits.greeting case final g?) shown.add(g);
        counts.add(visits.loading ? null : visits.streak?.current);
      });
      await visits.open();
      expect(counts.first, isNull);
      expect(counts.whereType<int>().toSet(), {3});
      // The phone has no visits before today, so the card waits for zinc
      // and never flashes the first-visit copy.
      expect(shown, isNotEmpty);
      expect(shown.where((g) => g.first), isEmpty);
      expect(visits.greeting?.count, 3);
      expect(visits.greeting?.subtitle(9), 'Good morning!');
      visits.dispose();
    });

    test('a fresh phone takes zinc\'s run across a vacation, and keeps the '
        'vacation offline', () async {
      // Visits Mon to Wed, vacation Thu to Sat, Sunday's open.
      final zinc = FakeZinc(d(2026, 12, 20))
        ..rows.addAll([d(2026, 12, 14), d(2026, 12, 15), d(2026, 12, 16)]);
      zinc.vacations.rows.add((start: d(2026, 12, 17), end: d(2026, 12, 19)));
      var visits = launch(zinc, () => DateTime.utc(2026, 12, 20, 1));
      await visits.open();
      expect(visits.greeting?.count, 4);
      expect(visits.streak?.best, 4);
      expect(visits.daysUsed, 4);
      visits.dispose();

      // Offline on Monday after a restart: the saved vacation still joins.
      zinc
        ..today = d(2026, 12, 21)
        ..offline = true;
      zinc.vacations.offline = true;
      visits = launch(zinc, () => DateTime.utc(2026, 12, 21, 1));
      await visits.open();
      expect(visits.greeting?.count, 5);
      visits.dispose();
    });
  });

  group('card copy', () {
    VisitGreeting g(List<DateTime> dates, {bool first = false}) =>
        VisitGreeting(
          streak: computeVisitStreak(dates, dates.last),
          first: first,
          offline: false,
        );
    List<DateTime> run(int n, {int gap = 0, int before = 1}) => [
      for (var i = 0; i < before; i++) d(2026, 11, 1 + i),
      for (var i = 0; i < n; i++) d(2026, 11, 1 + before + gap + i),
    ];

    test('first visit, days off, and a greeting on every other day', () {
      expect(g([d(2026, 12, 21)], first: true).legend, 'New: visit streak');
      expect(
        g([d(2026, 12, 21)], first: true).subtitle(9),
        'Habit streaks stay separate.',
      );
      expect(g(run(1, gap: 1)).subtitle(9), 'Welcome back after 1 day off.');
      expect(g(run(1, gap: 9)).subtitle(9), 'Welcome back after 9 days away.');
      // Days 3, 7 and 30 have no milestone line.
      expect(g(run(2)).subtitle(9), 'Good morning!');
      expect(g(run(6)).subtitle(14), 'Good afternoon!');
      expect(g(run(29)).subtitle(19), 'Good evening!');
      expect(g(run(4)).subtitle(9), 'Good morning!');
      expect(g(run(4)).subtitle(19), 'Good evening!');
    });

    test('the count steps up from yesterday, except on day 1', () {
      expect((g(run(4)).from, g(run(4)).count), (4, 5));
      expect((g(run(1, gap: 9)).from, g(run(1, gap: 9)).count), (1, 1));
    });
  });
}
