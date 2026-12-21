import 'dart:async';
import 'dart:convert';
import 'dart:io' show SocketException;

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobile/services/api_service.dart';
import 'package:mobile/services/token_store.dart';

const String base = 'http://api.test/api/v1';

ApiService serviceFor(
  MockClientHandler handler, {
  TokenStore? tokens,
  Duration timeout = const Duration(seconds: 2),
  String baseUrl = base,
}) {
  return ApiService(client: MockClient(handler), baseUrl: baseUrl, tokens: tokens ?? MemoryTokenStore(), timeout: timeout);
}

http.Response answer(Object body, {int status = 200, Map<String, String> headers = const <String, String>{}}) {
  return http.Response(
    jsonEncode(body),
    status,
    headers: <String, String>{'content-type': 'application/json; charset=utf-8', ...headers},
  );
}

Map<String, Object?> ok(Object? data) => <String, Object?>{'success': true, 'message': 'ok', 'data': data};

Map<String, Object?> failure(String error) => <String, Object?>{'success': false, 'error': error};

Matcher apiError(ApiErrorKind kind, {Object? message, int? status}) {
  var matcher = isA<ApiException>().having((e) => e.kind, 'kind', kind);
  if (message != null) matcher = matcher.having((e) => e.message, 'message', message);
  if (status != null) matcher = matcher.having((e) => e.statusCode, 'statusCode', status);
  return matcher;
}

void main() {
  group('the address', () {
    test('defaults to the Android emulator\'s view of the computer', () {
      expect(ApiService.defaultBaseUrl, 'http://10.0.2.2:8080/api/v1');
    });

    test('is joined with the path, whatever slashes are given', () async {
      final seen = <Uri>[];
      Future<http.Response> handler(http.Request request) async {
        seen.add(request.url);
        return answer(ok(null));
      }

      await serviceFor(handler, baseUrl: 'http://api.test/api/v1/').get('/empire');
      await serviceFor(handler, baseUrl: 'http://api.test/api/v1').get('empire');
      await serviceFor(handler, baseUrl: 'http://api.test/api/v1///').get('/empire/fronts');

      expect(seen.map((uri) => uri.toString()).toList(), <String>[
        'http://api.test/api/v1/empire',
        'http://api.test/api/v1/empire',
        'http://api.test/api/v1/empire/fronts',
      ]);
    });

    test('carries query parameters, leaving out the ones that are null', () async {
      late Uri seen;
      final service = serviceFor((request) async {
        seen = request.url;
        return answer(ok(null));
      });

      await service.get('/transactions', query: <String, Object?>{'limit': 10, 'offset': 20, 'flagged': true, 'skipped': null});

      expect(seen.path, '/api/v1/transactions');
      expect(seen.queryParameters, <String, String>{'limit': '10', 'offset': '20', 'flagged': 'true'});
    });

    test('has no question mark when every parameter is null', () async {
      late Uri seen;
      final service = serviceFor((request) async {
        seen = request.url;
        return answer(ok(null));
      });
      await service.get('/transactions', query: <String, Object?>{'flagged': null});
      expect(seen.toString(), 'http://api.test/api/v1/transactions');
    });
  });

  group('what is sent', () {
    test('asks for JSON and sends no token when there is none', () async {
      late http.Request seen;
      final service = serviceFor((request) async {
        seen = request;
        return answer(ok(null));
      });
      await service.get('/game/state');

      expect(seen.method, 'GET');
      expect(seen.headers['Accept'], 'application/json');
      expect(seen.headers.containsKey('Authorization'), isFalse);
    });

    test('sends the saved token as a Bearer token', () async {
      late http.Request seen;
      final service = serviceFor((request) async {
        seen = request;
        return answer(ok(null));
      }, tokens: MemoryTokenStore('abc.def.ghi'));
      await service.get('/game/state');
      expect(seen.headers['Authorization'], 'Bearer abc.def.ghi');
    });

    test('picks up a token that is saved later', () async {
      final tokens = MemoryTokenStore();
      late http.Request seen;
      final service = serviceFor((request) async {
        seen = request;
        return answer(ok(null));
      }, tokens: tokens);

      await service.get('/auth/me');
      expect(seen.headers.containsKey('Authorization'), isFalse);

      await service.setToken('fresh');
      await service.get('/auth/me');
      expect(seen.headers['Authorization'], 'Bearer fresh');
    });

    test('posts a JSON body with a JSON content type', () async {
      late http.Request seen;
      final service = serviceFor((request) async {
        seen = request;
        return answer(ok(<String, Object?>{'token': 't'}), status: 201);
      });
      await service.post('/auth/login', <String, Object?>{'email': 'a@b.co', 'password': 'p\u00e4ss'});

      expect(seen.method, 'POST');
      expect(seen.headers['Content-Type'], startsWith('application/json'));
      expect(jsonDecode(seen.body), <String, Object?>{'email': 'a@b.co', 'password': 'p\u00e4ss'});
    });

    test('posts nothing at all when there is no body', () async {
      late http.Request seen;
      final service = serviceFor((request) async {
        seen = request;
        return answer(ok(null));
      });
      await service.post('/auth/logout');

      expect(seen.method, 'POST');
      expect(seen.body, isEmpty);
      expect(seen.headers.containsKey('Content-Type'), isFalse);
    });

    test('deletes', () async {
      late http.Request seen;
      final service = serviceFor((request) async {
        seen = request;
        return answer(ok(null));
      });
      await service.delete('/empire/front/7');
      expect(seen.method, 'DELETE');
      expect(seen.url.path, '/api/v1/empire/front/7');
    });
  });

  group('what comes back', () {
    test('is the data of the envelope', () async {
      final service = serviceFor((request) async => answer(ok(<String, Object?>{'empire': <String, Object?>{'id': 1}})));
      final data = await service.get('/game/state');
      expect(data, <String, Object?>{'empire': <String, Object?>{'id': 1}});
    });

    test('is accepted for any 2xx status', () async {
      for (final status in <int>[200, 201, 202, 299]) {
        final service = serviceFor((request) async => answer(ok(<String, Object?>{'status': status}), status: status));
        expect(await service.get('/x'), <String, Object?>{'status': status});
      }
    });

    test('can be a list or nothing', () async {
      final list = serviceFor((request) async => answer(ok(<Object?>[1, 2])));
      expect(await list.get('/x'), <Object?>[1, 2]);
      final nothing = serviceFor((request) async => answer(ok(null)));
      expect(await nothing.get('/x'), isNull);
    });

    test('reads accents correctly even when the server does not say the content type', () async {
      final service = serviceFor((request) async {
        return http.Response.bytes(utf8.encode(jsonEncode(failure('Pa\u00f1o is taken'))), 409, headers: const <String, String>{});
      });
      await expectLater(service.get('/x'), throwsA(apiError(ApiErrorKind.rejected, message: 'Pa\u00f1o is taken')));
    });

    test('dataMap accepts a map and refuses anything else', () {
      expect(dataMap(<String, dynamic>{'a': 1}), <String, dynamic>{'a': 1});
      expect(() => dataMap(<Object?>[1]), throwsA(apiError(ApiErrorKind.malformed)));
      expect(() => dataMap(null), throwsA(apiError(ApiErrorKind.malformed)));
    });
  });

  group('failures', () {
    test('show the reason the server gives', () async {
      final service = serviceFor((request) async => answer(failure('password must be at least 8 characters; username is taken'), status: 400));
      await expectLater(
        service.post('/auth/register', <String, Object?>{}),
        throwsA(apiError(ApiErrorKind.rejected, message: 'password must be at least 8 characters; username is taken', status: 400)),
      );
    });

    test('use a plain message for a status without a reason', () async {
      final messages = <int, String>{
        400: 'That request was not valid.',
        403: 'You are not allowed to do that.',
        404: 'We could not find that.',
        409: 'That conflicts with something that already exists.',
        413: 'That request is too large.',
        415: 'That request was not understood.',
        418: 'The request failed (HTTP 418).',
      };
      for (final entry in messages.entries) {
        final service = serviceFor((request) async => answer(<String, Object?>{'success': false}, status: entry.key));
        await expectLater(service.get('/x'), throwsA(apiError(ApiErrorKind.rejected, message: entry.value, status: entry.key)));
      }
    });

    test('show what Saul says when he cannot be reached', () async {
      final service = serviceFor((request) async => answer(failure('Saul is not available (no API key configured)'), status: 503));
      await expectLater(
        service.post('/legal/consult', <String, Object?>{'charge': 'x'}),
        throwsA(apiError(ApiErrorKind.server, message: 'Saul is not available (no API key configured)', status: 503)),
      );
    });

    test('never show a page that a proxy sent instead of JSON', () async {
      final service = serviceFor((request) async => http.Response('<html><body>502 Bad Gateway</body></html>', 502));
      await expectLater(service.get('/x'), throwsA(apiError(ApiErrorKind.server, message: 'The server had a problem. Please try again.', status: 502)));
    });

    test('treat 429 as a request to wait, with the time when the server says it', () async {
      final waits = <String, String>{
        '7': 'Too many requests. Try again in 7 seconds.',
        '1': 'Too many requests. Try again in 1 second.',
        'soon': 'Too many requests. Please wait a moment.',
        '0': 'Too many requests. Please wait a moment.',
      };
      for (final entry in waits.entries) {
        final service = serviceFor((request) async => answer(failure('slow down'), status: 429, headers: <String, String>{'retry-after': entry.key}));
        await expectLater(service.get('/x'), throwsA(apiError(ApiErrorKind.rateLimited, message: entry.value, status: 429)));
      }
      final seconds = serviceFor((request) async => answer(failure('slow down'), status: 429, headers: <String, String>{'retry-after': '7'}));
      await expectLater(seconds.get('/x'), throwsA(isA<ApiException>().having((e) => e.retryAfterSeconds, 'retryAfterSeconds', 7)));
    });

    test('are reported as network trouble when nothing answers', () async {
      final refused = serviceFor((request) async => throw const SocketException('Connection refused'));
      await expectLater(refused.get('/x'), throwsA(apiError(ApiErrorKind.network, message: 'Cannot reach the server. Check your connection and try again.')));

      final client = serviceFor((request) async => throw http.ClientException('Connection closed'));
      await expectLater(client.get('/x'), throwsA(apiError(ApiErrorKind.network)));
    });

    test('are reported as a timeout when the answer takes too long', () async {
      final service = serviceFor((request) => Completer<http.Response>().future, timeout: const Duration(milliseconds: 50));
      await expectLater(service.get('/x'), throwsA(apiError(ApiErrorKind.timeout, message: 'The server took too long to answer. Please try again.')));
    });

    test('a slow request may be given more time than the others', () async {
      final service = serviceFor((request) async {
        await Future<void>.delayed(const Duration(milliseconds: 150));
        return answer(ok(1));
      }, timeout: const Duration(milliseconds: 30));
      await expectLater(service.post('/x', null), throwsA(apiError(ApiErrorKind.timeout)));
      expect(await service.post('/x', null, const Duration(seconds: 5)), 1);
    });

    test('are malformed when a success is not an envelope', () async {
      final text = serviceFor((request) async => http.Response('hello', 200));
      await expectLater(text.get('/x'), throwsA(apiError(ApiErrorKind.malformed, status: 200)));

      final list = serviceFor((request) async => http.Response('[1,2]', 200));
      await expectLater(list.get('/x'), throwsA(apiError(ApiErrorKind.malformed)));

      final notSuccess = serviceFor((request) async => answer(<String, Object?>{'success': false, 'data': 1}));
      await expectLater(notSuccess.get('/x'), throwsA(apiError(ApiErrorKind.malformed)));

      final empty = serviceFor((request) async => http.Response('', 200));
      await expectLater(empty.get('/x'), throwsA(apiError(ApiErrorKind.malformed)));
    });
  });

  group('a lost session', () {
    test('forgets the token and tells the app, for a request that needs a login', () async {
      final tokens = MemoryTokenStore('old');
      var told = 0;
      final service = serviceFor((request) async => answer(failure('invalid or expired token'), status: 401), tokens: tokens);
      service.onUnauthorized = () => told++;

      await expectLater(service.get('/game/state'), throwsA(apiError(ApiErrorKind.unauthorized, message: 'invalid or expired token', status: 401)));

      expect(await tokens.read(), isNull);
      expect(told, 1);
    });

    test('is an ordinary answer for the sign-in endpoints', () async {
      for (final path in <String>['/auth/login', '/auth/register', '/auth/logout', '/auth/me']) {
        final tokens = MemoryTokenStore('keep');
        var told = 0;
        final service = serviceFor((request) async => answer(failure('invalid email or password'), status: 401), tokens: tokens);
        service.onUnauthorized = () => told++;

        await expectLater(service.post(path, <String, Object?>{}), throwsA(apiError(ApiErrorKind.unauthorized, message: 'invalid email or password')));

        expect(await tokens.read(), 'keep', reason: path);
        expect(told, 0, reason: path);
      }
    });

    test('does not need anyone to be listening', () async {
      final service = serviceFor((request) async => answer(failure('no'), status: 401), tokens: MemoryTokenStore('t'));
      await expectLater(service.get('/empire'), throwsA(apiError(ApiErrorKind.unauthorized)));
    });

    test('is not caused by other failures', () async {
      final tokens = MemoryTokenStore('keep');
      var told = 0;
      final service = serviceFor((request) async => answer(failure('nope'), status: 403), tokens: tokens);
      service.onUnauthorized = () => told++;
      await expectLater(service.get('/empire'), throwsA(apiError(ApiErrorKind.rejected, status: 403)));
      expect(await tokens.read(), 'keep');
      expect(told, 0);
    });
  });

  group('the token', () {
    test('is saved, read and forgotten', () async {
      final service = serviceFor((request) async => answer(ok(null)));
      expect(await service.readToken(), isNull);
      await service.setToken('abc');
      expect(await service.readToken(), 'abc');
      await service.clearToken();
      expect(await service.readToken(), isNull);
    });
  });
}
