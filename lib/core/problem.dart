import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;

/// RFC 7807 Problem Details: the single error currency across the app (the
/// shape zinc returns). House rule: never throw across boundaries; convert to
/// `Result<T>` and carry a `Problem` on failure.
///
/// A problem is never shown as it is. [title], [detail] and the exception
/// text are for the log and the Details box only; the words on screen come
/// from `ErrorWords` (lib/core/error_words.dart), by [code].
class Problem implements Exception {
  final String type;
  final String title;
  final int status;
  final String? detail;
  final String? instance;

  /// zinc's trace: the W3C traceparent of the request, such as
  /// `00-eef1596eaf847f160beec0e3924cf5df-e879a2f1a446a4b0-01`. Set by
  /// ApiClient from the reply, or from the traceparent it sent when the reply
  /// had none (offline, timeout), so every failure has a reference.
  final String? traceId;

  /// zinc's extra fields, such as `limitKey` and `limitValue` of
  /// tier_insufficient, `reason` of nudge_not_allowed, or `dayStatus`.
  final Map<String, dynamic>? data;

  /// Field errors of a 400: field name to messages. zinc's validation_error
  /// sends them in `data.errors`; ASP.NET's own model check in `errors`.
  final Map<String, List<String>>? errors;

  /// From a 429's Retry-After header.
  final Duration? retryAfter;

  /// The request, with ids taken out: `PUT /api/v1.0/Habit/{id}/{id}`.
  final String? request;

  /// When it failed.
  final DateTime? at;

  const Problem({
    required this.type,
    required this.title,
    required this.status,
    this.detail,
    this.instance,
    this.traceId,
    this.data,
    this.errors,
    this.retryAfter,
    this.request,
    this.at,
  });

  factory Problem.fromJson(Map<String, dynamic> json) {
    final data = json['data'];
    return Problem(
      type: json['type'] as String? ?? 'about:blank',
      title: json['title'] as String? ?? 'Error',
      status: (json['status'] as num?)?.toInt() ?? 0,
      detail: json['detail'] as String?,
      instance: json['instance'] as String?,
      traceId: json['traceId'] as String?,
      data: data is Map<String, dynamic> ? data : null,
      errors: _errors(
        json['errors'] ??
            (data is Map<String, dynamic> ? data['errors'] : null),
      ),
    );
  }

  static Map<String, List<String>>? _errors(Object? raw) {
    if (raw is! Map) return null;
    return {
      for (final e in raw.entries)
        '${e.key}': [
          if (e.value is List)
            for (final m in e.value as List) '$m'
          else
            '${e.value}',
        ],
    };
  }

  /// Locally-generated problems for failures that never reach the server.
  factory Problem.local(
    String title, {
    int status = 0,
    String? detail,
    String type = 'about:blank',
    Map<String, dynamic>? data,
  }) => Problem(
    type: type,
    title: title,
    status: status,
    detail: detail,
    data: data,
  );

  /// The request got no answer. A timeout (zinc too slow) and no connection
  /// (the phone is offline) are told apart: they need different words.
  static Problem network(Object error) => error is TimeoutException
      ? Problem.local('Timeout', detail: '$error', type: 'neon:timeout')
      : Problem.local(
          'Offline',
          // ClientException's text carries the full address (user ids,
          // what was searched); the log and Details keep only its message.
          detail: error is http.ClientException ? error.message : '$error',
          type: _offline(error) ? 'neon:offline' : 'neon:network',
        );

  /// No route to zinc: no network, DNS failed, connection refused or reset.
  static bool _offline(Object error) =>
      error is SocketException ||
      error is HandshakeException ||
      '$error'.contains('SocketException') ||
      '$error'.contains('Connection closed') ||
      '$error'.contains('Failed host lookup');

  /// The server answered with something the app can't read.
  static Problem decoding(Object error) => Problem.local(
    'Unexpected response',
    detail: '$error',
    type: 'neon:decoding',
  );

  static const unauthenticated = Problem(
    type: 'neon:unauthenticated',
    title: 'Not signed in',
    status: 401,
  );

  /// What went wrong, as a code: the last part of [type]
  /// (`…/v1/tier_insufficient` is `tier_insufficient`), or the type itself
  /// for the app's own (`neon:offline`). Empty when the type names no code
  /// (`about:blank`, ASP.NET's rfc links): then the [status] decides.
  String get code {
    if (type.startsWith('neon:')) return type;
    // Only zinc's own problems (…/docs/…/v1/<id>). ASP.NET's defaults, such
    // as a crash's https://tools.ietf.org/html/rfc9110#section-15.6.1, name
    // no problem: their last segment is "rfc9110".
    final segments = Uri.tryParse(type)?.pathSegments ?? const <String>[];
    if (!segments.contains('docs')) return '';
    final last = segments.lastOrNull ?? '';
    return RegExp(r'^[a-z][a-z0-9_]*$').hasMatch(last) ? last : '';
  }

  /// The code for Details, Copy details and the log: [code], or
  /// `server_error` for a 5xx that names no problem (a crash).
  String? get codeLabel => code.isNotEmpty
      ? code
      : status >= 500
      ? 'server_error'
      : null;

  /// The request got no answer at all: offline, timeout, connection lost.
  bool get noAnswer =>
      const {'neon:offline', 'neon:timeout', 'neon:network'}.contains(type);

  /// [traceId]'s trace part, as a short reference people can read out:
  /// `EEF1-596E`. Null without a trace.
  String? get reference {
    final m = RegExp(r'^[0-9a-f]{2}-([0-9a-f]{32})-').firstMatch(traceId ?? '');
    if (m == null) return null;
    final t = m.group(1)!.toUpperCase();
    return '${t.substring(0, 4)}-${t.substring(4, 8)}';
  }

  /// This problem with what ApiClient knows of the request added.
  Problem withRequest({
    String? traceId,
    Duration? retryAfter,
    String? request,
    DateTime? at,
  }) => Problem(
    type: type,
    title: title,
    status: status,
    detail: detail,
    instance: instance,
    traceId: this.traceId ?? traceId,
    data: data,
    errors: errors,
    retryAfter: retryAfter ?? this.retryAfter,
    request: request ?? this.request,
    at: at ?? this.at,
  );

  Problem withStatus(int status) => Problem(
    type: type,
    title: title,
    status: status,
    detail: detail,
    instance: instance,
    traceId: traceId,
    data: data,
    errors: errors,
    retryAfter: retryAfter,
    request: request,
    at: at,
  );

  @override
  String toString() =>
      'Problem($status ${code.isEmpty ? title : code}'
      '${detail != null ? ': $detail' : ''})';
}

/// Minimal `Result` type — `Ok` on success, `Err` carrying a [Problem] on failure.
/// Use Dart pattern matching: `switch (result) { case Ok(:final value): … }`.
sealed class Result<T> {
  const Result();
}

class Ok<T> extends Result<T> {
  final T value;
  const Ok(this.value);
}

class Err<T> extends Result<T> {
  final Problem problem;
  const Err(this.problem);
}
