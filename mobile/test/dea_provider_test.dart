import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/models/game.dart';
import 'package:mobile/providers/dea_provider.dart';

import 'support/fixtures.dart';

Future<http.Response> deaServer(http.Request request) async {
  switch ('${request.method} ${request.url.path}') {
    case 'GET /api/v1/dea/threat':
      return reply(threatJson(score: 62.4, level: 'high', evidence: 3));
    case 'GET /api/v1/dea/history':
      return reply(<Object?>[
        threatJson(id: 3, score: 60, createdAt: '2026-11-12T10:00:00Z'),
        threatJson(id: 2, score: 30, createdAt: '2026-11-08T10:00:00Z'),
        threatJson(id: 1, score: 5, createdAt: '2026-11-02T10:00:00Z'),
      ]);
    case 'GET /api/v1/dea/evidence':
      return reply(<String, Object?>{
        'source': 'ml',
        'count': 2,
        'total_weight': 7.5,
        'top_sources': <Object?>[<String, Object?>{'source': 'Transfer #12', 'kind': 'large_transfer', 'weight': 5}],
      });
    default:
      return refusal('not found', status: 404);
  }
}

void main() {
  test('has nothing before the first load', () {
    final dea = DeaProvider(Harness(deaServer).api);
    expect(dea.threat, isNull);
    expect(dea.history, isNull);
    expect(dea.evidence, isNull);
    expect(dea.series, isEmpty);
    expect(dea.loading, isFalse);
  });

  test('loads the assessment, the history and the evidence', () async {
    final harness = Harness(deaServer);
    final dea = DeaProvider(harness.api);
    await dea.load();

    expect(harness.routes.toSet(), <String>{'GET /api/v1/dea/threat', 'GET /api/v1/dea/history', 'GET /api/v1/dea/evidence'});
    expect(dea.threat?.threatScore, 62.4);
    expect(dea.threat?.riskLevel, RiskLevel.high);
    expect(dea.history, hasLength(3));
    expect(dea.evidence?.count, 2);
    expect(dea.evidence?.topSources.single.source, 'Transfer #12');
    expect(dea.threatError, isNull);
    expect(dea.historyError, isNull);
    expect(dea.evidenceError, isNull);
    expect(dea.loading, isFalse);
  });

  test('asks for the latest 60 history entries', () async {
    final harness = Harness(deaServer);
    await DeaProvider(harness.api).load();
    final history = harness.requests.firstWhere((request) => request.url.path.endsWith('/dea/history'));
    expect(history.url.queryParameters, <String, String>{'limit': '60'});
  });

  test('offers the history as chart points, oldest first', () async {
    final dea = DeaProvider(Harness(deaServer).api);
    await dea.load();
    expect(dea.series.map((point) => point.score).toList(), <double>[5, 30, 60]);
  });

  test('tells its listeners when loading starts and when it ends', () async {
    final dea = DeaProvider(Harness(deaServer).api);
    final seen = <bool>[];
    dea.addListener(() => seen.add(dea.loading));
    await dea.load();
    expect(seen, <bool>[true, false]);
  });

  test('one failing part does not hide the others', () async {
    final dea = DeaProvider(Harness((request) async {
      if (request.url.path.endsWith('/dea/history')) return refusal('history is down', status: 500);
      return deaServer(request);
    }).api);
    await dea.load();

    expect(dea.historyError, 'history is down');
    expect(dea.history, isNull);
    expect(dea.threat, isNotNull);
    expect(dea.threatError, isNull);
    expect(dea.evidence, isNotNull);
    expect(dea.evidenceError, isNull);
    expect(dea.loading, isFalse);
  });

  test('every part can fail on its own', () async {
    for (final broken in <String>['threat', 'history', 'evidence']) {
      final dea = DeaProvider(Harness((request) async {
        if (request.url.path.endsWith('/dea/$broken')) return refusal('$broken is down', status: 503);
        return deaServer(request);
      }).api);
      await dea.load();
      final errors = <String, String?>{'threat': dea.threatError, 'history': dea.historyError, 'evidence': dea.evidenceError};
      expect(errors[broken], '$broken is down');
      expect(errors.entries.where((entry) => entry.key != broken).every((entry) => entry.value == null), isTrue, reason: broken);
    }
  });

  test('an answer of the wrong shape is reported as not understood', () async {
    final dea = DeaProvider(Harness((request) async {
      if (request.url.path.endsWith('/dea/history')) return reply(<String, Object?>{'not': 'a list'});
      return deaServer(request);
    }).api);
    await dea.load();
    expect(dea.historyError, 'The server sent an answer the app did not understand.');
  });

  test('a later success clears the error, and a later failure keeps the old data', () async {
    var failing = true;
    final dea = DeaProvider(Harness((request) async {
      if (failing && request.url.path.endsWith('/dea/threat')) return refusal('threat is down', status: 500);
      return deaServer(request);
    }).api);
    await dea.load();
    expect(dea.threatError, 'threat is down');

    failing = false;
    await dea.load();
    expect(dea.threatError, isNull);
    expect(dea.threat, isNotNull);

    failing = true;
    await dea.load();
    expect(dea.threatError, 'threat is down');
    expect(dea.threat?.threatScore, 62.4);
  });

  test('when loads overlap, only the newest counts', () async {
    final first = Completer<http.Response>();
    var threatCalls = 0;
    final dea = DeaProvider(Harness((request) {
      if (request.url.path.endsWith('/dea/threat')) {
        threatCalls++;
        if (threatCalls == 1) return first.future;
        return Future<http.Response>.value(reply(threatJson(score: 80, level: 'critical')));
      }
      return deaServer(request);
    }).api);

    final slow = dea.load();
    await dea.load();
    expect(dea.threat?.threatScore, 80.0);

    first.complete(reply(threatJson(score: 5)));
    await slow;
    expect(dea.threat?.threatScore, 80.0);
    expect(dea.loading, isFalse);
  });

  test('a result that arrives after the provider was thrown away is ignored', () async {
    final late = Completer<http.Response>();
    final dea = DeaProvider(Harness((request) => late.future).api);
    final loading = dea.load();
    dea.dispose();
    late.complete(reply(threatJson()));
    await loading; // must not throw
    expect(dea.isDisposed, isTrue);
  });
}
