import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/models/game.dart';
import 'package:mobile/utils/dea.dart';

import 'support/fixtures.dart';

String at(int day) => '2026-11-${day.toString().padLeft(2, '0')}T10:00:00Z';

DeaThreat entry({int id = 1, num score = 10, int evidence = 0, String? createdAt}) =>
    DeaThreat.fromJson(threatJson(id: id, score: score, evidence: evidence, createdAt: createdAt ?? at(2)));

ThreatPoint point(double score) => ThreatPoint(time: DateTime.utc(2026), score: score, evidence: 0, level: riskFromScore(score));

void main() {
  group('buildThreatSeries', () {
    test('turns the newest-first history into points, oldest first', () {
      final series = buildThreatSeries(<DeaThreat>[
        entry(id: 3, score: 60, createdAt: at(12)),
        entry(id: 2, score: 30, createdAt: at(8)),
        entry(id: 1, score: 5, createdAt: at(2)),
      ]);
      expect(series.map((p) => p.score).toList(), <double>[5, 30, 60]);
      expect(series.map((p) => p.time).toList(), <DateTime>[DateTime.utc(2026, 11, 2, 10), DateTime.utc(2026, 11, 8, 10), DateTime.utc(2026, 11, 12, 10)]);
    });

    test('carries the evidence count and the risk level of the score', () {
      final points = buildThreatSeries(<DeaThreat>[
        entry(score: 24.9, evidence: 1, createdAt: at(2)),
        entry(score: 75, evidence: 7, createdAt: at(3)),
      ]);
      expect(points[0].evidence, 1);
      expect(points[0].level, RiskLevel.low);
      expect(points[1].evidence, 7);
      expect(points[1].level, RiskLevel.critical);
    });

    test('keeps scores inside 0-100 and to one decimal', () {
      final scores = buildThreatSeries(<DeaThreat>[
        entry(score: 123.456, createdAt: at(2)),
        entry(score: -5, createdAt: at(3)),
        entry(score: 12.34, createdAt: at(4)),
      ]).map((p) => p.score).toList();
      expect(scores, <double>[100, 0, 12.3]); // the three days in order: 123.456, -5, 12.34
    });

    test('leaves out entries without a usable date or score', () {
      final bad = DeaThreat.fromJson(threatJson(createdAt: 'not a date', score: 50));
      final series = buildThreatSeries(<DeaThreat>[bad, entry(score: 20, createdAt: at(4))]);
      expect(series, hasLength(1));
      expect(series.single.score, 20.0);
    });

    test('handles an empty history and does not change its input', () {
      expect(buildThreatSeries(<DeaThreat>[]), isEmpty);
      final input = <DeaThreat>[entry(id: 2, createdAt: at(9)), entry(id: 1, createdAt: at(1))];
      buildThreatSeries(input);
      expect(input.map((e) => e.id).toList(), <int>[2, 1]);
    });
  });

  group('threatTrend', () {
    test('has nothing to compare with fewer than two points', () {
      expect(threatTrend(<ThreatPoint>[]).direction, TrendDirection.none);
      expect(threatTrend(<ThreatPoint>[point(10)]).direction, TrendDirection.none);
    });

    test('reports a rise, a fall and no change', () {
      final up = threatTrend(<ThreatPoint>[point(10), point(25)]);
      expect(up.direction, TrendDirection.up);
      expect(up.change, 15.0);
      final down = threatTrend(<ThreatPoint>[point(40), point(12.5)]);
      expect(down.direction, TrendDirection.down);
      expect(down.change, -27.5);
      expect(threatTrend(<ThreatPoint>[point(40), point(40)]).direction, TrendDirection.flat);
    });

    test('compares only the last two points', () {
      final trend = threatTrend(<ThreatPoint>[point(90), point(10), point(30)]);
      expect(trend.direction, TrendDirection.up);
      expect(trend.change, 20.0);
    });

    test('does not show floating-point noise', () {
      expect(threatTrend(<ThreatPoint>[point(10.1), point(10.4)]).change, 0.3);
    });
  });
}
