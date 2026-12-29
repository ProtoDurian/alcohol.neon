import '../habit/habit_picture.dart';

/// A ready-made quest on the first screen of Start a quest: a habit with its
/// picture and the goal it starts with. Add a row to offer another one.
class QuestStarter {
  final String habit;

  /// The habit picture key (`assets/habit_art/<key>.svg`).
  final String cover;
  final double? amount;
  final String? unit;
  const QuestStarter(this.habit, this.cover, {this.amount, this.unit});
}

const questStarters = [
  QuestStarter('Read', 'read', amount: 10, unit: 'pages'),
  QuestStarter('Walk', 'walk', amount: 20, unit: 'minutes'),
  QuestStarter('Meditate', 'meditate', amount: 10, unit: 'minutes'),
  QuestStarter('Drink water', 'water', amount: 8, unit: 'glasses'),
  QuestStarter('Stretch', 'stretch', amount: 10, unit: 'minutes'),
  QuestStarter('Journal', 'journal'),
];

/// The units zinc lists, in the wheel's order. Any other word is the host's
/// own unit, up to [maxUnitLength] characters.
const goalUnits = [
  'times',
  'minutes',
  'pages',
  'glasses',
  'steps',
  'hours',
  'km',
  'mi',
  'm',
];
const maxUnitLength = 24;
const maxGoal = 100000.0;

/// zinc's quest name limit; a longer habit is shortened ([questName]).
const maxQuestName = 40;
const maxHabit = 240;

/// What a goal in [unit] needs a proof to measure, as zinc's
/// `ChallengeRules.MeasureOf`: done, count, time or distance.
String measureOf(String? unit) => switch (unit) {
  null => 'done',
  'minutes' || 'hours' => 'time',
  'km' || 'mi' || 'm' => 'distance',
  _ => 'count',
};

/// How far one tap moves "My own goal": 5 for minutes, else 0.5. Quests made
/// before zinc 1.71 may still say "min".
double ownGoalStep(String unit) =>
    unit == 'minutes' || unit == 'min' ? 5.0 : 0.5;

/// "10", "2.5".
String amountText(double amount) => amount == amount.roundToDouble()
    ? amount.toInt().toString()
    : amount.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '');

/// "20 minutes", "1 km", "2.5 mi".
String goalText(double amount, String unit) => '${amountText(amount)} $unit';

/// The quest's task, as zinc builds it: "Read 10 pages", or the habit alone.
String questTask(String habit, double? amount, String? unit) =>
    amount != null && unit != null ? '$habit ${goalText(amount, unit)}' : habit;

/// The quest's name: its task when it fits zinc's 40 characters, else the
/// habit, else the habit cut at a word with "…".
String questName(String habit, double? amount, String? unit) {
  final task = questTask(habit, amount, unit);
  if (task.length <= maxQuestName) return task;
  if (habit.length <= maxQuestName) return habit;
  final cut = habit.substring(0, maxQuestName - 1);
  final space = cut.lastIndexOf(' ');
  return '${(space > 20 ? cut.substring(0, space) : cut).trimRight()}…';
}

/// The Strava sport a habit picture suggests: run, walk, ride or swim.
String? activityFor(String cover, String habit) {
  if (cover == 'run') return 'run';
  if (cover == 'walk' || cover == 'dog') return 'walk';
  final words = habit.toLowerCase();
  if (RegExp(r'\b(ride|cycle|cycling|bike|biking)\b').hasMatch(words)) {
    return 'ride';
  }
  if (RegExp(r'\b(swim|swimming)\b').hasMatch(words)) return 'swim';
  return null;
}

/// A habit typed in full, split as Type your own shows it.
class TypedHabit {
  final String habit;
  final double? amount;
  final String? unit;
  final String cover;
  const TypedHabit(this.habit, this.amount, this.unit, this.cover);
}

final _goal = RegExp(
  r'^(.*?)[\s,]+(\d+(?:[.,]\d+)?)\s*([\p{L}]+(?:\s[\p{L}]+)?)?(?:\s+(?:a|per|each)\s+day)?\s*$',
  unicode: true,
);

const _unitWords = {
  'time': 'times',
  'times': 'times',
  'x': 'times',
  'min': 'minutes',
  'mins': 'minutes',
  'minute': 'minutes',
  'minutes': 'minutes',
  'h': 'hours',
  'hr': 'hours',
  'hrs': 'hours',
  'hour': 'hours',
  'hours': 'hours',
  'page': 'pages',
  'pages': 'pages',
  'step': 'steps',
  'steps': 'steps',
  'glass': 'glasses',
  'glasses': 'glasses',
  'km': 'km',
  'kms': 'km',
  'mi': 'mi',
  'mile': 'mi',
  'miles': 'mi',
  'm': 'm',
  'metres': 'm',
  'meters': 'm',
};

/// Finds the goal at the end of a typed habit: "Practise guitar 15 minutes"
/// is Practise guitar, 15 minutes; "Run 5 km a day" is Run, 5 km. A known
/// unit takes its list spelling; another word or two is a custom unit; a
/// number alone is that many times. The picture comes from the habit's words.
TypedHabit parseHabit(String text) {
  final t = text.trim();
  final m = _goal.firstMatch(t);
  var habit = t, amount = null as double?, unit = null as String?;
  if (m != null && m.group(1)!.trim().isNotEmpty) {
    final n = double.tryParse(m.group(2)!.replaceAll(',', '.'));
    if (n != null && n > 0 && n <= maxGoal) {
      habit = m.group(1)!.trim();
      amount = n;
      final word = m.group(3)?.trim();
      unit = word == null
          ? 'times'
          : _unitWords[word.toLowerCase()] ??
                (word.length <= maxUnitLength ? word : null);
      if (unit == null) {
        habit = t;
        amount = null;
      }
    }
  }
  return TypedHabit(habit, amount, unit, suggestPicture(habit));
}

const week = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

/// "every day", "Monday to Friday", "weekends", "Monday", or "Mon, Wed, Fri".
String daysText(List<String> days) {
  final on = [
    for (final d in week)
      if (days.contains(d)) d,
  ];
  if (on.length == 7) return 'every day';
  if (on.length == 1) return on.first;
  if (on.length == 2 && on.contains('Saturday') && on.contains('Sunday')) {
    return 'weekends';
  }
  final i = week.indexOf(on.first);
  final run = on.length > 2 && week.indexOf(on.last) - i == on.length - 1;
  if (run) return '${on.first} to ${on.last}';
  return on.map((d) => d.substring(0, 3)).join(', ');
}
