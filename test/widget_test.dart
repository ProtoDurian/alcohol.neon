// Foundation smoke tests. Real feature tests come with the habit screens.
import 'package:flutter_test/flutter_test.dart';

import 'package:airwallex_payment_flutter/types/environment.dart';
import 'package:alcohol_neon/config/app_config.dart';
import 'package:alcohol_neon/config/landscape.dart';
import 'package:alcohol_neon/core/problem.dart';

void main() {
  // Needed so AppConfig can load the config/*.yaml assets via rootBundle.
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'AppConfig resolves landscape + layered config from its bundle id',
    () async {
      final config = await AppConfig.resolveForPackage(
        'cloud.durian.pichu.alcohol.neon.app',
      );
      expect(config.landscape, Landscape.pichu);
      expect(
        config.redirectUri,
        'cloud.durian.pichu.alcohol.neon.app://callback',
      );
      expect(config.logtoEndpoint, contains('pichu')); // from pichu.yaml
      expect(config.logtoAppId, 'k19tbzmnsndxnt1v6rfkm'); // from pichu.yaml
      expect(config.scopes, contains('openid')); // inherited from base.yaml
      // Apple isn't in Logto's sign-in experience, so its ID must be set.
      expect(config.socialConnectorIds['apple'], '6udz1o0x0z27');
      expect(config.socialSignIn, isTrue);
    },
  );

  test(
    'AppConfig resolves raichu from its raichu bundle id landscape segment',
    () async {
      final config = await AppConfig.resolveForPackage(
        'cloud.durian.raichu.alcohol.neon.app',
      );
      expect(config.landscape, Landscape.raichu);
      expect(
        config.redirectUri,
        'cloud.durian.raichu.alcohol.neon.app://callback',
      );
      expect(
        config.airwallexEnv,
        Environment.production,
      ); // overrides base demo
      expect(config.socialSignIn, isFalse);
      expect(config.socialConnectorIds, isEmpty);
    },
  );

  test(
    'AppConfig resolves lapras from the flavorless LPSM bundle id',
    () async {
      final config = await AppConfig.resolveForPackage(
        'cloud.durian.lapras.alcohol.neon.app',
      );
      expect(config.landscape, Landscape.lapras);
      expect(
        config.redirectUri,
        'cloud.durian.lapras.alcohol.neon.app://callback',
      );
    },
  );

  test('friend quests are on only for pichu', () async {
    // Prod zinc has no quest endpoints: pikachu and raichu keep the old
    // Friends tab, or prod testers would get a broken tab.
    for (final (landscape, on) in [
      ('pichu', true),
      ('pikachu', false),
      ('raichu', false),
    ]) {
      final config = await AppConfig.resolveForPackage(
        'cloud.durian.$landscape.alcohol.neon.app',
      );
      expect(config.friendQuests, on, reason: landscape);
    }
  });

  test('landscape segment also resolves from module bundle ids', () async {
    final config = await AppConfig.resolveForPackage(
      'cloud.durian.pichu.alcohol.neon.app.widget',
    );
    expect(config.landscape, Landscape.pichu);
  });

  test('unrecognized bundle id falls back to pichu in debug mode', () async {
    final config = await AppConfig.resolveForPackage('com.example.other');
    expect(config.landscape, Landscape.pichu);
  });

  test('apiResources is empty when no zinc resource is configured', () {
    final base = Uri.parse('https://example.com');
    final withResource = AppConfig(
      landscape: Landscape.pichu,
      zincBaseUrl: base,
      logtoEndpoint: 'e',
      logtoAppId: 'a',
      zincResource: 'https://api.zinc.alcohol.pichu',
      airwallexEnv: Environment.demo,
      nfcTagBaseUrl: Uri.parse('https://t.lazytax.club/t/'),
    );
    final withoutResource = AppConfig(
      landscape: Landscape.pichu,
      zincBaseUrl: base,
      logtoEndpoint: 'e',
      logtoAppId: 'a',
      zincResource: '',
      airwallexEnv: Environment.demo,
      nfcTagBaseUrl: Uri.parse('https://t.lazytax.club/t/'),
    );
    expect(withResource.apiResources, ['https://api.zinc.alcohol.pichu']);
    expect(withoutResource.apiResources, isEmpty);
  });

  test('AppConfig resolves an Airwallex environment per landscape', () async {
    final config = await AppConfig.resolveForPackage(
      'cloud.durian.pikachu.alcohol.neon.app',
    );
    expect(config.landscape, Landscape.pikachu);
    expect(config.airwallexEnv, Environment.production);
  });

  test('Result pattern matching', () {
    Result<int> r = const Ok(42);
    final value = switch (r) {
      Ok(:final value) => value,
      Err() => -1,
    };
    expect(value, 42);
  });
}
