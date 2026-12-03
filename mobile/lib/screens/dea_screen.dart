import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/game.dart';
import '../providers/dea_provider.dart';
import '../theme.dart';
import '../utils/dea.dart';
import '../utils/format.dart';
import '../widgets/error_banner.dart';
import '../widgets/panel.dart';
import '../widgets/risk_badge.dart';
import '../widgets/threat_chart.dart';

class DeaScreen extends StatefulWidget {
  const DeaScreen({super.key});

  @override
  State<DeaScreen> createState() => _DeaScreenState();
}

class _DeaScreenState extends State<DeaScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<DeaProvider>().load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final dea = context.watch<DeaProvider>();
    final nothingYet = dea.threat == null && dea.history == null && dea.evidence == null;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, title: const Text('DEA File', style: TextStyle(color: AppColors.gold))),
      body: nothingYet && dea.loading
          ? const Center(child: CircularProgressIndicator(color: AppColors.gold))
          : RefreshIndicator(
              onRefresh: () => context.read<DeaProvider>().load(),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                children: [
                  _threatPanel(dea),
                  _historyPanel(dea),
                  _evidencePanel(dea),
                ],
              ),
            ),
    );
  }

  Widget _retry(String message) => ErrorBanner(message, onRetry: () => context.read<DeaProvider>().load());

  Widget _threatPanel(DeaProvider dea) {
    final threat = dea.threat;
    final error = dea.threatError;
    return Panel(
      title: 'Operation Heisenberg',
      subtitle: threat == null ? null : 'Lead agent: ${threat.leadAgent}',
      trailing: threat == null ? null : RiskBadge(threat.riskLevel),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (error != null) _retry(error),
          if (threat == null && error == null) const Text('No assessment yet.', style: TextStyle(color: Colors.grey)),
          if (threat != null) ..._threatDetails(threat),
        ],
      ),
    );
  }

  List<Widget> _threatDetails(DeaThreat threat) {
    final score = threat.threatScore.isFinite ? threat.threatScore.clamp(0, 100).toDouble() : 0.0;
    final color = riskColor(threat.riskLevel);
    return [
      Text('${formatScore(threat.threatScore)} / 100', style: TextStyle(color: color, fontSize: 40, fontWeight: FontWeight.bold)),
      const SizedBox(height: 8),
      LinearProgressIndicator(value: score / 100, minHeight: 10, backgroundColor: Colors.white12, color: color),
      const SizedBox(height: 12),
      Text(threat.prediction, style: const TextStyle(color: Colors.white)),
      const SizedBox(height: 4),
      Text(threat.recommendation, style: const TextStyle(color: Colors.grey)),
      const SizedBox(height: 4),
      Text(
        '${pluralize(threat.evidenceCount, 'piece')} of evidence \u00b7 ${threat.fromMl ? 'machine-learning assessment' : 'built-in estimate'}',
        style: const TextStyle(color: Colors.grey, fontSize: 12),
      ),
    ];
  }

  String _trendSentence(ThreatTrend trend) {
    switch (trend.direction) {
      case TrendDirection.none:
        return 'Not enough history yet to show a trend.';
      case TrendDirection.up:
        return 'Up ${formatNumber(trend.change.abs(), 1)} points since the assessment before.';
      case TrendDirection.down:
        return 'Down ${formatNumber(trend.change.abs(), 1)} points since the assessment before.';
      case TrendDirection.flat:
        return 'Unchanged since the assessment before.';
    }
  }

  Widget _historyPanel(DeaProvider dea) {
    final history = dea.history;
    final error = dea.historyError;
    final series = dea.series;
    // Newest first, a handful of rows: the chart has the rest.
    final recent = series.reversed.take(8).toList();

    return Panel(
      title: 'Threat history',
      subtitle: 'The score at each change, from 0 to 100',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (error != null) _retry(error),
          if (history == null && error == null) const Text('Loading\u2026', style: TextStyle(color: Colors.grey)),
          if (history != null && series.isEmpty) const Text('No history yet. It builds as you cook and launder.', style: TextStyle(color: Colors.grey)),
          if (series.isNotEmpty) ...[
            ThreatChart(series),
            const SizedBox(height: 8),
            Text(_trendSentence(threatTrend(series)), style: const TextStyle(color: Colors.white)),
            const SizedBox(height: 12),
            for (final point in recent)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  children: [
                    Expanded(child: Text(formatDateTime(point.time), style: const TextStyle(color: Colors.grey, fontSize: 12))),
                    Text('${formatNumber(point.score, 1)} \u00b7 ${riskLabel(point.level)}', style: TextStyle(color: riskColor(point.level), fontSize: 12)),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _evidencePanel(DeaProvider dea) {
    final evidence = dea.evidence;
    final error = dea.evidenceError;
    return Panel(
      title: 'Evidence file',
      subtitle: evidence == null ? null : '${pluralize(evidence.count, 'piece')} \u00b7 total weight ${formatNumber(evidence.totalWeight, 1)}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (error != null) _retry(error),
          if (evidence == null && error == null) const Text('Loading\u2026', style: TextStyle(color: Colors.grey)),
          if (evidence != null && evidence.topSources.isEmpty) const Text('No evidence on file. Keep it that way.', style: TextStyle(color: Colors.grey)),
          if (evidence != null)
            for (final source in evidence.topSources)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(source.source, style: const TextStyle(color: Colors.white)),
                          Text(source.kind, style: const TextStyle(color: Colors.grey, fontSize: 12)),
                        ],
                      ),
                    ),
                    Text('weight ${formatNumber(source.weight, 1)}', style: const TextStyle(color: Colors.grey, fontSize: 12)),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}
