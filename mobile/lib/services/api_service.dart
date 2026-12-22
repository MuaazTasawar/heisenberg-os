import 'dart:async';
import 'dart:convert';
import 'dart:io' show SocketException;

import 'package:http/http.dart' as http;

import 'token_store.dart';

/// What went wrong, so a screen can react (for example, offer a retry when offline).
enum ApiErrorKind {
  /// No answer at all: offline, wrong address, server down.
  network,

  /// The server did not answer in time.
  timeout,

  /// 401: not signed in, or the session ended.
  unauthorized,

  /// 429: too many requests.
  rateLimited,

  /// Another 4xx: the server understood the request and said no.
  rejected,

  /// 5xx: the server had a problem.
  server,

  /// The answer was not what the API promises.
  malformed,
}

/// A failed request. The [message] is always safe to show to the player.
class ApiException implements Exception {
  const ApiException(this.kind, this.message, {this.statusCode, this.retryAfterSeconds});

  final ApiErrorKind kind;
  final String message;

  /// The HTTP status, or null when there was no answer.
  final int? statusCode;

  /// Seconds to wait, for 429 answers that say so.
  final int? retryAfterSeconds;

  @override
  String toString() => 'ApiException($kind, $statusCode): $message';
}

String _waitText(int seconds) {
  if (seconds <= 90) return '$seconds second${seconds == 1 ? '' : 's'}';
  return '${(seconds / 60).ceil()} minutes';
}

const Map<int, String> _statusMessages = <int, String>{
  400: 'That request was not valid.',
  401: 'Please sign in again.',
  403: 'You are not allowed to do that.',
  404: 'We could not find that.',
  409: 'That conflicts with something that already exists.',
  413: 'That request is too large.',
  415: 'That request was not understood.',
};

// For these a 401 is an ordinary answer ("wrong password", "not signed in"), not a lost session.
final RegExp _authPath = RegExp(r'^/auth/(login|login/2fa|register|logout|me)/?$');

/// The data of a successful answer as a map, or a [ApiErrorKind.malformed] error.
Map<String, dynamic> dataMap(Object? data) {
  if (data is Map<String, dynamic>) return data;
  throw const ApiException(ApiErrorKind.malformed, 'The server sent an answer the app did not understand.');
}

/// Talks to the Heisenberg OS API. Every answer is an envelope; this returns its `data`
/// and turns every failure into an [ApiException].
class ApiService {
  ApiService({
    http.Client? client,
    String? baseUrl,
    TokenStore? tokens,
    this.timeout = const Duration(seconds: 15),
  })  : _client = client ?? http.Client(),
        _baseUrl = _withoutTrailingSlashes(baseUrl ?? defaultBaseUrl),
        _tokens = tokens ?? MemoryTokenStore();

  /// Where the API is. The Android emulator reaches the computer it runs on at 10.0.2.2; a phone
  /// needs the computer's address on the network:
  /// `flutter run --dart-define=API_BASE_URL=http://192.168.1.5:8080/api/v1`
  static const String defaultBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:8080/api/v1',
  );

  final http.Client _client;
  final String _baseUrl;
  final TokenStore _tokens;

  /// How long to wait for an answer.
  final Duration timeout;

  /// Called when a request that needs a login is answered with 401 (the session ended). The
  /// token has already been forgotten when this runs.
  void Function()? onUnauthorized;

  static String _withoutTrailingSlashes(String url) => url.replaceAll(RegExp(r'/+$'), '');

  // ---------------------------------------------------------------------------- the token

  Future<String?> readToken() => _tokens.read();

  Future<void> setToken(String token) => _tokens.write(token);

  Future<void> clearToken() => _tokens.clear();

  // --------------------------------------------------------------------------- requests

  Future<Object?> get(String path, {Map<String, Object?>? query}) => _send('GET', path, query: query);

  /// [timeout] replaces the usual one, for the few requests that take long by nature.
  Future<Object?> post(String path, [Object? body, Duration? timeout]) =>
      _send('POST', path, body: body, timeout: timeout);

  Future<Object?> delete(String path, [Object? body]) => _send('DELETE', path, body: body);

  Future<Object?> patch(String path, Object body) => _send('PATCH', path, body: body);

  void close() => _client.close();

  Uri _uri(String path, Map<String, Object?>? query) {
    final normalized = path.startsWith('/') ? path : '/$path';
    final uri = Uri.parse('$_baseUrl$normalized');
    if (query == null || query.isEmpty) return uri;
    final params = <String, String>{
      for (final entry in query.entries)
        if (entry.value != null) entry.key: '${entry.value}',
    };
    return params.isEmpty ? uri : uri.replace(queryParameters: params);
  }

  Future<Object?> _send(String method, String path, {Map<String, Object?>? query, Object? body, Duration? timeout}) async {
    final uri = _uri(path, query);
    final headers = <String, String>{'Accept': 'application/json'};
    final token = await _tokens.read();
    if (token != null && token.isNotEmpty) headers['Authorization'] = 'Bearer $token';

    final http.Response response;
    try {
      response = await _dispatch(method, uri, headers, body).timeout(timeout ?? this.timeout);
    } on TimeoutException {
      throw const ApiException(ApiErrorKind.timeout, 'The server took too long to answer. Please try again.');
    } on SocketException {
      throw const ApiException(ApiErrorKind.network, 'Cannot reach the server. Check your connection and try again.');
    } on http.ClientException {
      throw const ApiException(ApiErrorKind.network, 'Cannot reach the server. Check your connection and try again.');
    }

    try {
      return _unwrap(response);
    } on ApiException catch (error) {
      if (error.kind == ApiErrorKind.unauthorized && !_authPath.hasMatch(path)) {
        await _tokens.clear();
        onUnauthorized?.call();
      }
      rethrow;
    }
  }

  Future<http.Response> _dispatch(String method, Uri uri, Map<String, String> headers, Object? body) {
    switch (method) {
      case 'GET':
        return _client.get(uri, headers: headers);
      case 'POST':
        if (body == null) return _client.post(uri, headers: headers);
        return _client.post(
          uri,
          headers: <String, String>{...headers, 'Content-Type': 'application/json'},
          body: jsonEncode(body),
        );
      case 'DELETE':
        if (body == null) return _client.delete(uri, headers: headers);
        return _client.delete(
          uri,
          headers: <String, String>{...headers, 'Content-Type': 'application/json'},
          body: jsonEncode(body),
        );
      case 'PATCH':
        return _client.patch(
          uri,
          headers: <String, String>{...headers, 'Content-Type': 'application/json'},
          body: jsonEncode(body),
        );
      default:
        throw ArgumentError('Unsupported method $method');
    }
  }

  // --------------------------------------------------------------------------- answers

  Object? _unwrap(http.Response response) {
    final status = response.statusCode;
    final envelope = _decodeEnvelope(response);

    if (status >= 200 && status < 300) {
      if (envelope == null || envelope['success'] != true) {
        throw ApiException(
          ApiErrorKind.malformed,
          'The server sent an answer the app did not understand.',
          statusCode: status,
        );
      }
      return envelope['data'];
    }
    throw _failure(response, envelope);
  }

  Map<String, dynamic>? _decodeEnvelope(http.Response response) {
    final text = utf8.decode(response.bodyBytes, allowMalformed: true).trim();
    if (text.isEmpty) return null;
    try {
      final decoded = jsonDecode(text);
      return decoded is Map<String, dynamic> ? decoded : null;
    } on FormatException {
      return null;
    }
  }

  ApiException _failure(http.Response response, Map<String, dynamic>? envelope) {
    final status = response.statusCode;
    final raw = envelope?['error'];
    final fromServer = raw is String ? raw.trim() : '';

    if (status == 429) {
      final seconds = int.tryParse(response.headers['retry-after'] ?? '');
      final retryAfter = seconds != null && seconds > 0 ? seconds : null;
      final wait = retryAfter == null
          ? ' Please wait a moment.'
          : ' Try again in ${_waitText(retryAfter)}.';
      return ApiException(
        ApiErrorKind.rateLimited,
        'Too many requests.$wait',
        statusCode: status,
        retryAfterSeconds: retryAfter,
      );
    }

    final ApiErrorKind kind;
    if (status == 401) {
      kind = ApiErrorKind.unauthorized;
    } else if (status >= 500) {
      kind = ApiErrorKind.server;
    } else {
      kind = ApiErrorKind.rejected;
    }

    if (fromServer.isNotEmpty) return ApiException(kind, fromServer, statusCode: status);
    if (status >= 500) {
      return ApiException(kind, 'The server had a problem. Please try again.', statusCode: status);
    }
    return ApiException(kind, _statusMessages[status] ?? 'The request failed (HTTP $status).', statusCode: status);
  }
}
