import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/problem.dart';
import '../../networking/api_client.dart';
import 'circle_week.dart';
import 'dashboard_controller.dart';
import 'today_plan.dart';

/// zinc's perfect week: Sunday to Saturday as zinc's freeze job sees it.
class PerfectWeek {
  final List<WeekDayState> days;

  /// Today's index in [days], Sunday 0.
  final int today;
  final bool earns;
  const PerfectWeek(this.days, this.today, {required this.earns});

  /// SEAM: shape from zinc's draft contract; check against the final one.
  static PerfectWeek? fromJson(Map<String, Object?> j) {
    final raw = j['days'];
    if (raw is! List || raw.length != 7) return null;
    final days = [
      for (final d in raw)
        WeekDayState.parse((d as Map<String, Object?>)['state'] as String?),
    ];
    final dates = [
      for (final d in raw) (d as Map<String, Object?>)['date'] as String?,
    ];
    var today = dates.indexOf(j['today'] as String?);
    if (today < 0) today = DateTime.now().weekday % 7;
    return PerfectWeek(days, today, earns: j['earnsThisWeek'] == true);
  }
}

/// A friend's day, as counts only.
CircleMember circleMemberFromJson(Map<String, Object?> j) {
  final name = j['username'] as String? ?? '';
  final done = (j['done'] as num?)?.toInt() ?? 0;
  final scheduled = (j['scheduled'] as num?)?.toInt() ?? 0;
  return CircleMember(
    name,
    scheduled <= 0 ? 0 : (100 * done / scheduled).round(),
  );
}

/// The user's own ring, live from Today's list: done over the habits that
/// count today (skips and vacation don't).
int myPercent(TodayPlan plan) {
  final counted = [
    for (final i in plan.items)
      if (i.state == TodayState.todo ||
          i.state == TodayState.done ||
          i.state == TodayState.frozen ||
          i.state == TodayState.settled)
        i,
  ];
  if (counted.isEmpty) return 0;
  final done = counted.where((i) => i.state == TodayState.done).length;
  return (100 * done / counted.length).round();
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
  }

  /// Friends' rings; null until loaded or when the load failed.
  List<CircleMember>? friends;

  /// Null until loaded or when the load failed (the card hides).
  PerfectWeek? week;

  bool _disposed = false;

  void _onDashboard() {
    final o = _dashboard.overview;
    if (o == null || identical(o, _seenOverview)) return;
    _seenOverview = o;
    unawaited(load());
  }

  // SEAM: provisional routes from zinc's draft; replace with the final ones.
  static const _friendBase = '/api/v1.0/Friend';
  static const _protectionBase = '/api/v1.0/Protection';

  Future<void> load() async {
    final uid = userId;
    if (uid == null) return;
    final (circle, wk) = await (
      _api.get<List<CircleMember>>(
        '$_friendBase/$uid/today',
        (j) => [
          for (final e in (j as List))
            if ((e as Map<String, Object?>)['self'] != true &&
                e['userId'] != uid)
              circleMemberFromJson(e),
        ],
      ),
      _api.get<PerfectWeek?>(
        '$_protectionBase/$uid/perfect-week',
        (j) => PerfectWeek.fromJson(j as Map<String, Object?>),
      ),
    ).wait;
    if (_disposed) return;
    if (circle case Ok(:final value)) friends = value;
    if (wk case Ok(:final value)) week = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _dashboard.removeListener(_onDashboard);
    super.dispose();
  }
}
