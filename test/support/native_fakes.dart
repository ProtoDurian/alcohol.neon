// Fakes for the native sign-in: Logto's Experience API and the phone's
// Apple and Google sheets.
import 'dart:async';
import 'dart:convert';

import 'package:alcohol_neon/auth/native/experience_api.dart';
import 'package:alcohol_neon/auth/native/native_sign_in_store.dart';
import 'package:alcohol_neon/auth/native/social_credentials.dart';

const redirect = 'cloud.durian.pichu.alcohol.neon.app://callback';

/// An unsigned JWT with [sub] and any other [claims]: enough for the draft
/// key and the email check.
String jwt(String sub, [Map<String, Object?> claims = const {}]) =>
    'h.${base64Url.encode(utf8.encode(jsonEncode({'sub': sub, ...claims}))).replaceAll('=', '')}.s';

/// Records every call; [identifyErrors] answers identify calls in order.
class FakeApi implements ExperienceApi {
  final calls = <String>[];
  final cookies = <String, String>{};
  final verified = <Map<String, Object?>>[];
  final identifyErrors = <Object?>[];
  final usernameErrors = <Object?>[];
  String? event;
  Object? openError;

  @override
  Future<void> open(Uri authorizeUrl) async {
    calls.add('open $authorizeUrl');
    if (openError != null) throw openError!;
  }

  @override
  Future<String> connectorId(String target) async => '$target-id';
  @override
  Future<void> start(String event) async {
    this.event = event;
    calls.add('start $event');
  }

  @override
  Future<void> changeEvent(String event) async {
    this.event = event;
    calls.add('event $event');
  }

  @override
  Future<({String verificationId, Uri authorizationUri})> socialAuthorization(
    String connectorId, {
    required String state,
    required String redirectUri,
  }) async {
    calls.add('authorization $connectorId');
    return (
      verificationId: 'v-apple',
      authorizationUri: Uri.parse(
        'https://appleid.apple.com/auth/authorize?nonce=N0NCE&state=$state',
      ),
    );
  }

  /// Errors [sendEmailCode] and [verifyEmailCode] throw, oldest first.
  final sendErrors = <Object?>[];
  final checkErrors = <Object?>[];
  int _sends = 0;

  /// Hold a send, a code check or a username save until completed.
  Completer<void>? sendGate, checkGate, usernameGate;

  @override
  Future<String> sendEmailCode(String email) async {
    calls.add('send $email');
    await sendGate?.future;
    if (sendErrors.isNotEmpty) {
      final error = sendErrors.removeAt(0);
      if (error != null) throw error;
    }
    return 'v-email-${++_sends}';
  }

  @override
  Future<String> verifyEmailCode(
    String email,
    String verificationId,
    String code,
  ) async {
    calls.add('check $verificationId $code');
    await checkGate?.future;
    if (checkErrors.isNotEmpty) {
      final error = checkErrors.removeAt(0);
      if (error != null) throw error;
    }
    return verificationId;
  }

  @override
  void setCookie(String name, String value) => cookies[name] = value;

  @override
  Future<String> verifySocial(
    String connectorId,
    Map<String, Object?> connectorData, {
    String? verificationId,
  }) async {
    verified.add({...connectorData, 'verificationId': ?verificationId});
    calls.add('verify $connectorId');
    return verificationId ?? 'v-google';
  }

  @override
  Future<void> identify({
    String? verificationId,
    bool linkSocial = false,
  }) async {
    calls.add(
      'identify ${verificationId ?? '-'}${linkSocial ? ' link' : ''} ($event)',
    );
    if (identifyErrors.isNotEmpty) {
      final e = identifyErrors.removeAt(0);
      if (e != null) throw e;
    }
  }

  @override
  Future<void> setUsername(String username) async {
    calls.add('username $username');
    await usernameGate?.future;
    if (usernameErrors.isNotEmpty) {
      final e = usernameErrors.removeAt(0);
      if (e != null) throw e;
    }
  }

  @override
  Future<void> addSocialIdentity(String verificationId) async {
    calls.add('add social $verificationId');
  }

  @override
  Future<Uri> submit() async {
    calls.add('submit');
    return Uri.parse('$redirect?code=c0de&state=s');
  }
}

class FakeCredentials implements SocialCredentials {
  String? nonce;
  Object? error;
  String? givenName = 'Alex', familyName = 'Tan';

  /// Extra ID token claims, such as an email.
  Map<String, Object?> claims = const {};

  /// Whether Apple's sheet was shown.
  bool asked = false;

  /// Holds the sheet "open" until completed.
  Completer<void>? gate;

  @override
  Future<AppleCredential> apple({String? nonce, bool scopes = true}) async {
    asked = true;
    this.nonce = nonce;
    await gate?.future;
    if (error != null) throw error!;
    return AppleCredential(
      identityToken: jwt('apple-sub', claims),
      authorizationCode: 'apple-code',
      givenName: givenName,
      familyName: familyName,
    );
  }

  @override
  Future<String> google(String serverClientId) async {
    await gate?.future;
    if (error != null) throw error!;
    return jwt('google-sub', claims);
  }
}

/// [NativeSignInStore] in memory, for widget tests (no file IO).
class MemoryStore implements NativeSignInStore {
  final values = <String, Object>{};

  @override
  Future<String> draft(String account) async =>
      values['draft:$account'] as String? ?? '';

  @override
  Future<void> saveDraft(String account, String text) async => text.isEmpty
      ? values.remove('draft:$account')
      : values['draft:$account'] = text;

  @override
  Future<String?> emailDraft({DateTime? now}) async =>
      values['email'] as String?;

  @override
  Future<void> saveEmailDraft(String? email, {DateTime? at}) async =>
      email == null ? values.remove('email') : values['email'] = email;

  @override
  Future<bool> signedInWithApple(String userId) async =>
      values['apple:$userId'] == true;

  @override
  Future<void> markSignedInWithApple(String userId) async =>
      values['apple:$userId'] = true;

  @override
  Future<bool> signedInInApp() async => values['inApp'] == true;

  @override
  Future<void> saveSignedInInApp(bool inApp) async =>
      inApp ? values['inApp'] = true : values.remove('inApp');
}
