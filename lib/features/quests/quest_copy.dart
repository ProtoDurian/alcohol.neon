/// Words and dates for the friend quest screens, kept apart from the widgets
/// so the rules behind them are tested once.
library;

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
const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _longDays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

/// "8 Mar".
String shortDate(DateTime d) => '${d.day} ${_months[d.month - 1]}';

/// "Fri, 19 Mar".
String dayDate(DateTime d) => '${_days[d.weekday - 1]}, ${shortDate(d)}';

/// "Monday, 22 Mar".
String longDayDate(DateTime d) =>
    '${_longDays[d.weekday - 1]}, ${shortDate(d)}';

/// "Monday".
String weekdayName(DateTime d) => _longDays[d.weekday - 1];

/// "Mon", for weekday 1 (Monday) to 7.
String shortWeekday(int weekday) => _days[weekday - 1];

/// "Mia", "Mia and Sam", "Mia, Sam and Jo".
String nameList(List<String> names) => switch (names.length) {
  0 => '',
  1 => names.first,
  _ => '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}',
};

/// "noon", "midnight", "6 pm", "6:30 am".
String clockWords(DateTime t) {
  if (t.minute == 0 && t.hour == 12) return 'noon';
  if (t.minute == 0 && t.hour == 0) return 'midnight';
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final m = t.minute == 0 ? '' : ':${t.minute.toString().padLeft(2, '0')}';
  return '$h$m ${t.hour < 12 ? 'am' : 'pm'}';
}

/// "12:15" from a TimeOfDay-like hour and minute.
String hhmm(int hour, int minute) =>
    '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

/// The place in a time zone name: `Asia/Singapore` → Singapore,
/// `America/Los_Angeles` → Los Angeles.
String zonePlace(String timezone) {
  final last = timezone.split('/').last.replaceAll('_', ' ');
  return last.isEmpty ? timezone : last;
}

/// The dates a challenge checks: each of [days] (1 = Monday) from [start] for
/// [weeks] weeks.
List<DateTime> scheduleDates(DateTime start, int weeks, List<int> days) => [
  for (var i = 0; i < weeks * 7; i++)
    if (days.contains(DateTime(start.year, start.month, start.day + i).weekday))
      DateTime(start.year, start.month, start.day + i),
];

/// "Mon, Wed, Fri".
String dayList(List<int> days) =>
    ([...days]..sort()).map(shortWeekday).join(', ');

/// "Mon, Wed, Fri · 6 checks".
String scheduleSummary(List<int> days, int checks) =>
    '${dayList(days)} · $checks ${checks == 1 ? 'check' : 'checks'}';

/// "8 Mar – 19 Mar".
String dateRange(DateTime first, DateTime last) =>
    '${shortDate(first)} – ${shortDate(last)}';

/// "Join by 8 Mar, noon Singapore time", in the reader's own zone.
String joinBy(DateTime deadline, String timezone) =>
    'Join by ${shortDate(deadline)}, ${clockWords(deadline)} '
    '${zonePlace(timezone)} time';

/// The thing you do, as a noun: "Walk 20 min" → walk. Tasks that don't start
/// with a doing word read as "check".
String taskNoun(String task) {
  final first = task.trim().split(RegExp(r'\s+')).first.toLowerCase();
  const nouns = {
    'walk',
    'run',
    'swim',
    'ride',
    'hike',
    'stretch',
    'workout',
    'row',
    'climb',
    'jog',
  };
  return nouns.contains(first) ? first : 'check';
}

/// The nudge preview: "Want to walk today?".
String nudgeText(String task) {
  final noun = taskNoun(task);
  if (noun != 'check') return 'Want to $noun today?';
  final t = task.trim();
  if (t.isEmpty) return 'Want to check in today?';
  // Keep a short form such as "QA" or "5K" as written.
  final first = t.split(RegExp(r'\s+')).first;
  if (first.length > 1 && first == first.toUpperCase()) {
    return 'Want to $t today?';
  }
  return 'Want to ${t[0].toLowerCase()}${t.substring(1)} today?';
}

/// "walks" or "checks".
String plural(String noun, int n) => n == 1
    ? noun
    : noun.endsWith('ch')
    ? '${noun}es'
    : '${noun}s';

/// The first scheduled day on or after [from] that gives everyone 48 hours:
/// its midnight in the earliest zone (UTC+14) must be at least 48 hours
/// after [now].
DateTime earliestStart(DateTime now, List<int> days) {
  final nowUtc = now.toUtc();
  var d = DateTime(now.year, now.month, now.day);
  for (var i = 0; i < 400; i++) {
    final candidate = DateTime(d.year, d.month, d.day + i);
    final midnightUtc = DateTime.utc(
      candidate.year,
      candidate.month,
      candidate.day,
    ).subtract(const Duration(hours: 14));
    if (days.contains(candidate.weekday) &&
        midnightUtc.difference(nowUtc) >= const Duration(hours: 48)) {
      return candidate;
    }
  }
  return d;
}

/// [people] with me first, everyone else in zinc's stable order.
List<T> meFirst<T>(List<T> people, bool Function(T) isMe) => [
  ...people.where(isMe),
  ...people.where((p) => !isMe(p)),
];
