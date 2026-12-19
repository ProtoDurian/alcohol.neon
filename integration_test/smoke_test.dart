// Smoke test: sign in, open Today and Me, screenshot both.
// Run it on the GitHub emulator: scripts/e2e/run-android.sh integration_test/smoke_test.dart
import 'package:flutter_test/flutter_test.dart';

import 'support/qa.dart';

void main() {
  final binding = initQaBinding();

  testWidgets('signs in and shows Today and Me', (tester) async {
    await launchSignedIn(tester);
    await screenshot(binding, tester, 'today');

    await openTab(tester, 'Me');
    await waitFor(tester, find.text(QaAccount.primary.email));
    await screenshot(binding, tester, 'me');
  });
}
