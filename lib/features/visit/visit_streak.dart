import 'package:timezone/data/latest_all.dart' as tzall;
import 'package:timezone/timezone.dart' as tz;

/// The visit streak: +1 for each local date the user opens the app. It is
/// separate from habit streaks. Freezes and skips never touch it, but a
/// vacation day keeps it alive without adding to it. Mirrors zinc's
/// VisitStreakCalculator, so the phone can show the right count before zinc
/// answers or while offline.
class VisitStreak {
  /// Visit dates joined by vacation days, ending at [lastVisit], or 0 when
  /// a day that is not a vacation day passed since then.
  final int current;

  /// The longest run ever, with vacation days joining its visits.
  final int best;
  final DateTime today;
  final DateTime? lastVisit;

  /// The visit before [lastVisit]; the gap between them is the days off.
  final DateTime? previousVisit;

  /// Today − 6 to today, oldest first: whether each is a visit in the
  /// current run, and whether it is a vacation day.
  final List<({DateTime date, bool ticked, bool vacation})> last7Days;

  const VisitStreak({
    required this.current,
    required this.best,
    required this.today,
    required this.lastVisit,
    required this.previousVisit,
    required this.last7Days,
  });

  /// Days off between the last two visits (0 when they are consecutive or
  /// there is only one).
  int get daysOff {
    final last = lastVisit, previous = previousVisit;
    if (last == null || previous == null) return 0;
    return last.difference(previous).inDays - 1;
  }
}

/// A calendar date with no time, safe to compare and count days between.
DateTime dateOnly(DateTime d) => DateTime.utc(d.year, d.month, d.day);

/// A vacation, start and end both inclusive.
typedef VisitVacation = ({DateTime start, DateTime end});

/// The streak from [dates] (any order, duplicates allowed) on [today].
/// Days inside [vacations] join the visits on either side without counting.
VisitStreak computeVisitStreak(
  Iterable<DateTime> dates,
  DateTime today, {
  Iterable<VisitVacation> vacations = const [],
}) {
  today = dateOnly(today);
  final sorted = dates.map(dateOnly).toSet().toList()..sort();
  final away = [
    for (final v in vacations) (start: dateOnly(v.start), end: dateOnly(v.end)),
  ];
  bool onVacation(DateTime d) =>
      away.any((v) => !d.isBefore(v.start) && !d.isAfter(v.end));
  // Every day strictly between from and to is a vacation day.
  bool bridged(DateTime from, DateTime to) {
    for (
      var d = from.add(const Duration(days: 1));
      d.isBefore(to);
      d = d.add(const Duration(days: 1))
    ) {
      if (!onVacation(d)) return false;
    }
    return true;
  }

  // Best: the longest run. A missed day restarts the run at 1.
  var run = 0, best = 0;
  DateTime? runStart;
  for (var i = 0; i < sorted.length; i++) {
    final joined = i > 0 && bridged(sorted[i - 1], sorted[i]);
    run = joined ? run + 1 : 1;
    if (!joined) runStart = sorted[i];
    if (run > best) best = run;
  }

  // Current: the run ending at the last visit, while every day from then to
  // yesterday is a vacation day. A date after today (a phone ahead of zinc's
  // timezone) counts.
  final last = sorted.isEmpty ? null : sorted.last;
  final previous = sorted.length > 1 ? sorted[sorted.length - 2] : null;
  final current =
      last != null && (!last.isBefore(today) || bridged(last, today)) ? run : 0;
  final visits = sorted.toSet();

  return VisitStreak(
    current: current,
    best: best,
    today: today,
    lastVisit: last,
    previousVisit: previous,
    last7Days: [
      for (var i = 6; i >= 0; i--)
        () {
          final d = today.subtract(Duration(days: i));
          return (
            date: d,
            ticked:
                current > 0 &&
                visits.contains(d) &&
                !d.isBefore(runStart!) &&
                !d.isAfter(last!),
            vacation: onVacation(d),
          );
        }(),
    ],
  );
}

bool _zonesLoaded = false;

/// Today's date in [timezone], the same timezone the Today page uses
/// (the user's Configuration.Timezone). Falls back to the phone's date when
/// the timezone is missing or unknown.
DateTime visitToday(String? timezone, DateTime now) {
  if (timezone != null && timezone.isNotEmpty) {
    try {
      if (!_zonesLoaded) {
        tzall.initializeTimeZones();
        _zonesLoaded = true;
      }
      return dateOnly(tz.TZDateTime.from(now, tz.getLocation(timezone)));
    } catch (_) {
      // Unknown zone: use the phone's date.
    }
  }
  return dateOnly(now.toLocal());
}
