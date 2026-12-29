import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The error cards rule: a screen never shows the server's own words (a
/// problem's title or detail) or an exception's text. They go to the log and
/// the Details box only, through ErrorCard and friends.
void main() {
  test('no screen shows a problem title, detail or exception text', () {
    final bad = <String>[];
    final banned = [
      RegExp(r'\.displayMessage\b'),
      // problem.title, p.detail, err.problem.title, … (a Problem's fields)
      RegExp(r'\b(problem|p|err|error|failure|prob)\??\.(title|detail)\b'),
      RegExp(r'\.problem\??\.(title|detail)\b'),
      // An exception's text in a Text or a toast.
      RegExp(r"""Text\(\s*['"][^'"]*\$\{?e\}?['"]"""),
      RegExp(r"""Text\(\s*'?\$?e\.toString\(\)"""),
      RegExp(r'Text\(\s*e\.toString\(\)'),
    ];
    for (final dir in ['lib/features', 'lib/widgets']) {
      for (final f in Directory(dir).listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        // The Details box and Copy details: pichu's support view.
        if (f.path.endsWith('widgets/error_card.dart')) continue;
        final lines = f.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          final l = lines[i];
          if (l.trimLeft().startsWith('//')) continue;
          if (banned.any((r) => r.hasMatch(l))) {
            bad.add('${f.path}:${i + 1}: ${l.trim()}');
          }
        }
      }
    }
    expect(bad, isEmpty, reason: bad.join('\n'));
  });
}
