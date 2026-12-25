import 'package:material_ui/material_ui.dart';

/// Canonical color palette for WAYVO.
abstract final class AppColors {
  // WAYVO official logo-matched blue, light-blue, white & deep-navy palette
  static const Color primary = Color(0xFF1E6BFF);
  static const Color primaryLight = Color(0xFFE6F0FF);
  static const Color accentLightBlue = Color(0xFF6BB8FF);
  static const Color navy = Color(0xFF0B162C);
  static const Color textSecondary = Color(0xFF4B6287);
  static const Color success = Color(0xFF179B4B);
  static const Color successLight = Color(0xFFE7F7EE);
  static const Color danger = Color(0xFFD92D35);
  static const Color dangerLight = Color(0xFFFDECEC);
  static const Color warning = Color(0xFFD97706);
  static const Color warningLight = Color(0xFFFEF3C7);
  static const Color background = Color(0xFFF2F7FF);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color border = Color(0xFFD4E3F8);

  // Temperature colour-coding constants (Section 7 of implement.txt)
  static const Color tempBlue = Color(0xFF1668E3); // < 20°C Cold
  static const Color tempGreen = Color(0xFF179B4B); // 20°C to <40°C Normal
  static const Color tempYellow = Color(0xFFEAB308); // 40°C to <50°C Hot
  static const Color tempOrange = Color(0xFFF97316); // >= 50°C Extreme Heat
}
