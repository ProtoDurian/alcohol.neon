import '../core/problem.dart';
import '../generated/zinc/models/complete_habit_req.dart';
import '../generated/zinc/models/habit_execution_res.dart';
import '../generated/zinc/models/skip_habit_req.dart';
import '../networking/api_client.dart';

/// zinc `/Habit/{userId}` execution endpoints — completing, skipping, and
/// listing a user's habit executions. All authenticated (paths under
/// `/{userId}/`).
class ExecutionRepository {
  final ApiClient _api;
  ExecutionRepository(this._api);

  static const _base = '/api/v1.0/Habit';

  /// Marks a habit version complete for the user
  /// (`POST /Habit/{userId}/{habitVersionId}/executions`). A day another proof
  /// already completed is 200 too, with `settledBy` naming that proof (zinc
  /// 1.72+). 404 when no day is open: see [isNoOpenDay].
  Future<Result<HabitExecutionRes>> complete(
    String userId,
    String habitVersionId, {
    CompleteHabitReq? req,
  }) {
    return _api.post(
      '$_base/$userId/$habitVersionId/executions',
      req?.toJson(),
      (j) => HabitExecutionRes.fromJson(j as Map<String, Object?>),
    );
  }

  /// Skips a habit version for the user
  /// (`POST /Habit/{userId}/{habitVersionId}/executions/skip`). 404 when no day
  /// is open, a repeat skip included: see [isNoOpenDay].
  Future<Result<HabitExecutionRes>> skip(
    String userId,
    String habitVersionId, {
    SkipHabitReq? req,
  }) {
    return _api.post(
      '$_base/$userId/$habitVersionId/executions/skip',
      req?.toJson(),
      (j) => HabitExecutionRes.fromJson(j as Map<String, Object?>),
    );
  }

  /// Takes back today's check-in made by a tap in the app
  /// (`DELETE /Habit/{userId}/{habitVersionId}/executions`). Taking back a day
  /// that is already open succeeds too. 409 `completion_not_undoable` when the
  /// day wasn't tapped done; 409 `habit_day_locked` once it has settled.
  Future<Result<void>> undoComplete(String userId, String habitVersionId) {
    return _api.delete('$_base/$userId/$habitVersionId/executions');
  }

  /// Lists the user's executions (`GET /Habit/{userId}/executions`), optionally
  /// filtered by [date] (`yyyy-MM-dd`) and paged via [limit]/[skip].
  Future<Result<List<HabitExecutionRes>>> onDate(
    String userId, {
    String? date,
    int? limit,
    int? skip,
  }) {
    return _api.get(
      '$_base/$userId/executions',
      (j) => (j as List<dynamic>)
          .map((e) => HabitExecutionRes.fromJson(e as Map<String, Object?>))
          .toList(),
      query: {'Date': date, 'Limit': limit, 'Skip': skip},
    );
  }
}

/// zinc found no open day to complete or skip: the day settled meanwhile, so
/// reload to show how. zinc 1.72+ says `habit_day_not_open`; older zinc said
/// `entity_not_found` for it (and for a habit that's gone or paused, which a
/// reload shows too). Any other 404, such as a wrong route, is a real error.
bool isNoOpenDay(Problem p) =>
    p.status == 404 &&
    (p.type.contains('habit_day_not_open') ||
        p.type.contains('entity_not_found'));

/// The proof that completed a day ("run", ...) when it wasn't a tap in the
/// app; null for a tap or an older zinc. An open set: don't switch on it.
String? settledByOtherProof(HabitExecutionRes r) => switch (r.settledBy) {
  null || 'manual' => null,
  final by => by,
};
