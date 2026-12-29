import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../config/app_config.dart';
import '../../core/date_format.dart';
import '../../core/launch_timeline.dart';
import '../../core/problem.dart';
import '../../data/execution_repository.dart';
import '../../data/habit_repository.dart';
import '../../generated/zinc/models/habit_overview_habit_res.dart';
import '../../generated/zinc/models/habit_overview_response.dart';
import '../../services/live_activity_service.dart';
import '../../services/notification_service.dart';
import '../../services/widget_service.dart';
import '../../session/session_controller.dart';
import 'today_plan.dart';

enum DashboardPhase { loading, ready, error }

/// Drives the daily-loop dashboard: loads `GET /Habit/{userId}/overview` and runs
/// complete/skip. Actions show a per-habit busy state, then reconcile by refetching
/// the overview (so streaks, debt and the skip budget reflect the server).
class DashboardController extends ChangeNotifier {
  final String? userId;
  final HabitRepository _habits;
  final ExecutionRepository _executions;
  final SessionController _session;
  final int _generation;
  bool _disposed = false;

  bool get _current =>
      !_disposed &&
      _session.generation == _generation &&
      _session.userId == userId;

  DashboardController(SessionController session)
    : userId = session.userId,
      _habits = session.habits,
      _executions = session.executions,
      _session = session,
      _generation = session.generation {
    // Last launch's Today (same day): shown until the fresh overview lands.
    final stale = session.cachedOverviewStale;
    final cached = session.takeCachedOverview();
    if (cached != null) {
      _overview = cached;
      _phase = DashboardPhase.ready;
      fromCache = true;
      this.stale = stale;
    }
  }

  /// Whether [overview] is still the saved one from the last launch.
  bool fromCache = false;

  /// Whether [overview] is a saved Today from an earlier day: shown dimmed,
  /// with actions off, until the fresh overview lands.
  bool stale = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  /// Push the freshly-loaded schedule to the iOS widget, and cache the auth context
  /// (zinc base URL + a current access token + user id) into the shared App Group so
  /// the widget's "Complete" button can POST the completion directly. Best-effort.
  Future<void> _pushToWidget(TodayPlan plan) async {
    final String? token;
    try {
      token = await _session.auth.zincAccessToken();
    } catch (_) {
      return; // Best-effort: the next load pushes again.
    }
    if (!_current) return;
    await _session.syncDevice(_generation, () async {
      if (!_current) return;
      await WidgetService.instance.sync(plan);
      // Today's quest card writes the quest widget; with no quest, clear it.
      if (!plan.items.any((i) => i.habit.challengeId != null)) {
        await WidgetService.instance.syncQuest(null);
      }
      if (!_current) return;
      await WidgetService.instance.cacheAuth(
        baseUrl: AppConfig.current.zincBaseUrl.toString(),
        token: token,
        userId: userId,
      );
    });
  }

  DashboardPhase _phase = DashboardPhase.loading;
  Problem? _error;
  Problem? _actionError;
  Problem? _refreshError;
  HabitOverviewResponse? _overview;
  DateTime _loadedAt = DateTime.now();
  int _loadRequest = 0;
  final Set<String> _busy = {}; // habit ids with an in-flight action
  final Map<String, (String?, String)> _settled = {};

  String? _actionDoing;
  String? _actionName;
  Future<void> Function()? _actionRetry;
  ({Problem problem, String doing})? _toast;

  DashboardPhase get phase => _phase;
  Problem? get error => _error;

  /// Surfaces a transient failure from complete/skip/undo (shown as a card
  /// in the page, then cleared).
  Problem? get actionError => _actionError;
  Problem? get refreshError => _refreshError;

  /// What [actionError] was doing, for its card: "tick Run".
  String? get actionDoing => _actionDoing;

  /// The habit [actionError] was about, for "Run is already ticked".
  String? get actionName => _actionName;

  /// Tries the failed action again; null when it can't be.
  Future<void> Function()? get actionRetry => _actionRetry;

  /// A failure with nothing to fix in the page (a reorder that didn't save,
  /// an undo zinc refused): the Today screen shows it once as a toast.
  ({Problem problem, String doing})? takeToast() {
    final t = _toast;
    _toast = null;
    return t;
  }

  void _fail(
    Problem problem, {
    required String doing,
    String? name,
    Future<void> Function()? retry,
  }) {
    _actionError = problem;
    _actionDoing = doing;
    _actionName = name;
    _actionRetry = retry;
  }

  /// Acknowledged POSTs remain settled until an overview reconciles them.
  String? todayStatus(HabitOverviewHabitRes habit) {
    final saved = _settled[habit.id];
    return saved != null && saved.$1 == habit.status.today
        ? saved.$2
        : habit.status.todayStatus;
  }

  HabitOverviewResponse? get overview => _overview;
  List<HabitOverviewHabitRes> get habits => _overview?.habits ?? const [];

  /// Today's habits grouped for the Today layouts, with each open habit's
  /// deadline taken from when the overview was loaded.
  TodayPlan get plan => buildTodayPlan(
    habits,
    todayStatus: todayStatus,
    loadedAt: _loadedAt,
    order: _shownOrder,
  );

  /// Rows can be dragged into a new order only on a zinc that keeps one
  /// (`sortOrder` on every habit); older zinc has no order route.
  bool get canReorder =>
      habits.isNotEmpty &&
      habits.every((h) => h.id != null && h.sortOrder != null);

  // A reorder the server hasn't confirmed yet, as the full list of habit ids.
  // Kept until a load that started after the save lands.
  List<String>? _shownOrder;
  List<String>? _waitingOrder; // the newest drop while a PUT is in flight
  bool _savingOrder = false;
  int _orderSavedBeforeLoad = 0;

  /// Moves a section's habits into the order [sectionIds] (that section's
  /// habit ids, in their new order). The section's habits trade the places
  /// they already hold in the full order and no other habit moves; the full
  /// order is saved, one PUT at a time, and shown before it is saved.
  void reorder(List<String> sectionIds) {
    if (!_current || userId == null || !canReorder) return;
    final base =
        _shownOrder ??
        [
          for (final h in [...habits]..sort(userOrder(habits))) h.id!,
        ];
    final moving = sectionIds.toSet();
    final slots = sectionIds.iterator;
    final full = [
      for (final id in base)
        if (moving.contains(id) && slots.moveNext()) slots.current else id,
    ];
    if (listEquals(full, base)) return;
    _shownOrder = full;
    notifyListeners();
    if (_savingOrder) {
      _waitingOrder = full;
    } else {
      unawaited(_saveOrder(full));
    }
  }

  Future<void> _saveOrder(List<String> order) async {
    _savingOrder = true;
    final res = await _habits.reorder(userId!, order);
    if (!_current) return;
    _savingOrder = false;
    switch (res) {
      case Ok():
        final waiting = _waitingOrder;
        _waitingOrder = null;
        if (waiting != null) return _saveOrder(waiting);
        _orderSavedBeforeLoad = _loadRequest;
        await load(quiet: true); // saves the cache, syncs widgets and reminders
      case Err(:final problem):
        _shownOrder = null;
        _waitingOrder = null;
        _toast = (problem: problem, doing: 'save the new order');
        notifyListeners();
        // A 400 means our list was stale (say, a habit deleted elsewhere).
        if (problem.status == 400) await load(quiet: true);
    }
  }

  /// The user's today: the server's habit-local date, else the phone's.
  DateTime get today {
    for (final h in habits) {
      final d = tryParseStandardDate(h.status.today);
      if (d != null) return d;
    }
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  String? get totalDebt => _overview?.totalDebt;

  int get skipsLeft {
    final o = _overview;
    if (o == null) return 0;
    final left = o.totalSkip - o.usedSkip;
    return left < 0 ? 0 : left;
  }

  /// The monthly skip allowance from the overview (denominator for the buffers
  /// strip). 0 until the overview loads.
  int get totalSkip => _overview?.totalSkip ?? 0;

  /// Whether today's completion can be taken back. zinc's overview says so
  /// (`canUndo`): only a check-in tapped in the app, on a habit without an NFC
  /// tag, before the day settles. An older zinc sends nothing: no undo.
  bool canUndo(HabitOverviewHabitRes habit) {
    if (stale || habit.canUndo != true) return false;
    return todayStatus(habit) == 'succeeded';
  }

  /// The habit to offer Undo for right after the user completed it; cleared
  /// by the Today screen after 5 seconds.
  String? undoOffer;

  /// Set with [undoOffer] when another proof had already completed the day
  /// (zinc's `settledBy`, such as Strava): the bar says so, with no Undo.
  String? undoOfferBy;

  void clearUndoOffer() {
    if (undoOffer == null) return;
    undoOffer = null;
    undoOfferBy = null;
    notifyListeners();
  }

  /// Takes back today's manual check-in, then reloads.
  Future<void> undo(HabitOverviewHabitRes habit) async {
    final uid = userId;
    final versionId = habit.version.id;
    final habitId = habit.id;
    if (!_current || uid == null || versionId == null || habitId == null) {
      return;
    }
    if (!canUndo(habit) || _busy.contains(habitId)) return;
    _busy.add(habitId);
    undoOffer = null;
    undoOfferBy = null;
    _actionError = null;
    notifyListeners();
    final res = await _executions.undoComplete(uid, versionId);
    if (!_current) return;
    _busy.remove(habitId);
    final name = habit.name ?? 'this habit';
    switch (res) {
      case Ok():
        _settled[habitId] = (habit.status.today, 'not_applicable');
        notifyListeners();
        await load(quiet: true);
      // The day can't be taken back after all (zinc's view changed since the
      // overview loaded): say why (habit_day_locked, completion_not_undoable)
      // and show what zinc has now.
      case Err(:final problem) when problem.status == 409:
        _toast = (problem: problem, doing: 'undo $name');
        notifyListeners();
        await load(quiet: true);
      case Err(:final problem):
        // No answer, or our side broke: it may have worked. Reload first.
        if (_mayHaveWorked(problem)) {
          await load(quiet: true);
          if (!_current) return;
          final now = habits.where((h) => h.id == habitId).firstOrNull;
          if (now == null || todayStatus(now) != 'succeeded') return;
        }
        _fail(
          problem,
          doing: 'undo $name',
          name: habit.name,
          retry: () async {
            final now = habits.where((h) => h.id == habitId).firstOrNull;
            if (now != null) await undo(now);
          },
        );
        notifyListeners();
    }
  }

  /// The request got no answer, or zinc broke: it may have been saved.
  static bool _mayHaveWorked(Problem p) => p.noAnswer || p.status >= 500;

  bool isBusy(HabitOverviewHabitRes habit) =>
      habit.id != null && _busy.contains(habit.id);

  void clearActionError() {
    _actionError = null;
    _actionDoing = null;
    _actionName = null;
    _actionRetry = null;
    notifyListeners();
  }

  /// Full load — flips to the loading state (initial open / pull-to-refresh / retry).
  Future<void> load({bool quiet = false}) async {
    if (!_current) return;
    final uid = userId;
    if (uid == null) {
      _error = Problem.local('Not signed in', status: 401, type: 'neon:auth');
      _phase = DashboardPhase.error;
      notifyListeners();
      return;
    }
    if (!quiet) _phase = DashboardPhase.loading;
    _error = null;
    notifyListeners();

    final request = ++_loadRequest;
    final res =
        await (_session.takeOverviewPrefetch() ?? _habits.overview(uid));
    if (!_current || request != _loadRequest) return;
    switch (res) {
      case Ok(:final value):
        _overview = value;
        // A load from after the last save carries the saved order.
        if (!_savingOrder &&
            _waitingOrder == null &&
            request > _orderSavedBeforeLoad) {
          _shownOrder = null;
        }
        stale = false;
        fromCache = false;
        _loadedAt = DateTime.now();
        unawaited(_session.cache.saveOverview(uid, value));
        LaunchTimeline.mark('today-refreshed');
        _settled.clear();
        _refreshError = null;
        _phase = DashboardPhase.ready;
        unawaited(_syncReminders());
        // Push today's schedule + auth context to the iOS home-screen widget.
        unawaited(_pushToWidget(plan));
        unawaited(_syncLiveActivity());
      case Err(:final problem):
        if (_overview != null) {
          _refreshError = problem;
          _phase = DashboardPhase.ready;
        } else {
          _error = problem;
          _phase = DashboardPhase.error;
        }
    }
    notifyListeners();
  }

  /// Reschedule local habit reminders from the freshly loaded overview — only
  /// for checks still open today (acknowledged complete/skips included via
  /// [todayStatus]). Prompts for permission once (iOS). Best-effort — failures
  /// don't affect the dashboard.
  Future<void> _syncReminders() async {
    await _session.syncDevice(_generation, () async {
      if (!_current) return;
      await NotificationService.instance.syncHabits(
        habits,
        isCurrent: () => _current,
        todayStatus: todayStatus,
      );
    });
  }

  /// Show the next open habit as a Live Activity (iOS), or end it when none is
  /// left. Best-effort, like the widget push.
  Future<void> _syncLiveActivity() async {
    final plan = this.plan;
    await _session.syncDevice(_generation, () async {
      if (!_current) return;
      await LiveActivityService.instance.show(plan);
    });
  }

  Future<void> complete(HabitOverviewHabitRes habit) =>
      _act(habit, skip: false);
  Future<void> skip(HabitOverviewHabitRes habit) => _act(habit, skip: true);

  Future<void> _act(HabitOverviewHabitRes habit, {required bool skip}) async {
    final uid = userId;
    final versionId = habit.version.id;
    final habitId = habit.id;
    if (!_current || uid == null || versionId == null || habitId == null) {
      return;
    }
    if (stale) return; // yesterday's list: wait for today's
    if (_busy.contains(habitId)) return;
    // Settled already, unless the user just took it back.
    if (_settled[habitId] case (_, final s) when s != 'not_applicable') return;
    if (skip && skipsLeft <= 0) return;

    _busy.add(habitId);
    _actionError = null;
    notifyListeners();
    final doing = '${skip ? 'skip' : 'tick'} ${habit.name ?? 'this habit'}';
    Future<void> retry() async {
      final now = habits.where((h) => h.id == habitId).firstOrNull;
      if (now != null) await _act(now, skip: skip);
    }

    final res = skip
        ? await _executions.skip(uid, versionId)
        : await _executions.complete(uid, versionId);
    if (!_current) return;
    switch (res) {
      case Ok(:final value):
        _settled[habitId] = (habit.status.today, skip ? 'skip' : 'succeeded');
        _busy.remove(habitId);
        notifyListeners();
        await load(quiet: true); // reconcile streaks / debt / skip budget
        // Another proof had already done the day: say which, without Undo.
        // Else offer Undo when the reloaded overview says this check-in can
        // be taken back.
        final by = skip ? null : settledByOtherProof(value);
        if (by != null && _current) {
          undoOffer = habitId;
          undoOfferBy = proofLabel(habit) ?? '';
        } else if (!skip &&
            _current &&
            habits.any((h) => h.id == habitId && canUndo(h))) {
          undoOffer = habitId;
          undoOfferBy = null;
        }
        // A successful reload re-plans reminders itself; if it failed, re-plan
        // from the acknowledged action so today's reminder still goes away.
        if (_current && _refreshError != null) unawaited(_syncReminders());
      // zinc has no open day to settle: it settled while this list was
      // stale. Show what zinc has now, and say something only if it still
      // looks open: then zinc is busy settling it ("Couldn't tick Run", the
      // busy scenario), with the 404's trace for support.
      case Err(:final problem) when isNoOpenDay(problem):
        _busy.remove(habitId);
        await load(quiet: true);
        if (!_current) return;
        final now = habits.where((h) => h.id == habitId).firstOrNull;
        if (now != null &&
            todayStateOf(now, todayStatus(now)) == TodayState.todo) {
          _fail(
            Problem(
              type: 'neon:busy',
              title: 'Can’t tick this one right now. Try again soon.',
              status: problem.status,
              data: problem.data,
              traceId: problem.traceId,
              request: problem.request,
              at: problem.at,
            ),
            doing: doing,
            name: habit.name,
            retry: retry,
          );
        }
      case Err(:final problem):
        // No answer, or our side broke: it may have worked. Reload first,
        // and say nothing if it did.
        if (_mayHaveWorked(problem)) {
          _busy.remove(habitId);
          await load(quiet: true);
          if (!_current) return;
          final now = habits.where((h) => h.id == habitId).firstOrNull;
          if (now != null &&
              todayStateOf(now, todayStatus(now)) != TodayState.todo) {
            notifyListeners();
            return;
          }
        }
        _fail(problem, doing: doing, name: habit.name, retry: retry);
    }
    if (!_current) return;
    _busy.remove(habitId);
    notifyListeners();
  }
}
