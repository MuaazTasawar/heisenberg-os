import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/game.dart';
import '../providers/game_provider.dart';
import '../services/api_service.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../utils/validation.dart';
import '../widgets/error_banner.dart';
import '../widgets/panel.dart';
import '../widgets/suspicion_bar.dart';

class FrontsScreen extends StatefulWidget {
  const FrontsScreen({super.key});

  @override
  State<FrontsScreen> createState() => _FrontsScreenState();
}

class _FrontsScreenState extends State<FrontsScreen> {
  final TextEditingController _name = TextEditingController();

  List<FrontType>? _types;
  String? _typesError;

  String _type = '';
  Map<FrontField, String> _errors = const <FrontField, String>{};
  bool _submitted = false;
  bool _opening = false;
  String? _openError;
  String? _opened;

  int? _closing;
  String? _closeError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final game = context.read<GameProvider>();
      if (game.state == null) game.load();
      _loadTypes();
    });
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _loadTypes() async {
    final game = context.read<GameProvider>();
    try {
      final types = await game.frontTypes();
      if (!mounted) return;
      setState(() {
        _types = types;
        _typesError = null;
      });
    } on ApiException catch (failure) {
      if (!mounted) return;
      setState(() => _typesError = failure.message);
    }
  }

  Map<FrontField, String> _check() {
    final types = _types ?? const <FrontType>[];
    return validateFront(name: _name.text, type: _type, validTypes: types.map((item) => item.type).toList());
  }

  Future<void> _open() async {
    if (_opening) return;
    final errors = _check();
    setState(() {
      _submitted = true;
      _errors = errors;
      _openError = null;
      _opened = null;
    });
    if (errors.isNotEmpty) return;

    final game = context.read<GameProvider>();
    setState(() => _opening = true);
    try {
      final front = await game.openFront(name: normalizeName(_name.text), type: _type);
      if (!mounted) return;
      setState(() {
        _name.clear();
        _type = '';
        _submitted = false;
        _errors = const <FrontField, String>{};
        _opened = '${front.name} is open. Start sending it dirty money.';
      });
    } on ApiException catch (failure) {
      if (!mounted) return;
      setState(() => _openError = failure.message);
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  Future<void> _close(FrontBusiness front) async {
    final game = context.read<GameProvider>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF111111),
        title: Text('Close ${front.name}?', style: const TextStyle(color: Colors.white)),
        content: const Text('A closed front cannot be opened again. Its suspicion is gone, and so is the place to launder money.', style: TextStyle(color: Colors.grey)),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('KEEP IT', style: TextStyle(color: Colors.grey))),
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(true), child: const Text('CLOSE IT', style: TextStyle(color: AppColors.danger, fontWeight: FontWeight.bold))),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _closing = front.id;
      _closeError = null;
    });
    try {
      await game.closeFront(front.id);
    } on ApiException catch (failure) {
      if (!mounted) return;
      setState(() => _closeError = failure.message);
    } finally {
      if (mounted) setState(() => _closing = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final game = context.watch<GameProvider>();
    final empire = game.empire;
    final rules = game.rules;

    Widget body;
    if (empire == null || rules == null) {
      final error = game.error;
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: error != null ? ErrorBanner(error, onRetry: () => context.read<GameProvider>().load()) : const CircularProgressIndicator(color: AppColors.gold),
        ),
      );
    } else {
      body = ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _openPanel(empire, rules),
          _openFronts(empire, rules),
          if (empire.closedFronts.isNotEmpty) _closedFronts(empire),
        ],
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, title: const Text('Front Businesses', style: TextStyle(color: AppColors.gold))),
      body: body,
    );
  }

  Widget _openPanel(Empire empire, Rules rules) {
    final atLimit = empire.activeFronts.length >= rules.maxActiveFronts;
    final types = _types;
    final chosen = types?.where((item) => item.type == _type).firstOrNull;
    final typesError = _typesError;
    final openError = _openError;
    final opened = _opened;

    return Panel(
      title: 'Open a front',
      subtitle: 'A legitimate business to run your dirty money through',
      child: atLimit
          ? Text('You already run ${rules.maxActiveFronts} fronts, the most allowed. Close one to open another.', style: const TextStyle(color: Colors.white))
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _name,
                  enabled: !_opening,
                  style: const TextStyle(color: Colors.white),
                  decoration: appInput('Name (2-40 characters)', errorText: _submitted ? _errors[FrontField.name] : null),
                  onChanged: (_) {
                    if (_submitted) setState(() => _errors = _check());
                  },
                ),
                const SizedBox(height: 16),
                const Text('Type of business', style: TextStyle(color: Colors.grey, fontSize: 12)),
                const SizedBox(height: 8),
                if (typesError != null) ErrorBanner(typesError, onRetry: _loadTypes),
                if (types == null && typesError == null) const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: CircularProgressIndicator(color: AppColors.gold)),
                if (types != null)
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final item in types)
                        ChoiceChip(
                          label: Text(item.label),
                          selected: _type == item.type,
                          selectedColor: AppColors.gold,
                          labelStyle: TextStyle(color: _type == item.type ? Colors.black : Colors.white),
                          onSelected: _opening
                              ? null
                              : (_) => setState(() {
                                    _type = item.type;
                                    if (_submitted) _errors = _check();
                                  }),
                        ),
                    ],
                  ),
                if (chosen != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      '${chosen.description} Suspicion builds ${formatNumber(chosen.suspicionFactor, 2)}\u00d7 as fast as average.',
                      style: const TextStyle(color: Colors.grey, fontSize: 12),
                    ),
                  ),
                if (_submitted && _errors[FrontField.type] != null)
                  Padding(padding: const EdgeInsets.only(top: 8), child: Text(_errors[FrontField.type]!, style: const TextStyle(color: AppColors.danger, fontSize: 12))),
                const SizedBox(height: 16),
                if (openError != null) ErrorBanner(openError),
                if (opened != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(opened, style: const TextStyle(color: Colors.green))),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _opening || types == null ? null : _open,
                    style: ElevatedButton.styleFrom(backgroundColor: AppColors.gold, foregroundColor: Colors.black, padding: const EdgeInsets.symmetric(vertical: 14)),
                    child: _opening
                        ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))
                        : const Text('OPEN FRONT', style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 2)),
                  ),
                ),
              ],
            ),
    );
  }

  String _typeLabel(String type) {
    final types = _types;
    if (types == null) return type;
    for (final item in types) {
      if (item.type == type) return item.label;
    }
    return type;
  }

  Widget _openFronts(Empire empire, Rules rules) {
    final open = empire.activeFronts;
    final closeError = _closeError;
    return Panel(
      title: 'Open fronts',
      subtitle: '${open.length} of ${rules.maxActiveFronts}. The DEA raids a front when its suspicion reaches 100',
      child: open.isEmpty
          ? const Text('No open fronts. You cannot launder money without one.', style: TextStyle(color: Colors.grey))
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (closeError != null) ErrorBanner(closeError),
                for (final front in open)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(child: Text(front.name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16))),
                            TextButton(
                              onPressed: _closing == null ? () => _close(front) : null,
                              child: _closing == front.id
                                  ? const SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.danger))
                                  : const Text('CLOSE', style: TextStyle(color: AppColors.danger, fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ),
                        Text('${_typeLabel(front.type)} \u00b7 ${formatMoney(front.revenue)} revenue', style: const TextStyle(color: Colors.grey, fontSize: 12)),
                        const SizedBox(height: 8),
                        SuspicionBar(front.suspicion),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _closedFronts(Empire empire) {
    return Panel(
      title: 'Closed fronts',
      subtitle: 'Shut down or raided',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final front in empire.closedFronts)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(front.name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                  Text(_typeLabel(front.type), style: const TextStyle(color: Colors.grey, fontSize: 12)),
                  Text(front.shutdownReason.isEmpty ? 'Closed' : front.shutdownReason, style: const TextStyle(color: Colors.grey, fontSize: 12)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
