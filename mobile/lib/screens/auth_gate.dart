import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import 'dashboard_screen.dart';
import 'login_screen.dart';
import 'splash_screen.dart';

/// Shows the screen that fits who is signed in. Signing in, signing out and a session that ends
/// all change [AuthProvider.status], so no screen has to navigate for them.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final status = context.select<AuthProvider, AuthStatus>((auth) => auth.status);
    switch (status) {
      case AuthStatus.unknown:
        return const SplashScreen();
      case AuthStatus.anonymous:
        return const LoginScreen();
      case AuthStatus.authenticated:
        return const DashboardScreen();
    }
  }
}
