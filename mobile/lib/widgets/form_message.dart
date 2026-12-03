import 'package:material_ui/material_ui.dart';

/// A line of text above a form: what went wrong (red) or what the player should know (gold).
class FormMessage extends StatelessWidget {
  const FormMessage(this.text, {super.key, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(text, textAlign: TextAlign.center, style: TextStyle(color: color)),
    );
  }
}
