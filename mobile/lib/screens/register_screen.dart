import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../theme.dart';
import '../utils/validation.dart';
import '../widgets/form_message.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final TextEditingController _username = TextEditingController();
  final TextEditingController _alias = TextEditingController();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final TextEditingController _confirm = TextEditingController();
  Map<RegisterField, String> _errors = const <RegisterField, String>{};
  String? _formError;
  bool _busy = false;

  @override
  void dispose() {
    _username.dispose();
    _alias.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final errors = validateRegistration(
      username: _username.text,
      email: _email.text,
      alias: _alias.text,
      password: _password.text,
      confirm: _confirm.text,
    );
    setState(() {
      _errors = errors;
      _formError = null;
    });
    if (errors.isNotEmpty) return;

    final auth = context.read<AuthProvider>();
    final navigator = Navigator.of(context);
    setState(() => _busy = true);
    try {
      await auth.register(username: _username.text, email: _email.text, password: _password.text, alias: _alias.text);
      // Signing in rebuilds the whole app below the sign-in state, which may already have removed
      // this screen along with its navigator. Only close it if it is still there.
      if (!mounted) return;
      // The app now shows the signed-in screens underneath: close this screen and the sign-in screen.
      navigator.popUntil((route) => route.isFirst);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _formError = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final formError = _formError;
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 24),
              const Text(
                'BUILD YOUR EMPIRE',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.gold, fontSize: 26, fontWeight: FontWeight.bold, letterSpacing: 3),
              ),
              const SizedBox(height: 40),
              if (formError != null) FormMessage(formError, color: AppColors.danger),
              TextField(
                controller: _username,
                enabled: !_busy,
                textInputAction: TextInputAction.next,
                autocorrect: false,
                style: const TextStyle(color: Colors.white),
                decoration: appInput('Username', errorText: _errors[RegisterField.username]),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _alias,
                enabled: !_busy,
                textInputAction: TextInputAction.next,
                style: const TextStyle(color: Colors.white),
                decoration: appInput('Alias (your street name, optional)', errorText: _errors[RegisterField.alias]),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _email,
                enabled: !_busy,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autocorrect: false,
                style: const TextStyle(color: Colors.white),
                decoration: appInput('Email', errorText: _errors[RegisterField.email]),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _password,
                enabled: !_busy,
                obscureText: true,
                textInputAction: TextInputAction.next,
                style: const TextStyle(color: Colors.white),
                decoration: appInput('Password (at least 8 characters)', errorText: _errors[RegisterField.password]),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _confirm,
                enabled: !_busy,
                obscureText: true,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _submit(),
                style: const TextStyle(color: Colors.white),
                decoration: appInput('Repeat the password', errorText: _errors[RegisterField.confirm]),
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: _busy ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.gold,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                child: _busy
                    ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))
                    : const Text('SAY MY NAME', style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 2)),
              ),
              const SizedBox(height: 16),
              TextButton(
                onPressed: _busy ? null : () => Navigator.of(context).pop(),
                child: const Text('Already in the game? Sign in', style: TextStyle(color: Colors.grey)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
