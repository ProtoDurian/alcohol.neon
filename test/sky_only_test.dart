// The app has one colour, Sky, with its Paper look. Me keeps the System / Light / Dark choice and
// has no colour choice.
import 'package:alcohol_neon/auth/auth_service.dart';
import 'package:alcohol_neon/features/profile/profile_view.dart';
import 'package:alcohol_neon/main.dart' show AlcoholNeonApp;
import 'package:alcohol_neon/session/session_controller.dart';
import 'package:alcohol_neon/theme/appearance_setting.dart';
import 'package:alcohol_neon/theme/colour_setting.dart';
import 'package:alcohol_neon/theme/glass.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'support/session_harness.dart';

void main() {
  setUpAll(loadHarnessConfig);
  tearDown(() => AppearanceSetting.instance.value = ThemeMode.system);

  testWidgets(
    'Me offers System, Light and Dark, no colour, and the app is Sky',
    (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      final harness = SessionHarness();
      addTearDown(harness.dispose);
      harness.auth.status = AuthStatus.loading;
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthService>.value(value: harness.auth),
            ChangeNotifierProvider<SessionController>.value(
              value: harness.session,
            ),
          ],
          child: const AlcoholNeonApp(),
        ),
      );
      await tester.pump();
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .push(MaterialPageRoute(builder: (_) => const ProfileView()));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      BuildContext me() => tester.element(find.byType(ProfileView));
      expect(GlassTokens.of(me()).accent, AppColour.sky.light);
      expect(Theme.of(me()).extension<Paper>(), Paper.skyLight);

      final dark = find.text('Dark');
      await tester.scrollUntilVisible(
        dark,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('System'), findsOneWidget);
      expect(find.text('Light'), findsOneWidget);
      for (final gone in ['Colour', 'Mint', 'Lake', 'Clay', 'Ink']) {
        expect(find.text(gone), findsNothing, reason: gone);
      }

      await tester.tap(dark);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(GlassTokens.of(me()).accent, AppColour.sky.dark);
      expect(Theme.of(me()).extension<Paper>(), Paper.skyDark);
    },
  );
}
