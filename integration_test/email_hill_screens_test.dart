// Email sign-in Wisp, look "The hill": one screenshot per state, light and
// dark, on a real phone or simulator, to set beside the approved mockup
// (Email Wisp motion, option 1), then a focus and blur run for the clips.
// Fakes stand in for Logto, Apple, Google and the mail app: no network, no
// account.
//
// Android: scripts/e2e/run-android.sh integration_test/email_hill_screens_test.dart --account none
// iOS simulator: flutter drive --driver test_driver/integration_test.dart \
//   --target integration_test/email_hill_screens_test.dart --flavor pichu
import 'dart:async';
import 'dart:io';

import 'package:airwallex_payment_flutter/types/environment.dart';
import 'package:alcohol_neon/auth/auth_service.dart';
import 'package:alcohol_neon/auth/mail_apps.dart';
import 'package:alcohol_neon/auth/native/experience_api.dart';
import 'package:alcohol_neon/auth/native/native_sign_in.dart';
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
  final provider = ios ? 'Apple' : 'Google';

  // A tap on the sky, above the hill: the keyboard closes. Waits until it
  // has finished closing: a tap on the box while it still slides away
  // loses focus on Android, whose Back handling sees the keyboard reach 0.
  Future<void> sky(WidgetTester tester) async {
    final size = tester.view.physicalSize / tester.view.devicePixelRatio;
    await tester.tapAt(Offset(size.width - 20, size.height * .55));
    final end = DateTime.now().add(const Duration(seconds: 6));
    var closed = 0;
    while (closed < 6 && DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 50));
      closed = tester.view.viewInsets.bottom == 0 ? closed + 1 : 0;
    }
    await wait(tester, 1000);
  }

  // Types like the keyboard does. enterText fights the real Android
  // keyboard, which puts its own text back.
  Future<void> type(WidgetTester tester, String text) async {
    final box = tester.state<EditableTextState>(
      find.byType(EditableText).first,
    );
    box.requestKeyboard();
    await tester.pump();
    box.userUpdateTextEditingValue(
      TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      ),
      SelectionChangedCause.keyboard,
    );
    await tester.pump();
  }

  // After an error the button says Try again.
  final sendButton = find.textContaining(RegExp(r'^(Send code|Try again)$'));

  Future<void> send(WidgetTester tester, String email) async {
    await type(tester, email);
    await wait(tester, 300);
    // The keyboard's send key does not reach the app on Android under test.
    await tester.tap(sendButton);
    await wait(tester, 1600);
  }

  testWidgets('email hill states', (tester) async {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      AppearanceSetting.instance.value = mode;
      final m = mode.name;
      final s = signedOut();
      final api = s.api;
      await pumpApp(tester, s.auth);
      Future<void> snap(String state) => shot(tester, 'hill-$state-$m');

      // Resting on the hill, then looking up while the box is in use.
      await tester.tap(find.text('Continue with email'));
      await wait(tester, 900);
      await sky(tester);
      await snap('email-rest');
      await tester.tap(field);
      await wait(tester, 1400);
      await snap('email-focus');

      // Email errors.
      await send(tester, 'kay@email');
      await snap('bad');
      api.sendErrors.add(http.ClientException('offline'));
      await send(tester, 'kay@email.com');
      await snap('eoff');
      api.sendErrors.add(const LogtoApiException(500, 'internal'));
      await send(tester, 'kay@email.com');
      await snap('esend');
      // Sending, then the code.
      api.sendGate = Completer<void>();
      await type(tester, 'kay@email.com');
      await wait(tester, 300);
      await tester.tap(sendButton);
      await wait(tester, 500);
      await snap('sending');
      api.sendGate!.complete();
      api.sendGate = null;
      await wait(tester, 1600);
      await snap('code-focus');
      await sky(tester);
      await snap('code-rest');

      // Code errors.
      await tester.tap(field);
      await wait(tester, 900);
      api.checkErrors.add(
        const LogtoApiException(400, 'verification_code.code_mismatch'),
      );
      await type(tester, '482691');
      await wait(tester, 1600);
      await snap('wrong');
      api.checkErrors.add(const LogtoApiException(500, 'internal'));
      await type(tester, '482913');
      await wait(tester, 1600);
      await snap('cfail');
      api.checkErrors.add(http.ClientException('offline'));
      await tester.tap(find.text('Check code again'));
      await wait(tester, 1600);
      await snap('coff');
      api.checkErrors.add(
        const LogtoApiException(400, 'verification_code.expired'),
      );
      await tester.tap(find.text('Check code again'));
      await wait(tester, 1600);
      await snap('exp');
      api.sendErrors.add(
        const LogtoApiException(429, 'connector.rate_limit_exceeded'),
      );
      await tester.tap(find.text('Send a new code'));
      await wait(tester, 1600);
      await tester.tap(field);
      await wait(tester, 1400);
      await snap('cmany');
      api.checkErrors.add(
        const LogtoApiException(400, 'verification_code.exceed_max_try'),
      );
      await type(tester, '111111');
      await wait(tester, 1600);
      await snap('tries');

      // Locked on the code step: a new code first.
      await tester.tap(back);
      await wait(tester, 900);
      await send(tester, 'kay@email.com');
      api.checkErrors.add(
        const LogtoApiException(
          400,
          'session.verification_blocked_too_many_attempts',
        ),
      );
      await type(tester, '222222');
      await wait(tester, 1600);
      await snap('clock');
      await tester.tap(back);
      await wait(tester, 900);
      await tester.tap(back);
      await wait(tester, 900);
      expect(s.auth.busy, isNull);

      // Too many codes and locked block the email: a fresh session.
      final e = signedOut();
      await pumpApp(tester, e.auth);
      await tester.tap(find.text('Continue with email'));
      await wait(tester, 900);
      e.api.sendErrors.add(
        const LogtoApiException(429, 'connector.rate_limit_exceeded'),
      );
      await send(tester, 'kay@email.com');
      await snap('emany');
      await tester.tap(back);
      await wait(tester, 900);
      final e2 = signedOut();
      await pumpApp(tester, e2.auth);
      await tester.tap(find.text('Continue with email'));
      await wait(tester, 900);
      e2.api.sendErrors.add(
        const LogtoApiException(
          400,
          'session.verification_blocked_too_many_attempts',
        ),
      );
      await send(tester, 'kay@email.com');
      await snap('elock');

      await tester.tap(back);
      await wait(tester, 900);

      // Linking: the first code doesn't send, then offline, then sent.
      final l = signedOut();
      l.creds.claims = {'email': 'kay@email.com', 'email_verified': false};
      l.api.identifyErrors.add(
        const LogtoApiException(404, 'user.identity_not_exist'),
      );
      l.api.sendErrors.add(const LogtoApiException(500, 'internal'));
      await pumpApp(tester, l.auth);
      await tester.tap(find.text('Continue with $provider'));
      await wait(tester, 1800);
      await snap('lfail');
      l.api.sendErrors.add(http.ClientException('offline'));
      await tester.tap(sendButton);
      await wait(tester, 1600);
      await snap('loff');
      await tester.tap(sendButton);
      await wait(tester, 1600);
      await tester.tap(field);
      await wait(tester, 1400);
      await snap('link');
      await tester.tap(back);
      await wait(tester, 900);
      expect(l.auth.busy, isNull);
    }
  });

  // For the clips: rest, focus, blur, on both steps, with pauses to cut at.
  // Each moment prints, so the recording can be cut there.
  testWidgets('focus and blur', (tester) async {
    AppearanceSetting.instance.value = ThemeMode.light;
    final s = signedOut();
    await pumpApp(tester, s.auth);
    await tester.tap(find.text('Continue with email'));
    await wait(tester, 900);
    await sky(tester);
    for (final step in ['email', 'code']) {
      await wait(tester, 1500);
      debugPrint('CLIP $step focus ${DateTime.now().toIso8601String()}');
      await tester.tap(field);
      await wait(tester, 3000);
      debugPrint('CLIP $step blur ${DateTime.now().toIso8601String()}');
      await sky(tester);
      await wait(tester, 1500);
      if (step == 'email') {
        await send(tester, 'kay@email.com');
        await sky(tester);
      }
    }
  });
}
