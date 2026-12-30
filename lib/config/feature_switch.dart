import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../core/problem.dart';
import '../networking/api_client.dart';

/// One on/off switch from zinc's `GET /Feature` (public, so it works signed
/// out), read from the field [name]. An older zinc without the field or the
/// endpoint, or no answer yet, means off. The last answer is kept in an
/// app-private file, so a cold start knows at once.
class FeatureSwitch extends ValueNotifier<bool> {
  /// [directory] is where the answer is saved; app support by default.
  FeatureSwitch(this.name, {Future<Directory> Function()? directory})
    : _directory = directory ?? getApplicationSupportDirectory,
      super(false);

  /// The field in zinc's answer, also the name of the kept file.
  final String name;

  final Future<Directory> Function() _directory;

  Future<File> _file() async =>
      File('${(await _directory()).path}/${name}_feature.json');

  /// Whether [value] is an answer (zinc's, now or kept from before) rather
  /// than the default before any.
  bool get known => _known;
  bool _known = false;

  /// Sets the answer; listeners hear when it changes or first becomes known.
  void answer(bool on) {
    final wasKnown = _known;
    _known = true;
    if (value != on) {
      value = on;
    } else if (!wasKnown) {
      notifyListeners();
    }
  }

  /// The last answer zinc gave, if any.
  Future<void> load() async {
    try {
      final f = await _file();
      if (!await f.exists()) return;
      final m = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      answer(m[name] == true);
    } catch (_) {
      // Off until zinc answers.
    }
  }

  /// Asks zinc now and returns its answer, or null when zinc was not
  /// reached. A failed call keeps the last answer (off when there is none);
  /// an answer without [name] (or a zinc without the endpoint, 404) turns
  /// the switch off.
  Future<bool?> refresh(ApiClient api) async {
    final res = await api.get(
      '/api/v1.0/Feature',
      (j) => (j as Map<String, dynamic>)[name] == true,
      requiresAuth: false,
    );
    final bool on;
    switch (res) {
      case Ok(:final value):
        on = value;
      case Err(:final problem) when problem.status == 404:
        on = false;
      case Err():
        answer(value);
        return null;
    }
    answer(on);
    try {
      await (await _file()).writeAsString(jsonEncode({name: on}));
    } catch (_) {
      // Asked again next start.
    }
    return on;
  }
}
