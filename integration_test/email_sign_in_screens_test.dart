// The in-app email sign-in, one screenshot per mockup state (numbered as in
// the email sign-in mockup), light and dark, on a real phone or simulator.
// Fakes stand in for Logto, Apple, Google and the mail app: no network, no
// account.
//
// Android: scripts/e2e/run-android.sh integration_test/email_sign_in_screens_test.dart --account none
// iOS simulator: flutter drive --driver test_driver/integration_test.dart \
//   --target integration_test/email_sign_in_screens_test.dart --flavor pichu
import 'dart:async';
import 'dart:io';

import 'package:airwallex_payment_flutter/types/environment.dart';
import 'package:alcohol_neon/auth/auth_service.dart';
import 'package:alcohol_neon/auth/mail_apps.dart';
import 'package:alcohol_neon/auth/native/experience_api.dart';
import 'package:alcohol_neon/auth/native/native_sign_in.dart';
import 'package:alcohol_neon/auth/native/social_credentials.dart';
import 'package:alcohol_neon/auth/native/web_auth_bridge.dart';
import 'package:alcohol_neon/config/app_config.dart';
import 'package:alcohol_neon/config/landscape.dart';
import 'package:alcohol_neon/features/nfc/nfc_deep_links.dart';
import 'package:alcohol_neon/main.dart' show AlcoholNeonApp;
import 'package:alcohol_neon/session/session_controller.dart';
import 'package:alcohol_neon/theme/appearance_setting.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_web_auth_2_platform_interface/flutter_web_auth_2_platform_interface.dart';
import 'package:http/http.dart' as http;
import 'package:logto_dart_sdk/logto_dart_sdk.dart';
import 'package:provider/provider.dart';

import '../test/support/native_fakes.dart';
import '../test/support/session_harness.dart';
import 'support/qa.dart' show initQaBinding;

/// The Logto SDK minus the network: its sign-in URL goes to the bridge.
class _Logto extends LogtoClient {
  _Logto()
    : super(
        config: LogtoConfig(endpoint: 'https://logto.test', appId: 'a'),
      );

  @override
  Future<bool> get isAuthenticated async => false;

  @override
  Future<void> signIn(
    String redirectUri, {
    InteractionMode? interactionMode,
    String? loginHint,
    String? directSignIn,
    FirstScreen? firstScreen,
    List<IdentifierType>? identifiers,
    Map<String, String>? extraParams,
  }) async {
    await FlutterWebAuth2Platform.instance.authenticate(
      url: 'https://logto.test/oidc/auth?state=s',
      callbackUrlScheme: 'cloud.durian.pichu.alcohol.neon.app',
      options: const {},
    );
  }
}

class _Browser extends FlutterWebAuth2Platform {
  @override
  Future<String> authenticate({
    required String url,
    required String callbackUrlScheme,
    required Map<String, dynamic> options,
  }) => Completer<String>().future;

  @override
  Future clearAllDanglingCalls() async {}
}

/// One mail app, and no way to write an email (for "Email us").
class _OneMailApp extends MailApps {
  @override
  Future<List<MailApp>> find() async => [MailApp('Mail', Uri())];

  @override
  Future<bool> open(MailApp app) async => true;

  @override
  Future<bool> writeForHelp() async => false;
}

const _newEmail = LogtoApiException(404, 'user.user_not_exist');
const _newSocial = LogtoApiException(404, 'user.identity_not_exist');
const _missingUsername = LogtoApiException(422, 'user.missing_profile', {
  'missingProfile': ['username'],
});

void main() {
  final binding = initQaBinding();
  final ios = Platform.isIOS;
  final platform = ios ? 'ios' : 'android';

  Future<void> wait(WidgetTester tester, [int ms = 600]) async {
    final end = DateTime.now().add(Duration(milliseconds: ms));
    while (DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  var converted = false;
  setUp(() => converted = false);
  Future<void> shot(WidgetTester tester, String name) async {
    if (Platform.isAndroid && !converted) {
      await binding.convertFlutterSurfaceToImage();
      converted = true;
    }
    await tester.pump(const Duration(milliseconds: 800));
    await binding.takeScreenshot('$name-$platform');
  }

  late WebAuthBridge bridge;
  setUpAll(() async {
    FlutterWebAuth2Platform.instance = _Browser();
    bridge = WebAuthBridge.install();
    await loadHarnessConfig();
    MailApps.current = _OneMailApp();
  });

  ({AuthService auth, FakeApi api, FakeCredentials creds}) signedOut() {
    final api = FakeApi();
    final creds = FakeCredentials();
    final auth = AuthService(
      AppConfig(
        landscape: Landscape.pichu,
        zincBaseUrl: Uri.parse('https://zinc.test'),
        logtoEndpoint: 'https://logto.test',
        logtoAppId: 'a',
        zincResource: '',
        airwallexEnv: Environment.demo,
        nfcTagBaseUrl: Uri.parse('https://t.lazytax.club/t/'),
        redirectUri: redirect,
        googleServerClientId: 'web-id',
      ),
      client: _Logto(),
      bridge: bridge,
      store: MemoryStore(),
      native: NativeSignIn(
        api: () => api,
        credentials: creds,
        redirectUri: redirect,
        googleServerClientId: 'web-id',
      ),
    );
    return (auth: auth, api: api, creds: creds);
  }

  Future<void> pumpApp(WidgetTester tester, AuthService auth) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthService>.value(value: auth),
          ChangeNotifierProvider<SessionController>.value(
            value: SessionController(
              auth,
              timezonePreference: MemoryTimezonePreference(),
              cache: MemorySessionCache(),
            ),
          ),
          ChangeNotifierProvider(create: (_) => NfcDeepLinkService()),
        ],
        child: const AlcoholNeonApp(),
      ),
    );
    await wait(tester, 800);
  }

  final field = find.byType(TextField);
  final back = ios ? find.bySemanticsLabel('Back') : find.byTooltip('Back');

  testWidgets('email sign-in states', (tester) async {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      AppearanceSetting.instance.value = mode;
      final m = mode.name;
      final s = signedOut();
      final api = s.api;
      await pumpApp(tester, s.auth);
      await shot(tester, 'email-00-$m');

      // A new email, from the code to the username screen.
      Future<void> toUsername(String email) async {
        await tester.tap(find.text('Continue with email'));
        await wait(tester, 1200);
        await tester.enterText(field, email);
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await wait(tester, 1200);
        api.identifyErrors.addAll([_newEmail, _missingUsername]);
        await tester.enterText(field, '123456');
        await wait(tester, 1200);
      }

      // 2. Type your email.
      await tester.tap(find.text('Continue with email'));
      await wait(tester, 900);
      await shot(tester, 'email-01-$m');
      // The keyboard's Send key: on a phone, the test's typing never
      // reaches the system keyboard, which answers a tap on the button
      // with its own (empty) text.
      await tester.enterText(field, 'alex@email');
      await wait(tester, 300);
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await wait(tester);
      await shot(tester, 'email-02-$m');
      await tester.enterText(field, 'alex@email.com');
      await wait(tester, 300);
      api.sendGate = Completer<void>();
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await wait(tester, 300);
      await shot(tester, 'email-03-$m');
      api.sendGate!.complete();
      api.sendGate = null;
      await wait(tester, 900);

      // 3. Type your code.
      await shot(tester, 'email-04-$m');
      api.checkGate = Completer<void>();
      api.checkErrors.add(
        const LogtoApiException(400, 'verification_code.code_mismatch'),
      );
      await tester.enterText(field, '482691');
      await wait(tester, 300);
      await shot(tester, 'email-05-$m');
      api.checkGate!.complete();
      api.checkGate = null;
      await wait(tester);
      await shot(tester, 'email-06-$m');
      api.checkErrors.add(
        const LogtoApiException(400, 'verification_code.expired'),
      );
      await tester.enterText(field, '111111');
      await wait(tester, 900);
      await shot(tester, 'email-07-$m');
      await tester.tap(find.text('Send a new code'));
      await wait(tester);
      api.checkErrors.add(http.ClientException('offline'));
      await tester.enterText(field, '482913');
      await wait(tester);
      await shot(tester, 'email-08-$m');

      // 4. New users pick a name.
      api.identifyErrors.addAll([_newEmail, _missingUsername]);
      await tester.tap(find.text('Check code again'));
      await wait(tester, 1500);
      await shot(tester, 'email-09-$m');
      await tester.enterText(field, 'alex_runs');
      api.usernameGate = Completer<void>();
      api.usernameErrors.add(http.ClientException('offline'));
      await wait(tester, 300); // Continue turns on
      await tester.tap(find.text('Continue'));
      await wait(tester, 300);
      await shot(tester, 'email-10-$m');
      api.usernameGate!.complete();
      api.usernameGate = null;
      await wait(tester);
      await tester.enterText(field, '');
      await wait(tester, 900);
      await tester.tap(find.text('Already have an account?'));
      await wait(tester, 900);
      await shot(tester, 'email-11-$m');

      // 5. Find your account: Apple or Google takes over.
      var n = 12;
      if (ios) {
        s.creds
          ..gate = Completer<void>()
          ..error = const SocialCancelled();
        await tester.tap(find.text('Continue with Apple'));
        await wait(tester, 900);
        await shot(tester, 'email-${n++}-$m');
        s.creds.gate!.complete();
        s.creds
          ..gate = null
          ..error = null;
        await wait(tester);
        s.creds.gate = Completer<void>();
        await tester.tap(find.text('Continue with Google'));
      } else {
        s.creds.gate = Completer<void>();
        await tester.tap(find.text('Continue with Google'));
      }
      await wait(tester, 900);
      await shot(tester, 'email-${n++}-$m');
      api.identifyErrors.addAll([_newSocial, _missingUsername]);
      s.creds.gate!.complete();
      s.creds.gate = null;
      await wait(tester, 1500);
      await shot(tester, 'email-${n++}-$m');
      await tester.tap(find.text('Use another account'));
      await wait(tester, 1500);

      await toUsername('typo@email.com');
      await tester.tap(find.text('Already have an account?'));
      await wait(tester, 900);
      await tester.tap(find.text('Use another email'));
      await wait(tester, 1200);
      await shot(tester, 'email-${n++}-$m');

      // 6. Find your Apple email (Android).
      if (!ios) {
        await tester.tap(
          find.bySemanticsLabel('Joined with Apple? Find your email'),
        );
        await wait(tester, 900);
        await shot(tester, 'email-16-$m');
        await tester.tap(find.text('Type that email'));
        await wait(tester, 900);
        await shot(tester, 'email-17-$m');
        await tester.tap(back);
        await wait(tester, 900);

        await toUsername('alex@email.com');
        await tester.tap(find.text('Already have an account?'));
        await wait(tester, 900);
        await tester.tap(find.text('I used Apple'));
        await wait(tester, 900);
        await shot(tester, 'email-15-$m');
        await tester.tap(find.text('Get help'));
        await wait(tester, 900);
        await shot(tester, 'email-19-$m');
        await tester.tap(find.text('Copy email'));
        await wait(tester, 400);
        await shot(tester, 'email-20-$m');
        // "Copied" turns back after 2 seconds; close by the title.
        Navigator.of(tester.element(find.text('Email us'))).pop();
        await wait(tester, 600);
        s.auth.usernamePrompt?.cancel();
      } else {
        await tester.tap(back);
      }
      // End the sign-in, so the next theme starts from the buttons.
      await wait(tester, 900);
      expect(s.auth.busy, isNull);
    }
  });

  // Account linking: Apple (iPhone) or Google (Android) with an email the
  // provider did not verify, matching an account: the code screen first.
  testWidgets('account linking states', (tester) async {
    final provider = ios ? 'Apple' : 'Google';
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      AppearanceSetting.instance.value = mode;
      final m = mode.name;
      final s = signedOut();
      s.creds.claims = {'email': 'alex@email.com', 'email_verified': false};
      s.api.identifyErrors.add(
        const LogtoApiException(404, 'user.identity_not_exist'),
      );
      await pumpApp(tester, s.auth);
      await tester.tap(find.text('Continue with $provider'));
      await wait(tester, 1500);
      expect(find.text('Link $provider to your account'), findsOneWidget);
      await shot(tester, 'link-01-$m');
      s.api.checkErrors.add(
        const LogtoApiException(400, 'verification_code.code_mismatch'),
      );
      await tester.enterText(field, '000000');
      await wait(tester, 1200);
      await shot(tester, 'link-02-$m');
      await tester.tap(back);
      await wait(tester, 900);
      expect(s.auth.busy, isNull);
    }
  });
}
