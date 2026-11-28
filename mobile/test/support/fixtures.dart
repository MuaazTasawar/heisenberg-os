import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobile/services/api_service.dart';
import 'package:mobile/services/token_store.dart';

typedef Handler = Future<http.Response> Function(http.Request request);

http.Response reply(Object? data, {int status = 200}) {
  return http.Response(
    jsonEncode(<String, Object?>{'success': true, 'message': 'ok', 'data': data}),
    status,
    headers: const <String, String>{'content-type': 'application/json; charset=utf-8'},
  );
}

http.Response refusal(String error, {int status = 400}) {
  return http.Response(
    jsonEncode(<String, Object?>{'success': false, 'error': error}),
    status,
    headers: const <String, String>{'content-type': 'application/json; charset=utf-8'},
  );
}

/// An [ApiService] talking to a pretend server, remembering every request it makes.
class Harness {
  Harness(Handler handler, {String? token = 'jwt'}) {
    api = ApiService(
      client: MockClient((request) {
        requests.add(request);
        return handler(request);
      }),
      baseUrl: 'http://api.test/api/v1',
      tokens: MemoryTokenStore(token),
      timeout: const Duration(seconds: 2),
    );
  }

  late final ApiService api;
  final List<http.Request> requests = <http.Request>[];

  /// For example `GET /api/v1/game/state`.
  List<String> get routes => requests.map((request) => '${request.method} ${request.url.path}').toList();

  http.Request get last => requests.last;

  Object? bodyOf(int index) => jsonDecode(requests[index].body);
}

// ------------------------------------------------------------------------------------ builders

Map<String, Object?> frontJson({
  int id = 1,
  String name = 'Los Pollos Hermanos',
  String type = 'restaurant',
  num revenue = 0,
  num suspicion = 10,
  bool active = true,
  String reason = '',
}) {
  return <String, Object?>{
    'id': id,
    'name': name,
    'type': type,
    'revenue': revenue,
    'suspicion': suspicion,
    'is_active': active,
    'shutdown_reason': reason,
  };
}

Map<String, Object?> empireJson({
  String name = 'Heisenberg\'s Empire',
  num purity = 50,
  num batchYield = 10,
  num dirty = 0,
  num clean = 0,
  num heat = 0,
  int territories = 0,
  List<Map<String, Object?>> fronts = const <Map<String, Object?>>[],
}) {
  return <String, Object?>{
    'id': 1,
    'name': name,
    'purity_rating': purity,
    'batch_yield': batchYield,
    'dirty_money': dirty,
    'clean_money': clean,
    'heat_level': heat,
    'territory_count': territories,
    'front_businesses': fronts,
  };
}

Map<String, Object?> rulesJson({Object? nextCost = 25000, num launderRate = 0.75}) {
  return <String, Object?>{
    'min_effort': 1,
    'max_effort': 10,
    'optimal_effort': 8.33,
    'dirty_per_kg': 1500,
    'heat_per_effort': 2.5,
    'heat_decay_per_hour': 6,
    'launder_rate': launderRate,
    'launder_min': 100,
    'large_transfer': 50000,
    'territory_bonus': 0.05,
    'next_territory_cost': nextCost,
    'max_territories': 10,
    'max_active_fronts': 5,
  };
}

Map<String, Object?> threatJson({
  int id = 1,
  num score = 12.5,
  int evidence = 0,
  String level = 'low',
  String createdAt = '2026-11-10T10:00:00Z',
  String source = 'heuristic',
}) {
  return <String, Object?>{
    'id': id,
    'created_at': createdAt,
    'updated_at': createdAt,
    'threat_score': score,
    'evidence_count': evidence,
    'lead_agent': 'Hank Schrader',
    'risk_level': level,
    'prediction': 'Hank has nothing yet.',
    'recommendation': 'Keep your head down.',
    'source': source,
  };
}

Map<String, Object?> caseJson({
  int id = 1,
  String charge = 'Possession with intent',
  String status = 'open',
  String risk = 'high',
  int severity = 3,
  String evidence = '',
  String advice = 'Say nothing.',
  String defense = 'Chain of custody.',
}) {
  return <String, Object?>{
    'id': id,
    'created_at': '2026-11-10T10:00:00Z',
    'charge': charge,
    'evidence': evidence,
    'status': status,
    'severity': severity,
    'risk': risk,
    'advice': advice,
    'defense': defense,
  };
}

Map<String, Object?> transactionJson({
  int id = 1,
  num amount = 5000,
  String type = 'laundered',
  String description = 'Laundered through Los Pollos Hermanos',
  bool flagged = false,
  String flagReason = '',
  num risk = 12,
}) {
  return <String, Object?>{
    'id': id,
    'created_at': '2026-11-10T10:00:00Z',
    'amount': amount,
    'type': type,
    'description': description,
    'business_id': 1,
    'flagged': flagged,
    'flag_reason': flagReason,
    'risk_score': risk,
  };
}

Map<String, Object?> pageJson(List<Object?> items, {int? total, int limit = 10, int offset = 0}) {
  return <String, Object?>{'items': items, 'total': total ?? items.length, 'limit': limit, 'offset': offset};
}

Map<String, Object?> gameStateJson({
  Map<String, Object?>? empire,
  Map<String, Object?>? rules,
  Map<String, Object?>? threat,
  List<Object?> cases = const <Object?>[],
}) {
  return <String, Object?>{
    'empire': empire ?? empireJson(),
    'dea_threat': threat ?? threatJson(),
    'legal_cases': cases,
    'rules': rules ?? rulesJson(),
  };
}
