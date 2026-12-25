import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:smart_tour_guide/core/maps/location_service.dart';
import 'package:smart_tour_guide/core/maps/map_providers.dart';
import 'package:smart_tour_guide/core/maps/routing_service.dart';
import 'package:smart_tour_guide/core/services/notification_service.dart';
import 'package:smart_tour_guide/core/services/weather_service.dart';
import 'package:smart_tour_guide/features/destinations/data/destination_model.dart';
import 'package:smart_tour_guide/features/planner/data/tour_model.dart';
import 'package:smart_tour_guide/features/planner/presentation/navigation_provider.dart';
import 'package:smart_tour_guide/features/planner/presentation/tour_provider.dart';
import 'package:smart_tour_guide/features/weather/data/weather_model.dart';

class _WorldwideFakeRoutingService implements RoutingService {
  int routeCalls = 0;
  LatLng? lastOrigin;

  @override
  Future<RouteCalculationResult> calculateRoute(
    List<LatLng> waypoints, {
    bool alternatives = true,
    bool steps = true,
  }) async {
    routeCalls += 1;
    lastOrigin = waypoints.first;
    final legList = <RouteLeg>[];
    var totalDist = 0.0;
    const distCalc = Distance();
    for (var i = 0; i < waypoints.length - 1; i += 1) {
      final d = distCalc.as(LengthUnit.Meter, waypoints[i], waypoints[i + 1]);
      totalDist += d;
      legList.add(
        RouteLeg(
          distanceMeters: d,
          durationSeconds: d / 16.0,
          steps: [
            RouteStep(
              instruction: 'Turn right onto Highway ${i + 1}',
              name: 'Highway ${i + 1}',
              distanceMeters: d * 0.5,
              durationSeconds: (d / 16.0) * 0.5,
              maneuverType: 'turn',
              maneuverModifier: 'right',
              maneuverLocation: waypoints[i],
            ),
            RouteStep(
              instruction: 'Arrive at your destination',
              name: '',
              distanceMeters: d * 0.5,
              durationSeconds: (d / 16.0) * 0.5,
              maneuverType: 'arrive',
              maneuverModifier: '',
              maneuverLocation: waypoints[i + 1],
            ),
          ],
        ),
      );
    }
    final primary = RouteOption(
      index: 0,
      distanceMeters: totalDist,
      durationSeconds: totalDist / 16.0,
      polylinePoints: waypoints,
      legs: legList,
    );
    return RouteCalculationResult(
      primary: primary,
      alternatives: const [],
    );
  }

  @override
  Future<OptimizedOrderResult> optimizeTripWaypoints(
    List<LatLng> waypoints, {
    bool fixFirst = true,
    bool fixLast = false,
  }) async {
    final res = await calculateRoute(waypoints, alternatives: false);
    return OptimizedOrderResult(
      orderedIndices: [for (var i = 0; i < waypoints.length; i++) i],
      route: res.primary,
      source: 'mock',
    );
  }
}

Destination _place(String id, String name, String city, double lat, double lng) {
  return Destination(
    id: id,
    name: name,
    city: city,
    stateName: '',
    district: city,
    address: '$name, $city',
    category: 'Landmark',
    rating: 4.5,
    description: '$name ($city)',
    imageUrl: '',
    latitude: lat,
    longitude: lng,
    isIndoor: false,
    openingHours: 'Open 24h',
    isClosedToday: false,
    adultPriceInr: 0,
    childPriceInr: 0,
    visitMinutes: 60,
    weather: const DestinationWeather(
      tempC: 24,
      rainChance: 10,
      humidity: 50,
      windKmh: 12,
      cloudCover: 20,
      condition: 'Clear',
      updatedAtLabel: 'Test',
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Worldwide routes support India, UK, USA, Japan & Australia coordinates', () async {
    final fakeRouting = _WorldwideFakeRoutingService();
    final container = ProviderContainer(
      overrides: [
        routingServiceProvider.overrideWithValue(fakeRouting),
      ],
    );
    addTearDown(container.dispose);

    final corridors = <(Destination, Destination)>[
      (
        _place('ahm', 'Ahmedabad', 'Ahmedabad', 23.0225, 72.5714),
        _place('bom', 'Mumbai', 'Mumbai', 19.0760, 72.8777),
      ),
      (
        _place('lon', 'London', 'London', 51.5074, -0.1278),
        _place('man', 'Manchester', 'Manchester', 53.4808, -2.2426),
      ),
      (
        _place('nyc', 'New York', 'New York', 40.7128, -74.0060),
        _place('was', 'Washington DC', 'Washington', 38.9072, -77.0369),
      ),
      (
        _place('tyo', 'Tokyo', 'Tokyo', 35.6762, 139.6503),
        _place('osa', 'Osaka', 'Osaka', 34.6937, 135.5023),
      ),
      (
        _place('syd', 'Sydney', 'Sydney', -33.8688, 151.2093),
        _place('mel', 'Melbourne', 'Melbourne', -37.8136, 144.9631),
      ),
    ];

    for (final (origin, dest) in corridors) {
      container.read(startPointProvider.notifier).setStartPoint(
            name: origin.name,
            latitude: origin.latitude,
            longitude: origin.longitude,
          );
      container.read(tourSessionProvider.notifier).startTourWithDestinations(
            [origin, dest],
            fetchOsrm: false,
            optimizeStopOrder: false,
            enforceCatalogRestriction: false,
          );
      await container.read(tourSessionProvider.notifier).recalculateActiveRoute();
      final tour = container.read(tourSessionProvider).activeTour!;
      expect(tour.stops.length, 2);
      expect(tour.totalKm, greaterThan(150.0));
      expect(tour.navigationSteps, isNotEmpty);
      expect(tour.navigationSteps.first.instruction, contains('Turn right'));
    }
  });

  test('Live Navigation handles GPS movement, turn distance, off-route rerouting, arrival & Pause/Resume/End', () async {
    final fakeRouting = _WorldwideFakeRoutingService();
    final container = ProviderContainer(
      overrides: [
        routingServiceProvider.overrideWithValue(fakeRouting),
      ],
    );
    addTearDown(container.dispose);

    final stopA = _place('s1', 'Stop A', 'London', 51.5150, -0.1000);
    final stopB = _place('s2', 'Stop B', 'London', 51.5250, -0.0800);

    container.read(startPointProvider.notifier).setStartPoint(
          name: 'Origin',
          latitude: 51.5000,
          longitude: -0.1000,
        );
    container.read(tourSessionProvider.notifier).startTourWithDestinations(
          [stopA, stopB],
          fetchOsrm: false,
          optimizeStopOrder: false,
          enforceCatalogRestriction: false,
        );
    await container.read(tourSessionProvider.notifier).recalculateActiveRoute();

    final initialCalls = fakeRouting.routeCalls;
    final navCtrl = container.read(navigationProvider.notifier);

    // 1. Move along route (on route)
    await navCtrl.processGpsUpdate(
      GpsSnapshot(
        status: LocationStatus.ready,
        position: const LatLng(51.5050, -0.1000),
        accuracyMeters: 10,
        speedKmh: 50,
        timestamp: DateTime.now(),
      ),
    );
    expect(container.read(navigationProvider).isOffRoute, isFalse);
    expect(container.read(navigationProvider).currentSpeedKmh, 50.0);

    // 2. Move significantly off route (> 150m east) -> triggers automatic reroute
    await navCtrl.processGpsUpdate(
      GpsSnapshot(
        status: LocationStatus.ready,
        position: const LatLng(51.5050, -0.0500),
        accuracyMeters: 12,
        speedKmh: 45,
        timestamp: DateTime.now().add(const Duration(seconds: 30)),
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(container.read(navigationProvider).isOffRoute, isTrue);
    expect(container.read(navigationProvider).distanceTravelledKm, greaterThan(1.0));
    expect(fakeRouting.routeCalls, greaterThan(initialCalls));

    // 3. Pause Trip stops updates & arrival checks
    container.read(tourSessionProvider.notifier).pauseActiveTour();
    expect(container.read(tourSessionProvider).activeTour!.status, TourStatus.paused);
    final prevDist = container.read(navigationProvider).distanceTravelledKm;
    await navCtrl.processGpsUpdate(
      GpsSnapshot(
        status: LocationStatus.ready,
        position: LatLng(stopA.latitude, stopA.longitude),
        accuracyMeters: 8,
        timestamp: DateTime.now().add(const Duration(seconds: 40)),
      ),
    );
    expect(container.read(navigationProvider).distanceTravelledKm, prevDist);
    expect(container.read(tourSessionProvider).activeTour!.stops.first.status, StopStatus.upcoming);

    // 4. Resume Trip -> arriving within 200m of Stop A auto-visits Stop A
    container.read(tourSessionProvider.notifier).resumeActiveTour();
    await navCtrl.processGpsUpdate(
      GpsSnapshot(
        status: LocationStatus.ready,
        position: LatLng(stopA.latitude, stopA.longitude),
        accuracyMeters: 8,
        timestamp: DateTime.now().add(const Duration(seconds: 50)),
      ),
    );
    expect(container.read(tourSessionProvider).activeTour!.stops.first.status, StopStatus.completed);

    // 5. End Trip archives into pastTours
    final finished = container.read(tourSessionProvider.notifier).endActiveTour();
    expect(finished?.status, TourStatus.completed);
    expect(container.read(tourSessionProvider).activeTour, isNull);
    expect(container.read(tourSessionProvider).pastTours.first.id, finished!.id);
  });

  test('Smart Weather Alert system handles severe, warning, informational & unavailable states without false alerts', () async {
    const unavailable = DestinationWeather(
      tempC: 0,
      rainChance: 0,
      humidity: 0,
      windKmh: 0,
      cloudCover: 0,
      condition: 'Unavailable',
      updatedAtLabel: 'Unavailable',
      available: false,
      source: 'unavailable',
    );
    expect(unavailable.evaluateAlerts(placeName: 'London'), isEmpty);

    const severeStorm = DestinationWeather(
      tempC: 45,
      rainChance: 90,
      humidity: 88,
      windKmh: 68,
      cloudCover: 95,
      rainMm: 10.5,
      isThunderstorm: true,
      visibilityMeters: 250,
      condition: 'Thunderstorm',
      updatedAtLabel: 'Live',
    );
    final alerts = severeStorm.evaluateAlerts(placeName: 'Mumbai');
    expect(alerts.any((a) => a.title == 'Thunderstorm Warning' && a.severity == AlertSeverity.severe), isTrue);
    expect(alerts.any((a) => a.title == 'Heavy Rain Alert' && a.severity == AlertSeverity.severe), isTrue);
    expect(alerts.any((a) => a.title == 'Strong Wind Alert' && a.severity == AlertSeverity.severe), isTrue);
    expect(alerts.any((a) => a.title == 'Heat Warning' && a.severity == AlertSeverity.severe), isTrue);
    expect(alerts.any((a) => a.title == 'Low Visibility Warning' && a.severity == AlertSeverity.severe), isTrue);

    // Deduplication check
    NotificationService.instance.clearSessionHistory();
    final firstSent = await NotificationService.instance.notifyWeatherAlert(
      alerts.first,
      notificationsEnabled: true,
    );
    final duplicateSent = await NotificationService.instance.notifyWeatherAlert(
      alerts.first,
      notificationsEnabled: true,
    );
    expect(firstSent, isTrue);
    expect(duplicateSent, isFalse);

    // Offline disconnect and recovery via WeatherService + custom Dio
    final dio = Dio();
    var online = false;
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          if (!online) {
            return handler.reject(
              DioException(
                requestOptions: options,
                type: DioExceptionType.connectionError,
              ),
            );
          }
          return handler.resolve(
            Response(
              requestOptions: options,
              statusCode: 200,
              data: {
                'success': true,
                'data': {
                  'available': true,
                  'isLive': true,
                  'source': 'openweathermap',
                  'temperatureC': 16.5,
                  'feelsLikeC': 15.8,
                  'condition': 'Clouds',
                  'description': 'scattered clouds',
                  'humidity': 64,
                  'windSpeedKmh': 18.0,
                  'rainProbability': 20,
                  'visibilityMeters': 10000,
                  'alerts': const [],
                  'forecast': const [],
                  'dailyForecast': const [],
                },
              },
            ),
          );
        },
      ),
    );
    final svc = WeatherService(dio: dio);
    final offlineRes = await svc.getWeatherByCoordinates(
      latitude: 51.5074,
      longitude: -0.1278,
      placeName: 'London',
    );
    expect(offlineRes.available, isFalse);
    expect(offlineRes.alerts, isEmpty);

    online = true;
    final recoveredRes = await svc.getWeatherByCoordinates(
      latitude: 51.5074,
      longitude: -0.1278,
      placeName: 'London',
    );
    expect(recoveredRes.available, isTrue);
    expect(recoveredRes.temperatureC, 16.5);
    expect(recoveredRes.source, 'openweathermap');
  });

  test('WeatherService handles One Call gov alerts, 429 daily limit, 401 key error & client cache', () async {
    var apiCalls = 0;
    var mode = 'onecall';

    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          apiCalls += 1;
          if (mode == 'limit_reached') {
            return handler.reject(
              DioException(
                requestOptions: options,
                type: DioExceptionType.badResponse,
                response: Response(
                  requestOptions: options,
                  statusCode: 429,
                  data: {
                    'success': false,
                    'message': 'Weather data temporarily unavailable. Daily API limit reached.',
                    'data': {
                      'available': false,
                      'dailyLimitReached': true,
                      'reasonCode': 'daily_limit_reached',
                      'error': 'Weather data temporarily unavailable. Daily API limit reached.',
                    },
                  },
                ),
              ),
            );
          }
          if (mode == 'bad_key') {
            return handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'success': true,
                  'data': {
                    'available': false,
                    'reasonCode': 'invalid_api_key',
                    'error': 'OpenWeatherMap API key is invalid or One Call 3.0 subscription is inactive.',
                  },
                },
              ),
            );
          }

          final lat = (options.queryParameters['lat'] as num).toDouble();
          final temp = lat > 50 ? 9.0 : (lat < 20 ? 31.0 : 42.0);
          return handler.resolve(
            Response(
              requestOptions: options,
              statusCode: 200,
              data: {
                'success': true,
                'data': {
                  'available': true,
                  'isLive': true,
                  'source': 'openweathermap_onecall_3.0',
                  'temperatureC': temp,
                  'feelsLikeC': temp - 1.0,
                  'condition': lat < 20 ? 'Thunderstorm' : 'Clear',
                  'description': lat < 20 ? 'thunderstorm' : 'clear sky',
                  'humidity': 72,
                  'windSpeedKmh': 22.0,
                  'rainProbability': lat < 20 ? 90 : 10,
                  'visibilityMeters': 8000,
                  'govAlerts': lat < 20
                      ? [
                          {
                            'senderName': 'IMD Regional',
                            'event': 'Heavy Rain Advisory',
                            'description': 'Heavy rain expected along coast.',
                          },
                        ]
                      : [],
                  'alerts': lat < 20
                      ? [
                          {
                            'id': 'gov:Mumbai',
                            'type': 'government_alert',
                            'severity': 'severe',
                            'title': 'Heavy Rain Advisory',
                            'message': 'Heavy rain expected along coast.',
                            'recommendation': 'Delay travel.',
                            'placeName': 'Mumbai',
                          },
                        ]
                      : [],
                  'forecast': [
                    {
                      'time': '2026-12-16 15:00',
                      'temperatureC': temp + 1,
                      'condition': 'Clouds',
                      'rainProbability': 20,
                    },
                  ],
                  'dailyForecast': [
                    {
                      'date': '2026-12-17',
                      'tempMinC': temp - 4,
                      'tempMaxC': temp + 3,
                      'rainProbabilityMax': 25,
                      'windSpeedMaxKmh': 20,
                      'condition': 'Clear',
                      'icon': '01d',
                    },
                  ],
                },
              },
            ),
          );
        },
      ),
    );

    final svc = WeatherService(dio: dio);

    // Distinct city temperatures + gov alert
    final ahm = await svc.getWeatherByCoordinates(latitude: 23.0225, longitude: 72.5714, placeName: 'Ahmedabad');
    final bom = await svc.getWeatherByCoordinates(latitude: 19.0760, longitude: 72.8777, placeName: 'Mumbai');
    final lon = await svc.getWeatherByCoordinates(latitude: 51.5074, longitude: -0.1278, placeName: 'London');
    expect(ahm.temperatureC, 42.0);
    expect(bom.temperatureC, 31.0);
    expect(bom.govAlerts.length, 1);
    expect(bom.govAlerts.first.event, 'Heavy Rain Advisory');
    expect(lon.temperatureC, 9.0);
    expect(apiCalls, 3);

    // Client cache prevents duplicate API call for nearby Ahmedabad coord
    await svc.getWeatherByCoordinates(latitude: 23.0230, longitude: 72.5720, placeName: 'Ahmedabad');
    expect(apiCalls, 3);

    // Daily limit 429 error surfaced cleanly
    mode = 'limit_reached';
    final limited = await svc.getWeatherByCoordinates(latitude: 35.6762, longitude: 139.6503, placeName: 'Tokyo');
    expect(limited.available, isFalse);
    expect(limited.dailyLimitReached, isTrue);
    expect(limited.errorMessage, 'Weather data temporarily unavailable. Daily API limit reached.');
    expect(limited.alerts, isEmpty);

    // Invalid API key handled cleanly
    mode = 'bad_key';
    final invalidKey = await svc.getWeatherByCoordinates(latitude: 40.7128, longitude: -74.0060, placeName: 'New York');
    expect(invalidKey.available, isFalse);
    expect(invalidKey.reasonCode, 'invalid_api_key');
  });
}
