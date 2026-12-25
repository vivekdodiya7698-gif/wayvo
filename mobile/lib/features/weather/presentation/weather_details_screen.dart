import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/temperature_utils.dart';
import '../../../core/widgets/app_card.dart';
import '../../destinations/presentation/destinations_provider.dart';
import '../data/weather_model.dart';
import 'weather_provider.dart';

class WeatherDetailsScreen extends ConsumerWidget {
  const WeatherDetailsScreen({
    super.key,
    this.destinationId = '',
    this.latitude,
    this.longitude,
    this.placeName,
  });

  final String destinationId;
  final double? latitude;
  final double? longitude;
  final String? placeName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dest = destinationId.isNotEmpty
        ? ref.watch(destinationRepositoryProvider).getById(destinationId)
        : null;

    final resolvedLat = latitude ?? dest?.latitude;
    final resolvedLng = longitude ?? dest?.longitude;
    final resolvedName = (placeName != null && placeName!.isNotEmpty)
        ? placeName!
        : (dest?.name ?? 'Selected Location');

    if (resolvedLat == null || resolvedLng == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Weather Forecast')),
        body: const Center(
          child: Text('Destination coordinates are unavailable.'),
        ),
      );
    }

    final coordKey = WeatherCoordKey(
      latitude: resolvedLat,
      longitude: resolvedLng,
      placeName: resolvedName,
    );

    final liveAsync = ref.watch(forecastWeatherProvider(coordKey));
    final weather = liveAsync.value ??
        (liveAsync.isLoading ? null : DestinationWeather.unavailable());

    return Scaffold(
      appBar: AppBar(
        title: Text('$resolvedName Weather'),
        actions: [
          IconButton(
            tooltip: 'Test Weather Alerts',
            icon: const Icon(Icons.science_outlined),
            onPressed: () => context.push(
              '/weather-testing?lat=$resolvedLat&lon=$resolvedLng&name=${Uri.encodeComponent(resolvedName)}',
            ),
          ),
          IconButton(
            tooltip: 'Refresh forecast',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => ref.invalidate(forecastWeatherProvider(coordKey)),
          ),
        ],
      ),
      body: liveAsync.isLoading && weather == null
          ? const Center(child: CircularProgressIndicator())
          : weather == null || !weather.available
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          weather?.dailyLimitReached == true
                              ? Icons.hourglass_disabled_rounded
                              : Icons.cloud_off_rounded,
                          size: 56,
                          color: weather?.dailyLimitReached == true
                              ? AppColors.warning
                              : AppColors.textSecondary,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          weather?.dailyLimitReached == true
                              ? 'Daily Weather API Limit Reached'
                              : 'Live Weather Unavailable',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          weather?.errorMessage ??
                              'Weather data is temporarily unavailable offline or unconfigured.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: AppColors.textSecondary),
                        ),
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          onPressed: () => context.push(
                            '/weather-testing?lat=$resolvedLat&lon=$resolvedLng&name=${Uri.encodeComponent(resolvedName)}',
                          ),
                          icon: const Icon(Icons.science_outlined),
                          label: const Text('Test Weather Alerts'),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    // Hero summary card (colour-coded via shared TemperatureUtils thresholds)
                    Builder(
                      builder: (_) {
                        final tempStatus = TemperatureUtils.getTemperatureStatus(
                          weather.temperatureC,
                        );
                        final gradColors = weather.hasSevereAlert ||
                                weather.condition.toLowerCase().contains('thunder')
                            ? [AppColors.danger, const Color(0xFF4338CA)]
                            : weather.condition.toLowerCase().contains('rain')
                                ? [const Color(0xFF0284C7), const Color(0xFF0F172A)]
                                : switch (tempStatus.category) {
                                    TemperatureCategory.cold => [
                                        AppColors.tempBlue,
                                        AppColors.navy,
                                      ],
                                    TemperatureCategory.normal => [
                                        AppColors.tempGreen,
                                        const Color(0xFF065F46),
                                      ],
                                    TemperatureCategory.hot => [
                                        const Color(0xFFCA8A04),
                                        const Color(0xFF854D0E),
                                      ],
                                    TemperatureCategory.extremeHeat => [
                                        const Color(0xFFEA580C),
                                        const Color(0xFF9A3412),
                                      ],
                                    TemperatureCategory.unknown => [
                                        AppColors.primary,
                                        AppColors.navy,
                                      ],
                                  };
                        return Container(
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: gradColors,
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Column(
                        children: [
                          if (weather.isTestMode) ...[
                            Container(
                              width: double.infinity,
                              margin: const EdgeInsets.only(bottom: 12),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.22),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.55),
                                ),
                              ),
                              child: const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.science_rounded,
                                    color: Colors.white,
                                    size: 16,
                                  ),
                                  SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      'TEST WEATHER MODE — Simulated Data Only',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.3,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      resolvedName,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 20,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      '${weather.description} • Feels like ${weather.feelsLikeC.round()}°C',
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 13.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(weather.iconData, color: Colors.white, size: 50),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                '${weather.temperatureC.round()}°C',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 48,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white24,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    weather.temperatureStatusLabel,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              '${weather.sourceLabel} • ${weather.updatedAtLabel}',
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 11.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                      },
                    ),
                    const SizedBox(height: 12),
                    AppCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(
                          Icons.science_outlined,
                          color: AppColors.primary,
                        ),
                        title: const Text(
                          'Test Weather Alerts',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: const Text(
                          'Simulate Blue / Green / Yellow / Orange popups offline',
                          style: TextStyle(fontSize: 12),
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => context.push(
                          '/weather-testing?lat=$resolvedLat&lon=$resolvedLng&name=${Uri.encodeComponent(resolvedName)}',
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    if (weather.govAlerts.isNotEmpty) ...[
                      const Text(
                        'Official Government Weather Alerts',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ...weather.govAlerts.map(
                        (gov) => Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.dangerLight,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: AppColors.danger),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${gov.event} (${gov.senderName})',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.danger,
                                ),
                              ),
                              if (gov.description.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(gov.description),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],

                    if (weather.alerts.isNotEmpty) ...[
                      ...weather.alerts.map((alert) {
                        final color = alert.severity == AlertSeverity.severe
                            ? AppColors.danger
                            : (alert.severity == AlertSeverity.warning
                                ? AppColors.warning
                                : AppColors.primary);
                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: color),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.warning_amber_rounded, color: color),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${alert.severityLabel}: ${alert.title}',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: color,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(alert.message),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Safety tip: ${alert.recommendation}',
                                      style: const TextStyle(
                                        fontSize: 12,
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
                      }),
                      const SizedBox(height: 6),
                    ] else if (weather.govAlerts.isEmpty) ...[
                      AppCard(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: const [
                            Icon(
                              Icons.verified_user_outlined,
                              color: AppColors.success,
                              size: 20,
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'No active weather or government alerts reported for this location.',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],

                    // Metrics grid (Rain %, Humidity, Wind, Visibility)
                    Row(
                      children: [
                        Expanded(
                          child: _MetricCard(
                            icon: Icons.water_drop_rounded,
                            label: 'Rain Chance',
                            value: '${weather.rainProbability}%',
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _MetricCard(
                            icon: Icons.grain_rounded,
                            label: 'Humidity',
                            value: '${weather.humidity}%',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: _MetricCard(
                            icon: Icons.air_rounded,
                            label: 'Wind Speed',
                            value: '${weather.windSpeedKmh.round()} km/h',
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _MetricCard(
                            icon: Icons.visibility_rounded,
                            label: 'Visibility',
                            value:
                                '${(weather.visibilityMeters / 1000).toStringAsFixed(1)} km',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    if (weather.forecast.isNotEmpty) ...[
                      const Text(
                        'Hourly Forecast',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        height: 130,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: weather.forecast.take(16).length,
                          separatorBuilder: (_, _) => const SizedBox(width: 10),
                          itemBuilder: (_, i) {
                            final f = weather.forecast[i];
                            return AppCard(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    f.timeLabel,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    '${f.temperatureC.round()}°C',
                                    style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    f.condition,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                  Text(
                                    'Rain ${f.rainProbability}%',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: AppColors.navy,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 18),
                    ],

                    if (weather.dailyForecast.isNotEmpty) ...[
                      const Text(
                        'Daily Forecast',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
                      ...weather.dailyForecast.map(
                        (d) => Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            leading: const Icon(
                              Icons.calendar_today_rounded,
                              color: AppColors.primary,
                            ),
                            title: Text(
                              '${d.date} • ${d.condition}',
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle: Text(
                              'Rain ${d.rainProbabilityMax}% • Wind up to ${d.windSpeedMaxKmh.round()} km/h',
                            ),
                            trailing: Text(
                              '${d.tempMinC.round()}° / ${d.tempMaxC.round()}°C',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          Icon(icon, color: AppColors.primary),
          const SizedBox(height: 6),
          Text(
            value,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
