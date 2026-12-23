import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/problem.dart';
import '../../generated/zinc/models/circle_progress_res.dart';
import '../../generated/zinc/models/perfect_week_res.dart';
import '../../networking/api_client.dart';
import 'circle_week.dart';
import 'dashboard_controller.dart';
import 'today_plan.dart';

/// zinc's perfect week (GET Protection/{userId}/perfect-week): Sunday to
/// Saturday, with the same rule and data as zinc's weekly freeze job.
class PerfectWeek {
  final List<WeekDayState> days;

  /// Today's index in [days], Sunday 0.
  final int today;
  final bool earns;

  /// The week's Sunday, as zinc sends it.
  final String? start;
  const PerfectWeek(this.days, this.today, {required this.earns, this.start});

  /// Null when zinc sent no full week (the card hides).
  static PerfectWeek? fromRes(PerfectWeekRes r) {
    final raw = r.days;
    if (raw == null || raw.length != 7) return null;
    var today = raw.indexWhere((d) => d.date == r.today);
    if (today < 0) today = DateTime.now().weekday % 7;
    return PerfectWeek(
      [for (final d in raw) WeekDayState.parse(d.state)],
      today,
      earns: r.earnsThisWeek,
      start: r.weekStart,
    );
  }
}

/// A friend's day, as counts only. scheduledCount 0 is nothing due today.
CircleMember circleMemberFromRes(CircleProgressRes r) => CircleMember(
  r.username ?? '',
  r.scheduledCount <= 0 ? 0 : (100 * r.doneCount / r.scheduledCount).round(),
  rest: r.scheduledCount <= 0,
);

/// The user's own ring, live from Today's list: done over the habits that
/// count today (skips and vacation don't). Nothing counted is a rest day.
CircleMember myMember(TodayPlan plan) {
  final counted = [
    for (final i in plan.items)
      if (i.state == TodayState.todo ||
          i.state == TodayState.done ||
          i.state == TodayState.frozen ||
          i.state == TodayState.settled)
        i,
  ];
  if (counted.isEmpty) {
    return const CircleMember('You', 0, me: true, rest: true);
  }
  final done = counted.where((i) => i.state == TodayState.done).length;
  return CircleMember(
    'You',
    (100 * done / counted.length).round(),
    me: true,
    done: done,
    counted: counted.length,
  );
}

/// Loads "Your circle today" and "Perfect week". Reloads whenever Today's
/// overview reloads (a check-in, an undo, a refresh), so today's block
/// follows zinc's answer after each action.
class CircleWeekController extends ChangeNotifier {
  final ApiClient _api;
  final String? userId;
  final DashboardController _dashboard;
  Object? _seenOverview;

  CircleWeekController(this._api, this.userId, this._dashboard) {
    _dashboard.addListener(_onDashboard);
    // Today may already hold an overview (from the cache, or loaded before
    // this lazy provider was first read).
    _onDashboard();
  }

  /// Friends' days; null until loaded or when the load failed (then no
  /// Invite, since the user may have friends).
  List<CircleMember>? friends;

  /// The last friends load failed and none were loaded before: the day
  /// sheet hides its circle instead of showing it loading.
  bool friendsFailed = false;

  /// Null until loaded or when the load failed.
  PerfectWeek? week;

  /// The last week load failed (or zinc sent no full week) and none was
  /// loaded before: the day sheet hides its week.
  bool weekFailed = false;

  bool _disposed = false;

  void _onDashboard() {
    final o = _dashboard.overview;
    if (o == null || identical(o, _seenOverview)) return;
    _seenOverview = o;
    unawaited(load());
  }

  static const _friendBase = '/api/v1.0/Friend';
  static const _protectionBase = '/api/v1.0/Protection';

  Future<void> load() async {
    final uid = userId;
    if (uid == null) return;
    final (circle, wk) = await (
      _api.get<List<CircleMember>>(
        '$_friendBase/$uid/today',
        // The caller comes first (isSelf); their ring stays live from
        // Today's list instead.
        (j) => [
          for (final e in (j as List))
            if (CircleProgressRes.fromJson(e as Map<String, Object?>)
                case final r when !r.isSelf && r.userId != uid)
              circleMemberFromRes(r),
        ],
      ),
      _api.get<PerfectWeek?>(
        '$_protectionBase/$uid/perfect-week',
        (j) => PerfectWeek.fromRes(
          PerfectWeekRes.fromJson(j as Map<String, Object?>),
        ),
      ),
    ).wait;
    if (_disposed) return;
    if (circle case Ok(:final value)) friends = value;
    friendsFailed = friends == null;
    if (wk case Ok(:final value)) week = value;
    // zinc sending no full week hides it too.
    weekFailed = week == null;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _dashboard.removeListener(_onDashboard);
    super.dispose();
  }
}
