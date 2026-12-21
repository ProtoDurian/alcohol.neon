import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/date_format.dart';
import '../../core/problem.dart';
import '../../data/visit_repository.dart';
import '../../generated/zinc/models/visit_streak_res.dart';
import 'visit_streak.dart';

/// Today's visit card: shown once, on the first Today session of a new day.
class VisitGreeting {
  final VisitStreak streak;

  /// The very first visit this account has made.
  final bool first;

  /// zinc could not be reached; the visit is queued on this phone.
  final bool offline;

  const VisitGreeting({
    required this.streak,
    required this.first,
    required this.offline,
  });

  int get count => streak.current;

  /// The count before today's visit. The card steps from this to [count],
  /// except on a first visit or a restart, which show 1 at once.
  int get from => count > 1 ? count - 1 : count;

  String get legend => first ? 'New: visit streak' : 'Visit streak';

  /// The line under the count. [hour] is the local hour, for the hello.
  String subtitle(int hour) {
    if (first) return 'Habit streaks stay separate.';
    if (offline) return 'Saved on this phone.';
    final off = count == 1 ? streak.daysOff : 0;
    if (off == 1) return 'Welcome back after 1 day off.';
    if (off > 1) return 'Welcome back after $off days away.';
    switch (count) {
      case 3:
        return '☆ 3 days in a row.';
      case 7:
        return '☆ A whole week.';
      case 30:
        return '☆ 30 days together.';
    }
    return hour < 12
        ? 'Good morning!'
        : hour < 18
        ? 'Good afternoon!'
        : 'Good evening!';
  }
}

/// Counts 1 visit per local date the user opens the app, and decides when
/// Today shows the visit card.
///
/// - The date follows Today's timezone (the user's configuration).
/// - Every signed-in foreground open counts, at most once a date.
/// - Each date goes to a queue on the phone first, so offline opens keep
///   their real date and sync later; zinc ignores repeats.
/// - The card shows only when the first open of a date lands on Today. A
///   reminder or NFC open counts but gets no card. Closing it, leaving
///   Today, backgrounding the app or midnight clears it for that date.
class VisitController extends ChangeNotifier {
  final VisitRepository repo;
  final String? userId;
  final String? Function() timezone;
  final DateTime Function() _now;
  final Future<Directory> Function() _directory;

  VisitController(
    this.repo,
    this.userId, {
    required this.timezone,
    DateTime Function()? now,
    Future<Directory> Function()? directory,
  }) : _now = now ?? DateTime.now,
       _directory = directory ?? getApplicationSupportDirectory;

  VisitGreeting? _greeting;
  VisitGreeting? get greeting => _greeting;

  // The card waits for zinc: this phone had no visits before today, so it
  // can't tell a first visit from a return on a new phone.
  bool _waiting = false;

  VisitStreak? _streak;

  /// The streak as this phone knows it: zinc's answer plus queued visits.
  VisitStreak? get streak => _streak;
  int _best = 0;

  /// The best run, never lower than zinc's.
  int get best => math.max(_best, _streak?.best ?? 0);

  Timer? _midnight;
  bool _disposed = false;

  // Saved on the phone, per user.
  _Store? _store;

  DateTime get today => visitToday(timezone(), _now());

  Future<_Store> _load() async {
    final existing = _store;
    if (existing != null) return existing;
    var store = _Store(userId);
    try {
      final f = await _file();
      if (await f.exists()) {
        final read = _Store.fromJson(
          jsonDecode(await f.readAsString()) as Map<String, dynamic>,
        );
        if (read.userId == userId) store = read;
      }
    } catch (_) {
      // Start fresh.
    }
    return _store ??= store;
  }

  Future<File> _file() async =>
      File('${(await _directory()).path}/visits.json');

  Future<void> _save() async {
    final store = _store;
    if (store == null) return;
    try {
      await (await _file()).writeAsString(jsonEncode(store.toJson()));
    } catch (_) {
      // Kept in memory for this run.
    }
  }

  /// Call on every signed-in foreground open. [onToday] is whether the
  /// open lands on Today (not a reminder, NFC tag or another tab).
  Future<void> open({required bool onToday}) async {
    final store = await _load();
    final date = today;
    final newDay = store.lastOpen != date;
    if (newDay) {
      // Mark the date used at once: a later open today shows no card.
      store.lastOpen = date;
      store.queue.add(date);
      store.dates.add(date);
      await _save();
    }
    _recompute(date);
    if (newDay && onToday) {
      if (store.dates.length == 1 && store.best == 0) {
        _waiting = true;
      } else {
        _greeting = VisitGreeting(
          streak: _streak!,
          first: false,
          offline: false,
        );
      }
      _armMidnight();
    }
    _notify();
    await sync();
  }

  /// Sends queued visits to zinc, oldest first. Stops at the first network
  /// error and keeps the rest for the next open.
  Future<void> sync() async {
    final store = await _load();
    final id = userId;
    if (id == null) return;
    final queue = store.queue.toList()..sort();
    for (final date in queue) {
      final res = await repo.record(id, date);
      switch (res) {
        case Ok(:final value):
          store.queue.remove(date);
          _merge(store, value);
        case Err(:final problem):
          if (problem.status == 400) {
            // zinc refused the date (too old or too far ahead): drop it.
            store.queue.remove(date);
          } else {
            await _save();
            _offline();
            return;
          }
      }
    }
    if (queue.isEmpty) {
      if (await repo.streak(id) case Ok(:final value)) _merge(store, value);
    }
    await _save();
    _recompute(today);
    if (_waiting || _greeting != null) {
      _greeting = VisitGreeting(
        streak: _streak!,
        first:
            (_waiting || _greeting!.first) &&
            store.best <= 1 &&
            _streak!.previousVisit == null,
        offline: false,
      );
      _waiting = false;
    }
    _notify();
  }

  void _offline() {
    if (_waiting) {
      // No answer: show the visit as saved here, not as a first visit.
      _waiting = false;
      _greeting = VisitGreeting(streak: _streak!, first: false, offline: true);
      _notify();
      return;
    }
    final g = _greeting;
    if (g != null && !g.first) {
      _greeting = VisitGreeting(streak: g.streak, first: false, offline: true);
      _notify();
    }
  }

  // zinc's answer names the current run, the visit before it and the best.
  void _merge(_Store store, VisitStreakRes res) {
    final last = tryParseStandardDate(res.lastVisit);
    if (last != null) {
      for (var i = 0; i < res.current; i++) {
        store.dates.add(dateOnly(last.subtract(Duration(days: i))));
      }
      store.dates.add(dateOnly(last));
    }
    final previous = tryParseStandardDate(res.previousVisit);
    if (previous != null) store.dates.add(dateOnly(previous));
    if (res.best > store.best) store.best = res.best;
  }

  void _recompute(DateTime date) {
    final store = _store;
    if (store == null) return;
    // Keep what the strip and the run need; zinc keeps the rest.
    store.dates.removeWhere(
      (d) => d.isBefore(date.subtract(const Duration(days: 400))),
    );
    _streak = computeVisitStreak(store.dates, date);
    _best = store.best;
  }

  /// Clears the card for the rest of the date.
  void dismiss() {
    _waiting = false;
    if (_greeting == null) return;
    _greeting = null;
    _midnight?.cancel();
    _notify();
  }

  /// Reads the streak for Me and the visit sheet.
  Future<void> refresh() async {
    await _load();
    _recompute(today);
    _notify();
    await sync();
  }

  void _armMidnight() {
    _midnight?.cancel();
    final now = _now();
    final next = DateTime(now.year, now.month, now.day + 1);
    _midnight = Timer(next.difference(now), dismiss);
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _midnight?.cancel();
    super.dispose();
  }
}

class _Store {
  final String? userId;
  DateTime? lastOpen;
  final Set<DateTime> queue;
  final Set<DateTime> dates;
  int best;

  _Store(this.userId) : queue = {}, dates = {}, best = 0;

  static DateTime _d(Object? s) => dateOnly(DateTime.parse(s as String));
  static String _s(DateTime d) => d.toIso8601String().substring(0, 10);

  factory _Store.fromJson(Map<String, dynamic> j) {
    final s = _Store(j['userId'] as String?)
      ..lastOpen = j['lastOpen'] == null ? null : _d(j['lastOpen'])
      ..best = (j['best'] as num?)?.toInt() ?? 0;
    s.queue.addAll((j['queue'] as List? ?? []).map(_d));
    s.dates.addAll((j['dates'] as List? ?? []).map(_d));
    return s;
  }

  Map<String, Object?> toJson() => {
    'userId': userId,
    'lastOpen': lastOpen == null ? null : _s(lastOpen!),
    'queue': queue.map(_s).toList(),
    'dates': dates.map(_s).toList(),
    'best': best,
  };
}
