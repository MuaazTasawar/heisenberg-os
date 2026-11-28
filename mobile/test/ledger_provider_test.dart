import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/providers/ledger_provider.dart';
import 'package:mobile/services/api_service.dart';

import 'support/fixtures.dart';

List<Object?> rows(int from, int count) => <Object?>[for (var i = 0; i < count; i++) transactionJson(id: from - i, description: 'Row ${from - i}')];

Matcher apiError(ApiErrorKind kind, {Object? message}) {
  var matcher = isA<ApiException>().having((e) => e.kind, 'kind', kind);
  if (message != null) matcher = matcher.having((e) => e.message, 'message', message);
  return matcher;
}

void main() {
  group('the first page', () {
    test('starts empty', () {
      final ledger = LedgerProvider(Harness((request) async => reply(pageJson(<Object?>[]))).api);
      expect(ledger.items, isEmpty);
      expect(ledger.total, 0);
      expect(ledger.hasMore, isFalse);
      expect(ledger.flaggedOnly, isFalse);
      expect(ledger.loading, isFalse);
      expect(ledger.error, isNull);
    });

    test('asks for ten transfers from the start', () async {
      final harness = Harness((request) async => reply(pageJson(rows(25, 10), total: 25)));
      final ledger = LedgerProvider(harness.api);
      await ledger.reload();

      expect(harness.last.url.path, '/api/v1/transactions');
      expect(harness.last.url.queryParameters, <String, String>{'limit': '10', 'offset': '0'});
      expect(ledger.items, hasLength(10));
      expect(ledger.items.first.description, 'Row 25');
      expect(ledger.total, 25);
      expect(ledger.hasMore, isTrue);
    });

    test('tells its listeners when loading starts and when it ends', () async {
      final ledger = LedgerProvider(Harness((request) async => reply(pageJson(rows(3, 3)))).api);
      final seen = <bool>[];
      ledger.addListener(() => seen.add(ledger.loading));
      await ledger.reload();
      expect(seen, <bool>[true, false]);
    });

    test('a different page size is used for the requests', () async {
      final harness = Harness((request) async => reply(pageJson(rows(3, 3))));
      await LedgerProvider(harness.api, pageSize: 3).reload();
      expect(harness.last.url.queryParameters['limit'], '3');
    });

    test('a failure sets the error and keeps what was shown', () async {
      var failing = false;
      final ledger = LedgerProvider(Harness((request) async {
        if (failing) return refusal('ledger is down', status: 500);
        return reply(pageJson(rows(3, 3)));
      }).api);
      await ledger.reload();
      failing = true;
      await ledger.reload();

      expect(ledger.error, 'ledger is down');
      expect(ledger.items, hasLength(3));
      expect(ledger.loading, isFalse);

      failing = false;
      await ledger.reload();
      expect(ledger.error, isNull);
    });

    test('an answer that is not a page is not understood', () async {
      final ledger = LedgerProvider(Harness((request) async => reply(<Object?>[1, 2])).api);
      await ledger.reload();
      expect(ledger.error, 'The server sent an answer the app did not understand.');
    });
  });

  group('more pages', () {
    test('loads the next page below the ones shown, using what is shown as the offset', () async {
      final harness = Harness((request) async {
        final offset = int.parse(request.url.queryParameters['offset']!);
        return reply(pageJson(offset == 0 ? rows(25, 10) : rows(15, 10), total: 25, offset: offset));
      });
      final ledger = LedgerProvider(harness.api);
      await ledger.reload();
      await ledger.loadMore();

      expect(harness.last.url.queryParameters, <String, String>{'limit': '10', 'offset': '10'});
      expect(ledger.items, hasLength(20));
      expect(ledger.items[10].description, 'Row 15');
      expect(ledger.hasMore, isTrue);
    });

    test('stops when everything is shown', () async {
      final harness = Harness((request) async {
        final offset = int.parse(request.url.queryParameters['offset']!);
        return reply(pageJson(offset == 0 ? rows(12, 10) : rows(2, 2), total: 12, offset: offset));
      });
      final ledger = LedgerProvider(harness.api);
      await ledger.reload();
      await ledger.loadMore();
      expect(ledger.items, hasLength(12));
      expect(ledger.hasMore, isFalse);

      final before = harness.requests.length;
      await ledger.loadMore();
      expect(harness.requests.length, before);
    });

    test('does not ask twice at the same time', () async {
      final slow = Completer<http.Response>();
      var calls = 0;
      final ledger = LedgerProvider(Harness((request) {
        calls++;
        if (calls == 1) return Future<http.Response>.value(reply(pageJson(rows(25, 10), total: 25)));
        return slow.future;
      }).api);
      await ledger.reload();

      final first = ledger.loadMore();
      expect(ledger.loadingMore, isTrue);
      await ledger.loadMore(); // ignored while the first is running

      slow.complete(reply(pageJson(rows(15, 10), total: 25, offset: 10)));
      await first;
      expect(calls, 2); // the first page, and one request for more
      expect(ledger.items, hasLength(20));
      expect(ledger.loadingMore, isFalse);
    });

    test('a failure keeps what is shown, and the player can try again', () async {
      var failing = false;
      final ledger = LedgerProvider(Harness((request) async {
        final offset = int.parse(request.url.queryParameters['offset']!);
        if (offset > 0 && failing) return refusal('busy', status: 503);
        return reply(pageJson(offset == 0 ? rows(25, 10) : rows(15, 10), total: 25, offset: offset));
      }).api);
      await ledger.reload();
      failing = true;
      await ledger.loadMore();
      expect(ledger.error, 'busy');
      expect(ledger.items, hasLength(10));
      expect(ledger.hasMore, isTrue);

      failing = false;
      await ledger.loadMore();
      expect(ledger.error, isNull);
      expect(ledger.items, hasLength(20));
    });
  });

  group('the flagged filter', () {
    test('asks only for flagged transfers, from the start', () async {
      final harness = Harness((request) async => reply(pageJson(<Object?>[transactionJson(id: 7, flagged: true)])));
      final ledger = LedgerProvider(harness.api);
      await ledger.reload();
      await ledger.setFlaggedOnly(true);

      expect(ledger.flaggedOnly, isTrue);
      expect(harness.last.url.queryParameters, <String, String>{'limit': '10', 'offset': '0', 'flagged': 'true'});
      expect(ledger.items.single.flagged, isTrue);
    });

    test('goes back to every transfer', () async {
      final harness = Harness((request) async => reply(pageJson(rows(3, 3))));
      final ledger = LedgerProvider(harness.api);
      await ledger.setFlaggedOnly(true);
      await ledger.setFlaggedOnly(false);
      expect(harness.last.url.queryParameters.containsKey('flagged'), isFalse);
    });

    test('does nothing when the setting is the same', () async {
      final harness = Harness((request) async => reply(pageJson(rows(3, 3))));
      final ledger = LedgerProvider(harness.api);
      await ledger.setFlaggedOnly(false);
      expect(harness.requests, isEmpty);
    });

    test('an answer to the old filter never replaces the answer to the new one', () async {
      final slow = Completer<http.Response>();
      var calls = 0;
      final ledger = LedgerProvider(Harness((request) {
        calls++;
        if (calls == 1) return slow.future; // for "all transfers"
        return Future<http.Response>.value(reply(pageJson(<Object?>[transactionJson(id: 7, description: 'Flagged one', flagged: true)])));
      }).api);

      final all = ledger.reload();
      await ledger.setFlaggedOnly(true);
      expect(ledger.items.single.description, 'Flagged one');

      slow.complete(reply(pageJson(rows(5, 5))));
      await all;
      expect(ledger.items.single.description, 'Flagged one');
      expect(ledger.loading, isFalse);
    });
  });

  group('laundering', () {
    Map<String, Object?> launderAnswer({bool closed = false}) => <String, Object?>{
          'transaction': transactionJson(amount: 5000),
          'cleaned_amount': 3750,
          'fee': 1250,
          'suspicion_gain': 2.5,
          'front_closed': closed,
          'front': frontJson(id: 2, suspicion: 12),
          'empire': empireJson(clean: 3750),
          'analysis': <String, Object?>{'source': 'local', 'risk_score': 20, 'anomaly': false, 'patterns': <Object?>[], 'recommendation': 'Looks routine.'},
        };

    test('sends the amount to the chosen front, returns the result and reloads the ledger', () async {
      final harness = Harness((request) async {
        if (request.method == 'POST') return reply(launderAnswer());
        return reply(pageJson(rows(1, 1)));
      });
      final ledger = LedgerProvider(harness.api);
      final result = await ledger.launder(amount: 5000, frontId: 2);

      expect(harness.routes, <String>['POST /api/v1/launder', 'GET /api/v1/transactions']);
      expect(harness.bodyOf(0), <String, Object?>{'amount': 5000, 'business_id': 2});
      expect(result.cleanedAmount, 3750.0);
      expect(result.fee, 1250.0);
      expect(result.frontClosed, isFalse);
      expect(ledger.items, hasLength(1));
    });

    test('reports a raid', () async {
      final ledger = LedgerProvider(Harness((request) async {
        if (request.method == 'POST') return reply(launderAnswer(closed: true));
        return reply(pageJson(<Object?>[]));
      }).api);
      final result = await ledger.launder(amount: 5000, frontId: 2);
      expect(result.frontClosed, isTrue);
    });

    test('shows why a transfer was refused, and does not reload', () async {
      final harness = Harness((request) async => refusal('not enough dirty money'));
      final ledger = LedgerProvider(harness.api);
      await expectLater(ledger.launder(amount: 5000, frontId: 2), throwsA(apiError(ApiErrorKind.rejected, message: 'not enough dirty money')));
      expect(harness.routes, <String>['POST /api/v1/launder']);
    });
  });

  test('a result that arrives after the provider was thrown away is ignored', () async {
    final late = Completer<http.Response>();
    final ledger = LedgerProvider(Harness((request) => late.future).api);
    final loading = ledger.reload();
    ledger.dispose();
    late.complete(reply(pageJson(rows(3, 3))));
    await loading; // must not throw
    expect(ledger.isDisposed, isTrue);
  });
}
