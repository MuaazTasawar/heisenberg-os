import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/game.dart';
import '../providers/game_provider.dart';
import '../providers/ledger_provider.dart';
import '../services/api_service.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../utils/validation.dart';
import '../widgets/error_banner.dart';
import '../widgets/panel.dart';
import '../widgets/risk_badge.dart';
import '../widgets/suspicion_bar.dart';
import 'fronts_screen.dart';

class LaunderScreen extends StatefulWidget {
  const LaunderScreen({super.key});

  @override
  State<LaunderScreen> createState() => _LaunderScreenState();
}

class _LaunderScreenState extends State<LaunderScreen> {
  final TextEditingController _amount = TextEditingController();

  int? _frontId;
  Map<LaunderField, String> _errors = const <LaunderField, String>{};
  bool _submitted = false;
  bool _busy = false;
  String? _error;
  LaunderResult? _result;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final game = context.read<GameProvider>();
      if (game.state == null) game.load();
      context.read<LedgerProvider>().reload();
    });
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Map<LaunderField, String> _check(Empire empire, Rules rules) {
    return validateLaunder(
      amount: _amount.text,
      frontId: _frontId,
      min: rules.launderMin,
      dirty: empire.dirtyMoney,
      openFrontIds: empire.activeFronts.map((front) => front.id).toList(),
    );
  }

  void _recheck(Empire empire, Rules rules) {
    if (_submitted) _errors = _check(empire, rules);
  }

  void _useAll(Empire empire, Rules rules) {
    // Whole cents, rounded down, so the amount never exceeds what the player has.
    final whole = (empire.dirtyMoney * 100).floor() / 100;
    setState(() {
      _amount.text = whole.toStringAsFixed(2);
      _recheck(empire, rules);
    });
  }

  Future<void> _launder() async {
    if (_busy) return;
    final game = context.read<GameProvider>();
    final ledger = context.read<LedgerProvider>();
    final empire = game.empire;
    final rules = game.rules;
    if (empire == null || rules == null) return;

    final errors = _check(empire, rules);
    setState(() {
      _submitted = true;
      _errors = errors;
      _error = null;
      _result = null;
    });
    if (errors.isNotEmpty) return;
    final amount = parseAmount(_amount.text);
    final frontId = _frontId;
    if (amount == null || frontId == null) return;

    setState(() => _busy = true);
    try {
      final result = await ledger.launder(amount: amount, frontId: frontId);
      await game.load();
      if (!mounted) return;
      setState(() {
        _result = result;
        _amount.clear();
        _submitted = false;
        _errors = const <LaunderField, String>{};
        if (result.frontClosed) _frontId = null;
      });
    } on ApiException catch (failure) {
      if (!mounted) return;
      setState(() => _error = failure.message);
    } finally {
      if (mounted) setState(() => _busy = false);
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
          child: error != null
              ? ErrorBanner(error, onRetry: () => context.read<GameProvider>().load())
              : const CircularProgressIndicator(color: AppColors.gold),
        ),
      );
    } else {
      final result = _result;
      body = ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _transferPanel(empire, rules),
          if (result != null) _resultPanel(result),
          _ledgerPanel(empire),
        ],
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, title: const Text('Launder Money', style: TextStyle(color: AppColors.gold))),
      body: body,
    );
  }

  Widget _transferPanel(Empire empire, Rules rules) {
    final open = empire.activeFronts;
    final selected = open.where((front) => front.id == _frontId).firstOrNull;
    final amount = parseAmount(_amount.text);
    final error = _error;

    Widget content;
    if (open.isEmpty) {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('You have no open front business, and money cannot be laundered without one.', style: TextStyle(color: Colors.white)),
          TextButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const FrontsScreen())),
            child: const Text('OPEN A FRONT', style: TextStyle(color: AppColors.gold, fontWeight: FontWeight.bold)),
          ),
        ],
      );
    } else {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Front business', style: TextStyle(color: Colors.grey, fontSize: 12)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final front in open)
                ChoiceChip(
                  label: Text(front.name),
                  selected: _frontId == front.id,
                  selectedColor: AppColors.gold,
                  labelStyle: TextStyle(color: _frontId == front.id ? Colors.black : Colors.white),
                  onSelected: _busy
                      ? null
                      : (_) => setState(() {
                            _frontId = front.id;
                            _recheck(empire, rules);
                          }),
                ),
            ],
          ),
          if (selected != null) Padding(padding: const EdgeInsets.only(top: 12), child: SuspicionBar(selected.suspicion)),
          if (_submitted && _errors[LaunderField.front] != null)
            Padding(padding: const EdgeInsets.only(top: 8), child: Text(_errors[LaunderField.front]!, style: const TextStyle(color: AppColors.danger, fontSize: 12))),
          const SizedBox(height: 16),
          TextField(
            controller: _amount,
            enabled: !_busy,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: const TextStyle(color: Colors.white),
            decoration: appInput('Amount in dollars (at least ${formatMoney(rules.launderMin)})', errorText: _submitted ? _errors[LaunderField.amount] : null),
            onChanged: (_) => setState(() => _recheck(empire, rules)),
          ),
          Row(
            children: [
              Expanded(child: Text('Dirty money: ${formatMoney(empire.dirtyMoney, cents: true)}', style: const TextStyle(color: Colors.grey, fontSize: 12))),
              TextButton(
                onPressed: _busy || empire.dirtyMoney < rules.launderMin ? null : () => _useAll(empire, rules),
                child: const Text('USE ALL', style: TextStyle(color: AppColors.gold, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
          if (amount != null && amount > 0) _preview(amount, rules),
          const SizedBox(height: 12),
          if (error != null) ErrorBanner(error),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _busy ? null : _launder,
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.gold, foregroundColor: Colors.black, padding: const EdgeInsets.symmetric(vertical: 14)),
              child: _busy
                  ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))
                  : const Text('LAUNDER', style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 2)),
            ),
          ),
        ],
      );
    }

    return Panel(
      title: 'Send money through a front',
      subtitle: '${formatPercent(rules.launderRate * 100)} comes out clean. The rest is the fee',
      child: content,
    );
  }

  Widget _preview(double amount, Rules rules) {
    final clean = amount * rules.launderRate;
    final fee = amount - clean;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('You receive ${formatMoney(clean, cents: true)} clean. The fee is ${formatMoney(fee, cents: true)}.', style: const TextStyle(color: Colors.white)),
          if (amount > rules.largeTransfer)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'A transfer above ${formatMoney(rules.largeTransfer)} is flagged and becomes evidence for the DEA.',
                style: const TextStyle(color: Colors.orange, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }

  Widget _resultPanel(LaunderResult result) {
    final analysis = result.analysis;
    final level = riskFromScore(analysis.riskScore);
    return Panel(
      title: 'Last transfer',
      trailing: RiskBadge(level),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Cleaned ${formatMoney(result.cleanedAmount, cents: true)}', style: const TextStyle(color: Colors.green, fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text(
            'Fee ${formatMoney(result.fee, cents: true)} \u00b7 ${result.front.name} suspicion +${formatNumber(result.suspicionGain, 1)}',
            style: const TextStyle(color: Colors.grey, fontSize: 12),
          ),
          if (result.frontClosed)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                '${result.front.name} was raided by the DEA and is closed for good. Open another front to keep laundering.',
                style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.bold),
              ),
            ),
          if (result.transaction.flagged)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                result.transaction.flagReason.isEmpty
                    ? 'This transfer was flagged as evidence.'
                    : 'This transfer was flagged as evidence: ${result.transaction.flagReason}',
                style: const TextStyle(color: Colors.orange),
              ),
            ),
          const SizedBox(height: 12),
          Text('Risk of this transfer: ${formatScore(analysis.riskScore)} / 100', style: const TextStyle(color: Colors.white)),
          if (analysis.patterns.isNotEmpty)
            for (final pattern in analysis.patterns) Text('\u2022 $pattern', style: const TextStyle(color: Colors.grey, fontSize: 12)),
          if (analysis.recommendation.isNotEmpty)
            Padding(padding: const EdgeInsets.only(top: 4), child: Text(analysis.recommendation, style: const TextStyle(color: Colors.white70))),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(analysis.fromMl ? 'machine-learning analysis' : 'built-in estimate', style: const TextStyle(color: Colors.grey, fontSize: 12)),
          ),
        ],
      ),
    );
  }

  String _frontName(Empire empire, int id) {
    for (final front in empire.fronts) {
      if (front.id == id) return front.name;
    }
    return 'Front #$id';
  }

  Widget _ledgerPanel(Empire empire) {
    final ledger = context.watch<LedgerProvider>();
    final error = ledger.error;

    Widget list;
    if (ledger.loading && ledger.items.isEmpty) {
      list = const Padding(padding: EdgeInsets.all(8), child: Center(child: CircularProgressIndicator(color: AppColors.gold)));
    } else if (ledger.items.isEmpty) {
      list = Text(
        ledger.flaggedOnly ? 'No flagged transfers.' : 'No transfers yet.',
        style: const TextStyle(color: Colors.grey),
      );
    } else {
      list = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final item in ledger.items)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(formatMoney(item.amount, cents: true), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                        Text('${_frontName(empire, item.businessId)} \u00b7 ${formatDateTime(item.createdAt)}', style: const TextStyle(color: Colors.grey, fontSize: 12)),
                        if (item.flagged)
                          Text(
                            item.flagReason.isEmpty ? 'Flagged as evidence' : 'Flagged: ${item.flagReason}',
                            style: const TextStyle(color: Colors.orange, fontSize: 12),
                          ),
                      ],
                    ),
                  ),
                  Text('risk ${formatScore(item.riskScore)}', style: const TextStyle(color: Colors.grey, fontSize: 12)),
                ],
              ),
            ),
          if (ledger.loadingMore)
            const Padding(padding: EdgeInsets.all(8), child: Center(child: CircularProgressIndicator(color: AppColors.gold)))
          else if (ledger.hasMore)
            Center(
              child: TextButton(
                onPressed: () => context.read<LedgerProvider>().loadMore(),
                child: const Text('LOAD MORE', style: TextStyle(color: AppColors.gold, fontWeight: FontWeight.bold)),
              ),
            ),
        ],
      );
    }

    return Panel(
      title: 'Ledger',
      subtitle: pluralize(ledger.total, 'transfer'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Flagged only', style: TextStyle(color: Colors.white)),
            value: ledger.flaggedOnly,
            onChanged: (value) => context.read<LedgerProvider>().setFlaggedOnly(value),
          ),
          if (error != null) ErrorBanner(error, onRetry: () => context.read<LedgerProvider>().reload()),
          list,
        ],
      ),
    );
  }
}
