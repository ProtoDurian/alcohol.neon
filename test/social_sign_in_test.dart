// Social sign-in end to end inside the app, against fakes: AuthService runs
// the native flow through the Logto SDK (its browser call answered by
// WebAuthBridge), and the sign-in and username screens follow its state.
import 'dart:async';
import 'dart:io';

import 'package:airwallex_payment_flutter/types/environment.dart';
import 'package:alcohol_neon/auth/auth_service.dart';
import 'package:alcohol_neon/auth/native/experience_api.dart';
import 'package:alcohol_neon/auth/native/native_sign_in.dart';
import 'package:alcohol_neon/auth/native/native_sign_in_store.dart';
import 'package:alcohol_neon/auth/native/social_credentials.dart';
import 'package:alcohol_neon/auth/native/web_auth_bridge.dart';
import 'package:alcohol_neon/config/app_config.dart';
import 'package:alcohol_neon/config/landscape.dart';
import 'package:alcohol_neon/features/auth/sign_in_view.dart';
import 'package:alcohol_neon/features/auth/username_view.dart';
import 'package:alcohol_neon/features/auth/wisp_hill.dart';
import 'package:alcohol_neon/features/root/root_view.dart';
import 'package:alcohol_neon/theme/app_theme.dart';
import 'package:alcohol_neon/widgets/brand_mark.dart';
import 'package:alcohol_neon/widgets/error_card.dart';
import 'package:alcohol_neon/widgets/glass_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_web_auth_2_platform_interface/flutter_web_auth_2_platform_interface.dart';
import 'package:http/http.dart' as http;
import 'package:logto_dart_sdk/logto_dart_sdk.dart';
import 'package:provider/provider.dart';

import 'support/native_fakes.dart';

/// The Logto SDK's sign-in, minus the network: it hands its sign-in URL to
/// flutter_web_auth_2 (the bridge, for native sign-ins) and "stores tokens"
/// when a callback comes back. [emailGate] holds the browser sign-in open.
class _Logto extends LogtoClient {
  _Logto()
    : super(
        config: LogtoConfig(endpoint: 'https://logto.test', appId: 'a'),
      );

  bool _authed = false;
  final directSignIns = <String?>[];
  String? callback;
  Completer<void>? emailGate;
  Object? emailError;

  @override
  Future<bool> get isAuthenticated async => _authed;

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
    directSignIns.add(directSignIn);
    if (directSignIn == null && emailError != null) throw emailError!;
    if (directSignIn == null && emailGate != null) {
      await emailGate!.future;
      _authed = true;
      return;
    }
    callback = await FlutterWebAuth2Platform.instance.authenticate(
      url: 'https://logto.test/oidc/auth?state=s',
      callbackUrlScheme: 'cloud.durian.pichu.alcohol.neon.app',
      options: const {},
    );
    _authed = true;
  }

  /// Like the SDK on Android: revoke, clear the tokens, then open Logto's
  /// end-session page.
  @override
  Future<void> signOut([String? redirectUri]) async {
    _authed = false;
    await FlutterWebAuth2Platform.instance.authenticate(
      url: 'https://logto.test/oidc/session/end',
      callbackUrlScheme: 'cloud.durian.pichu.alcohol.neon.app',
      options: const {},
    );
  }

  /// A session saved on the phone by an earlier run.
  void restore() => _authed = true;
}

/// Every page the browser opened.
final _opened = <String>[];

/// Stands in for the browser plugin behind the bridge.
class _Browser extends FlutterWebAuth2Platform {
  @override
  Future<String> authenticate({
    required String url,
    required String callbackUrlScheme,
    required Map<String, dynamic> options,
  }) async {
    _opened.add(url);
    return '$redirect?code=browser&state=s';
  }

  @override
  Future clearAllDanglingCalls() async {}
}

const _notExist = LogtoApiException(404, 'user.identity_not_exist');
const _missingUsername = LogtoApiException(422, 'user.missing_profile', {
  'missingProfile': ['username'],
});

void main() {
  late Directory tmp;
  late WebAuthBridge bridge;

  setUpAll(() {
    FlutterWebAuth2Platform.instance = _Browser();
    bridge = WebAuthBridge.install();
  });
  setUp(() {
    _opened.clear();
    tmp = Directory.systemTemp.createTempSync('neon-native');
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  AppConfig config({
    String google = 'web-id',
    Landscape landscape = Landscape.pichu,
  }) => AppConfig(
    landscape: landscape,
    zincBaseUrl: Uri.parse('https://zinc.test'),
    logtoEndpoint: 'https://logto.test',
    logtoAppId: 'a',
    zincResource: '',
    airwallexEnv: Environment.demo,
    nfcTagBaseUrl: Uri.parse('https://t.lazytax.club/t/'),
    redirectUri: redirect,
    googleServerClientId: google,
  );

  ({AuthService auth, _Logto logto, FakeApi api, FakeCredentials creds}) make({
    String google = 'web-id',
    bool memory = false,
    Landscape landscape = Landscape.pichu,
    bool restored = false,
  }) {
    final logto = _Logto();
    if (restored) logto.restore();
    final api = FakeApi();
    final creds = FakeCredentials();
    final auth = AuthService(
      config(google: google, landscape: landscape),
      client: logto,
      bridge: bridge,
      store: memory
          ? MemoryStore()
          : NativeSignInStore(file: () async => File('${tmp.path}/s.json')),
      native: NativeSignIn(
        api: () => api,
        credentials: creds,
        redirectUri: redirect,
        googleServerClientId: google,
      ),
    );
    return (auth: auth, logto: logto, api: api, creds: creds);
  }

  group('AuthService', () {
    test(
      'Apple hands Logto\'s callback to the SDK and keeps the code once',
      () async {
        final s = make();
        await pumpEventQueue();
        final busy = <SignInMethod?>[];
        s.auth.addListener(() => busy.add(s.auth.busy));

        await s.auth.signInWith(SignInMethod.apple);

        expect(s.logto.callback, '$redirect?code=c0de&state=s');
        expect(s.auth.status, AuthStatus.authenticated);
        expect(busy.first, SignInMethod.apple);
        expect(s.auth.busy, isNull);
        expect(s.auth.takeAppleCode(), 'apple-code');
        expect(s.auth.takeAppleCode(), isNull);
        expect(s.auth.takeLinkNotice(), isNull);
      },
    );

    test('a linked account gets one notice naming the provider', () async {
      final s = make();
      s.api.identifyErrors.add(
        const LogtoApiException(404, 'user.identity_not_exist', {
          'relatedUser': 'a***@example.com',
        }),
      );
      await s.auth.signInWith(SignInMethod.google);
      expect(
        s.auth.takeLinkNotice(),
        'Signed in to your existing account with Google.',
      );
      expect(s.auth.takeLinkNotice(), isNull);
      expect(s.auth.takeAppleCode(), isNull);
    });

    test('without a web client ID Google opens in Logto\'s page', () async {
      final s = make(google: '');
      await s.auth.signInWith(SignInMethod.google);
      expect(s.logto.directSignIns, ['social:google']);
      expect(s.logto.callback, '$redirect?code=browser&state=s');
      expect(s.api.calls, isEmpty);
    });

    group('sign-out opens Logto\'s end-session page only after a browser '
        'sign-in', () {
      const end = 'https://logto.test/oidc/session/end';

      Future<List<String>> signInThenOut(
        SignInMethod method, {
        String google = 'web-id',
        Landscape landscape = Landscape.pichu,
      }) async {
        final s = make(google: google, landscape: landscape);
        await pumpEventQueue();
        await s.auth.signInWith(method);
        expect(s.auth.status, AuthStatus.authenticated);
        _opened.clear();
        await s.auth.signOut();
        expect(await s.logto.isAuthenticated, isFalse, reason: 'tokens gone');
        return _opened.toList();
      }

      test('Google and Apple sheets: no browser', () async {
        expect(await signInThenOut(SignInMethod.google), isEmpty);
        expect(await signInThenOut(SignInMethod.apple), isEmpty);
      });

      test('in-app email codes: no browser', () async {
        final s = make();
        await pumpEventQueue();
        s.logto.emailGate = Completer<void>()..complete();
        await s.auth.signInWith(SignInMethod.email);
        expect(s.auth.status, AuthStatus.authenticated);
        _opened.clear();
        await s.auth.signOut();
        expect(_opened, isEmpty);
      });

      test('Logto\'s page (Google without a web client ID, or social '
          'sign-in off): opens it', () async {
        expect(await signInThenOut(SignInMethod.google, google: ''), [end]);
        expect(
          await signInThenOut(SignInMethod.email, landscape: Landscape.pikachu),
          [end],
        );
      });

      test('after a restart it remembers how the session signed in', () async {
        final first = make();
        await pumpEventQueue();
        await first.auth.signInWith(SignInMethod.google);

        // The next run starts signed in from the saved session.
        final next = make(restored: true);
        await pumpEventQueue();
        expect(next.auth.status, AuthStatus.authenticated);
        _opened.clear();
        await next.auth.signOut();
        expect(_opened, isEmpty);

        // A session the phone knows nothing about (saved before this
        // version) still clears Chrome.
        final old = make(restored: true);
        await pumpEventQueue();
        await old.auth.signOut();
        expect(_opened, [end]);
      });
    });

    test('without social sign-in, email stays in the browser', () async {
      final s = make(landscape: Landscape.pikachu);
      await s.auth.signInWith(SignInMethod.email);
      expect(s.logto.callback, '$redirect?code=browser&state=s');
      expect(s.api.calls, isEmpty);
    });

    test('closing the sheet returns quietly', () async {
      final s = make();
      s.creds.error = const SocialCancelled();
      await s.auth.signInWith(SignInMethod.apple);
      expect(s.auth.status, AuthStatus.unauthenticated);
      expect(s.auth.signInIssue, isNull);
    });

    test('offline and other failures say different things', () async {
      final s = make();
      s.api.openError = http.ClientException('no route');
      await s.auth.signInWith(SignInMethod.apple);
      expect(s.auth.status, AuthStatus.failed);
      expect(s.auth.signInIssue, SignInIssue.offline);

      s.api.openError = const LogtoApiException(500, 'unknown');
      await s.auth.signInWith(SignInMethod.apple);
      expect(s.auth.signInIssue, SignInIssue.failed);

      s.api.openError = null;
      await s.auth.signInWith(SignInMethod.apple);
      expect(s.auth.status, AuthStatus.authenticated);
      expect(s.auth.signInIssue, isNull);
    });

    test('taps on any button while one signs in are ignored', () async {
      final s = make();
      s.logto.emailGate = Completer<void>();
      final first = s.auth.signInWith(SignInMethod.email);
      // The email sign-in passes several awaits before it reaches Logto; a
      // fixed number of turns is too few on a slow CI runner.
      for (var i = 0; i < 50 && s.logto.directSignIns.isEmpty; i++) {
        await pumpEventQueue();
      }
      await s.auth.signInWith(SignInMethod.apple);
      await s.auth.signInWith(SignInMethod.email);
      expect(s.logto.directSignIns, [null]);
      expect(s.api.calls, isEmpty);
      expect(s.auth.busy, SignInMethod.email);
      s.logto.emailGate!.complete();
      await first;
      expect(s.auth.busy, isNull);
    });

    test('a new user\'s draft returns only for the same account', () async {
      // The draft is read from a real file, which pumpEventQueue doesn't
      // wait for: wait for the prompt itself.
      Future<UsernamePrompt> promptOf(AuthService auth) async {
        for (var i = 0; i < 500 && auth.usernamePrompt == null; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
        return auth.usernamePrompt!;
      }

      final s = make();
      s.api.identifyErrors.addAll([_notExist, _missingUsername]);
      final run = s.auth.signInWith(SignInMethod.apple);
      final prompt = await promptOf(s.auth);
      expect(prompt.draft, '');
      prompt.keepDraft('sam_ru');
      await pumpEventQueue();
      prompt.cancel(); // "Use another account" discards the draft
      await run;
      expect(s.auth.status, AuthStatus.unauthenticated);
      expect(s.auth.usernamePrompt, isNull);

      // The app closed mid-draft: the same Apple account gets it back,
      // another account starts blank.
      final store = s.auth.nativeStore;
      await store.saveDraft('apple:apple-sub', 'sam_ru');
      s.api.identifyErrors.addAll([_notExist, _missingUsername]);
      final again = s.auth.signInWith(SignInMethod.apple);
      final next = await promptOf(s.auth);
      expect(next.draft, 'sam_ru');
      expect(await store.draft('google:google-sub'), '');

      expect(await next.save('sam_runs'), UsernameSave.saved);
      await again;
      expect(s.auth.status, AuthStatus.authenticated);
      expect(await store.draft('apple:apple-sub'), '');
    });
  });

  group('screens', () {
    Future<AuthService> pump(
      WidgetTester tester,
      AuthService auth, {
      TargetPlatform platform = TargetPlatform.iOS,
    }) async {
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: auth,
          child: MaterialApp(
            theme: AppTheme.dark.copyWith(platform: platform),
            home: const RootView(),
          ),
        ),
      );
      await tester.pump();
      return auth;
    }

    testWidgets('iPhone shows Apple, Google, email in that order; Android '
        'shows Google and email', (tester) async {
      final s = make(memory: true);
      await pump(tester, s.auth);
      final ys = [
        'Continue with Apple',
        'Continue with Google',
        'Continue with email',
      ].map((t) => tester.getCenter(find.text(t)).dy).toList();
      expect(ys[0] < ys[1] && ys[1] < ys[2], isTrue, reason: '$ys');

      await pump(tester, s.auth, platform: TargetPlatform.android);
      await tester.pump(const Duration(milliseconds: 400)); // theme change
      expect(find.text('Continue with Google'), findsOneWidget);
      expect(find.text('Continue with Apple'), findsNothing);
      expect(find.text('Continue with email'), findsOneWidget);
    });

    testWidgets('an iPhone build without Google\'s client hides Google', (
      tester,
    ) async {
      addTearDown(() => GoogleSetup.ready = true);
      GoogleSetup.ready = false;
      final s = make(memory: true);
      await pump(tester, s.auth);
      expect(find.text('Continue with Apple'), findsOneWidget);
      expect(find.text('Continue with Google'), findsNothing);
      expect(find.text('Continue with email'), findsOneWidget);
      await s.auth.signInWith(SignInMethod.google);
      expect(s.creds.asked, isFalse);
      expect(s.api.calls, isEmpty, reason: 'Google never starts');
    });

    testWidgets('only pichu offers Apple, Google and email; others as before', (
      tester,
    ) async {
      for (final l in [Landscape.pikachu, Landscape.raichu]) {
        final s = make(memory: true, landscape: l);
        await pump(tester, s.auth);
        expect(find.text('Sign in'), findsOneWidget, reason: l.name);
        expect(find.text('Continue with Apple'), findsNothing);
        expect(find.text('Continue with Google'), findsNothing);
        expect(find.text('Continue with email'), findsNothing);
        await pump(tester, s.auth, platform: TargetPlatform.android);
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('Continue with Google'), findsNothing);

        // A failed sign-in shows the failure page, not a banner.
        s.logto.emailError = Exception('boom');
        await tester.tap(find.text('Sign in'));
        await tester.pump();
        await tester.pump();
        expect(
          find.widgetWithText(ErrorPage, 'Couldn’t sign in'),
          findsOneWidget,
          reason: l.name,
        );
        expect(
          find.descendant(
            of: find.byType(ErrorPage),
            matching: find.text('Try again'),
          ),
          findsOneWidget,
          reason: l.name,
        );
        // The app's own words: never the problem's title or the exception.
        expect(find.text('Sign-in failed'), findsNothing);
        expect(find.textContaining('boom'), findsNothing);
        expect(find.text('Couldn’t sign in. Please try again.'), findsNothing);
        await tester.pumpWidget(const SizedBox());
      }
      final pichu = make(memory: true);
      await pump(tester, pichu.auth);
      expect(find.text('Continue with Apple'), findsOneWidget);
      expect(find.text('Continue with email'), findsOneWidget);
    });

    testWidgets(
      'while signing in every button pauses, for screen readers too',
      (tester) async {
        final handle = tester.ensureSemantics();
        final s = make(memory: true);
        s.logto.emailGate = Completer<void>();
        await pump(tester, s.auth);
        await tester.tap(find.text('Continue with email'));
        await tester.pump();

        expect(
          tester.getSemantics(find.bySemanticsLabel('Continue with Apple')),
          isSemantics(isButton: true, hasEnabledState: true, isEnabled: false),
        );
        expect(
          tester.getSemantics(find.bySemanticsLabel('Continue with email')),
          isSemantics(isButton: true, hasEnabledState: true, isEnabled: false),
        );
        expect(find.byType(CircularProgressIndicator), findsOneWidget);

        handle.dispose();
        // Signed in, the app would open Today (needs a session): stop here.
        await tester.pumpWidget(const SizedBox());
        s.logto.emailGate!.complete();
      },
    );

    testWidgets('a failed sign-in shows its message above the buttons', (
      tester,
    ) async {
      final s = make(memory: true);
      s.api.openError = http.ClientException('no route');
      await pump(tester, s.auth);
      final brand = tester.getTopLeft(find.byType(BrandMark));
      await tester.tap(find.text('Continue with Apple'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Check your connection and try again.'), findsOneWidget);
      expect(
        tester
            .getBottomLeft(find.text('Check your connection and try again.'))
            .dy,
        lessThan(tester.getTopLeft(find.text('Continue with Apple')).dy),
      );
      expect(tester.getTopLeft(find.byType(BrandMark)), brand); // nothing moves

      // The next attempt runs on the same screen, its button spinning.
      s.logto.emailGate = Completer<void>();
      await tester.tap(find.text('Continue with email'));
      await tester.pump();
      expect(find.text('Continue with Apple'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      s.logto.emailGate!.complete();
    });

    testWidgets('the tagline fits a 360 phone and wraps between sentences '
        'on a 320 one', (tester) async {
      // Real file reads need real async, outside the test's fake clock.
      await tester.runAsync(() async {
        final bytes = await File('assets/fonts/Gaegu-Bold.ttf').readAsBytes();
        await (FontLoader(
          'Gaegu',
        )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
      });
      // The screen's 24 side margins leave 312 and 272.
      for (final (width, lines) in [(312.0, 1), (272.0, 2)]) {
        await tester.pumpWidget(
          MaterialApp(
            home: Center(
              child: SizedBox(width: width, child: const SignInTagline()),
            ),
          ),
        );
        final text = tester.renderObject<RenderParagraph>(
          find.byType(RichText),
        );
        expect(text.size.height, 30.0 * lines, reason: '$width wide');
        if (lines == 2) {
          final second = text.getPositionForOffset(const Offset(1, 45));
          final all = text.text.toPlainText();
          expect(all.substring(second.offset).trimLeft(), startsWith('St'));
          expect(all.substring(0, second.offset).trimRight(), endsWith('.'));
        }
      }
    });

    testWidgets('choosing a username', (tester) async {
      final s = make(memory: true);
      s.api.identifyErrors.addAll([_notExist, _missingUsername]);
      s.api.usernameErrors.addAll([
        const LogtoApiException(422, 'user.username_already_in_use'),
        http.ClientException('offline'),
      ]);
      await pump(tester, s.auth);
      await tester.tap(find.text('Continue with Apple'));
      await tester.pump();
      await tester.pump();

      expect(find.byType(UsernameView), findsOneWidget);
      expect(find.text('Choose a username'), findsOneWidget);
      bool enabled(String label) =>
          tester
              .widget<GlassButton>(find.widgetWithText(GlassButton, label))
              .onPressed !=
          null;
      expect(find.text('Username'), findsOneWidget); // blank, hint shown
      expect(enabled('Continue'), isFalse);

      await tester.enterText(find.byType(TextField), '1sam');
      await tester.pump();
      expect(find.text('Start with a letter or _.'), findsOneWidget);
      expect(enabled('Continue'), isFalse);

      await tester.enterText(find.byType(TextField), 'sam');
      await tester.pump();
      expect(enabled('Continue'), isTrue);
      await tester.tap(find.text('Continue'));
      await tester.pump();
      await tester.pump();
      expect(find.text('That name is taken. Try another.'), findsOneWidget);
      expect(find.text('sam'), findsOneWidget); // the name stays
      expect(enabled('Continue'), isFalse);

      await tester.enterText(find.byType(TextField), 'sam_runs');
      await tester.pump();
      expect(find.text('That name is taken. Try another.'), findsNothing);
      await tester.tap(find.text('Continue'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Check your connection and try again.'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
      expect(enabled('Try again'), isTrue);

      await tester.tap(find.text('Use another account'));
      await tester.pump();
      await tester.pump();
      expect(find.byType(UsernameView), findsNothing);
      expect(find.text('Continue with Apple'), findsOneWidget);
      expect(find.text('Check your connection and try again.'), findsNothing);
    });

    group('in-app email', () {
      // A phone: iPhone 17 Pro, in points.
      setUp(() {
        final view =
            TestWidgetsFlutterBinding.instance.platformDispatcher.implicitView!;
        view.physicalSize = const Size(402, 874);
        view.devicePixelRatio = 1;
      });
      tearDown(
        () => TestWidgetsFlutterBinding
            .instance
            .platformDispatcher
            .implicitView!
            .reset(),
      );

      // Today needs the signed-in providers; a stand-in shows it opened.
      Future<void> pump(WidgetTester tester, AuthService auth) async {
        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: auth,
            child: MaterialApp(
              theme: AppTheme.dark.copyWith(platform: TargetPlatform.iOS),
              home: Consumer<AuthService>(
                builder: (_, a, _) => a.status == AuthStatus.authenticated
                    ? const Text('Today')
                    : const RootView(),
              ),
            ),
          ),
        );
        await tester.pump();
      }

      Future<void> settle(WidgetTester tester) async {
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      WispHill hill(WidgetTester tester) =>
          tester.widget<WispHill>(find.byType(WispHill));

      Future<void> toCode(WidgetTester tester, String email) async {
        await tester.tap(find.text('Continue with email'));
        await settle(tester);
        expect(find.text('What’s your email?'), findsOneWidget);
        await tester.enterText(find.byType(TextField), email);
        await tester.pump();
        await tester.tap(find.text('Send code'));
        await settle(tester);
        expect(find.text('Enter your code'), findsOneWidget);
      }

      testWidgets('a known email signs in with its code, no browser', (
        tester,
      ) async {
        final s = make(memory: true);
        await pump(tester, s.auth);
        await toCode(tester, 'alex@email.com');
        expect(
          find.textContaining('alex@email.com', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.textContaining('Send a new code in 0:30', findRichText: true),
          findsOneWidget,
        );

        await tester.enterText(find.byType(TextField), '12-34 56');
        await settle(tester);
        expect(s.auth.status, AuthStatus.authenticated);
        expect(s.logto.callback, '$redirect?code=c0de&state=s');
        expect(s.api.calls, [
          'open https://logto.test/oidc/auth?state=s',
          'start SignIn',
          'send alex@email.com',
          'check v-email-1 123456',
          'identify v-email-1 (SignIn)',
          'submit',
        ]);
        await tester.pumpWidget(const SizedBox()); // stop the countdown
      });

      testWidgets('linking: Google with an unverified email shows "Link '
          'Google to your account"; a wrong code says so, the right one '
          'links', (tester) async {
        final s = make(memory: true);
        s.creds.claims = {'email': 'alex@email.com', 'email_verified': false};
        s.api
          ..identifyErrors.add(_notExist)
          ..checkErrors.add(
            const LogtoApiException(400, 'verification_code.code_mismatch'),
          );
        await pump(tester, s.auth);
        await tester.tap(find.text('Continue with Google'));
        await settle(tester);
        expect(find.text('Link Google to your account'), findsOneWidget);
        expect(
          find.text('We sent a code to alex@email.com.', findRichText: true),
          findsOneWidget,
        );
        expect(find.text('Change'), findsNothing);
        expect(
          find.textContaining('Send a new code in 0:30', findRichText: true),
          findsOneWidget,
        );

        await tester.enterText(find.byType(TextField), '000000');
        await settle(tester);
        expect(hill(tester).word, 'Wrong code.');
        expect(find.bySemanticsLabel('Wrong code. Try again.'), findsOneWidget);
        expect(s.api.calls, isNot(contains('add social v-google')));

        await tester.enterText(find.byType(TextField), '123456');
        await settle(tester);
        expect(s.auth.status, AuthStatus.authenticated);
        expect(s.api.calls.skip(5), [
          'check v-email-1 000000',
          'check v-email-1 123456',
          'identify v-email-1 (SignIn)',
          'add social v-google',
          'submit',
        ]);
        expect(s.auth.takeLinkNotice(), 'Google is linked to your account.');
        await tester.pumpWidget(const SizedBox()); // stop the countdown
      });

      testWidgets('linking: Back goes to the sign-in buttons; nothing is '
          'linked', (tester) async {
        final s = make(memory: true);
        s.creds.claims = {'email': 'alex@email.com', 'email_verified': false};
        s.api.identifyErrors.add(_notExist);
        await pump(tester, s.auth);
        await tester.tap(find.text('Continue with Apple'));
        await settle(tester);
        expect(find.text('Link Apple to your account'), findsOneWidget);
        await tester.tap(find.bySemanticsLabel('Back'));
        await settle(tester);
        expect(find.text('Continue with Apple'), findsOneWidget);
        expect(s.auth.status, AuthStatus.unauthenticated);
        expect(s.auth.signInIssue, isNull);
        expect(s.api.calls, isNot(contains('submit')));
        expect(s.api.calls.last, 'send alex@email.com');
        await tester.pumpWidget(const SizedBox());
      });

      testWidgets('Wisp lies on the hill and says "Email" while the box '
          'is in use; a tap on the sky lets him rest. The hill never moves', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(393, 852); // iPhone 15
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        // The iPhone 15's letter keyboard is 336 tall.
        Future<void> keyboard(double h) async {
          tester.view.viewInsets = FakeViewPadding(bottom: h);
          await settle(tester);
        }

        final s = make(memory: true);
        await pump(tester, s.auth);
        await tester.tap(find.text('Continue with email'));
        await keyboard(336);

        expect(hill(tester).awake, isTrue, reason: 'the box opens in use');
        expect(hill(tester).word, 'Email');
        expect(hill(tester).hidden, isFalse);
        // The crest sits 20 above the keyboard: it never covers him.
        expect(hill(tester).crest, 852 - 336 - 20);
        final width = hill(tester).width, crest = hill(tester).crest;
        final form = tester.getRect(find.byType(SingleChildScrollView));
        expect(form.top, 56);

        await tester.tapAt(const Offset(200, 300));
        await keyboard(0);
        expect(hill(tester).awake, isFalse);
        expect(hill(tester).word, isNull);
        expect(hill(tester).crest, crest, reason: 'the hill stays put');
        expect(hill(tester).width, width, reason: 'he is never resized');

        await tester.tap(find.byType(TextField));
        await keyboard(336);
        expect(hill(tester).awake, isTrue);
        expect(hill(tester).word, 'Email');
        expect(hill(tester).width, width);

        // A keyboard taller than before lifts the hill with it.
        await keyboard(380);
        expect(hill(tester).crest, 852 - 380 - 20);
        await keyboard(0);
        await tester.tap(find.bySemanticsLabel('Back'));
        await settle(tester);
      });

      testWidgets('on iPhone SE he still shows, clear of the form, with his '
          'face above the keyboard', (tester) async {
        tester.view.physicalSize = const Size(375, 667);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        // The SE's keyboards, letters and numbers, are 216 tall.
        Future<void> keyboardUp() async {
          tester.view.viewInsets = const FakeViewPadding(bottom: 216);
          await settle(tester);
        }

        void clear() {
          final h = hill(tester);
          final form = tester.getRect(find.byType(Column).first);
          final head = h.crest + WispHill.sink - WispHill.headRise * h.width;
          final mouth = h.crest + WispHill.sink - WispHill.mouthRise * h.width;
          expect(h.hidden, isFalse);
          expect(head, greaterThanOrEqualTo(form.bottom));
          expect(mouth, lessThan(667 - 216));
        }

        final s = make(memory: true);
        await pump(tester, s.auth);
        await tester.tap(find.text('Continue with email'));
        await keyboardUp();
        clear();
        expect(hill(tester).word, 'Email');
        // The code step too.
        tester.view.viewInsets = FakeViewPadding.zero;
        await tester.tap(find.bySemanticsLabel('Back'));
        await settle(tester);
        await toCode(tester, 'kay@email.com');
        await tester.tap(find.byType(TextField));
        await keyboardUp();
        expect(hill(tester).awake, isTrue);
        clear();
        expect(hill(tester).word, 'Code');
        tester.view.viewInsets = FakeViewPadding.zero;
        for (var i = 0; i < 2; i++) {
          await tester.tap(find.bySemanticsLabel('Back'));
          await settle(tester);
        }
      });

      testWidgets('a bad email shows its message', (tester) async {
        final s = make(memory: true);
        await pump(tester, s.auth);
        await tester.tap(find.text('Continue with email'));
        await settle(tester);
        await tester.enterText(find.byType(TextField), 'alex@email');
        await tester.pump();
        await tester.tap(find.text('Send code'));
        await settle(tester);
        // Wisp says it; screen readers hear today's full line.
        expect(hill(tester).word, 'Check that email?');
        expect(hill(tester).error, isTrue);
        expect(find.text('Check your email address.'), findsNothing);
        expect(
          find.bySemanticsLabel('Check your email address.'),
          findsOneWidget,
        );
        await tester.tap(find.bySemanticsLabel('Back'));
        await settle(tester);
      });

      testWidgets('with large text Wisp hides and the red line shows', (
        tester,
      ) async {
        tester.platformDispatcher.textScaleFactorTestValue = 1.6;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final s = make(memory: true);
        await pump(tester, s.auth);
        await tester.tap(find.text('Continue with email'));
        await settle(tester);
        await tester.enterText(find.byType(TextField), 'alex@email');
        await tester.pump();
        await tester.tap(find.text('Send code'));
        await settle(tester);
        expect(hill(tester).hidden, isTrue);
        expect(hill(tester).word, isNull);
        expect(find.text('Check your email address.'), findsOneWidget);
        await tester.tap(find.bySemanticsLabel('Back'));
        await settle(tester);
      });

      testWidgets('linking: when the first code doesn\'t send, Wisp says '
          'so and nothing says it was sent', (tester) async {
        final s = make(memory: true);
        s.creds.claims = {'email': 'alex@email.com', 'email_verified': false};
        s.api
          ..identifyErrors.add(_notExist)
          ..sendErrors.add(const LogtoApiException(500, 'internal'));
        await pump(tester, s.auth);
        await tester.tap(find.text('Continue with Apple'));
        await settle(tester);
        expect(find.text('Link Apple to your account'), findsOneWidget);
        expect(hill(tester).word, "It didn't send.");
        expect(hill(tester).awake, isTrue, reason: 'eyes open');
        expect(tester.testTextInput.isVisible, isFalse, reason: 'no keyboard');
        expect(
          find.textContaining('We sent', findRichText: true),
          findsNothing,
        );
        expect(find.textContaining('Code sent'), findsNothing);
        expect(
          find.text('We’ll send a code to alex@email.com.', findRichText: true),
          findsOneWidget,
        );
        expect(find.text('Send code'), findsOneWidget);

        await tester.tap(find.text('Send code'));
        await settle(tester);
        expect(
          find.text('We sent a code to alex@email.com.', findRichText: true),
          findsOneWidget,
        );
        expect(hill(tester).word, isNot("It didn't send."));
        await tester.tap(find.bySemanticsLabel('Back'));
        await settle(tester);
      });

      testWidgets(
        'a wrong code says so without the code; Back goes one step back, '
        'then quietly to the sign-in buttons',
        (tester) async {
          final s = make(memory: true);
          await pump(tester, s.auth);
          await toCode(tester, 'alex@email.com');
          expect(hill(tester).word, 'Code', reason: 'boxes in use');
          expect(hill(tester).awake, isTrue);
          s.api.checkErrors.add(
            const LogtoApiException(400, 'verification_code.code_mismatch'),
          );
          await tester.enterText(find.byType(TextField), '482691');
          await settle(tester);
          expect(hill(tester).word, 'Wrong code.');
          expect(
            find.bySemanticsLabel('Wrong code. Try again.'),
            findsOneWidget,
          );
          expect(find.textContaining('482'), findsNothing);

          await tester.tap(find.bySemanticsLabel('Back'));
          await settle(tester);
          expect(find.text('What’s your email?'), findsOneWidget);
          expect(find.text('alex@email.com'), findsOneWidget, reason: 'kept');

          await tester.tap(find.bySemanticsLabel('Back'));
          await settle(tester);
          expect(find.text('Continue with email'), findsOneWidget);
          expect(s.auth.status, AuthStatus.unauthenticated);
          expect(s.auth.signInIssue, isNull);
          expect(s.auth.busy, isNull);
        },
      );

      testWidgets('a new email picks a username; "Already have an account?" '
          'then Google signs in with Google and makes no email account', (
        tester,
      ) async {
        final s = make(memory: true);
        s.api.identifyErrors.addAll([
          const LogtoApiException(404, 'user.user_not_exist'),
          _missingUsername,
        ]);
        await pump(tester, s.auth);
        await toCode(tester, 'typo@email.com');
        await tester.enterText(find.byType(TextField), '123456');
        await settle(tester);
        expect(find.byType(UsernameView), findsOneWidget);
        expect(find.text('Use another account'), findsNothing);

        await tester.tap(find.text('Already have an account?'));
        await settle(tester);
        expect(find.text('Find your account'), findsOneWidget);
        expect(find.text('Continue with Apple'), findsOneWidget);

        s.api.calls.clear();
        await tester.tap(find.text('Continue with Google'));
        await settle(tester);
        expect(s.auth.status, AuthStatus.authenticated);
        expect(s.api.calls, contains('verify google-id'));
        expect(s.api.calls, isNot(contains(startsWith('username'))));
      });

      testWidgets('"Use another email" goes back to an empty email screen', (
        tester,
      ) async {
        final s = make(memory: true);
        s.api.identifyErrors.addAll([
          const LogtoApiException(404, 'user.user_not_exist'),
          _missingUsername,
        ]);
        await pump(tester, s.auth);
        await toCode(tester, 'typo@email.com');
        await tester.enterText(find.byType(TextField), '123456');
        await settle(tester);
        await tester.tap(find.text('Already have an account?'));
        await settle(tester);
        await tester.tap(find.text('Use another email'));
        await settle(tester);
        expect(find.text('What’s your email?'), findsOneWidget);
        expect(find.text('typo@email.com'), findsNothing);
        expect(s.auth.usernamePrompt, isNull);
        await tester.tap(find.bySemanticsLabel('Back'));
        await settle(tester);
        expect(s.auth.busy, isNull);
      });

      testWidgets('after the app closed mid sign-in, the email comes back '
          'with a note', (tester) async {
        final s = make(memory: true);
        await s.auth.nativeStore.saveEmailDraft('alex@email.com');
        await pump(tester, s.auth);
        await tester.tap(find.text('Continue with email'));
        await settle(tester);
        expect(find.text('alex@email.com'), findsOneWidget);
        expect(
          find.text('Let’s send you a new code. Use the newest email.'),
          findsOneWidget,
        );
        await tester.tap(find.bySemanticsLabel('Back'));
        await settle(tester);
        expect(await s.auth.nativeStore.emailDraft(), isNull);
      });
    });
  });
}
