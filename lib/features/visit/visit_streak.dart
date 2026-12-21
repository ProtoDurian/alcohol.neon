import 'package:timezone/data/latest_all.dart' as tzall;
import 'package:timezone/timezone.dart' as tz;

/// The visit streak: +1 for each local date the user opens the app. It is
/// separate from habit streaks, which freezes, skips and vacations protect;
/// they never touch this one. Mirrors zinc's VisitStreakCalculator, so the
/// phone can show the right count before zinc answers or while offline.
class VisitStreak {
  /// Consecutive visit dates ending at [lastVisit], or 0 when that is
  /// before yesterday.
  final int current;

  /// The longest run of consecutive visit dates ever.
  final int best;
  final DateTime today;
  final DateTime? lastVisit;

  /// The visit before [lastVisit]; the gap between them is the days off.
  final DateTime? previousVisit;

  /// Today − 6 to today, oldest first, and whether each is in the current run.
  final List<(DateTime, bool)> last7Days;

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

/// The streak from [dates] (any order, duplicates allowed) on [today].
VisitStreak computeVisitStreak(Iterable<DateTime> dates, DateTime today) {
  today = dateOnly(today);
  final sorted = dates.map(dateOnly).toSet().toList()..sort();

  // Best: the longest run. A missed day restarts the run at 1.
  var run = 0, best = 0;
  for (var i = 0; i < sorted.length; i++) {
    final follows = i > 0 && sorted[i].difference(sorted[i - 1]).inDays == 1;
    run = follows ? run + 1 : 1;
    if (run > best) best = run;
  }

  // Current: the run ending at the last visit, while that is today or
  // yesterday. A date after today (a phone ahead of zinc's timezone) counts.
  final last = sorted.isEmpty ? null : sorted.last;
  final previous = sorted.length > 1 ? sorted[sorted.length - 2] : null;
  final current =
      last != null && !last.isBefore(today.subtract(const Duration(days: 1)))
      ? run
      : 0;
  final runStart = last?.subtract(Duration(days: current - 1));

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
            d,
            current > 0 && !d.isBefore(runStart!) && !d.isAfter(last!),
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
