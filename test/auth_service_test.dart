// AuthService.signIn error classification: a dismissed login sheet
// (PlatformException CANCELED from flutter_web_auth_2, rethrown unwrapped by
// logto_dart_sdk) is benign; anything else is a real failure.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:airwallex_payment_flutter/types/environment.dart';
import 'package:alcohol_neon/auth/auth_service.dart';
import 'package:alcohol_neon/auth/session_storage.dart';
import 'package:alcohol_neon/config/app_config.dart';
import 'package:alcohol_neon/config/landscape.dart';
import 'package:alcohol_neon/core/error_words.dart';
import 'package:alcohol_neon/core/problem.dart';
import 'package:logto_dart_sdk/logto_dart_sdk.dart';

/// What flutter_web_auth_2 throws when the user closes the system login sheet
/// (ASWebAuthenticationSession on iOS / Custom Tab on Android).
final _cancel = PlatformException(
  code: 'CANCELED',
  message: 'User canceled login',
);

/// Stands in for the real Logto SDK client: [signIn] throws [signInError] if
/// set (else "succeeds"), blocks on [signInGate] when set, and — like the real
/// SDK — throws `isLoadingError` on a re-entrant call. No method touches
/// platform channels.
class _FakeLogtoClient extends LogtoClient {
  _FakeLogtoClient({required super.config, this.signInError});

  Object? signInError;
  Object? isAuthenticatedError;
  Object? getAccessTokenError;
  Completer<AccessToken?>? accessTokenGate;
  Completer<void>? signInGate;
  bool signOutCalled = false;
  Completer<void>? signOutGate;
  bool _authed = false;
  bool _signingIn = false;

  /// Seeds a stored session, as if a previous run had signed in (the keychain
  /// survives reinstalls, so bootstrap can find one on a fresh install).
  void seedStoredSession() => _authed = true;

  @override
  Future<AccessToken?> getAccessToken({
    String? resource,
    String? organizationId,
  }) async {
    final error = getAccessTokenError;
    if (error != null) throw error;
    return accessTokenGate?.future;
  }

  @override
  Future<bool> get isAuthenticated async {
    final error = isAuthenticatedError;
    if (error != null) throw error;
    return _authed;
  }

  @override
  Future<void> signOut([String? redirectUri]) async {
    signOutCalled = true;
    // The real SDK revokes over the network before it clears storage.
    await signOutGate?.future;
    _authed = false;
  }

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
    if (_signingIn) {
      // Mirrors logto_client.dart:202-205.
      throw LogtoAuthException(
        LogtoAuthExceptions.isLoadingError,
        'Already signing in...',
      );
    }
    final error = signInError;
    if (error != null) throw error;
    _signingIn = true;
    try {
      final gate = signInGate;
      if (gate != null) await gate.future;
      _authed = true;
    } finally {
      _signingIn = false;
    }
  }
}

/// Mirrors the SDK's unexported `HttpRequestException` (matched structurally
/// by AuthService._isDeadSessionError): same type name, same statusCode field.
/// The device's saved storage (flutter_secure_storage in the app).
class _SavedStore implements LogtoStorageStrategy {
  final values = <String, String?>{};
  @override
  Future<String?> read({required String key}) async => values[key];
  @override
  Future<void> write({required String key, required String? value}) async =>
      values[key] = value;
  @override
  Future<void> delete({required String key}) async => values.remove(key);
}

class HttpRequestException implements Exception {
  final int statusCode;
  final dynamic body;
  HttpRequestException({required this.statusCode, this.body});
}

void main() {
  final config = AppConfig(
    landscape: Landscape.lapras,
    zincBaseUrl: Uri.parse('https://zinc.example.com'),
    logtoEndpoint: 'https://logto.example.com',
    logtoAppId: 'test-app-id',
    zincResource: '',
    airwallexEnv: Environment.demo,
    nfcTagBaseUrl: Uri.parse('https://t.lazytax.club/t/'),
  );

  _FakeLogtoClient makeClient({Object? signInError}) => _FakeLogtoClient(
    config: LogtoConfig(
      endpoint: config.logtoEndpoint,
      appId: config.logtoAppId,
    ),
    signInError: signInError,
  );

  test(
    'a dead stored session at startup lands signed out, not stuck loading',
    () async {
      // The iOS Keychain outlives an uninstall: a fresh install can boot with
      // a revoked refresh token, which the SDK surfaces as a LogtoAuthException
      // from isAuthenticated (Logto answers the refresh with 400).
      final client = makeClient();
      client.isAuthenticatedError = LogtoAuthException(
        LogtoAuthExceptions.authenticationError,
        'invalid_grant',
      );
      final auth = AuthService(config, client: client);
      await Future<void>.delayed(Duration.zero);

      expect(auth.status, AuthStatus.unauthenticated);
      expect(
        client.signOutCalled,
        isTrue,
        reason: 'stale tokens must be cleared so the next launch is clean',
      );
    },
  );

  test(
    'a dead session at token fetch flips to signed-out and clears tokens',
    () async {
      // isAuthenticated is storage-only, so a stale id_token sails through
      // bootstrap as "authenticated" — the dead session only surfaces when
      // getAccessToken must refresh and Logto answers 400 (SDK throws). That
      // throw froze the session bootstrap on the loader before this fix.
      final resourceConfig = AppConfig(
        landscape: Landscape.lapras,
        zincBaseUrl: Uri.parse('https://zinc.example.com'),
        logtoEndpoint: 'https://logto.example.com',
        logtoAppId: 'test-app-id',
        zincResource: 'https://api.zinc.example',
        airwallexEnv: Environment.demo,
        nfcTagBaseUrl: Uri.parse('https://t.lazytax.club/t/'),
      );
      final client = makeClient()..seedStoredSession();
      client.getAccessTokenError = LogtoAuthException(
        LogtoAuthExceptions.authenticationError,
        'invalid_grant',
      );
      final auth = AuthService(resourceConfig, client: client);
      await Future<void>.delayed(Duration.zero);
      expect(auth.status, AuthStatus.authenticated, reason: 'stale id_token');

      final token = await auth.zincAccessToken();

      expect(token, isNull);
      expect(auth.status, AuthStatus.unauthenticated);
      expect(client.signOutCalled, isTrue);
    },
  );

  test(
    'a 400 from the token endpoint (invalid_grant) also wipes the session',
    () async {
      // The SDK surfaces the actual Logto 400 as its (unexported)
      // HttpRequestException, NOT LogtoAuthException — the case seen on-device.
      final resourceConfig = AppConfig(
        landscape: Landscape.lapras,
        zincBaseUrl: Uri.parse('https://zinc.example.com'),
        logtoEndpoint: 'https://logto.example.com',
        logtoAppId: 'test-app-id',
        zincResource: 'https://api.zinc.example',
        airwallexEnv: Environment.demo,
        nfcTagBaseUrl: Uri.parse('https://t.lazytax.club/t/'),
      );
      final client = makeClient()..seedStoredSession();
      client.getAccessTokenError = HttpRequestException(
        statusCode: 400,
        body: 'invalid_grant',
      );
      final auth = AuthService(resourceConfig, client: client);
      await Future<void>.delayed(Duration.zero);

      expect(await auth.zincAccessToken(), isNull);
      expect(auth.status, AuthStatus.unauthenticated);
      expect(client.signOutCalled, isTrue);
    },
  );

  test(
    'a 5xx from the token endpoint keeps the session (server hiccup)',
    () async {
      final resourceConfig = AppConfig(
        landscape: Landscape.lapras,
        zincBaseUrl: Uri.parse('https://zinc.example.com'),
        logtoEndpoint: 'https://logto.example.com',
        logtoAppId: 'test-app-id',
        zincResource: 'https://api.zinc.example',
        airwallexEnv: Environment.demo,
        nfcTagBaseUrl: Uri.parse('https://t.lazytax.club/t/'),
      );
      final client = makeClient()..seedStoredSession();
      client.getAccessTokenError = HttpRequestException(
        statusCode: 503,
        body: 'try later',
      );
      final auth = AuthService(resourceConfig, client: client);
      await Future<void>.delayed(Duration.zero);

      await expectLater(auth.zincAccessToken(), throwsA(anything));
      expect(auth.status, AuthStatus.authenticated);
      expect(client.signOutCalled, isFalse);
    },
  );

  test('a non-terminal LogtoAuthException keeps the session', () async {
    final resourceConfig = AppConfig(
      landscape: Landscape.lapras,
      zincBaseUrl: Uri.parse('https://zinc.example.com'),
      logtoEndpoint: 'https://logto.example.com',
      logtoAppId: 'test-app-id',
      zincResource: 'https://api.zinc.example',
      airwallexEnv: Environment.demo,
      nfcTagBaseUrl: Uri.parse('https://t.lazytax.club/t/'),
    );
    final client = makeClient()..seedStoredSession();
    client.getAccessTokenError = LogtoAuthException(
      LogtoAuthExceptions.missingScopeError,
      'organizations scope is not specified',
    );
    final auth = AuthService(resourceConfig, client: client);
    await Future<void>.delayed(Duration.zero);

    await expectLater(auth.zincAccessToken(), throwsA(anything));
    expect(auth.status, AuthStatus.authenticated);
    expect(client.signOutCalled, isFalse);
  });

  test(
    'a transient token-fetch failure keeps the session (retryable)',
    () async {
      final resourceConfig = AppConfig(
        landscape: Landscape.lapras,
        zincBaseUrl: Uri.parse('https://zinc.example.com'),
        logtoEndpoint: 'https://logto.example.com',
        logtoAppId: 'test-app-id',
        zincResource: 'https://api.zinc.example',
        airwallexEnv: Environment.demo,
        nfcTagBaseUrl: Uri.parse('https://t.lazytax.club/t/'),
      );
      final client = makeClient()..seedStoredSession();
      client.getAccessTokenError = Exception('network unreachable');
      final auth = AuthService(resourceConfig, client: client);
      await Future<void>.delayed(Duration.zero);

      // A zinc call says "no answer", never "Please sign in again": that
      // card's button signs out a session that is still good.
      final r = await auth.makeApiClient().get('/x', (j) => j);
      final p = (r as Err<dynamic>).problem;
      expect(p.noAnswer, isTrue);
      expect(ErrorWords.of(p).scenario, isNot(ErrorScenario.signedOut));
      expect(auth.status, AuthStatus.authenticated);
      expect(client.signOutCalled, isFalse);
    },
  );

  testWidgets(
    'a token refresh that never answers gives up instead of hanging',
    (tester) async {
      // A stalled refresh used to hold every zinc request, and so the launch
      // loader, forever ("loads forever" on a bad connection).
      final resourceConfig = AppConfig(
        landscape: Landscape.lapras,
        zincBaseUrl: Uri.parse('https://zinc.example.com'),
        logtoEndpoint: 'https://logto.example.com',
        logtoAppId: 'test-app-id',
        zincResource: 'https://api.zinc.example',
        airwallexEnv: Environment.demo,
        nfcTagBaseUrl: Uri.parse('https://t.lazytax.club/t/'),
      );
      final client = makeClient()
        ..seedStoredSession()
        ..accessTokenGate = Completer<AccessToken?>();
      final auth = AuthService(resourceConfig, client: client);
      await tester.pump();

      Object? error;
      var done = false;
      auth.zincAccessToken().then<void>(
        (_) => done = true,
        onError: (Object e) {
          error = e;
          done = true;
        },
      );
      await tester.pump(const Duration(seconds: 25));

      expect(done, isTrue, reason: 'the refresh must time out');
      expect(error, isA<TimeoutException>());
      expect(auth.status, AuthStatus.authenticated, reason: 'retryable');
      expect(client.signOutCalled, isFalse);
    },
  );

  test(
    'an unexpected restore failure keeps the session and is retryable',
    () async {
      // E.g. launching offline: the stored session may be perfectly valid, so
      // it must NOT be wiped — surface a failure the user can retry instead.
      final client = makeClient();
      client.isAuthenticatedError = Exception('network unreachable');
      final auth = AuthService(config, client: client);
      await Future<void>.delayed(Duration.zero);

      expect(auth.status, AuthStatus.failed);
      expect(auth.lastError, isNotNull);
      expect(
        client.signOutCalled,
        isFalse,
        reason: 'a possibly-valid session must survive transient failures',
      );
    },
  );

  test(
    'cancelling the login sheet is benign: unauthenticated, no error',
    () async {
      final auth = AuthService(
        config,
        client: makeClient(signInError: _cancel),
      );
      await auth.signIn();
      expect(auth.status, AuthStatus.unauthenticated);
      expect(auth.lastError, isNull);
    },
  );

  test('a real exception still fails with a Problem', () async {
    final auth = AuthService(
      config,
      client: makeClient(
        signInError: LogtoAuthException(
          LogtoAuthExceptions.callbackUriValidationError,
          'invalid redirect uri',
        ),
      ),
    );
    await auth.signIn();
    expect(auth.status, AuthStatus.failed);
    expect(auth.lastError, isNotNull);
    expect(auth.lastError!.title, 'Sign-in failed');
  });

  test(
    'cancelling clears the error left by an earlier failed attempt',
    () async {
      final client = makeClient(signInError: Exception('boom'));
      final auth = AuthService(config, client: client);
      await auth.signIn();
      expect(auth.status, AuthStatus.failed);
      expect(auth.lastError, isNotNull);

      client.signInError = _cancel;
      await auth.signIn();
      expect(auth.status, AuthStatus.unauthenticated);
      expect(auth.lastError, isNull);
    },
  );

  test('a double-tap while a sign-in is in flight changes nothing', () async {
    final client = makeClient()..signInGate = Completer<void>();
    final auth = AuthService(config, client: client);
    await pumpEventQueue(); // let _bootstrap settle on unauthenticated

    final first = auth.signIn(); // in flight, blocked on the gate
    final before = auth.status;
    var notified = 0;
    auth.addListener(() => notified++);

    await auth.signIn(); // second tap → SDK throws isLoadingError
    expect(auth.status, before); // no flicker, and…
    expect(auth.status, isNot(AuthStatus.failed)); // …no full-screen error
    expect(auth.lastError, isNull);
    expect(notified, 0); // early return doesn't notify

    client.signInGate!.complete(); // first attempt finishes normally
    await first;
    expect(auth.status, AuthStatus.authenticated);
  });

  test('successful sign-in authenticates', () async {
    final auth = AuthService(config, client: makeClient());
    await auth.signIn();
    expect(auth.status, AuthStatus.authenticated);
    expect(auth.lastError, isNull);
  });

  test('isUserCancellation only matches cancel PlatformExceptions', () {
    expect(AuthService.isUserCancellation(_cancel), isTrue);
    expect(
      AuthService.isUserCancellation(PlatformException(code: 'USER_CANCELED')),
      isTrue,
    );
    expect(
      AuthService.isUserCancellation(PlatformException(code: 'OTHER')),
      isFalse,
    );
    expect(AuthService.isUserCancellation(Exception('boom')), isFalse);
  });

  test('isAlreadySigningIn only matches the SDK isLoadingError', () {
    expect(
      AuthService.isAlreadySigningIn(
        LogtoAuthException(
          LogtoAuthExceptions.isLoadingError,
          'Already signing in...',
        ),
      ),
      isTrue,
    );
    expect(
      AuthService.isAlreadySigningIn(
        LogtoAuthException(LogtoAuthExceptions.authenticationError, 'nope'),
      ),
      isFalse,
    );
    expect(AuthService.isAlreadySigningIn(_cancel), isFalse);
  });

  test(
    'sign-out deletes the saved session before the revoke call returns',
    () async {
      // Closing the app during the SDK's revoke call used to keep the saved
      // tokens, so the next launch opened signed in.
      final saved = _SavedStore();
      final storage = SessionStorage(saved);
      for (final key in SessionStorage.keys) {
        await storage.write(key: key, value: 'old-$key');
      }
      final client = makeClient()
        ..seedStoredSession()
        ..signOutGate = Completer<void>();
      final auth = AuthService(config, client: client, storage: storage);
      await Future<void>.delayed(Duration.zero);
      expect(auth.status, AuthStatus.authenticated);

      unawaited(auth.signOut());
      await Future<void>.delayed(Duration.zero);
      expect(client.signOutCalled, isTrue, reason: 'revoke still running');
      expect(saved.values, isEmpty);
      // This run can still revoke: the SDK reads the refresh token here.
      expect(
        await storage.read(key: 'logto_refresh_token'),
        'old-logto_refresh_token',
      );
      // A token refresh landing now must not save the old session again.
      await storage.write(key: 'logto_id_token', value: 'late');
      expect(saved.values, isEmpty);

      client.signOutGate!.complete();
      await auth.signIn();
      await storage.write(key: 'logto_id_token', value: 'new');
      expect(saved.values['logto_id_token'], 'new');
    },
  );

  test(
    'a zinc 401 on a token the SDK still trusts renews it with the SDK refresh',
    () async {
      // The phone's clock is behind, so the saved token still looks fresh to
      // logto_dart_sdk while zinc says it ran out. The real SDK client must
      // refresh it, keep the user signed in and save the rotated refresh token.
      const zinc = 'https://api.zinc.example';
      final resourceConfig = AppConfig(
        landscape: Landscape.lapras,
        zincBaseUrl: Uri.parse('https://zinc.example.com'),
        logtoEndpoint: 'https://logto.example.com',
        logtoAppId: 'test-app-id',
        zincResource: zinc,
        airwallexEnv: Environment.demo,
        nfcTagBaseUrl: Uri.parse('https://t.lazytax.club/t/'),
      );
      String b64(Object o) =>
          base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
      final saved = _SavedStore()
        ..values['logto_refresh_token'] = 'refresh-1'
        ..values['logto_id_token'] =
            '${b64({'alg': 'none'})}.${b64({'sub': 'u1', 'iss': 'x', 'aud': 'test-app-id', 'exp': 9999999999, 'iat': 1})}.c2ln'
        ..values['logto_access_token'] = jsonEncode({
          '@$zinc': {
            'token': 'old',
            'scope': '',
            'expiresAt': DateTime.now()
                .add(const Duration(hours: 1))
                .toUtc()
                .toIso8601String(),
          },
        });
      const json = {'content-type': 'application/json'};
      final grants = <Map<String, String>>[];
      final logto = MockClient((req) async {
        if (req.url.path.endsWith('openid-configuration')) {
          return http.Response(
            jsonEncode({
              'authorization_endpoint': 'https://logto.example.com/oidc/auth',
              'token_endpoint': 'https://logto.example.com/oidc/token',
              'end_session_endpoint':
                  'https://logto.example.com/oidc/session/end',
              'revocation_endpoint':
                  'https://logto.example.com/oidc/token/revocation',
              'jwks_uri': 'https://logto.example.com/oidc/jwks',
              'issuer': 'https://logto.example.com/oidc',
              'userinfo_endpoint': 'https://logto.example.com/oidc/me',
            }),
            200,
            headers: json,
          );
        }
        grants.add(req.bodyFields);
        return http.Response(
          jsonEncode({
            'access_token': 'new',
            'refresh_token': 'refresh-2',
            'scope': '',
            'expires_in': 3600,
          }),
          200,
          headers: json,
        );
      });
      await http.runWithClient(() async {
        final auth = AuthService(
          resourceConfig,
          storage: SessionStorage(saved),
        );
        await Future<void>.delayed(Duration.zero);
        expect(auth.status, AuthStatus.authenticated);
        // The plain SDK call keeps handing back the refused token.
        expect(await auth.zincAccessToken(), 'old');
        expect(grants, isEmpty);

        expect(await auth.renewZincAccessToken('old'), 'new');
        expect(grants.single['grant_type'], 'refresh_token');
        expect(grants.single['refresh_token'], 'refresh-1');
        expect(grants.single['resource'], zinc);
        expect(auth.status, AuthStatus.authenticated);
        expect(saved.values['logto_refresh_token'], 'refresh-2');
        expect(await auth.zincAccessToken(), 'new');
        // A refusal of a token already replaced asks Logto for nothing.
        expect(await auth.renewZincAccessToken('old'), 'new');
        expect(grants, hasLength(1));
        // zinc refusing even the fresh token: no second grant this minute.
        expect(await auth.renewZincAccessToken('new'), 'new');
        expect(grants, hasLength(1));
      }, () => logto);
    },
  );
}
