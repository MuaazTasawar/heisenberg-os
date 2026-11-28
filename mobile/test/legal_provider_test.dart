import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/models/game.dart';
import 'package:mobile/providers/legal_provider.dart';
import 'package:mobile/services/api_service.dart';

import 'support/fixtures.dart';

List<Object?> cases(int from, int count) => <Object?>[for (var i = 0; i < count; i++) caseJson(id: from - i, charge: 'Charge ${from - i}')];

Matcher apiError(ApiErrorKind kind, {Object? message}) {
  var matcher = isA<ApiException>().having((e) => e.kind, 'kind', kind);
  if (message != null) matcher = matcher.having((e) => e.message, 'message', message);
  return matcher;
}

void main() {
  group('the case files', () {
    test('start empty', () {
      final legal = LegalProvider(Harness((request) async => reply(pageJson(<Object?>[]))).api);
      expect(legal.items, isEmpty);
      expect(legal.hasMore, isFalse);
      expect(legal.loading, isFalse);
      expect(legal.error, isNull);
    });

    test('load the first ten', () async {
      final harness = Harness((request) async => reply(pageJson(cases(12, 10), total: 12)));
      final legal = LegalProvider(harness.api);
      await legal.reload();

      expect(harness.last.url.path, '/api/v1/legal/cases');
      expect(harness.last.url.queryParameters, <String, String>{'limit': '10', 'offset': '0'});
      expect(legal.items, hasLength(10));
      expect(legal.items.first.charge, 'Charge 12');
      expect(legal.total, 12);
      expect(legal.hasMore, isTrue);
    });

    test('tell their listeners when loading starts and when it ends', () async {
      final legal = LegalProvider(Harness((request) async => reply(pageJson(cases(2, 2)))).api);
      final seen = <bool>[];
      legal.addListener(() => seen.add(legal.loading));
      await legal.reload();
      expect(seen, <bool>[true, false]);
    });

    test('load more below, using what is shown as the offset, and stop at the end', () async {
      final harness = Harness((request) async {
        final offset = int.parse(request.url.queryParameters['offset']!);
        return reply(pageJson(offset == 0 ? cases(12, 10) : cases(2, 2), total: 12, offset: offset));
      });
      final legal = LegalProvider(harness.api);
      await legal.reload();
      await legal.loadMore();
      expect(harness.last.url.queryParameters['offset'], '10');
      expect(legal.items, hasLength(12));
      expect(legal.hasMore, isFalse);

      final before = harness.requests.length;
      await legal.loadMore();
      expect(harness.requests.length, before);
    });

    test('keep what is shown when a refresh fails', () async {
      var failing = false;
      final legal = LegalProvider(Harness((request) async {
        if (failing) return refusal('files are down', status: 500);
        return reply(pageJson(cases(3, 3)));
      }).api);
      await legal.reload();
      failing = true;
      await legal.reload();
      expect(legal.error, 'files are down');
      expect(legal.items, hasLength(3));
      failing = false;
      await legal.reload();
      expect(legal.error, isNull);
    });

    test('ignore an old answer when loads overlap', () async {
      final first = Completer<http.Response>();
      var calls = 0;
      final legal = LegalProvider(Harness((request) {
        calls++;
        if (calls == 1) return first.future;
        return Future<http.Response>.value(reply(pageJson(cases(1, 1))));
      }).api);
      final slow = legal.reload();
      await legal.reload();
      first.complete(reply(pageJson(cases(5, 5))));
      await slow;
      expect(legal.items, hasLength(1));
    });
  });

  group('asking Saul', () {
    test('sends only the charge when nothing else was written', () async {
      final harness = Harness((request) async {
        if (request.method == 'POST') return reply(caseJson(id: 50, charge: 'Possession'), status: 201);
        return reply(pageJson(<Object?>[]));
      });
      final legal = LegalProvider(harness.api);
      final saved = await legal.consult(charge: '  Possession  ');

      expect(harness.bodyOf(0), <String, Object?>{'charge': 'Possession'});
      expect(saved.charge, 'Possession');
      expect(saved.advice, 'Say nothing.');
      expect(harness.routes, <String>['POST /api/v1/legal/consult', 'GET /api/v1/legal/cases']);
    });

    test('sends the evidence and the situation, trimmed, when they were written', () async {
      final harness = Harness((request) async {
        if (request.method == 'POST') return reply(caseJson());
        return reply(pageJson(<Object?>[]));
      });
      await LegalProvider(harness.api).consult(charge: 'Possession', evidence: '  a bag of blue  ', situation: '  I was at work  ');
      expect(harness.bodyOf(0), <String, Object?>{'charge': 'Possession', 'evidence': 'a bag of blue', 'player_context': 'I was at work'});
    });

    test('leaves out parts that are only white space', () async {
      final harness = Harness((request) async {
        if (request.method == 'POST') return reply(caseJson());
        return reply(pageJson(<Object?>[]));
      });
      await LegalProvider(harness.api).consult(charge: 'Possession', evidence: '   ', situation: '\n');
      expect(harness.bodyOf(0), <String, Object?>{'charge': 'Possession'});
    });

    test('reloads the case files after the consultation', () async {
      var listed = 0;
      final legal = LegalProvider(Harness((request) async {
        if (request.method == 'POST') return reply(caseJson(id: 50));
        listed++;
        return reply(pageJson(cases(1, 1)));
      }).api);
      await legal.consult(charge: 'Possession');
      expect(listed, 1);
      expect(legal.items, hasLength(1));
    });

    test('shows Saul\'s own words when he cannot be reached, and does not reload', () async {
      for (final entry in <int, String>{503: 'Saul is not available (no API key configured)', 502: 'Saul is not answering right now'}.entries) {
        final harness = Harness((request) async => refusal(entry.value, status: entry.key));
        await expectLater(
          LegalProvider(harness.api).consult(charge: 'Possession'),
          throwsA(apiError(ApiErrorKind.server, message: entry.value)),
        );
        expect(harness.routes, <String>['POST /api/v1/legal/consult']);
      }
    });

    test('shows the rate limit message', () async {
      final legal = LegalProvider(Harness((request) async => refusal('slow down', status: 429)).api);
      await expectLater(legal.consult(charge: 'x'), throwsA(apiError(ApiErrorKind.rateLimited, message: 'Too many requests. Please wait a moment.')));
    });

    test('an answer that is not a case is not understood', () async {
      final legal = LegalProvider(Harness((request) async => reply(<Object?>[])).api);
      await expectLater(legal.consult(charge: 'x'), throwsA(apiError(ApiErrorKind.malformed)));
    });
  });

  test('a result that arrives after the provider was thrown away is ignored', () async {
    final late = Completer<http.Response>();
    final legal = LegalProvider(Harness((request) => late.future).api);
    final loading = legal.reload();
    legal.dispose();
    late.complete(reply(pageJson(cases(2, 2))));
    await loading; // must not throw
    expect(legal.isDisposed, isTrue);
    expect(CaseStatus.values, isNotEmpty);
  });
}
