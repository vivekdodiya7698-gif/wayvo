import 'dart:typed_data';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_tour_guide/core/maps/location_service.dart';
import 'package:smart_tour_guide/core/maps/map_config.dart';
import 'package:smart_tour_guide/core/maps/map_providers.dart';
import 'package:smart_tour_guide/core/maps/map_tile_service.dart';
import 'package:smart_tour_guide/core/maps/road_matching.dart';
import 'package:smart_tour_guide/core/maps/routing_service.dart';
import 'package:smart_tour_guide/core/theme/app_theme.dart';
import 'package:smart_tour_guide/features/destinations/data/gujarat_sample_data.dart';
import 'package:smart_tour_guide/features/planner/data/fuel_calculator_model.dart';
import 'package:smart_tour_guide/features/planner/data/tour_model.dart';
import 'package:smart_tour_guide/features/planner/presentation/animated_vehicle_marker.dart';
import 'package:smart_tour_guide/features/planner/presentation/live_map_screen.dart';
import 'package:smart_tour_guide/features/planner/presentation/live_navigation_screen.dart';
import 'package:smart_tour_guide/features/planner/presentation/tour_provider.dart';
import 'package:smart_tour_guide/features/stays/data/stays_model.dart';
import 'package:smart_tour_guide/features/stays/presentation/stays_provider.dart';

final Uint8List _transparentPng = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

class _FakeTileProvider extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    return MemoryImage(_transparentPng);
  }
}

class _FakeMapTileService implements MapTileService {
  _FakeMapTileService(this.viewType);
  final MapViewType viewType;

  @override
  String get providerId => viewType == MapViewType.satellite ? 'satellite' : 'osm';
  @override
  String get tileUrlTemplate => MapConfig.osmTileUrl;
  @override
  String get attributionText => viewType == MapViewType.satellite
      ? MapConfig.satelliteAttribution
      : MapConfig.osmAttribution;
  @override
  String get userAgentPackageName => MapConfig.appPackageName;
  @override
  Map<String, String> get headers => const {'User-Agent': MapConfig.userAgent};
  @override
  double get minZoom => 2.0;
  @override
  double get maxZoom => 19.0;
  @override
  TileProvider buildTileProvider() => _FakeTileProvider();
}

class _FakeGpsNotifier extends GpsNotifier {
  _FakeGpsNotifier(this._initial);
  final GpsSnapshot _initial;

  @override
  GpsSnapshot build() => _initial;

  @override
  Future<GpsSnapshot> refreshCurrentLocation({bool requestPermission = true}) async =>
      state;

  @override
  Future<void> startLiveTracking() async {}

  @override
  Future<void> stopLiveTracking() async {}

  void emitPosition(GpsSnapshot snap) {
    state = snap;
  }
}

class _FakeRoutingService implements RoutingService {
  @override
  Future<RouteCalculationResult> calculateRoute(
    List<LatLng> waypoints, {
    bool alternatives = true,
    bool steps = true,
  }) async {
    return RouteCalculationResult(
      primary: RouteOption(
        index: 0,
        distanceMeters: 10000,
        durationSeconds: 600,
        polylinePoints: waypoints,
        legs: [
          RouteLeg(
            distanceMeters: 10000,
            durationSeconds: 600,
            steps: [
              RouteStep(
                instruction: 'Continue straight onto NH48',
                name: 'NH48',
                distanceMeters: 500,
                durationSeconds: 30,
                maneuverType: 'depart',
                maneuverLocation: waypoints.first,
              ),
              RouteStep(
                instruction: 'Turn left onto Temple Road',
                name: 'Temple Road',
                distanceMeters: 200,
                durationSeconds: 20,
                maneuverType: 'turn',
                maneuverModifier: 'left',
                maneuverLocation: waypoints.last,
              ),
            ],
          ),
        ],
      ),
      alternatives: const [],
      source: 'mock',
    );
  }

  @override
  Future<OptimizedOrderResult> optimizeTripWaypoints(
    List<LatLng> waypoints, {
    bool fixFirst = true,
    bool fixLast = false,
  }) async {
    final res = await calculateRoute(waypoints);
    return OptimizedOrderResult(
      orderedIndices: [for (var i = 0; i < waypoints.length; i++) i],
      route: res.primary,
      source: 'mock',
    );
  }
}

void main() {
  group('RoadMatcher geometry', () {
    test('snaps near-road GPS point to polyline, calculates bearing & remaining distance', () {
      const polyline = [
        LatLng(23.0000, 72.5000),
        LatLng(23.0100, 72.5000), // due North ~1.11 km
        LatLng(23.0100, 72.5100), // due East ~1.02 km
      ];

      // 10m east of the northbound segment -> should snap onto 72.5000
      final snap = RoadMatcher.snapToPolyline(
        const LatLng(23.0050, 72.5001),
        polyline,
        maxSnapMeters: 60.0,
      );
      expect(snap.isSnappedToRoute, isTrue);
      expect(snap.snappedPoint.longitude, closeTo(72.5000, 0.0001));
      expect(snap.bearingDegrees, closeTo(0.0, 2.0));
      expect(snap.remainingDistanceMeters, greaterThan(1400));

      // Shortest angle across 355° -> 5° is +10° clockwise
      expect(RoadMatcher.shortestAngleDeltaDegrees(355, 5), closeTo(10, 0.01));
      expect(RoadMatcher.lerpBearingDegrees(355, 5, 0.5), closeTo(0, 0.01));
    });

    test('does not snap point far off-route', () {
      const polyline = [
        LatLng(23.0000, 72.5000),
        LatLng(23.0100, 72.5000),
      ];
      final snap = RoadMatcher.snapToPolyline(
        const LatLng(23.0050, 72.5100), // ~1 km away
        polyline,
        maxSnapMeters: 60.0,
        fallbackBearingDegrees: 90.0,
      );
      expect(snap.isSnappedToRoute, isFalse);
      expect(snap.bearingDegrees, closeTo(90.0, 0.1));
    });
  });

  test('vehicle icons and labels map selected TravelMode and EV option', () {
    expect(vehicleIconFor(TravelMode.car), Icons.directions_car_rounded);
    expect(
      vehicleIconFor(TravelMode.car, fuelType: FuelType.ev),
      Icons.electric_car_rounded,
    );
    expect(vehicleIconFor(TravelMode.bike), Icons.two_wheeler_rounded);
    expect(
      vehicleIconFor(TravelMode.publicTransport),
      Icons.directions_bus_rounded,
    );
    expect(vehicleLabelFor(TravelMode.bike), 'Bike');
    expect(
      vehicleLabelFor(TravelMode.car, fuelType: FuelType.ev),
      'EV Car',
    );
  });

  testWidgets('Start Navigation opens full-screen Navigation Mode with selected vehicle, controls, turn instructions, arrival & safe exit', (
    tester,
  ) async {
    final gpsNotifier = _FakeGpsNotifier(
      GpsSnapshot(
        status: LocationStatus.ready,
        position: const LatLng(23.0020, 72.5000),
        accuracyMeters: 10.0,
        speedKmh: 42.0,
        locationName: 'SG Highway',
        timestamp: DateTime(2026, 12, 22, 13, 0),
      ),
    );

    final container = ProviderContainer(
      overrides: [
        mapTileServiceProvider.overrideWith(
          (ref) => _FakeMapTileService(ref.watch(mapViewTypeProvider)),
        ),
        routingServiceProvider.overrideWithValue(_FakeRoutingService()),
        gpsProvider.overrideWith(() => gpsNotifier),
      ],
    );
    addTearDown(container.dispose);

    // Select Bike in trip settings
    container.read(staysProvider.notifier).setTravelMode(TravelMode.bike);

    // Create active 2-stop tour with route polyline & turn steps
    final stopA = GujaratSampleData.destinations[0];
    final stopB = GujaratSampleData.destinations[1];
    container.read(tourSessionProvider.notifier).setDirectTour(
          Tour(
            id: 'nav_test_tour',
            title: 'Test Navigation Tour',
            dateLabel: 'Today · 1 Day',
            status: TourStatus.active,
            startName: 'Start',
            startLat: 23.0000,
            startLng: 72.5000,
            totalKm: 10.0,
            totalMinutes: 15,
            totalDays: 1,
            isOsrmRoute: true,
            routePolyline: [
              const LatLng(23.0000, 72.5000),
              const LatLng(23.0100, 72.5000),
              stopA.latitude > 0
                  ? LatLng(stopA.latitude, stopA.longitude)
                  : const LatLng(23.0200, 72.5000),
            ],
            navigationSteps: const [
              RouteStep(
                instruction: 'Turn left onto Temple Road',
                name: 'Temple Road',
                distanceMeters: 250,
                durationSeconds: 20,
                maneuverType: 'turn',
                maneuverModifier: 'left',
                maneuverLocation: LatLng(23.0100, 72.5000),
              ),
            ],
            stops: [
              TourStop(
                id: 's1',
                destination: stopA,
                seq: 1,
                dayNo: 1,
                etaLabel: 'Stop 1',
                driveKmFromPrev: 5.0,
                driveMinutesFromPrev: 8,
              ),
              TourStop(
                id: 's2',
                destination: stopB,
                seq: 2,
                dayNo: 1,
                etaLabel: 'Stop 2',
                driveKmFromPrev: 5.0,
                driveMinutesFromPrev: 7,
              ),
            ],
          ),
          fetchOsrm: false,
        );

    final router = GoRouter(
      initialLocation: '/live-map',
      routes: [
        GoRoute(
          path: '/live-map',
          builder: (_, _) => const LiveMapScreen(),
        ),
        GoRoute(
          path: '/navigation',
          builder: (_, _) => const LiveNavigationScreen(),
        ),
        GoRoute(
          path: '/tour-summary',
          builder: (_, _) => const Scaffold(body: Text('Summary Page')),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          theme: AppTheme.light,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Start Navigation button appears on selected route screen
    expect(find.text('Start Navigation'), findsOneWidget);
    await tester.tap(find.text('Start Navigation'));
    await tester.pumpAndSettle();

    // 2. Full-screen navigation mode renders Bike marker, turn instruction, speed, ETA & controls
    expect(find.byType(LiveNavigationScreen), findsOneWidget);
    expect(find.byType(VehicleNavigationMarkerWidget), findsOneWidget);
    expect(find.byIcon(Icons.two_wheeler_rounded), findsWidgets);
    expect(find.text('Bike'), findsOneWidget);
    expect(find.text('Turn left onto Temple Road'), findsOneWidget);
    expect(find.text('Temple Road'), findsOneWidget);
    expect(find.text('42 km/h'), findsOneWidget);
    expect(find.text('Muted'), findsOneWidget);

    // 3. Toggle voice guidance & satellite map switch
    await tester.tap(find.text('Muted'));
    await tester.pumpAndSettle();
    expect(find.text('Voice'), findsOneWidget);

    await tester.tap(find.byTooltip('Switch to Satellite Map'));
    await tester.pumpAndSettle();
    expect(container.read(mapViewTypeProvider), MapViewType.satellite);

    // 4. Simulate real GPS arrival at stop A -> arrival overlay appears without ending multi-stop trip
    gpsNotifier.emitPosition(
      GpsSnapshot(
        status: LocationStatus.ready,
        position: LatLng(stopA.latitude, stopA.longitude),
        accuracyMeters: 8.0,
        speedKmh: 0.0,
        timestamp: DateTime(2026, 12, 22, 13, 15),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('You have arrived!'), findsOneWidget);
    expect(find.text(stopA.name), findsOneWidget);
    expect(
      container.read(tourSessionProvider).activeTour!.status,
      TourStatus.active,
    );
    expect(
      container.read(tourSessionProvider).activeTour!.stops.first.status,
      StopStatus.completed,
    );
    expect(find.text('Continue to ${stopB.name}'), findsOneWidget);

    // 5. Continue to next destination dismisses arrival card
    await tester.tap(find.text('Continue to ${stopB.name}'));
    await tester.pumpAndSettle();
    expect(find.text('You have arrived!'), findsNothing);

    // 6. Exit returns to LiveMapScreen preserving route & visited stop progress
    await tester.tap(find.text('Exit'));
    await tester.pumpAndSettle();
    expect(find.byType(LiveMapScreen), findsOneWidget);
    expect(
      container.read(tourSessionProvider).activeTour!.stops.first.status,
      StopStatus.completed,
    );
    expect(
      container.read(tourSessionProvider).activeTour!.status,
      TourStatus.active,
    );
  });

  testWidgets('Navigation Mode does not display fake vehicle marker when GPS is unavailable', (
    tester,
  ) async {
    final container = ProviderContainer(
      overrides: [
        mapTileServiceProvider.overrideWith(
          (ref) => _FakeMapTileService(ref.watch(mapViewTypeProvider)),
        ),
        gpsProvider.overrideWith(
          () => _FakeGpsNotifier(
            const GpsSnapshot(
              status: LocationStatus.permissionDenied,
              message: 'Location permission denied.',
            ),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);

    final stopA = GujaratSampleData.destinations[0];
    container.read(tourSessionProvider.notifier).setDirectTour(
          Tour(
            id: 'no_gps_tour',
            title: 'No GPS Tour',
            dateLabel: 'Today · 1 Day',
            status: TourStatus.active,
            startName: 'Start',
            startLat: 23.0,
            startLng: 72.5,
            totalKm: 5.0,
            totalMinutes: 10,
            totalDays: 1,
            routePolyline: const [
              LatLng(23.0, 72.5),
              LatLng(23.01, 72.5),
            ],
            stops: [
              TourStop(
                id: 's1',
                destination: stopA,
                seq: 1,
                dayNo: 1,
                etaLabel: 'Stop 1',
                driveKmFromPrev: 5.0,
                driveMinutesFromPrev: 10,
              ),
            ],
          ),
          fetchOsrm: false,
        );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const LiveNavigationScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(VehicleNavigationMarkerWidget), findsNothing);
    expect(find.text('Location permission denied.'), findsOneWidget);
  });
}
