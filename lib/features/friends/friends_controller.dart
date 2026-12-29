import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/problem.dart';
import '../../data/friend_repository.dart';

enum FriendsPhase { loading, ready, error }

/// State for the Friends screen: friend list, requests, search and invites.
class FriendsController extends ChangeNotifier {
  final FriendRepository _repo;
  final String _userId;

  FriendsController(this._repo, this._userId);

  FriendsPhase _phase = FriendsPhase.loading;
  Problem? _error;
  Problem? _actionError;
  String? _actionDoing;
  Future<void> Function()? _retry;
  List<FriendRes> _friends = const [];
  FriendRequestsRes _requests = const FriendRequestsRes(
    incoming: [],
    outgoing: [],
  );
  final _busy = <String>{};
  bool _disposed = false;

  String _query = '';
  bool _searching = false;
  Problem? _searchError;
  List<FriendCandidateRes> _results = const [];
  Timer? _debounce;
  int _searchSeq = 0;

  FriendInviteRes? _invite;
  bool _inviting = false;

  FriendsPhase get phase => _phase;
  Problem? get error => _error;
  Problem? get actionError => _actionError;

  /// What failed, for the card's words: "accept Sam".
  String? get actionDoing => _actionDoing;

  /// Tries the failed action again.
  Future<void> Function()? get retry => _retry;
  List<FriendRes> get friends => _friends;
  FriendRequestsRes get requests => _requests;
  bool isBusy(String userId) => _busy.contains(userId);

  String get query => _query;
  bool get searching => _searching;
  Problem? get searchError => _searchError;
  List<FriendCandidateRes> get results => _results;

  FriendInviteRes? get invite => _invite;
  bool get inviting => _inviting;

  @override
  void dispose() {
    _disposed = true;
    _debounce?.cancel();
    super.dispose();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void clearActionError() {
    _actionError = null;
    _notify();
  }

  void _fail(Problem problem, String doing, Future<void> Function() retry) {
    _actionError = problem;
    _actionDoing = doing;
    _retry = () async {
      clearActionError();
      await retry();
    };
  }

  /// [quiet]: a check after a failed action, which shows that action's
  /// error instead of its own.
  Future<void> load({bool quiet = false}) async {
    _error = null;
    if (_phase == FriendsPhase.error) _phase = FriendsPhase.loading;
    _notify();
    final friendsCall = _repo.friends(_userId);
    final requestsCall = _repo.requests(_userId);
    final friends = await friendsCall;
    final requests = await requestsCall;
    switch ((friends, requests)) {
      case (Ok(value: final f), Ok(value: final r)):
        _friends = f;
        _requests = r;
        _phase = FriendsPhase.ready;
      case (Err(:final problem), _) || (_, Err(:final problem)):
        if (_phase == FriendsPhase.loading) {
          _phase = FriendsPhase.error;
          _error = problem;
        } else if (!quiet) {
          _fail(problem, 'refresh Friends', load);
        }
    }
    _notify();
  }

  /// Debounced username-prefix search; zinc needs 2+ characters.
  void search(String q) {
    _query = q.trim();
    _debounce?.cancel();
    if (_query.length < 2) {
      _searchSeq++;
      _results = const [];
      _searching = false;
      _searchError = null;
      _notify();
      return;
    }
    _searching = true;
    _notify();
    _debounce = Timer(const Duration(milliseconds: 300), _runSearch);
  }

  Future<void> _runSearch() async {
    final seq = ++_searchSeq;
    final res = await _repo.search(_userId, _query);
    if (seq != _searchSeq) return; // a newer query won
    _searching = false;
    switch (res) {
      case Ok(:final value):
        _results = value;
        _searchError = null;
      case Err(:final problem):
        _searchError = problem;
    }
    _notify();
  }

  /// Retries the search after it failed.
  Future<void> retrySearch() async {
    if (_query.length < 2) return;
    _searching = true;
    _searchError = null;
    _notify();
    await _runSearch();
  }

  /// Runs one action for [userId], then reloads lists and the search. When
  /// it fails it may still have worked: reload first, and keep the error
  /// only when [worked] says the lists don't show it done.
  Future<bool> _act(
    String userId,
    Future<Result<Object?>> Function() call, {
    required String doing,
    required bool Function() worked,
    required Future<bool> Function() again,
  }) async {
    _busy.add(userId);
    _actionError = null;
    _notify();
    final res = await call();
    if (res case Err(:final problem) when !isRequestResolved(problem)) {
      await load(quiet: true);
      _busy.remove(userId);
      if (!worked()) {
        _fail(problem, doing, again);
        _notify();
        return false;
      }
      _notify();
    } else {
      _busy.remove(userId);
      await load();
    }
    if (_query.length >= 2) await _runSearch();
    return true;
  }

  Future<bool> sendRequest(String userId) => _act(
    userId,
    () => _repo.sendRequest(_userId, userId),
    doing: 'send the request',
    worked: () =>
        _isFriend(userId) || _requests.outgoing.any((r) => r.userId == userId),
    again: () => sendRequest(userId),
  );

  bool _isFriend(String userId) => _friends.any((f) => f.userId == userId);

  Future<bool> accept(String userId) => _resolve(userId, FriendDecision.accept);

  Future<bool> decline(String userId) =>
      _resolve(userId, FriendDecision.decline);

  Future<bool> cancel(String userId) => _resolve(userId, FriendDecision.cancel);

  /// Answers the open request with [userId] by its ID: incoming for accept
  /// and decline, outgoing for cancel. Search results carry no ID, so this
  /// looks it up in the loaded requests, reloading once when it isn't there.
  Future<bool> _resolve(String userId, FriendDecision decision) async {
    FriendRequestRes? find() =>
        (decision == FriendDecision.cancel
                ? _requests.outgoing
                : _requests.incoming)
            .where((r) => r.userId == userId)
            .firstOrNull;
    var request = find();
    if (request == null) {
      await load();
      request = find();
      if (request == null) return false;
    }
    final requestId = request.requestId;
    final name = request.username;
    return _act(
      userId,
      () => _repo.resolve(_userId, requestId, decision),
      doing: switch (decision) {
        FriendDecision.accept => 'accept $name',
        FriendDecision.decline => 'decline $name',
        FriendDecision.cancel => 'cancel the request',
      },
      // Answered: the request is no longer open.
      worked: () => find() == null,
      again: () => _resolve(userId, decision),
    );
  }

  Future<bool> remove(String userId) {
    final friend = _friends.where((f) => f.userId == userId).firstOrNull;
    return _act(
      userId,
      () => _repo.remove(_userId, userId),
      doing: 'remove ${friend?.username ?? 'your friend'}',
      worked: () => !_isFriend(userId),
      again: () => remove(userId),
    );
  }

  Future<Result<FriendInviteRes>> createInvite() async {
    _inviting = true;
    _notify();
    final res = await _repo.createInvite(_userId);
    _inviting = false;
    if (res case Ok(:final value)) _invite = value;
    _notify();
    return res;
  }

  /// Uses someone's invite code (sends them a friend request), then reloads
  /// the lists: on a failure too, as it may have worked. Returns the
  /// relation, see [FriendRepository.acceptInvite].
  Future<Result<String>> acceptInvite(String code) async {
    final res = await _repo.acceptInvite(_userId, code);
    await load(quiet: res is Err);
    return res;
  }
}
