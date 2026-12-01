import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/models/game.dart';
import 'package:mobile/services/api_service.dart';

import 'support/fixtures.dart';

Matcher malformed() => isA<ApiException>().having((e) => e.kind, 'kind', ApiErrorKind.malformed);

void main() {
  group('risk', () {
    test('the bands are the same everywhere: 25, 50 and 75', () {
      expect(riskFromScore(0), RiskLevel.low);
      expect(riskFromScore(24.99), RiskLevel.low);
      expect(riskFromScore(25), RiskLevel.medium);
      expect(riskFromScore(49.99), RiskLevel.medium);
      expect(riskFromScore(50), RiskLevel.high);
      expect(riskFromScore(74.99), RiskLevel.high);
      expect(riskFromScore(75), RiskLevel.critical);
      expect(riskFromScore(100), RiskLevel.critical);
    });

    test('a score that is not a number is low, not critical', () {
      expect(riskFromScore(double.nan), RiskLevel.low);
      expect(riskFromScore(double.infinity), RiskLevel.low);
    });

    test('parseRisk reads the server\'s words and treats anything else as low', () {
      expect(parseRisk('low'), RiskLevel.low);
      expect(parseRisk('medium'), RiskLevel.medium);
      expect(parseRisk('high'), RiskLevel.high);
      expect(parseRisk('critical'), RiskLevel.critical);
      expect(parseRisk('catastrophic'), RiskLevel.low);
      expect(parseRisk(null), RiskLevel.low);
      expect(parseRisk(3), RiskLevel.low);
    });

    test('has a label for each level', () {
      expect(RiskLevel.values.map(riskLabel).toList(), <String>['Low', 'Medium', 'High', 'Critical']);
    });
  });

  group('Empire', () {
    test('reads the numbers, whether they come as whole numbers or decimals', () {
      final empire = Empire.fromJson(empireJson(name: 'Casa', purity: 96.5, batchYield: 12, dirty: 1500, clean: 2500.5, heat: 33, territories: 3));
      expect(empire.name, 'Casa');
      expect(empire.purityRating, 96.5);
      expect(empire.batchYield, 12.0);
      expect(empire.dirtyMoney, 1500.0);
      expect(empire.cleanMoney, 2500.5);
      expect(empire.heatLevel, 33.0);
      expect(empire.territoryCount, 3);
    });

    test('splits the fronts into open and closed', () {
      final empire = Empire.fromJson(empireJson(fronts: <Map<String, Object?>>[
        frontJson(id: 1, name: 'A'),
        frontJson(id: 2, name: 'B', active: false, suspicion: 100, reason: 'raided by the DEA: suspicion reached 100'),
        frontJson(id: 3, name: 'C'),
      ]));
      expect(empire.fronts, hasLength(3));
      expect(empire.activeFronts.map((front) => front.name).toList(), <String>['A', 'C']);
      expect(empire.closedFronts.single.name, 'B');
      expect(empire.closedFronts.single.shutdownReason, 'raided by the DEA: suspicion reached 100');
      expect(empire.closedFronts.single.suspicion, 100.0);
    });

    test('copes with a missing list of fronts and ignores unknown fields', () {
      final json = empireJson()..remove('front_businesses');
      json['surprise'] = 'ignored';
      final empire = Empire.fromJson(json);
      expect(empire.fronts, isEmpty);
    });

    test('falls back to zeros and empty text for missing or wrongly typed fields', () {
      final empire = Empire.fromJson(<String, dynamic>{'name': 42, 'dirty_money': 'lots'});
      expect(empire.name, '');
      expect(empire.dirtyMoney, 0.0);
      expect(empire.territoryCount, 0);
    });
  });

  group('Rules and territories', () {
    test('Rules reads the server\'s constants', () {
      final rules = Rules.fromJson(rulesJson());
      expect(rules.minEffort, 1.0);
      expect(rules.maxEffort, 10.0);
      expect(rules.optimalEffort, 8.33);
      expect(rules.dirtyPerKg, 1500.0);
      expect(rules.heatPerEffort, 2.5);
      expect(rules.launderRate, 0.75);
      expect(rules.launderMin, 100.0);
      expect(rules.largeTransfer, 50000.0);
      expect(rules.territoryBonus, 0.05);
      expect(rules.nextTerritoryCost, 25000.0);
      expect(rules.maxTerritories, 10);
      expect(rules.maxActiveFronts, 5);
    });

    test('there is no next territory cost at the maximum', () {
      expect(Rules.fromJson(rulesJson(nextCost: null)).nextTerritoryCost, isNull);
    });

    test('territoryStatus says what can be afforded and what is missing', () {
      final rules = Rules.fromJson(rulesJson());
      final rich = territoryStatus(rules, Empire.fromJson(empireJson(clean: 30000)));
      expect(rich.atMax, isFalse);
      expect(rich.affordable, isTrue);
      expect(rich.cost, 25000.0);
      expect(rich.shortfall, 0.0);

      final exact = territoryStatus(rules, Empire.fromJson(empireJson(clean: 25000)));
      expect(exact.affordable, isTrue);

      final poor = territoryStatus(rules, Empire.fromJson(empireJson(clean: 10000)));
      expect(poor.affordable, isFalse);
      expect(poor.shortfall, 15000.0);
    });

    test('territoryStatus at the maximum has nothing to buy', () {
      final status = territoryStatus(Rules.fromJson(rulesJson(nextCost: null)), Empire.fromJson(empireJson(clean: 1000000)));
      expect(status.atMax, isTrue);
      expect(status.affordable, isFalse);
    });
  });

  group('GameState', () {
    test('reads the empire, the DEA, the cases and the rules', () {
      final state = parseData(
        gameStateJson(
          empire: empireJson(dirty: 100),
          threat: threatJson(score: 62.4, level: 'high', evidence: 3),
          cases: <Object?>[caseJson(id: 2), caseJson(id: 1, charge: 'Fraud')],
        ),
        GameState.fromJson,
      );
      expect(state.empire.dirtyMoney, 100.0);
      expect(state.threat.threatScore, 62.4);
      expect(state.threat.riskLevel, RiskLevel.high);
      expect(state.threat.evidenceCount, 3);
      expect(state.threat.leadAgent, 'Hank Schrader');
      expect(state.cases.map((c) => c.charge).toList(), <String>['Possession with intent', 'Fraud']);
      expect(state.rules.optimalEffort, 8.33);
    });

    test('a missing part makes the whole answer malformed', () {
      for (final missing in <String>['empire', 'dea_threat', 'rules']) {
        final json = gameStateJson()..remove(missing);
        expect(() => parseData(json, GameState.fromJson), throwsA(malformed()), reason: missing);
      }
    });

    test('a missing list of cases is just an empty list', () {
      final json = gameStateJson()..remove('legal_cases');
      expect(parseData(json, GameState.fromJson).cases, isEmpty);
    });
  });

  group('parseData, parseList and Page', () {
    test('parseData refuses what is not an object', () {
      expect(() => parseData(null, Empire.fromJson), throwsA(malformed()));
      expect(() => parseData(<Object?>[], Empire.fromJson), throwsA(malformed()));
      expect(() => parseData('text', Empire.fromJson), throwsA(malformed()));
    });

    test('parseList reads a list and refuses anything else', () {
      final types = parseList(<Object?>[
        <String, Object?>{'type': 'restaurant', 'label': 'Restaurant', 'suspicion_factor': 1, 'description': 'Cash-heavy.'},
        <String, Object?>{'type': 'car_wash', 'label': 'Car wash', 'suspicion_factor': 0.8, 'description': 'Small payments.'},
        'junk',
      ], FrontType.fromJson);
      expect(types.map((t) => t.label).toList(), <String>['Restaurant', 'Car wash']);
      expect(types[1].suspicionFactor, 0.8);
      expect(() => parseList(<String, Object?>{}, FrontType.fromJson), throwsA(malformed()));
      expect(() => parseList(null, FrontType.fromJson), throwsA(malformed()));
    });

    test('a Page reads its items and its counts', () {
      final page = Page<Transaction>.fromJson(
        pageJson(<Object?>[transactionJson(id: 5), transactionJson(id: 4)], total: 25, limit: 2, offset: 4),
        Transaction.fromJson,
      );
      expect(page.items.map((t) => t.id).toList(), <int>[5, 4]);
      expect(page.total, 25);
      expect(page.limit, 2);
      expect(page.offset, 4);
    });
  });

  group('transactions and laundering', () {
    test('Transaction reads the flag and the date', () {
      final t = Transaction.fromJson(transactionJson(amount: 70000, flagged: true, flagReason: 'single transfer over \$50,000', risk: 80, type: 'dirty'));
      expect(t.amount, 70000.0);
      expect(t.flagged, isTrue);
      expect(t.flagReason, 'single transfer over \$50,000');
      expect(t.riskScore, 80.0);
      expect(t.type, 'dirty');
      expect(t.createdAt, DateTime.utc(2026, 11, 10, 10));
    });

    test('a date that cannot be read is null, not an error', () {
      final json = transactionJson()..['created_at'] = 'garbage';
      expect(Transaction.fromJson(json).createdAt, isNull);
    });

    test('LaunderResult reads everything the server returns', () {
      final result = parseData(<String, Object?>{
        'transaction': transactionJson(amount: 5000),
        'cleaned_amount': 3750,
        'fee': 1250,
        'suspicion_gain': 2.5,
        'front_closed': true,
        'front': frontJson(name: 'Los Pollos', active: false, suspicion: 100, reason: 'raided'),
        'empire': empireJson(clean: 3750),
        'analysis': <String, Object?>{
          'source': 'ml',
          'risk_score': 62,
          'anomaly': true,
          'patterns': <Object?>['round numbers', 7, 'rapid repeats'],
          'recommendation': 'Space your transfers out.',
        },
      }, LaunderResult.fromJson);
      expect(result.cleanedAmount, 3750.0);
      expect(result.fee, 1250.0);
      expect(result.suspicionGain, 2.5);
      expect(result.frontClosed, isTrue);
      expect(result.front.shutdownReason, 'raided');
      expect(result.empire.cleanMoney, 3750.0);
      expect(result.analysis.fromMl, isTrue);
      expect(result.analysis.anomaly, isTrue);
      expect(result.analysis.patterns, <String>['round numbers', 'rapid repeats']);
    });

    test('LaunderResult is malformed without its front, empire or analysis', () {
      for (final missing in <String>['transaction', 'front', 'empire', 'analysis']) {
        final json = <String, Object?>{
          'transaction': transactionJson(),
          'front': frontJson(),
          'empire': empireJson(),
          'analysis': <String, Object?>{'source': 'local'},
        }..remove(missing);
        expect(() => parseData(json, LaunderResult.fromJson), throwsA(malformed()), reason: missing);
      }
    });
  });

  group('cooking', () {
    test('CookResult carries the empire and what the batch brought', () {
      final result = parseData(<String, Object?>{
        'empire': empireJson(dirty: 150000),
        'effort': 8.33,
        'yield_gained': 100,
        'dirty_gained': 150000,
        'heat_added': 20.8,
        'purity_delta': -0.75,
      }, CookResult.fromJson);
      expect(result.empire.dirtyMoney, 150000.0);
      expect(result.yieldGained, 100.0);
      expect(result.heatAdded, 20.8);
      expect(result.purityDelta, -0.75);
    });

    test('CookAdvice knows where it came from', () {
      final ml = CookAdvice.fromJson(<String, dynamic>{'source': 'ml', 'predicted_yield': 80, 'optimal_yield': 100, 'efficiency_score': 80});
      expect(ml.fromMl, isTrue);
      expect(ml.predictedYield, 80.0);
      expect(CookAdvice.fromJson(<String, dynamic>{}).fromMl, isFalse);
    });
  });

  group('DEA and legal', () {
    test('DeaThreat reads the assessment', () {
      final threat = DeaThreat.fromJson(threatJson(score: 61, level: 'high', evidence: 4, source: 'ml'));
      expect(threat.threatScore, 61.0);
      expect(threat.riskLevel, RiskLevel.high);
      expect(threat.evidenceCount, 4);
      expect(threat.fromMl, isTrue);
      expect(threat.createdAt, DateTime.utc(2026, 11, 10, 10));
      expect(DeaThreat.fromJson(<String, dynamic>{}).leadAgent, 'Unknown');
    });

    test('EvidenceFile reads the heaviest sources', () {
      final file = EvidenceFile.fromJson(<String, dynamic>{
        'source': 'ml',
        'count': 2,
        'total_weight': 7.5,
        'top_sources': <Object?>[
          <String, Object?>{'source': 'Transfer #12', 'kind': 'large_transfer', 'weight': 5},
          <String, Object?>{'source': 'Front: Vamonos Pest', 'kind': 'front_raid', 'weight': 2.5},
        ],
      });
      expect(file.fromMl, isTrue);
      expect(file.count, 2);
      expect(file.totalWeight, 7.5);
      expect(file.topSources.map((s) => s.kind).toList(), <String>['large_transfer', 'front_raid']);
      expect(file.topSources[1].weight, 2.5);
    });

    test('LegalCase reads status, risk and severity', () {
      final legalCase = LegalCase.fromJson(caseJson(status: 'convicted', risk: 'critical', severity: 4, evidence: 'A bag.'));
      expect(legalCase.status, CaseStatus.convicted);
      expect(legalCase.risk, RiskLevel.critical);
      expect(legalCase.severity, 4);
      expect(legalCase.evidence, 'A bag.');
      expect(legalCase.advice, 'Say nothing.');
    });

    test('an unknown case status is open', () {
      expect(parseCaseStatus('open'), CaseStatus.open);
      expect(parseCaseStatus('dismissed'), CaseStatus.dismissed);
      expect(parseCaseStatus('convicted'), CaseStatus.convicted);
      expect(parseCaseStatus('appealed'), CaseStatus.open);
      expect(CaseStatus.values.map(caseStatusLabel).toList(), <String>['Open', 'Dismissed', 'Convicted']);
    });
  });
}
