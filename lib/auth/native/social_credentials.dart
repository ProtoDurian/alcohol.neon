import 'dart:io' show Platform;

import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

/// The user closed the phone's Apple or Google sheet.
class SocialCancelled implements Exception {
  const SocialCancelled();
}

/// What Apple's sheet returns: the signed [identityToken], the one-use
/// [authorizationCode] (5 minutes) and, on the first sign-in only, the name.
class AppleCredential {
  final String identityToken;
  final String authorizationCode;
  final String? givenName;
  final String? familyName;
  const AppleCredential({
    required this.identityToken,
    required this.authorizationCode,
    this.givenName,
    this.familyName,
  });
}

/// The phone's own sign-in sheets: Apple's on iPhone, Google's Credential
/// Manager sheet on Android. Both throw [SocialCancelled] when dismissed.
abstract interface class SocialCredentials {
  /// Shows Apple's sheet; Apple stamps [nonce] into the identity token.
  /// [scopes] false asks for nothing (a confirmation, such as before delete).
  Future<AppleCredential> apple({String? nonce, bool scopes = true});

  /// Shows Google's account sheet; returns a Google ID token made for the
  /// web client [serverClientId] (the one in Logto's Google connector).
  Future<String> google(String serverClientId);
}

class DeviceSocialCredentials implements SocialCredentials {
  const DeviceSocialCredentials();

  @override
  Future<AppleCredential> apple({String? nonce, bool scopes = true}) async {
    try {
      final c = await SignInWithApple.getAppleIDCredential(
        scopes: scopes
            ? const [
                AppleIDAuthorizationScopes.email,
                AppleIDAuthorizationScopes.fullName,
              ]
            : const [],
        nonce: nonce,
      );
      final token = c.identityToken;
      if (token == null) throw StateError('Apple returned no identity token');
      return AppleCredential(
        identityToken: token,
        authorizationCode: c.authorizationCode,
        givenName: c.givenName,
        familyName: c.familyName,
      );
    } on SignInWithAppleAuthorizationException catch (e) {
      if (e.code == AuthorizationErrorCode.canceled) {
        throw const SocialCancelled();
      }
      rethrow;
    }
  }

  static Future<void>? _googleReady;

  @override
  Future<String> google(String serverClientId) async {
    final google = GoogleSignIn.instance;
    await (_googleReady ??= google.initialize(serverClientId: serverClientId));
    try {
      // A new sign-in each time: Credential Manager offers every account on
      // the phone, or offers to add one when there is none.
      await google.signOut();
      final account = await google.authenticate();
      final token = account.authentication.idToken;
      if (token == null) throw StateError('Google returned no ID token');
      return token;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) {
        throw const SocialCancelled();
      }
      rethrow;
    }
  }
}

/// Whether this build can open Google's sheet. On iPhone, GoogleSignIn
/// crashes the app when Info.plist lacks GIDClientID or its URL scheme, so
/// Continue with Google shows only when both are there.
class GoogleSetup {
  /// Android needs no Info.plist; tests may set it.
  static bool ready = true;

  /// Asks the iPhone app once, before the first screen.
  static Future<void> load() async {
    if (!Platform.isIOS) return;
    try {
      ready =
          await const MethodChannel(
            'neon/google',
          ).invokeMethod<bool>('ready') ??
          false;
    } catch (_) {
      ready = false;
    }
  }
}
