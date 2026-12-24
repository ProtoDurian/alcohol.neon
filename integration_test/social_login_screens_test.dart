// The social login screens, one screenshot per mockup state, on a real phone
// or simulator. Fakes stand in for Logto, Apple, Google and zinc: no network,
// no account. Compare the shots with the approved mockups.
//
// Android: scripts/e2e/run-android.sh integration_test/social_login_screens_test.dart --account none
// iOS simulator: flutter drive --driver test_driver/integration_test.dart \
//   --target integration_test/social_login_screens_test.dart --flavor pichu
import 'dart:async';
import 'dart:io';

import 'package:airwallex_payment_flutter/types/environment.dart';
import 'package:alcohol_neon/auth/auth_service.dart';
import 'package:alcohol_neon/auth/native/experience_api.dart';
import 'package:alcohol_neon/auth/native/native_sign_in.dart';
import 'package:alcohol_neon/auth/native/social_credentials.dart';
import 'package:alcohol_neon/auth/native/web_auth_bridge.dart';
import 'package:alcohol_neon/config/app_config.dart';
import 'package:alcohol_neon/config/landscape.dart';
import 'package:alcohol_neon/features/nfc/nfc_deep_links.dart';
import 'package:alcohol_neon/features/profile/profile_view.dart';
import 'package:alcohol_neon/main.dart' show AlcoholNeonApp;
import 'package:alcohol_neon/session/session_controller.dart';
import 'package:alcohol_neon/theme/appearance_setting.dart';
import 'package:alcohol_neon/widgets/app_loader.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_web_auth_2_platform_interface/flutter_web_auth_2_platform_interface.dart';
import 'package:http/http.dart' as http;
import 'package:logto_dart_sdk/logto_dart_sdk.dart';
import 'package:provider/provider.dart';

import '../test/support/native_fakes.dart';
import '../test/support/session_harness.dart';
import 'support/qa.dart' show initQaBinding;

/// The Logto SDK minus the network: it hands its sign-in URL to
/// flutter_web_auth_2, as the real SDK does. The bridge answers native
/// sign-ins; the email sign-in reaches [_Browser].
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

/// A browser that never comes back: the email sign-in stays on Logto's page.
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

void main() {
  final binding = initQaBinding();
  final platform = Platform.isIOS ? 'ios' : 'android';
  final provider = Platform.isIOS
      ? 'Continue with Apple'
      : 'Continue with Google';

  Future<void> wait(WidgetTester tester, [int ms = 500]) async {
    final end = DateTime.now().add(Duration(milliseconds: ms));
    while (DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  // Android draws onto a surface that can't be read back until it is
  // switched, once per test (each test gets a fresh surface).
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
    AppearanceSetting.instance.value = ThemeMode.dark; // the mockups' theme
  });

  Future<void> pumpApp(
    WidgetTester tester,
    AuthService auth, [
    SessionController? session,
  ]) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthService>.value(value: auth),
          ChangeNotifierProvider<SessionController>.value(
            value:
                session ??
                SessionController(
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

  // Raised paper: default, loading, offline, error and email, light and dark.
  testWidgets('sign-in states', (tester) async {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      AppearanceSetting.instance.value = mode;
      final m = mode.name;
      final s = signedOut();
      await pumpApp(tester, s.auth);
      await shot(tester, '00-sign-in-$m');

      // Opening: the tapped button spins while the sheet is up.
      s.creds
        ..gate = Completer<void>()
        ..error = const SocialCancelled();
      await tester.tap(find.text(provider));
      await wait(tester, 300);
      await shot(tester, '01-opening-$m');
      s.creds.gate!.complete(); // the user closes the sheet: back, quietly
      s.creds
        ..gate = null
        ..error = null;
      await wait(tester);

      s.api.openError = http.ClientException('offline');
      await tester.tap(find.text(provider));
      await wait(tester);
      await shot(tester, '04-offline-$m');

      s.api.openError = const LogtoApiException(500, 'unknown');
      await tester.tap(find.text(provider));
      await wait(tester);
      await shot(tester, '20-failed-$m');
      s.api.openError = null;

      // Email: hands off to Logto's page, held open here.
      await tester.tap(find.text('Continue with email'));
      await wait(tester, 300);
      await shot(tester, '21-email-$m');
      await tester.pumpWidget(const SizedBox());
    }
    AppearanceSetting.instance.value = ThemeMode.dark;
  });

  testWidgets('choose a username', (tester) async {
    final s = signedOut();
    s.api.identifyErrors.addAll([
      const LogtoApiException(404, 'user.identity_not_exist'),
      const LogtoApiException(422, 'user.missing_profile', {
        'missingProfile': ['username'],
      }),
    ]);
    s.api.usernameErrors.addAll([
      const LogtoApiException(422, 'user.username_already_in_use'),
      http.ClientException('offline'),
    ]);
    await pumpApp(tester, s.auth);
    await tester.tap(find.text(provider));
    // The sign-in takes longer than a second on a cold simulator.
    for (var i = 0; i < 40 && find.byType(TextField).evaluate().isEmpty; i++) {
      await wait(tester, 250);
    }
    await wait(tester, 600);
    await shot(tester, '05-username');

    await tester.enterText(find.byType(TextField), 'sam');
    await wait(tester, 300); // Continue enables once the name is valid
    await tester.tap(find.text('Continue'));
    await wait(tester);
    await shot(tester, '06-taken');

    await tester.enterText(find.byType(TextField), '1sam');
    await wait(tester, 300);
    await shot(tester, '07-invalid');

    await tester.enterText(find.byType(TextField), 'sam_runs');
    await wait(tester, 300);
    await shot(tester, '08-ready');

    await tester.tap(find.text('Continue'));
    await wait(tester);
    await shot(tester, '09-save-offline');
  });

  testWidgets('linked, then delete', (tester) async {
    final h = SessionHarness(
      habits: const [],
      respond: (r) async => r.url.path.endsWith('/User/Me/Apple')
          ? jsonResponse({'hasToken': false})
          : r.method == 'DELETE'
          ? http.Response('', 204)
          : null,
    );
    h.auth.linkNotice =
        'Signed in to your existing account with '
        '${Platform.isIOS ? 'Apple' : 'Google'}.';
    await h.auth.nativeStore.markSignedInWithApple('user-1');
    await pumpApp(tester, h.auth, h.session);
    await wait(tester, 2000);
    await shot(tester, '10-linked');

    // Profile → Delete account → (iPhone) Apple dismissed → Apple unavailable.
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(MaterialPageRoute(builder: (_) => const ProfileView()));
    await wait(tester, 2000);
    final delete = find.text('Delete account');
    await tester.scrollUntilVisible(
      delete,
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(delete);
    await wait(tester, 1000);
    await tester.tap(find.text('Delete account').last);
    await wait(tester, 1000);
    if (Platform.isIOS) {
      await shot(tester, '16-apple-unavailable');
      await tester.tap(find.text('Delete anyway'));
    }
    await wait(tester, 600);
    await shot(tester, '17-deleted');
  });

  // A link that waited for an email code.
  testWidgets('linked by code', (tester) async {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      AppearanceSetting.instance.value = mode;
      final h = SessionHarness(habits: const []);
      h.auth.linkNotice =
          '${Platform.isIOS ? 'Apple' : 'Google'} is linked to your account.';
      await pumpApp(tester, h.auth, h.session);
      for (var i = 0; i < 40 && find.text('Today').evaluate().isEmpty; i++) {
        await wait(tester, 250);
      }
      await wait(tester, 900);
      await shot(tester, '10b-linked-by-code-${mode.name}');
      await tester.pumpWidget(const SizedBox());
      await wait(tester, 4000); // let the toast go
    }
  });

  // Today while its habits load: the Butterfly loop, light and dark. One
  // shot holds the first frame (the mockup's still frame), one mid-flight.
  testWidgets('loader on Today', (tester) async {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      AppearanceSetting.instance.value = mode;
      final h = SessionHarness(
        respond: (r) => r.url.path.endsWith('/overview')
            ? Completer<http.Response?>()
                  .future // never loads
            : Future.value(),
      );
      AppLoader.loops = false;
      await pumpApp(tester, h.auth, h.session);
      await wait(tester, 2000);
      await shot(tester, '30-loader-${mode.name}');
      await tester.pumpWidget(const SizedBox());
      AppLoader.loops = true;
      await pumpApp(tester, h.auth, h.session);
      await wait(tester, 1500);
      await shot(tester, '31-loader-flight-${mode.name}');
      await wait(tester, 3200); // a whole loop, for the screen recording
      await tester.pumpWidget(const SizedBox());
    }
    AppearanceSetting.instance.value = ThemeMode.dark;
  });
}
