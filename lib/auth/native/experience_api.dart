import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// An error answer from Logto's API: its HTTP [status] and Logto's error
/// [code], such as `user.identity_not_exist`, with the error's [data].
class LogtoApiException implements Exception {
  final int status;
  final String code;
  final Object? data;
  const LogtoApiException(this.status, this.code, [this.data]);

  @override
  String toString() => 'LogtoApiException($status, $code)';
}

/// The steps of Logto's sign-in page, called by the app instead of the page
/// (Logto's "Experience API"). One instance holds one sign-in's cookies.
abstract interface class ExperienceApi {
  /// Opens the SDK's sign-in URL ([authorizeUrl], with its PKCE challenge and
  /// state) so Logto starts an interaction and sets its cookies.
  Future<void> open(Uri authorizeUrl);

  /// The ID of the tenant's social connector for [target], such as `apple`.
  Future<String> connectorId(String target);

  /// Starts the interaction as [event] (`SignIn` or `Register`).
  Future<void> start(String event);

  /// Switches the started interaction to [event].
  Future<void> changeEvent(String event);

  /// Creates a social verification; Logto's Apple URI carries the `nonce`
  /// the Apple ID token must hold.
  Future<({String verificationId, Uri authorizationUri})> socialAuthorization(
    String connectorId, {
    required String state,
    required String redirectUri,
  });

  /// Sets a cookie Logto reads, such as Google's `g_csrf_token`.
  void setCookie(String name, String value);

  /// Checks [connectorData] (an Apple or Google ID token) with the connector;
  /// returns the verification ID.
  Future<String> verifySocial(
    String connectorId,
    Map<String, Object?> connectorData, {
    String? verificationId,
  });

  /// Emails a 6-digit code to [email]; returns the verification ID. A new
  /// code replaces the last one, whose ID then stops working.
  Future<String> sendEmailCode(String email);

  /// Checks [code] against the code [verificationId] sent to [email];
  /// returns the verification ID to identify with.
  Future<String> verifyEmailCode(
    String email,
    String verificationId,
    String code,
  );

  /// Identifies the user from [verificationId]; when registering without
  /// one, creates the user from the profile given so far.
  Future<void> identify({String? verificationId, bool linkSocial = false});

  /// Adds a username to the new user's profile.
  Future<void> setUsername(String username);

  /// Adds the social identity [verificationId] verified to the user this
  /// sign-in already identified (Logto refuses it before that).
  Future<void> addSocialIdentity(String verificationId);

  /// Submits the interaction and follows Logto's redirects to the app's
  /// redirect URI; returns that callback URL, with its `code` and `state`.
  Future<Uri> submit();
}

/// [ExperienceApi] over plain HTTP with its own cookie jar, the way Logto's
/// sign-in page talks to Logto (integration_test/support/
/// logto_password_sign_in.dart proves the same steps against pichu).
class HttpExperienceApi implements ExperienceApi {
  final Uri _base;
  final String _redirectUri;
  final http.Client _client;
  final Duration timeout;

  /// Known connector IDs by target, used before the sign-in experience.
  final Map<String, String> connectorIds;

  /// Cookies by name. Logto's cookies live on one host; their paths are
  /// ignored, as sending an extra cookie is harmless.
  final _cookies = <String, String>{};

  HttpExperienceApi({
    required String endpoint,
    required String redirectUri,
    required http.Client client,
    this.timeout = const Duration(seconds: 30),
    this.connectorIds = const {},
  }) : _base = Uri.parse(endpoint.endsWith('/') ? endpoint : '$endpoint/'),
       _redirectUri = redirectUri,
       _client = client;

  Future<http.Response> _send(String method, Uri url, {Object? json}) async {
    final req = http.Request(method, url)
      ..followRedirects = false
      ..headers['Accept'] = 'application/json';
    if (_cookies.isNotEmpty) {
      req.headers['Cookie'] = _cookies.entries
          .map((e) => '${e.key}=${e.value}')
          .join('; ');
    }
    if (json != null) {
      req.headers['Content-Type'] = 'application/json';
      req.body = jsonEncode(json);
    }
    final res = await http.Response.fromStream(
      await _client.send(req).timeout(timeout),
    ).timeout(timeout);
    for (final header in res.headersSplitValues['set-cookie'] ?? const []) {
      _keep(header);
    }
    if (res.statusCode >= 400) throw _error(res);
    return res;
  }

  void _keep(String setCookie) {
    final parts = setCookie.split(';');
    final pair = parts.first;
    final eq = pair.indexOf('=');
    if (eq <= 0) return;
    final name = pair.substring(0, eq).trim();
    final value = pair.substring(eq + 1).trim();
    final attributes = parts.skip(1).map((a) => a.trim().toLowerCase());
    // Logto clears a cookie by expiring it.
    final cleared =
        value.isEmpty ||
        attributes.any(
          (a) => a == 'max-age=0' || a.startsWith('expires=thu, 01 jan 1970'),
        );
    if (cleared) {
      _cookies.remove(name);
    } else {
      _cookies[name] = value;
    }
  }

  static LogtoApiException _error(http.Response res) {
    try {
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      return LogtoApiException(
        res.statusCode,
        body['code'] as String? ?? 'unknown',
        body['data'],
      );
    } catch (_) {
      return LogtoApiException(res.statusCode, 'unknown');
    }
  }

  Future<Map<String, dynamic>> _api(
    String method,
    String path, [
    Object? body,
  ]) async {
    final res = await _send(method, _base.resolve(path), json: body ?? {});
    // Only JSON answers carry data: Logto (Koa) answers some calls, such as
    // identification's 201, with the plain-text body "Created".
    final type = res.headers['content-type'] ?? '';
    return res.body.isEmpty || !type.contains('application/json')
        ? const {}
        : jsonDecode(res.body) as Map<String, dynamic>;
  }

  @override
  Future<void> open(Uri authorizeUrl) async {
    // Only the interaction cookies matter: the redirect to Logto's sign-in
    // page is not followed.
    await _send('GET', authorizeUrl);
  }

  @override
  Future<String> connectorId(String target) async {
    final known = connectorIds[target];
    if (known != null && known.isNotEmpty) return known;
    final res = await _send(
      'GET',
      _base.resolve('api/.well-known/sign-in-exp'),
    );
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    for (final c in body['socialConnectors'] as List? ?? const []) {
      if (c is Map && c['target'] == target) return c['id'] as String;
    }
    throw LogtoApiException(404, 'connector.not_found', target);
  }

  @override
  Future<void> start(String event) =>
      _api('PUT', 'api/experience', {'interactionEvent': event});

  @override
  Future<void> changeEvent(String event) => _api(
    'PUT',
    'api/experience/interaction-event',
    {'interactionEvent': event},
  );

  @override
  Future<({String verificationId, Uri authorizationUri})> socialAuthorization(
    String connectorId, {
    required String state,
    required String redirectUri,
  }) async {
    final body = await _api(
      'POST',
      'api/experience/verification/social/$connectorId/authorization-uri',
      {'state': state, 'redirectUri': redirectUri},
    );
    return (
      verificationId: body['verificationId'] as String,
      authorizationUri: Uri.parse(body['authorizationUri'] as String),
    );
  }

  @override
  void setCookie(String name, String value) => _cookies[name] = value;

  @override
  Future<String> verifySocial(
    String connectorId,
    Map<String, Object?> connectorData, {
    String? verificationId,
  }) async {
    final body = await _api(
      'POST',
      'api/experience/verification/social/$connectorId/verify',
      {'connectorData': connectorData, 'verificationId': ?verificationId},
    );
    return body['verificationId'] as String;
  }

  @override
  Future<String> sendEmailCode(String email) async {
    final body = await _api(
      'POST',
      'api/experience/verification/verification-code',
      {
        'identifier': {'type': 'email', 'value': email},
        'interactionEvent': 'SignIn',
      },
    );
    return body['verificationId'] as String;
  }

  @override
  Future<String> verifyEmailCode(
    String email,
    String verificationId,
    String code,
  ) async {
    final body = await _api(
      'POST',
      'api/experience/verification/verification-code/verify',
      {
        'identifier': {'type': 'email', 'value': email},
        'verificationId': verificationId,
        'code': code,
      },
    );
    return body['verificationId'] as String;
  }

  @override
  Future<void> identify({String? verificationId, bool linkSocial = false}) =>
      _api('POST', 'api/experience/identification', {
        'verificationId': ?verificationId,
        if (linkSocial) 'linkSocialIdentity': true,
      });

  @override
  Future<void> setUsername(String username) => _api(
    'POST',
    'api/experience/profile',
    {'type': 'username', 'value': username},
  );

  @override
  Future<void> addSocialIdentity(String verificationId) => _api(
    'POST',
    'api/experience/profile',
    {'type': 'social', 'verificationId': verificationId},
  );

  @override
  Future<Uri> submit() async {
    final body = await _api('POST', 'api/experience/submit');
    var next = _base.resolve(body['redirectTo'] as String);
    for (var hop = 0; hop < 12; hop++) {
      if (next.toString().startsWith(_redirectUri)) return next;
      final res = await _send('GET', next);
      final loc = res.headers['location'];
      if (loc != null && res.statusCode >= 300 && res.statusCode < 400) {
        next = next.resolve(loc);
        continue;
      }
      if (next.path.endsWith('/consent')) {
        final consent = await _api('POST', 'api/interaction/consent');
        next = _base.resolve(consent['redirectTo'] as String);
        continue;
      }
      throw LogtoApiException(res.statusCode, 'neon.stopped_at_${next.path}');
    }
    throw const LogtoApiException(508, 'neon.too_many_redirects');
  }
}
