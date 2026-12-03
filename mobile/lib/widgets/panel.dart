import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// A bordered block with a title, for the sections of a screen.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.title, this.subtitle, this.trailing, required this.child});

  final String title;
  final String? subtitle;

  /// Shown at the right of the title (a badge, a button).
  final Widget? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final note = subtitle;
    final extra = trailing;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF111111),
        border: Border.all(color: const Color(0xFF2A2A2A)),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title.toUpperCase(), style: const TextStyle(color: AppColors.gold, fontSize: 14, fontWeight: FontWeight.bold, letterSpacing: 2)),
                    if (note != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(note, style: const TextStyle(color: Colors.grey, fontSize: 12))),
                  ],
                ),
              ),
              ?extra,
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}
