import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'providers/auth_provider.dart';
import 'providers/dea_provider.dart';
import 'providers/game_provider.dart';
import 'providers/leaderboard_provider.dart';
import 'providers/ledger_provider.dart';
import 'providers/legal_provider.dart';
import 'screens/auth_gate.dart';
import 'services/api_service.dart';
import 'services/prefs_token_store.dart';
import 'theme.dart';

void main() {
  runApp(HeisenbergApp(api: ApiService(tokens: const PrefsTokenStore())));
}

class HeisenbergApp extends StatelessWidget {
  const HeisenbergApp({super.key, required this.api});

  /// The one connection to the server that the whole app shares.
  final ApiService api;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<ApiService>.value(value: api),
        ChangeNotifierProvider<AuthProvider>(create: (_) => AuthProvider(api)),
      ],
      child: const _SessionScope(
        child: _GameApp(),
      ),
    );
  }
}

/// Holds the providers for the game itself. They are created again whenever the player signs in
/// or out, so one player's numbers and open screens never show up for the next player. They live
/// above [MaterialApp] because screens pushed on the navigator are not under its `home`.
class _SessionScope extends StatelessWidget {
  const _SessionScope({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final status = context.select<AuthProvider, AuthStatus>((auth) => auth.status);
    final api = context.read<ApiService>();
    return MultiProvider(
      key: ValueKey<AuthStatus>(status),
      providers: [
        ChangeNotifierProvider<GameProvider>(create: (_) => GameProvider(api)),
        ChangeNotifierProvider<LedgerProvider>(create: (_) => LedgerProvider(api)),
        ChangeNotifierProvider<DeaProvider>(create: (_) => DeaProvider(api)),
        ChangeNotifierProvider<LeaderboardProvider>(create: (_) => LeaderboardProvider(api)),
        ChangeNotifierProvider<LegalProvider>(create: (_) => LegalProvider(api)),
      ],
      child: child,
    );
  }
}

class _GameApp extends StatelessWidget {
  const _GameApp();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Heisenberg OS',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: const AuthGate(),
    );
  }
}
