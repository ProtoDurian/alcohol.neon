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

/// Runs the code screen for linking [method] to the account of [email]
/// (unverified by Apple or Google). It sends codes and checks one on
/// [session]; completes once [EmailCodeSession.check] accepted a code, and
/// throws [SocialCancelled] on Back.
typedef LinkCodeAsker =
    Future<void> Function(
      SocialMethod method,
      String email,
      EmailCodeSession session,
    );

/// A finished native sign-in.
typedef NativeSignInOutcome = ({
  /// Logto's callback URL with the `code` the SDK swaps for tokens.
  Uri callback,

  /// An existing account was linked to this Apple or Google identity now.
  bool linked,

  /// The link waited for an email code (Apple or Google had not verified
  /// the email).
  bool linkedByCode,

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
    required LinkCodeAsker askLinkCode,
  }) async {
    final api = _newApi();
    await api.open(authorizeUrl);
    final connector = await api.connectorId(method.name);
    await api.start('SignIn');

    final String verificationId;
    final String account;
    final String idToken;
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
        idToken = apple.identityToken;
        account = 'apple:${_subject(idToken)}';
      case SocialMethod.google:
        idToken = await _credentials.google(_googleServerClientId);
        // Logto's One Tap check: the same random value as cookie and field.
        final csrf = _random();
        api.setCookie('g_csrf_token', csrf);
        verificationId = await api.verifySocial(connector, {
          'credential': idToken,
          'g_csrf_token': csrf,
        });
        account = 'google:${_subject(idToken)}';
    }

    var linked = false, byCode = false;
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
      } else if (unverifiedEmail(idToken) case final email?) {
        // Logto drops an email Apple or Google did not verify, so it can't
        // tell whether an account has it: a code to that email proves it
        // first. Logto adds the identity only to the user the code signed
        // in; with no such account, a new one as usual.
        final session = EmailCodeSession(api, linking: true);
        await askLinkCode(method, email, session);
        if (session.hasAccount) {
          await api.addSocialIdentity(verificationId);
          linked = byCode = true;
        } else {
          await _register(api, verificationId, account, askUsername);
        }
      } else {
        await _register(api, verificationId, account, askUsername);
      }
    }

    return (
      callback: await api.submit(),
      linked: linked,
      linkedByCode: byCode,
      appleCode: appleCode,
    );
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
    await askUsername(_usernameRequest(api, account));
  }

  static UsernameRequest _usernameRequest(ExperienceApi api, String account) =>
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
      });

  /// Signs in with a code emailed by Logto, for the SDK's [authorizeUrl].
  ///
  /// [askCode] runs the email and code screens. It gets `open`, which starts
  /// a Logto session (one serves every code until Logto ends it), and
  /// returns the session whose code [EmailCodeSession.check] accepted; it
  /// throws [SocialCancelled] when the user leaves. An unknown email then
  /// registers after [askUsername], which may throw [EmailStartOver] to go
  /// back to the email screen.
  Future<Uri> runEmail(
    Uri authorizeUrl, {
    required Future<EmailCodeSession> Function(
      Future<EmailCodeSession> Function() open,
    )
    askCode,
    required UsernameAsker askUsername,
  }) async {
    Future<EmailCodeSession> open() async {
      final api = _newApi();
      await api.open(authorizeUrl);
      await api.start('SignIn');
      return EmailCodeSession(api);
    }

    while (true) {
      final session = await askCode(open);
      if (session._needsUsername) {
        try {
          await askUsername(
            _usernameRequest(session._api, 'email:${session.email}'),
          );
        } on EmailStartOver {
          continue;
        }
      }
      return session._api.submit();
    }
  }

  static String _random() {
    final r = Random.secure();
    return base64Url
        .encode(List<int>.generate(16, (_) => r.nextInt(256)))
        .replaceAll('=', '');
  }

  /// The email of an Apple or Google ID token when the provider did not
  /// verify it; null for none, a verified one, or Apple's Hide My Email
  /// (it never matches an account). Read unverified: Logto checks the token
  /// and the code proves the email.
  static String? unverifiedEmail(String jwt) {
    try {
      final payload = jwt.split('.')[1];
      final claims =
          jsonDecode(
                utf8.decode(base64Url.decode(base64Url.normalize(payload))),
              )
              as Map<String, dynamic>;
      final email = claims['email'];
      if (email is! String || email.isEmpty) return null;
      // Apple sends booleans as strings.
      bool yes(Object? v) => v == true || v == 'true';
      if (yes(claims['email_verified'])) return null;
      if (yes(claims['is_private_email']) ||
          email.toLowerCase().endsWith('@privaterelay.appleid.com')) {
        return null;
      }
      return email;
    } catch (_) {
      return null;
    }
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

/// "Use another email" on the username screen: back to an empty email
/// screen; Logto makes no account.
class EmailStartOver implements Exception {
  /// Shows the hidden Apple email endings under the field.
  final bool hint;
  const EmailStartOver({this.hint = false});
}

/// How sending an email code went.
enum CodeSend {
  sent,

  /// Logto refused the address.
  invalid,

  /// 10 codes to this address in 10 minutes.
  tooMany,

  /// 100 wrong codes in an hour: email sign-in is off for an hour.
  locked,

  offline,
  failed,

  /// Logto's session ended (it lasts an hour): start a new one.
  expired,
}

/// How checking an email code went.
enum CodeCheck {
  /// Right: the user is known, or registers after choosing a username.
  ok,
  wrong,

  /// Older than 10 minutes, or Logto's session ended.
  expired,

  /// 10 wrong tries on this code.
  tooManyTries,

  /// 100 wrong codes in an hour.
  locked,

  offline,
  failed,
}

/// One email sign-in's Logto session: send codes, check one.
class EmailCodeSession {
  final ExperienceApi _api;

  /// Proves an email to link Apple or Google to its account: an unknown
  /// email makes no account here (see [hasAccount]).
  final bool linking;
  EmailCodeSession(this._api, {this.linking = false});

  /// Linking: the accepted code signed in an existing account.
  bool hasAccount = false;

  /// The address the newest code went to.
  String? email;
  String? _verificationId;

  /// The accepted code's verification; a retry after it skips the check,
  /// as Logto uses a code up.
  String? _verified;
  bool _identified = false;
  bool _registering = false;
  bool _needsUsername = false;

  /// Whether Logto's session ended, so this one can do nothing more.
  bool gone = false;

  /// Sends a new code to [address]; the last code stops working.
  Future<CodeSend> send(String address) async {
    try {
      _verificationId = await _api.sendEmailCode(address);
      email = address;
      _verified = null;
      _identified = false;
      _needsUsername = false;
      return CodeSend.sent;
    } on LogtoApiException catch (e) {
      return switch (e.code) {
        'request.message_rate_limited' ||
        'connector.rate_limit_exceeded' => CodeSend.tooMany,
        'session.verification_blocked_too_many_attempts' => CodeSend.locked,
        _ when _sessionEnded(e) => _end(CodeSend.expired),
        _ when e.code.startsWith('guard.') => CodeSend.invalid,
        _ => CodeSend.failed,
      };
    } catch (e) {
      return isOffline(e) ? CodeSend.offline : CodeSend.failed;
    }
  }

  /// Checks [code] (6 digits) and identifies the user. After [CodeCheck.ok]
  /// the sign-in goes on by itself.
  Future<CodeCheck> check(String code) async {
    final address = email, id = _verificationId;
    if (address == null || id == null) return CodeCheck.expired;
    try {
      _verified ??= await _api.verifyEmailCode(address, id, code);
    } on LogtoApiException catch (e) {
      return switch (e.code) {
        'verification_code.code_mismatch' => CodeCheck.wrong,
        'verification_code.exceed_max_try' => CodeCheck.tooManyTries,
        'session.verification_blocked_too_many_attempts' => CodeCheck.locked,
        'verification_code.expired' ||
        'verification_code.not_found' ||
        'session.verification_session_not_found' => CodeCheck.expired,
        _ when _sessionEnded(e) => _end(CodeCheck.expired),
        _ => CodeCheck.failed,
      };
    } catch (e) {
      return isOffline(e) ? CodeCheck.offline : CodeCheck.failed;
    }
    try {
      if (!_identified) await _identify(_verified!);
      return CodeCheck.ok;
    } on LogtoApiException catch (e) {
      return _sessionEnded(e) ? _end(CodeCheck.expired) : CodeCheck.failed;
    } catch (e) {
      return isOffline(e) ? CodeCheck.offline : CodeCheck.failed;
    }
  }

  /// Signs the user in, or for an unknown email switches to registering,
  /// which needs a username before Logto makes the account.
  Future<void> _identify(String verificationId) async {
    try {
      // A retry after the switch to registering goes straight on.
      if (_registering) {
        throw const LogtoApiException(404, 'user.user_not_exist');
      }
      await _api.identify(verificationId: verificationId);
      hasAccount = true;
    } on LogtoApiException catch (e) {
      if (e.code != 'user.user_not_exist') rethrow;
      if (linking) {
        _identified = true;
        return;
      }
      if (!_registering) await _api.changeEvent('Register');
      _registering = true;
      try {
        await _api.identify(verificationId: verificationId);
      } on LogtoApiException catch (e) {
        final missing = e.data is Map
            ? (e.data as Map)['missingProfile']
            : null;
        if (e.code != 'user.missing_profile' ||
            missing is! List ||
            !missing.contains('username')) {
          rethrow;
        }
        _needsUsername = true;
      }
    }
    _identified = true;
  }

  static bool _sessionEnded(LogtoApiException e) =>
      e.code == 'session.not_found' ||
      e.code == 'session.interaction_not_found';

  T _end<T>(T result) {
    gone = true;
    return result;
  }
}

/// Whether [e] means the phone got no answer: offline, a dropped
/// connection or a timeout.
bool isOffline(Object e) => e is http.ClientException || e is TimeoutException;
