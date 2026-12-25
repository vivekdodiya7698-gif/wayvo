import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_tour_guide/core/maps/location_service.dart';
import 'package:smart_tour_guide/core/maps/map_providers.dart';
import 'package:smart_tour_guide/core/theme/app_colors.dart';
import 'package:smart_tour_guide/core/theme/app_theme.dart';
import 'package:smart_tour_guide/core/utils/temperature_utils.dart';
import 'package:smart_tour_guide/features/destinations/presentation/home_screen.dart';
import 'package:smart_tour_guide/features/weather/data/weather_model.dart';
import 'package:smart_tour_guide/features/weather/presentation/weather_details_screen.dart';
import 'package:smart_tour_guide/features/weather/presentation/weather_provider.dart';
import 'package:latlong2/latlong.dart';

class _ReadyGps extends GpsNotifier {
  @override
  GpsSnapshot build() => GpsSnapshot(
        status: LocationStatus.ready,
        position: const LatLng(23.0225, 72.5714),
        accuracyMeters: 10,
        locationName: 'Ahmedabad, Gujarat',
        timestamp: DateTime(2026, 12, 22, 13, 0),
      );
}

DestinationWeather _sampleTestWeather({
  double tempC = 46,
  String condition = 'Thunderstorm',
  int rainProbability = 90,
}) {
  return DestinationWeather.fromJson({
    'available': true,
    'isLive': false,
    'isCached': false,
    'isTestMode': true,
    'source': 'test_weather_simulation',
    'testSessionId': 'wt_test_1',
    'testActivatedBy': 'Super Admin',
    'testExpiresAt': DateTime(2026, 12, 22, 14, 0).toIso8601String(),
    'temperatureC': tempC,
    'feelsLikeC': tempC,
    'condition': condition,
    'description': '$condition (TEST MODE)',
    'humidity': 90,
    'windSpeedKmh': 62,
    'rainProbability': rainProbability,
    'visibilityMeters': 500,
    'alerts': [
      {
        'id': 'test:thunder:Ahmedabad',
        'type': 'thunderstorm',
        'severity': 'severe',
        'title': 'TEST: Thunderstorm Warning',
        'message': 'Simulated thunderstorm activity near Ahmedabad.',
        'recommendation': 'Test alert only.',
        'placeName': 'Ahmedabad',
      },
    ],
  });
}

void main() {
  test('Temperature color rules preserve Blue (<20), Green (20-40), Yellow (40-50), Orange (>=50)', () {
    expect(
      TemperatureUtils.getTemperatureStatus(15).color,
      AppColors.tempBlue,
    );
    expect(
      TemperatureUtils.getTemperatureStatus(28).color,
      AppColors.tempGreen,
    );
    expect(
      TemperatureUtils.getTemperatureStatus(46).category,
      TemperatureCategory.hot,
    );
    expect(
      TemperatureUtils.getTemperatureStatus(52).category,
      TemperatureCategory.extremeHeat,
    );
  });

  test('DestinationWeather parses TEST WEATHER MODE strictly separated from live weather', () {
    final testWeather = _sampleTestWeather();
    expect(testWeather.isTestMode, isTrue);
    expect(testWeather.isLive, isFalse);
    expect(testWeather.isCached, isFalse);
    expect(testWeather.sourceLabel, 'TEST WEATHER MODE');
    expect(testWeather.alerts.first.title, startsWith('TEST:'));
  });

  test('TestWeatherSessionController applies and resets test token cleanly', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final ctrl = container.read(testWeatherTokenProvider.notifier);
    ctrl.applyTestToken('abc123token');
    expect(container.read(testWeatherTokenProvider), 'abc123token');
    expect(
      container.read(weatherServiceProvider).activeTestWeatherToken,
      'abc123token',
    );

    ctrl.resetToLiveWeather();
    expect(container.read(testWeatherTokenProvider), isNull);
    expect(
      container.read(weatherServiceProvider).activeTestWeatherToken,
      isNull,
    );
  });

  testWidgets('HomeScreen and WeatherDetailsScreen clearly display TEST WEATHER MODE indicator', (
    tester,
  ) async {
    final simulated = _sampleTestWeather(tempC: 46, condition: 'Heavy Rain');

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          gpsProvider.overrideWith(_ReadyGps.new),
          currentGpsWeatherProvider.overrideWith((_) async => simulated),
          forecastWeatherProvider.overrideWith((ref, key) async => simulated),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const HomeScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('TEST WEATHER MODE'), findsOneWidget);
    expect(find.text('46°C'), findsOneWidget);

    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          gpsProvider.overrideWith(_ReadyGps.new),
          forecastWeatherProvider.overrideWith((ref, key) async => simulated),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const WeatherDetailsScreen(
            latitude: 23.0225,
            longitude: 72.5714,
            placeName: 'Ahmedabad',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('TEST WEATHER MODE — Simulated Data Only'), findsOneWidget);
    expect(find.textContaining('TEST: Thunderstorm Warning'), findsOneWidget);
  });
}
