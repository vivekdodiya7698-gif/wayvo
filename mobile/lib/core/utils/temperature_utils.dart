import 'package:material_ui/material_ui.dart';
import '../theme/app_colors.dart';

enum TemperatureCategory { cold, normal, hot, extremeHeat, unknown }

class TemperatureStatus {
  const TemperatureStatus({
    required this.category,
    required this.status,
    required this.color,
    required this.backgroundColor,
    required this.temperature,
  });

  final TemperatureCategory category;
  final String status;
  final Color color;
  final Color backgroundColor;
  final double? temperature;

  String formatted({bool useFahrenheit = false}) {
    if (temperature == null) return '--';
    if (useFahrenheit) {
      return '${(temperature! * 9 / 5 + 32).round()}°F';
    }
    return '${temperature!.round()}°C';
  }
}

/// Reusable WAYVO temperature classification (Celsius).
/// - < 20°C         => BLUE   (Cold)
/// - 20°C to < 40°C => GREEN  (Normal)
/// - 40°C to < 50°C => YELLOW (Hot)
/// - >= 50°C        => ORANGE (Extreme Heat)
abstract final class TemperatureUtils {
  static TemperatureStatus getTemperatureStatus(double? temperature) {
    if (temperature == null || temperature.isNaN || temperature.isInfinite) {
      return const TemperatureStatus(
        category: TemperatureCategory.unknown,
        status: 'Unavailable',
        color: AppColors.textSecondary,
        backgroundColor: Color(0xFFF1F5F9),
        temperature: null,
      );
    }
    if (temperature < 20) {
      return TemperatureStatus(
        category: TemperatureCategory.cold,
        status: 'Cold',
        color: AppColors.tempBlue,
        backgroundColor: AppColors.primaryLight,
        temperature: temperature,
      );
    }
    if (temperature < 40) {
      return TemperatureStatus(
        category: TemperatureCategory.normal,
        status: 'Normal',
        color: AppColors.tempGreen,
        backgroundColor: AppColors.successLight,
        temperature: temperature,
      );
    }
    if (temperature < 50) {
      return TemperatureStatus(
        category: TemperatureCategory.hot,
        status: 'Hot',
        color: const Color(0xFFA16207),
        backgroundColor: const Color(0xFFFEF9C3),
        temperature: temperature,
      );
    }
    return TemperatureStatus(
      category: TemperatureCategory.extremeHeat,
      status: 'Extreme Heat',
      color: const Color(0xFFC2410C),
      backgroundColor: const Color(0xFFFFEDD5),
      temperature: temperature,
    );
  }
}

/// Condition-adaptive card visual styles (never alters the overall app theme).
class WeatherCardVisualStyle {
  const WeatherCardVisualStyle({
    required this.gradientColors,
    required this.accentColor,
  });

  final List<Color> gradientColors;
  final Color accentColor;

  static WeatherCardVisualStyle forCondition(String condition, double? tempC) {
    final lower = condition.toLowerCase();
    if (lower.contains('thunder') || lower.contains('storm')) {
      return const WeatherCardVisualStyle(
        gradientColors: [Color(0xFFE0E7FF), Color(0xFFC7D2FE)],
        accentColor: Color(0xFF4338CA),
      );
    }
    if (lower.contains('rain') || lower.contains('drizzle') || lower.contains('shower')) {
      return const WeatherCardVisualStyle(
        gradientColors: [Color(0xFFE0F2FE), Color(0xFFBAE6FD)],
        accentColor: Color(0xFF0369A1),
      );
    }
    if (lower.contains('fog') || lower.contains('mist') || lower.contains('haze')) {
      return const WeatherCardVisualStyle(
        gradientColors: [Color(0xFFF1F5F9), Color(0xFFE2E8F0)],
        accentColor: Color(0xFF475569),
      );
    }
    if (lower.contains('cloud') || lower.contains('overcast')) {
      return const WeatherCardVisualStyle(
        gradientColors: [Color(0xFFF8FAFC), Color(0xFFE2E8F0)],
        accentColor: Color(0xFF334155),
      );
    }
    final status = TemperatureUtils.getTemperatureStatus(tempC);
    return WeatherCardVisualStyle(
      gradientColors: [
        status.backgroundColor,
        Colors.white,
      ],
      accentColor: status.color,
    );
  }
}
