import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Whether Today still shows the one-time hint "Start on the name. Swipe
/// right for Skip, left for Edit." It goes for good on Got it or the first
/// swipe that opens a row. A device preference, saved to an app-private JSON
/// file like the colour choice.
class RowHint extends ValueNotifier<bool> {
  /// [directory] is where the choice is saved; app support by default.
  RowHint({Future<Directory> Function()? directory})
    : _directory = directory ?? getApplicationSupportDirectory,
      super(true);

  static final instance = RowHint();

  final Future<Directory> Function() _directory;

  Future<File> _file() async =>
      File('${(await _directory()).path}/row_hint.json');

  Future<void> load() async {
    try {
      final f = await _file();
      if (!await f.exists()) return;
      final m = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      value = m['seen'] != true;
    } catch (_) {
      // Keep showing it.
    }
  }

  Future<void> dismiss() async {
    if (!value) return;
    value = false;
    try {
      final f = await _file();
      await f.writeAsString(jsonEncode({'seen': true}));
    } catch (_) {
      // Gone for this run.
    }
  }
}
