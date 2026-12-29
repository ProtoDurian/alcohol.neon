import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart' show SemanticsService;
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter/widgets.dart' show TextDirection, WidgetsBinding;
import 'package:http/http.dart' as http;
import 'package:logto_dart_sdk/logto_dart_sdk.dart';

import '../config/app_config.dart';
import '../core/launch_timeline.dart';
import '../core/problem.dart';
import '../networking/api_client.dart';
import 'email_flow.dart';
import 'native/native_sign_in.dart';
import 'native/native_sign_in_store.dart';
import 'native/social_credentials.dart';
import 'native/web_auth_bridge.dart';
import 'session_storage.dart';

enum AuthStatus { loading, authenticated, unauthenticated, failed }

/// The sign-in buttons: Apple (iPhone), Google (both) and email codes (both;
/// in the app where social sign-in is on, else in Logto's browser page).
enum SignInMethod {
  apple(SocialMethod.apple, 'Apple'),
  google(SocialMethod.google, 'Google'),
  email(null, 'email');

  final SocialMethod? social;
  final String label;
  const SignInMethod(this.social, this.label);
}

/// Why the last sign-in stopped, shown above the sign-in buttons.
enum SignInIssue {
  offline('Check your connection and try again.'),
  failed('Couldn’t sign in. Please try again.');

  final String message;
  const SignInIssue(this.message);
}

/// A new user choosing a username in the middle of a native sign-in.
class UsernamePrompt {
  /// The draft this account left last time, or empty.
  final String draft;

  /// Saves the name; the sign-in then finishes on its own.
  final Future<UsernameSave> Function(String name) save;

  /// Keeps what the user typed, for the same account's next sign-in.
  final void Function(String text) keepDraft;

  /// "Use another account": discard the draft, back to the sign-in buttons.
  final VoidCallback cancel;

  /// Email sign-ins only ("Already have an account?"): back to an empty
  /// email screen, [hint] adding the hidden Apple email endings. Null for
  /// Apple and Google.
  final void Function({bool hint})? anotherEmail;

  const UsernamePrompt({
    required this.draft,
    required this.save,
    required this.keepDraft,
    required this.cancel,
    this.anotherEmail,
  });
}

/// App-owned view of the signed-in user's claims (keeps the SDK type out of views).
class UserClaims {
  final String? sub;
  final String? name;
  final String? email;
  const UserClaims({this.sub, this.name, this.email});
}

/// Wraps the Logto Dart SDK. The SDK persists/refreshes tokens (flutter_secure_storage)
/// and signs in via flutter_web_auth_2 (ASWebAuthenticationSession on iOS / Custom Tabs
/// on Android), so we don't manage storage or presentation.
class AuthService extends ChangeNotifier {
  final AppConfig config;
  late LogtoClient _client;

  AuthStatus _status = AuthStatus.loading;
  Problem? _lastError;

  AuthStatus get status => _status;
  Problem? get lastError => _lastError;

  /// How long [zincAccessToken] waits for the SDK's token refresh before
  /// treating it as a transient failure.
  static const tokenTimeout = Duration(seconds: 20);

  /// [client] lets tests inject a fake SDK client; production uses the real
  /// one, saving its tokens through [storage].
  AuthService(
    this.config, {
    LogtoClient? client,
    SessionStorage? storage,
    NativeSignIn? native,
    WebAuthBridge? bridge,
    NativeSignInStore? store,
  }) : _storage = storage ?? (client == null ? SessionStorage() : null),
       _native =
           native ??
           NativeSignIn.device(
             endpoint: config.logtoEndpoint,
             redirectUri: config.redirectUri,
             googleServerClientId: config.googleServerClientId,
             connectorIds: config.socialConnectorIds,
           ),
       _bridge = bridge,
       nativeStore = store ?? NativeSignInStore() {
    _ownsClient = client == null;
    _client = client ?? _newClient();
    _bootstrap();
  }

  LogtoClient _newClient() => LogtoClient(
    config: LogtoConfig(
      endpoint: config.logtoEndpoint,
      appId: config.logtoAppId,
      scopes: config.scopes,
      resources: config.apiResources,
    ),
    storageProvider: _storage,
    httpClient: http.Client(),
  );

  /// False when a test injects its own client: renew never replaces it.
  late final bool _ownsClient;

  /// The SDK's token storage; null when a test injects its own client.
  final SessionStorage? _storage;

  /// Deletes the saved session before any network call, so an app closed
  /// mid sign-out opens signed out. The SDK's own `signOut` clears storage
  /// only after revoking the refresh token (and on Android after the
  /// end-session page too).
  Future<void> _dropSavedSession() async {
    try {
      await _storage?.detach();
    } catch (_) {
      // The SDK's signOut below clears it again.
    }
  }

  Future<void> _bootstrap() async {
    try {
      _status = (await _client.isAuthenticated)
          ? AuthStatus.authenticated
          : AuthStatus.unauthenticated;
      LaunchTimeline.mark('auth-restored ${_status.name}');
    } on LogtoAuthException {
      // A dead stored session must never strand the app on the splash. The iOS
      // Keychain outlives an uninstall, so a revoked/expired refresh token can
      // greet a fresh install here (Logto answers the refresh with 400 and the
      // SDK throws). Publish signed-out FIRST — the token cleanup below hits
      // the network and must never hold up the UI (same ordering as signOut).
      _status = AuthStatus.unauthenticated;
      notifyListeners();
      await _dropSavedSession();
      try {
        await _sdkSignOut();
      } catch (_) {
        // Best-effort: revoking an already-dead session may itself fail.
      }
      return;
    } catch (e) {
      // Unexpected failure (offline launch, decoding, …): the stored session
      // may be perfectly valid, so keep it and surface a retryable failure
      // instead of wiping the Keychain. Offline is told apart: the failure
      // page's words come from the problem's code.
      _lastError = isOffline(e)
          ? Problem.network(e)
          : Problem.local(
              'Could not restore your session',
              detail: e.toString(),
              type: 'neon:auth',
            );
      _status = AuthStatus.failed;
    }
    notifyListeners();
  }

  final NativeSignIn _native;
  final WebAuthBridge? _bridge;

  /// This phone's username drafts and Apple token flags.
  final NativeSignInStore nativeStore;

  SignInMethod? _busy;
  SignInIssue? _issue;
  UsernamePrompt? _usernamePrompt;
  SignInMethod? _linkedWith;
  bool _linkedByCode = false;
  String? _appleCode;
  String? _signedOutNotice;

  /// The button whose sign-in is in flight; every sign-in button pauses.
  SignInMethod? get busy => _busy;

  /// Why the last sign-in stopped; the sign-in screen shows it.
  SignInIssue? get signInIssue => _issue;

  /// Set while a new user chooses a username.
  UsernamePrompt? get usernamePrompt => _usernamePrompt;

  EmailFlow? _emailFlow;
  Completer<EmailCodeSession>? _codeDone;
  bool _emailHint = false;

  /// The email and code screens' state, while an in-app email sign-in asks
  /// for them.
  EmailFlow? get emailFlow => _codeDone == null ? null : _emailFlow;

  /// Back on the email screen: ends the email sign-in quietly.
  void cancelEmail() {
    final done = _codeDone;
    if (done == null || done.isCompleted) return;
    unawaited(nativeStore.saveEmailDraft(null));
    done.completeError(const SocialCancelled());
  }

  /// "Continue with Apple" or "Continue with Google" on the "Find your
  /// account" sheet: ends the email sign-in (making no account), waits for
  /// it to finish, then starts [method].
  Future<void> switchTo(SignInMethod method) async {
    unawaited(nativeStore.saveEmailDraft(null));
    _usernamePrompt?.cancel();
    cancelEmail();
    await _settle(_signInWork);
    await signInWith(method);
  }

  Future<void>? _signInWork;

  /// Whether Continue with Google shows: off on an iPhone build without
  /// Google's client (GoogleSignIn would crash it).
  bool get offersGoogle => GoogleSetup.ready;

  /// Whether [method] signs in with the phone's own sheet (else Logto's
  /// browser page opens that provider directly).
  bool isNative(SignInMethod method) =>
      method.social != null && _native.supports(method.social!);

  /// "Signed in to your existing account with Apple." once, after this
  /// sign-in linked an existing account ("Apple is linked to your account."
  /// after an email code); null otherwise.
  String? takeLinkNotice() {
    final m = _linkedWith;
    _linkedWith = null;
    if (m == null) return null;
    return _linkedByCode
        ? '${m.label} is linked to your account.'
        : 'Signed in to your existing account with ${m.label}.';
  }

  /// A message for the sign-in screen to show once under its buttons, such
  /// as "Account deleted."; set it before [signOut].
  set signedOutNotice(String? text) => _signedOutNotice = text;

  /// The sign-in screen's notice, once.
  String? takeSignedOutNotice() {
    final n = _signedOutNotice;
    _signedOutNotice = null;
    return n;
  }

  /// Apple's one-use code from this sign-in, once, for zinc to keep Apple's
  /// refresh token (it expires 5 minutes after the sheet).
  String? takeAppleCode() {
    final c = _appleCode;
    _appleCode = null;
    return c;
  }

  /// Apple's sheet, once, to confirm disconnecting Apple before deleting the
  /// account; Apple's fresh code, or null when dismissed or unavailable.
  Future<String?> confirmApple() => _native.confirmApple();

  /// Signs in with Logto's browser page (email codes).
  Future<void> signIn() => signInWith(SignInMethod.email);

  /// Signs in with [method]. A tap while any sign-in is in flight is
  /// ignored; closing the sheet returns quietly to the buttons.
  Future<void> signInWith(SignInMethod method) {
    if (_busy != null) return Future.value();
    if (method == SignInMethod.google && !offersGoogle) return Future.value();
    return _signInWork = _signIn(method);
  }

  Future<void> _signIn(SignInMethod method) async {
    _busy = method;
    _issue = null;
    _linkedWith = null;
    _appleCode = null;
    notifyListeners();
    _announce('Signing in');
    // Let the last sign-out finish clearing the SDK's token storage first.
    await _settle(_signOutWork);
    _storage?.attach();
    // Until this sign-in ends in the app, its sign-out opens the browser.
    if (config.socialSignIn) await nativeStore.saveSignedInInApp(false);
    try {
      final social = method.social;
      final inApp = social == null
          ? config.socialSignIn
          : _native.supports(social);
      if (social == null && config.socialSignIn) {
        await (_bridge ?? WebAuthBridge.instance).during(
          _runEmail,
          () => _client.signIn(config.redirectUri),
        );
      } else if (social == null) {
        await _client.signIn(config.redirectUri);
      } else if (_native.supports(social)) {
        await (_bridge ?? WebAuthBridge.instance).during(
          (url) => _runNative(social, url),
          () => _client.signIn(config.redirectUri),
        );
      } else {
        await _client.signIn(
          config.redirectUri,
          directSignIn: 'social:${social.name}',
        );
      }
      _lastError = null;
      _status = (await _client.isAuthenticated)
          ? AuthStatus.authenticated
          : AuthStatus.unauthenticated;
      if (_status == AuthStatus.authenticated) {
        if (inApp && config.socialSignIn) {
          await nativeStore.saveSignedInInApp(true);
        }
        _announce('Signed in');
      }
    } catch (e) {
      if (isAlreadySigningIn(e)) {
        // The SDK is still finishing an earlier attempt, which owns the
        // state; change nothing.
        _busy = null;
        return;
      }
      if (isUserCancellation(e) || e is SocialCancelled) {
        // The user closed the sheet or chose another account: not a failure.
        _lastError = null;
        _status = AuthStatus.unauthenticated;
      } else {
        // Without social sign-in, the failure page shows it, as before.
        if (config.socialSignIn) {
          _issue = isOffline(e) ? SignInIssue.offline : SignInIssue.failed;
        }
        _lastError = isOffline(e)
            ? Problem.network(e)
            : Problem.local(
                'Sign-in failed',
                detail: e.toString(),
                type: 'neon:auth',
              );
        _status = AuthStatus.failed;
        if (_issue != null) _announce(_issue!.message);
      }
    } finally {
      _busy = null;
      _usernamePrompt = null;
      _emailFlow = null;
      _codeDone = null;
    }
    notifyListeners();
  }

  Future<String> _runNative(SocialMethod method, Uri url) async {
    final outcome = await _native.run(
      method,
      url,
      askUsername: _askUsername,
      askLinkCode: _askLinkCode,
    );
    if (outcome.linked) _linkedWith = _busy;
    _linkedByCode = outcome.linkedByCode;
    _appleCode = outcome.appleCode;
    return outcome.callback.toString();
  }

  /// In-app email sign-in: the email and code screens, then a username for
  /// a new email.
  Future<String> _runEmail(Uri url) async {
    final kept = await nativeStore.emailDraft();
    final callback = await _native.runEmail(
      url,
      askCode: (open) => _askCode(open, kept),
      askUsername: (request) => _askUsername(request, email: true),
    );
    unawaited(nativeStore.saveEmailDraft(null));
    return callback.toString();
  }

  Future<EmailCodeSession> _askCode(
    Future<EmailCodeSession> Function() open,
    String? kept,
  ) {
    final done = _codeDone = Completer<EmailCodeSession>();
    final flow = _emailFlow;
    if (flow == null) {
      _emailFlow = EmailFlow(
        open: () async {
          try {
            return (session: await open(), error: null);
          } catch (e) {
            return (session: null, error: e);
          }
        },
        done: (session) {
          if (!done.isCompleted) done.complete(session);
        },
        sent: (email) => nativeStore.saveEmailDraft(email),
        email: kept ?? '',
        notice: kept == null ? null : EmailFlow.reopened,
      );
    } else {
      // "Use another email" on the username screen.
      flow.startOver(hint: _emailHint);
    }
    notifyListeners();
    return done.future;
  }

  /// "Link Apple to your account": the code screen for [email], its code
  /// sent at once. Back ends the sign-in; nothing is linked.
  Future<void> _askLinkCode(
    SocialMethod method,
    String email,
    EmailCodeSession session,
  ) async {
    final done = _codeDone = Completer<EmailCodeSession>();
    final flow = _emailFlow = EmailFlow(
      // This sign-in's own Logto session holds the Apple or Google proof;
      // once Logto ends it, start again from the buttons.
      open: () async => session.gone
          ? (session: null, error: const SocialCancelled())
          : (session: session, error: null),
      done: (session) {
        if (!done.isCompleted) done.complete(session);
      },
      email: email,
      linking: method == SocialMethod.apple ? 'Apple' : 'Google',
    );
    notifyListeners();
    unawaited(flow.sendLinkCode());
    await done.future;
    _emailFlow = null;
    _codeDone = null;
    notifyListeners();
  }

  Future<void> _askUsername(
    UsernameRequest request, {
    bool email = false,
  }) async {
    final done = Completer<void>();
    final draft = await nativeStore.draft(request.account);
    _usernamePrompt = UsernamePrompt(
      draft: draft,
      save: (name) async {
        final result = await request.save(name);
        if (done.isCompleted) return result;
        if (result == UsernameSave.saved) {
          await nativeStore.saveDraft(request.account, '');
          done.complete();
        } else if (result == UsernameSave.expired) {
          done.completeError(const UsernameExpired());
        }
        return result;
      },
      keepDraft: (text) => nativeStore.saveDraft(request.account, text),
      cancel: () {
        if (done.isCompleted) return;
        unawaited(nativeStore.saveDraft(request.account, ''));
        done.completeError(const SocialCancelled());
      },
      anotherEmail: !email
          ? null
          : ({hint = false}) {
              if (done.isCompleted) return;
              unawaited(nativeStore.saveDraft(request.account, ''));
              unawaited(nativeStore.saveEmailDraft(null));
              _emailHint = hint;
              _usernamePrompt = null;
              done.completeError(EmailStartOver(hint: hint));
            },
    );
    notifyListeners();
    // The prompt stays up (its Continue busy) until the sign-in finishes.
    await done.future;
  }

  /// Tells screen readers how the sign-in is going.
  void _announce(String message) {
    if (!config.socialSignIn) return; // the browser page speaks for itself
    try {
      final view = WidgetsBinding.instance.platformDispatcher.implicitView;
      if (view == null) return;
      unawaited(
        SemanticsService.sendAnnouncement(view, message, TextDirection.ltr),
      );
    } catch (_) {
      // No app binding (plain unit tests): nobody to tell.
    }
  }

  /// Whether [e] is the user dismissing the system login sheet
  /// (ASWebAuthenticationSession on iOS / Custom Tab on Android).
  /// flutter_web_auth_2 surfaces that as `PlatformException(code: 'CANCELED')`
  /// and logto_dart_sdk rethrows it unwrapped (its `signIn` only has a
  /// `finally`), so this is exactly what reaches us. `USER_CANCELED` covers
  /// flutter_web_auth_2 variants that renamed the code.
  @visibleForTesting
  static bool isUserCancellation(Object e) =>
      e is PlatformException &&
      (e.code == 'CANCELED' || e.code == 'USER_CANCELED');

  /// Whether [e] is the SDK refusing a second `signIn` while one is already
  /// in flight (logto_dart_sdk `signIn` throws `isLoadingError` while
  /// `_loading` — logto_client.dart:202-205). The in-flight attempt owns the
  /// state, so the caller should change nothing.
  @visibleForTesting
  static bool isAlreadySigningIn(Object e) =>
      e is LogtoAuthException && e.code == LogtoAuthExceptions.isLoadingError;

  Future<void> signOut() async {
    // Flip local state first so the shell swap (and the navigator pop it
    // triggers) never stalls behind the network — the Logto revocation is
    // best-effort cleanup and may hang on a dead connection.
    _endTokenSession();
    _status = AuthStatus.unauthenticated;
    notifyListeners();
    await (_signOutWork = _clearSdkSession());
  }

  Future<void>? _signOutWork;

  Future<void> _clearSdkSession() async {
    await _dropSavedSession();
    // A token refresh still in flight writes the SDK's token storage when it
    // lands; let it land first, so the clear below wipes it and the next
    // account never inherits it.
    await _settle(Future.wait(_sdkTokenWork.toList()));
    try {
      await _sdkSignOut();
    } catch (_) {
      // Best-effort; we're already signed out locally.
    }
  }

  /// The SDK's sign-out: it revokes the refresh token, clears its token
  /// storage, then on Android opens Logto's end-session page to clear
  /// Chrome's Logto cookie. A session that signed in in the app (email
  /// codes, Apple or Google sheets) never left a cookie in Chrome, so that
  /// page is answered at once instead of opening the browser. Without
  /// social sign-in every session used the browser.
  Future<void> _sdkSignOut() async {
    if (!config.socialSignIn || !await nativeStore.signedInInApp()) {
      return _client.signOut(config.redirectUri);
    }
    await (_bridge ?? WebAuthBridge.instance).during(
      (_) async => config.redirectUri,
      () => _client.signOut(config.redirectUri),
    );
    await nativeStore.saveSignedInInApp(false);
  }

  /// Waits for [work] to end, at most [tokenTimeout]; never throws.
  static Future<void> _settle(Future<Object?>? work) async {
    if (work == null) return;
    try {
      await work.timeout(tokenTimeout);
    } catch (_) {}
  }

  /// ID-token claims (available offline once signed in).
  Future<UserClaims?> claims() async {
    final c = await _client.idTokenClaims;
    if (c == null) return null;
    return UserClaims(sub: c.subject, name: c.name, email: c.email);
  }

  /// The raw OIDC id_token (JWT). Sent to `POST /User` so zinc can provision the
  /// user from Logto on first sign-in. Null if unauthenticated.
  /// Gated on local [_status]: signOut() flips it before the (best-effort)
  /// revocation, and no caller may keep minting tokens once we're signed out.
  Future<String?> idToken() async {
    if (_status != AuthStatus.authenticated) return null;
    return _client.idToken;
  }

  /// A zinc-scoped access token for the Bearer header. Null if unauthenticated or no
  /// resource is configured. Gated on local [_status] like [idToken].
  ///
  /// This is where a dead stored session actually surfaces: `isAuthenticated`
  /// is a pure storage check (a stale id_token still counts), so the first
  /// hard proof is the SDK's refresh attempt here — Logto answers 400 and
  /// `getAccessToken` throws. Unhandled, that throw killed the session
  /// bootstrap mid-flight and froze the app on the loader.
  Future<String?> zincAccessToken() {
    if (_status != AuthStatus.authenticated) return Future.value(null);
    // One refresh at a time: on resume or launch with an expired token the
    // dashboard, the freeze balance, the inbox bell and the widget push all
    // ask at once, and logto_dart_sdk refreshes once per caller (each one
    // spending the same rotating refresh token). Share the one in flight,
    // but never across a sign-out: a token minted for the old session is
    // dropped.
    final session = _tokenSession;
    var flight = _tokenInFlight;
    if (flight == null) {
      late final Future<String?> started;
      started = _zincAccessToken(session).whenComplete(() {
        if (identical(_tokenInFlight, started)) _tokenInFlight = null;
      });
      flight = _tokenInFlight = started;
    }
    return flight.then((t) => session == _tokenSession ? t : null);
  }

  Future<String?>? _tokenInFlight;

  /// A new zinc token after zinc refused [refused] (a 401) though the SDK
  /// still thinks it is fresh: the phone's clock is off, or Logto changed its
  /// signing key. logto_dart_sdk 3.0.0 has no public refresh: getAccessToken
  /// runs the refresh-token grant only once its saved token's expiresAt has
  /// passed, and its TokenStorage keeps the saved tokens in memory
  /// (logto_client.dart getAccessToken, token_storage.dart getAccessToken).
  /// So this deletes the saved access tokens and builds a new LogtoClient,
  /// whose constructor replaces the SDK's static TokenStorage with an empty
  /// one; the next getAccessToken then runs the SDK's own refresh grant and
  /// saves the rotated refresh token as usual. The refresh token and id
  /// token stay saved, so the user stays signed in for as long as the
  /// refresh token is good; only a refresh Logto rejects signs out
  /// ([_isDeadSessionError]).
  ///
  /// At most one renew a minute: if zinc refuses even a fresh token (a
  /// server setting), renewing on every request would spend a refresh grant
  /// each time.
  Future<String?> renewZincAccessToken(String refused) async {
    final session = _tokenSession;
    final current = await zincAccessToken();
    if (current == null || current != refused) return current;
    final last = _renewedAt;
    if (last != null && DateTime.now().difference(last) < renewEvery) {
      return current;
    }
    if (session != _tokenSession) return null;
    // A plain flight that started after ours ended hands back the refused
    // token too: renew once it lands.
    for (var i = 0; i < 2; i++) {
      var flight = _tokenInFlight;
      final mine = flight == null;
      if (mine) {
        _renewedAt = DateTime.now();
        late final Future<String?> started;
        started = _renew(session).whenComplete(() {
          if (identical(_tokenInFlight, started)) _tokenInFlight = null;
        });
        flight = _tokenInFlight = started;
      }
      final t = await flight;
      if (session != _tokenSession) return null;
      if (mine || t != refused) return t;
    }
    return refused;
  }

  /// How often [renewZincAccessToken] may spend a refresh grant.
  static const renewEvery = Duration(minutes: 1);
  DateTime? _renewedAt;

  Future<String?> _renew(int session) async {
    final storage = _storage;
    // A test's own client has no saved tokens to drop.
    if (_ownsClient && storage != null && _status == AuthStatus.authenticated) {
      try {
        // SessionStorage.keys.first is the SDK's 'logto_access_token'.
        await storage.delete(key: SessionStorage.keys.first);
      } catch (_) {
        // The keychain may refuse while locked; the old token stays.
      }
      if (session == _tokenSession) _client = _newClient();
    }
    return _zincAccessToken(session);
  }

  /// The SDK's own token requests still running (a timeout does not cancel
  /// one, so after a timeout a second can start beside it).
  final _sdkTokenWork = <Future<AccessToken?>>{};

  /// Bumped when the signed-in session ends, so token work started before
  /// it neither reaches nor signs out whoever signs in next.
  int _tokenSession = 0;

  void _endTokenSession() {
    _tokenSession++;
    _tokenInFlight = null;
  }

  Future<String?> _zincAccessToken(int session) async {
    if (_status != AuthStatus.authenticated) return null;
    if (config.zincResource.isEmpty) return null;
    try {
      if (!await _client.isAuthenticated) return null;
      // A grant that timed out may still be running. Starting another would
      // spend the same refresh token twice, and Logto revokes a grant whose
      // used refresh token comes back. Wait for it instead.
      if (_sdkTokenWork.isNotEmpty) {
        await Future.wait(
          _sdkTokenWork.map((w) => w.then<void>((_) {}, onError: (_) {})),
        ).timeout(tokenTimeout);
        if (session != _tokenSession) return null;
      }
      // The SDK's refresh has no timeout of its own; a stalled one would
      // hold every zinc request (and the launch loader) forever.
      final work = _client.getAccessToken(resource: config.zincResource);
      _sdkTokenWork.add(work);
      unawaited(
        work
            .then<void>((_) {}, onError: (_) {})
            .whenComplete(() => _sdkTokenWork.remove(work)),
      );
      final token = await work.timeout(tokenTimeout);
      return token?.token;
    } catch (e) {
      if (session != _tokenSession) return null;
      if (_isDeadSessionError(e)) {
        // The session is dead (revoked/expired grant). Flip to signed-out
        // FIRST (UI must never wait on network cleanup), then clear the stale
        // keychain tokens best-effort. RootView swaps to SignInView on the
        // notify, so the user lands on sign-in instead of a frozen loader.
        _endTokenSession();
        _status = AuthStatus.unauthenticated;
        notifyListeners();
        await _dropSavedSession();
        try {
          await _sdkSignOut();
        } catch (_) {
          // Best-effort: revoking an already-dead session may itself fail.
        }
        return null;
      }
      // Transient failure (offline, 5xx, a timeout): keep the session and
      // throw, so the caller shows the offline or busy words. A null here
      // would read as signed out, and that card's button signs out.
      rethrow;
    }
  }

  /// Whether [e] proves the stored session is dead (vs a transient failure).
  ///
  /// Two shapes, both from the SDK's refresh path: `LogtoAuthException` with
  /// `authenticationError` (refresh token missing), and the SDK's
  /// `HttpRequestException` carrying the token endpoint's 400/401
  /// (invalid_grant — revoked or expired). The latter type isn't exported by
  /// logto_dart_sdk, so it's matched structurally instead of by import.
  static bool _isDeadSessionError(Object e) {
    if (e is LogtoAuthException) {
      return e.code == LogtoAuthExceptions.authenticationError;
    }
    if (e.runtimeType.toString() == 'HttpRequestException') {
      try {
        final status = (e as dynamic).statusCode as int;
        return status == 400 || status == 401;
      } catch (_) {
        return false;
      }
    }
    return false;
  }

  /// An ApiClient pre-wired with this user's token provider. Every caller
  /// gets the same one, so all zinc calls share one pool of kept-alive
  /// connections (a screen that built its own client opened its own new
  /// connection: 3 round trips to Singapore instead of 1).
  ApiClient makeApiClient() => _api;

  late final ApiClient _api = ApiClient(
    baseUrl: config.zincBaseUrl,
    tokenProvider: zincAccessToken,
    renewToken: renewZincAccessToken,
  );
}
