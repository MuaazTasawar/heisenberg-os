import 'package:material_ui/material_ui.dart';

import '../models/game.dart';
import '../theme.dart';
import '../utils/format.dart';

/// How close a front business is to a DEA raid (100 means raided), as a bar and in words.
class SuspicionBar extends StatelessWidget {
  const SuspicionBar(this.value, {super.key});

  final double value;

  @override
  Widget build(BuildContext context) {
    final shown = value.isFinite ? value.clamp(0, 100).toDouble() : 0.0;
    final level = riskFromScore(shown);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: shown / 100,
            minHeight: 8,
            backgroundColor: Colors.white12,
            color: riskColor(level),
          ),
        ),
        const SizedBox(height: 4),
        Text('${formatNumber(shown)} / 100 \u00b7 ${riskLabel(level)}', style: const TextStyle(color: Colors.grey, fontSize: 12)),
      ],
    );
  }
}
