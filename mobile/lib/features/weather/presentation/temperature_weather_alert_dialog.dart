import 'package:material_ui/material_ui.dart';
import 'weather_alert_test_provider.dart';

/// Rounded, animated weather alert popup for both DEMO/TEST alerts and
/// threshold-triggered live temperature alerts.
///
/// Compatible with both light and dark themes; never alters the app's base theme.
class TemperatureWeatherAlertDialog extends StatelessWidget {
  const TemperatureWeatherAlertDialog({
    super.key,
    required this.info,
    required this.locationName,
    required this.timestamp,
    this.isTestAlert = true,
    this.onViewWeather,
  });

  final TemperatureAlertInfo info;
  final String locationName;
  final DateTime timestamp;
  final bool isTestAlert;
  final VoidCallback? onViewWeather;

  static Future<void> show(
    BuildContext context, {
    required double temperatureC,
    required String locationName,
    DateTime? timestamp,
    bool isTestAlert = true,
    VoidCallback? onViewWeather,
  }) {
    final info = TemperatureAlertInfo.fromTemperature(temperatureC);
    final dt = timestamp ?? DateTime.now();

    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss weather alert',
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 240),
      pageBuilder: (_, _, _) => TemperatureWeatherAlertDialog(
        info: info,
        locationName: locationName,
        timestamp: dt,
        isTestAlert: isTestAlert,
        onViewWeather: onViewWeather,
      ),
      transitionBuilder: (_, animation, _, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutBack,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.88, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  String _formatDateTime(DateTime dt) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final hh = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final mm = dt.minute.toString().padLeft(2, '0');
    final ampm = dt.hour >= 12 ? 'PM' : 'AM';
    return '${dt.day} ${months[dt.month - 1]} ${dt.year} • $hh:$mm $ampm';
  }

  String _formatTemp(double tempC) {
    return tempC % 1 == 0
        ? '${tempC.round()}°C'
        : '${tempC.toStringAsFixed(1)}°C';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final surface = isDark ? const Color(0xFF1E293B) : Colors.white;
    final subText = isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569);
    final cardTint =
        isDark ? info.color.withValues(alpha: 0.22) : info.backgroundColor;
    final borderTint = info.color.withValues(alpha: isDark ? 0.65 : 0.35);

    return Dialog(
      backgroundColor: surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Test/Live indicator badge
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: BoxDecoration(
                  color: info.color,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isTestAlert
                          ? Icons.science_rounded
                          : Icons.notifications_active_rounded,
                      size: 14,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      isTestAlert
                          ? 'DEMO / TEST ALERT'
                          : 'LIVE WEATHER ALERT',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Weather icon circle
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: cardTint,
                  shape: BoxShape.circle,
                  border: Border.all(color: borderTint, width: 1.5),
                ),
                child: Icon(info.icon, color: info.color, size: 38),
              ),
              const SizedBox(height: 14),

              // Title
              Text(
                info.alertTitle,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),

              // Temperature + Alert Colour row
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: cardTint,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: borderTint),
                ),
                child: Wrap(
                  alignment: WrapAlignment.spaceEvenly,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 14,
                  runSpacing: 8,
                  children: [
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          isTestAlert ? 'Test Temperature' : 'Temperature',
                          style: TextStyle(fontSize: 11, color: subText),
                        ),
                        Text(
                          _formatTemp(info.temperatureC),
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            color: info.color,
                          ),
                        ),
                      ],
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Alert Colour',
                          style: TextStyle(fontSize: 11, color: subText),
                        ),
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: info.color,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            info.colorLabel,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Condition',
                          style: TextStyle(fontSize: 11, color: subText),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          info.conditionLabel,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Warning Description
              Text(
                info.description,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontSize: 14.5,
                  height: 1.45,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 14),

              // Location & Date/Time metadata
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.06)
                      : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Icon(Icons.location_on_outlined,
                            size: 16, color: subText),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            locationName,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(Icons.schedule_rounded, size: 16, color: subText),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            _formatDateTime(timestamp),
                            style: TextStyle(fontSize: 12, color: subText),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // Actions: Close + View Weather
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 46),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text('Close'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () {
                        Navigator.of(context).pop();
                        onViewWeather?.call();
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: info.color,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 46),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(Icons.cloud_outlined, size: 18),
                      label: const Text('View Weather'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
