import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/models/game.dart';
import 'package:mobile/providers/game_provider.dart';
import 'package:mobile/services/api_service.dart';

import 'support/fixtures.dart';

Matcher apiError(ApiErrorKind kind, {Object? message}) {
  var matcher = isA<ApiException>().having((e) => e.kind, 'kind', kind);
  if (message != null) matcher = matcher.having((e) => e.message, 'message', message);
  return matcher;
}

/// A pretend server that knows the whole game API.
Future<http.Response> gameServer(http.Request request) async {
  switch ('${request.method} ${request.url.path}') {
    case 'GET /api/v1/game/state':
      return reply(gameStateJson(empire: empireJson(dirty: 100, clean: 30000)));
    case 'POST /api/v1/empire/cook':
      return reply(<String, Object?>{
        'empire': empireJson(dirty: 150100),
        'effort': 6.5,
        'yield_gained': 100,
        'dirty_gained': 150000,
        'heat_added': 16.25,
        'purity_delta': 1.5,
      });
    case 'POST /api/v1/empire/territory':
      return reply(empireJson(territories: 1));
    case 'GET /api/v1/empire/advice':
      return reply(<String, Object?>{
        'source': 'ml',
        'effort': 8.33,
        'predicted_yield': 100,
        'optimal_effort': 8.33,
        'optimal_yield': 100,
        'purity_projection': 90,
        'efficiency_score': 100,
      });
    case 'GET /api/v1/empire/front-types':
      return reply(<Object?>[
        <String, Object?>{'type': 'restaurant', 'label': 'Restaurant', 'suspicion_factor': 1, 'description': 'Cash-heavy.'},
        <String, Object?>{'type': 'car_wash', 'label': 'Car wash', 'suspicion_factor': 0.8, 'description': 'Small payments.'},
      ]);
    case 'POST /api/v1/empire/front':
      return reply(frontJson(id: 9, name: 'Vamonos Pest', type: 'car_wash'), status: 201);
    default:
      if (request.method == 'DELETE' && request.url.path.startsWith('/api/v1/empire/front/')) {
        return reply(frontJson(id: 7, active: false, reason: 'closed by the owner'));
      }
      return refusal('not found', status: 404);
  }
}

void main() {
  group('load', () {
    test('has nothing before the first load', () {
      final game = GameProvider(Harness(gameServer).api);
      expect(game.state, isNull);
      expect(game.empire, isNull);
      expect(game.rules, isNull);
      expect(game.threat, isNull);
      expect(game.cases, isEmpty);
      expect(game.error, isNull);
      expect(game.loading, isFalse);
    });

    test('reads the empire, the rules, the threat and the cases', () async {
      final harness = Harness((request) async => reply(gameStateJson(
            empire: empireJson(name: 'Casa', dirty: 100, clean: 30000, fronts: <Map<String, Object?>>[frontJson()]),
            threat: threatJson(score: 62.4, level: 'high'),
            cases: <Object?>[caseJson(id: 2), caseJson(id: 1)],
          )));
      final game = GameProvider(harness.api);
      await game.load();

      expect(harness.routes, <String>['GET /api/v1/game/state']);
      expect(game.empire?.name, 'Casa');
      expect(game.empire?.cleanMoney, 30000.0);
      expect(game.empire?.activeFronts, hasLength(1));
      expect(game.rules?.optimalEffort, 8.33);
      expect(game.threat?.riskLevel, RiskLevel.high);
      expect(game.cases, hasLength(2));
      expect(game.error, isNull);
      expect(game.loading, isFalse);
    });

    test('tells its listeners when loading starts and when it ends', () async {
      final game = GameProvider(Harness(gameServer).api);
      final seen = <bool>[];
      game.addListener(() => seen.add(game.loading));
      await game.load();
      expect(seen, <bool>[true, false]);
    });

    test('keeps the last known numbers when a refresh fails, and says why', () async {
      var fail503 = false;
      final game = GameProvider(Harness((request) async {
        if (fail503) return refusal('database is down', status: 503);
        return reply(gameStateJson(empire: empireJson(name: 'Casa')));
      }).api);
      await game.load();
      fail503 = true;
      await game.load();

      expect(game.empire?.name, 'Casa');
      expect(game.error, 'database is down');
      expect(game.loading, isFalse);

      fail503 = false;
      await game.load();
      expect(game.error, isNull);
    });

    test('a failure on the first load leaves no state and an error', () async {
      final game = GameProvider(Harness((request) async => refusal('nope', status: 500)).api);
      await game.load();
      expect(game.state, isNull);
      expect(game.error, 'nope');
    });

    test('an answer that is missing a part is reported as not understood', () async {
      final json = gameStateJson()..remove('rules');
      final game = GameProvider(Harness((request) async => reply(json)).api);
      await game.load();
      expect(game.state, isNull);
      expect(game.error, 'The server sent an answer the app did not understand.');
    });

    test('when loads overlap, only the newest counts', () async {
      final first = Completer<http.Response>();
      var calls = 0;
      final game = GameProvider(Harness((request) {
        calls++;
        if (calls == 1) return first.future;
        return Future<http.Response>.value(reply(gameStateJson(empire: empireJson(name: 'Newer'))));
      }).api);

      final slow = game.load();
      await game.load();
      expect(game.empire?.name, 'Newer');

      first.complete(reply(gameStateJson(empire: empireJson(name: 'Older'))));
      await slow;
      expect(game.empire?.name, 'Newer');
      expect(game.loading, isFalse);
    });

    test('a result that arrives after the provider was thrown away is ignored', () async {
      final late = Completer<http.Response>();
      final game = GameProvider(Harness((request) => late.future).api);
      final loading = game.load();
      game.dispose();
      late.complete(reply(gameStateJson()));
      await loading; // must not throw
      expect(game.isDisposed, isTrue);
    });
  });

  group('cooking', () {
    test('posts the effort, returns the result and reloads the game', () async {
      final harness = Harness(gameServer);
      final game = GameProvider(harness.api);
      final result = await game.cook(6.5);

      expect(harness.routes, <String>['POST /api/v1/empire/cook', 'GET /api/v1/game/state']);
      expect(harness.bodyOf(0), <String, Object?>{'effort': 6.5});
      expect(result.yieldGained, 100.0);
      expect(result.dirtyGained, 150000.0);
      expect(result.heatAdded, 16.25);
      expect(game.empire?.dirtyMoney, 100.0); // the reloaded state, not the cook result
    });

    test('shows why a batch failed, and does not reload', () async {
      final harness = Harness((request) async => refusal('effort must be between 1 and 10'));
      final game = GameProvider(harness.api);
      await expectLater(game.cook(99), throwsA(apiError(ApiErrorKind.rejected, message: 'effort must be between 1 and 10')));
      expect(harness.routes, <String>['POST /api/v1/empire/cook']);
    });

    test('a successful cook is still reported when the reload afterwards fails', () async {
      final game = GameProvider(Harness((request) async {
        if (request.method == 'POST') {
          return reply(<String, Object?>{'empire': empireJson(), 'effort': 5, 'yield_gained': 10, 'dirty_gained': 15000, 'heat_added': 12.5, 'purity_delta': 0});
        }
        return refusal('busy', status: 503);
      }).api);
      final result = await game.cook(5);
      expect(result.yieldGained, 10.0);
      expect(game.error, 'busy');
    });

    test('an answer without an empire is not understood', () async {
      final game = GameProvider(Harness((request) async => reply(<String, Object?>{'effort': 5})).api);
      await expectLater(game.cook(5), throwsA(apiError(ApiErrorKind.malformed)));
    });
  });

  group('advice', () {
    test('asks for the effort given, and does not reload anything', () async {
      final harness = Harness(gameServer);
      final game = GameProvider(harness.api);
      final advice = await game.advice(8.33);

      expect(harness.routes, <String>['GET /api/v1/empire/advice']);
      expect(harness.last.url.queryParameters, <String, String>{'effort': '8.33'});
      expect(advice.fromMl, isTrue);
      expect(advice.predictedYield, 100.0);
      expect(advice.efficiencyScore, 100.0);
    });

    test('fails with the server\'s words', () async {
      final game = GameProvider(Harness((request) async => refusal('advice is down', status: 500)).api);
      await expectLater(game.advice(5), throwsA(apiError(ApiErrorKind.server, message: 'advice is down')));
    });
  });

  group('territory', () {
    test('claims the next one, then reloads', () async {
      final harness = Harness(gameServer);
      final game = GameProvider(harness.api);
      final empire = await game.claimTerritory();

      expect(harness.routes, <String>['POST /api/v1/empire/territory', 'GET /api/v1/game/state']);
      expect(jsonDecode(harness.requests[0].body), <String, Object?>{});
      expect(empire.territoryCount, 1);
    });

    test('shows why it was refused, and does not reload', () async {
      final harness = Harness((request) async => refusal('not enough clean money'));
      final game = GameProvider(harness.api);
      await expectLater(game.claimTerritory(), throwsA(apiError(ApiErrorKind.rejected, message: 'not enough clean money')));
      expect(harness.routes, hasLength(1));
    });
  });

  group('fronts', () {
    test('the types are asked for once and then remembered', () async {
      final harness = Harness(gameServer);
      final game = GameProvider(harness.api);
      final first = await game.frontTypes();
      final second = await game.frontTypes();

      expect(first.map((t) => t.label).toList(), <String>['Restaurant', 'Car wash']);
      expect(second, same(first));
      expect(harness.routes, <String>['GET /api/v1/empire/front-types']);
    });

    test('a failed request for the types is not remembered', () async {
      var calls = 0;
      final game = GameProvider(Harness((request) async {
        calls++;
        if (calls == 1) return refusal('types are down', status: 500);
        return reply(<Object?>[<String, Object?>{'type': 'restaurant', 'label': 'Restaurant', 'suspicion_factor': 1, 'description': ''}]);
      }).api);
      await expectLater(game.frontTypes(), throwsA(apiError(ApiErrorKind.server, message: 'types are down')));
      expect(await game.frontTypes(), hasLength(1));
    });

    test('types that are not a list are not understood', () async {
      final game = GameProvider(Harness((request) async => reply(<String, Object?>{'oops': true})).api);
      await expectLater(game.frontTypes(), throwsA(apiError(ApiErrorKind.malformed)));
    });

    test('opening a front posts the name and type, then reloads', () async {
      final harness = Harness(gameServer);
      final game = GameProvider(harness.api);
      final front = await game.openFront(name: 'Vamonos Pest', type: 'car_wash');

      expect(harness.routes, <String>['POST /api/v1/empire/front', 'GET /api/v1/game/state']);
      expect(harness.bodyOf(0), <String, Object?>{'name': 'Vamonos Pest', 'type': 'car_wash'});
      expect(front.id, 9);
      expect(front.name, 'Vamonos Pest');
    });

    test('opening a front can be refused', () async {
      final game = GameProvider(Harness((request) async => refusal('you already have a front with that name', status: 409)).api);
      await expectLater(
        game.openFront(name: 'X', type: 'car_wash'),
        throwsA(apiError(ApiErrorKind.rejected, message: 'you already have a front with that name')),
      );
    });

    test('closing a front deletes it by id, then reloads', () async {
      final harness = Harness(gameServer);
      final game = GameProvider(harness.api);
      final front = await game.closeFront(7);

      expect(harness.routes, <String>['DELETE /api/v1/empire/front/7', 'GET /api/v1/game/state']);
      expect(front.isActive, isFalse);
      expect(front.shutdownReason, 'closed by the owner');
    });
  });
}
