import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import 'experience_api.dart';
import 'social_credentials.dart';

enum SocialMethod { apple, google }

/// How saving a new user's username went.
enum UsernameSave {
  saved,

  /// Someone else has it.
  taken,

  /// Logto refused the format.
  invalid,

  /// No answer; the draft stays and the same save may be tried again.
  offline,

  /// The sign-in is no longer valid; start again from the sign-in choices.
  expired,
}

/// A new user must pick a username before Logto creates the account.
class UsernameRequest {
  /// Who is signing in, such as `apple:<subject>`, so a draft is restored
  /// only for the same account.
  final String account;

  /// Saves [name] and creates the account. Call again after `offline`.
  final Future<UsernameSave> Function(String name) save;

  const UsernameRequest(this.account, this.save);
}

/// Shows the username screen for [request]. Completes after a save returned
/// [UsernameSave.saved]; throws [SocialCancelled] when the user picks another
/// account, and [UsernameExpired] after [UsernameSave.expired].
typedef UsernameAsker = Future<void> Function(UsernameRequest request);

class UsernameExpired implements Exception {
  const UsernameExpired();
}

/// A finished native sign-in.
typedef NativeSignInOutcome = ({
  /// Logto's callback URL with the `code` the SDK swaps for tokens.
  Uri callback,

  /// An existing account was linked to this Apple or Google identity now.
  bool linked,

  /// Apple's one-use code, for zinc to swap for Apple's refresh token.
  String? appleCode,
});

/// Signs in with the phone's Apple or Google sheet and Logto's Experience
/// API (research option B): Logto checks the Apple or Google ID token and
/// still issues our tokens, so the Logto SDK finishes the sign-in as if its
/// browser page had.
class NativeSignIn {
  final ExperienceApi Function() _newApi;
  final SocialCredentials _credentials;
  final String _redirectUri;
  final String _googleServerClientId;

  NativeSignIn({
    required ExperienceApi Function() api,
    required SocialCredentials credentials,
    required String redirectUri,
    required String googleServerClientId,
  }) : _newApi = api,
       _credentials = credentials,
       _redirectUri = redirectUri,
       _googleServerClientId = googleServerClientId;

  /// The app's own clients: plain HTTP to [endpoint], the phone's sheets.
  factory NativeSignIn.device({
    required String endpoint,
    required String redirectUri,
    required String googleServerClientId,
    Map<String, String> connectorIds = const {},
  }) => NativeSignIn(
    api: () => HttpExperienceApi(
      endpoint: endpoint,
      redirectUri: redirectUri,
      client: http.Client(),
      connectorIds: connectorIds,
    ),
    credentials: const DeviceSocialCredentials(),
    redirectUri: redirectUri,
    googleServerClientId: googleServerClientId,
  );

  /// Whether [method] can sign in natively here. Google needs the web client
  /// ID Logto's connector uses.
  bool supports(SocialMethod method) =>
      method == SocialMethod.apple || _googleServerClientId.isNotEmpty;

  /// Shows Apple's sheet once to confirm disconnecting Apple, such as before
  /// deleting the account; Apple's fresh one-use code, or null when the
  /// user dismissed it or Apple is unavailable.
  Future<String?> confirmApple() async {
    try {
      return (await _credentials.apple(scopes: false)).authorizationCode;
    } catch (_) {
      return null;
    }
  }

  /// Runs a sign-in for the SDK's [authorizeUrl] and returns Logto's
  /// callback. Throws [SocialCancelled] when the user backs out.
  Future<NativeSignInOutcome> run(
    SocialMethod method,
    Uri authorizeUrl, {
    required UsernameAsker askUsername,
  }) async {
    final api = _newApi();
    await api.open(authorizeUrl);
    final connector = await api.connectorId(method.name);
    await api.start('SignIn');

    final String verificationId;
    final String account;
    String? appleCode;
    switch (method) {
      case SocialMethod.apple:
        final created = await api.socialAuthorization(
          connector,
          state: _random(),
          redirectUri: _redirectUri,
        );
        final nonce = created.authorizationUri.queryParameters['nonce'];
        final apple = await _credentials.apple(nonce: nonce);
        appleCode = apple.authorizationCode;
        final name = {
          'firstName': ?apple.givenName,
          'lastName': ?apple.familyName,
        };
        verificationId = await api.verifySocial(connector, {
          'id_token': apple.identityToken,
          // Apple sends the name once, outside the signed token; never the
          // email, which Logto takes only from the token.
          if (name.isNotEmpty) 'user': jsonEncode({'name': name}),
        }, verificationId: created.verificationId);
        account = 'apple:${_subject(apple.identityToken)}';
      case SocialMethod.google:
        final idToken = await _credentials.google(_googleServerClientId);
        // Logto's One Tap check: the same random value as cookie and field.
        final csrf = _random();
        api.setCookie('g_csrf_token', csrf);
        verificationId = await api.verifySocial(connector, {
          'credential': idToken,
          'g_csrf_token': csrf,
        });
        account = 'google:${_subject(idToken)}';
    }

    var linked = false;
    try {
      await api.identify(verificationId: verificationId);
    } on LogtoApiException catch (e) {
      if (e.code != 'user.identity_not_exist') rethrow;
      final data = e.data;
      if (data is Map && data['relatedUser'] != null) {
        // Same verified email as an existing account: link it (the tenant
        // links automatically, as its own sign-in page would).
        await api.changeEvent('SignIn');
        await api.identify(verificationId: verificationId, linkSocial: true);
        linked = true;
      } else {
        await _register(api, verificationId, account, askUsername);
      }
    }

    return (callback: await api.submit(), linked: linked, appleCode: appleCode);
  }

  Future<void> _register(
    ExperienceApi api,
    String verificationId,
    String account,
    UsernameAsker askUsername,
  ) async {
    await api.changeEvent('Register');
    try {
      await api.identify(verificationId: verificationId);
      return;
    } on LogtoApiException catch (e) {
      final missing = e.data is Map ? (e.data as Map)['missingProfile'] : null;
      if (e.code != 'user.missing_profile' ||
          missing is! List ||
          !missing.contains('username')) {
        rethrow;
      }
    }
    await askUsername(
      UsernameRequest(account, (name) async {
        try {
          await api.setUsername(name);
          await api.identify();
          return UsernameSave.saved;
        } on LogtoApiException catch (e) {
          if (e.code == 'user.username_already_in_use') {
            return UsernameSave.taken;
          }
          if (e.status == 400 && e.code.startsWith('guard.')) {
            return UsernameSave.invalid;
          }
          return UsernameSave.expired;
        } catch (e) {
          if (isOffline(e)) return UsernameSave.offline;
          return UsernameSave.expired;
        }
      }),
    );
  }

  static String _random() {
    final r = Random.secure();
    return base64Url
        .encode(List<int>.generate(16, (_) => r.nextInt(256)))
        .replaceAll('=', '');
  }

  /// The `sub` of an ID token, unverified (Logto verifies the token; this
  /// only keys the local username draft).
  static String _subject(String jwt) {
    try {
      final payload = jwt.split('.')[1];
      final json = utf8.decode(base64Url.decode(base64Url.normalize(payload)));
      return (jsonDecode(json) as Map<String, dynamic>)['sub'] as String;
    } catch (_) {
      return 'unknown';
    }
  }
}

/// Whether [e] means the phone got no answer: offline, a dropped
/// connection or a timeout.
bool isOffline(Object e) => e is http.ClientException || e is TimeoutException;
