import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'error_words.dart';
import 'problem.dart';

/// Every failed request, logged once (by ApiClient) with all a developer
/// needs, while the person sees plain words. The last [keep] stay on the
/// phone for "Copy details"; nothing leaves the phone unless the person
/// sends it.
///
/// Never logged: tokens, emails, habit names, what was typed, or real ids in
/// the address (ApiClient takes them out of [Problem.request]).
class ErrorLog {
  ErrorLog._();

  static const keep = 20;

  static final _entries = ListQueue<ErrorEntry>();

  /// Oldest first.
  static List<ErrorEntry> get entries => List.unmodifiable(_entries);

  /// "LazyTax 1.82.1", set once at start ([init]).
  static String app = 'LazyTax';

  /// "iOS 26.2", "Android 15".
  static String os = _os();

  static void init({required String version}) => app = 'LazyTax $version';

  static String _os() {
    if (kIsWeb) return 'web';
    final v = RegExp(
      r'\d+(\.\d+)*',
    ).firstMatch(Platform.operatingSystemVersion);
    final name = Platform.isIOS
        ? 'iOS'
        : Platform.isAndroid
        ? 'Android'
        : Platform.operatingSystem;
    return v == null ? name : '$name ${v.group(0)}';
  }

  /// Logs [p] once and keeps it. [ms] is how long the request took, [tries]
  /// how often it was sent.
  static ErrorEntry record(Problem p, {int? ms, int tries = 1}) {
    final words = ErrorWords.of(p);
    final e = ErrorEntry(problem: p, level: words.level, ms: ms, tries: tries);
    _entries.addLast(e);
    while (_entries.length > keep) {
      _entries.removeFirst();
    }
    debugPrint(e.line(words));
    return e;
  }

  /// The entry kept for [p] (the same request), if any.
  static ErrorEntry? of(Problem p) {
    for (final e in _entries.toList().reversed) {
      if (identical(e.problem, p) ||
          (p.traceId != null && e.problem.traceId == p.traceId)) {
        return e;
      }
    }
    return null;
  }

  @visibleForTesting
  static void clear() => _entries.clear();
}

class ErrorEntry {
  final Problem problem;
  final ErrorLevel level;
  final int? ms;
  final int tries;

  /// Where it showed, once a card shows it: "habit_editor inline".
  String? shown;

  ErrorEntry({
    required this.problem,
    required this.level,
    this.ms,
    this.tries = 1,
  });

  /// One log line, as the spec's "What we log".
  String line(ErrorWords w) {
    final p = problem;
    final code = p.code.isEmpty ? '-' : p.code;
    return [
      '${level.name.toUpperCase()} ${w.headline}: ${w.line}',
      'code=$code status=${p.status} scenario=${w.scenario.name}',
      if (p.request != null)
        'request="${p.request}" ms=${ms ?? '-'} try=$tries',
      if (p.traceId != null) 'trace=${p.traceId} ref=${p.reference}',
      'app="${ErrorLog.app}" os="${ErrorLog.os}"',
      'server_title=${jsonEncode(p.title)}',
      if (p.detail != null) 'server_detail=${jsonEncode(p.detail)}',
      if (p.data != null) 'server_data=${jsonEncode(safeData(p.data!))}',
      if (p.errors != null)
        'server_errors=${jsonEncode(p.errors!.keys.toList())}',
    ].join(' ');
  }

  /// [data] without values that can name a person or hold what they typed:
  /// ids, emails, names, tokens.
  static Map<String, dynamic> safeData(Map<String, dynamic> data) => {
    for (final e in data.entries)
      e.key:
          RegExp(
            r'(id|identifier|email|name|token|errors)$',
            caseSensitive: false,
          ).hasMatch(e.key)
          ? '…'
          : e.value,
  };
}
