import 'package:flutter/foundation.dart';

import '../../core/problem.dart';
import '../../data/protection_repository.dart';
import '../../data/subscription_repository.dart';
import '../../data/vacation_repository.dart';
import '../../generated/zinc/models/plan_res.dart';
import '../../generated/zinc/models/protection_balance_res.dart';
import '../../session/session_controller.dart';
import '../vacation/vacation_controller.dart';

/// A small, self-contained loader for the live **freeze balance** shown in the
/// dashboard buffers strip (`GET /Protection/{userId}`). Kept separate from the
/// daily-loop [DashboardController] so the habit-overview refresh path stays clean
/// — this only ever fetches the protection balance.
class BuffersController extends ChangeNotifier {
  final String? userId;
  final ProtectionRepository _protections;
  final VacationRepository _vacations;
  final SubscriptionRepository _subscriptions;

  BuffersController(SessionController session)
    : userId = session.userId,
      _protections = session.protections,
      _vacations = session.vacations,
      _subscriptions = session.subscriptions;

  /// Whether a vacation is on today; null until loaded (or on failure).
  bool? vacationOn;

  bool _loading = false;
  ProtectionBalanceRes? _balance;
  Problem? _error;

  bool get loading => _loading;

  /// The latest protection balance, or null until first loaded (or on failure).
  ProtectionBalanceRes? get balance => _balance;

  Problem? get error => _error;

  /// The plans' limits, for the freeze rules' numbers. Empty until loaded.
  List<PlanRes> plans = const [];

  /// The user's tier, such as `pro`; null until loaded (or on failure).
  String? tier;

  /// How many habits the user's plan allows; null while unknown.
  int? get habitsMax => plans
      .where((p) => p.key?.toLowerCase() == tier?.toLowerCase())
      .firstOrNull
      ?.habitsMax;

  /// A balance from an earlier load, after the latest refresh failed.
  bool get stale => _balance != null && _error != null;

  /// Fetches the freeze balance. Best-effort: a failure is recorded in [error] and
  /// leaves the previous balance intact, so the buffers strip can degrade quietly
  /// rather than block the dashboard.
  Future<void> load() async {
    final uid = userId;
    if (uid == null) {
      _error = const Problem(
        type: 'neon:auth',
        title: 'Not signed in',
        status: 401,
      );
      notifyListeners();
      return;
    }
    _loading = true;
    _error = null;
    notifyListeners();

    final (res, vacations, planList, sub) = await (
      _protections.balance(uid),
      _vacations.list(uid),
      plans.isEmpty
          ? _subscriptions.plans()
          : Future<Result<List<PlanRes>>>.value(Ok(plans)),
      _subscriptions.current(uid),
    ).wait;
    if (planList case Ok(:final value)) plans = value;
    if (sub case Ok(:final value)) tier = value.tier;
    switch (res) {
      case Ok(:final value):
        _balance = value;
      case Err(:final problem):
        _error = problem;
    }
    if (vacations case Ok(:final value)) {
      vacationOn = value.any(
        (v) => vacationStatusFor(v) == VacationStatus.active,
      );
    }
    _loading = false;
    notifyListeners();
  }
}
