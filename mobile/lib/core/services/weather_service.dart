import 'package:dio/dio.dart';
import '../network/api_client.dart';
import '../../features/weather/data/weather_model.dart';

class RouteWeatherStopRequest {
  const RouteWeatherStopRequest({
    required this.name,
    required this.latitude,
    required this.longitude,
    this.eta,
    this.destinationId,
  });

  final String name;
  final double latitude;
  final double longitude;
  final DateTime? eta;
  final String? destinationId;

  Map<String, dynamic> toJson() => {
        'name': name,
        'latitude': latitude,
        'longitude': longitude,
        if (eta != null) 'etaIso': eta!.toIso8601String(),
        if (destinationId != null && int.tryParse(destinationId!) != null)
          'destinationId': int.parse(destinationId!),
      };
}

class _CachedWeatherEntry {
  _CachedWeatherEntry(this.weather, this.cachedAt);
  final DestinationWeather weather;
  final DateTime cachedAt;
}

/// Fetches real coordinate-based OpenWeatherMap One Call weather strictly via
/// the WAYVO backend so private API keys are never exposed in Flutter code.
class WeatherService {
  WeatherService({Dio? dio}) : _dio = dio ?? ApiClient.instance.dio;

  final Dio _dio;
  final Map<String, _CachedWeatherEntry> _currentCache = {};
  final Map<String, _CachedWeatherEntry> _forecastCache = {};
  static const Duration _currentCacheTtl = Duration(minutes: 20);
  static const Duration _forecastCacheTtl = Duration(minutes: 60);
  String? _activeTestToken;

  void setTestWeatherToken(String? token) {
    final trimmed = token?.trim();
    _activeTestToken = (trimmed != null && trimmed.isNotEmpty) ? trimmed : null;
  }

  String? get activeTestWeatherToken => _activeTestToken;

  bool _isValidCoords(double lat, double lon) =>
      lat.isFinite &&
      lon.isFinite &&
      lat >= -90.0 &&
      lat <= 90.0 &&
      lon >= -180.0 &&
      lon <= 180.0;

  Future<DestinationWeather> getWeatherByCoordinates({
    required double latitude,
    required double longitude,
    String? placeName,
    bool forceRefresh = false,
  }) async {
    return _fetchByEndpoint(
      endpoint: '/weather/current',
      cache: _currentCache,
      ttl: _currentCacheTtl,
      latitude: latitude,
      longitude: longitude,
      placeName: placeName,
      forceRefresh: forceRefresh,
    );
  }

  Future<DestinationWeather> getForecastByCoordinates({
    required double latitude,
    required double longitude,
    String? placeName,
    bool forceRefresh = false,
  }) async {
    return _fetchByEndpoint(
      endpoint: '/weather/forecast',
      cache: _forecastCache,
      ttl: _forecastCacheTtl,
      latitude: latitude,
      longitude: longitude,
      placeName: placeName,
      forceRefresh: forceRefresh,
    );
  }

  Future<DestinationWeather> _fetchByEndpoint({
    required String endpoint,
    required Map<String, _CachedWeatherEntry> cache,
    required Duration ttl,
    required double latitude,
    required double longitude,
    String? placeName,
    bool forceRefresh = false,
  }) async {
    if (!_isValidCoords(latitude, longitude)) {
      return DestinationWeather.unavailable(
        reason: 'Invalid coordinates provided.',
        reasonCode: 'invalid_coordinates',
      );
    }

    final key = '${latitude.toStringAsFixed(2)},${longitude.toStringAsFixed(2)}';
    final existing = cache[key];
    // Never return stale live cache while a test weather token is attached.
    if (!forceRefresh &&
        _activeTestToken == null &&
        existing != null &&
        DateTime.now().difference(existing.cachedAt) < ttl) {
      return existing.weather;
    }

    try {
      final res = await _dio.get<Map<String, dynamic>>(
        endpoint,
        queryParameters: {
          'lat': latitude,
          'lon': longitude,
          if (placeName != null && placeName.isNotEmpty) 'name': placeName,
        },
        options: _activeTestToken != null
            ? Options(headers: {'X-Weather-Test-Token': _activeTestToken!})
            : null,
      );
      final data = res.data?['data'] as Map<String, dynamic>?;
      if (data == null) {
        return DestinationWeather.unavailable(
          reason: 'Empty response from weather backend',
        );
      }
      final weather = DestinationWeather.fromJson(data);
      // Strictly separate live cache from simulated TEST WEATHER MODE responses.
      if (weather.available && !weather.isTestMode) {
        cache[key] = _CachedWeatherEntry(weather, DateTime.now());
      }
      return weather;
    } on DioException catch (err) {
      final body = err.response?.data;
      if (body is Map<String, dynamic>) {
        final payload = body['data'];
        if (payload is Map<String, dynamic>) {
          return DestinationWeather.fromJson(payload);
        }
        final msg = body['message']?.toString();
        if (msg != null && msg.isNotEmpty) {
          final isLimit = err.response?.statusCode == 429 ||
              msg.toLowerCase().contains('daily api limit');
          return DestinationWeather.unavailable(
            reason: msg,
            dailyLimitReached: isLimit,
            reasonCode: isLimit ? 'daily_limit_reached' : 'backend_error',
          );
        }
      }

      if (err.type == DioExceptionType.connectionTimeout ||
          err.type == DioExceptionType.receiveTimeout ||
          err.type == DioExceptionType.sendTimeout) {
        return DestinationWeather.unavailable(
          reason: 'Weather service timed out. Please try again.',
          reasonCode: 'timeout',
        );
      }
      if (err.type == DioExceptionType.connectionError) {
        return DestinationWeather.unavailable(
          reason: 'No internet connection or backend unreachable.',
          reasonCode: 'network_error',
        );
      }
      return DestinationWeather.unavailable(
        reason: 'Unable to fetch live weather right now.',
        reasonCode: 'request_failed',
      );
    } catch (err) {
      return DestinationWeather.unavailable(
        reason: 'Unable to fetch live weather (${err.runtimeType}).',
      );
    }
  }

  Future<RouteWeatherReport> getWeatherAlongRoute({
    required List<RouteWeatherStopRequest> stops,
    WeatherAlertThresholds thresholds = const WeatherAlertThresholds(),
  }) async {
    if (stops.isEmpty) return RouteWeatherReport.empty();
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/weather/route',
        data: {
          'stops': stops.map((s) => s.toJson()).toList(),
          'thresholds': thresholds.toJson(),
        },
        options: _activeTestToken != null
            ? Options(headers: {'X-Weather-Test-Token': _activeTestToken!})
            : null,
      );
      final data = res.data?['data'] as Map<String, dynamic>?;
      if (data == null) return RouteWeatherReport.empty();
      return RouteWeatherReport.fromJson(data);
    } catch (_) {
      return RouteWeatherReport.empty();
    }
  }
}
