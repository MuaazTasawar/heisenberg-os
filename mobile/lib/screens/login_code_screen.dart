import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../theme.dart';
import '../widgets/form_message.dart';

/// The second step of signing in, for players with two-factor sign-in: a code from their
/// authenticator app, or a recovery code. Pops with a message when the first step must be repeated.
class LoginCodeScreen extends StatefulWidget {
  const LoginCodeScreen({super.key, required this.challenge});

  final String challenge;

  @override
  State<LoginCodeScreen> createState() => _LoginCodeScreenState();
}

class _LoginCodeScreenState extends State<LoginCodeScreen> {
  final TextEditingController _code = TextEditingController();
  String? _missing;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final code = _code.text.trim();
    setState(() {
      _missing = code.isEmpty ? 'Enter the code.' : null;
      _error = null;
    });
    if (code.isEmpty) return;

    final auth = context.read<AuthProvider>();
    final navigator = Navigator.of(context);
    setState(() => _busy = true);
    try {
      await auth.finishLogin(challenge: widget.challenge, code: code);
      // The app now shows the dashboard underneath this screen.
      navigator.popUntil((route) => route.isFirst);
    } on ApiException catch (error) {
      if (error.kind == ApiErrorKind.unauthorized) {
        navigator.pop(error.message);
      } else if (mounted) {
        setState(() => _error = error.message);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    return Scaffold(
      appBar: AppBar(backgroundColor: Colors.black, foregroundColor: AppColors.gold),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(32),
          children: [
            const Text(
              'SECOND LOCK',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.gold, fontSize: 28, fontWeight: FontWeight.bold, letterSpacing: 4),
            ),
            const SizedBox(height: 16),
            const Text(
              'Enter the 6 digits your authenticator app shows, or one of your recovery codes.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white70),
            ),
            const SizedBox(height: 32),
            if (error != null) FormMessage(error, color: AppColors.danger),
            TextField(
              controller: _code,
              enabled: !_busy,
              autofocus: true,
              autocorrect: false,
              autofillHints: const [AutofillHints.oneTimeCode],
              onSubmitted: (_) => _submit(),
              style: const TextStyle(color: Colors.white),
              decoration: appInput('Code', errorText: _missing),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _busy ? null : _submit,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.gold,
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              child: Text(_busy ? 'CHECKING…' : 'SIGN IN', style: const TextStyle(fontWeight: FontWeight.bold, letterSpacing: 2)),
            ),
          ],
        ),
      ),
    );
  }
}
