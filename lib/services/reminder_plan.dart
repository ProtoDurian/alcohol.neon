/// Pure reminder planning for [NotificationService], extracted for unit tests.
library;

import 'package:timezone/timezone.dart' as tz;

import '../config/stakes_feature.dart';
import '../core/date_format.dart';
import '../generated/zinc/models/habit_overview_habit_res.dart';

/// zinc day statuses (HabitOverviewMapper.MapDay) that close a day: once one of
/// these is recorded for today there is nothing left to remind about.
/// "not_applicable" (nothing recorded yet) and anything unknown stay open.
const settledDayStatuses = {
  'succeeded',
  'skip',
  'frozen',
  'vacation',
  'failed',
};

/// How far ahead one-shot reminders are scheduled. Every sync (dashboard load,
/// resume, complete/skip, timezone change) re-plans the window, so it only has
/// to bridge the gap until the app is next opened.
const reminderHorizon = Duration(days: 7);

/// iOS keeps at most 64 pending local notifications and silently drops the
/// rest, so the plan is capped: last calls go first, then the latest.
const maxPendingReminders = 64;

/// One reminder to schedule, at a wall-clock time in the habit's timezone,
/// with its words.
class PlannedReminder {
  final HabitOverviewHabitRes habit;
  final tz.TZDateTime at;

  /// The 9pm second nudge on a day the habit is still open.
  final bool lastCall;
  final String title;
  final String body;
  const PlannedReminder(
    this.habit,
    this.at, {
    this.lastCall = false,
    this.title = '',
    this.body = '',
  });
}

/// The key of a reminder's habit and day, `habitId|yyyy-MM-dd` in the
/// habit's zone, so one day's reminders can be cancelled
/// (NotificationService.cancelDay).
String reminderDay(String habitId, tz.TZDateTime at) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '$habitId|${at.year}-${two(at.month)}-${two(at.day)}';
}

/// When the last call fires, in the habit's zone.
const lastCallTime = (21, 0);

/// A habit whose normal reminder is after this gets no last call.
const lastCallLatest = (19, 0);

/// The one-shot reminders firing within [horizon] of [now], for the overview's
/// [habits]: each habit's reminder on its scheduled days, plus a last call at
/// 9pm ([lastCallTime]) unless its reminder is after 7pm. Each habit is
/// planned in its own `timezone` (zinc sends the user's
/// Configuration.Timezone there); habits without a valid one, paused habits
/// and unscheduled days get nothing. A habit already settled on the server's
/// "today" (`status.today` + `todayStatus`, or `isCompleteToday`) gets nothing
/// that day but keeps its later days. [todayStatus] overrides the overview's
/// status, e.g. for an acknowledged complete/skip whose refetch hasn't landed
/// yet. Over [max], last calls go first (latest first), then the latest
/// reminders. Words come from [_words].
List<PlannedReminder> planReminders(
  List<HabitOverviewHabitRes> habits, {
  required DateTime now,
  String? Function(HabitOverviewHabitRes habit)? todayStatus,
  Duration horizon = reminderHorizon,
  int max = maxPendingReminders,
}) {
  final until = now.add(horizon);
  final plan = <_Slot>[];
  for (final (index, h) in habits.indexed) {
    if (!h.enabled) continue;
    final time = parseReminderTime(h.notificationTime);
    final days = h.days;
    final zone = h.timezone;
    if (time == null || days == null || zone == null) continue;
    final tz.Location location;
    try {
      location = tz.getLocation(zone);
    } on tz.LocationNotFoundException {
      // Do not silently schedule in the device's zone for invalid habit data.
      continue;
    }
    final local = tz.TZDateTime.from(now, location);
    final status = todayStatus?.call(h) ?? h.status.todayStatus;
    final settled =
        h.status.isCompleteToday || settledDayStatuses.contains(status);
    // The server's habit-local date, falling back to the zone's own date.
    final settledDay = settled
        ? tryParseStandardDate(h.status.today) ??
              DateTime(local.year, local.month, local.day)
        : null;
    final lastCall =
        time.$1 * 60 + time.$2 <= lastCallLatest.$1 * 60 + lastCallLatest.$2;
    // The count is right only up to the first day still open: a later
    // reminder would show it before that day moves it.
    var countDay = true;
    for (var offset = 0; offset <= horizon.inDays; offset++) {
      // Calendar days, not 24-hour durations: retain wall time across DST.
      final day = DateTime(local.year, local.month, local.day + offset);
      final dayIndex = day.weekday % 7; // DateTime: Mon=1..Sun=7 → Sun=0
      if (dayIndex >= days.length || !days[dayIndex]) continue;
      if (settledDay != null &&
          day.year == settledDay.year &&
          day.month == settledDay.month &&
          day.day == settledDay.day) {
        continue;
      }
      for (final (hm, last) in [
        (time, false),
        if (lastCall) (lastCallTime, true),
      ]) {
        final at = tz.TZDateTime(
          location,
          day.year,
          day.month,
          day.day,
          hm.$1,
          hm.$2,
        );
        if (!at.isAfter(now) || at.isAfter(until)) continue;
        plan.add(_Slot(h, index, at, last, count: countDay && !last));
      }
      countDay = false;
    }
  }
  plan.sort((a, b) => a.at.compareTo(b.at));
  while (plan.length > max) {
    final last = plan.lastIndexWhere((s) => s.lastCall);
    if (last < 0) break;
    plan.removeAt(last);
  }
  final kept = plan.length > max ? plan.sublist(0, max) : plan;
  return _words(kept);
}

class _Slot {
  final HabitOverviewHabitRes habit;
  final int index;
  final tz.TZDateTime at;
  final bool lastCall;

  /// The first open day: the habit's count still holds.
  final bool count;
  _Slot(this.habit, this.index, this.at, this.lastCall, {required this.count});
}

const everydayLines = [
  'You vs "later". Who wins today?',
  'Your excuse called. We hung up.',
  'Psst. This is the sign you were waiting for.',
  'You said today. Today says hi.',
  'Future you is watching. Give them a wave.',
  'You said you wanted big things. The couch disagrees.',
  'Big dreams. 0 reps today. Plot twist?',
  "Scrolling doesn't count as proof. We checked.",
  'Bold move: planning a glow-up and skipping today.',
  'Your goals left you on read. Reply?',
  'The "I\'ll start Monday" club meets every day. Skip the meeting?',
  "Successful people do the boring part. Here's the boring part.",
  'Motivation clocked out. Discipline is still here.',
];

const lastCallLines = [
  'Last call. Today closes at midnight.',
  'Midnight shuts the door. Slip in now?',
];
const moneyLines = [
  'Your money wants to stay home. Help it out?',
  'You bet on yourself. Go and win it.',
  'The lazy tax is due.',
];
const zeroLines = [
  'Day 1 is up for grabs. Want it?',
  "0 is a boring number. Let's make it 1.",
];
const wispLines = [
  "I'm a sloth and even I showed up.",
  'I came down from my tree for this. Your turn.',
  "I'm not staring. OK, I'm staring.",
];
List<String> countLines(int n) => [
  '$n done. ${n + 1} has a nice ring to it.',
  '$n and counting. How far can you take this?',
];

/// `{habit}. You in?`, or the bare name from 20 characters.
String reminderTitle(String? name) {
  final habit = (name?.trim().isEmpty ?? true) ? 'Habit' : name!.trim();
  if (habit.length >= 20) return habit;
  return RegExp(r'[.!?]$').hasMatch(habit)
      ? '$habit You in?'
      : '$habit. You in?';
}

/// Words for each slot. In order of fit: last call, money stake (about 1 day
/// in 3), the count on the first open day (3 or more, or 0), Wisp (about 1
/// in 8), then an everyday line. Lines rotate by date and habit, and 2 habits
/// on one day get different everyday lines.
List<PlannedReminder> _words(List<_Slot> slots) {
  final used = <int, Set<int>>{};
  final out = <PlannedReminder>[];
  for (final s in slots) {
    final h = s.habit;
    final day =
        DateTime.utc(s.at.year, s.at.month, s.at.day).millisecondsSinceEpoch ~/
        Duration.millisecondsPerDay;
    final turn = day + s.index;
    final id = h.id ?? h.name ?? '';
    final streak = h.status.currentStreak;
    var title = reminderTitle(h.name);
    final String body;
    if (s.lastCall) {
      body = lastCallLines[turn % 2];
    } else if (StakesFeature.on &&
        h.stake.amount > 0 &&
        _roll(id, day, 'money') % 3 == 0) {
      body = moneyLines[turn % moneyLines.length];
    } else if (s.count && streak >= 3) {
      body = countLines(streak)[turn % 2];
    } else if (s.count && streak == 0) {
      body = zeroLines[turn % 2];
    } else if (_roll(id, day, 'wisp') % 8 == 0) {
      title =
          'Wisp: ${(h.name?.trim().isEmpty ?? true) ? 'Habit' : h.name!.trim()}';
      body = wispLines[turn % 3];
    } else {
      final taken = used.putIfAbsent(day, () => {});
      var pick = turn % everydayLines.length;
      for (var k = 0; k < everydayLines.length; k++) {
        final i = (turn + k) % everydayLines.length;
        if (!taken.contains(i)) {
          pick = i;
          break;
        }
      }
      // More habits that day than lines: the first pick repeats.
      taken.add(pick);
      body = everydayLines[pick];
    }
    out.add(
      PlannedReminder(h, s.at, lastCall: s.lastCall, title: title, body: body),
    );
  }
  return out;
}

/// A steady roll for one habit on one day (FNV-1a), the same on every sync.
int _roll(String id, int day, String salt) {
  var x = 0x811c9dc5;
  for (final c in '$id|$day|$salt'.codeUnits) {
    x = ((x ^ c) * 0x01000193) & 0xffffffff;
  }
  return x;
}

/// Parses zinc's "HH:mm:ss" into (hour, minute).
(int, int)? parseReminderTime(String? hhmmss) {
  if (hhmmss == null) return null;
  final parts = hhmmss.split(':');
  if (parts.length < 2) return null;
  final h = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  if (h == null || m == null) return null;
  return (h, m);
}
