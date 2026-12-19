// TEMP: checks the emulator pipeline without secrets.
import 'package:alcohol_neon/features/auth/sign_in_view.dart';
import 'package:alcohol_neon/main.dart' as app;
import 'package:flutter_test/flutter_test.dart';

import 'support/qa.dart';

void main() {
  final binding = initQaBinding();
  testWidgets('shows sign-in', (tester) async {
    app.main();
    await waitFor(
      tester,
      find.byType(SignInView),
      timeout: const Duration(seconds: 60),
    );
    await screenshot(binding, tester, 'sign-in');
  });
}
