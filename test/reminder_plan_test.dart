import 'package:alcohol_neon/config/stakes_feature.dart';
import 'package:alcohol_neon/features/subscription/freeze_policy.dart';
import 'package:alcohol_neon/generated/zinc/models/habit_charity_ref_res.dart';
import 'package:alcohol_neon/generated/zinc/models/habit_overview_habit_res.dart';
import 'package:alcohol_neon/generated/zinc/models/habit_status_res.dart';
import 'package:alcohol_neon/generated/zinc/models/habit_version_meta_res.dart';
import 'package:alcohol_neon/generated/zinc/models/stake_res.dart';
import 'package:alcohol_neon/generated/zinc/models/week_status_res.dart';
import 'package:alcohol_neon/services/reminder_plan.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;

/// Which one-shot reminders get scheduled, given the server's today status:
/// settled habits lose today's reminder but keep later days.
void main() {
  setUpAll(tzdata.initializeTimeZones);

  const everyDay = [true, true, true, true, true, true, true];

  HabitOverviewHabitRes habit({
    String id = 'h1',
    String? name,
    double stake = 1,
    int count = 0,
    bool enabled = true,
    String? time = '09:00:00',
    List<bool>? days = everyDay,
    String? timezone = 'Asia/Singapore',
    bool doneToday = false,
    String? today = '15-06-2026',
    String? todayStatus = 'not_applicable',
  }) => HabitOverviewHabitRes(
    id: id,
    name: name ?? id,
    notificationTime: time,
    days: days,
    timezone: timezone,
    stake: StakeRes(amount: stake),
    enabled: enabled,
    charity: const HabitCharityRefRes(),
    status: HabitStatusRes(
      currentStreak: count,
      maxStreak: 0,
      isCompleteToday: doneToday,
      week: const WeekStatusRes(),
      today: today,
      todayStatus: todayStatus,
    ),
    timeLeftToEodMinutes: 0,
    version: const HabitVersionMetaRes(version: 1, isActive: true),
  );

  // Monday 15 June 2026, 08:00 in Singapore (UTC+8) — before 09:00 reminders.
  final monday8am = DateTime.utc(2026, 6, 15, 0);

  /// The normal reminders' times; last calls are checked on their own.
  List<String> wallTimes(List<PlannedReminder> plan) => [
    for (final r in plan)
      if (!r.lastCall) r.at.toIso8601String().substring(0, 16),
  ];

  String day(int d) => '2026-06-${d.toString().padLeft(2, '0')}T09:00';

  test('open habit: the next 7 days, in the habit zone', () {
    final plan = planReminders([habit()], now: monday8am);
    expect(wallTimes(plan), [for (var d = 15; d < 22; d++) day(d)]);
    expect(plan.first.at.location.name, 'Asia/Singapore');
  });

  for (final status in ['succeeded', 'skip', 'frozen', 'vacation', 'failed']) {
    test('settled today ($status): no reminder today, future days kept', () {
      final plan = planReminders([habit(todayStatus: status)], now: monday8am);
      expect(wallTimes(plan), [for (var d = 16; d < 22; d++) day(d)]);
    });
  }

  test('isCompleteToday alone also settles today', () {
    final plan = planReminders([
      habit(doneToday: true, todayStatus: null),
    ], now: monday8am);
    expect(wallTimes(plan).first, day(16));
    expect(wallTimes(plan), hasLength(6));
  });

  test('not_applicable, missing or unknown status stays open', () {
    for (final status in ['not_applicable', null, 'pending']) {
      final plan = planReminders([habit(todayStatus: status)], now: monday8am);
      expect(wallTimes(plan).first, day(15), reason: '$status');
    }
  });

  test('override (acknowledged action) settles today', () {
    final plan = planReminders(
      [habit()],
      now: monday8am,
      todayStatus: (_) => 'succeeded',
    );
    expect(wallTimes(plan).first, day(16));
  });

  test('settled day follows the server date, not the zone clock', () {
    // Server already resolved "today" as Tuesday: Monday stays open.
    final plan = planReminders([
      habit(today: '16-06-2026', todayStatus: 'succeeded'),
    ], now: monday8am);
    expect(wallTimes(plan).take(2), [day(15), day(17)]);
  });

  test('time already past today → next 7 days start tomorrow', () {
    final plan = planReminders([
      habit(),
    ], now: DateTime.utc(2026, 6, 15, 1, 30));
    expect(wallTimes(plan), [for (var d = 16; d < 23; d++) day(d)]);
  });

  test('weekly habit past today still gets next week', () {
    // Monday-only, now Monday 09:30 Singapore.
    final plan = planReminders([
      habit(days: const [false, true, false, false, false, false, false]),
    ], now: DateTime.utc(2026, 6, 15, 1, 30));
    expect(wallTimes(plan), [day(22)]);
  });

  test('only scheduled days (Sunday=0 index)', () {
    // Mon, Wed, Fri.
    final plan = planReminders([
      habit(days: const [false, true, false, true, false, true, false]),
    ], now: monday8am);
    expect(wallTimes(plan), [day(15), day(17), day(19)]);
  });

  test('paused, time-less, unscheduled or zone-less habits get nothing', () {
    final plan = planReminders([
      habit(id: 'paused', enabled: false),
      habit(id: 'no-time', time: null),
      habit(id: 'bad-time', time: 'soon'),
      habit(id: 'no-days', days: null),
      habit(id: 'no-zone', timezone: null),
      habit(id: 'bad-zone', timezone: 'not/an/iana/zone'),
    ], now: monday8am);
    expect(plan, isEmpty);
  });

  test('sorted soonest first across zones and capped', () {
    final plan = planReminders(
      [
        habit(id: 'late', time: '20:00:00'),
        habit(id: 'early', time: '07:00:00', timezone: 'Asia/Tokyo'),
      ],
      // 06:00 Singapore / 07:00 Tokyo: Tokyo's 07:00 today is not after now.
      now: DateTime.utc(2026, 6, 14, 22),
      max: 3,
    );
    expect([for (final r in plan) r.habit.id], ['late', 'early', 'late']);
  });

  test('crosses month boundaries', () {
    final plan = planReminders([habit()], now: DateTime.utc(2026, 6, 30, 0));
    expect(wallTimes(plan).last, '2026-07-06T09:00');
  });

  group('last call', () {
    List<String> lastCalls(List<PlannedReminder> plan) => [
      for (final r in plan)
        if (r.lastCall) r.at.toIso8601String().substring(0, 16),
    ];
    String nine(int d) => '2026-06-${d.toString().padLeft(2, '0')}T21:00';

    test('9pm on each open scheduled day, in the habit zone', () {
      // Mon, Wed, Fri.
      final plan = planReminders([
        habit(days: const [false, true, false, true, false, true, false]),
      ], now: monday8am);
      expect(lastCalls(plan), [nine(15), nine(17), nine(19)]);
      expect(
        plan.firstWhere((r) => r.lastCall).at.location.name,
        'Asia/Singapore',
      );
    });

    test('skipped when the reminder is after 7pm, kept at 7pm sharp', () {
      for (final (time, has) in [
        ('18:59:00', true),
        ('19:00:00', true),
        ('19:01:00', false),
        ('20:00:00', false),
      ]) {
        final plan = planReminders([habit(time: time)], now: monday8am);
        expect(lastCalls(plan).isNotEmpty, has, reason: time);
      }
    });

    test('gone on a day the habit is settled, kept when only the reminder '
        'has passed', () {
      final done = planReminders([
        habit(todayStatus: 'succeeded'),
      ], now: monday8am);
      expect(lastCalls(done).first, nine(16));
      // Monday 10:00 Singapore: 9am has passed, the day is still open.
      final open = planReminders([habit()], now: DateTime.utc(2026, 6, 15, 2));
      expect(lastCalls(open).first, nine(15));
      expect(wallTimes(open).first, day(16));
    });

    test('under 64: last calls go first, latest first', () {
      List<HabitOverviewHabitRes> many(int n) => [
        for (var i = 0; i < n; i++) habit(id: 'h$i'),
      ];
      // 4 habits: 28 + 28 fit.
      expect(planReminders(many(4), now: monday8am), hasLength(56));
      // 5 habits: 35 + 35, so the 6 latest last calls go.
      final five = planReminders(many(5), now: monday8am);
      expect(five, hasLength(64));
      expect(wallTimes(five), hasLength(35));
      final calls = five.where((r) => r.lastCall).toList();
      expect(calls, hasLength(29));
      expect(calls.last.at.day, 20, reason: 'Sunday 21st has none left');
      // 10 habits: 70 reminders alone are too many, soonest kept.
      final ten = planReminders(many(10), now: monday8am);
      expect(ten, hasLength(maxPendingReminders));
      expect(ten.where((r) => r.lastCall), isEmpty);
      expect(ten.last.at.day, 21);
    });
  });

  group('words', () {
    // 9 weeks, so the rolls and rotations get many days.
    List<PlannedReminder> weeks(List<HabitOverviewHabitRes> habits) =>
        planReminders(
          habits,
          now: monday8am,
          horizon: const Duration(days: 63),
          max: 100000,
        );
    test('variant order: last call, money, count 3+, count 0', () {
      final ids = [for (var i = 0; i < 40; i++) 'h$i'];
      final money = {...moneyLines}, calls = {...lastCallLines};
      // Count 5, money stake: the first open day is money or the count.
      final staked = planReminders(
        [for (final id in ids) habit(id: id, count: 5)],
        now: monday8am,
        max: 100000,
      );
      final firsts = [
        for (final id in ids)
          staked.firstWhere((r) => r.habit.id == id && !r.lastCall).body,
      ];
      expect(firsts.where(money.contains), isNotEmpty);
      expect(firsts.where(countLines(5).contains), isNotEmpty);
      expect(
        firsts.where((b) => !money.contains(b) && !countLines(5).contains(b)),
        isEmpty,
      );
      // Last call wins over money; money never shows without a stake.
      expect(staked.where((r) => r.lastCall).map((r) => r.body).toSet(), calls);
      final free = planReminders([
        for (final id in ids) habit(id: id, count: 0, stake: 0),
      ], now: monday8am);
      expect(free.where((r) => money.contains(r.body)), isEmpty);
      for (final id in ids) {
        expect(
          zeroLines,
          contains(free.firstWhere((r) => r.habit.id == id).body),
        );
      }
    });

    test('the count only on the first open day, and never stale', () {
      final count = {...countLines(5), ...zeroLines};
      final plan = weeks([habit(count: 5, stake: 0)]);
      expect(countLines(5), contains(plan.first.body));
      expect(plan.skip(1).where((r) => count.contains(r.body)), isEmpty);
      // 10:00: Monday's reminder passed and Monday is still open, so
      // Tuesday's count could be wrong either way.
      final late = planReminders([
        habit(count: 5, stake: 0),
      ], now: DateTime.utc(2026, 6, 15, 2));
      expect(late.where((r) => count.contains(r.body)), isEmpty);
      // Done today: tomorrow is the first open day, after today counted.
      final done = planReminders([
        habit(count: 5, stake: 0, todayStatus: 'succeeded'),
      ], now: monday8am);
      expect(countLines(5), contains(done.first.body));
      // 1 and 2 have no count line.
      for (final n in [1, 2]) {
        final plan = planReminders([habit(count: n, stake: 0)], now: monday8am);
        expect(countLines(n).contains(plan.first.body), isFalse);
        expect(zeroLines.contains(plan.first.body), isFalse);
      }
    });

    test('money about 1 day in 3, Wisp about 1 in 8 and never on a last '
        'call', () {
      final plan = weeks([
        for (var i = 0; i < 6; i++) habit(id: 'h$i', count: 1),
      ]);
      final normal = plan.where((r) => !r.lastCall).toList();
      final money = normal.where((r) => moneyLines.contains(r.body)).length;
      expect(money / normal.length, inInclusiveRange(0.22, 0.45));
      final wisp = plan.where((r) => r.title.startsWith('Wisp: ')).toList();
      expect(
        wisp.length / (normal.length - money),
        inInclusiveRange(0.06, 0.2),
      );
      expect(wisp.where((r) => r.lastCall), isEmpty);
      expect(wisp.every((r) => wispLines.contains(r.body)), isTrue);
      expect(wisp.first.title, 'Wisp: ${wisp.first.habit.name}');
    });

    test('stakes off: no money lines, and no off words mention money', () {
      StakesFeature.instance.answer(false);
      addTearDown(() => StakesFeature.instance.answer(true));
      final plan = weeks([
        for (var i = 0; i < 6; i++) habit(id: 'h$i', count: 1),
      ]);
      expect(plan.where((r) => moneyLines.contains(r.body)), isEmpty);
      final money = RegExp(r'charg|money|\bpay|\$', caseSensitive: false);
      expect(freezeRules(null, const []), NoStakeWords.freezes);
      for (final w in [
        NoStakeWords.vacationPause,
        NoStakeWords.vacationEmpty,
        NoStakeWords.skips,
        NoStakeWords.vacationInfo,
        NoStakeWords.freezes,
      ]) {
        expect(money.hasMatch(w), isFalse, reason: w);
      }
    });

    test('up to 13 everyday lines on one day are all different; more repeat '
        'one', () {
      expect(everydayLines, hasLength(13));
      Map<int, List<String>> byDay(int n) {
        final out = <int, List<String>>{};
        for (final r in weeks([
          for (var i = 0; i < n; i++) habit(id: 'h$i', stake: 0, count: 1),
        ])) {
          if (!everydayLines.contains(r.body)) continue;
          out.putIfAbsent(r.at.day + 100 * r.at.month, () => []).add(r.body);
        }
        return out;
      }

      // About 1 habit in 8 gets a Wisp line instead, so a day rarely has
      // every habit on an everyday line: check each day as it comes.
      for (final n in [2, 13]) {
        final days = byDay(n).values.toList();
        expect(days.where((b) => b.length >= n - 2), isNotEmpty);
        for (final b in days) {
          expect(b.toSet(), hasLength(b.length), reason: '$n habits: $b');
        }
      }
      final over = byDay(20).values.where((b) => b.length > 13).toList();
      expect(over, isNotEmpty);
      for (final b in over) {
        expect(b.toSet(), hasLength(13));
      }
    });

    test('titles', () {
      expect(reminderTitle('Morning run'), 'Morning run. You in?');
      expect(reminderTitle('Read!'), 'Read! You in?');
      expect(reminderTitle('Practise piano scales'), 'Practise piano scales');
      // 19 characters keep the question; 20 do not.
      expect(
        reminderTitle('Walk the dog at 7am'),
        'Walk the dog at 7am. You in?',
      );
      expect(reminderTitle('Walk the dog at 7 am'), 'Walk the dog at 7 am');
      expect(reminderTitle(null), 'Habit. You in?');
    });

    test('no dash, streak talk, butterfly or money words', () {
      for (final line in [
        ...everydayLines,
        ...lastCallLines,
        ...moneyLines,
        ...zeroLines,
        ...wispLines,
        ...countLines(12),
      ]) {
        expect(
          line,
          isNot(matches(RegExp(r'—|streak|in a row|🦋|\$|\d+\.\d'))),
          reason: line,
        );
      }
    });
  });

  test('parseReminderTime', () {
    expect(parseReminderTime('07:05:00'), (7, 5));
    expect(parseReminderTime('07:05'), (7, 5));
    expect(parseReminderTime('7'), isNull);
    expect(parseReminderTime(null), isNull);
  });
}
