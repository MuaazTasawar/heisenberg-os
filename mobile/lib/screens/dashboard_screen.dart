import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/game.dart';
import '../providers/auth_provider.dart';
import '../providers/game_provider.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/error_banner.dart';
import '../widgets/panel.dart';
import '../widgets/risk_badge.dart';
import '../widgets/stat_card.dart';
import 'account_screen.dart';
import 'dea_screen.dart';
import 'empire_screen.dart';
import 'fronts_screen.dart';
import 'launder_screen.dart';
import 'leaderboard_screen.dart';
import 'legal_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<GameProvider>().load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final game = context.watch<GameProvider>();
    final state = game.state;
    final error = game.error;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: const Text('HEISENBERG OS', style: TextStyle(color: AppColors.gold, letterSpacing: 4, fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            tooltip: 'Account',
            icon: const Icon(Icons.person_outline, color: AppColors.gold),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AccountScreen())),
          ),
          IconButton(
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout, color: AppColors.gold),
            onPressed: () => context.read<AuthProvider>().logout(),
          ),
        ],
      ),
      body: state == null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: error != null
                    ? ErrorBanner(error, onRetry: () => context.read<GameProvider>().load())
                    : const CircularProgressIndicator(color: AppColors.gold),
              ),
            )
          : RefreshIndicator(
              onRefresh: () => context.read<GameProvider>().load(),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                children: [
                  if (error != null) ErrorBanner('Could not refresh: $error', onRetry: () => context.read<GameProvider>().load()),
                  _Tiles(state),
                  _ThreatPanel(state.threat),
                  const _Operations(),
                ],
              ),
            ),
    );
  }
}

class _Tiles extends StatelessWidget {
  const _Tiles(this.state);

  final GameState state;

  @override
  Widget build(BuildContext context) {
    final empire = state.empire;
    final rules = state.rules;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 2.2,
        children: [
          StatCard(label: 'Dirty money', value: formatMoney(empire.dirtyMoney), color: Colors.red),
          StatCard(label: 'Clean money', value: formatMoney(empire.cleanMoney), color: Colors.green),
          StatCard(label: 'Heat', value: formatNumber(empire.heatLevel, 1), color: riskColor(riskFromScore(empire.heatLevel))),
          StatCard(label: 'Purity', value: formatPercent(empire.purityRating, 1), color: Colors.blue),
          StatCard(label: 'Territories', value: '${empire.territoryCount} / ${rules.maxTerritories}', color: AppColors.gold),
          StatCard(label: 'Front businesses', value: '${empire.activeFronts.length} / ${rules.maxActiveFronts}', color: Colors.orange),
        ],
      ),
    );
  }
}

class _ThreatPanel extends StatelessWidget {
  const _ThreatPanel(this.threat);

  final DeaThreat threat;

  @override
  Widget build(BuildContext context) {
    final score = threat.threatScore.isFinite ? threat.threatScore.clamp(0, 100).toDouble() : 0.0;
    return Panel(
      title: 'DEA threat',
      subtitle: 'Lead agent: ${threat.leadAgent}',
      trailing: RiskBadge(threat.riskLevel),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${formatScore(threat.threatScore)} / 100', style: TextStyle(color: riskColor(threat.riskLevel), fontSize: 32, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          LinearProgressIndicator(value: score / 100, minHeight: 8, backgroundColor: Colors.white12, color: riskColor(threat.riskLevel)),
          const SizedBox(height: 12),
          Text(threat.prediction, style: const TextStyle(color: Colors.white)),
          const SizedBox(height: 4),
          Text(threat.recommendation, style: const TextStyle(color: Colors.grey)),
          const SizedBox(height: 4),
          Text(
            '${pluralize(threat.evidenceCount, 'piece')} of evidence \u00b7 ${threat.fromMl ? 'machine-learning assessment' : 'built-in estimate'}',
            style: const TextStyle(color: Colors.grey, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _Operations extends StatelessWidget {
  const _Operations();

  @override
  Widget build(BuildContext context) {
    final items = <(String, IconData, Widget)>[
      ('Cook lab and territory', Icons.science, const EmpireScreen()),
      ('Front businesses', Icons.storefront, const FrontsScreen()),
      ('Launder money', Icons.local_laundry_service, const LaunderScreen()),
      ('DEA file', Icons.local_police, const DeaScreen()),
      ('Call Saul', Icons.gavel, const LegalScreen()),
      ('Leaderboard', Icons.emoji_events, const LeaderboardScreen()),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('OPERATIONS', style: TextStyle(color: Colors.grey, letterSpacing: 4, fontSize: 12)),
        const SizedBox(height: 12),
        for (final item in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              tileColor: const Color(0xFF111111),
              leading: Icon(item.$2, color: AppColors.gold),
              title: Text(item.$1, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              trailing: const Icon(Icons.chevron_right, color: AppColors.gold),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => item.$3)),
            ),
          ),
      ],
    );
  }
}
