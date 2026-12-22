import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../theme.dart';
import '../widgets/form_message.dart';

/// Turns two-factor sign-in on (password, setup key, code, recovery codes) or off (password, code).
class TwoFactorScreen extends StatefulWidget {
  const TwoFactorScreen({super.key});

  @override
  State<TwoFactorScreen> createState() => _TwoFactorScreenState();
}

class _TwoFactorScreenState extends State<TwoFactorScreen> {
  final TextEditingController _password = TextEditingController();
  final TextEditingController _code = TextEditingController();

  /// Fixed when the screen opens: turning it on must not switch to the "turn off" form while the
  /// recovery codes are on screen.
  late final bool _turningOff = context.read<AuthProvider>().user?.twoFactorEnabled ?? false;
  String? _secret;
  List<String>? _recoveryCodes;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _password.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function(AuthProvider auth) action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action(context.read<AuthProvider>());
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _start() {
    if (_password.text.isEmpty) {
      setState(() => _error = 'Enter your password.');
      return;
    }
    _run((auth) async {
      final secret = await auth.setupTwoFactor(_password.text);
      if (mounted) setState(() => _secret = secret);
    });
  }

  void _enable() {
    if (_code.text.trim().isEmpty) {
      setState(() => _error = 'Enter the code from the app.');
      return;
    }
    _run((auth) async {
      final codes = await auth.enableTwoFactor(_code.text.trim());
      if (mounted) setState(() => _recoveryCodes = codes);
    });
  }

  void _disable() {
    if (_password.text.isEmpty || _code.text.trim().isEmpty) {
      setState(() => _error = 'Enter your password and a code.');
      return;
    }
    final navigator = Navigator.of(context);
    _run((auth) async {
      await auth.disableTwoFactor(password: _password.text, code: _code.text.trim());
      navigator.pop();
    });
  }

  Widget _passwordField() => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: _password,
          enabled: !_busy,
          obscureText: true,
          style: const TextStyle(color: Colors.white),
          decoration: appInput('Password'),
        ),
      );

  Widget _codeField(String hint) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: _code,
          enabled: !_busy,
          autocorrect: false,
          autofillHints: const [AutofillHints.oneTimeCode],
          style: const TextStyle(color: Colors.white),
          decoration: appInput(hint),
        ),
      );

  Widget _button(String label, VoidCallback onPressed, {bool danger = false}) => ElevatedButton(
        onPressed: _busy ? null : onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: danger ? AppColors.danger : AppColors.gold,
          foregroundColor: danger ? Colors.white : Colors.black,
          padding: const EdgeInsets.symmetric(vertical: 14),
        ),
        child: Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
      );

  Widget _copy(String label, String text) => TextButton.icon(
        onPressed: () => Clipboard.setData(ClipboardData(text: text)),
        icon: const Icon(Icons.copy, size: 18),
        label: Text(label),
        style: TextButton.styleFrom(foregroundColor: AppColors.gold),
      );

  Widget _text(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Text(text, style: const TextStyle(color: Colors.white70)),
      );

  List<Widget> _content() {
    final secret = _secret;
    final codes = _recoveryCodes;
    const mono = TextStyle(color: AppColors.gold, fontFamily: 'monospace', fontSize: 16, height: 1.6);
    if (codes != null) {
      return [
        _text('Two-factor sign-in is on. Write these recovery codes down: if you lose your phone, each one signs you in once. '
            'They are not shown again.'),
        SelectableText(codes.join('\n'), style: mono),
        _copy('Copy the codes', codes.join('\n')),
        const SizedBox(height: 12),
        _button('I have saved them', () => Navigator.of(context).pop()),
      ];
    }
    if (_turningOff) {
      return [
        _text('Signing in will take only your password again.'),
        _passwordField(),
        _codeField('Code from the app, or a recovery code'),
        _button('Turn it off', _disable, danger: true),
      ];
    }
    if (secret == null) {
      return [
        _text('Signing in then takes your password and a code from an authenticator app on your phone.'),
        _passwordField(),
        _button('Continue', _start),
      ];
    }
    return [
      _text('1. In your authenticator app, add an account by hand with this setup key.'),
      SelectableText(secret, style: mono),
      _copy('Copy the key', secret),
      const SizedBox(height: 12),
      _text('2. Enter the 6-digit code the app shows.'),
      _codeField('Code from the app'),
      _button('Turn it on', _enable),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, foregroundColor: AppColors.gold, title: const Text('Two-factor sign-in')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          if (error != null) FormMessage(error, color: AppColors.danger),
          ..._content(),
        ],
      ),
    );
  }
}
