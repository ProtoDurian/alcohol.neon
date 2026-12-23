import 'package:flutter_web_auth_2_platform_interface/flutter_web_auth_2_platform_interface.dart';

/// Lets the app answer the Logto SDK's browser sign-in itself.
///
/// The SDK's `signIn` builds its PKCE sign-in URL, opens it with
/// `FlutterWebAuth2.authenticate` and swaps the callback's code for tokens,
/// which it stores. [during] serves that one `authenticate` call with a
/// handler instead of the browser, so a native Apple or Google sign-in ends
/// with the SDK's own token exchange and storage. The same way, a sign-out
/// can answer Android's end-session page without opening it. Every other
/// call still goes to the browser.
class WebAuthBridge extends FlutterWebAuth2Platform {
  final FlutterWebAuth2Platform _browser;
  Future<String> Function(Uri url)? _handler;

  WebAuthBridge._(this._browser);

  static WebAuthBridge? _installed;

  /// Installs the bridge in front of the browser plugin, once.
  static WebAuthBridge install() {
    final current = FlutterWebAuth2Platform.instance;
    if (current is WebAuthBridge) return current;
    final bridge = WebAuthBridge._(current);
    FlutterWebAuth2Platform.instance = bridge;
    return _installed = bridge;
  }

  /// The installed bridge (installing it first).
  static WebAuthBridge get instance => _installed ?? install();

  /// Runs [signIn], answering its browser call with [handler].
  Future<T> during<T>(
    Future<String> Function(Uri url) handler,
    Future<T> Function() signIn,
  ) async {
    _handler = handler;
    try {
      return await signIn();
    } finally {
      _handler = null;
    }
  }

  @override
  Future<String> authenticate({
    required String url,
    required String callbackUrlScheme,
    required Map<String, dynamic> options,
  }) {
    final handler = _handler;
    if (handler == null || _serving) {
      return _browser.authenticate(
        url: url,
        callbackUrlScheme: callbackUrlScheme,
        options: options,
      );
    }
    _serving = true;
    return handler(Uri.parse(url)).whenComplete(() => _serving = false);
  }

  bool _serving = false;

  /// flutter_web_auth_2 calls this when the app resumes; while the phone's
  /// Apple or Google sheet is up there is no browser call to clean up.
  @override
  Future clearAllDanglingCalls() async {
    if (!_serving) await _browser.clearAllDanglingCalls();
  }
}
