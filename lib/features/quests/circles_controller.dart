import 'package:flutter/foundation.dart';

import '../../core/problem.dart';
import '../../data/circle_repository.dart';
import 'quest_api.dart';

/// The Friends tab's Circles: invites to me first, then my circles with
/// today's progress on each challenge I take part in.
class CirclesController extends ChangeNotifier {
  final QuestApi _api;
  CirclesController(this._api);

  MyCirclesRes? _mine;
  Problem? _error;
  bool _loading = false;
  bool _disposed = false;

  MyCirclesRes? get mine => _mine;
  Problem? get error => _error;
  bool get loading => _loading;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  Future<void> load() async {
    _loading = true;
    _notify();
    final res = await _api.circles.mine(_api.userId);
    _loading = false;
    switch (res) {
      case Ok(:final value):
        _mine = value;
        _error = null;
      case Err(:final problem):
        _error = problem;
    }
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }
}
