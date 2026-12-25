import 'package:material_ui/material_ui.dart';
import '../theme/app_colors.dart';
import '../utils/temperature_utils.dart';

/// Weather condition pill applying WAYVO's unified temperature colour system
/// alongside rain probability and weather icon.
class WeatherPill extends StatelessWidget {
  const WeatherPill({
    super.key,
    required this.tempC,
    required this.rainChance,
    required this.condition,
    this.useFahrenheit = false,
    this.showStatusLabel = false,
  });

  final int tempC;
  final int rainChance;
  final String condition;
  final bool useFahrenheit;
  final bool showStatusLabel;

  @override
  Widget build(BuildContext context) {
    final tempStatus = TemperatureUtils.getTemperatureStatus(tempC.toDouble());
    final isRainRisk = rainChance >= 60 ||
        condition.toLowerCase().contains('storm');
    final fgColor = isRainRisk ? AppColors.danger : tempStatus.color;
    final bgColor = isRainRisk ? AppColors.dangerLight : tempStatus.backgroundColor;
    final displayTemp = tempStatus.formatted(useFahrenheit: useFahrenheit);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(iconForCondition(condition), size: 15, color: fgColor),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              showStatusLabel
                  ? '$displayTemp (${tempStatus.status}) · $rainChance% rain'
                  : '$displayTemp · $rainChance% rain',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fgColor,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  static IconData iconForCondition(String condition) {
    final lower = condition.toLowerCase();
    if (lower.contains('storm') || lower.contains('thunder')) {
      return Icons.thunderstorm_rounded;
    }
    if (lower.contains('rain') || lower.contains('shower')) {
      return Icons.umbrella_rounded;
    }
    if (lower.contains('cloud') || lower.contains('overcast')) {
      return Icons.cloud_rounded;
    }
    if (lower.contains('wind')) {
      return Icons.air_rounded;
    }
    return Icons.wb_sunny_rounded;
  }
}
