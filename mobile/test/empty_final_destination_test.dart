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
import 'package:smart_tour_guide/core/maps/routing_service.dart';
import 'package:smart_tour_guide/core/theme/app_theme.dart';
import 'package:smart_tour_guide/features/destinations/data/gujarat_sample_data.dart';
import 'package:smart_tour_guide/features/planner/data/tour_model.dart';
import 'package:smart_tour_guide/features/planner/presentation/plan_tour_screen.dart';
import 'package:smart_tour_guide/features/planner/presentation/tour_provider.dart';
import 'package:smart_tour_guide/features/planner/presentation/trip_builder_provider.dart';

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
  Map<String, String> get headers =>
      <String, String>{'User-Agent': MapConfig.userAgent};
  @override
  double get minZoom => 3.0;
  @override
  double get maxZoom => 19.0;
  @override
  TileProvider buildTileProvider() => _FakeTileProvider();
}

class _FakeRoutingService implements RoutingService {
  @override
  Future<RouteCalculationResult> calculateRoute(
    List<LatLng> waypoints, {
    bool alternatives = true,
    bool steps = true,
  }) async {
    final legs = <RouteLeg>[
      for (var i = 0; i < waypoints.length - 1; i++)
        const RouteLeg(
          distanceMeters: 410000,
          durationSeconds: 27000,
          summary: 'NH47',
        ),
    ];
    final totalMeters = legs.length * 410000.0;
    final totalSec = legs.length * 27000.0;
    return RouteCalculationResult(
      primary: RouteOption(
        index: 0,
        distanceMeters: totalMeters,
        durationSeconds: totalSec,
        polylinePoints: waypoints,
        legs: legs,
      ),
      alternatives: const [],
      source: 'osrm_mock',
    );
  }

  @override
  Future<OptimizedOrderResult> optimizeTripWaypoints(
    List<LatLng> waypoints, {
    bool fixFirst = true,
    bool fixLast = false,
  }) async {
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
        timestamp: DateTime(2026, 12, 22),
      );

  @override
  Future<GpsSnapshot> refreshCurrentLocation({
    bool requestPermission = true,
  }) async {
    return state;
  }

  @override
  Future<void> startLiveTracking() async {}

  @override
  Future<void> stopLiveTracking() async {}
}

void main() {
  test('TripBuilder defaults to empty final and intermediate destinations and resets after starting a trip', () async {
    final container = ProviderContainer(
      overrides: [
        routingServiceProvider.overrideWithValue(_FakeRoutingService()),
        gpsProvider.overrideWith(_FakeGpsNotifier.new),
      ],
    );
    addTearDown(container.dispose);

    // 1. Default state is completely empty.
    var state = container.read(tripBuilderProvider);
    expect(state.toLocation, isNull);
    expect(state.intermediateStops, isEmpty);
    expect(state.canStartTrip, isFalse);

    final notifier = container.read(tripBuilderProvider.notifier);
    final sou = GujaratSampleData.destinations.firstWhere((d) => d.id == '1');
    final somnath =
        GujaratSampleData.destinations.firstWhere((d) => d.id == '3');

    await notifier.useCurrentGpsAsFrom(fetchOsrm: false);

    // 4. Starting with only an intermediate stop and no final destination must fail.
    expect(await notifier.addIntermediateStop(sou, fetchOsrm: false), isTrue);
    expect(container.read(tripBuilderProvider).toLocation, isNull);
    expect(await notifier.startTrip(fetchOsrm: false), isFalse);
    expect(container.read(tourSessionProvider).activeTour, isNull);

    // 2. Selecting Somnath Temple manually populates final destination.
    expect(await notifier.setToLocation(somnath), isTrue);
    state = container.read(tripBuilderProvider);
    expect(state.toLocation?.name, 'Somnath Temple');
    expect(state.canStartTrip, isTrue);

    // 3 & 5. Starting trip saves destinations in activeTour and clears new trip form.
    expect(await notifier.startTrip(fetchOsrm: false), isTrue);
    final activeTour = container.read(tourSessionProvider).activeTour;
    expect(activeTour, isNotNull);
    expect(activeTour!.status, TourStatus.active);
    expect(
      activeTour.stops.map((s) => s.destination.name).toList(),
      ['Statue of Unity', 'Somnath Temple'],
    );

    // Opening a new trip form again sees empty Final & Intermediate Destinations.
    final nextState = container.read(tripBuilderProvider);
    expect(nextState.toLocation, isNull);
    expect(nextState.intermediateStops, isEmpty);
    expect(nextState.routePolyline, isEmpty);
    expect(nextState.totalDistanceKm, 0.0);
    expect(nextState.canStartTrip, isFalse);

    // Active saved trip remains completely intact.
    expect(
      container.read(tourSessionProvider).activeTour!.stops.last.destination.name,
      'Somnath Temple',
    );
  });

  testWidgets('PlanTourScreen starts empty, validates on Start Trip, and displays Somnath after manual selection', (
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

    // 1. Placeholder and empty intermediate stops are shown; Somnath is not auto-selected.
    expect(find.text('Select Final Destination'), findsOneWidget);
    expect(find.text('Select Destination'), findsOneWidget);
    expect(find.text('Intermediate Destinations (0)'), findsOneWidget);
    expect(find.text('Somnath Temple'), findsNothing);
    expect(find.text('Destination 1: Statue of Unity'), findsNothing);

    final scrollState = tester.state<ScrollableState>(
      find
          .descendant(
            of: find.byType(ListView).first,
            matching: find.byType(Scrollable),
          )
          .first,
    );

    // 4. Tapping START TRIP without selecting final destination shows validation message.
    scrollState.position.jumpTo(scrollState.position.maxScrollExtent);
    await tester.pumpAndSettle();
    await tester.tap(find.text('START TRIP'));
    await tester.pumpAndSettle();
    expect(
      find.text('Please select your final destination first.'),
      findsOneWidget,
    );

    // 2. Scroll back up, tap Select Destination, and choose Somnath Temple manually.
    scrollState.position.jumpTo(0);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select Destination'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Somnath Temple'));
    await tester.pumpAndSettle();

    expect(find.text('Somnath Temple'), findsOneWidget);
    expect(find.text('Change'), findsOneWidget);
    expect(find.textContaining('410.0 km'), findsOneWidget);
    expect(find.textContaining('7 Hours 30 Minutes'), findsOneWidget);
    expect(find.text('Select Final Destination'), findsNothing);
  });
}
