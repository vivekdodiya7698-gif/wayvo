import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/theme/app_colors.dart';
import '../data/weather_model.dart';
import 'weather_provider.dart';

class WeatherAlongRouteSheet extends ConsumerWidget {
  const WeatherAlongRouteSheet({super.key});

  static void show(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const WeatherAlongRouteSheet(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rw = ref.watch(routeWeatherProvider);
    final report = rw.report;
    final notifyEnabled = ref.watch(weatherNotificationsEnabledProvider);

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.78,
      ),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 10),
          Container(
            width: 44,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.border,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Row(
              children: [
                const Icon(Icons.thunderstorm_rounded,
                    color: AppColors.primary),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Weather Along Route',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                ),
                FilterChip(
                  selected: notifyEnabled,
                  label: Text(notifyEnabled ? 'Alerts On' : 'Alerts Off'),
                  onSelected: (val) => ref
                      .read(weatherNotificationsEnabledProvider.notifier)
                      .setEnabled(val),
                ),
              ],
            ),
          ),
          if (report != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Text(
                    'Updated ${_formatTime(report.updatedAt)} • Forecast matched to ETA where available',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          const Divider(height: 16),
          Expanded(
            child: rw.isLoading && report == null
                ? const Center(child: CircularProgressIndicator())
                : report == null || !report.available
                    ? const Center(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Text(
                            'Weather data is temporarily unavailable. Please ensure backend connectivity and try again.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: AppColors.textSecondary),
                          ),
                        ),
                      )
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                        children: [
                          if (report.alerts.isNotEmpty) ...[
                            ...report.alerts.map(_AlertBannerTile.new),
                            const SizedBox(height: 12),
                          ],
                          ...report.stops.map((stop) => _RouteStopCard(stop)),
                        ],
                      ),
          ),
        ],
      ),
    );
  }

  static String _formatTime(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }
}

class _AlertBannerTile extends StatelessWidget {
  const _AlertBannerTile(this.alert);
  final SmartWeatherAlert alert;

  @override
  Widget build(BuildContext context) {
    final isSevere = alert.severity == AlertSeverity.severe;
    final isWarning = alert.severity == AlertSeverity.warning;
    final color = isSevere
        ? AppColors.danger
        : (isWarning ? AppColors.warning : AppColors.primary);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isSevere
                ? Icons.warning_amber_rounded
                : Icons.info_outline_rounded,
            color: color,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        alert.severityLabel.toUpperCase(),
                        style: const TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${alert.title} • ${alert.placeName}',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: color,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(alert.message, style: const TextStyle(fontSize: 12.5)),
                const SizedBox(height: 3),
                Text(
                  'Safety tip: ${alert.recommendation}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RouteStopCard extends StatelessWidget {
  const _RouteStopCard(this.stop);
  final RouteStopWeather stop;

  @override
  Widget build(BuildContext context) {
    final w = stop.weather;
    final hasAlert = stop.alerts.any(
      (a) => a.severity != AlertSeverity.informational,
    );
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  w.iconData,
                  color: hasAlert ? AppColors.danger : AppColors.primary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        stop.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      Text(
                        stop.forecastMatchedForEta &&
                                stop.forecastTimestamp != null
                            ? 'ETA forecast: ${stop.forecastTimestamp}'
                            : 'Current conditions (${w.sourceLabel})',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                if (w.available)
                  Text(
                    '${w.temperatureC.round()}°C',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  )
                else
                  const Text(
                    'N/A',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
              ],
            ),
            if (w.available) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _MiniChip(w.condition),
                  _MiniChip('Rain ${w.rainProbability}%'),
                  _MiniChip('Wind ${w.windSpeedKmh.round()} km/h'),
                  _MiniChip(
                    'Vis ${(w.visibilityMeters / 1000).toStringAsFixed(1)} km',
                  ),
                ],
              ),
              if (stop.alerts.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  '⚠ ${stop.alerts.first.title}: ${stop.alerts.first.recommendation}',
                  style: TextStyle(
                    fontSize: 12,
                    color: stop.alerts.first.severity == AlertSeverity.severe
                        ? AppColors.danger
                        : AppColors.warning,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _MiniChip extends StatelessWidget {
  const _MiniChip(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: AppColors.navy,
        ),
      ),
    );
  }
}
