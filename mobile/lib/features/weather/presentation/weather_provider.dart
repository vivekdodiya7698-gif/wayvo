import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/maps/map_providers.dart';
import '../../../core/services/weather_service.dart';
import '../../../core/utils/location_formatter.dart';
import '../data/weather_model.dart';

class WeatherCoordKey {
  const WeatherCoordKey({
    required this.latitude,
    required this.longitude,
    this.placeName,
  });

  final double latitude;
  final double longitude;
  final String? placeName;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WeatherCoordKey &&
          latitude.toStringAsFixed(2) == other.latitude.toStringAsFixed(2) &&
          longitude.toStringAsFixed(2) == other.longitude.toStringAsFixed(2);

  @override
  int get hashCode =>
      Object.hash(latitude.toStringAsFixed(2), longitude.toStringAsFixed(2));
}

final weatherServiceProvider = Provider<WeatherService>(
  (ref) => WeatherService(),
);

class WeatherNotificationsEnabledNotifier extends Notifier<bool> {
  @override
  bool build() => true;

  void setEnabled(bool enabled) => state = enabled;
  void toggle() => state = !state;
}

final weatherNotificationsEnabledProvider =
    NotifierProvider<WeatherNotificationsEnabledNotifier, bool>(
  WeatherNotificationsEnabledNotifier.new,
);

class WeatherThresholdsNotifier extends Notifier<WeatherAlertThresholds> {
  @override
  WeatherAlertThresholds build() => const WeatherAlertThresholds();

  void update(WeatherAlertThresholds next) => state = next;
}

final weatherThresholdsProvider =
    NotifierProvider<WeatherThresholdsNotifier, WeatherAlertThresholds>(
  WeatherThresholdsNotifier.new,
);

/// Manages an opt-in developer/admin TEST WEATHER MODE token completely
/// isolated from production live weather caching.
class TestWeatherSessionController extends Notifier<String?> {
  @override
  String? build() => null;

  void applyTestToken(String token) {
    final clean = token.trim();
    if (clean.isEmpty) return;
    ref.read(weatherServiceProvider).setTestWeatherToken(clean);
    state = clean;
    ref.invalidate(currentGpsWeatherProvider);
    ref.invalidate(locationWeatherProvider);
    ref.invalidate(forecastWeatherProvider);
  }

  void resetToLiveWeather() {
    ref.read(weatherServiceProvider).setTestWeatherToken(null);
    state = null;
    ref.invalidate(currentGpsWeatherProvider);
    ref.invalidate(locationWeatherProvider);
    ref.invalidate(forecastWeatherProvider);
  }
}

final testWeatherTokenProvider =
    NotifierProvider<TestWeatherSessionController, String?>(
  TestWeatherSessionController.new,
);

/// Fetches live current weather for a specific set of coordinates via backend.
final locationWeatherProvider =
    FutureProvider.family<DestinationWeather, WeatherCoordKey>(
  (ref, key) async {
    final svc = ref.read(weatherServiceProvider);
    return svc.getWeatherByCoordinates(
      latitude: key.latitude,
      longitude: key.longitude,
      placeName: key.placeName,
    );
  },
);

/// Fetches 60-min cached One Call hourly/daily forecast + alerts for coordinates.
final forecastWeatherProvider =
    FutureProvider.family<DestinationWeather, WeatherCoordKey>(
  (ref, key) async {
    final svc = ref.read(weatherServiceProvider);
    return svc.getForecastByCoordinates(
      latitude: key.latitude,
      longitude: key.longitude,
      placeName: key.placeName,
    );
  },
);

/// Watches GPS coordinates and automatically loads live weather for current GPS.
final currentGpsWeatherProvider =
    FutureProvider<DestinationWeather?>((ref) async {
  final gps = ref.watch(gpsProvider);
  if (!gps.hasCoordinates || gps.position == null) return null;
  final svc = ref.read(weatherServiceProvider);
  return svc.getWeatherByCoordinates(
    latitude: gps.position!.latitude,
    longitude: gps.position!.longitude,
    placeName: LocationFormatter.formatLocationName(
      gps.locationName,
      fallback: 'Current Location',
    ),
  );
});

class RouteWeatherState {
  const RouteWeatherState({
    this.isLoading = false,
    this.report,
    this.error,
  });

  final bool isLoading;
  final RouteWeatherReport? report;
  final String? error;
}

class RouteWeatherNotifier extends Notifier<RouteWeatherState> {
  DateTime? _lastFetchAt;
  String? _lastSignature;

  @override
  RouteWeatherState build() => const RouteWeatherState();

  Future<void> refreshForStops(
    List<RouteWeatherStopRequest> stops, {
    bool force = false,
  }) async {
    if (stops.isEmpty) {
      state = const RouteWeatherState();
      return;
    }

    final signature = stops
        .map(
          (s) =>
              '${s.name}:${s.latitude.toStringAsFixed(2)},${s.longitude.toStringAsFixed(2)}',
        )
        .join('|');
    if (!force &&
        _lastSignature == signature &&
        _lastFetchAt != null &&
        DateTime.now().difference(_lastFetchAt!) < const Duration(minutes: 10)) {
      return;
    }

    state = RouteWeatherState(
      isLoading: true,
      report: state.report,
    );

    try {
      final svc = ref.read(weatherServiceProvider);
      final thresholds = ref.read(weatherThresholdsProvider);
      final report = await svc.getWeatherAlongRoute(
        stops: stops,
        thresholds: thresholds,
      );
      _lastFetchAt = DateTime.now();
      _lastSignature = signature;
      state = RouteWeatherState(isLoading: false, report: report);
    } catch (err) {
      state = RouteWeatherState(
        isLoading: false,
        report: state.report,
        error: 'Could not refresh route weather ($err).',
      );
    }
  }
}

final routeWeatherProvider =
    NotifierProvider<RouteWeatherNotifier, RouteWeatherState>(
  RouteWeatherNotifier.new,
);
