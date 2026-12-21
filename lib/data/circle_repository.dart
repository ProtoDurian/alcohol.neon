import '../core/problem.dart';
import '../networking/api_client.dart';
import 'challenge_repository.dart';

// Hand-rolled models for zinc's friend quest endpoints (Circle, Challenge,
// Device), following the friend quests API contract. Fold into the generated
// models on the next `swagger_parser` regeneration.

typedef Json = Map<String, Object?>;

List<T> listOf<T>(Object? raw, T Function(Json) f) => [
  for (final e in (raw as List<dynamic>? ?? const [])) f(e as Json),
];

/// zinc dates: `yyyy-MM-dd` from the contract; `dd-MM-yyyy` is zinc's older
/// standard format, accepted too.
DateTime? parseDay(Object? raw) {
  if (raw is! String || raw.isEmpty) return null;
  final p = raw.split('-');
  if (p.length != 3) return null;
  final a = int.tryParse(p[0]), b = int.tryParse(p[1]), c = int.tryParse(p[2]);
  if (a == null || b == null || c == null) return null;
  return p[0].length == 4 ? DateTime(a, b, c) : DateTime(c, b, a);
}

String formatDay(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

DateTime? parseInstant(Object? raw) =>
    raw is String ? DateTime.tryParse(raw)?.toLocal() : null;

/// Someone by username; never an email.
class UserRef {
  final String userId;
  final String username;
  const UserRef(this.userId, this.username);

  factory UserRef.fromJson(Json j) =>
      UserRef(j['userId'] as String? ?? '', j['username'] as String? ?? '');

  Json toJson() => {'userId': userId, 'username': username};

  @override
  bool operator ==(Object other) => other is UserRef && other.userId == userId;
  @override
  int get hashCode => userId.hashCode;
}

/// Today's count for a challenge I take part in: "3 of 4 done".
class ChallengeCount {
  final DateTime? date;
  final int done;
  final int taking;
  const ChallengeCount(this.date, this.done, this.taking);

  factory ChallengeCount.fromJson(Json j) => ChallengeCount(
    parseDay(j['date']),
    (j['done'] as num?)?.toInt() ?? 0,
    (j['taking'] as num?)?.toInt() ?? 0,
  );
}

/// A challenge on a circle card in the Friends list.
class CircleChallengeRes {
  final String id;
  final String task;
  final String status;
  final ChallengeCount? today;
  const CircleChallengeRes({
    required this.id,
    required this.task,
    required this.status,
    this.today,
  });

  factory CircleChallengeRes.fromJson(Json j) => CircleChallengeRes(
    id: j['id'] as String,
    task: j['task'] as String? ?? '',
    status: j['status'] as String? ?? 'active',
    today: j['today'] == null
        ? null
        : ChallengeCount.fromJson(j['today'] as Json),
  );
}

class CircleCardRes {
  final String id;
  final String name;
  final UserRef owner;
  final int memberCount;
  final bool isOwner;
  final List<UserRef> members;
  final List<CircleChallengeRes> challenges;
  const CircleCardRes({
    required this.id,
    required this.name,
    required this.owner,
    required this.memberCount,
    required this.isOwner,
    this.members = const [],
    required this.challenges,
  });

  factory CircleCardRes.fromJson(Json j) => CircleCardRes(
    id: j['id'] as String,
    name: j['name'] as String? ?? '',
    owner: UserRef.fromJson(j['owner'] as Json? ?? const {}),
    memberCount: (j['memberCount'] as num?)?.toInt() ?? 1,
    isOwner: j['isOwner'] as bool? ?? false,
    members: listOf(j['members'], UserRef.fromJson),
    challenges: listOf(j['challenges'], CircleChallengeRes.fromJson),
  );
}

/// A pending circle invite to me, shown first under Circles.
class CircleInviteRes {
  final String id;
  final String circleId;
  final String circleName;
  final UserRef inviter;
  final String? challengeId;
  final String? task;
  final DateTime? expiresAt;
  const CircleInviteRes({
    required this.id,
    required this.circleId,
    required this.circleName,
    required this.inviter,
    this.challengeId,
    this.task,
    this.expiresAt,
  });

  factory CircleInviteRes.fromJson(Json j) {
    final circle = j['circle'] as Json?;
    return CircleInviteRes(
      id: j['id'] as String? ?? j['inviteId'] as String,
      circleId: circle?['id'] as String? ?? j['circleId'] as String? ?? '',
      circleName:
          circle?['name'] as String? ?? j['circleName'] as String? ?? '',
      inviter: UserRef.fromJson(j['inviter'] as Json? ?? const {}),
      challengeId:
          (j['challenge'] as Json?)?['id'] as String? ??
          j['challengeId'] as String?,
      task:
          (j['challenge'] as Json?)?['task'] as String? ?? j['task'] as String?,
      expiresAt: parseInstant(j['expiresAt']),
    );
  }
}

class MyCirclesRes {
  final List<CircleInviteRes> invites;
  final List<CircleCardRes> circles;
  const MyCirclesRes({required this.invites, required this.circles});

  factory MyCirclesRes.fromJson(Json j) => MyCirclesRes(
    invites: listOf(j['invites'], CircleInviteRes.fromJson),
    circles: listOf(j['circles'], CircleCardRes.fromJson),
  );

  /// The circle card of the challenge with [challengeId], for Today's row.
  (CircleCardRes, CircleChallengeRes)? challenge(String challengeId) {
    for (final c in circles) {
      for (final ch in c.challenges) {
        if (ch.id == challengeId) return (c, ch);
      }
    }
    return null;
  }
}

class CircleMemberRes {
  final UserRef user;
  final String role;
  final DateTime? joinedAt;
  const CircleMemberRes(this.user, this.role, this.joinedAt);

  bool get isOwner => role == 'owner';

  factory CircleMemberRes.fromJson(Json j) => CircleMemberRes(
    UserRef.fromJson(j['user'] as Json),
    j['role'] as String? ?? 'member',
    parseInstant(j['joinedAt']),
  );
}

class PendingInviteRes {
  final String id;
  final UserRef invitee;
  final String? challengeId;
  final DateTime? expiresAt;
  const PendingInviteRes(
    this.id,
    this.invitee,
    this.challengeId,
    this.expiresAt,
  );

  factory PendingInviteRes.fromJson(Json j) => PendingInviteRes(
    j['id'] as String,
    UserRef.fromJson(j['invitee'] as Json),
    j['challengeId'] as String?,
    parseInstant(j['expiresAt']),
  );
}

/// A challenge row on the circle page.
class ChallengeSummaryRes {
  final String id;
  final String task;
  final String status;
  final DateTime? startDate;
  final DateTime? endDate;
  final int joinedCount;
  final bool isParticipant;
  final int? together;
  final int? scheduledDays;
  final ChallengeCount? today;
  const ChallengeSummaryRes({
    required this.id,
    required this.task,
    required this.status,
    this.startDate,
    this.endDate,
    this.joinedCount = 0,
    this.isParticipant = false,
    this.together,
    this.scheduledDays,
    this.today,
  });

  factory ChallengeSummaryRes.fromJson(Json j) => ChallengeSummaryRes(
    id: j['id'] as String,
    task: j['task'] as String? ?? '',
    status: j['status'] as String? ?? 'upcoming',
    startDate: parseDay(j['startDate']),
    endDate: parseDay(j['endDate']),
    joinedCount: (j['joinedCount'] as num?)?.toInt() ?? 0,
    isParticipant: j['isParticipant'] as bool? ?? false,
    together: (j['together'] as num?)?.toInt(),
    scheduledDays: (j['scheduledDays'] as num?)?.toInt(),
    today: j['today'] == null
        ? null
        : ChallengeCount.fromJson(j['today'] as Json),
  );
}

class CircleRes {
  final String id;
  final String name;
  final UserRef owner;
  final bool isOwner;
  final List<CircleMemberRes> members;
  final List<PendingInviteRes> pendingInvites;
  final List<ChallengeSummaryRes> upcoming;
  final List<ChallengeSummaryRes> active;
  final List<ChallengeSummaryRes> past;
  const CircleRes({
    required this.id,
    required this.name,
    required this.owner,
    required this.isOwner,
    required this.members,
    required this.pendingInvites,
    required this.upcoming,
    required this.active,
    required this.past,
  });

  factory CircleRes.fromJson(Json j) {
    final ch = j['challenges'] as Json? ?? const {};
    return CircleRes(
      id: j['id'] as String,
      name: j['name'] as String? ?? '',
      owner: UserRef.fromJson(j['owner'] as Json? ?? const {}),
      isOwner: j['isOwner'] as bool? ?? false,
      members: listOf(j['members'], CircleMemberRes.fromJson),
      pendingInvites: listOf(j['pendingInvites'], PendingInviteRes.fromJson),
      upcoming: listOf(ch['upcoming'], ChallengeSummaryRes.fromJson),
      active: listOf(ch['active'], ChallengeSummaryRes.fromJson),
      past: listOf(ch['past'], ChallengeSummaryRes.fromJson),
    );
  }
}

/// The owner's link: `https://…/c/{code}`, live for 7 days.
class CircleLinkRes {
  final String code;
  final String url;
  final String? challengeId;
  final DateTime? expiresAt;
  const CircleLinkRes(this.code, this.url, this.challengeId, this.expiresAt);

  factory CircleLinkRes.fromJson(Json j) => CircleLinkRes(
    j['code'] as String,
    j['url'] as String? ?? '',
    j['challengeId'] as String?,
    parseInstant(j['expiresAt']),
  );
}

class LeavePreviewRes {
  final List<({String id, String task})> challenges;
  final bool mustChooseOwner;
  const LeavePreviewRes(this.challenges, this.mustChooseOwner);

  factory LeavePreviewRes.fromJson(Json j) => LeavePreviewRes([
    for (final c in (j['challenges'] as List<dynamic>? ?? const []))
      (id: (c as Json)['id'] as String, task: c['task'] as String? ?? ''),
  ], j['mustChooseOwner'] as bool? ?? false);
}

/// Challenge slots: Free 2, Pro 10, Ultimate 50, separate from personal
/// habits.
class SlotsRes {
  final String tier;
  final int used;
  final int limit;
  final DateTime? nextOpensOn;
  final int? personalUsed;
  final int? personalLimit;
  const SlotsRes({
    required this.tier,
    required this.used,
    required this.limit,
    this.nextOpensOn,
    this.personalUsed,
    this.personalLimit,
  });

  bool get full => used >= limit;

  factory SlotsRes.fromJson(Json j) {
    final personal = j['personal'] as Json?;
    return SlotsRes(
      tier: j['tier'] as String? ?? 'free',
      used: (j['used'] as num?)?.toInt() ?? 0,
      limit: (j['limit'] as num?)?.toInt() ?? 2,
      nextOpensOn: parseDay(j['nextOpensOn']),
      personalUsed: (personal?['used'] as num?)?.toInt(),
      personalLimit: (personal?['limit'] as num?)?.toInt(),
    );
  }
}

/// Everything the join screen shows, from an invite or an owner link.
class JoinPreviewRes {
  final String? inviteId;
  final String? code;
  final String circleId;
  final String circleName;
  final UserRef owner;
  final List<UserRef> members;
  final int memberCount;
  final UserRef inviter;
  final bool isMember;
  final ChallengeRes? challenge;
  final SlotsRes? slots;
  const JoinPreviewRes({
    this.inviteId,
    this.code,
    required this.circleId,
    required this.circleName,
    required this.owner,
    required this.members,
    required this.memberCount,
    required this.inviter,
    required this.isMember,
    this.challenge,
    this.slots,
  });

  factory JoinPreviewRes.fromJson(Json j) {
    final c = j['circle'] as Json? ?? const {};
    return JoinPreviewRes(
      inviteId: j['inviteId'] as String?,
      code: j['code'] as String?,
      circleId: c['id'] as String? ?? '',
      circleName: c['name'] as String? ?? '',
      owner: UserRef.fromJson(c['owner'] as Json? ?? const {}),
      members: listOf(c['members'], UserRef.fromJson),
      memberCount: (c['memberCount'] as num?)?.toInt() ?? 0,
      inviter: UserRef.fromJson(j['inviter'] as Json? ?? const {}),
      isMember: j['isMember'] as bool? ?? false,
      challenge: j['challenge'] == null
          ? null
          : ChallengeRes.fromJson(j['challenge'] as Json),
      slots: j['slots'] == null ? null : SlotsRes.fromJson(j['slots'] as Json),
    );
  }
}

/// The caller's own habit settings for a challenge: same field rules as
/// zinc's CreateHabitReq. [timezone] is locked for the whole challenge.
class ChallengeHabitReq {
  final String timezone;
  final String? habitTime;
  final String? notificationTime;
  final String stake;
  final String? charityId;
  const ChallengeHabitReq({
    required this.timezone,
    this.habitTime,
    this.notificationTime,
    this.stake = '0',
    this.charityId,
  });

  Json toJson() => {
    'timezone': timezone,
    'habitTime': habitTime,
    'notificationTime': notificationTime,
    'stake': stake,
    'charityId': charityId,
  };
}

class JoinRes {
  final String circleId;
  final String? challengeId;
  final String? habitId;
  const JoinRes(this.circleId, this.challengeId, this.habitId);

  factory JoinRes.fromJson(Json? j) => JoinRes(
    j?['circleId'] as String? ?? '',
    j?['challengeId'] as String?,
    j?['habitId'] as String?,
  );
}

/// The id at the end of a zinc problem type, such as `circle_full`.
String problemId(Problem p) {
  final t = p.type.toLowerCase();
  final i = t.lastIndexOf(RegExp(r'[/#:]'));
  return i < 0 ? t : t.substring(i + 1);
}

/// zinc `/Circle` endpoints, all scoped to the signed-in user.
class CircleRepository {
  final ApiClient _api;
  CircleRepository(this._api);

  static const base = '/api/v1.0/Circle';

  /// My circles. zinc's list doesn't carry members yet, so a card without
  /// them gets them from its circle page; a failed page leaves it as is.
  Future<Result<MyCirclesRes>> mine(String userId) async {
    final res = await _api.get(
      '$base/$userId',
      (j) => MyCirclesRes.fromJson(j as Json),
    );
    if (res case Ok(:final value)) {
      final cards = await Future.wait([
        for (final c in value.circles)
          c.members.isNotEmpty
              ? Future.value(c)
              : get(userId, c.id).then(
                  (page) => switch (page) {
                    Ok(value: final p) => CircleCardRes(
                      id: c.id,
                      name: c.name,
                      owner: c.owner,
                      memberCount: c.memberCount,
                      isOwner: c.isOwner,
                      members: [for (final m in p.members) m.user],
                      challenges: c.challenges,
                    ),
                    Err() => c,
                  },
                ),
      ]);
      return Ok(MyCirclesRes(invites: value.invites, circles: cards));
    }
    return res;
  }

  Future<Result<CircleRes>> create(
    String userId,
    String name,
    List<String> inviteUserIds,
  ) => _api.post('$base/$userId', {
    'name': name,
    'inviteUserIds': inviteUserIds,
  }, (j) => CircleRes.fromJson(j as Json));

  Future<Result<CircleRes>> get(String userId, String circleId) =>
      _api.get('$base/$userId/$circleId', (j) => CircleRes.fromJson(j as Json));

  Future<Result<CircleRes>> rename(
    String userId,
    String circleId,
    String name,
  ) => _api.put('$base/$userId/$circleId', {
    'name': name,
  }, (j) => CircleRes.fromJson(j as Json));

  Future<Result<List<PendingInviteRes>>> invite(
    String userId,
    String circleId,
    List<String> userIds, {
    String? challengeId,
  }) => _api.post('$base/$userId/$circleId/invites', {
    'userIds': userIds,
    'challengeId': challengeId,
  }, (j) => listOf((j as Json)['invites'], PendingInviteRes.fromJson));

  Future<Result<void>> cancelInvite(
    String userId,
    String circleId,
    String inviteId,
  ) => _api.delete('$base/$userId/$circleId/invites/$inviteId');

  Future<Result<CircleLinkRes>> link(
    String userId,
    String circleId, {
    String? challengeId,
  }) => _api.get(
    '$base/$userId/$circleId/link',
    (j) => CircleLinkRes.fromJson(j as Json),
    query: {'challengeId': challengeId},
  );

  Future<Result<CircleLinkRes>> resetLink(String userId, String circleId) =>
      _api.post(
        '$base/$userId/$circleId/link/reset',
        null,
        (j) => CircleLinkRes.fromJson(j as Json),
      );

  Future<Result<void>> removeMember(
    String userId,
    String circleId,
    String memberUserId,
  ) => _api.delete('$base/$userId/$circleId/members/$memberUserId');

  Future<Result<LeavePreviewRes>> leavePreview(
    String userId,
    String circleId,
  ) => _api.get(
    '$base/$userId/$circleId/leave-preview',
    (j) => LeavePreviewRes.fromJson(j as Json),
  );

  Future<Result<void>> leave(
    String userId,
    String circleId, {
    String? newOwnerUserId,
  }) => _api.post('$base/$userId/$circleId/leave', {
    'newOwnerUserId': newOwnerUserId,
  }, (_) {});

  Future<Result<void>> transfer(String userId, String circleId, String to) =>
      _api.post('$base/$userId/$circleId/owner', {'userId': to}, (_) {});

  Future<Result<JoinPreviewRes>> previewInvite(
    String userId,
    String inviteId,
  ) => _api.get(
    '$base/$userId/invites/$inviteId',
    (j) => JoinPreviewRes.fromJson(j as Json),
  );

  Future<Result<JoinPreviewRes>> previewLink(String userId, String code) =>
      _api.get(
        '$base/$userId/link/${Uri.encodeComponent(code)}',
        (j) => JoinPreviewRes.fromJson(j as Json),
      );

  /// Joins the circle; with [challengeId] and [habit], its challenge too, in
  /// one transaction (never the circle alone when the challenge fails).
  Future<Result<JoinRes>> join(
    String userId, {
    String? inviteId,
    String? code,
    String? challengeId,
    ChallengeHabitReq? habit,
  }) => _api.post('$base/$userId/join', {
    'inviteId': inviteId,
    'code': code,
    'challenge': challengeId == null || habit == null
        ? null
        : {'challengeId': challengeId, 'habit': habit.toJson()},
  }, (j) => JoinRes.fromJson(j as Json?));

  Future<Result<void>> decline(String userId, String inviteId) =>
      _api.post('$base/$userId/invites/$inviteId/decline', null, (_) {});
}
