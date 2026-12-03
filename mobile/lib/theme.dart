import 'package:material_ui/material_ui.dart';

import 'models/game.dart';

/// The colours of the game, in one place.
class AppColors {
  const AppColors._();

  static const Color gold = Color(0xFFFFD700);
  static const Color danger = Color(0xFFE74C3C);
}

/// A text field in the style of the game; [errorText] shows what is wrong in red.
InputDecoration appInput(String hint, {String? errorText}) {
  return InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(color: Colors.grey),
    errorText: errorText,
    errorMaxLines: 3,
    enabledBorder: const OutlineInputBorder(borderSide: BorderSide(color: Colors.grey)),
    focusedBorder: const OutlineInputBorder(borderSide: BorderSide(color: AppColors.gold)),
    errorBorder: const OutlineInputBorder(borderSide: BorderSide(color: AppColors.danger)),
    focusedErrorBorder: const OutlineInputBorder(borderSide: BorderSide(color: AppColors.danger)),
    disabledBorder: const OutlineInputBorder(borderSide: BorderSide(color: Colors.white24)),
  );
}

ThemeData buildTheme() {
  return ThemeData(
    scaffoldBackgroundColor: Colors.black,
    colorScheme: const ColorScheme.dark(primary: AppColors.gold, secondary: AppColors.gold),
    textTheme: const TextTheme(bodyMedium: TextStyle(color: Colors.white)),
  );
}

/// The colour that goes with a risk level: green, gold, orange, red.
Color riskColor(RiskLevel level) {
  switch (level) {
    case RiskLevel.low:
      return const Color(0xFF27AE60);
    case RiskLevel.medium:
      return AppColors.gold;
    case RiskLevel.high:
      return const Color(0xFFE67E22);
    case RiskLevel.critical:
      return AppColors.danger;
  }
}
