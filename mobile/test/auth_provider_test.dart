import 'dart:convert';
import 'dart:io' show SocketException;

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobile/providers/auth_provider.dart';
import 'package:mobile/services/api_service.dart';
import 'package:mobile/services/token_store.dart';

http.Response reply(Object body, {int status = 200}) {
  return http.Response(jsonEncode(body), status, headers: <String, String>{'content-type': 'application/json; charset=utf-8'});
}

Map<String, Object?> ok(Object? data) => <String, Object?>{'success': true, 'message': 'ok', 'data': data};

Map<String, Object?> failure(String error) => <String, Object?>{'success': false, 'error': error};

const Map<String, Object?> walter = <String, Object?>{'username': 'walter', 'email': 'walt@example.com', 'alias': 'Heisenberg'};

Matcher apiError(ApiErrorKind kind, {Object? message}) {
  var matcher = isA<ApiException>().having((e) => e.kind, 'kind', kind);
  if (message != null) matcher = matcher.having((e) => e.message, 'message', message);
  return matcher;
}

/// An AuthProvider talking to a pretend server, remembering every request it makes.
class Setup {
  Setup(Future<http.Response> Function(http.Request request) handler, {String? token}) {
    tokens = MemoryTokenStore(token);
    api = ApiService(
      client: MockClient((request) {
        requests.add(request);
        return handler(request);
      }),
      baseUrl: 'http://api.test/api/v1',
      tokens: tokens,
      timeout: const Duration(seconds: 2),
    );
    auth = AuthProvider(api);
  }

  late final MemoryTokenStore tokens;
  late final ApiService api;
  late final AuthProvider auth;
  final List<http.Request> requests = <http.Request>[];

  List<String> get routes => requests.map((request) => '${request.method} ${request.url.path}').toList();
}

Future<http.Response> signInServer(http.Request request) async {
  switch ('${request.method} ${request.url.path}') {
    case 'POST /api/v1/auth/login':
      return reply(ok(<String, Object?>{'token': 'jwt-1', 'expires_at': '2026-11-21T00:00:00Z', 'user': walter}));
    case 'POST /api/v1/auth/register':
      return reply(ok(walter), status: 201);
    case 'POST /api/v1/auth/logout':
      return reply(ok(null));
    case 'GET /api/v1/auth/me':
      return reply(ok(walter));
    default:
      return reply(failure('authentication required'), status: 401);
  }
}

void main() {
  group('at the start', () {
    test('nobody is known to be signed in', () {
      final setup = Setup(signInServer);
      expect(setup.auth.status, AuthStatus.unknown);
      expect(setup.auth.user, isNull);
      expect(setup.auth.isAuthenticated, isFalse);
      expect(setup.auth.notice, isNull);
    });
  });

  group('restore', () {
    test('without a saved token the player is anonymous, and the server is not asked', () async {
      final setup = Setup(signInServer);
      await setup.auth.restore();
      expect(setup.auth.status, AuthStatus.anonymous);
      expect(setup.requests, isEmpty);
    });

    test('with a token the server still accepts the player is signed in', () async {
      final setup = Setup(signInServer, token: 'jwt-1');
      await setup.auth.restore();

      expect(setup.auth.status, AuthStatus.authenticated);
      expect(setup.auth.isAuthenticated, isTrue);
      expect(setup.auth.user?.username, 'walter');
      expect(setup.auth.user?.email, 'walt@example.com');
      expect(setup.auth.user?.displayName, 'Heisenberg');
      expect(setup.routes, <String>['GET /api/v1/auth/me']);
      expect(setup.requests.single.headers['Authorization'], 'Bearer jwt-1');
    });

    test('a player without an alias is greeted by username', () async {
      final setup = Setup((request) async => reply(ok(<String, Object?>{'username': 'walter', 'email': 'w@e.co', 'alias': ''})), token: 't');
      await setup.auth.restore();
      expect(setup.auth.user?.displayName, 'walter');
    });

    test('a token the server refuses is forgotten, quietly', () async {
      final setup = Setup((request) async => reply(failure('invalid or expired token'), status: 401), token: 'stale');
      await setup.auth.restore();

      expect(setup.auth.status, AuthStatus.anonymous);
      expect(await setup.tokens.read(), isNull);
      expect(setup.auth.notice, isNull);
    });

    test('a server that cannot be reached leaves things undecided, so the app can offer a retry', () async {
      final setup = Setup((request) async => throw const SocketException('offline'), token: 'jwt-1');
      await expectLater(setup.auth.restore(), throwsA(apiError(ApiErrorKind.network)));

      expect(setup.auth.status, AuthStatus.unknown);
      expect(await setup.tokens.read(), 'jwt-1');
    });

    test('a server error leaves things undecided too', () async {
      final setup = Setup((request) async => reply(failure('boom'), status: 500), token: 'jwt-1');
      await expectLater(setup.auth.restore(), throwsA(apiError(ApiErrorKind.server)));
      expect(setup.auth.status, AuthStatus.unknown);
      expect(await setup.tokens.read(), 'jwt-1');
    });
  });

  group('login', () {
    test('sends the email trimmed and the password exactly as typed, then keeps the token', () async {
      final setup = Setup(signInServer);
      await setup.auth.login(email: '  walt@example.com ', password: ' pass word ');

      expect(setup.auth.status, AuthStatus.authenticated);
      expect(setup.auth.user?.displayName, 'Heisenberg');
      expect(await setup.tokens.read(), 'jwt-1');
      expect(setup.routes, <String>['POST /api/v1/auth/login']);
      expect(jsonDecode(setup.requests.single.body), <String, Object?>{'email': 'walt@example.com', 'password': ' pass word '});
    });

    test('a wrong password shows the server\'s words and changes nothing', () async {
      final setup = Setup((request) async => reply(failure('invalid email or password'), status: 401));
      await expectLater(
        setup.auth.login(email: 'walt@example.com', password: 'wrong'),
        throwsA(apiError(ApiErrorKind.unauthorized, message: 'invalid email or password')),
      );

      expect(setup.auth.status, AuthStatus.unknown);
      expect(await setup.tokens.read(), isNull);
    });

    test('an answer without a token is refused', () async {
      final setup = Setup((request) async => reply(ok(<String, Object?>{'user': walter})));
      await expectLater(setup.auth.login(email: 'walt@example.com', password: 'x'), throwsA(apiError(ApiErrorKind.malformed)));
      expect(await setup.tokens.read(), isNull);
      expect(setup.auth.isAuthenticated, isFalse);
    });

    test('an answer without a user is refused, and no token is kept', () async {
      final setup = Setup((request) async => reply(ok(<String, Object?>{'token': 'jwt-1'})));
      await expectLater(setup.auth.login(email: 'walt@example.com', password: 'x'), throwsA(apiError(ApiErrorKind.malformed)));
      expect(await setup.tokens.read(), isNull);
    });
  });

  group('register', () {
    test('creates the account with tidy fields, then signs in', () async {
      final setup = Setup(signInServer);
      await setup.auth.register(username: ' Walter ', email: ' Walt@Example.com ', password: 'blue-sky-1', alias: ' Heisenberg ');

      expect(setup.routes, <String>['POST /api/v1/auth/register', 'POST /api/v1/auth/login']);
      expect(jsonDecode(setup.requests[0].body), <String, Object?>{
        'username': 'walter',
        'email': 'walt@example.com',
        'password': 'blue-sky-1',
        'alias': 'Heisenberg',
      });
      expect(jsonDecode(setup.requests[1].body), <String, Object?>{'email': 'walt@example.com', 'password': 'blue-sky-1'});
      expect(setup.auth.status, AuthStatus.authenticated);
      expect(await setup.tokens.read(), 'jwt-1');
    });

    test('leaves out an empty alias', () async {
      final setup = Setup(signInServer);
      await setup.auth.register(username: 'walter', email: 'walt@example.com', password: 'blue-sky-1');
      expect((jsonDecode(setup.requests[0].body) as Map<String, dynamic>).containsKey('alias'), isFalse);
    });

    test('shows why the account was refused, and does not try to sign in', () async {
      final setup = Setup((request) async => reply(failure('username is already taken'), status: 409));
      await expectLater(
        setup.auth.register(username: 'walter', email: 'walt@example.com', password: 'blue-sky-1'),
        throwsA(apiError(ApiErrorKind.rejected, message: 'username is already taken')),
      );
      expect(setup.routes, <String>['POST /api/v1/auth/register']);
      expect(setup.auth.status, AuthStatus.unknown);
    });

    test('explains when the account exists but signing in failed', () async {
      final setup = Setup((request) async {
        if (request.url.path.endsWith('/register')) return reply(ok(walter), status: 201);
        return reply(failure('Too many attempts'), status: 429);
      });
      await expectLater(
        setup.auth.register(username: 'walter', email: 'walt@example.com', password: 'blue-sky-1'),
        throwsA(isA<ApiException>().having((e) => e.message, 'message', allOf(contains('Your account was created'), contains('Too many requests')))),
      );
      expect(setup.auth.isAuthenticated, isFalse);
    });
  });

  group('logout', () {
    test('tells the server and forgets the token', () async {
      final setup = Setup(signInServer);
      await setup.auth.login(email: 'walt@example.com', password: 'x');
      await setup.auth.logout();

      expect(setup.routes.last, 'POST /api/v1/auth/logout');
      expect(setup.auth.status, AuthStatus.anonymous);
      expect(setup.auth.user, isNull);
      expect(await setup.tokens.read(), isNull);
    });

    test('works without a connection', () async {
      final setup = Setup((request) async => throw const SocketException('offline'), token: 'jwt-1');
      await setup.auth.logout();
      expect(setup.auth.status, AuthStatus.anonymous);
      expect(await setup.tokens.read(), isNull);
    });
  });

  group('a session that ends on its own', () {
    test('sends the player back to sign in, with a reason', () async {
      final setup = Setup((request) async {
        if (request.url.path.endsWith('/auth/login')) {
          return reply(ok(<String, Object?>{'token': 'jwt-1', 'user': walter}));
        }
        return reply(failure('invalid or expired token'), status: 401);
      });
      await setup.auth.login(email: 'walt@example.com', password: 'x');
      expect(setup.auth.isAuthenticated, isTrue);

      await expectLater(setup.api.get('/game/state'), throwsA(apiError(ApiErrorKind.unauthorized)));

      expect(setup.auth.status, AuthStatus.anonymous);
      expect(setup.auth.user, isNull);
      expect(setup.auth.notice, 'Your session ended. Please sign in again.');
      expect(await setup.tokens.read(), isNull);
    });

    test('the reason goes away once the player signs in again', () async {
      var expired = false;
      final setup = Setup((request) async {
        if (request.url.path.endsWith('/auth/login')) {
          expired = false;
          return reply(ok(<String, Object?>{'token': 'jwt-2', 'user': walter}));
        }
        if (request.url.path.endsWith('/auth/me')) return reply(ok(walter));
        return expired ? reply(failure('invalid or expired token'), status: 401) : reply(ok(null));
      }, token: 'old');
      await setup.auth.restore(); // signed in with the saved token...
      expired = true; // ...which then expires
      await expectLater(setup.api.get('/game/state'), throwsA(apiError(ApiErrorKind.unauthorized)));
      expect(setup.auth.notice, isNotNull);

      await setup.auth.login(email: 'walt@example.com', password: 'x');
      expect(setup.auth.notice, isNull);
      expect(setup.auth.isAuthenticated, isTrue);
    });

    test('a late 401 after the player signed out on purpose is not a lost session', () async {
      final setup = Setup((request) async {
        if (request.url.path.endsWith('/auth/login')) return reply(ok(<String, Object?>{'token': 'jwt-1', 'user': walter}));
        if (request.url.path.endsWith('/auth/logout')) return reply(ok(null));
        return reply(failure('authentication required'), status: 401);
      });
      await setup.auth.login(email: 'walt@example.com', password: 'x');
      await setup.auth.logout();

      // a request that was already on its way when the player signed out
      await expectLater(setup.api.get('/game/state'), throwsA(apiError(ApiErrorKind.unauthorized)));

      expect(setup.auth.status, AuthStatus.anonymous);
      expect(setup.auth.notice, isNull);
    });

    test('a failed sign-in is not a lost session', () async {
      final setup = Setup((request) async => reply(failure('invalid email or password'), status: 401));
      await expectLater(setup.auth.login(email: 'walt@example.com', password: 'bad'), throwsA(apiError(ApiErrorKind.unauthorized)));
      expect(setup.auth.notice, isNull);
    });
  });

  group('discardSession', () {
    test('forgets the token without asking the server', () async {
      final setup = Setup(signInServer, token: 'jwt-1');
      await setup.auth.discardSession();
      expect(setup.auth.status, AuthStatus.anonymous);
      expect(await setup.tokens.read(), isNull);
      expect(setup.requests, isEmpty);
    });
  });

  group('listeners', () {
    test('hear about every change of who is signed in', () async {
      final setup = Setup(signInServer);
      var heard = 0;
      setup.auth.addListener(() => heard++);

      await setup.auth.restore(); // no token: anonymous
      expect(heard, 1);
      await setup.auth.login(email: 'walt@example.com', password: 'x');
      expect(heard, 2);
      await setup.auth.logout();
      expect(heard, 3);
    });

    test('dispose stops the provider from listening to the API', () {
      final setup = Setup(signInServer);
      expect(setup.api.onUnauthorized, isNotNull);
      setup.auth.dispose();
      expect(setup.api.onUnauthorized, isNull);
    });
  });

  group('account', () {
    Future<http.Response> accountServer(http.Request request) async {
      switch ('${request.method} ${request.url.path}') {
        case 'POST /api/v1/auth/password-reset':
          return reply(ok(null), status: 202);
        case 'PATCH /api/v1/auth/me':
          final hidden = (jsonDecode(request.body) as Map<String, dynamic>)['leaderboard_hidden'];
          return reply(ok(<String, Object?>{...walter, 'leaderboard_hidden': hidden}));
        case 'DELETE /api/v1/auth/account':
          final password = (jsonDecode(request.body) as Map<String, dynamic>)['password'];
          if (password != 'iamthedanger') return reply(failure('the password is wrong'), status: 403);
          return reply(ok(null));
      }
      return signInServer(request);
    }

    test('asks for a reset link with the address cleaned up', () async {
      final setup = Setup(accountServer);
      await setup.auth.requestPasswordReset('  Walt@Example.com ');
      expect(setup.routes, <String>['POST /api/v1/auth/password-reset']);
      expect(jsonDecode(setup.requests.single.body), <String, Object?>{'email': 'walt@example.com'});
    });

    test('a server without mail says so', () async {
      final setup = Setup((request) async => reply(failure('password reset by email is not available on this server'), status: 503));
      await expectLater(setup.auth.requestPasswordReset('walt@example.com'), throwsA(isA<ApiException>()));
    });

    test('hides the player from the leaderboard', () async {
      final setup = Setup(accountServer, token: 'jwt-1');
      await setup.auth.restore();
      expect(setup.auth.user?.leaderboardHidden, isFalse);
      await setup.auth.setLeaderboardHidden(true);
      expect(setup.auth.user?.leaderboardHidden, isTrue);
      expect(setup.requests.last.method, 'PATCH');
    });

    test('deleting the account forgets the session and says why', () async {
      final setup = Setup(accountServer, token: 'jwt-1');
      await setup.auth.restore();
      await setup.auth.deleteAccount('iamthedanger');

      expect(setup.auth.status, AuthStatus.anonymous);
      expect(setup.auth.notice, 'Your account and everything in it was deleted.');
      expect(await setup.tokens.read(), isNull);
      expect(setup.requests.last.method, 'DELETE');
      expect(jsonDecode(setup.requests.last.body), <String, Object?>{'password': 'iamthedanger'});
    });

    test('a wrong password keeps the account and the session', () async {
      final setup = Setup(accountServer, token: 'jwt-1');
      await setup.auth.restore();
      await expectLater(setup.auth.deleteAccount('nope'), throwsA(apiError(ApiErrorKind.rejected)));
      expect(setup.auth.status, AuthStatus.authenticated);
      expect(await setup.tokens.read(), 'jwt-1');
    });
  });

  group('two-factor sign-in', () {
    test('the password alone signs nobody in', () async {
      final setup = Setup((request) async => reply(ok(<String, Object?>{'two_factor_required': true, 'challenge': 'signed'})));
      expect(await setup.auth.login(email: 'walt@example.com', password: 'secret-password'), 'signed');
      expect(setup.auth.isAuthenticated, isFalse);
      expect(await setup.tokens.read(), isNull);
    });

    test('the code does', () async {
      final setup = Setup((request) async => reply(ok(<String, Object?>{'token': 'jwt-1', 'user': walter})));
      await setup.auth.finishLogin(challenge: 'signed', code: '123456');
      expect(setup.auth.isAuthenticated, isTrue);
      expect(await setup.tokens.read(), 'jwt-1');
      expect(jsonDecode(setup.requests.single.body), <String, Object?>{'challenge': 'signed', 'code': '123456'});
    });

    test('an expired first step is reported, not treated as a lost session', () async {
      final setup = Setup((request) async => reply(failure('this sign-in took too long - enter your password again'), status: 401));
      await expectLater(setup.auth.finishLogin(challenge: 'old', code: '123456'), throwsA(apiError(ApiErrorKind.unauthorized)));
      expect(setup.auth.notice, isNull);
    });
  });
}
