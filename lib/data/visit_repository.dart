import '../core/date_format.dart';
import '../core/problem.dart';
import '../generated/zinc/models/record_visit_req.dart';
import '../generated/zinc/models/visit_streak_res.dart';
import '../networking/api_client.dart';

/// zinc's Visit endpoints: 1 visit per user and local date, and the visit
/// streak computed from them.
class VisitRepository {
  final ApiClient _api;
  VisitRepository(this._api);

  static const _base = '/api/v1.0/Visit';

  /// Records a visit on [date] (the user's local date). Safe to repeat.
  Future<Result<VisitStreakRes>> record(String userId, DateTime date) {
    return _api.post(
      '$_base/$userId',
      RecordVisitReq(date: formatStandardDate(date)).toJson(),
      (j) => VisitStreakRes.fromJson(j as Map<String, dynamic>),
    );
  }

  Future<Result<VisitStreakRes>> streak(String userId) {
    return _api.get(
      '$_base/$userId/streak',
      (j) => VisitStreakRes.fromJson(j as Map<String, dynamic>),
    );
  }
}
