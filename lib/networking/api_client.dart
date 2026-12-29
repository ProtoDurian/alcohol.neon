import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import '../core/error_log.dart';
import '../core/launch_timeline.dart';
import '../core/problem.dart';

/// Minimal async HTTP client for the zinc REST API. Every call returns `Result<T>`
/// (no throwing across boundaries). Bearer tokens are supplied lazily via
/// [tokenProvider], which mints a Logto access token for the zinc resource on demand.
class ApiClient {
  final Uri baseUrl;
  final Future<String?> Function() tokenProvider;

  /// A newer token after zinc refused the one sent (see
  /// [AuthService.renewZincAccessToken]); without it a 401 asks
  /// [tokenProvider] again.
  final Future<String?> Function(String refused)? renewToken;
  late http.Client _client;

  /// The dart:io pool under [_client] when this client made its own.
  HttpClient? _io;

  /// How long a request may take before it fails as a network error. Without
  /// it a stalled connection (captive Wi-Fi, a dropped mobile link) never
  /// completes, and a screen waiting on it shows its loader forever.
  static const timeout = Duration(seconds: 20);

  /// How long an idle connection to zinc is kept for reuse. Dart's default
  /// is 15 s, so a call 15 s after the last one paid a new TCP + TLS
  /// handshake (3 round trips to Singapore instead of 1). The load balancer
  /// closes idle connections after 75 s; staying under it avoids reusing a
  /// socket the server is closing at that moment.
  static const keepIdle = Duration(seconds: 70);

  /// The HTTP client zinc calls go through: one connection pool kept
  /// [keepIdle]. Share one per app (see [AuthService.makeApiClient]) so every
  /// caller reuses the same warm connections.
  static http.Client keepAliveClient() => IOClient(keepAliveHttpClient());

  /// The dart:io client under [keepAliveClient].
  @visibleForTesting
  static HttpClient keepAliveHttpClient() =>
      HttpClient()..idleTimeout = keepIdle;

  ApiClient({
    required this.baseUrl,
    required this.tokenProvider,
    this.renewToken,
    http.Client? client,
  }) {
    if (client != null) {
      _client = client;
    } else {
      final io = _io = keepAliveHttpClient();
      _client = IOClient(io);
    }
  }

  /// Starts a new connection pool, so later calls never pick an idle socket
  /// from before. Call on resume: after the phone was in the background
  /// those may be dead without a close, and a call on one waits for
  /// [timeout]. The old pool is not closed (closing cancels a call still
  /// connecting); its idle sockets close themselves after [keepIdle].
  void resetConnections() {
    if (_io == null) return;
    final io = _io = keepAliveHttpClient();
    _client = IOClient(io);
  }

  /// Opens a connection to zinc ahead of the real calls (an unauthenticated
  /// GET of the root info, no database). Called on resume: the first real
  /// calls wait for the token (a Logto refresh when it is over an hour old),
  /// and meanwhile this pays the TCP + TLS handshake, so they find a warm
  /// connection. Best-effort; never fails.
  Future<void> warmUp() async {
    try {
      await _client.get(baseUrl.resolve('/')).timeout(timeout);
    } catch (_) {
      // Only costs the next call its warm connection.
    }
  }

  Future<Result<T>> get<T>(
    String path,
    T Function(dynamic json) decode, {
    bool requiresAuth = true,
    Map<String, dynamic>? query,
  }) => _send(
    'GET',
    path,
    null,
    decode,
    requiresAuth: requiresAuth,
    query: query,
  );

  Future<Result<T>> post<T>(
    String path,
    Object? body,
    T Function(dynamic json) decode, {
    bool requiresAuth = true,
  }) => _send('POST', path, body, decode, requiresAuth: requiresAuth);

  Future<Result<T>> put<T>(
    String path,
    Object? body,
    T Function(dynamic json) decode, {
    bool requiresAuth = true,
  }) => _send('PUT', path, body, decode, requiresAuth: requiresAuth);

  Future<Result<T>> patch<T>(
    String path,
    Object? body,
    T Function(dynamic json) decode, {
    bool requiresAuth = true,
  }) => _send('PATCH', path, body, decode, requiresAuth: requiresAuth);

  /// DELETE — most zinc deletes return no body, so this resolves to `Result<void>`
  /// (success carries no value). Handled separately since there's nothing to decode.
  Future<Result<void>> delete(
    String path, {
    Object? body,
    bool requiresAuth = true,
    Map<String, String> extraHeaders = const {},
  }) => _send<void>(
    'DELETE',
    path,
    body,
    (_) {},
    requiresAuth: requiresAuth,
    extraHeaders: extraHeaders,
    decodeBody: false,
  );

  Future<Result<T>> _send<T>(
    String method,
    String path,
    Object? body,
    T Function(dynamic json) decode, {
    bool requiresAuth = true,
    Map<String, dynamic>? query,
    Map<String, String> extraHeaders = const {},
    bool decodeBody = true,
  }) async {
    var uri = baseUrl.resolve(path);
    if (query != null && query.isNotEmpty) {
      uri = uri.replace(
        queryParameters: {
          ...uri.queryParameters,
          for (final e in query.entries)
            if (e.value != null) e.key: '${e.value}',
        },
      );
    }

    final started = Stopwatch()..start();
    final traceparent = newTraceparent();
    final request = '$method ${routeOf(uri.path)}';
    var tries = 1;
    Err<T> fail(Problem p, {Duration? retryAfter}) {
      final full = p.withRequest(
        traceId: traceparent,
        retryAfter: retryAfter,
        request: request,
        at: DateTime.now(),
      );
      ErrorLog.record(full, ms: started.elapsedMilliseconds, tries: tries);
      return Err(full);
    }

    final Map<String, String>? headers;
    try {
      headers = await _headers(requiresAuth: requiresAuth);
    } catch (e) {
      // No token for now (offline, Logto slow); the session is still good.
      return fail(Problem.network(e));
    }
    final tokenMs = started.elapsedMilliseconds;
    if (headers == null) return fail(Problem.unauthenticated);
    headers['traceparent'] = traceparent;
    headers.addAll(extraHeaders);
    // zinc actions bind [FromBody]; a bodyless POST/PUT/PATCH (e.g. optional-notes
    // complete/skip) must still send application/json or the server returns 415.
    // Send an empty object in that case.
    final hasBodyVerb =
        method == 'POST' || method == 'PUT' || method == 'PATCH';
    final encoded = body != null
        ? jsonEncode(body)
        : (hasBodyVerb ? '{}' : null);
    if (encoded != null) headers['Content-Type'] = 'application/json';

    Future<http.Response> call() => switch (method) {
      'GET' => _client.get(uri, headers: headers),
      'POST' => _client.post(uri, headers: headers, body: encoded),
      'PUT' => _client.put(uri, headers: headers, body: encoded),
      'PATCH' => _client.patch(uri, headers: headers, body: encoded),
      'DELETE' => _client.delete(uri, headers: headers, body: encoded),
      _ => throw ArgumentError('Unsupported method: $method'),
    }.timeout(timeout);

    http.Response res;
    try {
      res = await call();
    } on http.ClientException catch (e) {
      // A kept-alive connection can be dead on reuse (the phone dropped it
      // in the background, or the network changed). A GET is safe to send
      // again once, on a new connection; a write is not.
      if (method != 'GET') return fail(Problem.network(e));
      tries++;
      try {
        res = await call();
      } catch (e) {
        return fail(Problem.network(e));
      }
    } catch (e) {
      return fail(Problem.network(e));
    }
    // zinc refused the token: once, with a newer one (the token ran out on
    // the way, or the phone's clock is off so the SDK still trusted it).
    // zinc did nothing with the refused request, so sending it again is
    // safe for a write too.
    final sent = headers['Authorization'];
    if (res.statusCode == 401 && requiresAuth && sent != null) {
      final renew = renewToken;
      final String? token;
      try {
        token = renew == null
            ? await tokenProvider()
            : await renew(sent.substring('Bearer '.length));
      } catch (e) {
        return fail(Problem.network(e));
      }
      if (token == null) return fail(Problem.unauthenticated);
      if ('Bearer $token' != sent) {
        headers['Authorization'] = 'Bearer $token';
        tries++;
        try {
          res = await call();
        } catch (e) {
          return fail(Problem.network(e));
        }
      }
    }
    LaunchTimeline.mark(
      '$method ${uri.path} ${res.statusCode} '
      '${started.elapsedMilliseconds}ms (token ${tokenMs}ms)',
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      return fail(_problemFrom(res), retryAfter: _retryAfter(res));
    }
    if (!decodeBody) return Ok(decode(null));
    try {
      final json = res.body.isEmpty ? null : jsonDecode(res.body);
      return Ok(decode(json));
    } catch (e) {
      return fail(Problem.decoding(e));
    }
  }

  static final _random = Random.secure();

  static String _hex(int bytes) => [
    for (var i = 0; i < bytes; i++)
      _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();

  /// A new W3C traceparent, so every request has a reference, even one that
  /// never got an answer. zinc keeps its trace id in the reply's traceId.
  @visibleForTesting
  static String newTraceparent() => '00-${_hex(16)}-${_hex(8)}-01';

  /// [path] with the ids taken out, for the log:
  /// `/api/v1.0/Habit/abc12345/1f…` is `/api/v1.0/Habit/{id}/{id}`. A part
  /// with a digit is an id (user ids, GUIDs, link codes, dates), except the
  /// version.
  @visibleForTesting
  static String routeOf(String path) => path
      .split('/')
      .map(
        (s) => RegExp(r'\d').hasMatch(s) && !RegExp(r'^v\d').hasMatch(s)
            ? '{id}'
            : s,
      )
      .join('/');

  static Duration? _retryAfter(http.Response res) {
    final s = int.tryParse(res.headers['retry-after'] ?? '');
    return s == null ? null : Duration(seconds: s);
  }

  /// Builds request headers, injecting a Bearer token when [requiresAuth].
  /// Returns null if a token is required but unavailable (caller maps to a Problem).
  Future<Map<String, String>?> _headers({required bool requiresAuth}) async {
    final headers = <String, String>{'Accept': 'application/json'};
    if (requiresAuth) {
      final token = await tokenProvider();
      if (token == null) return null;
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  /// A non-2xx response as a [Problem]: zinc's RFC 7807 body when it sent
  /// one. Anything else (an empty 401 or 429, a proxy's HTML page) keeps only
  /// the status: the card goes by the number.
  static Problem _problemFrom(http.Response res) {
    try {
      final p = Problem.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
      return p.status == 0 ? p.withStatus(res.statusCode) : p;
    } catch (_) {
      return Problem.local(
        'HTTP ${res.statusCode}',
        status: res.statusCode,
        detail: res.body.isEmpty
            ? null
            : res.body.substring(0, min(res.body.length, 200)),
      );
    }
  }
}
