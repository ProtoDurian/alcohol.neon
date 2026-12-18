import '../core/problem.dart';
import '../networking/api_client.dart';

// Hand-rolled models (not `generated/zinc`): pichu's checked-in OpenAPI spec
// predates the Friend endpoints (zinc ≥ 1.39). Fold into the generated models
// on the next `swagger_parser` regeneration.

/// A search hit. [relation] is `none` | `friend` | `outgoing` (you asked them)
/// | `incoming` (they asked you).
class FriendCandidateRes {
  final String userId;
  final String username;
  final String relation;

  const FriendCandidateRes({
    required this.userId,
    required this.username,
    required this.relation,
  });

  factory FriendCandidateRes.fromJson(Map<String, Object?> json) =>
      FriendCandidateRes(
        userId: json['userId'] as String,
        username: json['username'] as String? ?? '',
        relation: json['relation'] as String? ?? 'none',
      );
}

class FriendRes {
  final String userId;
  final String username;
  final DateTime? sinceUtc;

  const FriendRes({
    required this.userId,
    required this.username,
    this.sinceUtc,
  });

  factory FriendRes.fromJson(Map<String, Object?> json) => FriendRes(
    userId: json['userId'] as String,
    username: json['username'] as String? ?? '',
    sinceUtc: DateTime.tryParse(json['sinceUtc'] as String? ?? ''),
  );
}

/// The other person on a request: the sender for incoming, the recipient for
/// outgoing. [requestId] is what Accept, Decline and Cancel act on.
class FriendRequestRes {
  final String requestId;
  final String userId;
  final String username;
  final DateTime? createdAtUtc;

  const FriendRequestRes({
    required this.requestId,
    required this.userId,
    required this.username,
    this.createdAtUtc,
  });

  factory FriendRequestRes.fromJson(Map<String, Object?> json) =>
      FriendRequestRes(
        requestId: json['requestId'] as String,
        userId: json['userId'] as String,
        username: json['username'] as String? ?? '',
        createdAtUtc: DateTime.tryParse(json['createdAtUtc'] as String? ?? ''),
      );
}

class FriendRequestsRes {
  final List<FriendRequestRes> incoming;
  final List<FriendRequestRes> outgoing;

  const FriendRequestsRes({required this.incoming, required this.outgoing});

  static List<FriendRequestRes> _list(Object? raw) => [
    for (final e in (raw as List<dynamic>? ?? const []))
      FriendRequestRes.fromJson(e as Map<String, Object?>),
  ];

  factory FriendRequestsRes.fromJson(Map<String, Object?> json) =>
      FriendRequestsRes(
        incoming: _list(json['incoming']),
        outgoing: _list(json['outgoing']),
      );
}

/// The user's permanent invite. The app builds the link:
/// `https://t.lazytax.club/f/{code}`.
class FriendInviteRes {
  final String code;

  const FriendInviteRes({required this.code});

  factory FriendInviteRes.fromJson(Map<String, Object?> json) =>
      FriendInviteRes(code: json['code'] as String);
}

enum FriendDecision { accept, decline, cancel }

/// zinc's 409 when a request is no longer pending. Reload instead of showing
/// it: the fresh lists already tell the user what happened.
bool isRequestResolved(Problem p) => p.type.contains('friend_request_resolved');

/// zinc `/Friend` endpoints, all scoped to the signed-in user.
class FriendRepository {
  final ApiClient _api;
  FriendRepository(this._api);

  static const _base = '/api/v1.0/Friend';

  /// Usernames starting with [q] (2+ characters, case-insensitive).
  Future<Result<List<FriendCandidateRes>>> search(
    String userId,
    String q, {
    int limit = 20,
  }) {
    return _api.get(
      '$_base/$userId/search',
      (j) => (j as List<dynamic>)
          .map((e) => FriendCandidateRes.fromJson(e as Map<String, Object?>))
          .toList(),
      query: {'q': q, 'limit': limit},
    );
  }

  Future<Result<List<FriendRes>>> friends(String userId) {
    return _api.get(
      '$_base/$userId',
      (j) => (j as List<dynamic>)
          .map((e) => FriendRes.fromJson(e as Map<String, Object?>))
          .toList(),
    );
  }

  Future<Result<void>> remove(String userId, String friendUserId) {
    return _api.delete('$_base/$userId/$friendUserId');
  }

  Future<Result<FriendRequestsRes>> requests(String userId) {
    return _api.get(
      '$_base/$userId/requests',
      (j) => FriendRequestsRes.fromJson(j as Map<String, Object?>),
    );
  }

  /// Sends a request; returns the new relation (`friend` when they had
  /// already asked you, which accepts theirs).
  Future<Result<String>> sendRequest(String userId, String toUserId) {
    return _api.post('$_base/$userId/requests', {
      'toUserId': toUserId,
    }, (j) => (j as Map<String, Object?>)['relation'] as String? ?? 'outgoing');
  }

  /// Accepts or declines an incoming request, or cancels an outgoing one.
  /// Fails with [isRequestResolved] when the request was already answered
  /// some other way (on another device, or the sender cancelled).
  Future<Result<void>> resolve(
    String userId,
    String requestId,
    FriendDecision decision,
  ) {
    return _api.post('$_base/$userId/requests/$requestId/resolve', {
      'decision': decision.name,
    }, (_) {});
  }

  Future<Result<FriendInviteRes>> createInvite(String userId) {
    return _api.post(
      '$_base/$userId/invites',
      null,
      (j) => FriendInviteRes.fromJson(j as Map<String, Object?>),
    );
  }

  /// 404 for an unknown or expired code, 400 for your own.
  /// Uses someone's invite: sends its owner a friend request. Returns the
  /// relation like [sendRequest]: `outgoing` (request sent) or `friend` (they
  /// had already asked you). Older zinc befriends straight away and returns a
  /// FriendRes without `relation`, which reads as `friend`.
  Future<Result<String>> acceptInvite(String userId, String code) {
    return _api.post(
      '$_base/$userId/invites/${Uri.encodeComponent(code)}/accept',
      null,
      (j) => (j as Map<String, Object?>?)?['relation'] as String? ?? 'friend',
    );
  }
}
