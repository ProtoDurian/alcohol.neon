import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Owner rule: no em dashes in text the user sees. Comments may keep them.
void main() {
  test('no em dash in a string in lib/', () {
    final quoted = RegExp(
      r"'(?:[^'\\]|\\.)*'"
      r'|"(?:[^"\\]|\\.)*"',
    );
    final found = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      if (f.path.contains('/generated/')) continue;
      for (final (i, line) in f.readAsLinesSync().indexed) {
        final code = line.trimLeft();
        if (code.startsWith('//') || code.startsWith('*')) continue;
        for (final m in quoted.allMatches(line)) {
          if (m[0]!.contains('—')) found.add('${f.path}:${i + 1}: ${m[0]}');
        }
      }
    }
    expect(found, isEmpty);
  });
}
