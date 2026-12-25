import 'dart:typed_data';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_tour_guide/app.dart';
import 'package:smart_tour_guide/core/maps/location_service.dart';
import 'package:smart_tour_guide/core/maps/map_config.dart';
import 'package:smart_tour_guide/core/maps/map_providers.dart';
import 'package:smart_tour_guide/core/maps/map_tile_service.dart';
import 'package:smart_tour_guide/core/maps/routing_service.dart';
import 'package:smart_tour_guide/core/theme/app_colors.dart';
import 'package:smart_tour_guide/core/utils/temperature_utils.dart';
import 'package:smart_tour_guide/core/widgets/wayvo_logo.dart';
import 'package:smart_tour_guide/features/planner/presentation/plan_tour_screen.dart';

final _testPng = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

class _TestTileProvider extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      MemoryImage(_testPng);
}

class _TestTileService implements MapTileService {
  @override
  String get providerId => 'osm';
  @override
  String get tileUrlTemplate => MapConfig.osmTileUrl;
  @override
  String get attributionText => MapConfig.osmAttribution;
  @override
  String get userAgentPackageName => MapConfig.appPackageName;
  @override
  Map<String, String> get headers => {'User-Agent': MapConfig.userAgent};
  @override
  double get minZoom => 3.0;
  @override
  double get maxZoom => 19.0;
  @override
  TileProvider buildTileProvider() => _TestTileProvider();
}

class _TestRoutingService implements RoutingService {
  @override
  Future<RouteCalculationResult> calculateRoute(
    List<LatLng> waypoints, {
    bool alternatives = true,
    bool steps = true,
  }) async {
    return RouteCalculationResult(
      primary: RouteOption(
        index: 0,
        distanceMeters: 100000,
        durationSeconds: 3600,
        polylinePoints: waypoints,
        legs: const [
          RouteLeg(distanceMeters: 100000, durationSeconds: 3600),
        ],
      ),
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
      source: 'test',
    );
  }
}

class _TestGpsNotifier extends GpsNotifier {
  @override
  GpsSnapshot build() => GpsSnapshot(
        status: LocationStatus.ready,
        position: const LatLng(23.0225, 72.5714),
        accuracyMeters: 10.0,
        locationName: 'Test Location',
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

void main() {
  test('TemperatureUtils follows exact WAYVO colour-coding rules', () {
    final cold = TemperatureUtils.getTemperatureStatus(18);
    expect(cold.category, TemperatureCategory.cold);
    expect(cold.status, 'Cold');
    expect(cold.color, AppColors.tempBlue);

    final normalLow = TemperatureUtils.getTemperatureStatus(20);
    expect(normalLow.category, TemperatureCategory.normal);
    expect(normalLow.status, 'Normal');
    expect(normalLow.color, AppColors.tempGreen);

    final normalHigh = TemperatureUtils.getTemperatureStatus(39);
    expect(normalHigh.category, TemperatureCategory.normal);
    expect(normalHigh.color, AppColors.tempGreen);

    final hotLow = TemperatureUtils.getTemperatureStatus(40);
    expect(hotLow.category, TemperatureCategory.hot);
    expect(hotLow.status, 'Hot');

    final extreme = TemperatureUtils.getTemperatureStatus(50);
    expect(extreme.category, TemperatureCategory.extremeHeat);
    expect(extreme.status, 'Extreme Heat');
  });

  testWidgets('WAYVO Phase 1 & 2 flow across bottom tabs and tour screens', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mapTileServiceProvider.overrideWithValue(_TestTileService()),
          routingServiceProvider.overrideWithValue(_TestRoutingService()),
          gpsProvider.overrideWith(_TestGpsNotifier.new),
        ],
        child: const SmartTourGuideApp(),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Animated Splash screen plays and transitions to Welcome screen
    expect(find.byType(WayvoLogo), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1800));
    await tester.pumpAndSettle();

    // Welcome screen
    expect(find.text('Welcome to WAYVO'), findsOneWidget);
    expect(find.text('Log in'), findsOneWidget);
    expect(find.text('Create account'), findsOneWidget);
    expect(find.text('Explore features'), findsOneWidget);
    expect(find.text('Continue as Guest'), findsOneWidget);

    await tester.ensureVisible(find.text('Explore features'));
    await tester.tap(find.text('Explore features'));
    await tester.pumpAndSettle();

    // Onboarding screen
    expect(find.text('Explore All India Destinations'), findsOneWidget);
    await tester.tap(find.text('Skip as Guest'));
    await tester.pumpAndSettle();

    // Home Dashboard + Bottom Navigation
    expect(find.text('Where do you want to travel?'), findsOneWidget);
    expect(find.text('Explore'), findsOneWidget);
    expect(find.text('My Trips'), findsAtLeastNWidgets(1));
    await tester.scrollUntilVisible(
      find.text('Popular places across India'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Popular places across India'), findsOneWidget);

    // Switch to Explore tab (Restricted 3-Destination Catalog)
    await tester.tap(find.text('Explore'));
    await tester.pumpAndSettle();
    expect(find.text('Explore India'), findsOneWidget);
    expect(find.text('State (2)'), findsOneWidget);

    // Open Destination Details + History
    await tester.tap(find.text('Statue of Unity').first);
    await tester.pumpAndSettle();
    expect(find.text('Opening hours'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Destination History & Guide'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Destination History & Guide'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

    // Plan Trip tab -> switch to Browse Places catalog and select the 3 permitted stops
    await tester.tap(find.text('Plan Trip'));
    await tester.pumpAndSettle();
    expect(find.text('Plan your tour'), findsOneWidget);
    await tester.tap(find.text('Browse Places'));
    await tester.pumpAndSettle();
    expect(find.text('0 selected'), findsOneWidget);
    expect(find.text('Select 1 to 3 stops'), findsOneWidget);

    // Select all 3 permitted destinations by name
    const placesToSelect = [
      'Statue of Unity',
      'Somnath Temple',
      'Taj Mahal',
    ];
    final planScreen = find.byType(PlanTourScreen);
    final listScrollable = find.descendant(
      of: planScreen,
      matching: find.byType(Scrollable),
    ).last;
    for (final name in placesToSelect) {
      final targetText = find.descendant(
        of: planScreen,
        matching: find.text(name),
      );
      await tester.scrollUntilVisible(
        targetText.first,
        220,
        scrollable: listScrollable,
      );
      final card = find.ancestor(
        of: targetText.first,
        matching: find.byType(InkWell),
      ).first;
      final checkbox = find.descendant(
        of: card,
        matching: find.byType(Checkbox),
      );
      await tester.ensureVisible(checkbox);
      await tester.tap(checkbox);
      await tester.pumpAndSettle();
    }
    expect(find.text('3 selected'), findsOneWidget);

    await tester.tap(find.text('Optimize route'));
    await tester.pumpAndSettle();
    expect(find.text('PAUSE TRIP'), findsOneWidget);

    await tester.ensureVisible(find.text("I've arrived"));
    await tester.tap(find.text("I've arrived"));
    await tester.pumpAndSettle();
    expect(find.text('Destination reached'), findsOneWidget);

    await tester.ensureVisible(find.text('Start navigation'));
    await tester.tap(find.text('Start navigation'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Summary'));
    await tester.pumpAndSettle();
    expect(find.text('Tour summary'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('End tour'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('End tour'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    expect(find.text('Profile & settings'), findsOneWidget);
    expect(find.text('Guest Mode Active'), findsOneWidget);
  });
}
