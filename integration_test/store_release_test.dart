// Pichu sets up RevenueCat with its Test Store key (test_…). In a build that
// isn't debuggable (profile, release, TestFlight, Play testing) the SDK
// refuses that key with a dialog and ends the app, unless the build opts out.
// Pichu opts out; pikachu and raichu never get a test_ key.
//
// Android: gh workflow run android-e2e.yaml -f test=integration_test/store_release_test.dart \
//   -f account=none -f mode=release (then read logcat and the two screenshots)
import 'dart:io';

import 'package:alcohol_neon/config/app_config.dart';
import 'package:alcohol_neon/config/dev_overrides.dart';
import 'package:alcohol_neon/services/store_billing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'support/qa.dart';

void main() {
  final binding = initQaBinding();

  testWidgets('pichu sets up RevenueCat with its Test Store key', (
    tester,
  ) async {
    final pkg = (await PackageInfo.fromPlatform()).packageName;
    final config = await AppConfig.resolveForPackage(
      pkg,
      await DevOverrides.load(),
    );
    final key = Platform.isIOS
        ? config.revenueCatAppleKey
        : config.revenueCatGoogleKey;
    expect(key, startsWith('test_'));

    final store = RevenueCatBilling(config: config);
    expect(await store.signIn('store-release-check'), isTrue);
    final prices = await store.prices(const [
      (productId: 'pro_monthly', basePlanId: 'monthly'),
      (productId: 'ultimate_monthly', basePlanId: 'monthly'),
    ]);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: Text(
              'RevenueCat is set up.\n'
              '${prices.values.map((p) => '${p.productId}: ${p.text}').join('\n')}',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
    // The SDK's refusal is a native dialog over the app: give it time to
    // show in the recording and the log.
    final end = DateTime.now().add(const Duration(seconds: 8));
    while (DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await screenshot(binding, tester, 'store-release');
  });
}
