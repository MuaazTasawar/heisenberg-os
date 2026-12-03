import 'dart:async';
import 'dart:math' as math;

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
import '../widgets/risk_badge.dart';

class EmpireScreen extends StatefulWidget {
  const EmpireScreen({super.key});

  @override
  State<EmpireScreen> createState() => _EmpireScreenState();
}

class _EmpireScreenState extends State<EmpireScreen> {
  // Set once the rules are known; the slider starts at the sweet spot.
  double? _effort;

  Timer? _debounce;
  int _adviceRequest = 0;
  CookAdvice? _advice;
  String? _adviceError;

  bool _cooking = false;
  String? _cookError;
  CookResult? _cookResult;

  bool _claiming = false;
  String? _claimError;
  Empire? _claimed;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final game = context.read<GameProvider>();
      if (game.state == null) game.load();
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _chooseEffort(double value, Rules rules) {
    setState(() => _effort = clampEffort(value, min: rules.minEffort, max: rules.maxEffort));
    // The advice follows the slider once it has stopped moving, not on every pixel.
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), _fetchAdvice);
  }

  Future<void> _fetchAdvice() async {
    final effort = _effort;
    if (effort == null || !mounted) return;
    final game = context.read<GameProvider>();
    final request = ++_adviceRequest;
    try {
      final advice = await game.advice(effort);
      if (!mounted || request != _adviceRequest) return;
      setState(() {
        _advice = advice;
        _adviceError = null;
      });
    } on ApiException catch (failure) {
      if (!mounted || request != _adviceRequest) return;
      setState(() => _adviceError = failure.message);
    }
  }

  Future<void> _cook(double effort) async {
    if (_cooking) return;
    final game = context.read<GameProvider>();
    setState(() {
      _cooking = true;
      _cookError = null;
    });
    try {
      final result = await game.cook(effort);
      if (!mounted) return;
      setState(() => _cookResult = result);
    } on ApiException catch (failure) {
      if (!mounted) return;
      setState(() => _cookError = failure.message);
    } finally {
      if (mounted) setState(() => _cooking = false);
    }
  }

  Future<void> _claim() async {
    if (_claiming) return;
    final game = context.read<GameProvider>();
    setState(() {
      _claiming = true;
      _claimError = null;
    });
    try {
      final empire = await game.claimTerritory();
      if (!mounted) return;
      setState(() => _claimed = empire);
    } on ApiException catch (failure) {
      if (!mounted) return;
      setState(() => _claimError = failure.message);
    } finally {
      if (mounted) setState(() => _claiming = false);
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
      if (_effort == null) {
        _effort = clampEffort(rules.optimalEffort, min: rules.minEffort, max: rules.maxEffort);
        WidgetsBinding.instance.addPostFrameCallback((_) => _fetchAdvice());
      }
      body = ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _CookPanel(
            empire: empire,
            rules: rules,
            effort: _effort!,
            advice: _advice,
            adviceError: _adviceError,
            cooking: _cooking,
            cookError: _cookError,
            result: _cookResult,
            onEffort: (value) => _chooseEffort(value, rules),
            onCook: () => _cook(_effort!),
          ),
          _TerritoryPanel(
            empire: empire,
            rules: rules,
            claiming: _claiming,
            error: _claimError,
            claimed: _claimed,
            onClaim: _claim,
          ),
        ],
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, title: const Text('The Cook Lab', style: TextStyle(color: AppColors.gold))),
      body: body,
    );
  }
}

class _CookPanel extends StatelessWidget {
  const _CookPanel({
    required this.empire,
    required this.rules,
    required this.effort,
    required this.advice,
    required this.adviceError,
    required this.cooking,
    required this.cookError,
    required this.result,
    required this.onEffort,
    required this.onCook,
  });

  final Empire empire;
  final Rules rules;
  final double effort;
  final CookAdvice? advice;
  final String? adviceError;
  final bool cooking;
  final String? cookError;
  final CookResult? result;
  final ValueChanged<double> onEffort;
  final VoidCallback onCook;

  @override
  Widget build(BuildContext context) {
    final heatAfter = math.min(100.0, empire.heatLevel + effort * rules.heatPerEffort);
    final capped = empire.heatLevel + effort * rules.heatPerEffort > 100;
    final shownAdvice = advice;
    final failure = cookError;
    final cooked = result;
    final steps = ((rules.maxEffort - rules.minEffort) * 10).round();

    return Panel(
      title: 'Cook a batch',
      subtitle: 'More effort means more product, but more heat',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Effort: ${formatNumber(effort, 1)}', style: const TextStyle(color: Colors.white, fontSize: 16)),
          Slider(
            value: effort,
            min: rules.minEffort,
            max: rules.maxEffort,
            divisions: steps > 0 ? steps : null,
            label: formatNumber(effort, 1),
            activeColor: AppColors.gold,
            onChanged: cooking ? null : onEffort,
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: cooking ? null : () => onEffort(rules.optimalEffort),
              child: Text('Use the sweet spot (${formatNumber(rules.optimalEffort, 2)})', style: const TextStyle(color: AppColors.gold)),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              Text('Heat ${formatNumber(empire.heatLevel, 1)} \u2192 ${formatNumber(heatAfter, 1)}', style: const TextStyle(color: Colors.white)),
              RiskBadge(riskFromScore(heatAfter)),
              if (capped) const Text('(heat stops at 100)', style: TextStyle(color: Colors.grey, fontSize: 12)),
            ],
          ),
          const SizedBox(height: 12),
          if (shownAdvice != null) ...[
            Text(
              'Expected yield ${formatKg(shownAdvice.predictedYield)}, worth about ${formatMoney(shownAdvice.predictedYield * rules.dirtyPerKg)} in dirty money.',
              style: const TextStyle(color: Colors.white),
            ),
            const SizedBox(height: 4),
            Text(
              'That is ${formatPercent(shownAdvice.efficiencyScore)} of the best batch (${formatKg(shownAdvice.optimalYield)} at effort ${formatNumber(shownAdvice.optimalEffort, 2)}). '
              'A best-effort batch would bring purity to ${formatPercent(shownAdvice.purityProjection, 1)}.',
              style: const TextStyle(color: Colors.grey),
            ),
            Text(shownAdvice.fromMl ? 'Machine-learning advice' : 'Built-in estimate', style: const TextStyle(color: Colors.grey, fontSize: 12)),
          ] else if (adviceError != null)
            const Text('Advice is unavailable right now, but you can still cook.', style: TextStyle(color: Colors.grey))
          else
            const Text('Working out what this batch would bring\u2026', style: TextStyle(color: Colors.grey)),
          const SizedBox(height: 16),
          if (failure != null) ErrorBanner(failure),
          if (cooked != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                'Batch cooked: +${formatKg(cooked.yieldGained)}, +${formatMoney(cooked.dirtyGained)} dirty money, '
                '+${formatNumber(cooked.heatAdded, 1)} heat, purity ${cooked.purityDelta >= 0 ? '+' : ''}${formatNumber(cooked.purityDelta, 2)}.',
                style: const TextStyle(color: Colors.green),
              ),
            ),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: cooking ? null : onCook,
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.gold, foregroundColor: Colors.black, padding: const EdgeInsets.symmetric(vertical: 16)),
              child: cooking
                  ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))
                  : const Text('START COOK', style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 2)),
            ),
          ),
        ],
      ),
    );
  }
}

class _TerritoryPanel extends StatelessWidget {
  const _TerritoryPanel({
    required this.empire,
    required this.rules,
    required this.claiming,
    required this.error,
    required this.claimed,
    required this.onClaim,
  });

  final Empire empire;
  final Rules rules;
  final bool claiming;
  final String? error;
  final Empire? claimed;
  final VoidCallback onClaim;

  @override
  Widget build(BuildContext context) {
    final status = territoryStatus(rules, empire);
    final failure = error;
    final taken = claimed;
    return Panel(
      title: 'Territory',
      subtitle: 'Each territory adds ${formatPercent(rules.territoryBonus * 100)} to your yield',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (status.atMax)
            Text('You hold the maximum of ${rules.maxTerritories} territories.', style: const TextStyle(color: Colors.white))
          else ...[
            Text(
              'The next territory costs ${formatMoney(status.cost)} in clean money. You hold ${empire.territoryCount} of ${rules.maxTerritories}.',
              style: const TextStyle(color: Colors.white),
            ),
            if (!status.affordable)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('You need ${formatMoney(status.shortfall)} more clean money.', style: const TextStyle(color: Colors.grey)),
              ),
          ],
          const SizedBox(height: 12),
          if (failure != null) ErrorBanner(failure),
          if (taken != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                'Territory claimed. You now hold ${taken.territoryCount}; your yield bonus is +${formatPercent(taken.territoryCount * rules.territoryBonus * 100)}.',
                style: const TextStyle(color: Colors.green),
              ),
            ),
          if (!status.atMax)
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: !status.affordable || claiming ? null : onClaim,
                style: ElevatedButton.styleFrom(backgroundColor: AppColors.gold, foregroundColor: Colors.black, padding: const EdgeInsets.symmetric(vertical: 14)),
                child: claiming
                    ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))
                    : Text('CLAIM FOR ${formatMoney(status.cost)}', style: const TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1)),
              ),
            ),
        ],
      ),
    );
  }
}
