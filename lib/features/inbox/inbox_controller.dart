import 'package:flutter/foundation.dart';

import '../../core/problem.dart';
import '../../data/friend_repository.dart';
import '../../data/inbox_repository.dart';

enum InboxPhase { loading, ready, error }

/// How the user answered a friend request from the inbox.
enum RequestAnswer { accepted, declined }

/// State for the inbox screen: newest-first pages, mark read, and the inline
/// friend-request answers.
class InboxController extends ChangeNotifier {
  final InboxRepository _inbox;
  final FriendRepository _friends;
  final String _userId;

  static const pageSize = 20;

  InboxController(this._inbox, this._friends, this._userId);

  InboxPhase _phase = InboxPhase.loading;
  Problem? _error;
  Problem? _actionError;
  String? _actionDoing;
  Future<void> Function()? _retry;
  List<InboxNotificationRes> _items = const [];
  bool _hasMore = false;
  bool _loadingMore = false;
  final _busy = <String>{};
  final _answers = <String, RequestAnswer>{};
  bool _disposed = false;

  InboxPhase get phase => _phase;
  Problem? get error => _error;
  Problem? get actionError => _actionError;

  /// What failed, for the card's words: "accept the request".
  String? get actionDoing => _actionDoing;

  /// Tries the failed action again.
  Future<void> Function()? get retry => _retry;
  List<InboxNotificationRes> get items => _items;
  bool get hasMore => _hasMore;
  bool get loadingMore => _loadingMore;
  bool get hasUnread => _items.any((n) => !n.read);
  bool isBusy(String id) => _busy.contains(id);
  RequestAnswer? answerFor(String id) => _answers[id];

  @override
  void dispose() {
    _disposed = true;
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

  Future<void> load() async {
    _error = null;
    _notify();
    final res = await _inbox.list(_userId, limit: pageSize, skip: 0);
    switch (res) {
      case Ok(:final value):
        _items = value;
        _hasMore = value.length == pageSize;
        _phase = InboxPhase.ready;
      case Err(:final problem):
        if (_phase == InboxPhase.ready) {
          _fail(problem, 'refresh the inbox', load);
        } else {
          _phase = InboxPhase.error;
          _error = problem;
        }
    }
    _notify();
  }

  Future<void> loadMore() async {
    if (_loadingMore || !_hasMore) return;
    _loadingMore = true;
    _notify();
    final res = await _inbox.list(
      _userId,
      limit: pageSize,
      skip: _items.length,
    );
    _loadingMore = false;
    switch (res) {
      case Ok(:final value):
        final seen = {for (final n in _items) n.id};
        _items = [..._items, ...value.where((n) => !seen.contains(n.id))];
        _hasMore = value.length == pageSize;
      case Err(:final problem):
        _fail(problem, 'load more', loadMore);
    }
    _notify();
  }

  void _setRead(String id) {
    final now = DateTime.now().toUtc();
    _items = [
      for (final n in _items)
        n.id == id && !n.read
            ? InboxNotificationRes(
                id: n.id,
                kind: n.kind,
                title: n.title,
                body: n.body,
                actorUserId: n.actorUserId,
                data: n.data,
                createdAtUtc: n.createdAtUtc,
                readAtUtc: now,
              )
            : n,
    ];
  }

  Future<void> markRead(InboxNotificationRes n) async {
    if (n.read) return;
    _setRead(n.id);
    _notify();
    final res = await _inbox.markRead(_userId, n.id);
    if (res case Err(:final problem)) {
      _fail(problem, 'mark it read', () => _retryRead(n.id));
      _notify();
    }
  }

  Future<void> markAllRead() async {
    final res = await _inbox.markAllRead(_userId);
    switch (res) {
      case Ok():
        for (final n in _items) {
          _setRead(n.id);
        }
      case Err(:final problem):
        _fail(problem, 'mark all read', markAllRead);
    }
    _notify();
  }

  Future<void> _retryRead(String id) async {
    final res = await _inbox.markRead(_userId, id);
    if (res case Err(:final problem)) {
      _fail(problem, 'mark it read', () => _retryRead(id));
      _notify();
    }
  }

  /// Accepts or declines the request behind notification [n].
  Future<void> answer(
    InboxNotificationRes n,
    String requestId, {
    required bool accept,
  }) async {
    _busy.add(n.id);
    _actionError = null;
    _notify();
    final res = await _friends.resolve(
      _userId,
      requestId,
      accept ? FriendDecision.accept : FriendDecision.decline,
    );
    if (res case Err(
      :final problem,
    ) when problem.noAnswer || problem.status >= 500) {
      // It may have worked: when the request is no longer open, show that
      // like an answer given elsewhere, with no error.
      final open = await _friends.requests(_userId);
      if (open case Ok(
        :final value,
      ) when !value.incoming.any((r) => r.requestId == requestId)) {
        _busy.remove(n.id);
        await load();
        return;
      }
    }
    _busy.remove(n.id);
    switch (res) {
      case Ok():
        _answers[n.id] = accept
            ? RequestAnswer.accepted
            : RequestAnswer.declined;
        await markRead(n);
      case Err(:final problem) when isRequestResolved(problem):
        // Answered elsewhere or cancelled: zinc now lists it as resolved.
        await load();
        return;
      case Err(:final problem):
        // A 404: the request is gone ("This request isn't here any more").
        _fail(
          problem,
          accept ? 'accept the request' : 'decline the request',
          () => answer(n, requestId, accept: accept),
        );
    }
    _notify();
  }
}
