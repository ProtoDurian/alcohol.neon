import 'dart:convert';
import 'dart:io';
import 'dart:math';

// The SDK's PKCE helper (not exported), so this matches the app's own requests.
// ignore: implementation_imports
import 'package:logto_dart_sdk/src/modules/pkce.dart';

/// Tokens from a finished Logto sign-in.
class LogtoTokens {
  final String idToken;
  final String refreshToken;
  const LogtoTokens(this.idToken, this.refreshToken);
}

/// Signs in to Logto with an email and password over HTTP, the way Logto's
/// own sign-in page does, so a test never opens the browser (Chrome Custom
/// Tabs hide their fields from Flutter and UiAutomator).
///
/// Steps, with one cookie jar throughout:
/// 1. `GET /oidc/auth` with PKCE starts the OIDC request (the app's own
///    client ID, redirect URI, scopes and zinc resource).
/// 2. The Experience API signs in: `PUT /api/experience`, then
///    `POST /api/experience/verification/password`,
///    `POST /api/experience/identification` and `POST /api/experience/submit`.
/// 3. Follow the redirects (granting consent when Logto asks) until Logto
///    sends us to the app's redirect URI with a `code`.
/// 4. `POST /oidc/token` swaps the code for tokens.
///
/// Throws [StateError] with the failing step's HTTP status; never puts the
/// password or a token in the message.
Future<LogtoTokens> logtoPasswordSignIn({
  required String endpoint,
  required String appId,
  required String redirectUri,
  required List<String> scopes,
  required String resource,
  required String email,
  required String password,
}) async {
  final base = Uri.parse(endpoint.endsWith('/') ? endpoint : '$endpoint/');
  final http = HttpClient()..connectionTimeout = const Duration(seconds: 20);
  final cookies = <String, String>{};

  Future<(int, String?, String)> send(
    String method,
    Uri url, {
    Object? json,
    Map<String, String>? form,
    String step = '',
  }) async {
    final req = await http.openUrl(method, url);
    req.followRedirects = false;
    if (cookies.isNotEmpty) {
      req.headers.set(
        HttpHeaders.cookieHeader,
        cookies.entries.map((e) => '${e.key}=${e.value}').join('; '),
      );
    }
    if (json != null) {
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode(json));
    } else if (form != null) {
      req.headers.contentType = ContentType(
        'application',
        'x-www-form-urlencoded',
        charset: 'utf-8',
      );
      req.write(Uri(queryParameters: form).query);
    }
    final res = await req.close().timeout(const Duration(seconds: 30));
    // Parsed by hand: Logto sets a JSON cookie value that dart:io's strict
    // `res.cookies` parser rejects.
    for (final header in res.headers[HttpHeaders.setCookieHeader] ?? []) {
      final pair = header.split(';').first;
      final eq = pair.indexOf('=');
      if (eq > 0) {
        cookies[pair.substring(0, eq).trim()] = pair.substring(eq + 1);
      }
    }
    final body = await utf8.decodeStream(res);
    if (res.statusCode >= 400) {
      throw StateError('Logto $step failed: HTTP ${res.statusCode}');
    }
    return (
      res.statusCode,
      res.headers.value(HttpHeaders.locationHeader),
      body,
    );
  }

  /// Follows redirects from [location] until one points at the app's
  /// redirect URI; returns that URI.
  Future<Uri> followToCallback(String location) async {
    var next = base.resolve(location);
    for (var hop = 0; hop < 12; hop++) {
      if (next.toString().startsWith(redirectUri)) return next;
      final (status, loc, _) = await send('GET', next, step: 'redirect');
      if (loc != null && status >= 300 && status < 400) {
        next = next.resolve(loc);
        continue;
      }
      if (next.path.endsWith('/consent')) {
        final (_, _, body) = await send(
          'POST',
          base.resolve('api/interaction/consent'),
          json: const {},
          step: 'consent',
        );
        next = base.resolve(jsonDecode(body)['redirectTo'] as String);
        continue;
      }
      throw StateError('Logto stopped at ${next.path} (HTTP $status)');
    }
    throw StateError('Logto redirected too many times');
  }

  try {
    final pkce = PKCE.generate();

    // 1. Start the OIDC request; follow redirects to the sign-in page so the
    //    interaction cookie is set.
    var url = base
        .resolve('oidc/auth')
        .replace(
          queryParameters: {
            'client_id': appId,
            'redirect_uri': redirectUri,
            'response_type': 'code',
            'scope': scopes.join(' '),
            if (resource.isNotEmpty) 'resource': resource,
            'prompt': 'consent',
            'code_challenge': pkce.codeChallenge,
            'code_challenge_method': 'S256',
            'state': _randomUrlSafe(8),
          },
        );
    for (var hop = 0; hop < 6; hop++) {
      final (status, loc, _) = await send('GET', url, step: 'authorize');
      if (loc == null || status < 300 || status >= 400) break;
      url = url.resolve(loc);
    }

    // 2. Sign in through the Experience API.
    Future<Map<String, dynamic>> api(
      String method,
      String path, [
      Object? b,
    ]) async {
      final (_, _, body) = await send(
        method,
        base.resolve(path),
        json: b ?? const {},
        step: path,
      );
      return body.isEmpty ? const {} : jsonDecode(body) as Map<String, dynamic>;
    }

    await api('PUT', 'api/experience', {'interactionEvent': 'SignIn'});
    final verification = await api(
      'POST',
      'api/experience/verification/password',
      {
        'identifier': {'type': 'email', 'value': email},
        'password': password,
      },
    );
    await api('POST', 'api/experience/identification', {
      'verificationId': verification['verificationId'],
    });
    final submitted = await api('POST', 'api/experience/submit');

    // 3. Follow redirects to the app's callback.
    final callback = await followToCallback(submitted['redirectTo'] as String);
    final code = callback.queryParameters['code'];
    if (code == null) throw StateError('Logto callback had no code');

    // 4. Swap the code for tokens.
    final (_, _, body) = await send(
      'POST',
      base.resolve('oidc/token'),
      form: {
        'grant_type': 'authorization_code',
        'client_id': appId,
        'code': code,
        'redirect_uri': redirectUri,
        'code_verifier': pkce.codeVerifier,
        if (resource.isNotEmpty) 'resource': resource,
      },
      step: 'token',
    );
    final tokens = jsonDecode(body) as Map<String, dynamic>;
    final id = tokens['id_token'], refresh = tokens['refresh_token'];
    if (id is! String || refresh is! String) {
      throw StateError('Logto returned no id or refresh token');
    }
    return LogtoTokens(id, refresh);
  } finally {
    http.close(force: true);
  }
}

String _randomUrlSafe(int bytes) {
  final r = Random.secure();
  return base64Url
      .encode(List<int>.generate(bytes, (_) => r.nextInt(256)))
      .replaceAll('=', '');
}
