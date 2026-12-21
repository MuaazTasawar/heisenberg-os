import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../theme.dart';
import '../utils/validation.dart';
import '../widgets/form_message.dart';

/// Asks for a password reset link. The link opens the web app, where the new password is set.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final TextEditingController _email = TextEditingController();
  String? _fieldError;
  String? _formError;
  bool _busy = false;
  bool _sent = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final problem = emailProblem(_email.text);
    setState(() {
      _fieldError = problem;
      _formError = null;
    });
    if (problem != null) return;
    setState(() => _busy = true);
    try {
      await context.read<AuthProvider>().requestPasswordReset(_email.text);
      if (mounted) setState(() => _sent = true);
    } on ApiException catch (error) {
      if (mounted) setState(() => _formError = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final formError = _formError;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, foregroundColor: AppColors.gold, title: const Text('Forgot password')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: _sent
                ? [
                    const Text('CHECK YOUR INBOX', style: TextStyle(color: AppColors.gold, fontSize: 22, fontWeight: FontWeight.bold, letterSpacing: 3)),
                    const SizedBox(height: 16),
                    Text(
                      'If ${_email.text.trim()} has an account, a reset link is on its way. It works once, for 30 minutes, '
                      'and opens in your browser. Then sign in here with the new password.',
                      style: const TextStyle(color: Colors.white70, height: 1.4),
                    ),
                    const SizedBox(height: 24),
                    OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(foregroundColor: AppColors.gold, side: const BorderSide(color: AppColors.gold)),
                      child: const Text('Back to sign in'),
                    ),
                  ]
                : [
                    const Text(
                      'Enter the email of your account and we will send you a link to choose a new password.',
                      style: TextStyle(color: Colors.white70, height: 1.4),
                    ),
                    const SizedBox(height: 20),
                    if (formError != null) FormMessage(formError, color: AppColors.danger),
                    TextField(
                      controller: _email,
                      enabled: !_busy,
                      keyboardType: TextInputType.emailAddress,
                      autocorrect: false,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _submit(),
                      style: const TextStyle(color: Colors.white),
                      decoration: appInput('Email', errorText: _fieldError),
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
                          : const Text('SEND THE RESET LINK', style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 2)),
                    ),
                  ],
          ),
        ),
      ),
    );
  }
}
