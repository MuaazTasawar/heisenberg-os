import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/leaderboard_provider.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/error_banner.dart';
import '../widgets/panel.dart';

class LeaderboardScreen extends StatefulWidget {
  const LeaderboardScreen({super.key});

  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<LeaderboardProvider>().load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final board = context.watch<LeaderboardProvider>();
    final entries = board.entries;
    final error = board.error;
    final rank = board.rank;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, foregroundColor: AppColors.gold, title: const Text('Leaderboard')),
      body: RefreshIndicator(
        color: AppColors.gold,
        onRefresh: () => context.read<LeaderboardProvider>().load(),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (error != null) ErrorBanner(error, onRetry: () => context.read<LeaderboardProvider>().load()),
            if (entries == null && error == null)
              const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator(color: AppColors.gold))),
            if (entries != null) ...[
              Panel(
                title: 'YOUR STANDING',
                child: board.hidden || rank == null
                    ? const Text('You are hidden from the leaderboard. Change it on the account screen.', style: TextStyle(color: Colors.white70))
                    : Text.rich(
                        TextSpan(children: [
                          TextSpan(text: '#$rank', style: const TextStyle(color: AppColors.gold, fontSize: 32, fontWeight: FontWeight.bold)),
                          TextSpan(text: '  of ${board.players} empires', style: const TextStyle(color: Colors.white70)),
                        ]),
                      ),
              ),
              const SizedBox(height: 16),
              Panel(
                title: 'THE KINGPINS',
                subtitle: 'Ranked by territory, then clean money.',
                child: entries.isEmpty
                    ? const Text('No empires yet. Be the first.', style: TextStyle(color: Colors.white70))
                    : Material(
                        type: MaterialType.transparency,
                        child: Column(children: [for (final entry in entries) _Row(entry: entry, maxTerritories: board.maxTerritories)]),
                      ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.entry, required this.maxTerritories});

  final LeaderboardEntry entry;
  final int maxTerritories;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: SizedBox(
        width: 36,
        child: Text('${entry.rank}', textAlign: TextAlign.center, style: const TextStyle(color: AppColors.gold, fontSize: 18, fontWeight: FontWeight.bold)),
      ),
      title: Row(children: [
        Flexible(child: Text(entry.alias, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
        if (entry.kingpin) ...[
          const SizedBox(width: 6),
          const Icon(Icons.workspace_premium, color: AppColors.gold, size: 16, semanticLabel: 'Kingpin'),
        ],
      ]),
      subtitle: Text(entry.empire, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.grey)),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(formatMoney(entry.cleanMoney), style: const TextStyle(color: Colors.white)),
          Text('${entry.territories} / $maxTerritories territories', style: const TextStyle(color: Colors.grey, fontSize: 12)),
        ],
      ),
    );
  }
}
