import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/temperature_utils.dart';

/// Resolved colour-coded alert metadata for a temperature in Celsius.
/// Thresholds match [TemperatureUtils] exactly:
/// - `< 20°C`         -> BLUE
/// - `20°C to < 40°C` -> GREEN
/// - `40°C to < 50°C` -> YELLOW
/// - `>= 50°C`        -> ORANGE
class TemperatureAlertInfo {
  const TemperatureAlertInfo({
    required this.category,
    required this.colorLabel,
    required this.alertTitle,
    required this.conditionLabel,
    required this.description,
    required this.color,
    required this.backgroundColor,
    required this.icon,
    required this.temperatureC,
  });

  final TemperatureCategory category;
  final String colorLabel;
  final String alertTitle;
  final String conditionLabel;
  final String description;
  final Color color;
  final Color backgroundColor;
  final IconData icon;
  final double temperatureC;

  static TemperatureAlertInfo fromTemperature(double tempC) {
    final status = TemperatureUtils.getTemperatureStatus(tempC);
    return switch (status.category) {
      TemperatureCategory.cold => TemperatureAlertInfo(
          category: TemperatureCategory.cold,
          colorLabel: 'BLUE',
          alertTitle: 'Cool Weather Alert',
          conditionLabel: 'Cool Weather',
          description: 'Cool Weather – Temperature is below 20°C.',
          color: AppColors.tempBlue,
          backgroundColor: AppColors.primaryLight,
          icon: Icons.ac_unit_rounded,
          temperatureC: tempC,
        ),
      TemperatureCategory.normal => TemperatureAlertInfo(
          category: TemperatureCategory.normal,
          colorLabel: 'GREEN',
          alertTitle: 'Normal Weather Alert',
          conditionLabel: 'Normal Weather',
          description:
              'Normal Weather – Temperature is within the normal range.',
          color: AppColors.tempGreen,
          backgroundColor: AppColors.successLight,
          icon: Icons.wb_sunny_rounded,
          temperatureC: tempC,
        ),
      TemperatureCategory.hot => TemperatureAlertInfo(
          category: TemperatureCategory.hot,
          colorLabel: 'YELLOW',
          alertTitle: 'High Temperature Alert',
          conditionLabel: 'High Temperature',
          description:
              'High Temperature Alert – Stay hydrated and avoid excessive heat exposure.',
          color: const Color(0xFFA16207),
          backgroundColor: const Color(0xFFFEF9C3),
          icon: Icons.thermostat_rounded,
          temperatureC: tempC,
        ),
      TemperatureCategory.extremeHeat => TemperatureAlertInfo(
          category: TemperatureCategory.extremeHeat,
          colorLabel: 'ORANGE',
          alertTitle: 'Extreme Heat Alert',
          conditionLabel: 'Extreme Heat',
          description:
              'Extreme Heat Alert – Avoid prolonged outdoor activities and drink sufficient water.',
          color: const Color(0xFFC2410C),
          backgroundColor: const Color(0xFFFFEDD5),
          icon: Icons.local_fire_department_rounded,
          temperatureC: tempC,
        ),
      TemperatureCategory.unknown => TemperatureAlertInfo(
          category: TemperatureCategory.unknown,
          colorLabel: 'GREY',
          alertTitle: 'Weather Unavailable',
          conditionLabel: 'Unavailable',
          description: 'Temperature data is currently unavailable.',
          color: AppColors.textSecondary,
          backgroundColor: const Color(0xFFF1F5F9),
          icon: Icons.cloud_off_rounded,
          temperatureC: tempC,
        ),
    };
  }
}

/// A DEMO / TEST ALERT log entry stored strictly separate from real alerts.
class WeatherAlertTestRecord {
  const WeatherAlertTestRecord({
    required this.id,
    required this.testTemperature,
    required this.alertCategory,
    required this.colorLabel,
    required this.userId,
    required this.timestamp,
    required this.locationName,
    this.status = 'DEMO / TEST ALERT',
  });

  final String id;
  final double testTemperature;
  final String alertCategory;
  final String colorLabel;
  final String userId;
  final DateTime timestamp;
  final String locationName;
  final String status;
}

/// Holds isolated weather testing state so test values NEVER overwrite
/// real live weather readings (`actualTemperature`).
class WeatherAlertTestState {
  const WeatherAlertTestState({
    this.actualTemperature,
    this.testTemperature = 25,
    this.isWeatherTestMode = false,
    this.testHistory = const [],
    this.shownLiveAlertSignatures = const {},
  });

  final double? actualTemperature;
  final double testTemperature;
  final bool isWeatherTestMode;
  final List<WeatherAlertTestRecord> testHistory;
  final Set<String> shownLiveAlertSignatures;

  WeatherAlertTestState copyWith({
    double? actualTemperature,
    bool clearActualTemperature = false,
    double? testTemperature,
    bool? isWeatherTestMode,
    List<WeatherAlertTestRecord>? testHistory,
    Set<String>? shownLiveAlertSignatures,
  }) {
    return WeatherAlertTestState(
      actualTemperature: clearActualTemperature
          ? null
          : (actualTemperature ?? this.actualTemperature),
      testTemperature: testTemperature ?? this.testTemperature,
      isWeatherTestMode: isWeatherTestMode ?? this.isWeatherTestMode,
      testHistory: testHistory ?? this.testHistory,
      shownLiveAlertSignatures:
          shownLiveAlertSignatures ?? this.shownLiveAlertSignatures,
    );
  }
}

class WeatherAlertTestController extends Notifier<WeatherAlertTestState> {
  @override
  WeatherAlertTestState build() => const WeatherAlertTestState();

  /// Updates the read-only snapshot of the real live weather temperature
  /// without touching `testTemperature`.
  void syncActualTemperature(double? tempC) {
    if (tempC == state.actualTemperature) return;
    state = state.copyWith(
      actualTemperature: tempC,
      clearActualTemperature: tempC == null,
    );
  }

  /// Sets the isolated simulated temperature used inside the Testing Screen.
  void setTestTemperature(double tempC) {
    state = state.copyWith(
      testTemperature: tempC,
      isWeatherTestMode: true,
    );
  }

  /// Records a DEMO / TEST ALERT entry in the separate test history list.
  WeatherAlertTestRecord recordTestAlert({
    required double tempC,
    required String userId,
    required String locationName,
  }) {
    final info = TemperatureAlertInfo.fromTemperature(tempC);
    final record = WeatherAlertTestRecord(
      id: 'test_${DateTime.now().microsecondsSinceEpoch}',
      testTemperature: tempC,
      alertCategory: info.alertTitle,
      colorLabel: info.colorLabel,
      userId: userId,
      timestamp: DateTime.now(),
      locationName: locationName,
      status: 'DEMO / TEST ALERT',
    );
    state = state.copyWith(
      testTemperature: tempC,
      isWeatherTestMode: true,
      testHistory: [record, ...state.testHistory].take(50).toList(),
    );
    return record;
  }

  /// Marks a real live weather alert signature as displayed so the same alert
  /// popup is not shown repeatedly.
  bool tryMarkLiveAlertShown(String signature) {
    if (state.shownLiveAlertSignatures.contains(signature)) {
      return false;
    }
    state = state.copyWith(
      shownLiveAlertSignatures: {...state.shownLiveAlertSignatures, signature},
    );
    return true;
  }

  /// Exits Weather Test Mode and restores live weather display cleanly.
  void exitTestMode() {
    if (!state.isWeatherTestMode) return;
    state = state.copyWith(isWeatherTestMode: false);
  }

  void clearHistory() {
    state = state.copyWith(testHistory: const []);
  }
}

final weatherAlertTestProvider =
    NotifierProvider<WeatherAlertTestController, WeatherAlertTestState>(
  WeatherAlertTestController.new,
);
