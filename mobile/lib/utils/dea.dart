import 'dart:math' as math;

import '../models/game.dart';

/// One entry of the DEA's history, as a point on a chart.
class ThreatPoint {
  const ThreatPoint({required this.time, required this.score, required this.evidence, required this.level});

  final DateTime time;

  /// 0-100, to one decimal.
  final double score;
  final int evidence;
  final RiskLevel level;
}

/// The DEA's history (newest first, as the server sends it) as points, oldest first.
/// Entries without a usable date or score are left out rather than drawn in the wrong place.
List<ThreatPoint> buildThreatSeries(List<DeaThreat> history) {
  final points = <ThreatPoint>[];
  for (final entry in history) {
    final time = entry.createdAt;
    if (time == null || !entry.threatScore.isFinite) continue;
    final score = (math.min(math.max(entry.threatScore, 0), 100) * 10).round() / 10;
    points.add(ThreatPoint(time: time, score: score, evidence: entry.evidenceCount, level: riskFromScore(score)));
  }
  points.sort((a, b) => a.time.compareTo(b.time));
  return points;
}

enum TrendDirection { none, up, down, flat }

class ThreatTrend {
  const ThreatTrend(this.direction, this.change);

  final TrendDirection direction;

  /// Points gained or lost since the assessment before the latest, to one decimal.
  final double change;
}

/// How the latest assessment compares with the one before it.
ThreatTrend threatTrend(List<ThreatPoint> series) {
  if (series.length < 2) return const ThreatTrend(TrendDirection.none, 0);
  final change = ((series[series.length - 1].score - series[series.length - 2].score) * 10).round() / 10;
  if (change == 0) return const ThreatTrend(TrendDirection.flat, 0);
  return ThreatTrend(change > 0 ? TrendDirection.up : TrendDirection.down, change);
}
