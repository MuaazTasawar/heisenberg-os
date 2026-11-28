import '../services/api_service.dart';

// What the backend sends, as typed objects. Parsing is forgiving about numbers (the server may
// send 5 or 5.0) but strict about the structure: a missing part makes the whole answer
// "malformed" instead of showing half a screen of zeros.

double _num(Object? value, [double fallback = 0]) => value is num ? value.toDouble() : fallback;

int _int(Object? value, [int fallback = 0]) => value is num ? value.toInt() : fallback;

String _str(Object? value, [String fallback = '']) => value is String ? value : fallback;

DateTime? _date(Object? value) => value is String ? DateTime.tryParse(value) : null;

Map<String, dynamic> _map(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is Map<String, dynamic>) return value;
  throw FormatException('The answer has no "$key".');
}

List<T> _list<T>(Object? value, T Function(Map<String, dynamic>) parse) {
  if (value is! List) return <T>[];
  return <T>[
    for (final item in value)
      if (item is Map<String, dynamic>) parse(item),
  ];
}

// ------------------------------------------------------------------------------- parsing helpers

/// Turns the `data` of an answer into an object, or into a "malformed" [ApiException].
T parseData<T>(Object? data, T Function(Map<String, dynamic>) fromJson) {
  try {
    return fromJson(dataMap(data));
  } on FormatException {
    throw const ApiException(ApiErrorKind.malformed, 'The server sent an answer the app did not understand.');
  }
}

/// Like [parseData], for an answer that is a list.
List<T> parseList<T>(Object? data, T Function(Map<String, dynamic>) fromJson) {
  if (data is! List) {
    throw const ApiException(ApiErrorKind.malformed, 'The server sent an answer the app did not understand.');
  }
  return _list<T>(data, fromJson);
}

// --------------------------------------------------------------------------------------- risk

enum RiskLevel { low, medium, high, critical }

RiskLevel parseRisk(Object? value) {
  switch (value) {
    case 'medium':
      return RiskLevel.medium;
    case 'high':
      return RiskLevel.high;
    case 'critical':
      return RiskLevel.critical;
    default:
      return RiskLevel.low;
  }
}

/// The same bands everywhere (backend, ML service, web): below 25 low, below 50 medium, below 75 high.
RiskLevel riskFromScore(num score) {
  if (!score.isFinite || score < 25) return RiskLevel.low;
  if (score < 50) return RiskLevel.medium;
  if (score < 75) return RiskLevel.high;
  return RiskLevel.critical;
}

String riskLabel(RiskLevel level) {
  switch (level) {
    case RiskLevel.low:
      return 'Low';
    case RiskLevel.medium:
      return 'Medium';
    case RiskLevel.high:
      return 'High';
    case RiskLevel.critical:
      return 'Critical';
  }
}

// ----------------------------------------------------------------------------------- empire

class FrontBusiness {
  const FrontBusiness({
    required this.id,
    required this.name,
    required this.type,
    required this.revenue,
    required this.suspicion,
    required this.isActive,
    required this.shutdownReason,
  });

  factory FrontBusiness.fromJson(Map<String, dynamic> json) {
    return FrontBusiness(
      id: _int(json['id']),
      name: _str(json['name']),
      type: _str(json['type']),
      revenue: _num(json['revenue']),
      suspicion: _num(json['suspicion']),
      isActive: json['is_active'] == true,
      shutdownReason: _str(json['shutdown_reason']),
    );
  }

  final int id;
  final String name;
  final String type;
  final double revenue;

  /// 0-100; the DEA raids the front at 100.
  final double suspicion;
  final bool isActive;
  final String shutdownReason;
}

class Empire {
  const Empire({
    required this.id,
    required this.name,
    required this.purityRating,
    required this.batchYield,
    required this.dirtyMoney,
    required this.cleanMoney,
    required this.heatLevel,
    required this.territoryCount,
    required this.fronts,
  });

  factory Empire.fromJson(Map<String, dynamic> json) {
    return Empire(
      id: _int(json['id']),
      name: _str(json['name']),
      purityRating: _num(json['purity_rating']),
      batchYield: _num(json['batch_yield']),
      dirtyMoney: _num(json['dirty_money']),
      cleanMoney: _num(json['clean_money']),
      heatLevel: _num(json['heat_level']),
      territoryCount: _int(json['territory_count']),
      fronts: _list<FrontBusiness>(json['front_businesses'], FrontBusiness.fromJson),
    );
  }

  final int id;
  final String name;
  final double purityRating;
  final double batchYield;
  final double dirtyMoney;
  final double cleanMoney;
  final double heatLevel;
  final int territoryCount;
  final List<FrontBusiness> fronts;

  List<FrontBusiness> get activeFronts => fronts.where((front) => front.isActive).toList();
  List<FrontBusiness> get closedFronts => fronts.where((front) => !front.isActive).toList();
}

class FrontType {
  const FrontType({required this.type, required this.label, required this.suspicionFactor, required this.description});

  factory FrontType.fromJson(Map<String, dynamic> json) {
    return FrontType(
      type: _str(json['type']),
      label: _str(json['label']),
      suspicionFactor: _num(json['suspicion_factor'], 1),
      description: _str(json['description']),
    );
  }

  final String type;
  final String label;
  final double suspicionFactor;
  final String description;
}

class CookResult {
  const CookResult({
    required this.empire,
    required this.effort,
    required this.yieldGained,
    required this.dirtyGained,
    required this.heatAdded,
    required this.purityDelta,
  });

  factory CookResult.fromJson(Map<String, dynamic> json) {
    return CookResult(
      empire: Empire.fromJson(_map(json, 'empire')),
      effort: _num(json['effort']),
      yieldGained: _num(json['yield_gained']),
      dirtyGained: _num(json['dirty_gained']),
      heatAdded: _num(json['heat_added']),
      purityDelta: _num(json['purity_delta']),
    );
  }

  final Empire empire;
  final double effort;
  final double yieldGained;
  final double dirtyGained;
  final double heatAdded;
  final double purityDelta;
}

class CookAdvice {
  const CookAdvice({
    required this.source,
    required this.effort,
    required this.predictedYield,
    required this.optimalEffort,
    required this.optimalYield,
    required this.purityProjection,
    required this.efficiencyScore,
  });

  factory CookAdvice.fromJson(Map<String, dynamic> json) {
    return CookAdvice(
      source: _str(json['source'], 'local'),
      effort: _num(json['effort']),
      predictedYield: _num(json['predicted_yield']),
      optimalEffort: _num(json['optimal_effort']),
      optimalYield: _num(json['optimal_yield']),
      purityProjection: _num(json['purity_projection']),
      efficiencyScore: _num(json['efficiency_score']),
    );
  }

  /// "ml" or "local".
  final String source;
  final double effort;
  final double predictedYield;
  final double optimalEffort;
  final double optimalYield;

  /// Purity after a batch at the best effort.
  final double purityProjection;

  /// Percent of the best batch.
  final double efficiencyScore;

  bool get fromMl => source == 'ml';
}

// ---------------------------------------------------------------------------------- laundering

class Transaction {
  const Transaction({
    required this.id,
    required this.createdAt,
    required this.amount,
    required this.type,
    required this.description,
    required this.businessId,
    required this.flagged,
    required this.flagReason,
    required this.riskScore,
  });

  factory Transaction.fromJson(Map<String, dynamic> json) {
    return Transaction(
      id: _int(json['id']),
      createdAt: _date(json['created_at']),
      amount: _num(json['amount']),
      type: _str(json['type']),
      description: _str(json['description']),
      businessId: _int(json['business_id']),
      flagged: json['flagged'] == true,
      flagReason: _str(json['flag_reason']),
      riskScore: _num(json['risk_score']),
    );
  }

  final int id;
  final DateTime? createdAt;
  final double amount;

  /// "dirty", "clean" or "laundered".
  final String type;
  final String description;
  final int businessId;
  final bool flagged;
  final String flagReason;
  final double riskScore;
}

class LaunderAnalysis {
  const LaunderAnalysis({
    required this.source,
    required this.riskScore,
    required this.anomaly,
    required this.patterns,
    required this.recommendation,
  });

  factory LaunderAnalysis.fromJson(Map<String, dynamic> json) {
    final patterns = json['patterns'];
    return LaunderAnalysis(
      source: _str(json['source'], 'local'),
      riskScore: _num(json['risk_score']),
      anomaly: json['anomaly'] == true,
      patterns: patterns is List ? <String>[for (final item in patterns) if (item is String) item] : <String>[],
      recommendation: _str(json['recommendation']),
    );
  }

  final String source;
  final double riskScore;
  final bool anomaly;
  final List<String> patterns;
  final String recommendation;

  bool get fromMl => source == 'ml';
}

class LaunderResult {
  const LaunderResult({
    required this.transaction,
    required this.cleanedAmount,
    required this.fee,
    required this.suspicionGain,
    required this.frontClosed,
    required this.front,
    required this.empire,
    required this.analysis,
  });

  factory LaunderResult.fromJson(Map<String, dynamic> json) {
    return LaunderResult(
      transaction: Transaction.fromJson(_map(json, 'transaction')),
      cleanedAmount: _num(json['cleaned_amount']),
      fee: _num(json['fee']),
      suspicionGain: _num(json['suspicion_gain']),
      frontClosed: json['front_closed'] == true,
      front: FrontBusiness.fromJson(_map(json, 'front')),
      empire: Empire.fromJson(_map(json, 'empire')),
      analysis: LaunderAnalysis.fromJson(_map(json, 'analysis')),
    );
  }

  final Transaction transaction;
  final double cleanedAmount;
  final double fee;
  final double suspicionGain;
  final bool frontClosed;
  final FrontBusiness front;
  final Empire empire;
  final LaunderAnalysis analysis;
}

/// One page of a list that the server pages with `limit` and `offset`.
class Page<T> {
  const Page({required this.items, required this.total, required this.limit, required this.offset});

  factory Page.fromJson(Map<String, dynamic> json, T Function(Map<String, dynamic>) parseItem) {
    return Page<T>(
      items: _list<T>(json['items'], parseItem),
      total: _int(json['total']),
      limit: _int(json['limit']),
      offset: _int(json['offset']),
    );
  }

  final List<T> items;
  final int total;
  final int limit;
  final int offset;
}

// -------------------------------------------------------------------------------------- DEA

class DeaThreat {
  const DeaThreat({
    required this.id,
    required this.createdAt,
    required this.updatedAt,
    required this.threatScore,
    required this.evidenceCount,
    required this.leadAgent,
    required this.riskLevel,
    required this.prediction,
    required this.recommendation,
    required this.source,
  });

  factory DeaThreat.fromJson(Map<String, dynamic> json) {
    return DeaThreat(
      id: _int(json['id']),
      createdAt: _date(json['created_at']),
      updatedAt: _date(json['updated_at']),
      threatScore: _num(json['threat_score']),
      evidenceCount: _int(json['evidence_count']),
      leadAgent: _str(json['lead_agent'], 'Unknown'),
      riskLevel: parseRisk(json['risk_level']),
      prediction: _str(json['prediction']),
      recommendation: _str(json['recommendation']),
      source: _str(json['source'], 'heuristic'),
    );
  }

  final int id;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final double threatScore;
  final int evidenceCount;
  final String leadAgent;
  final RiskLevel riskLevel;
  final String prediction;
  final String recommendation;

  /// "ml" or "heuristic".
  final String source;

  bool get fromMl => source == 'ml';
}

class EvidenceSource {
  const EvidenceSource({required this.source, required this.kind, required this.weight});

  factory EvidenceSource.fromJson(Map<String, dynamic> json) {
    return EvidenceSource(source: _str(json['source']), kind: _str(json['kind']), weight: _num(json['weight']));
  }

  final String source;
  final String kind;
  final double weight;
}

class EvidenceFile {
  const EvidenceFile({required this.source, required this.count, required this.totalWeight, required this.topSources});

  factory EvidenceFile.fromJson(Map<String, dynamic> json) {
    return EvidenceFile(
      source: _str(json['source'], 'local'),
      count: _int(json['count']),
      totalWeight: _num(json['total_weight']),
      topSources: _list<EvidenceSource>(json['top_sources'], EvidenceSource.fromJson),
    );
  }

  final String source;
  final int count;
  final double totalWeight;
  final List<EvidenceSource> topSources;

  bool get fromMl => source == 'ml';
}

// ------------------------------------------------------------------------------------ legal

enum CaseStatus { open, dismissed, convicted }

CaseStatus parseCaseStatus(Object? value) {
  switch (value) {
    case 'dismissed':
      return CaseStatus.dismissed;
    case 'convicted':
      return CaseStatus.convicted;
    default:
      return CaseStatus.open;
  }
}

String caseStatusLabel(CaseStatus status) {
  switch (status) {
    case CaseStatus.open:
      return 'Open';
    case CaseStatus.dismissed:
      return 'Dismissed';
    case CaseStatus.convicted:
      return 'Convicted';
  }
}

class LegalCase {
  const LegalCase({
    required this.id,
    required this.createdAt,
    required this.charge,
    required this.evidence,
    required this.status,
    required this.severity,
    required this.risk,
    required this.advice,
    required this.defense,
  });

  factory LegalCase.fromJson(Map<String, dynamic> json) {
    return LegalCase(
      id: _int(json['id']),
      createdAt: _date(json['created_at']),
      charge: _str(json['charge']),
      evidence: _str(json['evidence']),
      status: parseCaseStatus(json['status']),
      severity: _int(json['severity'], 1),
      risk: parseRisk(json['risk']),
      advice: _str(json['advice']),
      defense: _str(json['defense']),
    );
  }

  final int id;
  final DateTime? createdAt;
  final String charge;
  final String evidence;
  final CaseStatus status;

  /// 1 (low) to 4 (critical).
  final int severity;
  final RiskLevel risk;
  final String advice;
  final String defense;
}

// ------------------------------------------------------------------------- game state, rules

/// The game constants the server owns. The app reads them from here and never hard-codes them.
class Rules {
  const Rules({
    required this.minEffort,
    required this.maxEffort,
    required this.optimalEffort,
    required this.dirtyPerKg,
    required this.heatPerEffort,
    required this.heatDecayPerHour,
    required this.launderRate,
    required this.launderMin,
    required this.largeTransfer,
    required this.territoryBonus,
    required this.nextTerritoryCost,
    required this.maxTerritories,
    required this.maxActiveFronts,
  });

  factory Rules.fromJson(Map<String, dynamic> json) {
    final cost = json['next_territory_cost'];
    return Rules(
      minEffort: _num(json['min_effort'], 1),
      maxEffort: _num(json['max_effort'], 10),
      optimalEffort: _num(json['optimal_effort'], 8.33),
      dirtyPerKg: _num(json['dirty_per_kg']),
      heatPerEffort: _num(json['heat_per_effort']),
      heatDecayPerHour: _num(json['heat_decay_per_hour']),
      launderRate: _num(json['launder_rate']),
      launderMin: _num(json['launder_min']),
      largeTransfer: _num(json['large_transfer']),
      territoryBonus: _num(json['territory_bonus']),
      nextTerritoryCost: cost is num ? cost.toDouble() : null,
      maxTerritories: _int(json['max_territories']),
      maxActiveFronts: _int(json['max_active_fronts']),
    );
  }

  final double minEffort;
  final double maxEffort;
  final double optimalEffort;
  final double dirtyPerKg;
  final double heatPerEffort;
  final double heatDecayPerHour;
  final double launderRate;
  final double launderMin;
  final double largeTransfer;
  final double territoryBonus;

  /// Null once the player holds the maximum number of territories.
  final double? nextTerritoryCost;
  final int maxTerritories;
  final int maxActiveFronts;
}

class TerritoryStatus {
  const TerritoryStatus({required this.atMax, required this.cost, required this.affordable, required this.shortfall});

  final bool atMax;
  final double cost;
  final bool affordable;
  final double shortfall;
}

/// Whether the next territory can be claimed, and what is missing if not.
TerritoryStatus territoryStatus(Rules rules, Empire empire) {
  final cost = rules.nextTerritoryCost;
  if (cost == null) return const TerritoryStatus(atMax: true, cost: 0, affordable: false, shortfall: 0);
  final shortfall = cost > empire.cleanMoney ? cost - empire.cleanMoney : 0.0;
  return TerritoryStatus(atMax: false, cost: cost, affordable: shortfall == 0, shortfall: shortfall);
}

class GameState {
  const GameState({required this.empire, required this.threat, required this.cases, required this.rules});

  factory GameState.fromJson(Map<String, dynamic> json) {
    return GameState(
      empire: Empire.fromJson(_map(json, 'empire')),
      threat: DeaThreat.fromJson(_map(json, 'dea_threat')),
      cases: _list<LegalCase>(json['legal_cases'], LegalCase.fromJson),
      rules: Rules.fromJson(_map(json, 'rules')),
    );
  }

  final Empire empire;
  final DeaThreat threat;

  /// The latest cases, newest first.
  final List<LegalCase> cases;
  final Rules rules;
}
