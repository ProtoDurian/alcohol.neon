// Me → Appearance: System / Light / Dark only, no colour choice, Sky in both themes.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/qa.dart';

void main() {
  final binding = initQaBinding();

  testWidgets('Me shows Appearance without a colour choice', (tester) async {
    await launchSignedIn(tester);
    await openTab(tester, 'Me');
    await waitFor(tester, find.text(QaAccount.primary.email));
    final dark = find.text('Dark');
    await tester.scrollUntilVisible(
      dark,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump(const Duration(milliseconds: 600));
    await screenshot(binding, tester, 'appearance-light');
    expect(find.text('Colour'), findsNothing);

    await tester.tap(dark);
    await tester.pump(const Duration(seconds: 1));
    await screenshot(binding, tester, 'appearance-dark');

    await tester.tap(find.text('System'));
    await tester.pump(const Duration(seconds: 1));
  });
}
