import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

/// The app's accent colour, chosen on Me under Appearance. Ticks, links,
/// progress, selection, primary buttons, the check-in burst and the
/// background glow follow it; money, missed, streak and Strava colours and
/// the habit pictures don't.
enum AppColour {
  mint('Mint', Color(0xFF006B4C), Color(0xFF34D399), Color(0xFF052E1B)),
  lake('Lake', Color(0xFF2056AE), Color(0xFF85BDFF), Color(0xFF0D1B30)),
  clay('Clay', Color(0xFFA43F25), Color(0xFFFFA17D), Color(0xFF281B18)),
  ink('Ink', Color(0xFF33353C), Color(0xFFECECF1), Color(0xFF17171A));

  const AppColour(this.label, this.light, this.dark, this.onDark);

  final String label;

  /// The accent on the light theme; marks and text on it are white.
  final Color light;

  /// The accent on the dark theme; marks and text on it are [onDark].
  final Color dark;
  final Color onDark;

  Color accent(Brightness b) => b == Brightness.dark ? dark : light;
  Color onAccent(Brightness b) =>
      b == Brightness.dark ? onDark : const Color(0xFFFFFFFF);
}

/// The user's colour choice: Mint until they pick another. A device
/// preference like Appearance, not synced to zinc, saved to an app-private
/// JSON file; it applies at once, works offline, and survives relaunch and
/// sign-out.
class ColourSetting extends ValueNotifier<AppColour> {
  /// [directory] is where the choice is saved; app support by default.
  ColourSetting({Future<Directory> Function()? directory})
    : _directory = directory ?? getApplicationSupportDirectory,
      super(AppColour.mint);

  static final instance = ColourSetting();

  final Future<Directory> Function() _directory;

  Future<File> _file() async =>
      File('${(await _directory()).path}/colour.json');

  Future<void> load() async {
    try {
      final f = await _file();
      if (!await f.exists()) return;
      final m = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      value = AppColour.values.firstWhere(
        (c) => c.name == m['colour'],
        orElse: () => AppColour.mint,
      );
    } catch (_) {
      // Keep Mint.
    }
  }

  Future<void> set(AppColour colour) async {
    value = colour;
    try {
      final f = await _file();
      await f.writeAsString(jsonEncode({'colour': colour.name}));
    } catch (_) {
      // The choice still applies for this run.
    }
  }
}
