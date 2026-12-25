import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/maps/map_providers.dart';
import '../../../core/services/demo_siren_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/location_formatter.dart';
import '../../../core/widgets/app_card.dart';
import '../../auth/presentation/auth_provider.dart';
import 'temperature_weather_alert_dialog.dart';
import 'weather_alert_test_provider.dart';
import 'weather_provider.dart';

/// In-app Weather Alert Popup Testing screen (works 100% offline).
///
/// Uses strictly isolated `testTemperature` and `isWeatherTestMode` state and
/// never overwrites live weather API data (`actualTemperature`).
/// Exiting this screen automatically restores live weather mode.
class WeatherAlertTestingScreen extends ConsumerStatefulWidget {
  const WeatherAlertTestingScreen({
    super.key,
    this.initialLocationName,
    this.latitude,
    this.longitude,
  });

  final String? initialLocationName;
  final double? latitude;
  final double? longitude;

  @override
  ConsumerState<WeatherAlertTestingScreen> createState() =>
      _WeatherAlertTestingScreenState();
}

class _WeatherAlertTestingScreenState
    extends ConsumerState<WeatherAlertTestingScreen> {
  static const List<double> _presetTemps = [
    15,
    19,
    20,
    25,
    35,
    39,
    40,
    42,
    45,
    48,
    49,
    50,
    52,
    55,
  ];

  static const List<String> _conditionPresets = [
    'Sunny',
    'Partly Cloudy',
    'Cloudy',
    'Rain',
    'Heavy Rain',
    'Thunderstorm',
    'Storm',
    'Fog',
    'Snow',
  ];

  late final TextEditingController _tempCtrl;
  late final WeatherAlertTestController _testController;
  double _selectedTemp = 25;
  String _selectedCondition = 'Sunny';
  bool _isSirenPlaying = false;
  String? _inputError;

  @override
  void initState() {
    super.initState();
    _testController = ref.read(weatherAlertTestProvider.notifier);
    final current = ref.read(weatherAlertTestProvider);
    _selectedTemp = current.testTemperature;
    _tempCtrl = TextEditingController(
      text: _formatTempInput(_selectedTemp),
    );
    Future.microtask(() {
      if (!mounted) return;
      final live = ref.read(currentGpsWeatherProvider).value;
      _testController.syncActualTemperature(
        live != null && live.available ? live.temperatureC : null,
      );
      _testController.setTestTemperature(_selectedTemp);
    });
  }

  @override
  void dispose() {
    _tempCtrl.dispose();
    DemoSirenService.instance.stopSiren();
    // Always exit test mode and return cleanly to live weather data on close.
    Future.microtask(_testController.exitTestMode);
    super.dispose();
  }

  Future<void> _stopSiren() async {
    await DemoSirenService.instance.stopSiren();
    if (mounted) {
      setState(() => _isSirenPlaying = false);
    }
  }

  Future<void> _triggerEmergencySirenTest() async {
    if (_inputError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_inputError!)),
      );
      return;
    }
    if (_selectedTemp < 50) {
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Temperature of 50°C or above is required to activate the emergency siren test.',
          ),
          backgroundColor: Color(0xFFB45309),
        ),
      );
      return;
    }
    ScaffoldMessenger.of(context).clearSnackBars();

    final locationName = _resolveLocationName();
    final user = ref.read(authProvider).user;
    final actorLabel = user.email.isNotEmpty
        ? '${user.name} (${user.role})'
        : 'Local Tester';

    ref.read(weatherAlertTestProvider.notifier).recordTestAlert(
          tempC: _selectedTemp,
          userId: actorLabel,
          locationName: '$locationName [SIREN DEMO]',
        );

    setState(() => _isSirenPlaying = true);
    DemoSirenService.instance.startSiren();

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        backgroundColor: Theme.of(ctx).brightness == Brightness.dark
            ? const Color(0xFF2B1111)
            : const Color(0xFFFFF5F5),
        title: const Row(
          children: [
            Icon(Icons.campaign_rounded, color: Color(0xFFDC2626), size: 30),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'DEMO EMERGENCY SIREN',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFFDC2626),
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFDC2626),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${_formatTempInput(_selectedTemp)}°C • $_selectedCondition',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 20,
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'DEMO / TEST ALERT ONLY — Simulated extreme heat emergency siren is active on this device. No real emergency notifications were sent.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13.5, height: 1.4),
            ),
          ],
        ),
        actions: [
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () async {
                await _stopSiren();
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFDC2626),
                foregroundColor: Colors.white,
                minimumSize: const Size(double.infinity, 48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: const Icon(Icons.stop_circle_rounded),
              label: const Text(
                'STOP SIREN',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
      ),
    );
    await _stopSiren();
  }

  String _formatTempInput(double value) {
    return value % 1 == 0
        ? value.round().toString()
        : value.toStringAsFixed(1);
  }

  void _applyTemp(double tempC) {
    setState(() {
      _selectedTemp = tempC;
      _inputError = null;
      _tempCtrl.text = _formatTempInput(tempC);
    });
    ref.read(weatherAlertTestProvider.notifier).setTestTemperature(tempC);
  }

  void _onCustomInputChanged(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      setState(() => _inputError = 'Enter a temperature in °C');
      return;
    }
    final parsed = double.tryParse(trimmed);
    if (parsed == null || parsed.isNaN || parsed.isInfinite) {
      setState(() => _inputError = 'Enter a valid numeric temperature');
      return;
    }
    if (parsed < -50 || parsed > 80) {
      setState(() => _inputError = 'Enter a value between -50°C and 80°C');
      return;
    }
    setState(() {
      _selectedTemp = parsed;
      _inputError = null;
    });
    ref.read(weatherAlertTestProvider.notifier).setTestTemperature(parsed);
  }

  String _resolveLocationName() {
    if (widget.initialLocationName != null &&
        widget.initialLocationName!.trim().isNotEmpty) {
      return widget.initialLocationName!.trim();
    }
    final gps = ref.read(gpsProvider);
    if (gps.hasCoordinates) {
      return LocationFormatter.formatLocationName(
        gps.locationName,
        fallback: 'Current Location',
      );
    }
    return 'Demo Location (Offline Test)';
  }

  Future<void> _triggerAlertPopup({double? overrideTemp}) async {
    final temp = overrideTemp ?? _selectedTemp;
    if (overrideTemp == null && _inputError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_inputError!)),
      );
      return;
    }
    if (overrideTemp != null) {
      _applyTemp(overrideTemp);
    }

    final locationName = _resolveLocationName();
    final user = ref.read(authProvider).user;
    final actorLabel = user.email.isNotEmpty
        ? '${user.name} (${user.role})'
        : 'Local Tester';

    ref.read(weatherAlertTestProvider.notifier).recordTestAlert(
          tempC: temp,
          userId: actorLabel,
          locationName: locationName,
        );

    final gps = ref.read(gpsProvider);
    final navLat = widget.latitude ?? gps.position?.latitude;
    final navLng = widget.longitude ?? gps.position?.longitude;

    await TemperatureWeatherAlertDialog.show(
      context,
      temperatureC: temp,
      locationName: locationName,
      isTestAlert: true,
      onViewWeather: () {
        if (!mounted) return;
        if (navLat != null && navLng != null) {
          context.push(
            '/weather/coords?lat=$navLat&lon=$navLng&name=${Uri.encodeComponent(locationName)}',
          );
        } else {
          context.pop();
        }
      },
    );
  }

  String _formatRecordTime(DateTime dt) {
    final hh = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final mm = dt.minute.toString().padLeft(2, '0');
    final ampm = dt.hour >= 12 ? 'PM' : 'AM';
    return '${dt.day}/${dt.month}/${dt.year} $hh:$mm $ampm';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final testState = ref.watch(weatherAlertTestProvider);
    final info = TemperatureAlertInfo.fromTemperature(_selectedTemp);
    final liveTemp = testState.actualTemperature;
    final cardTint =
        isDark ? info.color.withValues(alpha: 0.22) : info.backgroundColor;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Test Weather Alerts'),
        actions: [
          TextButton.icon(
            onPressed: () {
              ref.read(weatherAlertTestProvider.notifier).exitTestMode();
              Navigator.of(context).pop();
            },
            icon: const Icon(Icons.restore_rounded, size: 18),
            label: const Text('Live Mode'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Mode indicator banner
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: info.color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: info.color.withValues(alpha: 0.45)),
            ),
            child: Row(
              children: [
                Icon(Icons.science_rounded, color: info.color),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'DEMO / TEST ALERT MODE (Offline Ready)',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: info.color,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        liveTemp != null
                            ? 'Actual live temp: ${_formatTempInput(liveTemp)}°C (untouched) • Test temp: ${_formatTempInput(_selectedTemp)}°C'
                            : 'Live weather untouched • No internet required to test popups.',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Live colour-coded preview card
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: cardTint,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: info.color.withValues(alpha: 0.5),
                width: 1.5,
              ),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: info.color.withValues(alpha: 0.16),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(info.icon, color: info.color, size: 32),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: info.color,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '${info.colorLabel} ALERT',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            info.alertTitle,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '${_formatTempInput(_selectedTemp)}°C',
                      style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w800,
                        color: info.color,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  info.description,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Custom temperature input + slider
          AppCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Custom Temperature (°C)',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _tempCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Enter temperature in °C',
                    hintText: 'e.g. 15, 25, 35, 42, 48, 52',
                    prefixIcon: Icon(Icons.thermostat_rounded, color: info.color),
                    suffixText: '°C',
                    errorText: _inputError,
                  ),
                  onChanged: _onCustomInputChanged,
                ),
                const SizedBox(height: 10),
                Slider(
                  value: _selectedTemp.clamp(15.0, 60.0),
                  min: 15,
                  max: 60,
                  divisions: 45,
                  activeColor: info.color,
                  label: '${_formatTempInput(_selectedTemp)}°C',
                  onChanged: _applyTemp,
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: _selectedCondition,
                  decoration: const InputDecoration(
                    labelText: 'Condition Preset',
                    prefixIcon: Icon(Icons.cloud_outlined),
                  ),
                  items: _conditionPresets
                      .map(
                        (c) => DropdownMenuItem(value: c, child: Text(c)),
                      )
                      .toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _selectedCondition = val);
                    }
                  },
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () => _triggerAlertPopup(),
                    style: FilledButton.styleFrom(
                      backgroundColor: info.color,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(double.infinity, 50),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: const Icon(Icons.notifications_active_rounded),
                    label: const Text(
                      'TEST WEATHER ALERT',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _triggerEmergencySirenTest,
                        style: FilledButton.styleFrom(
                          backgroundColor: _selectedTemp >= 50
                              ? const Color(0xFFDC2626)
                              : Colors.grey.shade600,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(Icons.campaign_rounded, size: 19),
                        label: const Text(
                          'TEST EMERGENCY SIREN',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: _stopSiren,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFDC2626),
                        side: BorderSide(
                          color: _isSirenPlaying
                              ? const Color(0xFFDC2626)
                              : Colors.grey.shade400,
                        ),
                        minimumSize: const Size(0, 48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(Icons.stop_circle_outlined, size: 18),
                      label: const Text(
                        'STOP SIREN',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Quick range test buttons
          AppCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Quick Test Buttons',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 2.35,
                  children: [
                    _QuickRangeButton(
                      label: 'Test Below 20°C',
                      subtitle: '15°C • BLUE',
                      color: AppColors.tempBlue,
                      onTap: () => _triggerAlertPopup(overrideTemp: 15),
                    ),
                    _QuickRangeButton(
                      label: 'Test 20°C–40°C',
                      subtitle: '25°C • GREEN',
                      color: AppColors.tempGreen,
                      onTap: () => _triggerAlertPopup(overrideTemp: 25),
                    ),
                    _QuickRangeButton(
                      label: 'Test 40°C–50°C',
                      subtitle: '42°C • YELLOW',
                      color: const Color(0xFFA16207),
                      onTap: () => _triggerAlertPopup(overrideTemp: 42),
                    ),
                    _QuickRangeButton(
                      label: 'Test Above 50°C',
                      subtitle: '52°C • ORANGE',
                      color: const Color(0xFFC2410C),
                      onTap: () => _triggerAlertPopup(overrideTemp: 52),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  'Preset & Boundary Temperatures',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _presetTemps.map((t) {
                    final tInfo = TemperatureAlertInfo.fromTemperature(t);
                    final selected = _selectedTemp == t;
                    return ActionChip(
                      avatar: CircleAvatar(
                        backgroundColor: tInfo.color,
                        radius: 6,
                      ),
                      backgroundColor: selected
                          ? tInfo.color.withValues(alpha: 0.18)
                          : null,
                      side: BorderSide(
                        color: selected
                            ? tInfo.color
                            : tInfo.color.withValues(alpha: 0.4),
                      ),
                      label: Text(
                        '${t.round()}°C',
                        style: TextStyle(
                          fontWeight:
                              selected ? FontWeight.w800 : FontWeight.w600,
                        ),
                      ),
                      onPressed: () => _triggerAlertPopup(overrideTemp: t),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Isolated test history
          AppCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Testing History (${testState.testHistory.length})',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (testState.testHistory.isNotEmpty)
                      TextButton(
                        onPressed: () => ref
                            .read(weatherAlertTestProvider.notifier)
                            .clearHistory(),
                        child: const Text('Clear'),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                if (testState.testHistory.isEmpty)
                  Text(
                    'No test alerts triggered yet. Test logs are stored separately and labelled "DEMO / TEST ALERT".',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  )
                else
                  ...testState.testHistory.map((r) {
                    final rInfo =
                        TemperatureAlertInfo.fromTemperature(r.testTemperature);
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.05)
                            : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: rInfo.color.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: rInfo.color,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '${_formatTempInput(r.testTemperature)}°C',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${r.alertCategory} (${r.colorLabel})',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12.5,
                                  ),
                                ),
                                Text(
                                  '${r.status} • ${r.userId} • ${_formatRecordTime(r.timestamp)}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: isDark
                                        ? const Color(0xFF94A3B8)
                                        : AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickRangeButton extends StatelessWidget {
  const _QuickRangeButton({
    required this.label,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });

  final String label;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: color.withValues(alpha: 0.5)),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: color.withValues(alpha: 0.9),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
