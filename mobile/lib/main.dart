import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'providers/auth_provider.dart';
import 'providers/empire_provider.dart';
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
        ChangeNotifierProvider<EmpireProvider>(create: (_) => EmpireProvider(api)),
      ],
      child: MaterialApp(
        title: 'Heisenberg OS',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: const AuthGate(),
      ),
    );
  }
}
