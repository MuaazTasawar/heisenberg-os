import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../theme.dart';
import '../widgets/form_message.dart';

/// Shown while the app finds out whether the saved sign-in still works.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  String? _error;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final auth = context.read<AuthProvider>();
    try {
      // A short pause so the title is seen, while the saved sign-in is checked.
      await Future.wait<void>(<Future<void>>[
        auth.restore(),
        Future<void>.delayed(const Duration(milliseconds: 800)),
      ]);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'HEISENBERG',
                style: TextStyle(color: AppColors.gold, fontSize: 36, fontWeight: FontWeight.bold, letterSpacing: 8),
              ),
              const SizedBox(height: 8),
              const Text('OS', style: TextStyle(color: Colors.white54, fontSize: 18, letterSpacing: 4)),
              const SizedBox(height: 40),
              if (error == null)
                const CircularProgressIndicator(color: AppColors.gold)
              else ...[
                FormMessage(error, color: AppColors.danger),
                ElevatedButton(
                  onPressed: () {
                    setState(() => _error = null);
                    _start();
                  },
                  style: ElevatedButton.styleFrom(backgroundColor: AppColors.gold, foregroundColor: Colors.black),
                  child: const Text('TRY AGAIN', style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 2)),
                ),
                TextButton(
                  onPressed: () => context.read<AuthProvider>().discardSession(),
                  child: const Text('Sign in again', style: TextStyle(color: Colors.grey)),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
