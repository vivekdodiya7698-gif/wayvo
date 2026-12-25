import 'dart:typed_data';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_tour_guide/core/maps/location_service.dart';
import 'package:smart_tour_guide/core/maps/map_config.dart';
import 'package:smart_tour_guide/core/maps/map_providers.dart';
import 'package:smart_tour_guide/core/maps/map_tile_service.dart';
import 'package:smart_tour_guide/core/maps/nearby_places_service.dart';
import 'package:smart_tour_guide/core/maps/routing_service.dart';
import 'package:smart_tour_guide/core/services/location_image_service.dart';
import 'package:smart_tour_guide/core/theme/app_theme.dart';
import 'package:smart_tour_guide/core/widgets/destination_photo.dart';
import 'package:smart_tour_guide/core/widgets/osm_trip_map.dart';
import 'package:smart_tour_guide/features/destinations/data/destination_model.dart';
import 'package:smart_tour_guide/features/destinations/data/gujarat_sample_data.dart';
import 'package:smart_tour_guide/features/destinations/presentation/india_map_screen.dart';
import 'package:smart_tour_guide/features/planner/data/fuel_calculator_model.dart';
import 'package:smart_tour_guide/features/planner/data/tour_model.dart';
import 'package:smart_tour_guide/features/planner/presentation/fuel_and_sharing_sheets.dart';
import 'package:smart_tour_guide/features/planner/presentation/live_map_screen.dart';
import 'package:smart_tour_guide/features/planner/presentation/plan_tour_screen.dart';
import 'package:smart_tour_guide/features/planner/presentation/tour_provider.dart';
import 'package:smart_tour_guide/features/planner/presentation/trip_builder_provider.dart';
import 'package:smart_tour_guide/features/weather/data/weather_model.dart';

/// 1x1 transparent PNG bytes so widget tests never hit external tile servers.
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
  @override
  String get providerId => 'osm';
  @override
  String get tileUrlTemplate => MapConfig.osmTileUrl;
  @override
  String get attributionText => MapConfig.osmAttribution;
  @override
  String get userAgentPackageName => MapConfig.appPackageName;
  @override
  Map<String, String> get headers => <String, String>{'User-Agent': MapConfig.userAgent};
  @override
  double get minZoom => 3.0;
  @override
  double get maxZoom => 19.0;
  @override
  TileProvider buildTileProvider() => _FakeTileProvider();
}

class _FakeRoutingService implements RoutingService {
  _FakeRoutingService({this.shouldFail = false});

  final bool shouldFail;

  @override
  Future<RouteCalculationResult> calculateRoute(
    List<LatLng> waypoints, {
    bool alternatives = true,
    bool steps = true,
  }) async {
    if (shouldFail) {
      throw const RoutingException('Simulated OSRM failure');
    }
    // Simulate OSRM road distance based on segment count (e.g. 120 km per leg).
    final legs = <RouteLeg>[];
    for (var i = 0; i < waypoints.length - 1; i++) {
      legs.add(
        const RouteLeg(
          distanceMeters: 120000, // 120.0 km
          durationSeconds: 7200, // 120 min (2h)
          summary: 'NH48',
        ),
      );
    }
    final totalMeters = legs.length * 120000.0;
    final totalSec = legs.length * 7200.0;

    return RouteCalculationResult(
      primary: RouteOption(
        index: 0,
        distanceMeters: totalMeters,
        durationSeconds: totalSec,
        polylinePoints: waypoints,
        legs: legs,
      ),
      alternatives: [
        RouteOption(
          index: 1,
          distanceMeters: totalMeters + 25000,
          durationSeconds: totalSec + 900,
          polylinePoints: waypoints,
          legs: legs,
        ),
      ],
      source: 'osrm_mock',
    );
  }

  @override
  Future<OptimizedOrderResult> optimizeTripWaypoints(
    List<LatLng> waypoints, {
    bool fixFirst = true,
    bool fixLast = false,
  }) async {
    if (shouldFail) {
      throw const RoutingException('Simulated OSRM trip failure');
    }
    final calc = await calculateRoute(waypoints);
    return OptimizedOrderResult(
      orderedIndices: [for (var i = 0; i < waypoints.length; i++) i],
      route: calc.primary,
      source: 'osrm_trip_mock',
    );
  }
}

class _FakeGpsNotifier extends GpsNotifier {
  @override
  GpsSnapshot build() => GpsSnapshot(
        status: LocationStatus.ready,
        position: const LatLng(23.0225, 72.5714),
        accuracyMeters: 12.0,
        locationName: 'Ahmedabad, Gujarat',
        timestamp: DateTime(2026, 12, 16),
      );

  @override
  Future<GpsSnapshot> refreshCurrentLocation({bool requestPermission = true}) async {
    return state;
  }

  @override
  Future<void> startLiveTracking() async {}

  @override
  Future<void> stopLiveTracking() async {}
}

class _StatusGpsNotifier extends GpsNotifier {
  _StatusGpsNotifier(this._initialSnapshot);

  final GpsSnapshot _initialSnapshot;

  @override
  GpsSnapshot build() => _initialSnapshot;

  @override
  Future<GpsSnapshot> refreshCurrentLocation({bool requestPermission = true}) async {
    return state;
  }
}

Destination _makeStop(String id, String name, String city, double lat, double lng) {
  return Destination(
    id: id,
    name: name,
    city: city,
    stateName: 'India',
    category: 'Famous Tourist Destinations',
    description: name,
    imageUrl: '',
    latitude: lat,
    longitude: lng,
    isIndoor: false,
    openingHours: '09:00 AM - 06:00 PM',
    isClosedToday: false,
    adultPriceInr: 0,
    childPriceInr: 0,
    visitMinutes: 60,
    weather: const DestinationWeather(
      tempC: 30,
      rainChance: 10,
      humidity: 45,
      windKmh: 12,
      cloudCover: 15,
      condition: 'Clear',
      updatedAtLabel: 'Now',
      hourly: [],
    ),
  );
}

void main() {
  test('MapConfig & OsmMapTileService enforce OSM provider and attribution', () {
    expect(MapConfig.mapProvider, 'osm');
    expect(MapConfig.routingProvider, 'osrm');
    expect(MapConfig.osmTileUrl, 'https://tile.openstreetmap.org/{z}/{x}/{y}.png');
    expect(MapConfig.osmAttribution, '© OpenStreetMap contributors');
    expect(MapConfig.indiaCenter.latitude, closeTo(22.5937, 0.01));
    expect(MapConfig.indiaCenter.longitude, closeTo(78.9629, 0.01));

    const tileSvc = OsmMapTileService();
    expect(tileSvc.tileUrlTemplate, MapConfig.osmTileUrl);
    expect(tileSvc.attributionText, '© OpenStreetMap contributors');
    expect(tileSvc.headers['User-Agent'], contains('WAYVO'));
  });

  test('OsrmRoutingService formats lon,lat coordinates and decodes GeoJSON', () {
    final formatted = OsrmRoutingService.formatOsrmCoordinates([
      const LatLng(23.0225, 72.5714), // Ahmedabad
      const LatLng(21.8380, 73.7191), // Statue of Unity
    ]);
    // Must be longitude,latitude;longitude,latitude
    expect(formatted, '72.571400,23.022500;73.719100,21.838000');

    final decoded = OsrmRoutingService.decodeGeoJsonCoordinates([
      [72.5714, 23.0225],
      [73.7191, 21.8380],
    ]);
    expect(decoded.length, 2);
    expect(decoded[0].latitude, 23.0225);
    expect(decoded[0].longitude, 72.5714);
    expect(decoded[1].latitude, 21.8380);
    expect(decoded[1].longitude, 73.7191);
  });

  test('FuelCalculatorState calculates petrol, diesel, CNG, EV expenses from OSRM km', () {
    const petrol = FuelCalculatorState(
      fuelType: FuelType.petrol,
      mileage: 16.0,
      fuelRateInr: 104.0,
      passengerCount: 2,
    );
    // 320 km / 16 km/L = 20 L; 20 * 104 = ₹2080
    expect(petrol.fuelRequired(320), closeTo(20.0, 0.001));
    expect(petrol.fuelExpenseInr(320), closeTo(2080.0, 0.001));
    expect(petrol.costPerPassenger(320), closeTo(1040.0, 0.001));

    const ev = FuelCalculatorState(
      fuelType: FuelType.ev,
      mileage: 8.0,
      fuelRateInr: 10.0,
      passengerCount: 4,
    );
    expect(ev.fuelRequired(320), closeTo(40.0, 0.001));
    expect(ev.fuelExpenseInr(320), closeTo(400.0, 0.001));
    expect(ev.costPerPassenger(320), closeTo(100.0, 0.001));
  });

  test('Multi-destination OSRM route logic: add, remove, reorder, skip, and fuel update', () async {
    final container = ProviderContainer(
      overrides: [
        routingServiceProvider.overrideWithValue(_FakeRoutingService()),
      ],
    );
    addTearDown(container.dispose);

    final notifier = container.read(tourSessionProvider.notifier);
    final stops = [
      _makeStop('1', 'Statue of Unity', 'Ekta Nagar', 21.8380, 73.7191),
      _makeStop('3', 'Somnath Temple', 'Somnath', 20.8880, 70.4012),
      _makeStop('15', 'Taj Mahal', 'Agra', 27.1751, 78.0421),
    ];

    notifier.startTourWithDestinations(stops, fetchOsrm: true, optimizeStopOrder: false);
    await Future<void>.delayed(const Duration(milliseconds: 50));

    var tour = container.read(tourSessionProvider).activeTour!;
    expect(tour.isOsrmRoute, isTrue);
    expect(tour.stops.length, 3);
    // 3 stops without separate origin = 2 road legs * 120 km = 240.0 km
    expect(tour.totalKm, 240.0);
    expect(tour.totalMinutes, 240);
    expect(tour.routePolyline.length, 3);

    var fuel = container.read(activeTourFuelSummaryProvider);
    // 240 km / 16 * 104 = 1560
    expect(fuel.fuelExpenseInr, closeTo(1560.0, 0.1));

    // Remove Somnath (stop index 1) -> recalculates 2 stops (1 leg = 120.0 km)
    notifier.removeStopFromActiveTour(tour.stops[1].id, fetchOsrm: true);
    await Future<void>.delayed(const Duration(milliseconds: 50));

    tour = container.read(tourSessionProvider).activeTour!;
    expect(tour.stops.length, 2);
    expect(tour.totalKm, 120.0);
    fuel = container.read(activeTourFuelSummaryProvider);
    expect(fuel.fuelExpenseInr, closeTo(780.0, 0.1));

    // Add Somnath back -> recalculates to 240.0 km
    notifier.addStopToActiveTour(_makeStop('3', 'Somnath Temple', 'Somnath', 20.8880, 70.4012));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    tour = container.read(tourSessionProvider).activeTour!;
    expect(tour.stops.length, 3);
    expect(tour.totalKm, 240.0);

    // Reorder stops
    final firstNameBefore = tour.stops[0].destination.name;
    notifier.reorderStopsOnActiveTour(0, 2);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    tour = container.read(tourSessionProvider).activeTour!;
    expect(tour.stops[1].destination.name, firstNameBefore);

    // Skip stop 1 -> preserved as skipped and route recalculated for remaining 2 stops (1 leg = 120.0 km)
    notifier.skipStop(tour.stops[0].id);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    tour = container.read(tourSessionProvider).activeTour!;
    expect(tour.stops[0].status, StopStatus.skipped);
    expect(tour.totalKm, 120.0);
  });

  testWidgets('OsmTripMap renders India map, attribution, markers, zoom controls, and error state', (
    tester,
  ) async {
    final stops = [
      TourStop(
        id: 'st_1',
        destination: GujaratSampleData.destinations[0],
        seq: 1,
        dayNo: 1,
        etaLabel: 'Day 1 · 10:00 AM',
        driveKmFromPrev: 120,
        driveMinutesFromPrev: 140,
        status: StopStatus.completed,
      ),
      TourStop(
        id: 'st_2',
        destination: GujaratSampleData.destinations[1],
        seq: 2,
        dayNo: 1,
        etaLabel: 'Day 1 · 02:00 PM',
        driveKmFromPrev: 180,
        driveMinutesFromPrev: 200,
        status: StopStatus.upcoming,
      ),
      TourStop(
        id: 'st_3',
        destination: GujaratSampleData.destinations[2],
        seq: 3,
        dayNo: 1,
        etaLabel: 'Day 1 · 04:00 PM',
        driveKmFromPrev: 45,
        driveMinutesFromPrev: 55,
        status: StopStatus.skipped,
      ),
    ];

    var retried = false;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mapTileServiceProvider.overrideWithValue(_FakeMapTileService()),
          gpsProvider.overrideWith(_FakeGpsNotifier.new),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: OsmTripMap(
              startPoint: const LatLng(23.0225, 72.5714),
              stops: stops,
              fitBoundsOnLoad: true,
              autoCenterOnGps: false,
              currentStopId: 'st_2',
              primaryPolyline: const [
                LatLng(23.0225, 72.5714),
                LatLng(21.8380, 73.7191),
                LatLng(23.5835, 72.1331),
              ],
              routeError: 'OSRM unreachable',
              onRetryRoute: () => retried = true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(FlutterMap), findsOneWidget);
    expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
    expect(find.text('S'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    expect(find.byTooltip('Zoom in'), findsOneWidget);
    expect(find.byTooltip('Zoom out'), findsOneWidget);
    expect(find.byTooltip('Center on GPS'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);

    await tester.tap(find.text('Retry'));
    expect(retried, isTrue);
  });

  testWidgets('LiveMapScreen shows OSM map, route panel, fuel sheet, and IndiaMapScreen search', (
    tester,
  ) async {
    final container = ProviderContainer(
      overrides: [
        mapTileServiceProvider.overrideWithValue(_FakeMapTileService()),
        routingServiceProvider.overrideWithValue(_FakeRoutingService()),
        gpsProvider.overrideWith(_FakeGpsNotifier.new),
      ],
    );
    addTearDown(container.dispose);
    container.read(tourSessionProvider.notifier).optimizeAndStartTour(
          ['1', '3', '15'],
          fetchOsrm: false,
        );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const LiveMapScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(FlutterMap), findsOneWidget);
    expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
    expect(find.text('PAUSE TRIP'), findsOneWidget);
    expect(find.text('END TRIP'), findsOneWidget);
    expect(find.text("I've arrived"), findsOneWidget);
    expect(find.text('Nearby places'), findsOneWidget);
    expect(find.text('Restaurants on route'), findsOneWidget);
    expect(find.text('Fuel calc'), findsOneWidget);
    expect(find.text('Route Weather'), findsOneWidget);
    await tester.drag(find.text('Fuel calc'), const Offset(-200, 0));
    await tester.pumpAndSettle();
    expect(find.text('Share GPS'), findsOneWidget);

    // Open Fuel Calculator sheet
    await tester.tap(find.text('Fuel calc'));
    await tester.pumpAndSettle();
    expect(find.text('Fuel expense calculator'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(FuelCalculatorSheet),
        matching: find.text('Petrol'),
      ),
      findsWidgets,
    );
    expect(find.text('EV Charging'), findsWidgets);
    expect(find.byType(FuelCalculatorSheet), findsOneWidget);

    // Close Fuel sheet
    Navigator.of(tester.element(find.byType(FuelCalculatorSheet))).pop();
    await tester.pumpAndSettle();
  });

  testWidgets('IndiaMapScreen renders centered on India with OSM attribution', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mapTileServiceProvider.overrideWithValue(_FakeMapTileService()),
          gpsProvider.overrideWith(_FakeGpsNotifier.new),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const IndiaMapScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('WAYVO Map (OSM)'), findsOneWidget);
    expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
  });

  test('TourSession handles OSRM API failure gracefully with routeError', () async {
    final container = ProviderContainer(
      overrides: [
        routingServiceProvider.overrideWithValue(_FakeRoutingService(shouldFail: true)),
      ],
    );
    addTearDown(container.dispose);

    final notifier = container.read(tourSessionProvider.notifier);
    final stops = [
      _makeStop('1', 'Statue of Unity', 'Ekta Nagar', 21.8380, 73.7191),
      _makeStop('3', 'Somnath Temple', 'Somnath', 20.8880, 70.4012),
    ];

    notifier.startTourWithDestinations(stops, fetchOsrm: true, optimizeStopOrder: false);
    await Future<void>.delayed(const Duration(milliseconds: 50));

    final tour = container.read(tourSessionProvider).activeTour!;
    expect(tour.isOsrmRoute, isFalse);
    expect(tour.isCalculatingRoute, isFalse);
    expect(tour.routeError, contains('Simulated OSRM failure'));
  });

  test('NearbyPlacesService reports OSM ratings unavailable instead of inventing ratings', () async {
    const place = NearbyPlace(
      id: 'osm_node_1',
      name: 'Highway Dhaba',
      category: 'Restaurants',
      latitude: 22.5,
      longitude: 72.9,
      distanceKm: 1.4,
    );
    expect(place.rating, isNull);
    expect(place.reviewsNote, contains('unavailable'));
    expect(NearbyCategory.values.length, 11);
  });

  test('Every curated destination has its own authentic image and never falls back to Taj Mahal', () {
    expect(GujaratSampleData.destinations.length, 5);
    final sou = GujaratSampleData.destinations.firstWhere((d) => d.id == '1');
    final somnath = GujaratSampleData.destinations.firstWhere((d) => d.id == '3');
    final dwarka = GujaratSampleData.destinations.firstWhere((d) => d.id == '4');
    final gir = GujaratSampleData.destinations.firstWhere((d) => d.id == '5');
    final taj = GujaratSampleData.destinations.firstWhere((d) => d.id == '15');

    // No other destination may reuse Taj Mahal's image URL
    for (final dest in GujaratSampleData.destinations) {
      expect(dest.imageUrl, isNotEmpty);
      if (dest.id != taj.id) {
        expect(dest.imageUrl, isNot(equals(taj.imageUrl)));
      }
    }
    expect(sou.photos.length, greaterThanOrEqualTo(1));
    expect(sou.imageUrl, 'assets/destinations/statue_of_unity.png');
    expect(somnath.photos.length, 3);
    expect(somnath.imageUrl, 'assets/destinations/somnath_1.jpg');
    expect(dwarka.name, 'Dwarkadhish Temple');
    expect(gir.name, 'Gir National Park');
    expect(taj.photos.length, greaterThanOrEqualTo(2));

    // Destination with no photo in DB returns empty imageUrl (never a hardcoded Taj Mahal default)
    final noPhotoDest = Destination.fromApiJson({
      'id': 999,
      'name': 'Champaner-Pavagadh',
      'cityName': 'Halol',
      'stateName': 'Gujarat',
      'latitude': 22.486,
      'longitude': 73.536,
    });
    expect(noPhotoDest.imageUrl, isEmpty);
    expect(noPhotoDest.photoUrls, isEmpty);
  });

  testWidgets('DestinationPhoto renders neutral placeholder with location name when unavailable', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(
            body: Column(
              children: [
                DestinationPhoto(
                  imageUrl: '',
                  title: 'Kutch White Rann',
                  height: 140,
                ),
                SizedBox(height: 12),
                DestinationPhotoGallery(
                  locationName: 'Gir National Park',
                  initialImages: [
                    LocationImage(
                      photoUrl: '',
                      caption: 'Gir Safari Trail',
                      attribution: 'Curated',
                      isPrimary: true,
                    ),
                    LocationImage(
                      photoUrl: '',
                      caption: 'Asiatic Lion Habitat',
                    ),
                  ],
                  height: 160,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Kutch White Rann'), findsOneWidget);
    expect(find.text('1 / 2'), findsOneWidget);
    expect(find.text('Gir Safari Trail'), findsOneWidget);
  });

  test('TripBuilder supports From -> Intermediate -> To, duplicate prevention, exact order & OSRM recalc', () async {
    final container = ProviderContainer(
      overrides: [
        routingServiceProvider.overrideWithValue(_FakeRoutingService()),
        gpsProvider.overrideWith(_FakeGpsNotifier.new),
      ],
    );
    addTearDown(container.dispose);

    final builder = container.read(tripBuilderProvider.notifier);
    final sou = _makeStop('1', 'Statue of Unity', 'Ekta Nagar', 21.8380, 73.7191);
    final somnath = _makeStop('3', 'Somnath Temple', 'Somnath', 20.8880, 70.4012);
    final taj = _makeStop('15', 'Taj Mahal', 'Agra', 27.1751, 78.0421);

    // Clear initial seed & set From (GPS), To (Taj Mahal), and intermediate stops
    builder.clearAll();
    await builder.setFromLocation(
      const FromLocation(
        name: 'Ahmedabad',
        city: 'Ahmedabad',
        latitude: 23.0225,
        longitude: 72.5714,
      ),
    );
    expect(await builder.setToLocation(taj), isTrue);
    expect(await builder.addIntermediateStop(sou), isTrue);
    expect(await builder.addIntermediateStop(somnath), isTrue);

    // Duplicate prevention: adding Somnath or Taj Mahal again must be rejected
    expect(await builder.addIntermediateStop(somnath), isFalse);
    expect(await builder.addIntermediateStop(taj), isFalse);
    expect(container.read(tripBuilderProvider).duplicateMessage, isNotNull);

    var state = container.read(tripBuilderProvider);
    // Exact order preserved by default: Statue of Unity -> Somnath Temple -> Taj Mahal
    expect(state.optimizeOrder, isFalse);
    expect(
      state.allOrderedDestinations.map((d) => d.name).toList(),
      ['Statue of Unity', 'Somnath Temple', 'Taj Mahal'],
    );
    // 3 OSRM legs * 120 km = 360 km
    expect(state.totalDistanceKm, 360.0);
    expect(state.legDistancesKm.length, 3);
    expect(container.read(tripBuilderFuelSummaryProvider).fuelExpenseInr, closeTo(2340.0, 0.1));

    // Reorder intermediate: move Somnath (index 1) to index 0 -> Somnath -> Statue of Unity -> Taj Mahal
    await builder.reorderIntermediateStops(1, 0);
    state = container.read(tripBuilderProvider);
    expect(
      state.allOrderedDestinations.map((d) => d.name).toList(),
      ['Somnath Temple', 'Statue of Unity', 'Taj Mahal'],
    );

    // Remove intermediate stop (Statue of Unity at index 1) -> 2 legs = 240 km
    await builder.removeIntermediateStop(1);
    state = container.read(tripBuilderProvider);
    expect(state.totalDistanceKm, 240.0);
    expect(container.read(tripBuilderFuelSummaryProvider).fuelExpenseInr, closeTo(1560.0, 0.1));

    // Start Trip creates active tour in exact order
    final started = await builder.startTrip(fetchOsrm: true);
    expect(started, isTrue);
    final activeTour = container.read(tourSessionProvider).activeTour!;
    expect(
      activeTour.stops.map((s) => s.destination.name).toList(),
      ['Somnath Temple', 'Taj Mahal'],
    );
  });

  testWidgets('PlanTourScreen From-To builder displays From, Add Destination (+), To, Map & Start Trip', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mapTileServiceProvider.overrideWithValue(_FakeMapTileService()),
          routingServiceProvider.overrideWithValue(_FakeRoutingService()),
          gpsProvider.overrideWith(_FakeGpsNotifier.new),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const PlanTourScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('From → To'), findsOneWidget);
    expect(find.text('From (Starting Location)'), findsOneWidget);
    expect(find.text('Use GPS'), findsOneWidget);
    expect(find.text('Add Destination (+)'), findsOneWidget);
    expect(find.text('To (Final Destination)'), findsOneWidget);

    final scrollState = tester.state<ScrollableState>(
      find
          .descendant(
            of: find.byType(ListView).first,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    scrollState.position.jumpTo(scrollState.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(find.text('Final Trip Summary'), findsOneWidget);
    expect(find.text('START TRIP'), findsOneWidget);
  });

  testWidgets('OsmTripMap handles GPS denied, permanently denied, timeout, and custom GPS coordinates', (
    tester,
  ) async {
    for (final entry in [
      (
        const GpsSnapshot(status: LocationStatus.permissionDenied, message: 'Denied'),
        'Permission denied — tap to allow',
      ),
      (
        const GpsSnapshot(status: LocationStatus.permissionPermanentlyDenied, message: 'Blocked'),
        'Permission blocked — tap for Settings',
      ),
      (
        const GpsSnapshot(status: LocationStatus.timeout, message: 'Timeout'),
        'GPS timed out — tap to retry',
      ),
      (
        const GpsSnapshot(status: LocationStatus.serviceDisabled, message: 'Disabled'),
        'GPS disabled — tap to enable',
      ),
    ]) {
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            mapTileServiceProvider.overrideWithValue(_FakeMapTileService()),
            gpsProvider.overrideWith(() => _StatusGpsNotifier(entry.$1)),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const Scaffold(body: OsmTripMap(autoFetchGps: false)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(entry.$2), findsOneWidget);
      expect(find.byType(FloatingActionButton), findsOneWidget);
    }

    // Verify arbitrary GPS coordinate (e.g. Delhi) renders GPS marker & tooltip
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          mapTileServiceProvider.overrideWithValue(_FakeMapTileService()),
          gpsProvider.overrideWith(
            () => _StatusGpsNotifier(
              GpsSnapshot(
                status: LocationStatus.ready,
                position: const LatLng(28.6139, 77.2090),
                accuracyMeters: 8.0,
                locationName: 'Connaught Place, New Delhi',
                timestamp: DateTime(2026, 12, 16),
              ),
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: OsmTripMap(autoFetchGps: false)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Connaught Place, New Delhi'), findsOneWidget);
    expect(find.textContaining('Connaught Place, New Delhi'), findsOneWidget);
  });
}
