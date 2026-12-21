// The Colour choice on Me: Sky (with its Paper look) by default, a tap applies at once, and the
// choice is saved on the device.
import 'dart:io';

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
  tearDown(() {
    ColourSetting.instance.value = AppColour.sky;
    AppearanceSetting.instance.value = ThemeMode.system;
  });

  testWidgets('choosing Lake on Me recolours the app at once, light and dark', (
    tester,
  ) async {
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
    Color accent() => GlassTokens.of(me()).accent;
    expect(accent(), AppColour.sky.light);
    expect(Theme.of(me()).extension<Paper>(), Paper.skyLight);

    final row = find.text('Colour');
    await tester.scrollUntilVisible(
      row,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Sky'), findsOneWidget);
    await tester.tap(row);
    await tester.pump();

    final lake = find.text('Lake');
    await tester.scrollUntilVisible(
      lake,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(lake);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(ColourSetting.instance.value, AppColour.lake);
    expect(accent(), AppColour.lake.light);
    // Only Sky has the Paper look; Lake keeps the plain glass.
    expect(Theme.of(me()).extension<Paper>(), isNull);

    // Switching brightness keeps the colour.
    AppearanceSetting.instance.value = ThemeMode.dark;
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(accent(), AppColour.lake.dark);
  });

  group('persistence', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('colour'));
    tearDown(() => dir.deleteSync(recursive: true));

    ColourSetting launch() => ColourSetting(directory: () async => dir);

    test('the choice survives a restart', () async {
      await launch().set(AppColour.clay);

      final relaunched = launch();
      await relaunched.load();
      expect(relaunched.value, AppColour.clay);

      await relaunched.set(AppColour.ink);
      final again = launch();
      await again.load();
      expect(again.value, AppColour.ink);
    });

    test('defaults to Sky with nothing saved or a corrupt file', () async {
      final fresh = launch();
      await fresh.load();
      expect(fresh.value, AppColour.sky);

      File('${dir.path}/colour.json').writeAsStringSync('{not json');
      final corrupt = launch();
      await corrupt.load();
      expect(corrupt.value, AppColour.sky);
    });
  });
}
