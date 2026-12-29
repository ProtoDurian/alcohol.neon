import 'package:flutter/foundation.dart';

import '../../core/problem.dart';
import '../../data/friend_repository.dart';
import '../../data/quest_repository.dart';
import '../../generated/zinc/models/challenge_res.dart';
import '../../generated/zinc/models/quest_ask_res.dart';

enum QuestHomePhase { loading, ready, error }

/// The Friends tab: my quests on top, friends' asks ("Mia asks you"), then
/// my friends. Circles get their own list here later.
class QuestHomeController extends ChangeNotifier {
  final QuestRepository _quests;
  final FriendRepository _friends;
  final String userId;

  QuestHomeController(this._quests, this._friends, this.userId);

  QuestHomePhase phase = QuestHomePhase.loading;
  Problem? error;
  List<ChallengeRes> quests = const [];
  List<QuestAskRes> asks = const [];
  List<FriendRes> friends = const [];
  final busy = <String>{};
  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// Quests still going first (waiting, then active), then ended ones.
  static List<ChallengeRes> ordered(List<ChallengeRes> all) {
    int rank(ChallengeRes q) => switch (q.status) {
      'active' => 0,
      'waiting' => 1,
      _ => 2,
    };
    final list = [
      for (final q in all)
        if (q.status != 'cancelled') q,
    ];
    // Stable: the server's newest-first order holds within each group.
    final indexed = list.asMap().entries.toList()
      ..sort((a, b) {
        final r = rank(a.value).compareTo(rank(b.value));
        return r != 0 ? r : a.key.compareTo(b.key);
      });
    return [for (final e in indexed) e.value];
  }

  Future<void> load() async {
    error = null;
    final quests = _quests.list(userId);
    final asks = _quests.asks(userId);
    final friends = _friends.friends(userId);
    final q = await quests;
    final a = await asks;
    final f = await friends;
    switch (q) {
      case Ok(:final value):
        this.quests = ordered(value);
        phase = QuestHomePhase.ready;
      case Err(:final problem):
        // A saved list stays on screen; only a first load shows the error.
        if (phase != QuestHomePhase.ready) phase = QuestHomePhase.error;
        error = problem;
    }
    // Asks and friends are extras: the tab works without them.
    if (a case Ok(:final value)) this.asks = value;
    if (f case Ok(:final value)) this.friends = value;
    _notify();
  }

  /// "Not now" on a friend's ask: it leaves the list at once. On a failure
  /// the asks reload first: when the ask is gone it worked, and there is no
  /// problem to show.
  Future<Problem?> notNow(QuestAskRes ask) async {
    busy.add(ask.id);
    _notify();
    final res = await _quests.notNowAsk(userId, ask.id);
    Problem? problem;
    switch (res) {
      case Ok():
        asks = [
          for (final x in asks)
            if (x.id != ask.id) x,
        ];
      case Err(problem: final p):
        problem = p;
        if (await _quests.asks(userId) case Ok(:final value)) {
          asks = value;
          if (!value.any((x) => x.id == ask.id)) problem = null;
        }
    }
    busy.remove(ask.id);
    _notify();
    return problem;
  }
}
