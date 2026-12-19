import 'package:flutter/material.dart';

import '../../data/friend_repository.dart';

/// (key sent to zinc, short label). Day names must be PascalCase: zinc's
/// validator parses them case-sensitively.
const weekDays = <(String, String)>[
  ('Monday', 'Mon'),
  ('Tuesday', 'Tue'),
  ('Wednesday', 'Wed'),
  ('Thursday', 'Thu'),
  ('Friday', 'Fri'),
  ('Saturday', 'Sat'),
  ('Sunday', 'Sun'),
];

const _weekdays = {'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday'};
const _weekends = {'Saturday', 'Sunday'};
const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// The largest stake zinc accepts (`MaxStakeCents`): US$10,000.
const maxStakeCents = 1000000;

/// How long before the habit time a reminder can go off, in minutes.
const reminderOffsets = [0, 5, 15, 30, 60];

/// Everything New habit asks before Create.
class HabitDraft {
  String name = '';

  /// The picture picked by hand, kept through renames; null follows the
  /// name's suggestion.
  String? picture;
  Set<String> days = {..._weekdays};
  TimeOfDay? habitTime;
  TimeOfDay? reminder;

  /// Minutes before [habitTime] when the reminder follows it; null when the
  /// reminder is off or a fixed time from "Pick a time".
  int? reminderOffset;
  List<String> strava = const [];

  /// The sticker scanned on Check-in, linked at Create. [tagWritten] says
  /// this scan set up a blank sticker; [tagMovesFrom] names the habit it
  /// checks in now.
  String? tagId;
  bool tagWritten = false;
  String? tagMovesFrom;

  bool get nfc => tagId != null;

  /// The money stake per missed day; 0 is no money.
  int stakeCents = 0;
  String? charityId;
  String? charityName;
  List<FriendRes> friends = const [];

  bool get staked => stakeCents > 0;

  /// Whether anything differs from a fresh draft, so Close asks first.
  bool get dirty =>
      name.trim().isNotEmpty ||
      picture != null ||
      days.length != _weekdays.length ||
      !days.containsAll(_weekdays) ||
      habitTime != null ||
      reminder != null ||
      strava.isNotEmpty ||
      tagId != null ||
      charityId != null ||
      staked ||
      friends.isNotEmpty;

  /// Sets the habit time and moves a reminder that follows it. Returns why
  /// the reminder was turned off when its offset no longer fits the day.
  String? setHabitTime(
    TimeOfDay? time, {
    String Function(TimeOfDay) clock = _hm,
  }) {
    habitTime = time;
    final moved = followHabitTime(
      time,
      reminder: reminder,
      lead: reminderOffset,
      clock: clock,
    );
    reminder = moved.reminder;
    reminderOffset = moved.lead;
    return moved.notice;
  }

  void setReminderOffset(int offset) {
    reminderOffset = offset;
    reminder = fromMinutes(minutesOf(habitTime!) - offset);
  }

  void setCustomReminder(TimeOfDay? time) {
    reminder = time;
    reminderOffset = null;
  }

  /// "Weekdays", "Every day", "Weekends" or "Mon, Wed".
  String get daysLabel {
    if (days.length == 7) return 'Daily';
    if (days.length == 5 && days.containsAll(_weekdays)) return 'Weekdays';
    if (days.length == 2 && days.containsAll(_weekends)) return 'Weekends';
    return [
      for (final (key, label) in weekDays)
        if (days.contains(key)) label,
    ].join(', ');
  }

  /// "Scan tag or Walk or Check in", as in Option A's review.
  String proofLabel(String Function(String) sportLabel) => [
    if (nfc) 'Scan tag',
    for (final s in strava) sportLabel(s),
    'Check in',
  ].join(' or ');

  /// The first day the habit runs, from [today] (the account zone's date):
  /// today when it is scheduled, since a new habit's day lasts to midnight.
  DateTime firstDay(DateTime today) {
    for (var i = 0; i < 7; i++) {
      final d = DateTime(today.year, today.month, today.day + i);
      if (days.contains(weekDays[d.weekday - 1].$1)) return d;
    }
    return today;
  }
}

int minutesOf(TimeOfDay t) => t.hour * 60 + t.minute;
TimeOfDay fromMinutes(int m) => TimeOfDay(hour: m ~/ 60, minute: m % 60);

/// The reminder offsets that still fall on the habit's day.
List<int> offsetsFor(TimeOfDay habitTime) => [
  for (final o in reminderOffsets)
    if (o <= minutesOf(habitTime)) o,
];

/// "At habit time", "15 min before", "60 min before".
String offsetLabel(int offset) => switch (offset) {
  0 => 'At habit time',
  _ => '$offset min before',
};

/// Why a lead reminder turned off when the habit became Anytime.
const anytimeReminderNotice = 'Reminder off. You can set a fixed time.';

/// Why a lead reminder turned off when it would fall on the day before.
const sameDayReminderNotice =
    'Reminder off. Choose a shorter lead time to stay on the same day.';

/// Why a fixed reminder stayed put when the habit time moved.
const fixedReminderNotice =
    'Your existing reminder stays fixed. Tap Reminder time to replace it.';

String _hm(TimeOfDay t) => '${t.hour}:${t.minute.toString().padLeft(2, '0')}';

/// The reminder after the habit time moves to [time]. A [lead] reminder
/// follows it, and turns off with a notice when [time] is Anytime or the
/// lead would fall before midnight. A fixed reminder becomes a lead, saying
/// so, when its gap to [time] is exactly one; else it stays fixed.
({TimeOfDay? reminder, int? lead, String? notice}) followHabitTime(
  TimeOfDay? time, {
  required TimeOfDay? reminder,
  required int? lead,
  String Function(TimeOfDay) clock = _hm,
}) {
  if (lead == null) {
    if (time == null || reminder == null) {
      return (reminder: reminder, lead: null, notice: null);
    }
    final gap = leadFromClocks(time, reminder);
    if (gap == null) {
      return (reminder: reminder, lead: null, notice: fixedReminderNotice);
    }
    final summary = reminderSummary(
      habitTime: time,
      reminder: reminder,
      lead: gap,
      clock: clock,
    );
    return (
      reminder: reminder,
      lead: gap,
      notice: 'Reminder now follows your habit: $summary',
    );
  }
  if (time == null) {
    return (reminder: null, lead: null, notice: anytimeReminderNotice);
  }
  if (minutesOf(time) < lead) {
    return (reminder: null, lead: null, notice: sameDayReminderNotice);
  }
  return (
    reminder: fromMinutes(minutesOf(time) - lead),
    lead: lead,
    notice: null,
  );
}

/// The lead two saved clocks imply: their gap when it is exactly one of
/// [reminderOffsets], else null (a fixed reminder). Never rounds a gap,
/// never wraps past midnight, and never guesses when a clock is missing.
int? leadFromClocks(TimeOfDay? habit, TimeOfDay? reminder) {
  if (habit == null || reminder == null) return null;
  final gap = minutesOf(habit) - minutesOf(reminder);
  return reminderOffsets.contains(gap) ? gap : null;
}

/// The Reminder time row's value: "Off", "At habit time · 7:00 AM",
/// "15 min before · 6:45 AM" or "Fixed · 6:30 AM".
String reminderSummary({
  required TimeOfDay? habitTime,
  required TimeOfDay? reminder,
  required int? lead,
  required String Function(TimeOfDay) clock,
}) {
  if (lead != null && habitTime != null && lead <= minutesOf(habitTime)) {
    final at = fromMinutes(minutesOf(habitTime) - lead);
    return '${offsetLabel(lead)} · ${clock(at)}';
  }
  if (reminder == null) return 'Off';
  return 'Fixed · ${clock(reminder)}';
}

/// "US$5", "US$10.50", "US$10,000".
String usd(int cents) {
  final whole = (cents ~/ 100).toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  final rest = cents % 100;
  return 'US\$$whole${rest == 0 ? '' : '.${rest.toString().padLeft(2, '0')}'}';
}

/// "Mon 21 Dec".
String shortDate(DateTime d) =>
    '${weekDays[d.weekday - 1].$2} ${d.day} ${_months[d.month - 1]}';

/// "Singapore" for `Asia/Singapore`, "New York" for `America/New_York`.
String zoneCity(String zone) => zone.split('/').last.replaceAll('_', ' ');

/// "US$5.00", "US$10,000.00": amounts as Option A shows them.
String cash(int cents) {
  final whole = (cents ~/ 100).toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return 'US\$$whole.${(cents % 100).toString().padLeft(2, '0')}';
}

/// "Fri, Dec 18".
String dayDate(DateTime d) =>
    '${weekDays[d.weekday - 1].$2}, ${_months[d.month - 1]} ${d.day}';

/// "3 h 12 min left to check in today." [now] is the account zone's wall
/// clock; the day ends at its midnight.
String leftToday(DateTime now) {
  final midnight = DateTime(now.year, now.month, now.day + 1);
  final minutes = (midnight.difference(now).inSeconds / 60).ceil();
  final left = minutes < 60
      ? '$minutes min'
      : '${minutes ~/ 60} h ${minutes % 60} min';
  return '$left left to check in today.';
}

/// Cents from typed dollars ("5", "10.5"), or null when it isn't up to 5
/// digits and 2 decimals.
int? centsOf(String text) {
  if (!RegExp(r'^\d{1,5}(\.\d{0,2})?$|^\.\d{1,2}$').hasMatch(text)) {
    return null;
  }
  final parts = text.split('.');
  final whole = int.tryParse(parts[0].isEmpty ? '0' : parts[0]) ?? 0;
  final frac = parts.length > 1 ? parts[1].padRight(2, '0') : '00';
  return whole * 100 + int.parse(frac);
}
