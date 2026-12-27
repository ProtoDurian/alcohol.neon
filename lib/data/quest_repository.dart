import '../core/problem.dart';
import '../generated/zinc/models/ask_friends_req.dart';
import '../generated/zinc/models/ask_friends_res.dart';
import '../generated/zinc/models/challenge_list_res.dart';
import '../generated/zinc/models/challenge_res.dart';
import '../generated/zinc/models/create_challenge_req.dart';
import '../generated/zinc/models/go_again_res.dart';
import '../generated/zinc/models/history_res.dart';
import '../generated/zinc/models/join_preview_res.dart';
import '../generated/zinc/models/join_req.dart';
import '../generated/zinc/models/join_res.dart';
import '../generated/zinc/models/link_res.dart';
import '../generated/zinc/models/nudge_req.dart';
import '../generated/zinc/models/nudge_res.dart';
import '../generated/zinc/models/quest_ask_res.dart';
import '../generated/zinc/models/quest_asks_res.dart';
import '../generated/zinc/models/update_challenge_req.dart';
import '../generated/zinc/models/update_me_req.dart';
import '../networking/api_client.dart';

/// zinc's `/Challenge` endpoints: friend quests. One quest is one shared
/// habit with one group streak. See the "Friend quest API" artifact.
class QuestRepository {
  final ApiClient _api;
  QuestRepository(this._api);

  static const base = '/api/v1.0/Challenge';

  ChallengeRes _quest(Object? j) =>
      ChallengeRes.fromJson(j as Map<String, Object?>);

  /// Every quest the user is in, newest first.
  Future<Result<List<ChallengeRes>>> list(String userId) => _api.get(
    '$base/$userId',
    (j) => ChallengeListRes.fromJson(j as Map<String, Object?>).quests ?? [],
  );

  Future<Result<ChallengeRes>> get(String userId, String id) =>
      _api.get('$base/$userId/$id', _quest);

  Future<Result<ChallengeRes>> create(String userId, CreateChallengeReq req) =>
      _api.post('$base/$userId', req.toJson(), _quest);

  /// Host only. Goal and length lock once the quest starts.
  Future<Result<ChallengeRes>> update(
    String userId,
    String id,
    UpdateChallengeReq req,
  ) => _api.put('$base/$userId/$id', req.toJson(), _quest);

  /// The user's own settings in a quest: mute, own goal, Strava consent.
  Future<Result<ChallengeRes>> updateMe(
    String userId,
    String id,
    UpdateMeReq req,
  ) => _api.put('$base/$userId/$id/me', req.toJson(), _quest);

  Future<Result<HistoryRes>> history(String userId, String id) => _api.get(
    '$base/$userId/$id/history',
    (j) => HistoryRes.fromJson(j as Map<String, Object?>),
  );

  /// The user's own invite link for this quest (7 days).
  Future<Result<LinkRes>> link(String userId, String id) => _api.get(
    '$base/$userId/$id/link',
    (j) => LinkRes.fromJson(j as Map<String, Object?>),
  );

  Future<Result<ChallengeRes>> letIn(String userId, String id, String asker) =>
      _api.post('$base/$userId/$id/requests/$asker/let-in', null, _quest);

  Future<Result<ChallengeRes>> notNow(String userId, String id, String asker) =>
      _api.post('$base/$userId/$id/requests/$asker/not-now', null, _quest);

  Future<Result<void>> leave(String userId, String id) =>
      _api.post('$base/$userId/$id/leave', null, (_) {});

  Future<Result<void>> cancel(String userId, String id) =>
      _api.post('$base/$userId/$id/cancel', null, (_) {});

  /// "Go again": the same friends, goal and streak, starting tomorrow.
  Future<Result<GoAgainRes>> goAgain(String userId, String id) => _api.post(
    '$base/$userId/$id/again',
    null,
    (j) => GoAgainRes.fromJson(j as Map<String, Object?>),
  );

  Future<Result<NudgeRes>> nudge(String userId, String id, String target) =>
      _api.post(
        '$base/$userId/$id/nudge',
        NudgeReq(targetUserId: target).toJson(),
        (j) => NudgeRes.fromJson(j as Map<String, Object?>),
      );

  /// What an invite link opens to, for a signed-in user.
  Future<Result<JoinPreviewRes>> preview(String userId, String code) =>
      _api.get(
        '$base/$userId/link/$code',
        (j) => JoinPreviewRes.fromJson(j as Map<String, Object?>),
      );

  Future<Result<JoinRes>> join(String userId, JoinReq req) => _api.post(
    '$base/$userId/join',
    req.toJson(),
    (j) => JoinRes.fromJson(j as Map<String, Object?>),
  );

  /// "Ask friends" on the invite sheet. Returns how many were newly asked.
  Future<Result<int>> askFriends(String userId, String id, List<String> ids) =>
      _api.post(
        '$base/$userId/$id/ask',
        AskFriendsReq(userIds: ids).toJson(),
        (j) => AskFriendsRes.fromJson(j as Map<String, Object?>).asked,
      );

  /// Friends' asks still open to me: "Mia asks you". Join with the ask's code.
  Future<Result<List<QuestAskRes>>> asks(String userId) => _api.get(
    '$base/$userId/asks',
    (j) => QuestAsksRes.fromJson(j as Map<String, Object?>).asks ?? [],
  );

  Future<Result<void>> notNowAsk(String userId, String askId) =>
      _api.post('$base/$userId/asks/$askId/not-now', null, (_) {});
}
