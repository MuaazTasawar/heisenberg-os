import 'package:material_ui/material_ui.dart';

import '../models/game.dart';
import '../theme.dart';

/// A small outlined label for a risk level: LOW, MEDIUM, HIGH or CRITICAL.
class RiskBadge extends StatelessWidget {
  const RiskBadge(this.level, {super.key});

  final RiskLevel level;

  @override
  Widget build(BuildContext context) {
    final color = riskColor(level);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      decoration: BoxDecoration(border: Border.all(color: color), borderRadius: BorderRadius.circular(999)),
      child: Text(
        riskLabel(level).toUpperCase(),
        style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 1),
      ),
    );
  }
}
