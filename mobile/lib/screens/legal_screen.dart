import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/game.dart';
import '../providers/legal_provider.dart';
import '../services/api_service.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../utils/validation.dart';
import '../widgets/error_banner.dart';
import '../widgets/panel.dart';
import '../widgets/risk_badge.dart';

class LegalScreen extends StatefulWidget {
  const LegalScreen({super.key});

  @override
  State<LegalScreen> createState() => _LegalScreenState();
}

class _LegalScreenState extends State<LegalScreen> {
  final TextEditingController _charge = TextEditingController();
  final TextEditingController _evidence = TextEditingController();
  final TextEditingController _situation = TextEditingController();

  Map<ConsultField, String> _errors = const <ConsultField, String>{};
  bool _submitted = false;
  bool _busy = false;
  String? _error;
  LegalCase? _answer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<LegalProvider>().reload();
    });
  }

  @override
  void dispose() {
    _charge.dispose();
    _evidence.dispose();
    _situation.dispose();
    super.dispose();
  }

  Map<ConsultField, String> _check() {
    return validateConsult(charge: _charge.text, evidence: _evidence.text, context: _situation.text);
  }

  Future<void> _consult() async {
    if (_busy) return;
    final errors = _check();
    setState(() {
      _submitted = true;
      _errors = errors;
      _error = null;
      _answer = null;
    });
    if (errors.isNotEmpty) return;

    final legal = context.read<LegalProvider>();
    setState(() => _busy = true);
    try {
      final saved = await legal.consult(charge: _charge.text, evidence: _evidence.text, situation: _situation.text);
      if (!mounted) return;
      setState(() {
        _answer = saved;
        _charge.clear();
        _evidence.clear();
        _situation.clear();
        _submitted = false;
        _errors = const <ConsultField, String>{};
      });
    } on ApiException catch (failure) {
      // Saul's own words, for example when he is not available.
      if (!mounted) return;
      setState(() => _error = failure.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final answer = _answer;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, title: const Text('Better Call Saul', style: TextStyle(color: AppColors.gold))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _form(),
          if (answer != null) _answerCard(answer),
          _cases(),
        ],
      ),
    );
  }

  Widget _counter(TextEditingController controller, int max) {
    final used = runeCount(controller.text.trim());
    return Align(
      alignment: Alignment.centerRight,
      child: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text('$used / $max', style: TextStyle(color: used > max ? AppColors.danger : Colors.grey, fontSize: 12)),
      ),
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String hint,
    required int max,
    required ConsultField field,
    int lines = 1,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: controller,
          enabled: !_busy,
          minLines: lines,
          maxLines: lines == 1 ? 1 : lines + 3,
          style: const TextStyle(color: Colors.white),
          decoration: appInput(hint, errorText: _submitted ? _errors[field] : null),
          onChanged: (_) => setState(() {
            if (_submitted) _errors = _check();
          }),
        ),
        _counter(controller, max),
      ],
    );
  }

  Widget _form() {
    final error = _error;
    return Panel(
      title: 'Ask Saul',
      subtitle: '505-503-4455 \u2014 I fight for you!',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _field(controller: _charge, hint: 'The charge', max: chargeMax, field: ConsultField.charge),
          const SizedBox(height: 8),
          _field(controller: _evidence, hint: 'Evidence against you (optional)', max: consultTextMax, field: ConsultField.evidence, lines: 3),
          const SizedBox(height: 8),
          _field(controller: _situation, hint: 'Your situation (optional)', max: consultTextMax, field: ConsultField.context, lines: 3),
          const SizedBox(height: 12),
          if (error != null) ErrorBanner(error),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _busy ? null : _consult,
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.gold, foregroundColor: Colors.black, padding: const EdgeInsets.symmetric(vertical: 14)),
              child: _busy
                  ? const Text('Saul is thinking\u2026', style: TextStyle(fontWeight: FontWeight.bold))
                  : const Text('CONSULT SAUL', style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 2)),
            ),
          ),
        ],
      ),
    );
  }

  Color _statusColor(CaseStatus status) {
    switch (status) {
      case CaseStatus.open:
        return AppColors.gold;
      case CaseStatus.dismissed:
        return Colors.green;
      case CaseStatus.convicted:
        return AppColors.danger;
    }
  }

  Widget _caseBody(LegalCase item) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (item.advice.isNotEmpty) ...[
          const Text('Advice', style: TextStyle(color: Colors.grey, fontSize: 12)),
          Text(item.advice, style: const TextStyle(color: Colors.white70, height: 1.5)),
          const SizedBox(height: 8),
        ],
        if (item.defense.isNotEmpty) ...[
          const Text('Defense', style: TextStyle(color: Colors.grey, fontSize: 12)),
          Text(item.defense, style: const TextStyle(color: Colors.white70, height: 1.5)),
          const SizedBox(height: 8),
        ],
        if (item.evidence.isNotEmpty) ...[
          const Text('Evidence you gave', style: TextStyle(color: Colors.grey, fontSize: 12)),
          Text(item.evidence, style: const TextStyle(color: Colors.white70, height: 1.5)),
        ],
      ],
    );
  }

  Widget _answerCard(LegalCase item) {
    return Panel(
      title: 'Saul says',
      subtitle: item.charge,
      trailing: RiskBadge(item.risk),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Severity ${item.severity} of 4 \u00b7 ${caseStatusLabel(item.status)}', style: const TextStyle(color: Colors.grey, fontSize: 12)),
          const SizedBox(height: 8),
          _caseBody(item),
        ],
      ),
    );
  }

  Widget _cases() {
    final legal = context.watch<LegalProvider>();
    final error = legal.error;

    Widget list;
    if (legal.loading && legal.items.isEmpty) {
      list = const Padding(padding: EdgeInsets.all(8), child: Center(child: CircularProgressIndicator(color: AppColors.gold)));
    } else if (legal.items.isEmpty) {
      list = const Text('No case files yet.', style: TextStyle(color: Colors.grey));
    } else {
      list = Column(
        children: [
          for (final item in legal.items)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              iconColor: AppColors.gold,
              collapsedIconColor: AppColors.gold,
              title: Text(item.charge, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              subtitle: Text(
                '${formatDate(item.createdAt)} \u00b7 ${caseStatusLabel(item.status)} \u00b7 ${riskLabel(item.risk)}',
                style: TextStyle(color: _statusColor(item.status), fontSize: 12),
              ),
              childrenPadding: const EdgeInsets.only(bottom: 12),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: [_caseBody(item)],
            ),
          if (legal.loadingMore)
            const Padding(padding: EdgeInsets.all(8), child: Center(child: CircularProgressIndicator(color: AppColors.gold)))
          else if (legal.hasMore)
            Center(
              child: TextButton(
                onPressed: () => context.read<LegalProvider>().loadMore(),
                child: const Text('LOAD MORE', style: TextStyle(color: AppColors.gold, fontWeight: FontWeight.bold)),
              ),
            ),
        ],
      );
    }

    return Panel(
      title: 'Case files',
      subtitle: pluralize(legal.total, 'case'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (error != null) ErrorBanner(error, onRetry: () => context.read<LegalProvider>().reload()),
          list,
        ],
      ),
    );
  }
}
