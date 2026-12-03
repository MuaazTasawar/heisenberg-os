import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// What went wrong, in red, with a retry button when there is something to retry.
class ErrorBanner extends StatelessWidget {
  const ErrorBanner(this.message, {super.key, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final retry = onRetry;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0x1AE74C3C),
        border: Border.all(color: AppColors.danger),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        children: [
          Expanded(child: Text(message, style: const TextStyle(color: AppColors.danger))),
          if (retry != null) TextButton(onPressed: retry, child: const Text('RETRY', style: TextStyle(color: AppColors.gold, fontWeight: FontWeight.bold))),
        ],
      ),
    );
  }
}
