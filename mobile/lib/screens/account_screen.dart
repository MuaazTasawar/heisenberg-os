import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../theme.dart';
import '../widgets/form_message.dart';
import '../widgets/panel.dart';
import 'two_factor_screen.dart';

/// Who is signed in, the leaderboard setting, and deleting the account (which app stores require
/// to be possible from inside the app).
class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  bool _saving = false;
  String? _error;
  String? _emailMessage;
  bool _resending = false;

  Future<void> _setHidden(bool hidden) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await context.read<AuthProvider>().setLeaderboardHidden(hidden);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _resend() async {
    setState(() => _resending = true);
    String message;
    try {
      await context.read<AuthProvider>().resendVerification();
      message = 'A new link is on its way.';
    } on ApiException catch (error) {
      message = error.message;
    }
    if (!mounted) return;
    setState(() {
      _resending = false;
      _emailMessage = message;
    });
  }

  Future<void> _delete() async {
    final deleted = await showDialog<bool>(context: context, builder: (_) => const DeleteAccountDialog());
    if (deleted == true && mounted) Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    final error = _error;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, foregroundColor: AppColors.gold, title: const Text('Account')),
      body: user == null
          ? const SizedBox.shrink()
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Panel(
                  title: 'YOUR IDENTITY',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _Fact('Alias', user.alias.isEmpty ? '-' : user.alias),
                      _Fact('Username', user.username),
                      _Fact('Email', user.email),
                    ],
                  ),
                ),
                if (user.emailUnverified) ...[
                  const SizedBox(height: 16),
                  Panel(
                    title: 'VERIFY YOUR EMAIL',
                    subtitle: 'Open the link we sent to ${user.email}. Without a verified address you may not get back in if you forget your password.',
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: _emailMessage != null
                          ? Text(_emailMessage!, style: const TextStyle(color: AppColors.gold))
                          : OutlinedButton(
                              onPressed: _resending ? null : _resend,
                              style: OutlinedButton.styleFrom(foregroundColor: AppColors.gold),
                              child: const Text('Send it again'),
                            ),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Panel(
                  title: 'TWO-FACTOR SIGN-IN',
                  subtitle: user.twoFactorEnabled
                      ? 'On. Signing in takes your password and a code from your authenticator app.'
                      : 'Off. Turn it on to ask for a code from your phone at every sign-in.',
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const TwoFactorScreen())),
                      style: OutlinedButton.styleFrom(foregroundColor: AppColors.gold),
                      child: Text(user.twoFactorEnabled ? 'Turn it off' : 'Set it up'),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Panel(
                  title: 'PRIVACY',
                  subtitle: 'The leaderboard shows your alias, empire, territories and clean money. Never your email.',
                  child: Column(children: [
                    if (error != null) FormMessage(error, color: AppColors.danger),
                    // Its own Material, so the panel's background does not hide the switch's ink.
                    Material(
                      type: MaterialType.transparency,
                      child: SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        activeThumbColor: AppColors.gold,
                        value: user.leaderboardHidden,
                        onChanged: _saving ? null : _setHidden,
                        title: const Text('Hide me from the leaderboard', style: TextStyle(color: Colors.white)),
                      ),
                    ),
                  ]),
                ),
                const SizedBox(height: 16),
                Panel(
                  title: 'DELETE THE ACCOUNT',
                  subtitle: 'Removes your account, empire, ledger, case files and DEA history for good. This cannot be undone.',
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: ElevatedButton.icon(
                      onPressed: _delete,
                      icon: const Icon(Icons.delete_forever),
                      label: const Text('Delete my account'),
                      style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger, foregroundColor: Colors.white),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 90, child: Text(label, style: const TextStyle(color: Colors.grey))),
        Expanded(child: Text(value, style: const TextStyle(color: Colors.white))),
      ]),
    );
  }
}

/// Asks for the password and deletes the account. Pops true once it is gone.
class DeleteAccountDialog extends StatefulWidget {
  const DeleteAccountDialog({super.key});

  @override
  State<DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<DeleteAccountDialog> {
  final TextEditingController _password = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_password.text.isEmpty) {
      setState(() => _error = 'Enter your password.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final auth = context.read<AuthProvider>();
    final navigator = Navigator.of(context);
    try {
      await auth.deleteAccount(_password.text);
      navigator.pop(true);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF111111),
      title: const Text('Delete everything?', style: TextStyle(color: Colors.white)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Your empire and all its records are deleted for good. Enter your password to confirm.', style: TextStyle(color: Colors.white70)),
          const SizedBox(height: 16),
          TextField(
            controller: _password,
            enabled: !_busy,
            obscureText: true,
            autofocus: true,
            onSubmitted: (_) => _submit(),
            style: const TextStyle(color: Colors.white),
            decoration: appInput('Password', errorText: _error),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(false), child: const Text('Keep my account')),
        TextButton(
          onPressed: _busy ? null : _submit,
          style: TextButton.styleFrom(foregroundColor: AppColors.danger),
          child: Text(_busy ? 'Deleting…' : 'Delete'),
        ),
      ],
    );
  }
}
