import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_button.dart';
import '../../planner/data/tour_model.dart';
import '../../planner/presentation/tour_provider.dart';
import '../data/weather_model.dart';
import 'weather_provider.dart';

class WeatherAlertDialog extends ConsumerWidget {
  const WeatherAlertDialog({
    super.key,
    required this.stop,
    this.smartAlert,
  });

  final TourStop stop;
  final SmartWeatherAlert? smartAlert;

  static void show(
    BuildContext context, {
    required TourStop stop,
    SmartWeatherAlert? smartAlert,
  }) {
    showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (_) => WeatherAlertDialog(stop: stop, smartAlert: smartAlert),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dest = stop.destination;
    final thresholds = ref.watch(weatherThresholdsProvider);
    final liveWeather = ref
        .watch(
          locationWeatherProvider(
            WeatherCoordKey(
              latitude: stop.latitude,
              longitude: stop.longitude,
              placeName: stop.name,
            ),
          ),
        )
        .value;

    final effectiveWeather =
        (liveWeather != null && liveWeather.available) ? liveWeather : dest.weather;
    final alerts = effectiveWeather.evaluateAlerts(
      placeName: stop.name,
      thresholds: thresholds,
    );
    final activeAlert = smartAlert ?? (alerts.isNotEmpty ? alerts.first : null);
    final isSevere = activeAlert?.severity == AlertSeverity.severe ||
        stop.hasSevereWeatherWarning;
    final accentColor = isSevere ? AppColors.danger : AppColors.warning;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20),
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.warning_amber_rounded,
                color: accentColor,
                size: 40,
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: accentColor,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '${activeAlert?.severityLabel.toUpperCase() ?? (isSevere ? 'SEVERE' : 'WARNING')} ALERT',
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              activeAlert != null
                  ? '${activeAlert.title}\n(${stop.name})'
                  : 'Weather Advisory for ${stop.name}',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            Text(
              activeAlert?.message ??
                  effectiveWeather.alertBanner ??
                  'Adverse weather conditions expected at ${stop.name}.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.textSecondary,
                height: 1.45,
              ),
            ),
            if (activeAlert != null) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'Safety Recommendation: ${activeAlert.recommendation}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                'Safety Disclaimer: Weather conditions can shift quickly. Monitor local advisories before proceeding.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
              ),
            ),
            const SizedBox(height: 18),
            AppButton(
              label: 'Find Safe Alternative',
              icon: Icons.explore_rounded,
              onPressed: () {
                Navigator.of(context).pop();
                context.push('/nearby/${dest.id}');
              },
            ),
            const SizedBox(height: 10),
            AppButton(
              label: 'Skip this stop',
              variant: AppButtonVariant.danger,
              icon: Icons.skip_next_rounded,
              onPressed: () async {
                Navigator.of(context).pop();
                await ref.read(tourSessionProvider.notifier).skipStop(stop.id);
              },
            ),
            const SizedBox(height: 10),
            AppButton(
              label: 'Keep it',
              variant: AppButtonVariant.outlined,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }
}
