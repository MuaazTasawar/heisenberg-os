import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/api_service.dart';
import '../theme.dart';

class LegalScreen extends StatefulWidget {
  const LegalScreen({super.key});

  @override
  State<LegalScreen> createState() => _LegalScreenState();
}

class _LegalScreenState extends State<LegalScreen> {
  final TextEditingController chargeCtrl = TextEditingController();
  final TextEditingController evidenceCtrl = TextEditingController();
  String advice = '';
  String? error;
  bool loading = false;

  @override
  void dispose() {
    chargeCtrl.dispose();
    evidenceCtrl.dispose();
    super.dispose();
  }

  Future<void> _consult() async {
    final charge = chargeCtrl.text.trim();
    if (charge.isEmpty) {
      setState(() => error = 'Describe the charge.');
      return;
    }
    final api = context.read<ApiService>();
    final evidence = evidenceCtrl.text.trim();
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final data = dataMap(await api.post('/legal/consult', <String, Object?>{
        'charge': charge,
        if (evidence.isNotEmpty) 'evidence': evidence,
        'player_context': 'Mobile user',
      }));
      final text = data['advice'];
      if (!mounted) return;
      setState(() => advice = text is String ? text : '');
    } on ApiException catch (failure) {
      // Saul's own words, for example when he is not available.
      if (!mounted) return;
      setState(() {
        error = failure.message;
        advice = '';
      });
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final failure = error;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, title: const Text('Better Call Saul', style: TextStyle(color: AppColors.gold))),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          const Text('505-503-4455 \u2014 I fight for you!', style: TextStyle(color: Colors.grey)),
          const SizedBox(height: 20),
          TextField(controller: chargeCtrl, style: const TextStyle(color: Colors.white), decoration: appInput('Charge')),
          const SizedBox(height: 12),
          TextField(controller: evidenceCtrl, maxLines: 3, style: const TextStyle(color: Colors.white), decoration: appInput('Evidence against you')),
          const SizedBox(height: 16),
          if (failure != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(failure, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.danger)),
            ),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: loading ? null : _consult,
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.gold, foregroundColor: Colors.black, padding: const EdgeInsets.symmetric(vertical: 16)),
              child: Text(loading ? 'Saul is thinking...' : 'CONSULT SAUL', style: const TextStyle(fontWeight: FontWeight.bold, letterSpacing: 2)),
            ),
          ),
          if (advice.isNotEmpty) ...[
            const SizedBox(height: 20),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(border: Border.all(color: const Color(0x80FFD700))),
              child: Text(advice, style: const TextStyle(color: Colors.white70, height: 1.6)),
            ),
          ],
        ]),
      ),
    );
  }
}
