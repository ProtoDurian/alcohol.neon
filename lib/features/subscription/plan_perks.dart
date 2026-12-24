import '../../generated/zinc/models/plan_res.dart';

String _n(int n, String one) => '$n $one${n == 1 ? '' : 's'}';

bool hasStrava(PlanRes p) => p.features?.contains('proof.strava') ?? false;

/// What [p] includes, from zinc's limits, as the Subscription page and the
/// success screen list it: "Up to 15 habits", "5 skips each month", ...
List<String> planPerks(PlanRes p) => [
  p.habitsUnlimited || p.habitsMax == null
      ? 'Unlimited habits'
      : 'Up to ${_n(p.habitsMax!, 'habit')}',
  '${_n(p.skipsMonthly, 'skip')} each month',
  if (p.vacationWindowsYearly > 0)
    '${_n(p.vacationWindowsYearly, 'vacation')} a year',
  if (hasStrava(p)) 'Strava proof',
];

/// One row of the plan comparison: its label and each plan's value.
/// `true` and `false` draw a tick and a dash.
typedef CompareRow = ({String key, String label, List<Object> values});

/// The comparison table's rows for [plans], cheapest first.
List<CompareRow> compareRows(List<PlanRes> plans) => [
  (
    key: 'habits',
    label: 'Habits',
    values: [
      for (final p in plans)
        p.habitsUnlimited || p.habitsMax == null
            ? 'No limit'
            : '${p.habitsMax}',
    ],
  ),
  (
    key: 'skips',
    label: 'Skips a month',
    values: [for (final p in plans) '${p.skipsMonthly}'],
  ),
  (
    key: 'vacations',
    label: 'Vacations a year',
    values: [for (final p in plans) '${p.vacationWindowsYearly}'],
  ),
  (
    key: 'days',
    label: 'Vacation days',
    values: [
      for (final p in plans)
        p.vacationWindowsYearly == 0 || (p.vacationMaxDays ?? 0) == 0
            ? '–'
            : '${p.vacationMaxDays}',
    ],
  ),
  (
    key: 'freezes',
    label: 'Freezes, up to',
    values: [for (final p in plans) '${p.freezeBase}'],
  ),
  (
    key: 'strava',
    label: 'Strava proof',
    values: [for (final p in plans) hasStrava(p)],
  ),
];
