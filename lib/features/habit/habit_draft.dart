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

/// Everything New habit asks before Create. Icons and colours are automatic,
/// so the draft has neither.
class HabitDraft {
  String name = '';
  Set<String> days = {..._weekdays};
  TimeOfDay? habitTime;
  TimeOfDay? reminder;

  /// Minutes before [habitTime] when the reminder follows it; null when the
  /// reminder is off or a fixed time from "Pick a time".
  int? reminderOffset;
  List<String> strava = const [];
  bool nfc = false;

  /// The money stake per missed day; 0 is no money.
  int stakeCents = 0;
  String? charityId;
  String? charityName;
  List<FriendRes> friends = const [];

  bool get staked => stakeCents > 0;

  /// Whether anything differs from a fresh draft, so Close asks first.
  bool get dirty =>
      name.trim().isNotEmpty ||
      days.length != _weekdays.length ||
      !days.containsAll(_weekdays) ||
      habitTime != null ||
      reminder != null ||
      strava.isNotEmpty ||
      nfc ||
      staked ||
      friends.isNotEmpty;

  /// Sets the habit time and moves a reminder that follows it. Returns why
  /// the reminder was cleared when its offset no longer fits the day.
  String? setHabitTime(TimeOfDay? time) {
    habitTime = time;
    final offset = reminderOffset;
    if (offset == null) return null;
    if (time == null || minutesOf(time) < offset) {
      reminder = null;
      reminderOffset = null;
      return time == null
          ? 'Reminder cleared because the habit has no time.'
          : 'Reminder cleared. ${offsetLabel(offset)} would be before '
                'midnight.';
    }
    reminder = fromMinutes(minutesOf(time) - offset);
    return null;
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
    if (days.length == 7) return 'Every day';
    if (days.length == 5 && days.containsAll(_weekdays)) return 'Weekdays';
    if (days.length == 2 && days.containsAll(_weekends)) return 'Weekends';
    return [
      for (final (key, label) in weekDays)
        if (days.contains(key)) label,
    ].join(', ');
  }

  /// "Manual check-in or Strava Walk or NFC tag".
  String proofLabel(String Function(String) sportLabel) => [
    'Manual check-in',
    for (final s in strava) 'Strava ${sportLabel(s)}',
    if (nfc) 'NFC tag',
  ].join(' or ');

  /// "US$5 to Red Cross · Tell Jo, Alex", or null with no stake.
  String? get stakeLabel {
    final parts = [
      if (staked) '${usd(stakeCents)} to ${charityName ?? 'a charity'}',
      if (friends.isNotEmpty)
        'Tell ${friends.map((f) => f.username).join(', ')}',
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }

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

/// "At habit time", "15 min before", "1 hour before".
String offsetLabel(int offset) => switch (offset) {
  0 => 'At habit time',
  60 => '1 hour before',
  _ => '$offset min before',
};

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

/// "Today counts. 10 minutes left to check in." [now] is the account zone's
/// wall clock; the day ends at its midnight.
String todayCountsLine(DateTime now) {
  final midnight = DateTime(now.year, now.month, now.day + 1);
  final minutes = midnight.difference(now).inMinutes;
  if (minutes >= 60) {
    final h = minutes ~/ 60, m = minutes % 60;
    final hours = '$h hour${h == 1 ? '' : 's'}';
    return 'Today counts. '
        '${m == 0 ? hours : '$hours $m minute${m == 1 ? '' : 's'}'} '
        'left to check in.';
  }
  return 'Today counts. $minutes minute${minutes == 1 ? '' : 's'} left to '
      'check in.';
}
