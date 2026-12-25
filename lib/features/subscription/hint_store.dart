import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Wisp's plan hints, saved on this phone per user: how often each hint
/// was put off with "Not now". The first "Not now" hides a hint for 30
/// days; the second hides it for good.
class HintStore {
  final String? userId;
  final Future<Directory> Function() _directory;

  HintStore(this.userId, {Future<Directory> Function()? directory})
    : _directory = directory ?? getApplicationSupportDirectory;

  static const pause = Duration(days: 30);

  Map<String, dynamic>? _hints;

  Future<File> _file() async => File('${(await _directory()).path}/hints.json');

  Future<Map<String, dynamic>> _load() async {
    if (_hints case final h?) return h;
    var hints = <String, dynamic>{};
    try {
      final f = await _file();
      if (await f.exists()) {
        final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        if (j['userId'] == userId) {
          hints = (j['hints'] as Map<String, dynamic>?) ?? {};
        }
      }
    } catch (_) {
      // Start fresh.
    }
    return _hints ??= hints;
  }

  /// Whether [key] may show at [now].
  Future<bool> due(String key, DateTime now) async {
    final h = (await _load())[key] as Map<String, dynamic>?;
    if (h == null) return true;
    if (((h['notNow'] as num?) ?? 0) >= 2) return false;
    final until = DateTime.tryParse(h['until'] as String? ?? '');
    return until == null || !now.isBefore(until);
  }

  /// "Not now" on [key] at [now].
  Future<void> notNow(String key, DateTime now) async {
    final hints = await _load();
    final h = (hints[key] as Map<String, dynamic>?) ?? {};
    hints[key] = {
      'notNow': ((h['notNow'] as num?) ?? 0) + 1,
      'until': now.add(pause).toIso8601String(),
    };
    try {
      await (await _file()).writeAsString(
        jsonEncode({'userId': userId, 'hints': hints}),
      );
    } catch (_) {
      // Kept in memory for this run.
    }
  }
}
